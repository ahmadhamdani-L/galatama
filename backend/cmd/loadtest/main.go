package main

import (
	"bytes"
	"context"
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"log/slog"
	"math"
	"net/http"
	"net/http/httptest"
	"os"
	"sort"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"galatama/backend/internal/server"
	"galatama/backend/internal/websocket"

	gws "github.com/gorilla/websocket"
)

type serverMetricsSnapshot struct {
	ActiveRooms        int     `json:"active_rooms"`
	ActivePlayers      int     `json:"active_players"`
	ActiveEncounters   int64   `json:"active_encounters"`
	ValidCatchesTotal  uint64  `json:"valid_catches_total"`
	FoulHooksTotal     uint64  `json:"foul_hooks_total"`
	EscapesOrSnaps     uint64  `json:"escapes_or_snaps_total"`
	RoomTickDelayAvgMs float64 `json:"room_tick_delay_avg_ms"`
	RoomTickDelayMaxMs float64 `json:"room_tick_delay_max_ms"`
	RoomMaxQueueDepth  int64   `json:"room_max_queue_depth"`
	RoomDroppedCmds    uint64  `json:"room_dropped_cmds"`
	ConnectedSockets   int64   `json:"connected_sockets"`
	MessagesIn         uint64  `json:"messages_in"`
	MessagesOut        uint64  `json:"messages_out"`
	BytesIn            uint64  `json:"bytes_in"`
	BytesOut           uint64  `json:"bytes_out"`
	ErrorsOut          uint64  `json:"errors_out"`
	WSDroppedFrames    uint64  `json:"ws_dropped_frames"`
	WSQueueHighWater   int64   `json:"ws_queue_high_water"`
	Goroutines         int     `json:"goroutines"`
	HeapAllocBytes     uint64  `json:"heap_alloc_bytes"`
	SysMemoryBytes     uint64  `json:"sys_memory_bytes"`
	CPUUserMs          int64   `json:"cpu_user_ms"`
	CPUSysMs           int64   `json:"cpu_sys_ms"`
}

func main() {
	baseURL := flag.String("url", "", "Target server base URL (e.g. http://127.0.0.1:8080). If empty, starts an in-process server.")
	numRooms := flag.Int("rooms", 1, "Number of concurrent rooms")
	playersPerRoom := flag.Int("players", 50, "Number of real WebSocket players per room (max 50)")
	durationSec := flag.Int("duration", 6, "Steady-state simulation duration in seconds")
	reconnectRatio := flag.Float64("reconnect-ratio", 0.2, "Fraction of players tested for mid-session disconnect & resume_token reconnect")
	roomType := flag.String("room-type", "public", "Room type: public | tournament")
	chatEnabled := flag.Bool("chat", true, "Send periodic room chat messages during simulation")
	strict := flag.Bool("strict", false, "Fail if metrics are unavailable or players, reconnects, commands or frames were lost")
	invalidProbes := flag.Bool("invalid-probes", true, "Inject malformed/illegal WebSocket frames to verify server resilience")
	flag.Parse()

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	targetHTTP := strings.TrimRight(*baseURL, "/")
	if targetHTTP == "" {
		quietLogger := slog.New(slog.NewTextHandler(io.Discard, nil))
		inst := server.NewInstance(server.Options{
			RootCtx:        ctx,
			Logger:         quietLogger,
			TickRateHz:     15,
			ReconnectGrace: 30 * time.Second,
			BiteDelayScale: 0.25,
		})
		ts := httptest.NewServer(inst.Handler)
		defer ts.Close()
		targetHTTP = ts.URL
	}
	targetWS := "ws" + strings.TrimPrefix(targetHTTP, "http") + "/ws"

	totalPlayers := (*numRooms) * (*playersPerRoom)
	fmt.Printf("=== GALATAMA REALTIME MULTIPLAYER LOAD TEST ===\n")
	fmt.Printf("Target: %s | Rooms: %d | Players/Room: %d | Total Concurrent Players: %d | Duration: %ds\n",
		targetHTTP, *numRooms, *playersPerRoom, totalPlayers, *durationSec)

	startMetrics, startErr := fetchMetrics(targetHTTP)
	if *strict && startErr != nil {
		fmt.Fprintln(os.Stderr, "Metrics unavailable:", startErr)
		os.Exit(1)
	}
	testStart := time.Now()

	// Pre-register 1 owner per room and create distinct public rooms so multi-room isolation is deterministic
	httpClient := &http.Client{Timeout: 10 * time.Second}
	roomIDs := make([]string, *numRooms)

	var authLatenciesMu sync.Mutex
	authLatenciesMs := make([]float64, 0, totalPlayers)

	type playerCreds struct {
		Token       string
		PlayerID    string
		DisplayName string
		RoomID      string
		SlotIdx     int
	}
	creds := make([]playerCreds, totalPlayers)

	// Register all accounts concurrently (bounded worker pool = 32)
	sem := make(chan struct{}, 32)
	var regWG sync.WaitGroup
	var regFailures atomic.Int64

	for i := 0; i < totalPlayers; i++ {
		regWG.Add(1)
		go func(idx int) {
			defer regWG.Done()
			sem <- struct{}{}
			defer func() { <-sem }()

			t0 := time.Now()
			tok, pid, name, err := registerGuest(httpClient, targetHTTP, fmt.Sprintf("Tester_%03d", idx+1))
			lat := float64(time.Since(t0).Microseconds()) / 1000.0
			if err != nil {
				regFailures.Add(1)
				return
			}
			authLatenciesMu.Lock()
			authLatenciesMs = append(authLatenciesMs, lat)
			authLatenciesMu.Unlock()

			creds[idx] = playerCreds{
				Token:       tok,
				PlayerID:    pid,
				DisplayName: name,
				SlotIdx:     idx % (*playersPerRoom),
			}
		}(i)
	}
	regWG.Wait()
	if regFailures.Load() > 0 {
		fmt.Printf("FATAL: %d guest registrations failed\n", regFailures.Load())
		os.Exit(1)
	}

	for r := 0; r < *numRooms; r++ {
		ownerToken := creds[r*(*playersPerRoom)].Token
		rid, err := createRoom(httpClient, targetHTTP, ownerToken, "pond_subang", *roomType, *playersPerRoom)
		if err != nil {
			fmt.Printf("FATAL: create room %d failed: %v\n", r, err)
			os.Exit(1)
		}
		roomIDs[r] = rid
		for p := 0; p < *playersPerRoom; p++ {
			creds[r*(*playersPerRoom)+p].RoomID = rid
		}
	}

	var (
		rttMu              sync.Mutex
		pingRTTMs          = make([]float64, 0, totalPlayers*8)
		joinSuccess        atomic.Int64
		joinFailures       atomic.Int64
		reconnectAttempted atomic.Int64
		reconnectSucceeded atomic.Int64
		castsAccepted      atomic.Int64
		catchesLanded      atomic.Int64
		clientMsgsRecv     atomic.Uint64
		clientMsgsSent     atomic.Uint64
	)

	simCtx, simCancel := context.WithTimeout(ctx, time.Duration(*durationSec+2)*time.Second)
	defer simCancel()

	var simWG sync.WaitGroup
	dialSem := make(chan struct{}, 64) // Bounded handshake ramp to avoid overflowing OS TCP listen backlog on 1,000-client localhost bursts
	reconnectMod := 0
	if *reconnectRatio > 0 {
		reconnectMod = int(math.Max(1, math.Round(1.0 / *reconnectRatio)))
	}

	for i := 0; i < totalPlayers; i++ {
		simWG.Add(1)
		shouldReconnect := reconnectMod > 0 && (i%reconnectMod == 0)
		go func(pc playerCreds, testReconnect, sendChat, sendInvalid bool) {
			defer simWG.Done()
			runSimulatedAngler(
				simCtx,
				dialSem,
				targetWS,
				pc.Token,
				pc.RoomID,
				pc.SlotIdx,
				testReconnect,
				sendChat,
				sendInvalid,
				&joinSuccess,
				&joinFailures,
				&reconnectAttempted,
				&reconnectSucceeded,
				&castsAccepted,
				&catchesLanded,
				&clientMsgsSent,
				&clientMsgsRecv,
				func(rtt float64) {
					rttMu.Lock()
					pingRTTMs = append(pingRTTMs, rtt)
					rttMu.Unlock()
				},
			)
		}(creds[i], shouldReconnect, *chatEnabled && (i%10 == 0), *invalidProbes && (i%25 == 0))
	}

	// Sample peak metrics halfway through steady-state simulation
	time.Sleep(time.Duration(*durationSec)*time.Second/2 + 250*time.Millisecond)
	midMetrics, midErr := fetchMetrics(targetHTTP)

	simWG.Wait()
	elapsedSec := time.Since(testStart).Seconds()
	endMetrics, endErr := fetchMetrics(targetHTTP)
	if *strict && (midErr != nil || endErr != nil) {
		fmt.Fprintln(os.Stderr, "Metrics unavailable:", midErr, endErr)
		os.Exit(1)
	}

	deltaMsgIn := endMetrics.MessagesIn - startMetrics.MessagesIn
	deltaMsgOut := endMetrics.MessagesOut - startMetrics.MessagesOut
	deltaBytesIn := endMetrics.BytesIn - startMetrics.BytesIn
	deltaBytesOut := endMetrics.BytesOut - startMetrics.BytesOut
	deltaCPUms := (endMetrics.CPUUserMs + endMetrics.CPUSysMs) - (startMetrics.CPUUserMs + startMetrics.CPUSysMs)

	fmt.Printf("\n--- MEASURED RESULTS ---\n")
	fmt.Printf("Joined Players            : %d / %d (Join Failures: %d | Peak Active Rooms: %d, Peak Active Sockets: %d)\n",
		joinSuccess.Load(), totalPlayers, joinFailures.Load(), midMetrics.ActiveRooms, midMetrics.ConnectedSockets)
	if reconnectAttempted.Load() > 0 {
		rate := 100.0 * float64(reconnectSucceeded.Load()) / float64(reconnectAttempted.Load())
		fmt.Printf("Reconnect Recovery        : %d / %d (%.1f%% success)\n",
			reconnectSucceeded.Load(), reconnectAttempted.Load(), rate)
	}
	fmt.Printf("Realtime Fishing Activity : %d Casts Accepted | %d Valid Catches | %d Foul Hooks | %d Escapes/Snaps\n",
		castsAccepted.Load(),
		endMetrics.ValidCatchesTotal-startMetrics.ValidCatchesTotal,
		endMetrics.FoulHooksTotal-startMetrics.FoulHooksTotal,
		endMetrics.EscapesOrSnaps-startMetrics.EscapesOrSnaps)
	fmt.Printf("Server Tick & Queue Health: TickDelay avg=%.3fms max=%.3fms | RoomMaxQueue=%d (dropped=%d) | WSMaxQueue=%d (dropped=%d)\n",
		endMetrics.RoomTickDelayAvgMs, endMetrics.RoomTickDelayMaxMs,
		endMetrics.RoomMaxQueueDepth, endMetrics.RoomDroppedCmds-startMetrics.RoomDroppedCmds,
		endMetrics.WSQueueHighWater, endMetrics.WSDroppedFrames-startMetrics.WSDroppedFrames)
	printPercentiles("HTTP Auth/DB Latency (ms) ", authLatenciesMs)
	printPercentiles("WebSocket PING RTT (ms)   ", pingRTTMs)
	fmt.Printf("Server Throughput In      : %.1f msg/s | %.2f KB/s total (%.2f KB/s per player)\n",
		float64(deltaMsgIn)/elapsedSec, float64(deltaBytesIn)/1024.0/elapsedSec, float64(deltaBytesIn)/1024.0/elapsedSec/float64(totalPlayers))
	fmt.Printf("Server Throughput Out     : %.1f msg/s | %.2f KB/s total (%.2f KB/s per player)\n",
		float64(deltaMsgOut)/elapsedSec, float64(deltaBytesOut)/1024.0/elapsedSec, float64(deltaBytesOut)/1024.0/elapsedSec/float64(totalPlayers))
	fmt.Printf("Server CPU Usage          : %d ms CPU over %.2fs wall (%.1f%% of 1 core)\n",
		deltaCPUms, elapsedSec, (float64(deltaCPUms)/(elapsedSec*1000.0))*100.0)
	fmt.Printf("Server Memory (Peak)      : HeapAlloc = %.2f MB | Sys = %.2f MB | Goroutines = %d\n",
		float64(midMetrics.HeapAllocBytes)/(1024*1024), float64(midMetrics.SysMemoryBytes)/(1024*1024), midMetrics.Goroutines)
	fmt.Printf("Protocol Errors Emitted   : %d\n\n", endMetrics.ErrorsOut-startMetrics.ErrorsOut)
	if *strict {
		expectedReconnects := int64(0)
		if reconnectMod > 0 {
			expectedReconnects = int64((totalPlayers + reconnectMod - 1) / reconnectMod)
		}
		if totalPlayers < 1 || joinSuccess.Load() != int64(totalPlayers) || joinFailures.Load() != 0 ||
			reconnectSucceeded.Load() != expectedReconnects || reconnectAttempted.Load() != expectedReconnects ||
			endMetrics.WSDroppedFrames != startMetrics.WSDroppedFrames || endMetrics.RoomDroppedCmds != startMetrics.RoomDroppedCmds ||
			len(pingRTTMs) == 0 || (!*invalidProbes && endMetrics.ErrorsOut != startMetrics.ErrorsOut) {
			fmt.Fprintln(os.Stderr, "Gameplay or reconnect checks failed")
			os.Exit(1)
		}
	}
}

func runSimulatedAngler(
	ctx context.Context,
	dialSem chan struct{},
	wsURL, token, roomID string,
	slotIdx int,
	testReconnect, sendChat, sendInvalid bool,
	joinSuccess, joinFailures, reconnectAttempted, reconnectSucceeded, castsAccepted, catchesLanded *atomic.Int64,
	msgsSent, msgsRecv *atomic.Uint64,
	recordRTT func(float64),
) {
	dialSem <- struct{}{}
	conn, resumeToken, spawnX, spawnZ, ok := connectAndJoin(wsURL, token, roomID, "", msgsSent, msgsRecv)
	<-dialSem
	if !ok {
		joinFailures.Add(1)
		return
	}
	joinSuccess.Add(1)
	defer func() { _ = conn.Close() }()

	// Realistic Galatama behavior: 60% of anglers sit at their Lapak station and actively cast/hook/fight/land fish; 40% walk along the bank at 12 Hz
	isWalker := (slotIdx % 5) >= 3
	stationID := slotIdx + 1

	var pingMu sync.Mutex
	pendingPings := make(map[string]time.Time)
	var fishEventCh = make(chan string, 32)

	onPongReq := func(reqID string) {
		pingMu.Lock()
		t0, ok := pendingPings[reqID]
		if ok {
			delete(pendingPings, reqID)
		}
		pingMu.Unlock()
		if ok {
			recordRTT(float64(time.Since(t0).Microseconds()) / 1000.0)
		}
	}
	onFishFrame := func(msgType string, payload json.RawMessage) {
		switch msgType {
		case websocket.MsgCastAccepted:
			var p struct {
				StationID int `json:"station_id"`
			}
			if json.Unmarshal(payload, &p) == nil && p.StationID == stationID {
				castsAccepted.Add(1)
			}
		case websocket.MsgBiteEvent:
			select {
			case fishEventCh <- "bite":
			default:
			}
		case websocket.MsgFightState:
			var fs struct {
				CanLand bool `json:"can_land"`
			}
			if json.Unmarshal(payload, &fs) == nil && fs.CanLand {
				select {
				case fishEventCh <- "land":
				default:
				}
			}
		case websocket.MsgLandingResult:
			var lr struct {
				GoldAwarded int64 `json:"gold_awarded"`
			}
			if json.Unmarshal(payload, &lr) == nil && lr.GoldAwarded > 0 {
				select {
				case fishEventCh <- "landed_self":
				default:
				}
			}
		}
	}
	stopReader := startReaderLoopWithReq(conn, msgsRecv, onPongReq, onFishFrame)

	if !isWalker && stationID <= 50 {
		_ = sendWS(conn, websocket.MsgStationAction, 1, map[string]any{
			"action":     "sit",
			"station_id": stationID,
		}, msgsSent)
		time.Sleep(30 * time.Millisecond)
		_ = sendWS(conn, websocket.MsgAttachBait, 2, map[string]any{
			"bait_id":   "bait_pelet_standar",
			"bait_size": "medium",
		}, msgsSent)
		time.Sleep(25 * time.Millisecond)
		_ = sendWS(conn, websocket.MsgCastRequest, 3, map[string]any{
			"power":    0.45,
			"dir_x":    0.0,
			"dir_z":    1.0,
			"distance": 8.0,
		}, msgsSent)
	}
	if sendChat {
		_ = sendWS(conn, websocket.MsgChatMessage, 4, map[string]any{
			"channel": "room",
			"message": fmt.Sprintf("Salam strike dari lapak %d!", stationID),
		}, msgsSent)
	}
	if sendInvalid {
		// Deliberate illegal event probe to verify server rejects safely without destabilizing room
		_ = sendWS(conn, "ILLEGAL_CHEAT_EVENT", 5, map[string]any{"weight_kg": 99.9}, msgsSent)
	}

	moveTicker := time.NewTicker(83 * time.Millisecond) // ~12 Hz controlled movement updates
	pingTicker := time.NewTicker(1 * time.Second)
	defer moveTicker.Stop()
	defer pingTicker.Stop()

	var seq uint64 = 1
	x, z := spawnX, spawnZ
	if z == 0 {
		z = -16.0
	}
	dir := 1.0
	reconnectedAlready := false
	midDeadline := time.Now().Add(2 * time.Second)

	for {
		select {
		case <-ctx.Done():
			close(stopReader)
			return
		case fev := <-fishEventCh:
			if isWalker {
				continue
			}
			switch fev {
			case "bite":
				seq++
				_ = sendWS(conn, websocket.MsgHookRequest, seq, map[string]any{}, msgsSent)
				seq++
				_ = sendWS(conn, websocket.MsgDragUpdate, seq, map[string]any{"drag": 0.45}, msgsSent)
				seq++
				_ = sendWS(conn, websocket.MsgReelAction, seq, map[string]any{"reel_rate": 0.85, "rod_angle": 52.0}, msgsSent)
			case "land":
				seq++
				_ = sendWS(conn, websocket.MsgLandingRequest, seq, map[string]any{}, msgsSent)
			case "landed_self":
				if slotIdx == 0 {
					catchesLanded.Add(1)
				}
			}
		case <-pingTicker.C:
			seq++
			reqID := fmt.Sprintf("p_%d_%d", slotIdx, seq)
			pingMu.Lock()
			pendingPings[reqID] = time.Now()
			pingMu.Unlock()
			_ = sendWSWithReq(conn, reqID, websocket.MsgPing, seq, map[string]any{
				"client_ts": time.Now().UnixMilli(),
			}, msgsSent)
		case <-moveTicker.C:
			if testReconnect && !reconnectedAlready && time.Now().After(midDeadline) {
				reconnectedAlready = true
				reconnectAttempted.Add(1)
				close(stopReader)
				_ = conn.Close()

				time.Sleep(120 * time.Millisecond)
				newConn, newResume, rx, rz, okRe := connectAndJoin(wsURL, token, roomID, resumeToken, msgsSent, msgsRecv)
				if !okRe {
					return
				}
				conn = newConn
				resumeToken = newResume
				x, z = rx, rz
				stopReader = startReaderLoopWithReq(conn, msgsRecv, onPongReq, onFishFrame)
				reconnectSucceeded.Add(1)
				continue
			}

			if isWalker {
				seq++
				x += dir * 0.28 // ~3.36 m/s legal walk along promenade
				if x > 25.0 {
					x = 25.0
					dir = -1.0
				} else if x < -25.0 {
					x = -25.0
					dir = 1.0
				}
				_ = sendWS(conn, websocket.MsgPlayerMove, seq, map[string]any{
					"x":    x,
					"y":    0.0,
					"z":    z,
					"yaw":  0.0,
					"anim": "walk",
					"dt":   0.083,
				}, msgsSent)
			}
		}
	}
}

func connectAndJoin(wsURL, token, roomID, resumeToken string, msgsSent, msgsRecv *atomic.Uint64) (*gws.Conn, string, float64, float64, bool) {
	conn, _, err := gws.DefaultDialer.Dial(wsURL, nil)
	if err != nil {
		return nil, "", 0, 0, false
	}
	if err := sendWS(conn, websocket.MsgAuthenticate, 1, map[string]any{
		"token":          token,
		"client_version": "0.1.0",
		"resume_token":   resumeToken,
	}, msgsSent); err != nil {
		_ = conn.Close()
		return nil, "", 0, 0, false
	}
	if _, ok := waitForType(conn, websocket.MsgAuthenticated, 5*time.Second, msgsRecv); !ok {
		_ = conn.Close()
		return nil, "", 0, 0, false
	}

	if err := sendWS(conn, websocket.MsgJoinRoom, 2, map[string]any{
		"mode":         "direct",
		"room_id":      roomID,
		"resume_token": resumeToken,
	}, msgsSent); err != nil {
		_ = conn.Close()
		return nil, "", 0, 0, false
	}
	joinedPayload, ok := waitForType(conn, websocket.MsgRoomJoined, 5*time.Second, msgsRecv)
	if !ok {
		_ = conn.Close()
		return nil, "", 0, 0, false
	}
	var parsed struct {
		ResumeToken string `json:"resume_token"`
		Reconnected bool   `json:"reconnected"`
		Spawn       struct {
			X float64 `json:"x"`
			Z float64 `json:"z"`
		} `json:"spawn"`
	}
	_ = json.Unmarshal(joinedPayload, &parsed)
	if resumeToken != "" && !parsed.Reconnected {
		_ = conn.Close()
		return nil, "", 0, 0, false
	}
	return conn, parsed.ResumeToken, parsed.Spawn.X, parsed.Spawn.Z, true
}

func startReaderLoop(conn *gws.Conn, msgsRecv *atomic.Uint64, recordRTT func(float64)) chan struct{} {
	stop := make(chan struct{})
	go func() {
		for {
			select {
			case <-stop:
				return
			default:
			}
			_, raw, err := conn.ReadMessage()
			if err != nil {
				return
			}
			msgsRecv.Add(1)
			var env struct {
				Type    string          `json:"type"`
				Payload json.RawMessage `json:"payload"`
			}
			if json.Unmarshal(raw, &env) == nil && env.Type == websocket.MsgPong {
				var p struct {
					ClientTS int64 `json:"client_ts"`
				}
				if json.Unmarshal(env.Payload, &p) == nil && p.ClientTS > 0 {
					rtt := float64(time.Now().UnixMilli() - p.ClientTS)
					if rtt >= 0 {
						recordRTT(rtt)
					}
				}
			}
		}
	}()
	return stop
}

func waitForType(conn *gws.Conn, wantType string, timeout time.Duration, msgsRecv *atomic.Uint64) (json.RawMessage, bool) {
	_ = conn.SetReadDeadline(time.Now().Add(timeout))
	defer func() { _ = conn.SetReadDeadline(time.Time{}) }()
	for {
		_, raw, err := conn.ReadMessage()
		if err != nil {
			return nil, false
		}
		msgsRecv.Add(1)
		var env struct {
			Type    string          `json:"type"`
			Payload json.RawMessage `json:"payload"`
		}
		if err := json.Unmarshal(raw, &env); err != nil {
			continue
		}
		if env.Type == websocket.MsgError {
			return nil, false
		}
		if env.Type == wantType {
			return env.Payload, true
		}
	}
}

func startReaderLoopWithReq(conn *gws.Conn, msgsRecv *atomic.Uint64, onPongReq func(string), onFishFrame func(string, json.RawMessage)) chan struct{} {
	stop := make(chan struct{})
	go func() {
		for {
			select {
			case <-stop:
				return
			default:
			}
			_, raw, err := conn.ReadMessage()
			if err != nil {
				return
			}
			msgsRecv.Add(1)
			var env struct {
				Type    string          `json:"type"`
				ReqID   string          `json:"req_id"`
				Payload json.RawMessage `json:"payload"`
			}
			if json.Unmarshal(raw, &env) == nil {
				if env.Type == websocket.MsgPong && env.ReqID != "" {
					onPongReq(env.ReqID)
				} else if onFishFrame != nil {
					onFishFrame(env.Type, env.Payload)
				}
			}
		}
	}()
	return stop
}

func sendWS(conn *gws.Conn, msgType string, seq uint64, payload any, msgsSent *atomic.Uint64) error {
	return sendWSWithReq(conn, "", msgType, seq, payload, msgsSent)
}

func sendWSWithReq(conn *gws.Conn, reqID, msgType string, seq uint64, payload any, msgsSent *atomic.Uint64) error {
	rawPayload, _ := json.Marshal(payload)
	env := map[string]any{
		"v":       1,
		"type":    msgType,
		"req_id":  reqID,
		"seq":     seq,
		"ts":      time.Now().UnixMilli(),
		"payload": json.RawMessage(rawPayload),
	}
	raw, err := json.Marshal(env)
	if err != nil {
		return err
	}
	_ = conn.SetWriteDeadline(time.Now().Add(5 * time.Second))
	if err := conn.WriteMessage(gws.TextMessage, raw); err != nil {
		return err
	}
	msgsSent.Add(1)
	return nil
}

func registerGuest(c *http.Client, baseURL, displayName string) (string, string, string, error) {
	body, _ := json.Marshal(map[string]string{"display_name": displayName})
	resp, err := c.Post(baseURL+"/api/v1/auth/guest", "application/json", bytes.NewReader(body))
	if err != nil {
		return "", "", "", err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return "", "", "", fmt.Errorf("status %d", resp.StatusCode)
	}
	var out struct {
		AccessToken string `json:"access_token"`
		User        struct {
			ID string `json:"id"`
		} `json:"user"`
		Profile struct {
			DisplayName string `json:"display_name"`
		} `json:"profile"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&out); err != nil {
		return "", "", "", err
	}
	return out.AccessToken, out.User.ID, out.Profile.DisplayName, nil
}

func createRoom(c *http.Client, baseURL, token, pondID, roomType string, maxPlayers int) (string, error) {
	body, _ := json.Marshal(map[string]any{
		"pond_id":     pondID,
		"room_type":   roomType,
		"max_players": maxPlayers,
	})
	req, _ := http.NewRequest(http.MethodPost, baseURL+"/api/v1/rooms", bytes.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Authorization", "Bearer "+token)
	resp, err := c.Do(req)
	if err != nil {
		return "", err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusCreated {
		return "", fmt.Errorf("status %d", resp.StatusCode)
	}
	var out struct {
		Room struct {
			RoomID string `json:"room_id"`
		} `json:"room"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&out); err != nil {
		return "", err
	}
	return out.Room.RoomID, nil
}

func fetchMetrics(baseURL string) (serverMetricsSnapshot, error) {
	var snap serverMetricsSnapshot
	client := &http.Client{Timeout: 8 * time.Second}
	resp, err := client.Get(baseURL + "/metrics")
	if err != nil {
		return snap, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return snap, fmt.Errorf("metrics HTTP %d", resp.StatusCode)
	}
	if err := json.NewDecoder(resp.Body).Decode(&snap); err != nil {
		return snap, err
	}
	return snap, nil
}

func printPercentiles(label string, vals []float64) {
	if len(vals) == 0 {
		fmt.Printf("%s : n=0\n", label)
		return
	}
	cp := make([]float64, len(vals))
	copy(cp, vals)
	sort.Float64s(cp)
	p := func(q float64) float64 {
		idx := int(math.Min(float64(len(cp)-1), math.Round(q*float64(len(cp)-1))))
		return cp[idx]
	}
	fmt.Printf("%s : p50=%.2fms | p95=%.2fms | p99=%.2fms (n=%d)\n", label, p(0.50), p(0.95), p(0.99), len(cp))
}
