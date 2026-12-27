package main

import (
	"bytes"
	"context"
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"os/signal"
	"strings"
	"sync"
	"syscall"
	"time"

	"github.com/gorilla/websocket"
)

type wsEnvelope struct {
	Version  int            `json:"v"`
	Type     string         `json:"type"`
	ReqID    string         `json:"req_id,omitempty"`
	RoomID   string         `json:"room_id,omitempty"`
	PlayerID string         `json:"player_id,omitempty"`
	Seq      uint64         `json:"seq,omitempty"`
	TS       int64          `json:"ts"`
	Payload  map[string]any `json:"payload"`
}

type peerSpec struct {
	Name      string
	StationID int
	AimRad    float64
	Power     float64
	ChatLine  string
	EmoteID   string
}

func httpJSON(method, url, token string, body any) (map[string]any, error) {
	var rdr io.Reader
	if body != nil {
		b, err := json.Marshal(body)
		if err != nil {
			return nil, err
		}
		rdr = bytes.NewReader(b)
	}
	req, err := http.NewRequest(method, url, rdr)
	if err != nil {
		return nil, err
	}
	req.Header.Set("Content-Type", "application/json")
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	resp, err := (&http.Client{Timeout: 10 * time.Second}).Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	raw, _ := io.ReadAll(resp.Body)
	if resp.StatusCode >= 400 {
		return nil, fmt.Errorf("HTTP %d: %s", resp.StatusCode, string(raw))
	}
	var out map[string]any
	if err := json.Unmarshal(raw, &out); err != nil {
		return nil, err
	}
	return out, nil
}

func runPeer(ctx context.Context, httpBase, wsURL, roomID string, spec peerSpec, idx int) {
	authResp, err := httpJSON("POST", httpBase+"/api/v1/auth/guest", "", map[string]any{
		"display_name": spec.Name,
		"device_id":    fmt.Sprintf("showcase5p_peer_%d_%d", idx, time.Now().UnixNano()),
	})
	if err != nil {
		log.Printf("[%s] auth failed: %v", spec.Name, err)
		return
	}
	token, _ := authResp["access_token"].(string)
	userObj, _ := authResp["user"].(map[string]any)
	playerID, _ := userObj["id"].(string)

	// Craft a real 98%-matched Lele Amis Oplosan recipe so peers attract fast bites & land real server catches!
	peerBaitID := "bait_pelet_standar"
	if craftResp, errC := httpJSON("POST", httpBase+"/api/v1/baits/craft", token, map[string]any{
		"recipe_name":    "Lele Amis Gacor",
		"ingredients":    map[string]int{"ing_pelet_halus": 2, "ing_tepung_kanji": 1, "ing_essen_lele": 1},
		"target_species": "lele_master",
		"save_recipe":    true,
	}); errC == nil {
		if bid, ok := craftResp["bait_item_id"].(string); ok && bid != "" {
			peerBaitID = bid
		} else if bObj, ok := craftResp["crafted_stack"].(map[string]any); ok {
			if bid2, ok2 := bObj["item_id"].(string); ok2 && bid2 != "" {
				peerBaitID = bid2
			}
		}
	}
	log.Printf("[%s] crafted specialist bait=%s", spec.Name, peerBaitID)

	conn, _, err := websocket.DefaultDialer.Dial(wsURL, nil)
	if err != nil {
		log.Printf("[%s] ws dial failed: %v", spec.Name, err)
		return
	}
	defer conn.Close()

	var writeMu sync.Mutex
	var seq uint64
	send := func(msgType string, payload map[string]any) {
		writeMu.Lock()
		defer writeMu.Unlock()
		seq++
		env := wsEnvelope{
			Version:  1,
			Type:     msgType,
			RoomID:   roomID,
			PlayerID: playerID,
			Seq:      seq,
			TS:       time.Now().UnixMilli(),
			Payload:  payload,
		}
		_ = conn.WriteJSON(env)
	}

	send("AUTHENTICATE", map[string]any{"token": token, "client_version": "0.5.0"})
	time.Sleep(180 * time.Millisecond)
	send("JOIN_ROOM", map[string]any{"mode": "direct", "room_id": roomID})
	time.Sleep(240 * time.Millisecond)
	send("STATION_ACTION", map[string]any{"action": "sit", "station_id": spec.StationID})
	time.Sleep(180 * time.Millisecond)
	send("EQUIP_STATE", map[string]any{"rod_equipped": true, "rod_id": "rod_bamboo_starter"})

	log.Printf("[%s] seated at Lapak #%d in room %s", spec.Name, spec.StationID, roomID)

	var stateMu sync.Mutex
	phase := "idle"
	encID := ""
	canLand := false
	tension := 0.0
	fightPhase := "pump_and_reel"
	tournEnded := false

	// Reader goroutine
	go func() {
		for {
			var env wsEnvelope
			if err := conn.ReadJSON(&env); err != nil {
				log.Printf("[%s] ws_read_exit: %v", spec.Name, err)
				return
			}
			pid, _ := env.Payload["player_id"].(string)
			switch env.Type {
			case "ERROR":
				log.Printf("[%s] WS_ERROR: %v", spec.Name, env.Payload)
			case "RULE_VIOLATION":
				log.Printf("[%s] RULE_VIOLATION: %v", spec.Name, env.Payload)
			case "ROOM_JOINED":
				log.Printf("[%s] WS_ROOM_JOINED room=%v", spec.Name, env.Payload["room_id"])
			case "CAST_ACCEPTED":
				if pid == playerID {
					log.Printf("[%s] CAST_ACCEPTED dist=%v", spec.Name, env.Payload["distance_m"])
				}
			case "BITE_EVENT":
				if pid == playerID {
					eid, _ := env.Payload["encounter_id"].(string)
					log.Printf("[%s] BITE_EVENT enc=%s", spec.Name, eid)
					stateMu.Lock()
					encID = eid
					phase = "biting"
					stateMu.Unlock()
					// Natural human reaction inside sweet spot (260-480ms)
					go func(id string) {
						time.Sleep(time.Duration(260+idx*60) * time.Millisecond)
						send("HOOK_REQUEST", map[string]any{"encounter_id": id})
					}(eid)
				}
			case "HOOK_RESULT":
				if pid == playerID {
					hooked, _ := env.Payload["hooked"].(bool)
					log.Printf("[%s] HOOK_RESULT hooked=%v reason=%v", spec.Name, hooked, env.Payload["reason"])
					stateMu.Lock()
					if hooked {
						phase = "fighting"
						canLand = false
						tension = 0.25
						fightPhase = "pump_and_reel"
					} else {
						phase = "idle"
						encID = ""
					}
					stateMu.Unlock()
					if hooked {
						send("DRAG_UPDATE", map[string]any{"drag": 0.36})
					}
				}
			case "FIGHT_STATE":
				if pid == playerID {
					cl, _ := env.Payload["can_land"].(bool)
					t, _ := env.Payload["tension"].(float64)
					fp, _ := env.Payload["phase"].(string)
					stateMu.Lock()
					canLand = cl
					tension = t
					if fp != "" {
						fightPhase = fp
					}
					eid := encID
					pNow := phase
					stateMu.Unlock()
					if cl && pNow == "fighting" && eid != "" {
						stateMu.Lock()
						phase = "landing"
						stateMu.Unlock()
						send("LANDING_REQUEST", map[string]any{"encounter_id": eid})
					}
				}
			case "FIGHT_EVENT":
				if pid == playerID {
					ev, _ := env.Payload["event"].(string)
					if ev != "bobber_bite" {
						log.Printf("[%s] FIGHT_EVENT ev=%s reason=%v", spec.Name, ev, env.Payload["reason"])
					}
					if ev == "nettable" {
						stateMu.Lock()
						eid := encID
						pNow := phase
						if pNow == "fighting" && eid != "" {
							phase = "landing"
						}
						stateMu.Unlock()
						if pNow == "fighting" && eid != "" {
							send("LANDING_REQUEST", map[string]any{"encounter_id": eid})
						}
					} else if ev == "bite_missed" || ev == "line_snapped" || ev == "rod_snapped" || ev == "fish_escaped" || ev == "line_retrieved" {
						if ev == "rod_snapped" {
							go func() {
								_, _ = httpJSON("POST", httpBase+"/api/v1/shop/repair-equipment", token, map[string]any{"equipment_id": "rod_bamboo_starter"})
							}()
						}
						stateMu.Lock()
						phase = "idle"
						encID = ""
						canLand = false
						stateMu.Unlock()
					}
				}
			case "LANDING_RESULT":
				if pid == playerID {
					wt, _ := env.Payload["weight_kg"].(float64)
					valid, _ := env.Payload["is_valid_catch"].(bool)
					log.Printf("[%s] LANDED %.2f kg (valid=%v)", spec.Name, wt, valid)
					stateMu.Lock()
					phase = "idle"
					encID = ""
					canLand = false
					stateMu.Unlock()
				}
			case "TOURNAMENT_STATE":
				st, _ := env.Payload["state"].(string)
				if st == "ENDING" {
					stateMu.Lock()
					tournEnded = true
					stateMu.Unlock()
				}
			}
		}
	}()

	// Send staggered social chat & emotes so the pond feels genuinely alive!
	go func() {
		select {
		case <-ctx.Done():
			return
		case <-time.After(time.Duration(4+idx*5) * time.Second):
			send("CHAT_MESSAGE", map[string]any{"channel": "room", "message": spec.ChatLine})
		}
		select {
		case <-ctx.Done():
			return
		case <-time.After(time.Duration(10+idx*4) * time.Second):
			send("PLAYER_EMOTE", map[string]any{"emote_id": spec.EmoteID})
		}
	}()

	// Stagger initial cast slightly so peers look organic
	time.Sleep(time.Duration(400+idx*550) * time.Millisecond)

	ticker := time.NewTicker(180 * time.Millisecond)
	defer ticker.Stop()

	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			stateMu.Lock()
			p := phase
			eid := encID
			cl := canLand
			tens := tension
			fp := fightPhase
			ended := tournEnded
			stateMu.Unlock()

			if ended {
				return
			}
			switch p {
			case "idle":
				send("ATTACH_BAIT", map[string]any{"bait_id": peerBaitID, "bait_size": "medium"})
				time.Sleep(180 * time.Millisecond)
				send("CAST_REQUEST", map[string]any{
					"standing_cast": false,
					"power":         spec.Power,
					"dir_x":         spec.AimRad,
					"dir_z":         1.0,
					"distance":      11.0 + spec.Power*9.0,
					"angle_deg":     42.0,
					"rig_type":      "float",
					"depth_setting": "mid",
				})
				stateMu.Lock()
				phase = "waiting"
				stateMu.Unlock()
			case "fighting":
				if cl && eid != "" {
					send("LANDING_REQUEST", map[string]any{"encounter_id": eid})
					stateMu.Lock()
					phase = "landing"
					stateMu.Unlock()
				} else if eid != "" {
					reelRate := 0.72
					rodAng := 55.0
					if fp == "fish_run" || tens > 0.58 {
						reelRate = 0.0
						rodAng = 46.0
					} else if fp == "mud_dive" {
						reelRate = 0.32
						rodAng = 66.0
					}
					send("REEL_ACTION", map[string]any{
						"encounter_id": eid,
						"reel_rate":    reelRate,
						"rod_angle":    rodAng,
						"rod_steer":    0.0,
					})
				}
			}
		}
	}
}

func main() {
	httpURL := flag.String("server", "http://127.0.0.1:18080", "HTTP base URL")
	durSec := flag.Int("duration", 74, "Tournament duration in seconds")
	roomFile := flag.String("room-file", "/tmp/galatama_showcase_room.txt", "File to write created room_id")
	flag.Parse()

	base := strings.TrimRight(*httpURL, "/")
	wsURL := "ws" + strings.TrimPrefix(base, "http") + "/ws"

	// Create the real 5-player Tournament room via Peer #1's auth token
	hostAuth, err := httpJSON("POST", base+"/api/v1/auth/guest", "", map[string]any{
		"display_name": "PanitiaHost",
		"device_id":    fmt.Sprintf("showcase5p_host_%d", time.Now().UnixNano()),
	})
	if err != nil {
		log.Fatalf("host auth failed: %v", err)
	}
	hostToken, _ := hostAuth["access_token"].(string)

	createResp, err := httpJSON("POST", base+"/api/v1/rooms", hostToken, map[string]any{
		"pond_id":          "pond_jakarta_lele",
		"room_type":        "tournament",
		"max_players":      50,
		"ranking_mode":     "heaviest_single",
		"duration_seconds": *durSec,
	})
	if err != nil {
		log.Fatalf("create tournament room failed: %v", err)
	}
	roomObj, _ := createResp["room"].(map[string]any)
	roomID, _ := roomObj["room_id"].(string)
	if roomID == "" {
		log.Fatalf("missing room_id in response: %v", createResp)
	}
	if err := os.WriteFile(*roomFile, []byte(roomID+"\n"), 0o644); err != nil {
		log.Fatalf("write room file failed: %v", err)
	}
	log.Printf("SHOWCASE_TOURNAMENT_ROOM_READY room_id=%s duration=%ds", roomID, *durSec)

	ctx, cancel := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer cancel()

	peers := []peerSpec{
		{Name: "KangAsep_JKT", StationID: 12, AimRad: -0.10, Power: 0.62, ChatLine: "Lapak 12 rame blukutuk lur!", EmoteID: "wave"},
		{Name: "BangBaim_PRO", StationID: 13, AimRad: 0.06, Power: 0.78, ChatLine: "Awas narik babon di tengah!", EmoteID: "cheer"},
		{Name: "TehSari_BDG", StationID: 15, AimRad: -0.05, Power: 0.55, ChatLine: "Oplosan amis gurih gacor banget!", EmoteID: "thumbs"},
		{Name: "OmDedi_SBY", StationID: 16, AimRad: 0.12, Power: 0.84, ChatLine: "Gas kejar Induk C1!", EmoteID: "trophy"},
	}

	var wg sync.WaitGroup
	for i, sp := range peers {
		wg.Add(1)
		go func(idx int, p peerSpec) {
			defer wg.Done()
			runPeer(ctx, base, wsURL, roomID, p, idx)
		}(i, sp)
	}

	// Automatically exit cleanly after tournament duration + 15s grace
	go func() {
		select {
		case <-ctx.Done():
		case <-time.After(time.Duration(*durSec+20) * time.Second):
			cancel()
		}
	}()

	wg.Wait()
	log.Printf("SHOWCASE_5P_PEERS_DONE")
}
