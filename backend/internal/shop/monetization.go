package shop

import (
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/hex"
	"errors"
	"strings"
	"time"

	"galatama/backend/internal/database"
)

var (
	ErrUnknownIAPSKU       = errors.New("unknown google play product sku")
	ErrReceiptVerification = errors.New("receipt signature or store verification failed")
	ErrInvalidAdMobReward  = errors.New("invalid admob ssv signature or transaction")
)

type IAPProduct struct {
	SKU            string `json:"sku"`
	Title          string `json:"title"`
	PriceIDR       int64  `json:"price_idr"`
	GrantDiamonds  int64  `json:"grant_diamonds"`
	GrantVIPDays   int    `json:"grant_vip_days"`
}

var GooglePlayCatalog = map[string]IAPProduct{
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
	// Expected signed test token format: "<orderID>.<hmac_hex(orderID:productSKU)>"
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

type MonetizationService struct {
	store           database.Store
	receiptVerifier ReceiptVerifier
	admobSecret     string
}

func NewMonetizationService(store database.Store, verifier ReceiptVerifier, admobSecret string) *MonetizationService {
	if verifier == nil {
		verifier = &HMACReceiptVerifier{}
	}
	return &MonetizationService{
		store:           store,
		receiptVerifier: verifier,
		admobSecret:     admobSecret,
	}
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

	var prof *database.PlayerProfile
	if prod.GrantVIPDays > 0 {
		prof, err = m.store.SetVIPStatus(ctx, userID, 1, time.Now().UTC().Add(time.Duration(prod.GrantVIPDays)*24*time.Hour))
		if err != nil {
			return pur, curr, nil, err
		}
	} else {
		prof, _, _ = m.store.GetProfileAndCurrencies(ctx, userID)
	}
	return pur, curr, prof, nil
}

// VerifyAndFulfillAdMobSSV verifies a server-signed AdMob Rewarded Video callback and prevents replay via external_order_id uniqueness.
func (m *MonetizationService) VerifyAndFulfillAdMobSSV(
	ctx context.Context,
	userID, transactionID, rewardType, signature string,
) (*database.PurchaseRecord, *database.Currencies, error) {
	if m.admobSecret == "" || strings.TrimSpace(transactionID) == "" {
		return nil, nil, ErrInvalidAdMobReward
	}
	mac := hmac.New(sha256.New, []byte(m.admobSecret))
	_, _ = mac.Write([]byte(userID + ":" + transactionID + ":" + rewardType))
	expected := hex.EncodeToString(mac.Sum(nil))
	if subtle.ConstantTimeCompare([]byte(strings.TrimSpace(signature)), []byte(expected)) != 1 {
		return nil, nil, ErrInvalidAdMobReward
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
