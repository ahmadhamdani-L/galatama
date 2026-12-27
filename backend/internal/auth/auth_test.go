package auth

import (
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"galatama/backend/internal/database"
)

type stubGoogleVerifier struct {
	id  *GoogleIdentity
	err error
}

func (s *stubGoogleVerifier) VerifyIDToken(_ context.Context, _ string) (*GoogleIdentity, error) {
	if s.err != nil {
		return nil, s.err
	}
	return s.id, nil
}

func TestGuestGoogleRefreshAndMiddleware(t *testing.T) {
	ctx := context.Background()
	store := database.NewMemoryStore()
	gv := &stubGoogleVerifier{id: &GoogleIdentity{Sub: "google_sub_001", Email: "angler@galatama.id", EmailVerified: true, Name: "JawaraGoogle"}}
	svc := NewService(store, "super-secret-32-bytes-minimum-test-key!", time.Hour, gv)

	// 1. Register Guest & verify JWT
	res, err := svc.RegisterOrRecoverGuest(ctx, "KangBudi", "", "")
	if err != nil || res.AccessToken == "" || res.RefreshToken == "" {
		t.Fatalf("register guest failed: err=%v res=%+v", err, res)
	}
	claims, err := svc.VerifyAccessToken(res.AccessToken)
	if err != nil || claims.Subject != res.User.ID {
		t.Fatalf("verify access token failed: err=%v claims=%+v", err, claims)
	}
	if _, err := svc.VerifyAccessToken(res.AccessToken + "tampered"); err == nil {
		t.Fatalf("tampered JWT must be rejected")
	}

	// 2. Recover exact Guest account & reject wrong secret
	rec, err := svc.RegisterOrRecoverGuest(ctx, "KangBudi", res.GuestDeviceID, res.GuestSecret)
	if err != nil || rec.User.ID != res.User.ID {
		t.Fatalf("guest recovery mismatch: err=%v", err)
	}
	if _, err := svc.RegisterOrRecoverGuest(ctx, "KangBudi", res.GuestDeviceID, "wrong-secret"); err == nil {
		t.Fatalf("wrong guest secret must be rejected")
	}

	// 3. Old refresh token was rotated during recovery; new refresh token succeeds
	if _, err := svc.RefreshSession(ctx, res.RefreshToken); err == nil {
		t.Fatalf("rotated old refresh token should be rejected")
	}
	ref, err := svc.RefreshSession(ctx, rec.RefreshToken)
	if err != nil || ref.AccessToken == "" {
		t.Fatalf("refresh session failed: %v", err)
	}

	// 4. Link Guest to Google
	linked, err := svc.LinkGoogleAccount(ctx, res.User.ID, "valid-id-token")
	if err != nil || linked.User.ID != res.User.ID {
		t.Fatalf("link google failed: %v", err)
	}
	// AuthenticateGoogle returns same linked account
	gAuth, err := svc.AuthenticateGoogle(ctx, "valid-id-token", "JawaraGoogle")
	if err != nil || gAuth.User.ID != res.User.ID {
		t.Fatalf("google auth mismatch: err=%v", err)
	}

	// 5. RequireAuth HTTP middleware
	protected := svc.RequireAuth(func(w http.ResponseWriter, r *http.Request) {
		c, ok := ClaimsFromContext(r.Context())
		if !ok || c.Subject != res.User.ID {
			w.WriteHeader(http.StatusInternalServerError)
			return
		}
		w.WriteHeader(http.StatusOK)
	})
	wUnauth := httptest.NewRecorder()
	protected(wUnauth, httptest.NewRequest("GET", "/me", nil))
	if wUnauth.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 without bearer token, got %d", wUnauth.Code)
	}
	reqOK := httptest.NewRequest("GET", "/me", nil)
	reqOK.Header.Set("Authorization", "Bearer "+res.AccessToken)
	wOK := httptest.NewRecorder()
	protected(wOK, reqOK)
	if wOK.Code != http.StatusOK {
		t.Fatalf("expected 200 with valid bearer token, got %d", wOK.Code)
	}

	// 6. Failed Google verification rejected
	svcBad := NewService(store, "super-secret-32-bytes-minimum-test-key!", time.Hour, &stubGoogleVerifier{err: errors.New("invalid token")})
	if _, err := svcBad.AuthenticateGoogle(ctx, "bad", "X"); err == nil {
		t.Fatalf("expected error on invalid google token")
	}
}
