package security

import (
	"errors"
	"log/slog"
	"math"
	"strings"
	"sync"
	"time"
)

const (
	// Pond Arena physical boundaries (in meters)
	OuterFenceHalfX = 36.0
	OuterFenceHalfZ = 20.0
	WaterHalfX      = 28.0
	WaterHalfZ      = 12.0

	// Walkway safe margin outside water edge
	WaterMargin = 0.6

	// Movement speed validation
	MaxPlayerWalkSpeedMPS = 5.5  // Normal walk/jog is 4.2 m/s; allow small headroom
	MaxMoveStepAllowanceM = 1.35 // Jitter burst tolerance before clamping & recording anomaly
	MinAllowedMoveDT      = 0.015
	MaxAllowedMoveDT      = 0.500

	MinSupportedClientVersion = "0.1.0"
)

var (
	ErrInvalidFloat       = errors.New("non-finite float coordinate rejected")
	ErrUnsupportedClient  = errors.New("client version outdated; please update")
	ErrRateLimited        = errors.New("rate limit exceeded")
	ErrCooldownActive     = errors.New("action cooldown active")
)

// TokenBucket implements a lightweight per-connection or per-action rate limiter.
type TokenBucket struct {
	mu         sync.Mutex
	tokens     float64
	capacity   float64
	refillRate float64 // tokens per second
	lastRefill time.Time
}

func NewTokenBucket(capacity, refillPerSec float64) *TokenBucket {
	return &TokenBucket{
		tokens:     capacity,
		capacity:   capacity,
		refillRate: refillPerSec,
		lastRefill: time.Now(),
	}
}

func (b *TokenBucket) Allow(cost float64) bool {
	b.mu.Lock()
	defer b.mu.Unlock()
	now := time.Now()
	elapsed := now.Sub(b.lastRefill).Seconds()
	if elapsed > 0 {
		b.tokens = math.Min(b.capacity, b.tokens+elapsed*b.refillRate)
		b.lastRefill = now
	}
	if b.tokens < cost {
		return false
	}
	b.tokens -= cost
	return true
}

// SecurityEvent captures reviewable anti-cheat telemetry without hair-trigger automatic bans.
type SecurityEvent struct {
	Timestamp time.Time      `json:"timestamp"`
	PlayerID  string         `json:"player_id"`
	RoomID    string         `json:"room_id,omitempty"`
	Category  string         `json:"category"`
	Severity  string         `json:"severity"`
	Details   map[string]any `json:"details"`
}

// Auditor stores bounded recent suspicious events for review and emits structured logs.
type Auditor struct {
	mu       sync.Mutex
	logger   *slog.Logger
	events   []SecurityEvent
	maxItems int
	strikes  map[string]int
}

func NewAuditor(logger *slog.Logger, maxItems int) *Auditor {
	if maxItems <= 0 {
		maxItems = 500
	}
	return &Auditor{
		logger:   logger,
		events:   make([]SecurityEvent, 0, maxItems),
		maxItems: maxItems,
		strikes:  make(map[string]int),
	}
}

func (a *Auditor) Record(playerID, roomID, category, severity string, details map[string]any) int {
	a.mu.Lock()
	a.strikes[playerID]++
	strikeCount := a.strikes[playerID]
	ev := SecurityEvent{
		Timestamp: time.Now().UTC(),
		PlayerID:  playerID,
		RoomID:    roomID,
		Category:  category,
		Severity:  severity,
		Details:   details,
	}
	if len(a.events) >= a.maxItems {
		copy(a.events, a.events[1:])
		a.events[len(a.events)-1] = ev
	} else {
		a.events = append(a.events, ev)
	}
	a.mu.Unlock()

	if a.logger != nil {
		a.logger.Warn("security_audit_event",
			"player_id", playerID,
			"room_id", roomID,
			"category", category,
			"severity", severity,
			"strike_count", strikeCount,
			"details", details,
		)
	}
	return strikeCount
}

func (a *Auditor) RecentEvents() []SecurityEvent {
	a.mu.Lock()
	defer a.mu.Unlock()
	out := make([]SecurityEvent, len(a.events))
	copy(out, a.events)
	return out
}

func (a *Auditor) StrikeCount(playerID string) int {
	a.mu.Lock()
	defer a.mu.Unlock()
	return a.strikes[playerID]
}

// ValidateClientVersion checks major.minor.patch >= MinSupportedClientVersion.
func ValidateClientVersion(v string) error {
	v = strings.TrimSpace(v)
	if v == "" {
		return ErrUnsupportedClient
	}
	cur := parseSemver(v)
	min := parseSemver(MinSupportedClientVersion)
	for i := 0; i < 3; i++ {
		if cur[i] > min[i] {
			return nil
		}
		if cur[i] < min[i] {
			return ErrUnsupportedClient
		}
	}
	return nil
}

func parseSemver(v string) [3]int {
	v = strings.TrimPrefix(v, "v")
	parts := strings.Split(v, ".")
	var out [3]int
	for i := 0; i < len(parts) && i < 3; i++ {
		val := 0
		for _, ch := range parts[i] {
			if ch < '0' || ch > '9' {
				break
			}
			val = val*10 + int(ch-'0')
		}
		out[i] = val
	}
	return out
}

// MovementValidationResult reports the authoritative clamped coordinates and whether correction occurred.
type MovementValidationResult struct {
	X             float64
	Y             float64
	Z             float64
	Yaw           float64
	Corrected     bool
	SpeedAnomaly  bool
	BoundsClamped bool
}

// ValidatePlayerMovement enforces finite floats, max walk speed, outer fence bounds, and pond water exclusion.
func ValidatePlayerMovement(prevX, prevZ, reqX, reqY, reqZ, reqYaw, dtSec float64, elapsedWallSec float64) (MovementValidationResult, error) {
	if !isFinite(reqX) || !isFinite(reqY) || !isFinite(reqZ) || !isFinite(reqYaw) || !isFinite(dtSec) {
		return MovementValidationResult{}, ErrInvalidFloat
	}

	// Normalize Yaw into [-pi, pi]
	yaw := math.Mod(reqYaw, 2*math.Pi)
	if yaw > math.Pi {
		yaw -= 2 * math.Pi
	} else if yaw < -math.Pi {
		yaw += 2 * math.Pi
	}

	effectiveDT := math.Max(dtSec, elapsedWallSec)
	if effectiveDT < MinAllowedMoveDT {
		effectiveDT = MinAllowedMoveDT
	}
	if effectiveDT > MaxAllowedMoveDT {
		effectiveDT = MaxAllowedMoveDT
	}

	dx := reqX - prevX
	dz := reqZ - prevZ
	dist := math.Hypot(dx, dz)

	maxAllowedDist := MaxPlayerWalkSpeedMPS*effectiveDT + 0.35 // small network batching slack
	res := MovementValidationResult{
		X:   reqX,
		Y:   0.0, // Pond bank walkway is flat at Y = 0
		Z:   reqZ,
		Yaw: yaw,
	}

	if dist > maxAllowedDist {
		if dist > maxAllowedDist+MaxMoveStepAllowanceM {
			res.SpeedAnomaly = true
		}
		scale := maxAllowedDist / dist
		res.X = prevX + dx*scale
		res.Z = prevZ + dz*scale
		res.Corrected = true
	}

	// Clamp to outer venue fence
	if res.X > OuterFenceHalfX {
		res.X = OuterFenceHalfX
		res.Corrected = true
		res.BoundsClamped = true
	} else if res.X < -OuterFenceHalfX {
		res.X = -OuterFenceHalfX
		res.Corrected = true
		res.BoundsClamped = true
	}
	if res.Z > OuterFenceHalfZ {
		res.Z = OuterFenceHalfZ
		res.Corrected = true
		res.BoundsClamped = true
	} else if res.Z < -OuterFenceHalfZ {
		res.Z = -OuterFenceHalfZ
		res.Corrected = true
		res.BoundsClamped = true
	}

	// Push outside pond water rectangle [-WaterHalfX..WaterHalfX] x [-WaterHalfZ..WaterHalfZ]
	waterLimX := WaterHalfX + WaterMargin
	waterLimZ := WaterHalfZ + WaterMargin
	if math.Abs(res.X) < waterLimX && math.Abs(res.Z) < waterLimZ {
		penX := waterLimX - math.Abs(res.X)
		penZ := waterLimZ - math.Abs(res.Z)
		if penX < penZ {
			if res.X >= 0 {
				res.X = waterLimX
			} else {
				res.X = -waterLimX
			}
		} else {
			if res.Z >= 0 {
				res.Z = waterLimZ
			} else {
				res.Z = -waterLimZ
			}
		}
		res.Corrected = true
		res.BoundsClamped = true
	}

	return res, nil
}

func isFinite(v float64) bool {
	return !math.IsNaN(v) && !math.IsInf(v, 0)
}
