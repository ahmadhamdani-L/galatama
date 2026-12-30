package shop

import (
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/x509"
	"encoding/json"
	"encoding/pem"
	"net/http"
	"net/http/httptest"
	"sync/atomic"
	"testing"
	"time"
)

func TestAdMobKeyRotationAndExpiry(t *testing.T) {
	key, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	der, err := x509.MarshalPKIXPublicKey(&key.PublicKey)
	if err != nil {
		t.Fatal(err)
	}
	encoded := string(pem.EncodeToMemory(&pem.Block{Type: "PUBLIC KEY", Bytes: der}))
	var version, calls atomic.Int32
	version.Store(1)
	endpoint := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		calls.Add(1)
		v := version.Load()
		if v == 0 {
			w.WriteHeader(503)
			return
		}
		_ = json.NewEncoder(w).Encode(map[string]any{"keys": []any{map[string]any{"keyId": v, "pem": encoded}}})
	}))
	defer endpoint.Close()
	ring := AdMobKeys{endpoint: endpoint.URL}
	for i := 0; i < 2; i++ {
		k, err := ring.lookup("1")
		if err != nil || !k.Equal(&key.PublicKey) {
			t.Fatal("could not load key")
		}
	}
	if calls.Load() != 1 {
		t.Fatal("key not cached")
	}
	version.Store(2)
	ring.retry = time.Time{}
	if _, err := ring.lookup("2"); err != nil {
		t.Fatal(err)
	}
	if _, err := ring.lookup("1"); err == nil {
		t.Fatal("retired key still accepted")
	}
	version.Store(0)
	ring.loaded = time.Now().Add(-13 * time.Hour)
	ring.retry = time.Time{}
	if _, err := ring.lookup("2"); err != nil {
		t.Fatal("did not tolerate short outage")
	}
	ring.loaded = time.Now().Add(-25 * time.Hour)
	if _, err := ring.lookup("2"); err == nil {
		t.Fatal("expired key still accepted")
	}
}
