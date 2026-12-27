package server_test

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"galatama/backend/internal/server"
	"galatama/backend/internal/websocket"

	gws "github.com/gorilla/websocket"
)

func TestSecurityHeadersHealthzMetricsAndAuditScoping(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	inst := server.NewInstance(server.Options{
		RootCtx:        ctx,
		JWTSecret:      "unit-test-super-secret-32-bytes-minimum!!",
		AdminAPIKey:    "admin-secret-key-999",
		AllowedOrigins: []string{"https://galatama.id"},
		TickRateHz:     15,
		ReconnectGrace: 10 * time.Second,
		BiteDelayScale: 0.08,
	})
	ts := httptest.NewServer(inst.Handler)
	defer ts.Close()

	// 1. Verify /healthz reports DB & Redis readiness + security headers
	reqH, _ := http.NewRequest(http.MethodGet, ts.URL+"/healthz", nil)
	reqH.Header.Set("Origin", "https://galatama.id")
	respH, err := http.DefaultClient.Do(reqH)
	if err != nil {
		t.Fatalf("GET /healthz: %v", err)
	}
	defer respH.Body.Close()
	if respH.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 on /healthz, got %d", respH.StatusCode)
	}
	if respH.Header.Get("X-Content-Type-Options") != "nosniff" || respH.Header.Get("X-Frame-Options") != "DENY" {
		t.Fatalf("missing security headers on /healthz")
	}
	if respH.Header.Get("Access-Control-Allow-Origin") != "https://galatama.id" {
		t.Fatalf("expected allowlisted CORS origin, got %q", respH.Header.Get("Access-Control-Allow-Origin"))
	}
	var health map[string]any
	_ = json.NewDecoder(respH.Body).Decode(&health)
	if health["database_ok"] != true || health["redis_ok"] != true {
		t.Fatalf("expected database_ok and redis_ok true, got %+v", health)
	}

	// 2. Verify /metrics exposes room tick delay, queue depth, active encounters, and WS frame telemetry
	respM, err := http.Get(ts.URL + "/metrics")
	if err != nil {
		t.Fatalf("GET /metrics: %v", err)
	}
	defer respM.Body.Close()
	var metrics map[string]any
	_ = json.NewDecoder(respM.Body).Decode(&metrics)
	for _, key := range []string{"room_tick_delay_avg_ms", "room_tick_delay_max_ms", "room_max_queue_depth", "ws_dropped_frames", "ws_queue_high_water", "valid_catches_total", "foul_hooks_total"} {
		if _, exists := metrics[key]; !exists {
			t.Fatalf("missing observability metric key %q in /metrics", key)
		}
	}

	// 3. Verify /api/v1/security/events isolates players unless X-Admin-Key is supplied
	tokA, idA := registerGuestUser(t, ts.URL, "SecPlayerA")
	_, idB := registerGuestUser(t, ts.URL, "SecPlayerB")
	inst.Auditor.Record(idA, "rm_1", "test_anomaly_a", "low", nil)
	inst.Auditor.Record(idB, "rm_1", "test_anomaly_b", "high", nil)

	reqSelf, _ := http.NewRequest(http.MethodGet, ts.URL+"/api/v1/security/events", nil)
	reqSelf.Header.Set("Authorization", "Bearer "+tokA)
	respSelf, err := http.DefaultClient.Do(reqSelf)
	if err != nil {
		t.Fatalf("GET /api/v1/security/events: %v", err)
	}
	defer respSelf.Body.Close()
	var selfBody struct {
		Scope  string           `json:"scope"`
		Events []map[string]any `json:"events"`
	}
	_ = json.NewDecoder(respSelf.Body).Decode(&selfBody)
	if selfBody.Scope != "self" {
		t.Fatalf("expected scope=self for regular player, got %q", selfBody.Scope)
	}
	for _, ev := range selfBody.Events {
		if ev["player_id"] != idA {
			t.Fatalf("cross-player audit leak detected! player A saw event for %v", ev["player_id"])
		}
	}

	reqAdmin, _ := http.NewRequest(http.MethodGet, ts.URL+"/api/v1/security/events", nil)
	reqAdmin.Header.Set("Authorization", "Bearer "+tokA)
	reqAdmin.Header.Set("X-Admin-Key", "admin-secret-key-999")
	respAdmin, err := http.DefaultClient.Do(reqAdmin)
	if err != nil {
		t.Fatalf("GET /api/v1/security/events admin: %v", err)
	}
	defer respAdmin.Body.Close()
	var adminBody struct {
		Scope  string           `json:"scope"`
		Events []map[string]any `json:"events"`
	}
	_ = json.NewDecoder(respAdmin.Body).Decode(&adminBody)
	if adminBody.Scope != "all" || len(adminBody.Events) < 2 {
		t.Fatalf("expected admin scope=all with >=2 events, got scope=%q len=%d", adminBody.Scope, len(adminBody.Events))
	}
}

func TestWebSocketReplayGuardAndGracefulShutdown(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	inst := server.NewInstance(server.Options{
		RootCtx:        ctx,
		JWTSecret:      "unit-test-super-secret-32-bytes-minimum!!",
		TickRateHz:     15,
		ReconnectGrace: 10 * time.Second,
		BiteDelayScale: 0.2,
	})
	ts := httptest.NewServer(inst.Handler)
	defer ts.Close()

	tok, _ := registerGuestUser(t, ts.URL, "ReplayTester")
	wsURL := "ws" + strings.TrimPrefix(ts.URL, "http") + "/ws"
	conn, _, err := gws.DefaultDialer.Dial(wsURL, nil)
	if err != nil {
		t.Fatalf("ws dial: %v", err)
	}
	defer conn.Close()

	sendFrame := func(reqID, msgType string, payload any) {
		raw, _ := json.Marshal(map[string]any{
			"v":       1,
			"type":    msgType,
			"req_id":  reqID,
			"ts":      time.Now().UnixMilli(),
			"payload": payload,
		})
		if err := conn.WriteMessage(gws.TextMessage, raw); err != nil {
			t.Fatalf("ws write %s: %v", msgType, err)
		}
	}

	readUntilType := func(want string) map[string]any {
		_ = conn.SetReadDeadline(time.Now().Add(3 * time.Second))
		for {
			_, msg, err := conn.ReadMessage()
			if err != nil {
				t.Fatalf("waiting for %s: %v", want, err)
			}
			var env map[string]any
			_ = json.Unmarshal(msg, &env)
			if env["type"] == want {
				return env
			}
		}
	}

	sendFrame("auth-1", websocket.MsgAuthenticate, map[string]any{
		"token":          tok,
		"client_version": "0.1.0",
	})
	readUntilType(websocket.MsgAuthenticated)

	sendFrame("join-1", websocket.MsgJoinRoom, map[string]any{
		"mode":      "quickplay",
		"pond_id":   "pond_subang",
		"room_type": "public",
	})
	readUntilType(websocket.MsgRoomJoined)

	sendFrame("sit-1", websocket.MsgStationAction, map[string]any{"action": "sit", "station_id": 5})
	readUntilType(websocket.MsgStationUpdated)
	sendFrame("bait-1", websocket.MsgAttachBait, map[string]any{"bait_id": "bait_pelet_standar"})
	readUntilType(websocket.MsgBaitAttached)

	// Send CAST_REQUEST with req_id="cast-dup-1", then immediately replay the same req_id -> must receive ERR_REPLAY_DETECTED!
	sendFrame("cast-dup-1", websocket.MsgCastRequest, map[string]any{"power": 0.5, "dir_x": 0.0, "dir_z": 1.0})
	readUntilType(websocket.MsgCastAccepted)

	sendFrame("cast-dup-1", websocket.MsgCastRequest, map[string]any{"power": 0.5, "dir_x": 0.0, "dir_z": 1.0})
	errEnv := readUntilType(websocket.MsgError)
	p, _ := errEnv["payload"].(map[string]any)
	if p["code"] != "ERR_REPLAY_DETECTED" {
		t.Fatalf("expected ERR_REPLAY_DETECTED on replayed req_id, got %+v", p)
	}

	// Verify graceful shutdown closes active sockets & rooms cleanly
	shCtx, shCancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer shCancel()
	inst.Gateway.Shutdown(shCtx)
	inst.Matchmaking.ShutdownAllRooms()
	time.Sleep(120 * time.Millisecond)

	if got := inst.Gateway.Metrics().ConnectedSockets.Load(); got != 0 {
		t.Fatalf("expected 0 connected sockets after Gateway.Shutdown, got %d", got)
	}
	if rooms := inst.Matchmaking.ActiveRoomCount(); rooms != 0 {
		t.Fatalf("expected 0 active rooms after ShutdownAllRooms, got %d", rooms)
	}
}

func TestGearDurabilityRepairAndLapakRotation(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	inst := server.NewInstance(server.Options{
		RootCtx:        ctx,
		JWTSecret:      "unit-test-super-secret-32-bytes-minimum!!",
		TickRateHz:     15,
		ReconnectGrace: 10 * time.Second,
	})
	ts := httptest.NewServer(inst.Handler)
	defer ts.Close()

	tok, uid := registerGuestUser(t, ts.URL, "RepairAngler")
	// Simulate 20 pts of wear on starter rod
	if _, err := inst.Store.AdjustEquipmentDurability(ctx, uid, "rod_bamboo_starter", -20); err != nil {
		t.Fatalf("degrade durability: %v", err)
	}
	body, _ := json.Marshal(map[string]string{
		"equipment_id":    "rod_bamboo_starter",
		"idempotency_key": "rep_test_001",
	})
	req, _ := http.NewRequest(http.MethodPost, ts.URL+"/api/v1/shop/repair-equipment", bytes.NewReader(body))
	req.Header.Set("Authorization", "Bearer "+tok)
	req.Header.Set("Content-Type", "application/json")
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatalf("POST repair-equipment: %v", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("expected 200 on repair-equipment, got %d", resp.StatusCode)
	}
	var out struct {
		CostGold  int64 `json:"cost_gold"`
		Equipment struct {
			DurabilityCurrent int `json:"durability_current"`
		} `json:"equipment"`
	}
	_ = json.NewDecoder(resp.Body).Decode(&out)
	if out.CostGold != 40 || out.Equipment.DurabilityCurrent != 100 {
		t.Fatalf("expected cost=40 and durability=100, got %+v", out)
	}

	// Test Tournament Lapak Rotation over WS
	wsURL := "ws" + strings.TrimPrefix(ts.URL, "http") + "/ws"
	conn, _, err := gws.DefaultDialer.Dial(wsURL, nil)
	if err != nil {
		t.Fatalf("ws dial: %v", err)
	}
	defer conn.Close()
	send := func(msgType string, payload any) {
		raw, _ := json.Marshal(map[string]any{"v": 1, "type": msgType, "ts": time.Now().UnixMilli(), "payload": payload})
		_ = conn.WriteMessage(gws.TextMessage, raw)
	}
	waitType := func(want string) map[string]any {
		_ = conn.SetReadDeadline(time.Now().Add(3 * time.Second))
		for {
			_, m, errR := conn.ReadMessage()
			if errR != nil {
				t.Fatalf("wait %s: %v", want, errR)
			}
			var e map[string]any
			_ = json.Unmarshal(m, &e)
			if e["type"] == want {
				return e
			}
		}
	}
	send(websocket.MsgAuthenticate, map[string]any{"token": tok, "client_version": "0.1.0"})
	waitType(websocket.MsgAuthenticated)
	send(websocket.MsgJoinRoom, map[string]any{"mode": "quickplay", "pond_id": "pond_subang", "room_type": "public"})
	waitType(websocket.MsgRoomJoined)
	send(websocket.MsgStationAction, map[string]any{"action": "sit", "station_id": 7})
	waitType(websocket.MsgStationUpdated)
	send(websocket.MsgStationAction, map[string]any{"action": "rotate_lapaks"})
	rot := waitType(websocket.MsgStationUpdated)
	p, _ := rot["payload"].(map[string]any)
	if p["action"] != "rotate" {
		t.Fatalf("expected rotate station action, got %+v", p)
	}
}

func registerGuestUser(t *testing.T, baseURL, name string) (string, string) {
	t.Helper()
	body, _ := json.Marshal(map[string]string{"display_name": name})
	resp, err := http.Post(baseURL+"/api/v1/auth/guest", "application/json", bytes.NewReader(body))
	if err != nil {
		t.Fatalf("register guest: %v", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		t.Fatalf("register guest status %d", resp.StatusCode)
	}
	var out struct {
		AccessToken string `json:"access_token"`
		User        struct {
			ID string `json:"id"`
		} `json:"user"`
	}
	_ = json.NewDecoder(resp.Body).Decode(&out)
	return out.AccessToken, out.User.ID
}
