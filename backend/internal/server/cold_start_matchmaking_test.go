package server_test

import (
	"encoding/json"
	"net/http"
	"testing"
	"time"

	"galatama/backend/internal/websocket"
)

func TestBusiestRoomColdStartMatchmakingAndTelemetry(t *testing.T) {
	_, ts, wsURL := newFullGameplayTestServer(t)

	tokA, idA := mustGuest(t, ts.URL, "AnglerSubang1")
	tokB, _ := mustGuest(t, ts.URL, "AnglerJakarta2")
	tokC, _ := mustGuest(t, ts.URL, "AnglerTurnamen3")

	// Initially 0 online players and no busiest room
	resp0, err := http.Get(ts.URL + "/api/v1/rooms")
	if err != nil || resp0.StatusCode != http.StatusOK {
		t.Fatalf("initial GET /api/v1/rooms failed: %v", err)
	}
	var list0 struct {
		TotalOnline int             `json:"total_online_players"`
		BusiestRoom json.RawMessage `json:"busiest_room"`
	}
	decodeBody(t, resp0, &list0)
	if list0.TotalOnline != 0 || string(list0.BusiestRoom) != "null" {
		t.Fatalf("expected 0 online & null busiest_room initially, got total=%d busiest=%s", list0.TotalOnline, string(list0.BusiestRoom))
	}

	// Player C joins a PAID Tournament room at pond_bogor_vip — free "busiest" matchmaking MUST NOT hijack players into paid ticket rooms!
	cC := dialWS(t, wsURL)
	authWS(t, cC, tokC, "")
	writeWSEnv(t, cC, 1, websocket.MsgJoinRoom, 1, map[string]any{
		"mode":      "quickplay",
		"pond_id":   "pond_bogor_vip",
		"room_type": "tournament",
	})
	_ = readUntilType(t, cC, websocket.MsgRoomJoined, 2*time.Second)
	_ = readUntilType(t, cC, websocket.MsgRoomSnapshot, 2*time.Second)

	// Player A joins a free Public room at pond_subang
	cA := dialWS(t, wsURL)
	authWS(t, cA, tokA, "")
	writeWSEnv(t, cA, 1, websocket.MsgJoinRoom, 1, map[string]any{
		"mode":      "quickplay",
		"pond_id":   "pond_subang",
		"room_type": "public",
	})
	joinedARaw := readUntilType(t, cA, websocket.MsgRoomJoined, 2*time.Second)
	_ = readUntilType(t, cA, websocket.MsgRoomSnapshot, 2*time.Second)
	var joinedA struct {
		RoomID string `json:"room_id"`
		PondID string `json:"pond_id"`
	}
	_ = json.Unmarshal(joinedARaw, &joinedA)

	// GET /api/v1/rooms must advertise total_online_players=2 and busiest_room = Player A's free pond_subang room!
	resp1, err := http.Get(ts.URL + "/api/v1/rooms")
	if err != nil || resp1.StatusCode != http.StatusOK {
		t.Fatalf("GET /api/v1/rooms failed: %v", err)
	}
	var list1 struct {
		TotalOnline int `json:"total_online_players"`
		BusiestRoom *struct {
			RoomID         string `json:"room_id"`
			PondID         string `json:"pond_id"`
			CurrentPlayers int    `json:"current_players"`
		} `json:"busiest_room"`
	}
	decodeBody(t, resp1, &list1)
	if list1.TotalOnline != 2 || list1.BusiestRoom == nil || list1.BusiestRoom.RoomID != joinedA.RoomID || list1.BusiestRoom.PondID != "pond_subang" {
		t.Fatalf("expected busiest_room=%s (pond_subang) with total=2, got total=%d busiest=%+v", joinedA.RoomID, list1.TotalOnline, list1.BusiestRoom)
	}

	// REST POST /api/v1/matchmaking/busiest also resolves Player A's exact room
	restBusiest := postJSON(t, ts.URL+"/api/v1/matchmaking/busiest", tokB, map[string]any{
		"fallback_pond_id": "pond_jakarta_lele",
	})
	if restBusiest.StatusCode != http.StatusOK {
		t.Fatalf("POST /api/v1/matchmaking/busiest failed: %d", restBusiest.StatusCode)
	}
	var restOut struct {
		Room struct {
			RoomID string `json:"room_id"`
		} `json:"room"`
	}
	decodeBody(t, restBusiest, &restOut)
	if restOut.Room.RoomID != joinedA.RoomID {
		t.Fatalf("expected REST busiest room %s, got %s", joinedA.RoomID, restOut.Room.RoomID)
	}

	// Player B clicks "Gabung Kolam Teramai" via WebSocket JOIN_ROOM mode="busiest" while having pond_jakarta_lele selected!
	// Must still land in Player A's pond_subang room so the 2 online players meet immediately!
	cB := dialWS(t, wsURL)
	authWS(t, cB, tokB, "")
	writeWSEnv(t, cB, 1, websocket.MsgJoinRoom, 1, map[string]any{
		"mode":    "busiest",
		"pond_id": "pond_jakarta_lele",
	})
	joinedBRaw := readUntilType(t, cB, websocket.MsgRoomJoined, 2*time.Second)
	snapBRaw := readUntilType(t, cB, websocket.MsgRoomSnapshot, 2*time.Second)

	var joinedB struct {
		RoomID string `json:"room_id"`
		PondID string `json:"pond_id"`
	}
	_ = json.Unmarshal(joinedBRaw, &joinedB)
	if joinedB.RoomID != joinedA.RoomID || joinedB.PondID != "pond_subang" {
		t.Fatalf("expected busiest matchmaking to place Player B into Player A's room %s (pond_subang), got %s (%s)", joinedA.RoomID, joinedB.RoomID, joinedB.PondID)
	}

	var snapB struct {
		Players []struct {
			PlayerID string `json:"player_id"`
		} `json:"players"`
	}
	_ = json.Unmarshal(snapBRaw, &snapB)
	foundA := false
	for _, p := range snapB.Players {
		if p.PlayerID == idA {
			foundA = true
		}
	}
	if !foundA || len(snapB.Players) != 2 {
		t.Fatalf("expected Player B snapshot to contain both real players (including A=%s), got %+v", idA, snapB.Players)
	}
}
