package websocket

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"log/slog"
	"net/http"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"galatama/backend/internal/auth"
	"galatama/backend/internal/chat"
	"galatama/backend/internal/database"
	"galatama/backend/internal/matchmaking"
	"galatama/backend/internal/player"
	"galatama/backend/internal/room"
	"galatama/backend/internal/security"
	"galatama/backend/internal/tournament"

	gws "github.com/gorilla/websocket"
)

type Metrics struct {
	ConnectedSockets atomic.Int64
	MessagesIn       atomic.Uint64
	MessagesOut      atomic.Uint64
	BytesIn          atomic.Uint64
	BytesOut         atomic.Uint64
	ErrorsOut        atomic.Uint64
	DroppedFrames    atomic.Uint64
	QueueHighWater   atomic.Int64
}

type Gateway struct {
	authSvc        *auth.Service
	store          database.Store
	mm             *matchmaking.Manager
	auditor        *security.Auditor
	logger         *slog.Logger
	metrics        *Metrics
	upgrader       gws.Upgrader
	allowedOrigins map[string]bool
	mu             sync.Mutex
	byPlayer       map[string]*ClientSession // active socket per authenticated player_id
	allSessions    map[string]*ClientSession // all live sockets (including pre-auth) for graceful shutdown
}

func NewGateway(
	authSvc *auth.Service,
	store database.Store,
	mm *matchmaking.Manager,
	auditor *security.Auditor,
	logger *slog.Logger,
	metrics *Metrics,
) *Gateway {
	if metrics == nil {
		metrics = &Metrics{}
	}
	gw := &Gateway{
		authSvc:        authSvc,
		store:          store,
		mm:             mm,
		auditor:        auditor,
		logger:         logger,
		metrics:        metrics,
		allowedOrigins: make(map[string]bool),
		byPlayer:       make(map[string]*ClientSession),
		allSessions:    make(map[string]*ClientSession),
	}
	gw.upgrader = gws.Upgrader{
		ReadBufferSize:    4096,
		WriteBufferSize:   4096,
		EnableCompression: true, // RFC 7692 permessage-deflate cuts 50-player mobile JSON downlink bandwidth significantly
		CheckOrigin:       gw.checkOrigin,
	}
	return gw
}

// SetAllowedOrigins configures a browser Origin allowlist for production deployments.
// Native mobile Godot clients send no Origin header and remain permitted.
func (g *Gateway) SetAllowedOrigins(origins []string) {
	g.mu.Lock()
	defer g.mu.Unlock()
	g.allowedOrigins = make(map[string]bool, len(origins))
	for _, o := range origins {
		clean := strings.TrimSpace(o)
		if clean != "" {
			g.allowedOrigins[clean] = true
		}
	}
}

func (g *Gateway) checkOrigin(r *http.Request) bool {
	origin := strings.TrimSpace(r.Header.Get("Origin"))
	if origin == "" {
		return true // Native mobile Godot & desktop clients do not send browser Origin headers
	}
	g.mu.Lock()
	defer g.mu.Unlock()
	if len(g.allowedOrigins) == 0 {
		return true
	}
	return g.allowedOrigins[origin]
}

// Shutdown cleanly closes all live WebSocket connections during graceful server shutdown.
func (g *Gateway) Shutdown(ctx context.Context) {
	g.mu.Lock()
	sessions := make([]*ClientSession, 0, len(g.allSessions))
	for _, s := range g.allSessions {
		sessions = append(sessions, s)
	}
	g.mu.Unlock()

	for _, s := range sessions {
		_ = s.conn.WriteControl(
			gws.CloseMessage,
			gws.FormatCloseMessage(gws.CloseGoingAway, "server shutting down"),
			time.Now().Add(500*time.Millisecond),
		)
		s.closeSocket()
	}

	deadline := time.NewTimer(2 * time.Second)
	defer deadline.Stop()
	tick := time.NewTicker(25 * time.Millisecond)
	defer tick.Stop()
	for g.metrics.ConnectedSockets.Load() > 0 {
		select {
		case <-ctx.Done():
			return
		case <-deadline.C:
			return
		case <-tick.C:
		}
	}
}

func (g *Gateway) Metrics() *Metrics {
	return g.metrics
}

func (g *Gateway) RecordRoomBroadcast(bytesSent, msgsSent int) {
	if bytesSent > 0 {
		g.metrics.BytesOut.Add(uint64(bytesSent))
	}
	if msgsSent > 0 {
		g.metrics.MessagesOut.Add(uint64(msgsSent))
	}
}

func (g *Gateway) IsPlayerOnline(playerID string) bool {
	g.mu.Lock()
	_, ok := g.byPlayer[playerID]
	g.mu.Unlock()
	return ok
}

func (g *Gateway) PushToPlayer(playerID, msgType string, payload any) bool {
	g.mu.Lock()
	sess := g.byPlayer[playerID]
	g.mu.Unlock()
	if sess == nil {
		return false
	}
	sess.sendEnvelope("", msgType, payload)
	return true
}

func (g *Gateway) KickPlayer(playerID, reason string) bool {
	g.mu.Lock()
	sess := g.byPlayer[playerID]
	g.mu.Unlock()
	if sess == nil {
		return false
	}
	sess.sendError("", "ERR_SUSPENDED", reason)
	sess.closeSocket()
	return true
}

type ClientSession struct {
	gateway          *Gateway
	conn             *gws.Conn
	sessionID        string
	sendCh           chan []byte
	doneCh           chan struct{}
	closed           atomic.Bool
	stateMu          sync.RWMutex
	playerID         string
	displayName      string
	resumeHint       string
	currentRoom      *room.Room
	msgLimiter        *security.TokenBucket // Overall frame limiter (45 msg/s burst 60)
	moveLimiter       *security.TokenBucket // Movement limiter (25 msg/s burst 30)
	fishActionLimiter *security.TokenBucket // Critical fishing actions limiter (6/s sustained, burst 12)
	recentReqIDs      map[string]time.Time
}

func (c *ClientSession) SessionID() string { return c.sessionID }

func (c *ClientSession) PlayerID() string {
	c.stateMu.RLock()
	defer c.stateMu.RUnlock()
	return c.playerID
}

func (c *ClientSession) SendRaw(frame []byte) bool {
	if c.closed.Load() {
		return false
	}
	select {
	case c.sendCh <- frame:
		qlen := int64(len(c.sendCh))
		for {
			cur := c.gateway.metrics.QueueHighWater.Load()
			if qlen <= cur || c.gateway.metrics.QueueHighWater.CompareAndSwap(cur, qlen) {
				break
			}
		}
		return true
	default:
		// Slow/unresponsive consumer: record dropped frame and close socket cleanly without blocking other 49 players
		c.gateway.metrics.DroppedFrames.Add(1)
		c.closeSocket()
		return false
	}
}

func (c *ClientSession) sendEnvelope(reqID, msgType string, payload any) {
	roomID := ""
	c.stateMu.RLock()
	pid := c.playerID
	if c.currentRoom != nil {
		roomID = c.currentRoom.ID()
	}
	c.stateMu.RUnlock()

	env := OutboundEnvelope{
		Version:  ProtocolVersion,
		Type:     msgType,
		ReqID:    reqID,
		RoomID:   roomID,
		PlayerID: pid,
		TS:       time.Now().UnixMilli(),
		Payload:  payload,
	}
	raw, err := json.Marshal(env)
	if err != nil {
		return
	}
	if c.SendRaw(raw) {
		c.gateway.metrics.MessagesOut.Add(1)
		c.gateway.metrics.BytesOut.Add(uint64(len(raw)))
	}
}

func (c *ClientSession) sendError(reqID, code, message string) {
	c.gateway.metrics.ErrorsOut.Add(1)
	c.sendEnvelope(reqID, MsgError, map[string]any{
		"code":    code,
		"message": message,
	})
}

func (c *ClientSession) closeSocket() {
	if c.closed.CompareAndSwap(false, true) {
		close(c.doneCh)
		_ = c.conn.Close()
	}
}

func (g *Gateway) ServeWS(w http.ResponseWriter, r *http.Request) {
	conn, err := g.upgrader.Upgrade(w, r, nil)
	if err != nil {
		return
	}
	conn.EnableWriteCompression(true)

	var sidBuf [8]byte
	_, _ = rand.Read(sidBuf[:])
	sess := &ClientSession{
		gateway:      g,
		conn:         conn,
		sessionID:    "ws_" + hex.EncodeToString(sidBuf[:]),
		sendCh:       make(chan []byte, SendQueueCapacity),
		doneCh:       make(chan struct{}),
		msgLimiter:        security.NewTokenBucket(60, 45),
		moveLimiter:       security.NewTokenBucket(30, 24),
		fishActionLimiter: security.NewTokenBucket(12, 6),
		recentReqIDs:      make(map[string]time.Time, 32),
	}

	g.mu.Lock()
	g.allSessions[sess.sessionID] = sess
	g.mu.Unlock()

	g.metrics.ConnectedSockets.Add(1)
	go sess.writePump()
	sess.readPump()
}

func (c *ClientSession) writePump() {
	pingTicker := time.NewTicker(PingTickerInterval)
	defer func() {
		pingTicker.Stop()
		c.closeSocket()
	}()

	for {
		select {
		case <-c.doneCh:
			return
		case frame, ok := <-c.sendCh:
			if !ok {
				return
			}
			_ = c.conn.SetWriteDeadline(time.Now().Add(WriteWaitTimeout))
			if err := c.conn.WriteMessage(gws.TextMessage, frame); err != nil {
				return
			}
		case <-pingTicker.C:
			if c.closed.Load() {
				return
			}
			_ = c.conn.SetWriteDeadline(time.Now().Add(WriteWaitTimeout))
			if err := c.conn.WriteMessage(gws.PingMessage, nil); err != nil {
				return
			}
		}
	}
}

func (c *ClientSession) readPump() {
	defer func() {
		c.cleanupOnDisconnect()
		c.gateway.metrics.ConnectedSockets.Add(-1)
		c.closeSocket()
	}()

	c.conn.SetReadLimit(MaxFrameBytes)
	_ = c.conn.SetReadDeadline(time.Now().Add(PongReadTimeout))
	c.conn.SetPongHandler(func(string) error {
		_ = c.conn.SetReadDeadline(time.Now().Add(PongReadTimeout))
		return nil
	})

	for {
		_, raw, err := c.conn.ReadMessage()
		if err != nil {
			return
		}
		_ = c.conn.SetReadDeadline(time.Now().Add(PongReadTimeout))

		c.gateway.metrics.MessagesIn.Add(1)
		c.gateway.metrics.BytesIn.Add(uint64(len(raw)))

		if !c.msgLimiter.Allow(1) {
			if pid := c.PlayerID(); pid != "" && c.gateway.auditor != nil {
				c.gateway.auditor.Record(pid, "", "ws_rate_limit", "low", map[string]any{"session": c.sessionID})
			}
			c.sendError("", "ERR_RATE_LIMITED", security.ErrRateLimited.Error())
			continue
		}

		var env InboundEnvelope
		if err := json.Unmarshal(raw, &env); err != nil {
			c.sendError("", "ERR_MALFORMED_JSON", "invalid JSON envelope")
			continue
		}
		if env.Version != ProtocolVersion {
			c.sendError(env.ReqID, "ERR_UNSUPPORTED_VERSION", "protocol version must be 1")
			continue
		}
		if !IsAllowedClientMessage(env.Type) {
			if pid := c.PlayerID(); pid != "" && c.gateway.auditor != nil {
				c.gateway.auditor.Record(pid, "", "unknown_event_type", "medium", map[string]any{"type": env.Type})
			}
			c.sendError(env.ReqID, "ERR_UNKNOWN_EVENT", "event type is not whitelisted in protocol v1")
			continue
		}

		c.dispatchMessage(&env)
	}
}

func (c *ClientSession) dispatchMessage(env *InboundEnvelope) {
	if env.Type == MsgPing {
		var p PingPayload
		_ = json.Unmarshal(env.Payload, &p)
		c.sendEnvelope(env.ReqID, MsgPong, map[string]any{
			"client_ts": p.ClientTS,
			"server_ts": time.Now().UnixMilli(),
		})
		return
	}

	if env.Type == MsgAuthenticate {
		c.handleAuthenticate(env)
		return
	}

	c.stateMu.RLock()
	pid := c.playerID
	curRoom := c.currentRoom
	c.stateMu.RUnlock()

	if pid == "" {
		c.sendError(env.ReqID, "ERR_UNAUTHENTICATED", "send AUTHENTICATE before gameplay messages")
		return
	}

	switch env.Type {
	case MsgJoinRoom:
		c.handleJoinRoom(pid, env)
	case MsgLeaveRoom:
		if curRoom != nil {
			ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
			_ = c.gateway.mm.LeaveRoom(ctx, curRoom, pid)
			cancel()
			c.stateMu.Lock()
			c.currentRoom = nil
			c.stateMu.Unlock()
		}
	case MsgRoomReady:
		if curRoom == nil {
			c.sendError(env.ReqID, "ERR_NOT_IN_ROOM", "join a room first")
			return
		}
		curRoom.RequestSnapshot(pid, env.ReqID)
	case MsgStationAction:
		if curRoom == nil {
			c.sendError(env.ReqID, "ERR_NOT_IN_ROOM", "join a room first")
			return
		}
		var p StationActionPayload
		if err := json.Unmarshal(env.Payload, &p); err != nil {
			c.sendError(env.ReqID, "ERR_BAD_PAYLOAD", "invalid STATION_ACTION payload")
			return
		}
		if p.Action == "set_time" {
			curRoom.HandleSetTimeOfDay(pid, env.ReqID, p.TimeOfDay)
		} else if p.Action == "rotate_lapaks" {
			curRoom.HandleRotateLapaks(pid, env.ReqID)
		} else {
			curRoom.HandleStationAction(pid, env.ReqID, p.Action, p.StationID)
		}
	case MsgPlayerMove:
		if curRoom == nil {
			return
		}
		if !c.moveLimiter.Allow(1) {
			return
		}
		var p PlayerMovePayload
		if err := json.Unmarshal(env.Payload, &p); err != nil {
			c.sendError(env.ReqID, "ERR_BAD_PAYLOAD", "invalid PLAYER_MOVE payload")
			return
		}
		curRoom.HandleMove(room.MoveInput{
			PlayerID: pid,
			Seq:      env.Seq,
			X:        p.X,
			Y:        p.Y,
			Z:        p.Z,
			Yaw:      p.Yaw,
			Anim:     p.Anim,
			DT:       p.DT,
		}, env.ReqID)
	case MsgPlayerRotate:
		if curRoom == nil {
			return
		}
		if !c.moveLimiter.Allow(1) {
			return
		}
		var p PlayerRotatePayload
		if err := json.Unmarshal(env.Payload, &p); err != nil {
			return
		}
		curRoom.HandleRotate(pid, env.Seq, p.Yaw, p.Anim)
	case MsgEquipState:
		if curRoom == nil {
			return
		}
		var p EquipStatePayload
		if err := json.Unmarshal(env.Payload, &p); err != nil {
			return
		}
		// Security: WS EQUIP_STATE only toggles rod-in-hand state; rod tier & cosmetics MUST go through
		// authoritative REST POST /api/v1/inventory/equip which verifies DB ownership & broadcasts via room sync.
		curRoom.HandleEquipState(pid, p.RodEquipped, "")
	case MsgAttachBait:
		if curRoom == nil {
			c.sendError(env.ReqID, "ERR_NOT_IN_ROOM", "join a room first")
			return
		}
		var p AttachBaitPayload
		if err := json.Unmarshal(env.Payload, &p); err != nil {
			c.sendError(env.ReqID, "ERR_BAD_PAYLOAD", "invalid ATTACH_BAIT payload")
			return
		}
		curRoom.HandleAttachBait(pid, env.ReqID, p.BaitID, p.BaitSize)
	case MsgChumRequest:
		if curRoom == nil {
			c.sendError(env.ReqID, "ERR_NOT_IN_ROOM", "join a room first")
			return
		}
		if !c.checkCriticalActionReplayAndCooldown(MsgChumRequest, env.ReqID, pid) {
			return
		}
		var p ChumRequestPayload
		if err := json.Unmarshal(env.Payload, &p); err != nil {
			c.sendError(env.ReqID, "ERR_BAD_PAYLOAD", "invalid CHUM_REQUEST payload")
			return
		}
		curRoom.HandleChumRequest(pid, env.ReqID, p.Power, p.DirX, p.DirZ)
	case MsgPlayerEmote:
		if curRoom == nil {
			c.sendError(env.ReqID, "ERR_NOT_IN_ROOM", "join a room first")
			return
		}
		var p PlayerEmotePayload
		if err := json.Unmarshal(env.Payload, &p); err != nil {
			c.sendError(env.ReqID, "ERR_BAD_PAYLOAD", "invalid PLAYER_EMOTE payload")
			return
		}
		curRoom.HandleEmote(pid, env.ReqID, p.EmoteID)
	case MsgCastRequest:
		if curRoom == nil {
			c.sendError(env.ReqID, "ERR_NOT_IN_ROOM", "join a room first")
			return
		}
		if !c.checkCriticalActionReplayAndCooldown(MsgCastRequest, env.ReqID, pid) {
			return
		}
		var p CastRequestPayload
		if err := json.Unmarshal(env.Payload, &p); err != nil {
			c.sendError(env.ReqID, "ERR_BAD_PAYLOAD", "invalid CAST_REQUEST payload")
			return
		}
		curRoom.HandleCastRequestFull(pid, env.ReqID, p.Power, p.DirX, p.DirZ, p.Distance, p.AngleDeg, p.StandingCast, p.RigType, p.DepthSetting)
	case MsgTwitchRequest:
		if curRoom != nil {
			curRoom.HandleTwitchRequest(pid, env.ReqID)
		}
	case MsgCastCancel:
		if curRoom != nil {
			curRoom.HandleCancelCast(pid, env.ReqID)
		}
	case MsgHookRequest:
		if curRoom == nil {
			c.sendError(env.ReqID, "ERR_NOT_IN_ROOM", "join a room first")
			return
		}
		if !c.checkCriticalActionReplayAndCooldown(MsgHookRequest, env.ReqID, pid) {
			return
		}
		var p HookRequestPayload
		if err := json.Unmarshal(env.Payload, &p); err != nil {
			c.sendError(env.ReqID, "ERR_BAD_PAYLOAD", "invalid HOOK_REQUEST payload")
			return
		}
		curRoom.HandleHookRequest(pid, env.ReqID, p.EncounterID)
	case MsgReelAction:
		if curRoom == nil {
			return
		}
		var p ReelActionPayload
		if err := json.Unmarshal(env.Payload, &p); err != nil {
			c.sendError(env.ReqID, "ERR_BAD_PAYLOAD", "invalid REEL_ACTION payload")
			return
		}
		curRoom.HandleReelActionFull(pid, env.ReqID, p.EncounterID, p.ReelRate, p.RodAngle, p.RodSteer)
	case MsgDragUpdate:
		if curRoom == nil {
			return
		}
		var p DragUpdatePayload
		if err := json.Unmarshal(env.Payload, &p); err != nil {
			c.sendError(env.ReqID, "ERR_BAD_PAYLOAD", "invalid DRAG_UPDATE payload")
			return
		}
		curRoom.HandleDragUpdate(pid, env.ReqID, p.EncounterID, p.Drag)
	case MsgLandingRequest:
		if curRoom == nil {
			c.sendError(env.ReqID, "ERR_NOT_IN_ROOM", "join a room first")
			return
		}
		if !c.checkCriticalActionReplayAndCooldown(MsgLandingRequest, env.ReqID, pid) {
			return
		}
		var p LandingRequestPayload
		if err := json.Unmarshal(env.Payload, &p); err != nil {
			c.sendError(env.ReqID, "ERR_BAD_PAYLOAD", "invalid LANDING_REQUEST payload")
			return
		}
		curRoom.HandleLandingRequest(pid, env.ReqID, p.EncounterID)
	case MsgChatMessage:
		var p ChatMessagePayload
		if err := json.Unmarshal(env.Payload, &p); err != nil {
			c.sendError(env.ReqID, "ERR_BAD_PAYLOAD", "invalid CHAT_MESSAGE payload")
			return
		}
		if p.Channel == "whisper" && p.TargetPlayerID != "" {
			c.handleWhisperChat(pid, env.ReqID, p.TargetPlayerID, p.Message)
			return
		}
		if curRoom == nil {
			c.sendError(env.ReqID, "ERR_NOT_IN_ROOM", "join a room first for room chat")
			return
		}
		curRoom.HandleRoomChat(pid, env.ReqID, p.Message)
	default:
		c.sendError(env.ReqID, "ERR_UNKNOWN_EVENT", "unsupported message type")
	}
}

func (c *ClientSession) checkCriticalActionReplayAndCooldown(msgType, reqID, playerID string) bool {
	now := time.Now()
	if reqID != "" {
		if prev, dup := c.recentReqIDs[reqID]; dup && now.Sub(prev) < 2*time.Minute {
			if c.gateway.auditor != nil {
				c.gateway.auditor.Record(playerID, "", "ws_replay_req_id", "medium", map[string]any{"req_id": reqID, "type": msgType})
			}
			c.sendError(reqID, "ERR_REPLAY_DETECTED", "duplicate request id rejected")
			return false
		}
		if len(c.recentReqIDs) >= 128 {
			for k, ts := range c.recentReqIDs {
				if now.Sub(ts) >= 2*time.Minute {
					delete(c.recentReqIDs, k)
				}
			}
		}
		c.recentReqIDs[reqID] = now
	}
	if !c.fishActionLimiter.Allow(1) {
		if c.gateway.auditor != nil {
			c.gateway.auditor.Record(playerID, "", "fishing_action_spam", "medium", map[string]any{"type": msgType})
		}
		c.sendError(reqID, "ERR_ACTION_COOLDOWN", security.ErrCooldownActive.Error())
		return false
	}
	return true
}

func (c *ClientSession) handleWhisperChat(senderID, reqID, targetID, rawMsg string) {
	clean, err := chat.ValidateMessage(rawMsg)
	if err != nil {
		c.sendError(reqID, "ERR_INVALID_CHAT", err.Error())
		return
	}
	if c.gateway.store != nil {
		bCtx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
		blocked, _ := c.gateway.store.IsBlockedBetween(bCtx, senderID, targetID)
		cancel()
		if blocked {
			c.sendError(reqID, "ERR_USER_BLOCKED", "cannot send private message to this player")
			return
		}
	}
	c.stateMu.RLock()
	senderName := c.displayName
	c.stateMu.RUnlock()

	payload := map[string]any{
		"sender_id":        senderID,
		"display_name":     senderName,
		"target_player_id": targetID,
		"channel":          "whisper",
		"message":          clean,
		"ts":               time.Now().UnixMilli(),
	}
	if !c.gateway.PushToPlayer(targetID, MsgChatReceived, payload) {
		c.sendError(reqID, "ERR_TARGET_OFFLINE", "friend is currently offline")
		return
	}
	c.sendEnvelope(reqID, MsgChatReceived, payload)
}

func (c *ClientSession) handleAuthenticate(env *InboundEnvelope) {
	var p AuthenticatePayload
	if err := json.Unmarshal(env.Payload, &p); err != nil {
		c.sendError(env.ReqID, "ERR_BAD_PAYLOAD", "invalid AUTHENTICATE payload")
		return
	}
	if err := security.ValidateClientVersion(p.ClientVersion); err != nil {
		c.sendError(env.ReqID, "ERR_CLIENT_VERSION", err.Error())
		return
	}
	claims, err := c.gateway.authSvc.VerifyAccessToken(p.Token)
	if err != nil {
		c.sendError(env.ReqID, "ERR_AUTH_FAILED", "invalid or expired access token")
		return
	}

	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	if u, errU := c.gateway.store.GetUserByID(ctx, claims.Subject); errU == nil && u != nil && u.IsSuspended {
		c.sendError(env.ReqID, "ERR_SUSPENDED", "account is suspended")
		return
	}
	prof, _, err := c.gateway.store.GetProfileAndCurrencies(ctx, claims.Subject)
	if err != nil {
		c.sendError(env.ReqID, "ERR_PROFILE_NOT_FOUND", "account profile not found")
		return
	}

	// Enforce single active socket per authenticated user: displace older ghost socket cleanly
	c.gateway.mu.Lock()
	if prev, exists := c.gateway.byPlayer[claims.Subject]; exists && prev != c {
		prev.sendError("", "ERR_SESSION_REPLACED", "connected from another session")
		prev.closeSocket()
	}
	c.gateway.byPlayer[claims.Subject] = c
	c.gateway.mu.Unlock()

	resumableRoomID := c.gateway.mm.ResumableRoomForPlayer(claims.Subject)

	c.stateMu.Lock()
	c.playerID = claims.Subject
	c.displayName = prof.DisplayName
	c.resumeHint = p.ResumeToken
	c.stateMu.Unlock()

	c.sendEnvelope(env.ReqID, MsgAuthenticated, map[string]any{
		"player_id":         claims.Subject,
		"display_name":      prof.DisplayName,
		"resumable_room_id": resumableRoomID,
		"server_ts":         time.Now().UnixMilli(),
	})
}

func (c *ClientSession) handleJoinRoom(pid string, env *InboundEnvelope) {
	var p JoinRoomPayload
	if err := json.Unmarshal(env.Payload, &p); err != nil {
		c.sendError(env.ReqID, "ERR_BAD_PAYLOAD", "invalid JOIN_ROOM payload")
		return
	}

	// Enforce server-side schedule window whenever a client requests a scheduled Galatama Akbar event (B09).
	if evID := strings.TrimSpace(p.EventID); evID != "" {
		ev, active := tournament.IsScheduledEventActive(evID, time.Now().UTC())
		if ev == nil {
			c.sendError(env.ReqID, "ERR_EVENT_NOT_FOUND", "scheduled tournament event does not exist")
			return
		}
		if !active {
			c.sendError(env.ReqID, "ERR_EVENT_NOT_ACTIVE", "scheduled tournament event has not started yet")
			return
		}
		p.PondID = ev.PondID
		p.RoomType = string(room.TypeTournament)
	}

	ctx, cancel := context.WithTimeout(context.Background(), 4*time.Second)
	defer cancel()

	prof, _, err := c.gateway.store.GetProfileAndCurrencies(ctx, pid)
	if err != nil {
		c.sendError(env.ReqID, "ERR_PROFILE_NOT_FOUND", "player profile unavailable")
		return
	}

	c.stateMu.RLock()
	resumeTok := p.ResumeToken
	if resumeTok == "" {
		resumeTok = c.resumeHint
	}
	c.stateMu.RUnlock()

	vipActive := prof.VIPTier > 0 && (prof.VIPExpiresAt == nil || prof.VIPExpiresAt.After(time.Now()))
	rm, res, err := c.gateway.mm.JoinPlayerToRoom(
		ctx,
		p.Mode,
		p.PondID,
		room.RoomType(p.RoomType),
		p.RoomID,
		p.InviteCode,
		p.Password,
		room.JoinRequest{
			PlayerID:    pid,
			DisplayName: prof.DisplayName,
			ClanTag:     prof.ClanTag,
			VIPTier:     prof.VIPTier,
			VIPActive:   vipActive,
			Appearance: func() player.Appearance {
				wc := prof.WearCap
				return player.Appearance{
					AvatarID:          prof.AvatarID,
					CharacterSkin:     prof.CharacterSkin,
					HatCosmetic:       prof.HatCosmetic,
					StarlightCosmetic: prof.StarlightCosmetic,
					Gender:            prof.Gender,
					Hairstyle:         prof.Hairstyle,
					HairColor:         prof.HairColor,
					SkinTone:          prof.SkinTone,
					WearCap:           &wc,
				}
			}(),
			Equipment: player.EquipmentConfig{
				RodID:  prof.EquippedRodID,
				ReelID: prof.EquippedReelID,
				LineID: prof.EquippedLineID,
				HookID: prof.EquippedHookID,
				BaitID: prof.EquippedBaitID,
			},
			Subscriber:  c,
			ResumeToken: resumeTok,
		},
	)
	if err != nil {
		c.sendError(env.ReqID, "ERR_JOIN_ROOM_FAILED", err.Error())
		return
	}

	c.stateMu.Lock()
	c.currentRoom = rm
	c.resumeHint = ""
	c.stateMu.Unlock()

	_, latestCurr, _ := c.gateway.store.GetProfileAndCurrencies(ctx, pid)
	joinPayload := map[string]any{
		"room_id":      res.RoomSummary.RoomID,
		"pond_id":      res.RoomSummary.PondID,
		"room_type":    res.RoomSummary.RoomType,
		"invite_code":  res.RoomSummary.InviteCode,
		"station_id":   res.StationID,
		"spawn":        res.Transform,
		"resume_token": res.ResumeToken,
		"reconnected":  res.Reconnected,
	}
	if latestCurr != nil {
		joinPayload["currencies"] = latestCurr
	}
	c.sendEnvelope(env.ReqID, MsgRoomJoined, joinPayload)

	// Automatically push initial ROOM_SNAPSHOT upon join so clients synchronize peers without extra RTT
	rm.RequestSnapshot(pid, env.ReqID)
}

func (c *ClientSession) cleanupOnDisconnect() {
	c.stateMu.RLock()
	pid := c.playerID
	rm := c.currentRoom
	c.stateMu.RUnlock()

	c.gateway.mu.Lock()
	delete(c.gateway.allSessions, c.sessionID)
	if pid != "" {
		if cur, ok := c.gateway.byPlayer[pid]; ok && cur == c {
			delete(c.gateway.byPlayer, pid)
		}
	}
	c.gateway.mu.Unlock()

	if pid != "" && rm != nil {
		c.gateway.mm.NotifyDisconnected(rm, pid, player.PublicSnapshot{}, c.sessionID)
	}
}
