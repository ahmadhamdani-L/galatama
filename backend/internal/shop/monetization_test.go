package shop_test

import (
	"context"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"encoding/pem"
	"net/http"
	"net/http/httptest"
	"testing"

	"galatama/backend/internal/database"
	"galatama/backend/internal/shop"
)

func TestGooglePlayAndroidPublisherOAuth2VerifierAndAdMobECDSA(t *testing.T) {
	ctx := context.Background()
	store := database.NewMemoryStore()
	u, _, _, err := store.CreateGuestUser(ctx, "u_iap_1", "dev_iap", "sec", "SultanEmpang", "ref")
	if err != nil {
		t.Fatalf("create user: %v", err)
	}

	// 1. Generate ephemeral RSA-2048 service account key & mock Google OAuth2 + AndroidPublisher v3 endpoints
	rsaPriv, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatalf("rsa keygen: %v", err)
	}
	pkcs8Bytes, err := x509.MarshalPKCS8PrivateKey(rsaPriv)
	if err != nil {
		t.Fatalf("marshal pkcs8: %v", err)
	}
	privPEM := pem.EncodeToMemory(&pem.Block{Type: "PRIVATE KEY", Bytes: pkcs8Bytes})

	mux := http.NewServeMux()
	mux.HandleFunc("POST /oauth2/token", func(w http.ResponseWriter, r *http.Request) {
		if err := r.ParseForm(); err != nil || r.Form.Get("assertion") == "" {
			http.Error(w, "missing assertion", http.StatusBadRequest)
			return
		}
		_ = json.NewEncoder(w).Encode(map[string]any{
			"access_token": "ya29.mock_androidpublisher_token",
			"expires_in":   3600,
		})
	})
	mux.HandleFunc("GET /androidpublisher/v3/applications/{pkg}/purchases/products/{sku}/tokens/{tok}", func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Authorization") != "Bearer ya29.mock_androidpublisher_token" {
			http.Error(w, "unauthorized", http.StatusUnauthorized)
			return
		}
		tok := r.PathValue("tok")
		if tok == "tok_valid_vip" {
			account := sha256.Sum256([]byte(u.ID))
			_ = json.NewEncoder(w).Encode(map[string]any{
				"orderId":                     "GPA.3312-8899-7766-12345",
				"obfuscatedExternalAccountId": hex.EncodeToString(account[:]),
				"purchaseState":               0, // Purchased
			})
			return
		}
		// Canceled purchase token must be rejected!
		_ = json.NewEncoder(w).Encode(map[string]any{
			"orderId":       "GPA.CANCELED-999",
			"purchaseState": 1,
		})
	})
	mockGoogleSrv := httptest.NewServer(mux)
	defer mockGoogleSrv.Close()

	saRaw, _ := json.Marshal(map[string]string{
		"client_email": "play-billing@galatama-online.iam.gserviceaccount.com",
		"private_key":  string(privPEM),
		"token_uri":    mockGoogleSrv.URL + "/oauth2/token",
	})
	gpVerifier, err := shop.NewGooglePlayVerifierFromServiceAccountJSON("id.galatama.online", saRaw)
	if err != nil {
		t.Fatalf("new gp verifier: %v", err)
	}
	gpVerifier.APIBaseURL = mockGoogleSrv.URL
	gpVerifier.HTTPClient = mockGoogleSrv.Client()

	// 2. Generate ephemeral ECDSA P-256 keypair for Google AdMob SSV verification
	ecPriv, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		t.Fatalf("ecdsa keygen: %v", err)
	}
	ecPubDER, err := x509.MarshalPKIXPublicKey(&ecPriv.PublicKey)
	if err != nil {
		t.Fatalf("marshal ecdsa pub: %v", err)
	}
	ecPubPEM := string(pem.EncodeToMemory(&pem.Block{Type: "PUBLIC KEY", Bytes: ecPubDER}))

	monSvc := shop.NewMonetizationService(store, gpVerifier, "")
	if err := monSvc.SetAdMobECDSAPublicKeyPEM(ecPubPEM); err != nil {
		t.Fatalf("set admob ecdsa key: %v", err)
	}

	gpVerifier.RequireAccountID = true
	if _, _, _, err := monSvc.VerifyAndFulfillGooglePlay(ctx, "wrong-player", "com.galatama.vip_monthly", "tok_valid_vip"); err != shop.ErrReceiptVerification {
		t.Fatal("missing Play account binding")
	}
	// Valid Google Play VIP + 100 Diamonds fulfillment
	pur, curr, prof, err := monSvc.VerifyAndFulfillGooglePlay(ctx, u.ID, "com.galatama.vip_monthly", "tok_valid_vip")
	if err != nil {
		t.Fatalf("verify valid google play purchase: %v", err)
	}
	if pur.ExternalOrderID != "GPA.3312-8899-7766-12345" || curr.DiamondBalance != 100 || prof.VIPTier != 1 {
		t.Fatalf("unexpected fulfillment result: pur=%+v curr=%+v prof=%+v", pur, curr, prof)
	}

	// Canceled purchaseState=1 must fail closed!
	if _, _, _, err := monSvc.VerifyAndFulfillGooglePlay(ctx, u.ID, "com.galatama.diamonds_60", "tok_canceled"); err == nil {
		t.Fatalf("expected canceled purchaseState=1 to be rejected")
	}

	// Valid Google AdMob SSV query signed with ECDSA P-256 SHA-256
	queryWithoutSig := "ad_network=5450213213286189855&ad_unit=12345&reward_amount=1&reward_item=ticket&timestamp=1798213000&transaction_id=admob_tx_ecdsa_01&user_id=" + u.ID
	digest := sha256.Sum256([]byte(queryWithoutSig))
	derSig, err := ecdsa.SignASN1(rand.Reader, ecPriv, digest[:])
	if err != nil {
		t.Fatalf("ecdsa sign: %v", err)
	}
	rawQuery := queryWithoutSig + "&signature=" + base64.RawURLEncoding.EncodeToString(derSig) + "&key_id=3335741209"

	adPur, adCurr, err := monSvc.VerifyAndFulfillAdMobSSVWithQuery(ctx, u.ID, "admob_tx_ecdsa_01", "ticket", base64.RawURLEncoding.EncodeToString(derSig), rawQuery)
	if err != nil {
		t.Fatalf("admob ecdsa ssv failed: %v", err)
	}
	if adPur.ExternalOrderID != "admob:admob_tx_ecdsa_01" || adCurr.TicketBalance != 4 {
		t.Fatalf("expected ticket balance 3+1=4, got %+v", adCurr)
	}

	// Tampered query parameter must fail ECDSA verification!
	tamperedQuery := "ad_network=5450213213286189855&ad_unit=12345&reward_amount=999&reward_item=ticket&timestamp=1798213000&transaction_id=admob_tx_ecdsa_02&user_id=" + u.ID + "&signature=" + base64.RawURLEncoding.EncodeToString(derSig)
	if _, _, err := monSvc.VerifyAndFulfillAdMobSSVWithQuery(ctx, u.ID, "admob_tx_ecdsa_02", "ticket", "invalid_sig", tamperedQuery); err == nil {
		t.Fatalf("expected tampered AdMob ECDSA query to be rejected")
	}
}
