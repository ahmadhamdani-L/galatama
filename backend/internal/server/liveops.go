package server

import (
	"fmt"
	"net/http"
	"strings"
	"sync"
	"time"

	"galatama/backend/internal/auth"
)

type PushDeviceRecord struct {
	UserID     string    `json:"user_id"`
	Platform   string    `json:"platform"` // android | ios | desktop
	Token      string    `json:"token"`
	Locale     string    `json:"locale,omitempty"`
	AppVersion string    `json:"app_version,omitempty"`
	UpdatedAt  time.Time `json:"updated_at"`
}

type TelemetryEvent struct {
	ID           string         `json:"id"`
	UserID       string         `json:"user_id,omitempty"`
	Category     string         `json:"category"`   // funnel | error | crash | perf
	EventName    string         `json:"event_name"` // launch | first_cast | first_catch | client_error | ...
	Platform     string         `json:"platform,omitempty"`
	AppVersion   string         `json:"app_version,omitempty"`
	ErrorMessage string         `json:"error_message,omitempty"`
	StackTrace   string         `json:"stack_trace,omitempty"`
	Metadata     map[string]any `json:"metadata,omitempty"`
	CreatedAt    time.Time      `json:"created_at"`
}

// LiveOpsStore holds bounded in-memory telemetry/crash logs, FCM device token registrations,
// and moderation status overrides for the Admin Dashboard.
type LiveOpsStore struct {
	mu           sync.RWMutex
	pushTokens   map[string]PushDeviceRecord // userID -> latest device token
	events       []TelemetryEvent
	maxEvents    int
	funnelCounts map[string]int64
	errorCount   int64
	eventSeq     int64
	reportStatus map[string]string // reportID -> status override for Postgres compat
}

func NewLiveOpsStore(maxEvents int) *LiveOpsStore {
	if maxEvents <= 0 {
		maxEvents = 1000
	}
	return &LiveOpsStore{
		pushTokens:   make(map[string]PushDeviceRecord),
		events:       make([]TelemetryEvent, 0, maxEvents),
		maxEvents:    maxEvents,
		funnelCounts: make(map[string]int64),
		reportStatus: make(map[string]string),
	}
}

func (l *LiveOpsStore) UpsertPushToken(rec PushDeviceRecord) PushDeviceRecord {
	rec.Platform = strings.ToLower(strings.TrimSpace(rec.Platform))
	if rec.Platform == "" {
		rec.Platform = "android"
	}
	rec.UpdatedAt = time.Now().UTC()
	l.mu.Lock()
	l.pushTokens[rec.UserID] = rec
	l.mu.Unlock()
	return rec
}

func (l *LiveOpsStore) PushTokenCount() int {
	l.mu.RLock()
	defer l.mu.RUnlock()
	return len(l.pushTokens)
}

func (l *LiveOpsStore) ListPushTokens() []PushDeviceRecord {
	l.mu.RLock()
	defer l.mu.RUnlock()
	out := make([]PushDeviceRecord, 0, len(l.pushTokens))
	for _, v := range l.pushTokens {
		// Mask full token in admin list responses
		masked := v
		if len(masked.Token) > 12 {
			masked.Token = masked.Token[:6] + "..." + masked.Token[len(masked.Token)-4:]
		}
		out = append(out, masked)
	}
	return out
}

func (l *LiveOpsStore) RecordTelemetry(ev TelemetryEvent) TelemetryEvent {
	ev.Category = strings.ToLower(strings.TrimSpace(ev.Category))
	if ev.Category == "" {
		ev.Category = "funnel"
	}
	ev.EventName = strings.TrimSpace(ev.EventName)
	if len(ev.EventName) > 64 {
		ev.EventName = ev.EventName[:64]
	}
	if len(ev.ErrorMessage) > 512 {
		ev.ErrorMessage = ev.ErrorMessage[:512]
	}
	if len(ev.StackTrace) > 2048 {
		ev.StackTrace = ev.StackTrace[:2048]
	}
	ev.CreatedAt = time.Now().UTC()

	l.mu.Lock()
	l.eventSeq++
	ev.ID = fmt.Sprintf("tel_%d", l.eventSeq)
	if len(l.events) >= l.maxEvents {
		copy(l.events, l.events[1:])
		l.events[len(l.events)-1] = ev
	} else {
		l.events = append(l.events, ev)
	}
	if ev.EventName != "" {
		l.funnelCounts[ev.EventName]++
	}
	if ev.Category == "error" || ev.Category == "crash" || ev.ErrorMessage != "" {
		l.errorCount++
	}
	l.mu.Unlock()
	return ev
}

func (l *LiveOpsStore) TelemetrySummary(limit int) (map[string]int64, int64, []TelemetryEvent) {
	if limit <= 0 || limit > 200 {
		limit = 50
	}
	l.mu.RLock()
	defer l.mu.RUnlock()
	counts := make(map[string]int64, len(l.funnelCounts))
	for k, v := range l.funnelCounts {
		counts[k] = v
	}
	n := len(l.events)
	recent := make([]TelemetryEvent, 0, min(n, limit))
	for i := n - 1; i >= 0 && len(recent) < limit; i-- {
		recent = append(recent, l.events[i])
	}
	return counts, l.errorCount, recent
}

func (l *LiveOpsStore) SetReportStatus(reportID, status string) {
	l.mu.Lock()
	l.reportStatus[reportID] = status
	l.mu.Unlock()
}

func (l *LiveOpsStore) GetReportStatus(reportID string) string {
	l.mu.RLock()
	defer l.mu.RUnlock()
	return l.reportStatus[reportID]
}

func (inst *Instance) handleRegisterPushToken(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	var req struct {
		Platform   string `json:"platform"`
		Token      string `json:"token"`
		Locale     string `json:"locale"`
		AppVersion string `json:"app_version"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	tok := strings.TrimSpace(req.Token)
	if len(tok) < 12 || len(tok) > 512 {
		writeError(w, http.StatusBadRequest, "ERR_INVALID_PUSH_TOKEN", "push token must be 12-512 characters")
		return
	}
	rec := inst.LiveOps.UpsertPushToken(PushDeviceRecord{
		UserID:     claims.Subject,
		Platform:   req.Platform,
		Token:      tok,
		Locale:     strings.TrimSpace(req.Locale),
		AppVersion: strings.TrimSpace(req.AppVersion),
	})
	writeJSON(w, http.StatusOK, map[string]any{
		"registered": true,
		"platform":   rec.Platform,
		"updated_at": rec.UpdatedAt,
	})
}

func (inst *Instance) handleIngestTelemetry(w http.ResponseWriter, r *http.Request) {
	// Support optional Bearer auth so pre-login launch/crash events are also captured safely.
	var userID string
	if hdr := r.Header.Get("Authorization"); strings.HasPrefix(hdr, "Bearer ") {
		if claims, err := inst.Auth.VerifyAccessToken(strings.TrimPrefix(hdr, "Bearer ")); err == nil && claims != nil {
			userID = claims.Subject
		}
	}

	var req struct {
		Events       []TelemetryEvent `json:"events"`
		Category     string           `json:"category"`
		EventName    string           `json:"event_name"`
		Platform     string           `json:"platform"`
		AppVersion   string           `json:"app_version"`
		ErrorMessage string           `json:"error_message"`
		StackTrace   string           `json:"stack_trace"`
		Metadata     map[string]any   `json:"metadata"`
	}
	if err := decodeJSONBody(r, &req); err != nil {
		writeError(w, http.StatusBadRequest, "ERR_BAD_JSON", err.Error())
		return
	}
	batch := req.Events
	if len(batch) == 0 && strings.TrimSpace(req.EventName) != "" {
		batch = []TelemetryEvent{{
			Category:     req.Category,
			EventName:    req.EventName,
			Platform:     req.Platform,
			AppVersion:   req.AppVersion,
			ErrorMessage: req.ErrorMessage,
			StackTrace:   req.StackTrace,
			Metadata:     req.Metadata,
		}}
	}
	if len(batch) == 0 {
		writeError(w, http.StatusBadRequest, "ERR_EMPTY_TELEMETRY", "event_name or events array is required")
		return
	}
	if len(batch) > 25 {
		batch = batch[:25]
	}
	accepted := 0
	for _, ev := range batch {
		if strings.TrimSpace(ev.EventName) == "" {
			continue
		}
		if userID != "" {
			ev.UserID = userID
		}
		stored := inst.LiveOps.RecordTelemetry(ev)
		if stored.Category == "crash" || stored.Category == "error" {
			inst.Logger.Warn("client_telemetry_error", "user_id", stored.UserID, "event", stored.EventName, "error", stored.ErrorMessage)
		}
		accepted++
	}
	writeJSON(w, http.StatusAccepted, map[string]any{
		"accepted": accepted,
	})
}

func (inst *Instance) handleGetCurrentSeason(w http.ResponseWriter, r *http.Request) {
	info, _ := inst.Seasons.EnsureCurrent(r.Context(), time.Now().UTC())
	resp := map[string]any{
		"season":   info,
		"archives": inst.Seasons.Archives(),
	}
	if hdr := r.Header.Get("Authorization"); strings.HasPrefix(hdr, "Bearer ") {
		if claims, err := inst.Auth.VerifyAccessToken(strings.TrimPrefix(hdr, "Bearer ")); err == nil && claims != nil {
			resp["pending_rewards"] = inst.Seasons.PendingRewardsForUser(claims.Subject)
			if prof, _, errP := inst.Store.GetProfileAndCurrencies(r.Context(), claims.Subject); errP == nil && prof != nil {
				tier := computeTierHelper(prof.HeaviestCatchKg, prof.TotalCatches, prof.XP)
				resp["current_rank_tier"] = tier
			}
		}
	}
	writeJSON(w, http.StatusOK, resp)
}

func computeTierHelper(heaviest float64, catches int, xp int64) string {
	switch {
	case heaviest >= 9.0 || catches >= 35 || xp >= 3000:
		return "Raja Galatama"
	case heaviest >= 6.5 || catches >= 18 || xp >= 1400:
		return "Master Empang"
	case heaviest >= 4.0 || catches >= 6 || xp >= 450:
		return "Juragan"
	default:
		return "Pemula"
	}
}

func (inst *Instance) handleClaimSeasonEndReward(w http.ResponseWriter, r *http.Request) {
	claims, _ := auth.ClaimsFromContext(r.Context())
	var req struct {
		SeasonID string `json:"season_id"`
	}
	_ = decodeJSONBody(r, &req)
	grant, curr, err := inst.Seasons.ClaimSeasonReward(r.Context(), claims.Subject, req.SeasonID)
	if err != nil {
		status := http.StatusBadRequest
		code := "ERR_SEASON_CLAIM"
		if strings.Contains(err.Error(), "already claimed") {
			status = http.StatusConflict
			code = "ERR_ALREADY_CLAIMED"
		} else if strings.Contains(err.Error(), "no end-of-season") {
			status = http.StatusNotFound
			code = "ERR_NOT_FOUND"
		}
		writeError(w, status, code, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"reward":     grant,
		"currencies": curr,
	})
}
