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
	ErrUnknownIAPSKU       = errors.New("unknown google play product sku")
	ErrReceiptVerification = errors.New("receipt signature or store verification failed")
	ErrInvalidAdMobReward  = errors.New("invalid admob ssv signature or transaction")
	ErrAdDailyCapReached   = errors.New("daily rewarded ad ticket limit reached")
)

const (
	AdsRequiredPerTicket = 2
	DailyMaxAdTickets    = 6 // Max 6 ad-earned tickets (12 ads) per UTC day to protect economy
)

type AdTicketStatus struct {
	UTCDate               string `json:"utc_date"`
	AdsWatchedTowardNext  int    `json:"ads_watched_toward_next"`
	AdsRequiredPerTicket  int    `json:"ads_required_per_ticket"`
	TicketsEarnedToday    int    `json:"tickets_earned_today"`
	DailyTicketCap        int    `json:"daily_ticket_cap"`
	RemainingTicketsToday int    `json:"remaining_tickets_today"`
	TicketGrantedNow      bool   `json:"ticket_granted_now,omitempty"`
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
	PackageName  string
	ClientEmail  string
	PrivateKey   *rsa.PrivateKey
	TokenURL     string
	APIBaseURL   string
	HTTPClient   *http.Client
	mu           sync.Mutex
	cachedBearer string
	bearerExpiry time.Time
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
		PurchaseState int    `json:"purchaseState"` // 0 = Purchased, 1 = Canceled, 2 = Pending
	}
	if err := json.NewDecoder(resp.Body).Decode(&body); err != nil {
		return "", ErrReceiptVerification
	}
	if body.PurchaseState != 0 || strings.TrimSpace(body.OrderID) == "" {
		return "", ErrReceiptVerification
	}
	return strings.TrimSpace(body.OrderID), nil
}

type adUserDaily struct {
	utcDate            string
	watchedTowardNext  int
	ticketsEarnedToday int
}

type MonetizationService struct {
	store           database.Store
	receiptVerifier ReceiptVerifier
	admobSecret     string
	admobPubKey     *ecdsa.PublicKey
	adMu            sync.Mutex
	adDaily         map[string]*adUserDaily
	seenAdTx        map[string]bool
}

func NewMonetizationService(store database.Store, verifier ReceiptVerifier, admobSecret string) *MonetizationService {
	if verifier == nil {
		verifier = &HMACReceiptVerifier{}
	}
	return &MonetizationService{
		store:           store,
		receiptVerifier: verifier,
		admobSecret:     admobSecret,
		adDaily:         make(map[string]*adUserDaily),
		seenAdTx:        make(map[string]bool),
	}
}

func (m *MonetizationService) getOrLoadAdDailyLocked(userID, today string) *adUserDaily {
	st, ok := m.adDaily[userID]
	if !ok {
		st = &adUserDaily{utcDate: today}
		if m.store != nil {
			lctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
			if persisted, err := m.store.LoadAdTicketState(lctx, userID); err == nil && persisted != nil && persisted.UTCDate == today {
				st.utcDate = persisted.UTCDate
				st.watchedTowardNext = persisted.WatchedTowardNext
				st.ticketsEarnedToday = persisted.TicketsEarnedToday
			}
			cancel()
		}
		m.adDaily[userID] = st
	}
	if st.utcDate != today {
		st.utcDate = today
		st.watchedTowardNext = 0
		st.ticketsEarnedToday = 0
	}
	return st
}

func (m *MonetizationService) GetAdTicketStatus(userID string) AdTicketStatus {
	today := time.Now().UTC().Format("2006-01-02")
	m.adMu.Lock()
	defer m.adMu.Unlock()
	st := m.getOrLoadAdDailyLocked(userID, today)
	rem := DailyMaxAdTickets - st.ticketsEarnedToday
	if rem < 0 {
		rem = 0
	}
	return AdTicketStatus{
		UTCDate:               today,
		AdsWatchedTowardNext:  st.watchedTowardNext,
		AdsRequiredPerTicket:  AdsRequiredPerTicket,
		TicketsEarnedToday:    st.ticketsEarnedToday,
		DailyTicketCap:        DailyMaxAdTickets,
		RemainingTicketsToday: rem,
	}
}

// SetAdMobECDSAPublicKeyPEM configures production Google AdMob Server-Side Verification (ECDSA P-256 SHA-256).
func (m *MonetizationService) SetAdMobECDSAPublicKeyPEM(pemBytes string) error {
	trimmed := strings.TrimSpace(pemBytes)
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
	orderID, err := m.receiptVerifier.VerifyGooglePlayPurchase(ctx, prod.SKU, purchaseToken)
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

	pur, curr, err := m.store.RecordVerifiedPurchase(ctx, database.PurchaseRecord{
		UserID:            userID,
		StoreProvider:     "google_play",
		ProductSKU:        prod.SKU,
		ExternalOrderID:   orderID,
		PurchaseTokenHash: tokHash,
		AmountMinorUnits:  prod.PriceIDR * 100,
		CurrencyCode:      "IDR",
	}, grantMut)
	if err != nil {
		return nil, nil, nil, err
	}
	// If product grants BOTH diamonds and tickets (e.g. Starter Pack), grant tickets idempotently too!
	if prod.GrantDiamonds > 0 && prod.GrantTickets > 0 {
		if _, c2, errT := m.store.ApplyCurrencyMutation(ctx, database.CurrencyMutation{
			UserID:         userID,
			IdempotencyKey: "gplay_iap_bonus_tix:" + orderID,
			Currency:       database.CurrencyTicket,
			Delta:          int64(prod.GrantTickets),
			Reason:         "google_play_iap_bonus",
			ReferenceType:  "order",
			ReferenceID:    orderID,
		}); errT == nil && c2 != nil {
			curr = c2
		}
	}

	var prof *database.PlayerProfile
	if prod.GrantVIPDays > 0 && !pur.IdempotentReplay {
		now := time.Now().UTC()
		base := now
		if curProf, _, errP := m.store.GetProfileAndCurrencies(ctx, userID); errP == nil && curProf != nil && curProf.VIPExpiresAt != nil && curProf.VIPExpiresAt.After(base) {
			base = *curProf.VIPExpiresAt
		}
		prof, err = m.store.SetVIPStatus(ctx, userID, 1, base.Add(time.Duration(prod.GrantVIPDays)*24*time.Hour))
		if err != nil {
			return pur, curr, nil, err
		}
	} else {
		prof, _, _ = m.store.GetProfileAndCurrencies(ctx, userID)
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
// Per Google AdMob SSV specification, the signed message consists of all query parameters appearing before `&signature=`.
func (m *MonetizationService) VerifyAdMobQueryURL(rawQuery string) error {
	if m.admobPubKey == nil {
		return ErrInvalidAdMobReward
	}
	sigIdx := strings.Index(rawQuery, "&signature=")
	if sigIdx <= 0 {
		return ErrInvalidAdMobReward
	}
	signedContent := rawQuery[:sigIdx]
	vals, err := url.ParseQuery(rawQuery)
	if err != nil {
		return ErrInvalidAdMobReward
	}
	sigBytes, err := decodeBase64Flexible(vals.Get("signature"))
	if err != nil {
		return ErrInvalidAdMobReward
	}
	digest := sha256.Sum256([]byte(signedContent))
	if !ecdsa.VerifyASN1(m.admobPubKey, digest[:], sigBytes) {
		return ErrInvalidAdMobReward
	}
	return nil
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
	if m.admobPubKey != nil {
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

	// New 2x Rewarded Ad -> 1 Tournament Ticket flow with daily anti-abuse cap!
	if rewardType == "ticket_progress" {
		today := time.Now().UTC().Format("2006-01-02")
		orderID := "admob:" + transactionID
		tokSum := sha256.Sum256([]byte(orderID + ":" + signature))

		m.adMu.Lock()
		seen := m.seenAdTx[orderID]
		if !seen && m.store != nil {
			if exists, errEx := m.store.HasPurchaseOrder(ctx, orderID); errEx == nil && exists {
				seen = true
				m.seenAdTx[orderID] = true
			}
		}
		if seen {
			m.adMu.Unlock()
			_, curr, _ := m.store.GetProfileAndCurrencies(ctx, userID)
			return &database.PurchaseRecord{
				UserID:          userID,
				StoreProvider:   "admob_ssv",
				ProductSKU:      "admob_reward_ticket_progress",
				ExternalOrderID: orderID,
			}, curr, nil
		}
		st := m.getOrLoadAdDailyLocked(userID, today)
		if st.ticketsEarnedToday >= DailyMaxAdTickets {
			m.adMu.Unlock()
			return nil, nil, ErrAdDailyCapReached
		}
		m.seenAdTx[orderID] = true
		st.watchedTowardNext++
		grantNow := false
		if st.watchedTowardNext >= AdsRequiredPerTicket {
			st.watchedTowardNext = 0
			st.ticketsEarnedToday++
			grantNow = true
		}
		adRec := database.AdTicketStateRecord{
			UserID:             userID,
			UTCDate:            st.utcDate,
			WatchedTowardNext:  st.watchedTowardNext,
			TicketsEarnedToday: st.ticketsEarnedToday,
		}
		m.adMu.Unlock()

		if m.store != nil {
			_ = m.store.SaveAdTicketState(ctx, adRec)
		}

		var grantMut *database.CurrencyMutation
		if grantNow {
			grantMut = &database.CurrencyMutation{
				UserID:         userID,
				IdempotencyKey: orderID,
				Currency:       database.CurrencyTicket,
				Delta:          1,
				Reason:         "admob_2x_ticket_reward",
				ReferenceType:  "admob_tx",
				ReferenceID:    transactionID,
			}
		}
		return m.store.RecordVerifiedPurchase(ctx, database.PurchaseRecord{
			UserID:            userID,
			StoreProvider:     "admob_ssv",
			ProductSKU:        "admob_reward_ticket_progress",
			ExternalOrderID:   orderID,
			PurchaseTokenHash: hex.EncodeToString(tokSum[:]),
			AmountMinorUnits:  0,
			CurrencyCode:      "IDR",
		}, grantMut)
	}

	curType := database.CurrencyGold
	var delta int64 = 75
	if rewardType == "ticket" {
		curType = database.CurrencyTicket
		delta = 1
	}

	orderID := "admob:" + transactionID
	tokSum := sha256.Sum256([]byte(orderID + ":" + signature))
	grantMut := &database.CurrencyMutation{
		UserID:         userID,
		IdempotencyKey: orderID,
		Currency:       curType,
		Delta:          delta,
		Reason:         "admob_rewarded_ssv",
		ReferenceType:  "admob_tx",
		ReferenceID:    transactionID,
	}

	return m.store.RecordVerifiedPurchase(ctx, database.PurchaseRecord{
		UserID:            userID,
		StoreProvider:     "admob_ssv",
		ProductSKU:        "admob_reward_" + rewardType,
		ExternalOrderID:   orderID,
		PurchaseTokenHash: hex.EncodeToString(tokSum[:]),
		AmountMinorUnits:  0,
		CurrencyCode:      "IDR",
	}, grantMut)
}
