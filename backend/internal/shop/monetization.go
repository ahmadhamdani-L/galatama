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
	ErrAdDailyCapReached   = errors.New("daily rewarded ad limit reached")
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
	utcDate                string
	watchedTowardNext      int
	ticketsEarnedToday     int
	doubleCatchUsedToday   int
	freeRepairUsedToday    int
	doubleDailyUsedToday   int
	emergencyBaitUsedToday int
}

type MonetizationService struct {
	store           database.Store
	receiptVerifier ReceiptVerifier
	admobSecret     string
	admobPubKey     *ecdsa.PublicKey
	adMu            sync.Mutex
	adDaily         map[string]*adUserDaily
	seenAdTx        map[string]bool
	doubledCatches  map[string]bool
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
		doubledCatches:  make(map[string]bool),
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
		st.doubleCatchUsedToday = 0
		st.freeRepairUsedToday = 0
		st.doubleDailyUsedToday = 0
		st.emergencyBaitUsedToday = 0
	}
	return st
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
	m.adMu.Lock()
	defer m.adMu.Unlock()
	st := m.getOrLoadAdDailyLocked(userID, today)
	rem := DailyMaxAdTickets - st.ticketsEarnedToday
	if rem < 0 {
		rem = 0
	}
	return AdTicketStatus{
		UTCDate:                today,
		AdsWatchedTowardNext:   st.watchedTowardNext,
		AdsRequiredPerTicket:   AdsRequiredPerTicket,
		TicketsEarnedToday:     st.ticketsEarnedToday,
		DailyTicketCap:         DailyMaxAdTickets,
		RemainingTicketsToday:  rem,
		DoubleCatchUsedToday:   st.doubleCatchUsedToday,
		DoubleCatchCap:         DailyMaxDoubleCatch,
		FreeRepairUsedToday:    st.freeRepairUsedToday,
		FreeRepairCap:          DailyMaxFreeRepair,
		DoubleDailyUsedToday:   st.doubleDailyUsedToday,
		DoubleDailyCap:         DailyMaxDoubleDaily,
		EmergencyBaitUsedToday: st.emergencyBaitUsedToday,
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
// Per Google AdMob SSV specification, the signed message consists of all query parameters appearing before `&signature=`
// (UTF-8 decoded per Google's official SSV guide, with raw fallback for already-unencoded test queries).
func (m *MonetizationService) VerifyAdMobQueryURL(rawQuery string) error {
	if m.admobPubKey == nil {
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
	sigBytes, err := decodeBase64Flexible(vals.Get("signature"))
	if err != nil {
		return ErrInvalidAdMobReward
	}
	// Try decoded content first (official Google AdMob SSV spec), then raw content
	if decoded, errU := url.QueryUnescape(rawSignedContent); errU == nil {
		dDec := sha256.Sum256([]byte(decoded))
		if ecdsa.VerifyASN1(m.admobPubKey, dDec[:], sigBytes) {
			return nil
		}
	}
	dRaw := sha256.Sum256([]byte(rawSignedContent))
	if ecdsa.VerifyASN1(m.admobPubKey, dRaw[:], sigBytes) {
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

	baseRewardType := strings.TrimSpace(rewardType)
	rewardParam := ""
	if idx := strings.IndexByte(baseRewardType, ':'); idx > 0 {
		rewardParam = strings.TrimSpace(baseRewardType[idx+1:])
		baseRewardType = strings.TrimSpace(baseRewardType[:idx])
	}

	today := time.Now().UTC().Format("2006-01-02")
	orderID := "admob:" + transactionID
	tokSum := sha256.Sum256([]byte(orderID + ":" + signature))

	// Helper check for idempotent replay before mutating daily caps
	isAlreadySeen := func() bool {
		m.adMu.Lock()
		defer m.adMu.Unlock()
		if m.seenAdTx[orderID] {
			return true
		}
		if m.store != nil {
			if exists, errEx := m.store.HasPurchaseOrder(ctx, orderID); errEx == nil && exists {
				m.seenAdTx[orderID] = true
				return true
			}
		}
		return false
	}

	// 1. 2x Rewarded Ad -> 1 Tournament Ticket flow with daily anti-abuse cap
	if baseRewardType == "ticket_progress" {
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
				UserID:           userID,
				StoreProvider:    "admob_ssv",
				ProductSKU:       "admob_reward_ticket_progress",
				ExternalOrderID:  orderID,
				IdempotentReplay: true,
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

	// 2. 2x Catch Gold on Weigh-In Card (server-authoritative based on player's verified catch)
	if baseRewardType == "double_catch_gold" {
		if isAlreadySeen() {
			_, curr, _ := m.store.GetProfileAndCurrencies(ctx, userID)
			return &database.PurchaseRecord{
				UserID:           userID,
				StoreProvider:    "admob_ssv",
				ProductSKU:       "admob_reward_double_catch_gold",
				ExternalOrderID:  orderID,
				IdempotentReplay: true,
			}, curr, nil
		}
		m.adMu.Lock()
		if rewardParam != "" && m.doubledCatches[userID+":"+rewardParam] {
			m.adMu.Unlock()
			return nil, nil, ErrAdCatchAlreadyDoubled
		}
		st := m.getOrLoadAdDailyLocked(userID, today)
		if st.doubleCatchUsedToday >= DailyMaxDoubleCatch {
			m.adMu.Unlock()
			return nil, nil, ErrAdDailyCapReached
		}
		m.seenAdTx[orderID] = true
		if rewardParam != "" {
			m.doubledCatches[userID+":"+rewardParam] = true
		}
		st.doubleCatchUsedToday++
		m.adMu.Unlock()

		var bonusGold int64 = 100
		if catches, errC := m.store.ListRecentCatches(ctx, userID, 8); errC == nil {
			for _, c := range catches {
				if !c.IsValidCatch {
					continue
				}
				if rewardParam == "" || c.ID == rewardParam || c.EncounterID == rewardParam {
					if c.GoldAwarded > 0 {
						bonusGold = c.GoldAwarded
					}
					break
				}
			}
		}
		if bonusGold < 40 {
			bonusGold = 40
		}
		if bonusGold > 600 {
			bonusGold = 600
		}
		grantMut := &database.CurrencyMutation{
			UserID:         userID,
			IdempotencyKey: orderID,
			Currency:       database.CurrencyGold,
			Delta:          bonusGold,
			Reason:         "admob_double_catch_gold",
			ReferenceType:  "admob_tx",
			ReferenceID:    transactionID,
		}
		return m.store.RecordVerifiedPurchase(ctx, database.PurchaseRecord{
			UserID:            userID,
			StoreProvider:     "admob_ssv",
			ProductSKU:        "admob_reward_double_catch_gold",
			ExternalOrderID:   orderID,
			PurchaseTokenHash: hex.EncodeToString(tokSum[:]),
			AmountMinorUnits:  0,
			CurrencyCode:      "IDR",
		}, grantMut)
	}

	// 3. Free 100% Rod / Tackle Repair via Rewarded Video
	if baseRewardType == "free_rod_repair" {
		if isAlreadySeen() {
			_, curr, _ := m.store.GetProfileAndCurrencies(ctx, userID)
			return &database.PurchaseRecord{
				UserID:           userID,
				StoreProvider:    "admob_ssv",
				ProductSKU:       "admob_reward_free_rod_repair",
				ExternalOrderID:  orderID,
				IdempotentReplay: true,
			}, curr, nil
		}
		m.adMu.Lock()
		st := m.getOrLoadAdDailyLocked(userID, today)
		if st.freeRepairUsedToday >= DailyMaxFreeRepair {
			m.adMu.Unlock()
			return nil, nil, ErrAdDailyCapReached
		}
		m.seenAdTx[orderID] = true
		st.freeRepairUsedToday++
		m.adMu.Unlock()

		targetEqID := rewardParam
		if targetEqID == "" {
			if prof, _, errP := m.store.GetProfileAndCurrencies(ctx, userID); errP == nil && prof != nil {
				targetEqID = prof.EquippedRodID
			}
		}
		if targetEqID != "" {
			if catalog, errCat := m.store.ListEquipmentCatalog(ctx); errCat == nil {
				maxDur := 100
				for _, item := range catalog {
					if item.ID == targetEqID {
						maxDur = item.DurabilityMax
						break
					}
				}
				if owned, errOwn := m.store.ListOwnedEquipment(ctx, userID); errOwn == nil {
					for _, o := range owned {
						if o.EquipmentID == targetEqID && o.DurabilityCurrent < maxDur {
							_, _ = m.store.AdjustEquipmentDurability(ctx, userID, targetEqID, maxDur-o.DurabilityCurrent)
							break
						}
					}
				}
			}
		}
		return m.store.RecordVerifiedPurchase(ctx, database.PurchaseRecord{
			UserID:            userID,
			StoreProvider:     "admob_ssv",
			ProductSKU:        "admob_reward_free_rod_repair",
			ExternalOrderID:   orderID,
			PurchaseTokenHash: hex.EncodeToString(tokSum[:]),
			AmountMinorUnits:  0,
			CurrencyCode:      "IDR",
		}, nil)
	}

	// 4. 2x Daily Check-In / Quest Bonus Gold
	if baseRewardType == "double_daily_reward" {
		if isAlreadySeen() {
			_, curr, _ := m.store.GetProfileAndCurrencies(ctx, userID)
			return &database.PurchaseRecord{
				UserID:           userID,
				StoreProvider:    "admob_ssv",
				ProductSKU:       "admob_reward_double_daily_reward",
				ExternalOrderID:  orderID,
				IdempotentReplay: true,
			}, curr, nil
		}
		m.adMu.Lock()
		st := m.getOrLoadAdDailyLocked(userID, today)
		if st.doubleDailyUsedToday >= DailyMaxDoubleDaily {
			m.adMu.Unlock()
			return nil, nil, ErrAdDailyCapReached
		}
		m.seenAdTx[orderID] = true
		st.doubleDailyUsedToday++
		m.adMu.Unlock()

		grantMut := &database.CurrencyMutation{
			UserID:         userID,
			IdempotencyKey: orderID,
			Currency:       database.CurrencyGold,
			Delta:          150,
			Reason:         "admob_double_daily_reward",
			ReferenceType:  "admob_tx",
			ReferenceID:    transactionID,
		}
		return m.store.RecordVerifiedPurchase(ctx, database.PurchaseRecord{
			UserID:            userID,
			StoreProvider:     "admob_ssv",
			ProductSKU:        "admob_reward_double_daily_reward",
			ExternalOrderID:   orderID,
			PurchaseTokenHash: hex.EncodeToString(tokSum[:]),
			AmountMinorUnits:  0,
			CurrencyCode:      "IDR",
		}, grantMut)
	}

	// 5. Emergency Bait Ingredients Pack (+2 Pelet, +1 Tepung, +1 Essen Lele)
	if baseRewardType == "emergency_bait_pack" {
		if isAlreadySeen() {
			_, curr, _ := m.store.GetProfileAndCurrencies(ctx, userID)
			return &database.PurchaseRecord{
				UserID:           userID,
				StoreProvider:    "admob_ssv",
				ProductSKU:       "admob_reward_emergency_bait_pack",
				ExternalOrderID:  orderID,
				IdempotentReplay: true,
			}, curr, nil
		}
		m.adMu.Lock()
		st := m.getOrLoadAdDailyLocked(userID, today)
		if st.emergencyBaitUsedToday >= DailyMaxEmergencyBait {
			m.adMu.Unlock()
			return nil, nil, ErrAdDailyCapReached
		}
		m.seenAdTx[orderID] = true
		st.emergencyBaitUsedToday++
		m.adMu.Unlock()

		pur, curr, err := m.store.RecordVerifiedPurchase(ctx, database.PurchaseRecord{
			UserID:            userID,
			StoreProvider:     "admob_ssv",
			ProductSKU:        "admob_reward_emergency_bait_pack",
			ExternalOrderID:   orderID,
			PurchaseTokenHash: hex.EncodeToString(tokSum[:]),
			AmountMinorUnits:  0,
			CurrencyCode:      "IDR",
		}, nil)
		if err != nil {
			return nil, nil, err
		}
		if !pur.IdempotentReplay {
			_, _ = m.store.AdjustInventoryItem(ctx, userID, "bait_ingredient", "ing_pelet_halus", 2, nil)
			_, _ = m.store.AdjustInventoryItem(ctx, userID, "bait_ingredient", "ing_tepung_pengikat", 1, nil)
			_, _ = m.store.AdjustInventoryItem(ctx, userID, "bait_ingredient", "ing_essen_lele", 1, nil)
		}
		return pur, curr, nil
	}

	curType := database.CurrencyGold
	var delta int64 = 75
	if baseRewardType == "ticket" {
		curType = database.CurrencyTicket
		delta = 1
	}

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
		ProductSKU:        "admob_reward_" + baseRewardType,
		ExternalOrderID:   orderID,
		PurchaseTokenHash: hex.EncodeToString(tokSum[:]),
		AmountMinorUnits:  0,
		CurrencyCode:      "IDR",
	}, grantMut)
}
