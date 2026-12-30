package shop

import (
	"context"
	"crypto"
	"crypto/ecdsa"
	"crypto/hmac"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"crypto/subtle"
	"crypto/x509"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"encoding/pem"
	"errors"
	"fmt"
	"net/http"
	"net/url"
	"strings"
	"sync"
	"time"

	"galatama/backend/internal/database"
)

var (
	ErrUnknownIAPSKU         = errors.New("unknown google play product sku")
	ErrReceiptVerification   = errors.New("receipt signature or store verification failed")
	ErrInvalidAdMobReward    = errors.New("invalid admob ssv signature or transaction")
	ErrAdDailyCapReached     = errors.New("daily rewarded ad limit reached")
	ErrAdCatchAlreadyDoubled = errors.New("catch gold already doubled via rewarded ad")
)

const (
	AdsRequiredPerTicket  = 2
	DailyMaxAdTickets     = 6 // Max 6 ad-earned tickets (12 ads) per UTC day to protect economy
	DailyMaxDoubleCatch   = 6 // Max 6x 2x-catch-gold rewarded videos per UTC day
	DailyMaxFreeRepair    = 5 // Max 5x free 100% rod/gear repairs per UTC day
	DailyMaxDoubleDaily   = 4 // Max 4x daily check-in/quest 2x bonus claims per UTC day
	DailyMaxEmergencyBait = 3 // Max 3x emergency bait ingredient packs per UTC day
)

type AdTicketStatus struct {
	UTCDate                string `json:"utc_date"`
	AdsWatchedTowardNext   int    `json:"ads_watched_toward_next"`
	AdsRequiredPerTicket   int    `json:"ads_required_per_ticket"`
	TicketsEarnedToday     int    `json:"tickets_earned_today"`
	DailyTicketCap         int    `json:"daily_ticket_cap"`
	RemainingTicketsToday  int    `json:"remaining_tickets_today"`
	TicketGrantedNow       bool   `json:"ticket_granted_now,omitempty"`
	DoubleCatchUsedToday   int    `json:"double_catch_used_today"`
	DoubleCatchCap         int    `json:"double_catch_cap"`
	FreeRepairUsedToday    int    `json:"free_repair_used_today"`
	FreeRepairCap          int    `json:"free_repair_cap"`
	DoubleDailyUsedToday   int    `json:"double_daily_used_today"`
	DoubleDailyCap         int    `json:"double_daily_cap"`
	EmergencyBaitUsedToday int    `json:"emergency_bait_used_today"`
	EmergencyBaitCap       int    `json:"emergency_bait_cap"`
	VIPAdFree              bool   `json:"vip_ad_free"`
}

type IAPProduct struct {
	SKU           string `json:"sku"`
	Title         string `json:"title"`
	PriceIDR      int64  `json:"price_idr"`
	GrantDiamonds int64  `json:"grant_diamonds"`
	GrantTickets  int    `json:"grant_tickets"`
	GrantVIPDays  int    `json:"grant_vip_days"`
}

var GooglePlayCatalog = map[string]IAPProduct{
	"com.galatama.tickets_5": {
		SKU:          "com.galatama.tickets_5",
		Title:        "5 Tiket Turnamen Galatama",
		PriceIDR:     9000,
		GrantTickets: 5,
	},
	"com.galatama.starter_pack": {
		SKU:           "com.galatama.starter_pack",
		Title:         "Paket Pemula Anti-Zonk (80 Berlian + 3 Tiket)",
		PriceIDR:      15000,
		GrantDiamonds: 80,
		GrantTickets:  3,
	},
	"com.galatama.diamonds_60": {
		SKU:           "com.galatama.diamonds_60",
		Title:         "60 Berlian Galatama",
		PriceIDR:      15000,
		GrantDiamonds: 60,
	},
	"com.galatama.diamonds_330": {
		SKU:           "com.galatama.diamonds_330",
		Title:         "330 Berlian Galatama",
		PriceIDR:      75000,
		GrantDiamonds: 330,
	},
	"com.galatama.vip_monthly": {
		SKU:           "com.galatama.vip_monthly",
		Title:         "Kartu VIP Raja Empang (30 Hari + 100 Berlian)",
		PriceIDR:      49000,
		GrantDiamonds: 100,
		GrantVIPDays:  30,
	},
}

// ReceiptVerifier validates Google Play purchase tokens on the backend before granting premium currency.
type ReceiptVerifier interface {
	VerifyGooglePlayPurchase(ctx context.Context, productSKU, purchaseToken string) (externalOrderID string, err error)
}

// HMACReceiptVerifier provides server-side cryptographic signature verification for staging/automated tests when configured with a server-only secret.
// When secret is empty, unverified receipts are strictly rejected.
type HMACReceiptVerifier struct {
	ServerSecret string
}

func (v *HMACReceiptVerifier) VerifyGooglePlayPurchase(_ context.Context, productSKU, purchaseToken string) (string, error) {
	if v.ServerSecret == "" {
		return "", ErrReceiptVerification
	}
	trimmed := strings.TrimSpace(purchaseToken)
	lastDot := strings.LastIndex(trimmed, ".")
	if lastDot <= 0 || lastDot >= len(trimmed)-1 {
		return "", ErrReceiptVerification
	}
	orderID := trimmed[:lastDot]
	sigHex := trimmed[lastDot+1:]
	mac := hmac.New(sha256.New, []byte(v.ServerSecret))
	_, _ = mac.Write([]byte(orderID + ":" + productSKU))
	expected := hex.EncodeToString(mac.Sum(nil))
	if subtle.ConstantTimeCompare([]byte(sigHex), []byte(expected)) != 1 {
		return "", ErrReceiptVerification
	}
	return orderID, nil
}

// GooglePlayAndroidPublisherVerifier validates live Android purchases directly against Google Play's
// official AndroidPublisher v3 REST API using OAuth2 Service Account RS256 JWT authentication.
type GooglePlayAndroidPublisherVerifier struct {
	RequireAccountID bool
	PackageName      string
	ClientEmail      string
	PrivateKey       *rsa.PrivateKey
	TokenURL         string
	APIBaseURL       string
	HTTPClient       *http.Client
	mu               sync.Mutex
	cachedBearer     string
	bearerExpiry     time.Time
}

func NewGooglePlayVerifierFromServiceAccountJSON(packageName string, rawJSON []byte) (*GooglePlayAndroidPublisherVerifier, error) {
	var sa struct {
		ClientEmail string `json:"client_email"`
		PrivateKey  string `json:"private_key"`
		TokenURI    string `json:"token_uri"`
	}
	if err := json.Unmarshal(rawJSON, &sa); err != nil {
		return nil, fmt.Errorf("parse service account json: %w", err)
	}
	if sa.ClientEmail == "" || sa.PrivateKey == "" || strings.TrimSpace(packageName) == "" {
		return nil, errors.New("service account json missing client_email, private_key, or packageName")
	}
	block, _ := pem.Decode([]byte(sa.PrivateKey))
	if block == nil {
		return nil, errors.New("invalid PEM in service account private_key")
	}
	var rsaKey *rsa.PrivateKey
	if k8, err := x509.ParsePKCS8PrivateKey(block.Bytes); err == nil {
		var ok bool
		rsaKey, ok = k8.(*rsa.PrivateKey)
		if !ok {
			return nil, errors.New("service account private_key is not RSA")
		}
	} else if k1, err1 := x509.ParsePKCS1PrivateKey(block.Bytes); err1 == nil {
		rsaKey = k1
	} else {
		return nil, fmt.Errorf("parse RSA private key: %w", err)
	}
	tokURI := sa.TokenURI
	if tokURI == "" {
		tokURI = "https://oauth2.googleapis.com/token"
	}
	return &GooglePlayAndroidPublisherVerifier{
		PackageName: strings.TrimSpace(packageName),
		ClientEmail: sa.ClientEmail,
		PrivateKey:  rsaKey,
		TokenURL:    tokURI,
		APIBaseURL:  "https://androidpublisher.googleapis.com",
		HTTPClient:  &http.Client{Timeout: 8 * time.Second},
	}, nil
}

func (g *GooglePlayAndroidPublisherVerifier) signServiceAccountJWT(now time.Time) (string, error) {
	hdrJSON := `{"alg":"RS256","typ":"JWT"}`
	claims := map[string]any{
		"iss":   g.ClientEmail,
		"scope": "https://www.googleapis.com/auth/androidpublisher",
		"aud":   g.TokenURL,
		"iat":   now.Unix(),
		"exp":   now.Add(55 * time.Minute).Unix(),
	}
	claimsRaw, err := json.Marshal(claims)
	if err != nil {
		return "", err
	}
	enc := base64.RawURLEncoding
	unsigned := enc.EncodeToString([]byte(hdrJSON)) + "." + enc.EncodeToString(claimsRaw)
	digest := sha256.Sum256([]byte(unsigned))
	sig, err := rsa.SignPKCS1v15(rand.Reader, g.PrivateKey, crypto.SHA256, digest[:])
	if err != nil {
		return "", err
	}
	return unsigned + "." + enc.EncodeToString(sig), nil
}

func (g *GooglePlayAndroidPublisherVerifier) getAccessToken(ctx context.Context) (string, error) {
	g.mu.Lock()
	if g.cachedBearer != "" && time.Now().Before(g.bearerExpiry) {
		tok := g.cachedBearer
		g.mu.Unlock()
		return tok, nil
	}
	g.mu.Unlock()

	now := time.Now().UTC()
	assertion, err := g.signServiceAccountJWT(now)
	if err != nil {
		return "", err
	}
	form := url.Values{}
	form.Set("grant_type", "urn:ietf:params:oauth:grant-type:jwt-bearer")
	form.Set("assertion", assertion)

	req, err := http.NewRequestWithContext(ctx, http.MethodPost, g.TokenURL, strings.NewReader(form.Encode()))
	if err != nil {
		return "", err
	}
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")

	hc := g.HTTPClient
	if hc == nil {
		hc = &http.Client{Timeout: 8 * time.Second}
	}
	resp, err := hc.Do(req)
	if err != nil {
		return "", err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return "", ErrReceiptVerification
	}
	var tokResp struct {
		AccessToken string `json:"access_token"`
		ExpiresIn   int    `json:"expires_in"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&tokResp); err != nil || tokResp.AccessToken == "" {
		return "", ErrReceiptVerification
	}
	ttl := time.Duration(tokResp.ExpiresIn-60) * time.Second
	if ttl < time.Minute {
		ttl = 5 * time.Minute
	}
	g.mu.Lock()
	g.cachedBearer = tokResp.AccessToken
	g.bearerExpiry = time.Now().Add(ttl)
	g.mu.Unlock()
	return tokResp.AccessToken, nil
}

func (g *GooglePlayAndroidPublisherVerifier) VerifyGooglePlayPurchase(ctx context.Context, productSKU, purchaseToken string) (string, error) {
	return g.verifyForPlayer(ctx, productSKU, purchaseToken, "")
}
func (g *GooglePlayAndroidPublisherVerifier) verifyForPlayer(ctx context.Context, productSKU, purchaseToken, userID string) (string, error) {
	if g == nil || g.PrivateKey == nil || g.PackageName == "" || strings.TrimSpace(purchaseToken) == "" {
		return "", ErrReceiptVerification
	}
	bearer, err := g.getAccessToken(ctx)
	if err != nil {
		return "", ErrReceiptVerification
	}
	base := strings.TrimRight(g.APIBaseURL, "/")
	if base == "" {
		base = "https://androidpublisher.googleapis.com"
	}
	endpoint := fmt.Sprintf("%s/androidpublisher/v3/applications/%s/purchases/products/%s/tokens/%s",
		base,
		url.PathEscape(g.PackageName),
		url.PathEscape(strings.TrimSpace(productSKU)),
		url.PathEscape(strings.TrimSpace(purchaseToken)),
	)
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, endpoint, nil)
	if err != nil {
		return "", ErrReceiptVerification
	}
	req.Header.Set("Authorization", "Bearer "+bearer)

	hc := g.HTTPClient
	if hc == nil {
		hc = &http.Client{Timeout: 8 * time.Second}
	}
	resp, err := hc.Do(req)
	if err != nil {
		return "", ErrReceiptVerification
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return "", ErrReceiptVerification
	}
	var body struct {
		OrderID       string `json:"orderId"`
		AccountID     string `json:"obfuscatedExternalAccountId"`
		PurchaseState *int   `json:"purchaseState"` // 0 = Purchased, 1 = Canceled, 2 = Pending
	}
	if err := json.NewDecoder(resp.Body).Decode(&body); err != nil {
		return "", ErrReceiptVerification
	}
	if g.RequireAccountID {
		id := sha256.Sum256([]byte(userID))
		if userID == "" || body.AccountID != hex.EncodeToString(id[:]) {
			return "", ErrReceiptVerification
		}
	}
	if body.PurchaseState == nil || *body.PurchaseState != 0 || strings.TrimSpace(body.OrderID) == "" {
		return "", ErrReceiptVerification
	}
	return strings.TrimSpace(body.OrderID), nil
}

type MonetizationService struct {
	store           database.Store
	receiptVerifier ReceiptVerifier
	admobSecret     string
	admobPubKey     *ecdsa.PublicKey
	keyring         *AdMobKeys
}

func NewMonetizationService(store database.Store, verifier ReceiptVerifier, admobSecret string) *MonetizationService {
	if verifier == nil {
		verifier = &HMACReceiptVerifier{}
	}
	return &MonetizationService{store: store, receiptVerifier: verifier, admobSecret: admobSecret}
}

func (m *MonetizationService) daily(ctx context.Context, userID string) (*database.AdTicketStateRecord, error) {
	day := time.Now().UTC().Format(time.DateOnly)
	rec, err := m.store.LoadAdTicketState(ctx, userID)
	if err != nil && !errors.Is(err, database.ErrNotFound) {
		return nil, err
	}
	if rec == nil || rec.UTCDate != day {
		rec = &database.AdTicketStateRecord{UserID: userID, UTCDate: day}
	}
	return rec, nil
}

func (m *MonetizationService) GetAdTicketStatus(userID string) AdTicketStatus {
	today := time.Now().UTC().Format("2006-01-02")
	vipAdFree := false
	if m.store != nil && strings.TrimSpace(userID) != "" {
		lctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
		if prof, _, err := m.store.GetProfileAndCurrencies(lctx, userID); err == nil && prof != nil && prof.VIPTier > 0 {
			if prof.VIPExpiresAt == nil || prof.VIPExpiresAt.After(time.Now().UTC()) {
				vipAdFree = true
			}
		}
		cancel()
	}
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	st, err := m.daily(ctx, userID)
	if err != nil {
		return AdTicketStatus{UTCDate: today, VIPAdFree: vipAdFree}
	}
	rem := DailyMaxAdTickets - st.TicketsEarnedToday
	if rem < 0 {
		rem = 0
	}
	return AdTicketStatus{
		UTCDate:                today,
		AdsWatchedTowardNext:   st.WatchedTowardNext,
		AdsRequiredPerTicket:   AdsRequiredPerTicket,
		TicketsEarnedToday:     st.TicketsEarnedToday,
		DailyTicketCap:         DailyMaxAdTickets,
		RemainingTicketsToday:  rem,
		DoubleCatchUsedToday:   st.DoubleCatch,
		DoubleCatchCap:         DailyMaxDoubleCatch,
		FreeRepairUsedToday:    st.FreeRepair,
		FreeRepairCap:          DailyMaxFreeRepair,
		DoubleDailyUsedToday:   st.DoubleDaily,
		DoubleDailyCap:         DailyMaxDoubleDaily,
		EmergencyBaitUsedToday: st.EmergencyBait,
		EmergencyBaitCap:       DailyMaxEmergencyBait,
		VIPAdFree:              vipAdFree,
	}
}

// SetAdMobECDSAPublicKeyPEM configures production Google AdMob Server-Side Verification (ECDSA P-256 SHA-256).
func (m *MonetizationService) SetAdMobECDSAPublicKeyPEM(pemBytes string) error {
	trimmed := strings.TrimSpace(strings.ReplaceAll(pemBytes, "\\n", "\n"))
	if trimmed == "" {
		return nil
	}
	block, _ := pem.Decode([]byte(trimmed))
	if block == nil {
		return errors.New("invalid AdMob ECDSA public key PEM")
	}
	pub, err := x509.ParsePKIXPublicKey(block.Bytes)
	if err != nil {
		return fmt.Errorf("parse AdMob PKIX public key: %w", err)
	}
	ecPub, ok := pub.(*ecdsa.PublicKey)
	if !ok {
		return errors.New("AdMob public key is not ECDSA")
	}
	m.admobPubKey = ecPub
	return nil
}

func (m *MonetizationService) VerifyAndFulfillGooglePlay(
	ctx context.Context,
	userID, productSKU, purchaseToken string,
) (*database.PurchaseRecord, *database.Currencies, *database.PlayerProfile, error) {
	prod, ok := GooglePlayCatalog[strings.TrimSpace(productSKU)]
	if !ok {
		return nil, nil, nil, ErrUnknownIAPSKU
	}
	var orderID string
	var err error
	if google, ok := m.receiptVerifier.(*GooglePlayAndroidPublisherVerifier); ok {
		orderID, err = google.verifyForPlayer(ctx, prod.SKU, purchaseToken, userID)
	} else {
		orderID, err = m.receiptVerifier.VerifyGooglePlayPurchase(ctx, prod.SKU, purchaseToken)
	}
	if err != nil {
		return nil, nil, nil, err
	}

	tokSum := sha256.Sum256([]byte(purchaseToken))
	tokHash := hex.EncodeToString(tokSum[:])

	var grantMut *database.CurrencyMutation
	if prod.GrantDiamonds > 0 {
		grantMut = &database.CurrencyMutation{
			UserID:         userID,
			IdempotencyKey: "gplay_iap:" + orderID,
			Currency:       database.CurrencyDiamond,
			Delta:          prod.GrantDiamonds,
			Reason:         "google_play_iap",
			ReferenceType:  "order",
			ReferenceID:    orderID,
		}
	} else if prod.GrantTickets > 0 {
		grantMut = &database.CurrencyMutation{
			UserID:         userID,
			IdempotencyKey: "gplay_iap_tix:" + orderID,
			Currency:       database.CurrencyTicket,
			Delta:          int64(prod.GrantTickets),
			Reason:         "google_play_iap",
			ReferenceType:  "order",
			ReferenceID:    orderID,
		}
	}

	var pur *database.PurchaseRecord
	var curr *database.Currencies
	var prof *database.PlayerProfile
	err = m.store.WithPurchase(ctx, userID, func(ctx context.Context) error {
		var e error
		pur, curr, e = m.store.RecordVerifiedPurchase(ctx, database.PurchaseRecord{
			UserID: userID, StoreProvider: "google_play", ProductSKU: prod.SKU, ExternalOrderID: orderID,
			PurchaseTokenHash: tokHash, AmountMinorUnits: prod.PriceIDR * 100, CurrencyCode: "IDR",
		}, grantMut)
		if e != nil {
			return e
		}
		prof, _, e = m.store.GetProfileAndCurrencies(ctx, userID)
		if e != nil || pur.IdempotentReplay {
			return e
		}
		if prod.GrantDiamonds > 0 && prod.GrantTickets > 0 {
			_, curr, e = m.store.ApplyCurrencyMutation(ctx, database.CurrencyMutation{
				UserID: userID, IdempotencyKey: "gplay_iap_bonus_tix:" + orderID, Currency: database.CurrencyTicket,
				Delta: int64(prod.GrantTickets), Reason: "google_play_iap_bonus", ReferenceType: "order", ReferenceID: orderID})
			if e != nil {
				return e
			}
		}
		if prod.GrantVIPDays > 0 {
			base := time.Now().UTC()
			if prof.VIPExpiresAt != nil && prof.VIPExpiresAt.After(base) {
				base = *prof.VIPExpiresAt
			}
			prof, e = m.store.SetVIPStatus(ctx, userID, 1, base.AddDate(0, 0, prod.GrantVIPDays))
		}
		return e
	})
	if err != nil {
		return nil, nil, nil, err
	}
	return pur, curr, prof, nil
}

func decodeBase64Flexible(sig string) ([]byte, error) {
	s := strings.TrimSpace(sig)
	for _, enc := range []*base64.Encoding{base64.RawURLEncoding, base64.URLEncoding, base64.StdEncoding, base64.RawStdEncoding} {
		if b, err := enc.DecodeString(s); err == nil && len(b) > 0 {
			return b, nil
		}
	}
	return nil, ErrInvalidAdMobReward
}

// VerifyAdMobQueryURL validates an official Google AdMob SSV callback query string signed with ECDSA P-256 SHA-256.
// Per Google AdMob SSV specification, the signed message consists of all query parameters appearing before `&signature=`
// (UTF-8 decoded per Google's official SSV guide, with raw fallback for already-unencoded test queries).
func (m *MonetizationService) VerifyAdMobQueryURL(rawQuery string) error {
	if m.admobPubKey == nil && m.keyring == nil {
		return ErrInvalidAdMobReward
	}
	sigIdx := strings.Index(rawQuery, "&signature=")
	if sigIdx <= 0 {
		return ErrInvalidAdMobReward
	}
	rawSignedContent := rawQuery[:sigIdx]
	vals, err := url.ParseQuery(rawQuery)
	if err != nil {
		return ErrInvalidAdMobReward
	}
	key := m.admobPubKey
	if m.keyring != nil {
		parts := strings.Split(rawQuery[sigIdx+1:], "&")
		if len(parts) != 2 || !strings.HasPrefix(parts[1], "key_id=") {
			return ErrInvalidAdMobReward
		}
		for _, v := range vals {
			if len(v) != 1 {
				return ErrInvalidAdMobReward
			}
		}
		key, err = m.keyring.lookup(vals.Get("key_id"))
		if err != nil {
			return err
		}
	}
	sigBytes, err := decodeBase64Flexible(vals.Get("signature"))
	if err != nil {
		return ErrInvalidAdMobReward
	}
	// Try decoded content first (official Google AdMob SSV spec), then raw content
	if decoded, errU := url.QueryUnescape(rawSignedContent); errU == nil {
		dDec := sha256.Sum256([]byte(decoded))
		if ecdsa.VerifyASN1(key, dDec[:], sigBytes) {
			return nil
		}
	}
	dRaw := sha256.Sum256([]byte(rawSignedContent))
	if ecdsa.VerifyASN1(key, dRaw[:], sigBytes) {
		return nil
	}
	return ErrInvalidAdMobReward
}

// VerifyAndFulfillAdMobSSV verifies a server-signed AdMob Rewarded Video callback (supporting production ECDSA P-256
// and staging HMAC-SHA256) and prevents replay via external_order_id uniqueness.
func (m *MonetizationService) VerifyAndFulfillAdMobSSV(
	ctx context.Context,
	userID, transactionID, rewardType, signature string,
) (*database.PurchaseRecord, *database.Currencies, error) {
	return m.VerifyAndFulfillAdMobSSVWithQuery(ctx, userID, transactionID, rewardType, signature, "")
}

func (m *MonetizationService) VerifyAndFulfillAdMobSSVWithQuery(
	ctx context.Context,
	userID, transactionID, rewardType, signature, rawQuery string,
) (*database.PurchaseRecord, *database.Currencies, error) {
	if strings.TrimSpace(userID) == "" || strings.TrimSpace(transactionID) == "" {
		return nil, nil, ErrInvalidAdMobReward
	}

	verified := false
	canonicalMsg := userID + ":" + transactionID + ":" + rewardType
	if m.keyring != nil {
		if err := m.VerifyAdMobQueryURL(rawQuery); err != nil {
			return nil, nil, err
		}
		q, _ := url.ParseQuery(rawQuery)
		if q.Get("user_id") != userID || q.Get("transaction_id") != transactionID || q.Get("custom_data") != rewardType {
			return nil, nil, ErrInvalidAdMobReward
		}
		verified = true
	} else if m.admobPubKey != nil {
		if rawQuery != "" && m.VerifyAdMobQueryURL(rawQuery) == nil {
			verified = true
		} else if sigBytes, err := decodeBase64Flexible(signature); err == nil {
			digest := sha256.Sum256([]byte(canonicalMsg))
			if ecdsa.VerifyASN1(m.admobPubKey, digest[:], sigBytes) {
				verified = true
			}
		}
	}
	if !verified && m.admobSecret != "" {
		mac := hmac.New(sha256.New, []byte(m.admobSecret))
		_, _ = mac.Write([]byte(canonicalMsg))
		expected := hex.EncodeToString(mac.Sum(nil))
		if subtle.ConstantTimeCompare([]byte(strings.TrimSpace(signature)), []byte(expected)) == 1 {
			verified = true
		}
	}
	if !verified {
		return nil, nil, ErrInvalidAdMobReward
	}

	baseRewardType := strings.TrimSpace(rewardType)
	rewardParam := ""
	if idx := strings.IndexByte(baseRewardType, ':'); idx > 0 {
		rewardParam = strings.TrimSpace(baseRewardType[idx+1:])
		baseRewardType = strings.TrimSpace(baseRewardType[:idx])
	}

	orderID := "admob:" + transactionID
	tokSum := sha256.Sum256([]byte(orderID + ":" + signature))

	order := database.PurchaseRecord{
		UserID: userID, StoreProvider: "admob_ssv", ProductSKU: "admob_reward_" + baseRewardType,
		ExternalOrderID: orderID, PurchaseTokenHash: hex.EncodeToString(tokSum[:]), CurrencyCode: "IDR",
	}
	var pur *database.PurchaseRecord
	var curr *database.Currencies
	err := m.store.WithPurchase(ctx, userID, func(ctx context.Context) error {
		exists, e := m.store.HasPurchaseOrder(ctx, orderID)
		if e != nil {
			return e
		}
		if exists {
			pur, curr, e = m.store.RecordVerifiedPurchase(ctx, order, nil)
			return e
		}
		st, e := m.daily(ctx, userID)
		if e != nil {
			return e
		}
		grant := &database.CurrencyMutation{UserID: userID, IdempotencyKey: orderID, Currency: database.CurrencyGold,
			Reason: "admob_" + baseRewardType, ReferenceType: "admob_tx", ReferenceID: transactionID}
		switch baseRewardType {
		case "ticket_progress":
			if st.TicketsEarnedToday >= DailyMaxAdTickets {
				return ErrAdDailyCapReached
			}
			st.WatchedTowardNext++
			if st.WatchedTowardNext >= AdsRequiredPerTicket {
				st.WatchedTowardNext = 0
				st.TicketsEarnedToday++
				grant.Currency = database.CurrencyTicket
				grant.Delta = 1
				grant.Reason = "admob_2x_ticket_reward"
			}
		case "double_catch_gold":
			if st.DoubleCatch >= DailyMaxDoubleCatch {
				return ErrAdDailyCapReached
			}
			catches, err := m.store.ListRecentCatches(ctx, userID, 8)
			if err != nil {
				return err
			}
			grant.Delta = 100
			matched := false
			for _, c := range catches {
				if c.IsValidCatch && (rewardParam == "" || c.ID == rewardParam || c.EncounterID == rewardParam) {
					if c.GoldAwarded > 0 {
						grant.Delta = min(600, max(40, c.GoldAwarded))
					}
					rewardParam = c.ID
					matched = true
					break
				}
			}
			if !matched && m.keyring != nil {
				return ErrInvalidAdMobReward
			}
			if rewardParam != "" {
				ok, err := m.store.ClaimAdCatch(ctx, userID, rewardParam)
				if err != nil {
					return err
				}
				if !ok {
					return ErrAdCatchAlreadyDoubled
				}
			}
			st.DoubleCatch++
		case "free_rod_repair":
			if st.FreeRepair >= DailyMaxFreeRepair {
				return ErrAdDailyCapReached
			}
			if rewardParam == "" {
				prof, _, err := m.store.GetProfileAndCurrencies(ctx, userID)
				if err != nil {
					return err
				}
				rewardParam = prof.EquippedRodID
			}
			// Both stores clamp to the equipment's maximum durability.
			if _, err := m.store.AdjustEquipmentDurability(ctx, userID, rewardParam, 1000000); err != nil {
				return err
			}
			st.FreeRepair++
		case "double_daily_reward":
			if st.DoubleDaily >= DailyMaxDoubleDaily {
				return ErrAdDailyCapReached
			}
			st.DoubleDaily++
			grant.Delta = 150
		case "emergency_bait_pack":
			if st.EmergencyBait >= DailyMaxEmergencyBait {
				return ErrAdDailyCapReached
			}
			for _, item := range []struct {
				id  string
				qty int
			}{{"ing_pelet_halus", 2}, {"ing_tepung_pengikat", 1}, {"ing_essen_lele", 1}} {
				if _, err := m.store.AdjustInventoryItem(ctx, userID, "bait_ingredient", item.id, item.qty, nil); err != nil {
					return err
				}
			}
			st.EmergencyBait++
		default:
			// Legacy local fixtures are not production AdMob placements.
			if m.keyring != nil {
				return ErrInvalidAdMobReward
			}
			grant.Delta = 75
			if baseRewardType == "ticket" {
				grant.Currency = database.CurrencyTicket
				grant.Delta = 1
			}
		}
		if grant.Delta == 0 {
			grant = nil
		}
		pur, curr, e = m.store.RecordVerifiedPurchase(ctx, order, grant)
		if e != nil {
			return e
		}
		return m.store.SaveAdTicketState(ctx, *st)
	})
	if err != nil {
		return nil, nil, err
	}
	return pur, curr, nil
}
