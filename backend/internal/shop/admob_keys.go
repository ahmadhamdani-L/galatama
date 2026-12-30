package shop

import (
	"crypto/ecdsa"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"sync"
	"time"
)

// Refresh by key ID on demand. Never use a stale key after 24 hours.
type AdMobKeys struct {
	mu            sync.Mutex
	keys          map[string]*ecdsa.PublicKey
	loaded, retry time.Time
	endpoint      string
}

func (m *MonetizationService) UseGoogleAdMobKeys() {
	m.keyring = &AdMobKeys{endpoint: "https://www.gstatic.com/admob/reward/verifier-keys.json"}
}
func (k *AdMobKeys) lookup(id string) (*ecdsa.PublicKey, error) {
	if id == "" {
		return nil, ErrInvalidAdMobReward
	}
	k.mu.Lock()
	defer k.mu.Unlock()
	now := time.Now()
	old := k.keys[id]
	if now.Sub(k.loaded) >= 24*time.Hour {
		old = nil
	}
	if old != nil && now.Sub(k.loaded) < 12*time.Hour {
		return old, nil
	}
	if now.Before(k.retry) {
		if old != nil {
			return old, nil
		}
		return nil, ErrInvalidAdMobReward
	}
	k.retry = now.Add(time.Minute)
	if err := k.refresh(); err != nil {
		if old != nil {
			return old, nil
		}
		return nil, fmt.Errorf("admob key service unavailable: %w", err)
	}
	k.loaded = now
	if k.keys[id] == nil {
		return nil, ErrInvalidAdMobReward
	}
	return k.keys[id], nil
}
func (k *AdMobKeys) refresh() error {
	client := http.Client{Timeout: 4 * time.Second}
	r, err := client.Get(k.endpoint)
	if err != nil {
		return err
	}
	defer r.Body.Close()
	if r.StatusCode != http.StatusOK {
		return fmt.Errorf("HTTP %d", r.StatusCode)
	}
	var body struct {
		Keys []struct {
			KeyID json.Number `json:"keyId"`
			PEM   string      `json:"pem"`
		} `json:"keys"`
	}
	if err := json.NewDecoder(io.LimitReader(r.Body, 1<<20)).Decode(&body); err != nil {
		return err
	}
	keys := make(map[string]*ecdsa.PublicKey)
	for _, entry := range body.Keys {
		var parser MonetizationService
		if err := parser.SetAdMobECDSAPublicKeyPEM(entry.PEM); err != nil {
			return err
		}
		if parser.admobPubKey != nil && entry.KeyID != "" {
			keys[entry.KeyID.String()] = parser.admobPubKey
		}
	}
	if len(keys) == 0 {
		return fmt.Errorf("no valid AdMob keys")
	}
	k.keys = keys
	return nil
}
