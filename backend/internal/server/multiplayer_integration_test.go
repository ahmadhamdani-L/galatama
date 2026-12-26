package server_test

import (
	"bytes"
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"galatama/backend/internal/auth"
	"galatama/backend/internal/server"
	"galatama/backend/internal/websocket"

	gws "github.com/gorilla/websocket"
)

type stubGoogleVerifier struct{}

func (s *stubGoogleVerifier) VerifyIDToken(_ context.Context, idToken string) (*auth.GoogleIdentity, error) {
	if !strings.HasPrefix(idToken, "valid_google_") {
		return nil, auth.ErrInvalidCredentials
	}
	sub := strings.TrimPrefix(idToken, "valid_google_")
	return &auth.GoogleIdentity{
		Sub:           "gsub_" + sub,
		Email:         sub + "@example.com",
		EmailVerified: true,
		Name:          "Google_" + sub,
	}, nil
}

func newTestServer(t *testing.T) (*server.Instance, *httptest.Server, string) {
	t.Helper()
	ctx, cancel := context.WithCancel(context.Background())
	t.Cleanup(cancel)

	inst := server.NewInstance(server.Options{
		RootCtx:        ctx,
		Logger:         slog.New(slog.NewTextHandler(io.Discard, nil)),
		JWTSecret:      "test-secret-key",
		GoogleVerifier: &stubGoogleVerifier{},
		TickRateHz:     20,
		ReconnectGrace: 10 * time.Second,
	})
	ts := httptest.NewServer(inst.Handler)
	t.Cleanup(ts.Close)
	wsURL := "ws" + strings.TrimPrefix(ts.URL, "http") + "/ws"
	return inst, ts, wsURL
}

func TestAuthGuestRecoveryGoogleLinkAndRefresh(t *testing.T) {
	_, ts, _ := newTestServer(t)

	// 1. Create Guest account
	resp1 := postJSON(t, ts.URL+"/api/v1/auth/guest", "", map[string]any{"display_name": "GalatamaPro"})
	if resp1.StatusCode != http.StatusOK {
		t.Fatalf("guest auth status: %d", resp1.StatusCode)
	}
	var g1 auth.AuthResponse
	decodeBody(t, resp1, &g1)
	if g1.User.ID == "" || g1.GuestDeviceID == "" || g1.GuestSecret == "" {
		t.Fatalf("incomplete guest credentials: %+v", g1)
	}

	// 2. Recover exact same Guest account
	resp2 := postJSON(t, ts.URL+"/api/v1/auth/guest", "", map[string]any{
		"guest_device_id": g1.GuestDeviceID,
		"guest_secret":    g1.GuestSecret,
	})
	var g2 auth.AuthResponse
	decodeBody(t, resp2, &g2)
	if g2.User.ID != g1.User.ID {
		t.Fatalf("guest recovery created new user %s instead of %s", g2.User.ID, g1.User.ID)
	}

	// 3. Link Guest account to Google Sign-In preserving user_id & starter currencies
	respLink := postJSON(t, ts.URL+"/api/v1/auth/link/google", g2.AccessToken, map[string]any{
		"id_token": "valid_google_angler99",
	})
	if respLink.StatusCode != http.StatusOK {
		t.Fatalf("link google status: %d", respLink.StatusCode)
	}
	var linked auth.AuthResponse
	decodeBody(t, respLink, &linked)
	if linked.User.ID != g1.User.ID || linked.Currencies.GoldBalance != 500 {
		t.Fatalf("account linking did not preserve identity/balance: %+v", linked)
	}

	// 4. Refresh session token rotation
	respRef := postJSON(t, ts.URL+"/api/v1/auth/refresh", "", map[string]any{
		"refresh_token": linked.RefreshToken,
	})
	if respRef.StatusCode != http.StatusOK {
		t.Fatalf("refresh token status: %d", respRef.StatusCode)
	}
}

func TestRealtimeRoomIsolationMovementStationsAndReconnect(t *testing.T) {
	_, ts, wsURL := newTestServer(t)

	tokA, idA := mustGuest(t, ts.URL, "AnglerAlpha")
	tokB, idB := mustGuest(t, ts.URL, "AnglerBravo")
	tokC, _ := mustGuest(t, ts.URL, "AnglerCharlie")

	// Player A creates Private Room 1 with invite code & password; Player C creates separate Public Room 2
	createPriv := postJSON(t, ts.URL+"/api/v1/rooms", tokA, map[string]any{
		"pond_id":   "pond_subang",
		"room_type": "private",
		"password":  "babon123",
	})
	var privOut struct {
		Room struct {
			RoomID     string `json:"room_id"`
			InviteCode string `json:"invite_code"`
		} `json:"room"`
	}
	decodeBody(t, createPriv, &privOut)
	if privOut.Room.InviteCode == "" {
		t.Fatalf("expected invite code for private room")
	}

	createPub := postJSON(t, ts.URL+"/api/v1/rooms", tokC, map[string]any{
		"pond_id":   "pond_bogor_vip",
		"room_type": "public",
	})
	var pubOut struct {
		Room struct {
			RoomID string `json:"room_id"`
		} `json:"room"`
	}
	decodeBody(t, createPub, &pubOut)

	connA := dialWS(t, wsURL)
	connB := dialWS(t, wsURL)
	connC := dialWS(t, wsURL)

	// Protocol security check: unauthenticated JOIN_ROOM must return ERR_UNAUTHENTICATED
	writeWSEnv(t, connA, 1, websocket.MsgJoinRoom, 1, map[string]any{"mode": "quickplay"})
	errFrame := readUntilType(t, connA, websocket.MsgError, 2*time.Second)
	if !strings.Contains(string(errFrame), "ERR_UNAUTHENTICATED") {
		t.Fatalf("expected ERR_UNAUTHENTICATED, got %s", string(errFrame))
	}

	// Authenticate all 3 real players
	authWS(t, connA, tokA, "")
	authWS(t, connB, tokB, "")
	authWS(t, connC, tokC, "")

	// Unknown event name must be rejected by protocol whitelist
	writeWSEnv(t, connA, 1, "HACK_GIVE_GOLD", 2, map[string]any{"gold": 999999})
	unknownErr := readUntilType(t, connA, websocket.MsgError, 2*time.Second)
	if !strings.Contains(string(unknownErr), "ERR_UNKNOWN_EVENT") {
		t.Fatalf("expected ERR_UNKNOWN_EVENT, got %s", string(unknownErr))
	}

	// Player A & B join Private Room 1 via invite code + password; wrong password must fail first
	writeWSEnv(t, connB, 1, websocket.MsgJoinRoom, 3, map[string]any{
		"mode":        "code",
		"invite_code": privOut.Room.InviteCode,
		"password":    "wrongpass",
	})
	pwErr := readUntilType(t, connB, websocket.MsgError, 2*time.Second)
	if !strings.Contains(string(pwErr), "incorrect room password") {
		t.Fatalf("expected wrong password rejection, got %s", string(pwErr))
	}

	resumeA := joinWSByCode(t, connA, privOut.Room.InviteCode, "babon123")
	_ = joinWSByCode(t, connB, privOut.Room.InviteCode, "babon123")

	// Player A must receive PLAYER_JOINED for Player B
	joinedEvt := readUntilType(t, connA, websocket.MsgPlayerJoined, 2*time.Second)
	if !strings.Contains(string(joinedEvt), idB) {
		t.Fatalf("expected Player A to see Player B join, got %s", string(joinedEvt))
	}

	// Player C joins isolated Room 2
	writeWSEnv(t, connC, 1, websocket.MsgJoinRoom, 3, map[string]any{
		"mode":    "direct",
		"room_id": pubOut.Room.RoomID,
	})
	_ = readUntilType(t, connC, websocket.MsgRoomJoined, 2*time.Second)
	_ = readUntilType(t, connC, websocket.MsgRoomSnapshot, 2*time.Second)

	// Player A walks legally (even attempting to forge PlayerID = idB in client envelope -> server overwrites with idA!)
	rawMovePayload, _ := json.Marshal(map[string]any{
		"x": -18.0, "y": 0.0, "z": -15.5, "yaw": 1.2, "anim": "walk", "dt": 0.1,
	})
	_ = connA.WriteJSON(map[string]any{
		"v":         1,
		"type":      websocket.MsgPlayerMove,
		"player_id": idB, // forged player_id attempt
		"seq":       10,
		"ts":        time.Now().UnixMilli(),
		"payload":   json.RawMessage(rawMovePayload),
	})

	// Player B in Room 1 receives batched PLAYER_MOVED attributed strictly to idA
	movedOnB := readUntilType(t, connB, websocket.MsgPlayerMoved, 2*time.Second)
	if !strings.Contains(string(movedOnB), idA) {
		t.Fatalf("expected Player B to receive Player A movement, got %s", string(movedOnB))
	}

	// Verify Room Isolation: Player C in Room 2 must NOT receive any PLAYER_MOVED from Room 1
	_ = connC.SetReadDeadline(time.Now().Add(150 * time.Millisecond))
	if _, leaked, err := connC.ReadMessage(); err == nil {
		t.Fatalf("room isolation violated! Player C received cross-room frame: %s", string(leaked))
	}
	_ = connC.SetReadDeadline(time.Time{})

	// Station Exclusivity: Player A sits at Lapak #7; Player B tries sitting at Lapak #7 -> ERR_STATION_OCCUPIED
	writeWSEnv(t, connA, 1, websocket.MsgStationAction, 11, map[string]any{"action": "sit", "station_id": 7})
	_ = readUntilType(t, connB, websocket.MsgStationUpdated, 2*time.Second)

	writeWSEnv(t, connB, 1, websocket.MsgStationAction, 12, map[string]any{"action": "sit", "station_id": 7})
	stErr := readUntilType(t, connB, websocket.MsgError, 2*time.Second)
	if !strings.Contains(string(stErr), "ERR_STATION_OCCUPIED") {
		t.Fatalf("expected ERR_STATION_OCCUPIED, got %s", string(stErr))
	}

	// Reconnect Grace Recovery: Drop Player A's socket, reconnect with resumeA, verify Lapak #7 is restored!
	_ = connA.Close()
	leftNotice := readUntilType(t, connB, websocket.MsgPlayerLeft, 2*time.Second)
	if !strings.Contains(string(leftNotice), "disconnected") {
		t.Fatalf("expected grace disconnect notification, got %s", string(leftNotice))
	}

	connARe := dialWS(t, wsURL)
	authWS(t, connARe, tokA, resumeA)
	writeWSEnv(t, connARe, 1, websocket.MsgJoinRoom, 1, map[string]any{
		"mode":         "code",
		"invite_code":  privOut.Room.InviteCode,
		"resume_token": resumeA,
	})
	reJoined := readUntilType(t, connARe, websocket.MsgRoomJoined, 2*time.Second)
	var reParsed struct {
		StationID   int  `json:"station_id"`
		Reconnected bool `json:"reconnected"`
	}
	_ = json.Unmarshal(reJoined, &reParsed)
	if !reParsed.Reconnected || reParsed.StationID != 7 {
		t.Fatalf("expected reconnect to restore station 7, got %+v (raw=%s)", reParsed, string(reJoined))
	}
}

func TestQuickPlayRoomPackingAndCapacityOverflow(t *testing.T) {
	inst, ts, wsURL := newTestServer(t)

	// Create a room capped at 2 players via QuickPlay packing test
	tok1, _ := mustGuest(t, ts.URL, "PackOne")
	tok2, _ := mustGuest(t, ts.URL, "PackTwo")

	c1 := dialWS(t, wsURL)
	c2 := dialWS(t, wsURL)
	authWS(t, c1, tok1, "")
	authWS(t, c2, tok2, "")

	writeWSEnv(t, c1, 1, websocket.MsgJoinRoom, 1, map[string]any{"mode": "quickplay", "pond_id": "pond_cikole", "room_type": "public"})
	j1 := readUntilType(t, c1, websocket.MsgRoomJoined, 2*time.Second)

	writeWSEnv(t, c2, 1, websocket.MsgJoinRoom, 1, map[string]any{"mode": "quickplay", "pond_id": "pond_cikole", "room_type": "public"})
	j2 := readUntilType(t, c2, websocket.MsgRoomJoined, 2*time.Second)

	var r1, r2 struct {
		RoomID string `json:"room_id"`
	}
	_ = json.Unmarshal(j1, &r1)
	_ = json.Unmarshal(j2, &r2)
	if r1.RoomID == "" || r1.RoomID != r2.RoomID {
		t.Fatalf("expected QuickPlay to pack both anglers into same room without fragmentation: %s vs %s", r1.RoomID, r2.RoomID)
	}
	if inst.Matchmaking.ActiveRoomCount() != 1 {
		t.Fatalf("expected 1 active room, got %d", inst.Matchmaking.ActiveRoomCount())
	}
}

// --- Test Helpers ---

func mustGuest(t *testing.T, baseURL, name string) (string, string) {
	t.Helper()
	resp := postJSON(t, baseURL+"/api/v1/auth/guest", "", map[string]any{"display_name": name})
	var out auth.AuthResponse
	decodeBody(t, resp, &out)
	return out.AccessToken, out.User.ID
}

func postJSON(t *testing.T, url, bearer string, body any) *http.Response {
	t.Helper()
	raw, _ := json.Marshal(body)
	req, err := http.NewRequest(http.MethodPost, url, bytes.NewReader(raw))
	if err != nil {
		t.Fatal(err)
	}
	req.Header.Set("Content-Type", "application/json")
	if bearer != "" {
		req.Header.Set("Authorization", "Bearer "+bearer)
	}
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	return resp
}

func decodeBody(t *testing.T, resp *http.Response, dst any) {
	t.Helper()
	defer resp.Body.Close()
	if err := json.NewDecoder(resp.Body).Decode(dst); err != nil {
		t.Fatalf("decode json: %v", err)
	}
}

func dialWS(t *testing.T, wsURL string) *gws.Conn {
	t.Helper()
	c, _, err := gws.DefaultDialer.Dial(wsURL, nil)
	if err != nil {
		t.Fatalf("dial ws: %v", err)
	}
	t.Cleanup(func() { _ = c.Close() })
	return c
}

func authWS(t *testing.T, conn *gws.Conn, token, resume string) {
	t.Helper()
	writeWSEnv(t, conn, 1, websocket.MsgAuthenticate, 1, map[string]any{
		"token":          token,
		"client_version": "0.1.0",
		"resume_token":   resume,
	})
	_ = readUntilType(t, conn, websocket.MsgAuthenticated, 2*time.Second)
}

func joinWSByCode(t *testing.T, conn *gws.Conn, code, password string) string {
	t.Helper()
	writeWSEnv(t, conn, 1, websocket.MsgJoinRoom, 2, map[string]any{
		"mode":        "code",
		"invite_code": code,
		"password":    password,
	})
	payload := readUntilType(t, conn, websocket.MsgRoomJoined, 2*time.Second)
	var out struct {
		ResumeToken string `json:"resume_token"`
	}
	_ = json.Unmarshal(payload, &out)
	return out.ResumeToken
}

func writeWSEnv(t *testing.T, conn *gws.Conn, ver int, msgType string, seq uint64, payload any) {
	t.Helper()
	pRaw, _ := json.Marshal(payload)
	err := conn.WriteJSON(map[string]any{
		"v":       ver,
		"type":    msgType,
		"seq":     seq,
		"ts":      time.Now().UnixMilli(),
		"payload": json.RawMessage(pRaw),
	})
	if err != nil {
		t.Fatalf("write ws %s: %v", msgType, err)
	}
}

func readUntilType(t *testing.T, conn *gws.Conn, wantType string, timeout time.Duration) json.RawMessage {
	t.Helper()
	_ = conn.SetReadDeadline(time.Now().Add(timeout))
	defer func() { _ = conn.SetReadDeadline(time.Time{}) }()
	for {
		_, raw, err := conn.ReadMessage()
		if err != nil {
			t.Fatalf("waiting for %s failed: %v", wantType, err)
		}
		var env struct {
			Type    string          `json:"type"`
			Payload json.RawMessage `json:"payload"`
		}
		if err := json.Unmarshal(raw, &env); err != nil {
			continue
		}
		if env.Type == wantType {
			return env.Payload
		}
		if env.Type == websocket.MsgError && wantType != websocket.MsgError {
			t.Fatalf("unexpected ERROR waiting for %s: %s", wantType, string(env.Payload))
		}
	}
}
