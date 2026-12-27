package redis

import (
	"context"
	"encoding/json"
	"fmt"
	"sync"
	"time"

	goredis "github.com/redis/go-redis/v9"
)

// RoomDirectoryEntry stores ephemeral room state in Redis for matchmaking & distributed visibility.
type RoomDirectoryEntry struct {
	RoomID         string    `json:"room_id"`
	PondID         string    `json:"pond_id"`
	RoomType       string    `json:"room_type"`
	State          string    `json:"state"`
	CurrentPlayers int       `json:"current_players"`
	MaxPlayers     int       `json:"max_players"`
	HasPassword    bool      `json:"has_password"`
	UpdatedAt      time.Time `json:"updated_at"`
}

// Coordinator manages ephemeral presence, room registry, and distributed rate-limit counters.
// Redis is NEVER used as the permanent source of truth for currencies, purchases, or inventory.
type Coordinator interface {
	Mode() string
	Ping(ctx context.Context) error
	Close() error

	UpsertRoomRegistry(ctx context.Context, entry RoomDirectoryEntry, ttl time.Duration) error
	RemoveRoomRegistry(ctx context.Context, roomID string) error

	SetPlayerPresence(ctx context.Context, playerID, roomID string, ttl time.Duration) error
	GetPlayerPresence(ctx context.Context, playerID string) (string, error)
	ClearPlayerPresence(ctx context.Context, playerID, expectedRoomID string) error

	AllowRateLimit(ctx context.Context, key string, limit int, window time.Duration) (bool, error)
}

type RedisCoordinator struct {
	client *goredis.Client
}

func NewRedisCoordinator(ctx context.Context, redisURL string) (*RedisCoordinator, error) {
	opts, err := goredis.ParseURL(redisURL)
	if err != nil {
		return nil, fmt.Errorf("parse REDIS_URL: %w", err)
	}
	client := goredis.NewClient(opts)
	pingCtx, cancel := context.WithTimeout(ctx, 3*time.Second)
	defer cancel()
	if err := client.Ping(pingCtx).Err(); err != nil {
		_ = client.Close()
		return nil, fmt.Errorf("ping redis: %w", err)
	}
	return &RedisCoordinator{client: client}, nil
}

func (r *RedisCoordinator) Mode() string                 { return "redis" }
func (r *RedisCoordinator) Ping(ctx context.Context) error { return r.client.Ping(ctx).Err() }
func (r *RedisCoordinator) Close() error                 { return r.client.Close() }

func (r *RedisCoordinator) UpsertRoomRegistry(ctx context.Context, entry RoomDirectoryEntry, ttl time.Duration) error {
	raw, err := json.Marshal(entry)
	if err != nil {
		return err
	}
	return r.client.Set(ctx, "galatama:room:"+entry.RoomID, raw, ttl).Err()
}

func (r *RedisCoordinator) RemoveRoomRegistry(ctx context.Context, roomID string) error {
	return r.client.Del(ctx, "galatama:room:"+roomID).Err()
}

func (r *RedisCoordinator) SetPlayerPresence(ctx context.Context, playerID, roomID string, ttl time.Duration) error {
	return r.client.Set(ctx, "galatama:presence:"+playerID, roomID, ttl).Err()
}

func (r *RedisCoordinator) GetPlayerPresence(ctx context.Context, playerID string) (string, error) {
	val, err := r.client.Get(ctx, "galatama:presence:"+playerID).Result()
	if err == goredis.Nil {
		return "", nil
	}
	return val, err
}

func (r *RedisCoordinator) ClearPlayerPresence(ctx context.Context, playerID, expectedRoomID string) error {
	const luaScript = `
		if redis.call("GET", KEYS[1]) == ARGV[1] then
			return redis.call("DEL", KEYS[1])
		end
		return 0
	`
	return r.client.Eval(ctx, luaScript, []string{"galatama:presence:" + playerID}, expectedRoomID).Err()
}

func (r *RedisCoordinator) AllowRateLimit(ctx context.Context, key string, limit int, window time.Duration) (bool, error) {
	fullKey := "galatama:rl:" + key
	// Atomic fixed-window counter: only set TTL when key is freshly created so active traffic cannot extend lockout forever.
	const luaFixedWindow = `
		local current = redis.call("INCR", KEYS[1])
		if current == 1 then
			redis.call("PEXPIRE", KEYS[1], ARGV[1])
		end
		return current
	`
	ms := window.Milliseconds()
	if ms < 100 {
		ms = 100
	}
	res, err := r.client.Eval(ctx, luaFixedWindow, []string{fullKey}, ms).Int64()
	if err != nil {
		return false, err
	}
	return res <= int64(limit), nil
}

// MemoryCoordinator provides single-node ephemeral coordination when REDIS_URL is not configured.
type MemoryCoordinator struct {
	mu       sync.RWMutex
	rooms    map[string]RoomDirectoryEntry
	presence map[string]presenceEntry
	counters map[string]rateWindow
}

type presenceEntry struct {
	roomID    string
	expiresAt time.Time
}

type rateWindow struct {
	count     int
	expiresAt time.Time
}

func NewMemoryCoordinator() *MemoryCoordinator {
	return &MemoryCoordinator{
		rooms:    make(map[string]RoomDirectoryEntry),
		presence: make(map[string]presenceEntry),
		counters: make(map[string]rateWindow),
	}
}

func (m *MemoryCoordinator) Mode() string                   { return "memory" }
func (m *MemoryCoordinator) Ping(_ context.Context) error   { return nil }
func (m *MemoryCoordinator) Close() error                   { return nil }

func (m *MemoryCoordinator) UpsertRoomRegistry(_ context.Context, entry RoomDirectoryEntry, _ time.Duration) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.rooms[entry.RoomID] = entry
	return nil
}

func (m *MemoryCoordinator) RemoveRoomRegistry(_ context.Context, roomID string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	delete(m.rooms, roomID)
	return nil
}

func (m *MemoryCoordinator) SetPlayerPresence(_ context.Context, playerID, roomID string, ttl time.Duration) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.presence[playerID] = presenceEntry{roomID: roomID, expiresAt: time.Now().Add(ttl)}
	return nil
}

func (m *MemoryCoordinator) GetPlayerPresence(_ context.Context, playerID string) (string, error) {
	m.mu.RLock()
	defer m.mu.RUnlock()
	entry, ok := m.presence[playerID]
	if !ok || time.Now().After(entry.expiresAt) {
		return "", nil
	}
	return entry.roomID, nil
}

func (m *MemoryCoordinator) ClearPlayerPresence(_ context.Context, playerID, expectedRoomID string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if entry, ok := m.presence[playerID]; ok && (expectedRoomID == "" || entry.roomID == expectedRoomID) {
		delete(m.presence, playerID)
	}
	return nil
}

func (m *MemoryCoordinator) AllowRateLimit(_ context.Context, key string, limit int, window time.Duration) (bool, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	now := time.Now()
	// Bound in-memory rate-limit table against unbounded IP cardinality growth.
	if len(m.counters) > 4096 {
		for k, v := range m.counters {
			if now.After(v.expiresAt) {
				delete(m.counters, k)
			}
		}
	}
	if len(m.presence) > 4096 {
		for k, v := range m.presence {
			if now.After(v.expiresAt) {
				delete(m.presence, k)
			}
		}
	}
	w, ok := m.counters[key]
	if !ok || now.After(w.expiresAt) {
		m.counters[key] = rateWindow{count: 1, expiresAt: now.Add(window)}
		return true, nil
	}
	w.count++
	m.counters[key] = w
	return w.count <= limit, nil
}
