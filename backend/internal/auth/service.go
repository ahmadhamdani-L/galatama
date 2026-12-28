package auth

import (
	"context"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"net/url"
	"regexp"
	"strings"
	"time"

	"galatama/backend/internal/database"
)

var (
	ErrInvalidCredentials = errors.New("invalid credentials")
	ErrInvalidToken       = errors.New("invalid or expired token")
	ErrInvalidDisplayName = errors.New("display name must be 3-24 valid characters")
	displayNameRe         = regexp.MustCompile(`^[A-Za-z0-9 _\-\.]{3,24}$`)
)

type Claims struct {
	Subject  string `json:"sub"`
	Provider string `json:"prv"`
	IssuedAt int64  `json:"iat"`
	Expires  int64  `json:"exp"`
	TokenID  string `json:"jti"`
}

type GoogleIdentity struct {
	Sub           string
	Email         string
	EmailVerified bool
	Name          string
}

// GoogleTokenVerifier abstracts Google ID token validation for production HTTPS verification and deterministic tests.
type GoogleTokenVerifier interface {
	VerifyIDToken(ctx context.Context, idToken string) (*GoogleIdentity, error)
}

// HTTPTokenInfoVerifier validates Google ID tokens against Google's official OAuth2 tokeninfo endpoint.
type HTTPTokenInfoVerifier struct {
	AllowedClientID string
	RequireAudience bool
	HTTPClient      *http.Client
}

func (v *HTTPTokenInfoVerifier) VerifyIDToken(ctx context.Context, idToken string) (*GoogleIdentity, error) {
	if strings.TrimSpace(idToken) == "" {
		return nil, ErrInvalidCredentials
	}
	if v.RequireAudience && strings.TrimSpace(v.AllowedClientID) == "" {
		return nil, ErrInvalidCredentials
	}
	client := v.HTTPClient
	if client == nil {
		client = &http.Client{Timeout: 5 * time.Second}
	}
	endpoint := "https://oauth2.googleapis.com/tokeninfo?id_token=" + url.QueryEscape(idToken)
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, endpoint, nil)
	if err != nil {
		return nil, err
	}
	resp, err := client.Do(req)
	if err != nil {
		return nil, fmt.Errorf("verify google token: %w", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return nil, ErrInvalidCredentials
	}
	var payload struct {
		Aud           string `json:"aud"`
		Sub           string `json:"sub"`
		Email         string `json:"email"`
		EmailVerified string `json:"email_verified"`
		Name          string `json:"name"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&payload); err != nil {
		return nil, ErrInvalidCredentials
	}
	if payload.Sub == "" {
		return nil, ErrInvalidCredentials
	}
	if v.AllowedClientID != "" && payload.Aud != v.AllowedClientID {
		return nil, ErrInvalidCredentials
	}
	return &GoogleIdentity{
		Sub:           payload.Sub,
		Email:         payload.Email,
		EmailVerified: payload.EmailVerified == "true",
		Name:          payload.Name,
	}, nil
}

type AuthResponse struct {
	AccessToken   string                  `json:"access_token"`
	RefreshToken  string                  `json:"refresh_token"`
	ExpiresInSec  int64                   `json:"expires_in_sec"`
	GuestDeviceID string                  `json:"guest_device_id,omitempty"`
	GuestSecret   string                  `json:"guest_secret,omitempty"`
	User          *database.User          `json:"user"`
	Profile       *database.PlayerProfile `json:"profile"`
	Currencies    *database.Currencies    `json:"currencies"`
}

type Service struct {
	store          database.Store
	jwtSecret      []byte
	accessTTL      time.Duration
	googleVerifier GoogleTokenVerifier
}

func NewService(store database.Store, jwtSecret string, accessTTL time.Duration, verifier GoogleTokenVerifier) *Service {
	if accessTTL <= 0 {
		accessTTL = 24 * time.Hour
	}
	if verifier == nil {
		verifier = &HTTPTokenInfoVerifier{}
	}
	return &Service{
		store:          store,
		jwtSecret:      []byte(jwtSecret),
		accessTTL:      accessTTL,
		googleVerifier: verifier,
	}
}

func (s *Service) RegisterOrRecoverGuest(ctx context.Context, displayName, guestDeviceID, guestSecret string) (*AuthResponse, error) {
	// Recovery path when existing guest credentials are supplied: NEVER silently create a replacement account on unknown credentials!
	if guestDeviceID != "" || guestSecret != "" {
		if guestDeviceID == "" || guestSecret == "" {
			return nil, ErrInvalidCredentials
		}
		u, err := s.store.GetUserByGuestDevice(ctx, guestDeviceID)
		if err != nil {
			if errors.Is(err, database.ErrNotFound) {
				return nil, ErrInvalidCredentials
			}
			return nil, err
		}
		if u.IsSuspended {
			return nil, database.ErrSuspended
		}
		expectedHash := hashOpaqueSecret(guestSecret)
		if subtle.ConstantTimeCompare([]byte(u.GuestSecretHash), []byte(expectedHash)) != 1 {
			return nil, ErrInvalidCredentials
		}
		refreshRaw, refreshHash, err := generateScopedRefreshPair(u.ID)
		if err != nil {
			return nil, err
		}
		if err := s.store.UpdateRefreshToken(ctx, u.ID, refreshHash); err != nil {
			return nil, err
		}
		prof, curr, err := s.store.GetProfileAndCurrencies(ctx, u.ID)
		if err != nil {
			return nil, err
		}
		access, err := s.signJWT(u.ID, string(u.AuthProvider))
		if err != nil {
			return nil, err
		}
		return &AuthResponse{
			AccessToken:   access,
			RefreshToken:  refreshRaw,
			ExpiresInSec:  int64(s.accessTTL.Seconds()),
			GuestDeviceID: guestDeviceID,
			GuestSecret:   guestSecret,
			User:          u,
			Profile:       prof,
			Currencies:    curr,
		}, nil
	}

	// Fresh guest account path
	cleanName, err := sanitizeDisplayName(displayName)
	if err != nil {
		return nil, err
	}
	userID, err := newUUIDv4()
	if err != nil {
		return nil, err
	}
	devID, err := randomHex(16)
	if err != nil {
		return nil, err
	}
	secretRaw, err := randomHex(24)
	if err != nil {
		return nil, err
	}
	refreshRaw, refreshHash, err := generateScopedRefreshPair(userID)
	if err != nil {
		return nil, err
	}

	u, prof, curr, err := s.store.CreateGuestUser(ctx, userID, "gdev_"+devID, hashOpaqueSecret(secretRaw), cleanName, refreshHash)
	if err != nil {
		return nil, err
	}
	access, err := s.signJWT(u.ID, string(u.AuthProvider))
	if err != nil {
		return nil, err
	}
	return &AuthResponse{
		AccessToken:   access,
		RefreshToken:  refreshRaw,
		ExpiresInSec:  int64(s.accessTTL.Seconds()),
		GuestDeviceID: u.GuestDeviceID,
		GuestSecret:   secretRaw,
		User:          u,
		Profile:       prof,
		Currencies:    curr,
	}, nil
}

func (s *Service) AuthenticateGoogle(ctx context.Context, idToken, preferredDisplayName string) (*AuthResponse, error) {
	ident, err := s.googleVerifier.VerifyIDToken(ctx, idToken)
	if err != nil {
		return nil, err
	}
	nameCandidate := strings.TrimSpace(preferredDisplayName)
	if nameCandidate == "" {
		nameCandidate = strings.TrimSpace(ident.Name)
	}
	if nameCandidate == "" {
		nameCandidate = "Pemancing Galatama"
	}
	cleanName, err := sanitizeDisplayName(nameCandidate)
	if err != nil {
		cleanName = "Pemancing Galatama"
	}

	newUserID, err := newUUIDv4()
	if err != nil {
		return nil, err
	}
	targetID := newUserID
	if existing, errGet := s.store.GetUserByGoogleSub(ctx, ident.Sub); errGet == nil && existing != nil {
		targetID = existing.ID
	}
	refreshRaw, refreshHash, err := generateScopedRefreshPair(targetID)
	if err != nil {
		return nil, err
	}
	u, prof, curr, err := s.store.CreateOrLoginGoogleUser(ctx, newUserID, ident.Sub, ident.Email, cleanName, refreshHash)
	if err != nil {
		return nil, err
	}
	access, err := s.signJWT(u.ID, string(u.AuthProvider))
	if err != nil {
		return nil, err
	}
	return &AuthResponse{
		AccessToken:  access,
		RefreshToken: refreshRaw,
		ExpiresInSec: int64(s.accessTTL.Seconds()),
		User:         u,
		Profile:      prof,
		Currencies:   curr,
	}, nil
}

func (s *Service) LinkGoogleAccount(ctx context.Context, authenticatedUserID, idToken string) (*AuthResponse, error) {
	ident, err := s.googleVerifier.VerifyIDToken(ctx, idToken)
	if err != nil {
		return nil, err
	}
	u, err := s.store.LinkGuestToGoogle(ctx, authenticatedUserID, ident.Sub, ident.Email)
	if err != nil {
		return nil, err
	}
	refreshRaw, refreshHash, err := generateScopedRefreshPair(u.ID)
	if err != nil {
		return nil, err
	}
	if err := s.store.UpdateRefreshToken(ctx, u.ID, refreshHash); err != nil {
		return nil, err
	}
	prof, curr, err := s.store.GetProfileAndCurrencies(ctx, u.ID)
	if err != nil {
		return nil, err
	}
	access, err := s.signJWT(u.ID, string(u.AuthProvider))
	if err != nil {
		return nil, err
	}
	return &AuthResponse{
		AccessToken:  access,
		RefreshToken: refreshRaw,
		ExpiresInSec: int64(s.accessTTL.Seconds()),
		User:         u,
		Profile:      prof,
		Currencies:   curr,
	}, nil
}

func (s *Service) RefreshSession(ctx context.Context, refreshToken string) (*AuthResponse, error) {
	parts := strings.SplitN(strings.TrimSpace(refreshToken), ".", 2)
	if len(parts) != 2 || parts[0] == "" || parts[1] == "" {
		return nil, ErrInvalidToken
	}
	userID := parts[0]
	u, err := s.store.GetUserByID(ctx, userID)
	if err != nil {
		return nil, ErrInvalidToken
	}
	if u.IsSuspended {
		return nil, database.ErrSuspended
	}
	providedHash := hashOpaqueSecret(refreshToken)
	if subtle.ConstantTimeCompare([]byte(u.RefreshTokenHash), []byte(providedHash)) != 1 {
		return nil, ErrInvalidToken
	}

	nextRefreshRaw, nextRefreshHash, err := generateScopedRefreshPair(userID)
	if err != nil {
		return nil, err
	}
	if err := s.store.UpdateRefreshToken(ctx, userID, nextRefreshHash); err != nil {
		return nil, err
	}
	prof, curr, err := s.store.GetProfileAndCurrencies(ctx, userID)
	if err != nil {
		return nil, err
	}
	access, err := s.signJWT(u.ID, string(u.AuthProvider))
	if err != nil {
		return nil, err
	}
	return &AuthResponse{
		AccessToken:  access,
		RefreshToken: nextRefreshRaw,
		ExpiresInSec: int64(s.accessTTL.Seconds()),
		User:         u,
		Profile:      prof,
		Currencies:   curr,
	}, nil
}

func (s *Service) VerifyAccessToken(token string) (*Claims, error) {
	parts := strings.Split(strings.TrimSpace(token), ".")
	if len(parts) != 3 {
		return nil, ErrInvalidToken
	}
	signingInput := parts[0] + "." + parts[1]
	mac := hmac.New(sha256.New, s.jwtSecret)
	_, _ = mac.Write([]byte(signingInput))
	expectedSig := base64.RawURLEncoding.EncodeToString(mac.Sum(nil))
	if subtle.ConstantTimeCompare([]byte(parts[2]), []byte(expectedSig)) != 1 {
		return nil, ErrInvalidToken
	}
	payloadBytes, err := base64.RawURLEncoding.DecodeString(parts[1])
	if err != nil {
		return nil, ErrInvalidToken
	}
	var claims Claims
	if err := json.Unmarshal(payloadBytes, &claims); err != nil {
		return nil, ErrInvalidToken
	}
	if claims.Subject == "" || time.Now().Unix() > claims.Expires {
		return nil, ErrInvalidToken
	}
	return &claims, nil
}

func (s *Service) signJWT(userID, provider string) (string, error) {
	jti, err := randomHex(8)
	if err != nil {
		return "", err
	}
	now := time.Now().UTC()
	claims := Claims{
		Subject:  userID,
		Provider: provider,
		IssuedAt: now.Unix(),
		Expires:  now.Add(s.accessTTL).Unix(),
		TokenID:  jti,
	}
	headerB64 := base64.RawURLEncoding.EncodeToString([]byte(`{"alg":"HS256","typ":"JWT"}`))
	claimsRaw, err := json.Marshal(claims)
	if err != nil {
		return "", err
	}
	claimsB64 := base64.RawURLEncoding.EncodeToString(claimsRaw)
	signingInput := headerB64 + "." + claimsB64

	mac := hmac.New(sha256.New, s.jwtSecret)
	_, _ = mac.Write([]byte(signingInput))
	sigB64 := base64.RawURLEncoding.EncodeToString(mac.Sum(nil))
	return signingInput + "." + sigB64, nil
}

type contextKey string

const claimsContextKey contextKey = "galatama_auth_claims"

func (s *Service) RequireAuth(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		hdr := r.Header.Get("Authorization")
		if !strings.HasPrefix(hdr, "Bearer ") {
			http.Error(w, `{"error":{"code":"ERR_UNAUTHORIZED","message":"missing bearer token"}}`, http.StatusUnauthorized)
			return
		}
		claims, err := s.VerifyAccessToken(strings.TrimPrefix(hdr, "Bearer "))
		if err != nil {
			http.Error(w, `{"error":{"code":"ERR_UNAUTHORIZED","message":"invalid or expired token"}}`, http.StatusUnauthorized)
			return
		}
		if s.store != nil {
			u, errU := s.store.GetUserByID(r.Context(), claims.Subject)
			if errU == nil && u != nil && u.IsSuspended {
				http.Error(w, `{"error":{"code":"ERR_SUSPENDED","message":"account is suspended"}}`, http.StatusForbidden)
				return
			}
		}
		ctx := context.WithValue(r.Context(), claimsContextKey, claims)
		next(w, r.WithContext(ctx))
	}
}

func ClaimsFromContext(ctx context.Context) (*Claims, bool) {
	c, ok := ctx.Value(claimsContextKey).(*Claims)
	return c, ok
}

func sanitizeDisplayName(name string) (string, error) {
	trimmed := strings.TrimSpace(name)
	if trimmed == "" {
		suf, _ := randomHex(2)
		return "Angler_" + strings.ToUpper(suf), nil
	}
	if len(trimmed) > 24 {
		trimmed = strings.TrimSpace(trimmed[:24])
	}
	if !displayNameRe.MatchString(trimmed) {
		return "", ErrInvalidDisplayName
	}
	return trimmed, nil
}

// GenerateRefreshForUser creates a user-prefixed opaque refresh token "<userID>.<secret>" and its SHA-256 hash.
func GenerateRefreshForUser(userID string) (string, string, error) {
	return generateScopedRefreshPair(userID)
}

func generateScopedRefreshPair(userID string) (string, string, error) {
	sec, err := randomHex(24)
	if err != nil {
		return "", "", err
	}
	raw := userID + "." + sec
	return raw, hashOpaqueSecret(raw), nil
}

func hashOpaqueSecret(raw string) string {
	sum := sha256.Sum256([]byte(raw))
	return hex.EncodeToString(sum[:])
}

func randomHex(numBytes int) (string, error) {
	buf := make([]byte, numBytes)
	if _, err := rand.Read(buf); err != nil {
		return "", err
	}
	return hex.EncodeToString(buf), nil
}

func newUUIDv4() (string, error) {
	var b [16]byte
	if _, err := rand.Read(b[:]); err != nil {
		return "", err
	}
	b[6] = (b[6] & 0x0f) | 0x40
	b[8] = (b[8] & 0x3f) | 0x80
	return fmt.Sprintf("%08x-%04x-%04x-%04x-%012x",
		b[0:4], b[4:6], b[6:8], b[8:10], b[10:16]), nil
}
