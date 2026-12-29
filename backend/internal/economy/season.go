package economy

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"sync"
	"time"

	"galatama/backend/internal/database"
)

var (
	ErrSeasonRewardNotFound       = errors.New("no end-of-season reward found for player in requested season")
	ErrSeasonRewardAlreadyClaimed = errors.New("end-of-season reward already claimed")
)

type SeasonInfo struct {
	SeasonNumber int       `json:"season_number"`
	SeasonID     string    `json:"season_id"`
	SeasonName   string    `json:"season_name"`
	StartedAt    time.Time `json:"started_at"`
	EndsAt       time.Time `json:"ends_at"`
	RemainingSec int64     `json:"remaining_sec"`
}

type SeasonRewardGrant struct {
	SeasonID      string    `json:"season_id"`
	SeasonName    string    `json:"season_name"`
	UserID        string    `json:"user_id"`
	FinalRank     int       `json:"final_rank"`
	RankTier      string    `json:"rank_tier"`
	RewardGold    int64     `json:"reward_gold"`
	RewardDiamond int64     `json:"reward_diamonds"`
	RewardTickets int       `json:"reward_tickets"`
	Claimed       bool      `json:"claimed"`
	ClaimedAt     time.Time `json:"claimed_at,omitempty"`
}

type SeasonArchive struct {
	SeasonNumber   int                 `json:"season_number"`
	SeasonID       string              `json:"season_id"`
	SeasonName     string              `json:"season_name"`
	StartedAt      time.Time           `json:"started_at"`
	ClosedAt       time.Time           `json:"closed_at"`
	PlayersAwarded int                 `json:"players_awarded"`
	TopThree       []SeasonRewardGrant `json:"top_three"`
}

// SeasonManager handles seasonal lifecycle, automatic end-of-season rollover, and idempotent rank-tier reward distribution.
type SeasonManager struct {
	store        database.Store
	durationDays int

	mu        sync.RWMutex
	number    int
	seasonID  string
	name      string
	startedAt time.Time
	endsAt    time.Time
	archives  []SeasonArchive
	// userID -> seasonID -> grant
	grants map[string]map[string]*SeasonRewardGrant
}

func NewSeasonManager(store database.Store, durationDays int) *SeasonManager {
	if durationDays <= 0 {
		durationDays = 30
	}
	now := time.Now().UTC()
	return &SeasonManager{
		store:        store,
		durationDays: durationDays,
		number:       1,
		seasonID:     "season_1_nusantara",
		name:         "Musim Nusantara 1",
		startedAt:    now,
		endsAt:       now.AddDate(0, 0, durationDays),
		grants:       make(map[string]map[string]*SeasonRewardGrant),
	}
}

func (sm *SeasonManager) Current(now time.Time) SeasonInfo {
	if now.IsZero() {
		now = time.Now().UTC()
	}
	sm.mu.RLock()
	defer sm.mu.RUnlock()
	rem := int64(sm.endsAt.Sub(now).Seconds())
	if rem < 0 {
		rem = 0
	}
	return SeasonInfo{
		SeasonNumber: sm.number,
		SeasonID:     sm.seasonID,
		SeasonName:   sm.name,
		StartedAt:    sm.startedAt,
		EndsAt:       sm.endsAt,
		RemainingSec: rem,
	}
}

// EnsureCurrent checks if the active season has passed its end timestamp and rolls over automatically.
func (sm *SeasonManager) EnsureCurrent(ctx context.Context, now time.Time) (SeasonInfo, *SeasonArchive) {
	if now.IsZero() {
		now = time.Now().UTC()
	}
	sm.mu.RLock()
	expired := !now.Before(sm.endsAt)
	sm.mu.RUnlock()
	if !expired {
		return sm.Current(now), nil
	}
	arch, next := sm.TriggerRollover(ctx, now, "")
	return next, &arch
}

// SetEndsAt overrides the active season end timestamp (useful for ops scheduling and deterministic tests).
func (sm *SeasonManager) SetEndsAt(t time.Time) {
	sm.mu.Lock()
	defer sm.mu.Unlock()
	sm.endsAt = t.UTC()
}

func TierEndOfSeasonReward(rankTier string, finalRank int, totalCatches int) (gold int64, diamonds int64, tickets int) {
	switch rankTier {
	case "Raja Galatama":
		gold, diamonds, tickets = 2500, 60, 3
	case "Master Empang":
		gold, diamonds, tickets = 1500, 35, 2
	case "Juragan":
		gold, diamonds, tickets = 800, 15, 1
	default:
		if totalCatches > 0 {
			gold, diamonds, tickets = 300, 0, 1
		}
	}
	if finalRank == 1 && gold > 0 {
		gold += 1500
		diamonds += 30
	} else if finalRank == 2 && gold > 0 {
		gold += 900
		diamonds += 18
	} else if finalRank == 3 && gold > 0 {
		gold += 500
		diamonds += 10
	}
	return gold, diamonds, tickets
}

// TriggerRollover closes the current season, snapshots ranked standings into claimable end-of-season rewards,
// and opens the next season cleanly.
func (sm *SeasonManager) TriggerRollover(ctx context.Context, now time.Time, nextName string) (SeasonArchive, SeasonInfo) {
	if now.IsZero() {
		now = time.Now().UTC()
	}
	var standings []database.GlobalRankEntry
	if sm.store != nil {
		if rows, err := sm.store.ListGlobalLeaderboard(ctx, 100); err == nil {
			standings = rows
		}
	}

	sm.mu.Lock()
	defer sm.mu.Unlock()

	closedNumber := sm.number
	closedID := sm.seasonID
	closedName := sm.name
	closedStart := sm.startedAt

	awarded := 0
	topThree := make([]SeasonRewardGrant, 0, 3)
	for _, entry := range standings {
		g, d, t := TierEndOfSeasonReward(entry.RankTier, entry.Rank, entry.TotalCatches)
		if g == 0 && d == 0 && t == 0 {
			continue
		}
		grant := &SeasonRewardGrant{
			SeasonID:      closedID,
			SeasonName:    closedName,
			UserID:        entry.UserID,
			FinalRank:     entry.Rank,
			RankTier:      entry.RankTier,
			RewardGold:    g,
			RewardDiamond: d,
			RewardTickets: t,
		}
		if sm.grants[entry.UserID] == nil {
			sm.grants[entry.UserID] = make(map[string]*SeasonRewardGrant)
		}
		sm.grants[entry.UserID][closedID] = grant
		awarded++
		if len(topThree) < 3 {
			topThree = append(topThree, *grant)
		}
	}

	arch := SeasonArchive{
		SeasonNumber:   closedNumber,
		SeasonID:       closedID,
		SeasonName:     closedName,
		StartedAt:      closedStart,
		ClosedAt:       now,
		PlayersAwarded: awarded,
		TopThree:       topThree,
	}
	sm.archives = append(sm.archives, arch)

	sm.number++
	sm.seasonID = fmt.Sprintf("season_%d_nusantara", sm.number)
	cleanNext := strings.TrimSpace(nextName)
	if cleanNext == "" {
		cleanNext = fmt.Sprintf("Musim Nusantara %d", sm.number)
	}
	sm.name = cleanNext
	sm.startedAt = now
	sm.endsAt = now.AddDate(0, 0, sm.durationDays)

	nextInfo := SeasonInfo{
		SeasonNumber: sm.number,
		SeasonID:     sm.seasonID,
		SeasonName:   sm.name,
		StartedAt:    sm.startedAt,
		EndsAt:       sm.endsAt,
		RemainingSec: int64(sm.endsAt.Sub(now).Seconds()),
	}
	return arch, nextInfo
}

func (sm *SeasonManager) PendingRewardsForUser(userID string) []SeasonRewardGrant {
	sm.mu.RLock()
	defer sm.mu.RUnlock()
	m := sm.grants[userID]
	out := make([]SeasonRewardGrant, 0, len(m))
	for _, g := range m {
		if g != nil {
			out = append(out, *g)
		}
	}
	return out
}

func (sm *SeasonManager) Archives() []SeasonArchive {
	sm.mu.RLock()
	defer sm.mu.RUnlock()
	out := make([]SeasonArchive, len(sm.archives))
	copy(out, sm.archives)
	return out
}

// ClaimSeasonReward applies idempotent currency rewards for a finished season.
func (sm *SeasonManager) ClaimSeasonReward(ctx context.Context, userID, seasonID string) (*SeasonRewardGrant, *database.Currencies, error) {
	cleanSeason := strings.TrimSpace(seasonID)
	sm.mu.Lock()
	userMap := sm.grants[userID]
	var target *SeasonRewardGrant
	if userMap != nil {
		if cleanSeason != "" {
			target = userMap[cleanSeason]
		} else {
			for _, g := range userMap {
				if g != nil && !g.Claimed {
					target = g
					cleanSeason = g.SeasonID
					break
				}
			}
		}
	}
	if target == nil {
		sm.mu.Unlock()
		return nil, nil, ErrSeasonRewardNotFound
	}
	if target.Claimed {
		sm.mu.Unlock()
		return nil, nil, ErrSeasonRewardAlreadyClaimed
	}
	gCopy := *target
	sm.mu.Unlock()

	var curr *database.Currencies
	if sm.store != nil {
		apply := func(cType database.CurrencyType, delta int64, suffix string) error {
			if delta <= 0 {
				return nil
			}
			_, c, err := sm.store.ApplyCurrencyMutation(ctx, database.CurrencyMutation{
				UserID:         userID,
				IdempotencyKey: fmt.Sprintf("season_end:%s:%s:%s", cleanSeason, userID, suffix),
				Currency:       cType,
				Delta:          delta,
				Reason:         "season_end_reward",
				ReferenceType:  "season",
				ReferenceID:    cleanSeason,
			})
			if err == nil && c != nil {
				curr = c
			}
			return err
		}
		if err := apply(database.CurrencyGold, gCopy.RewardGold, "g"); err != nil {
			return nil, nil, err
		}
		if err := apply(database.CurrencyDiamond, gCopy.RewardDiamond, "d"); err != nil {
			return nil, nil, err
		}
		if err := apply(database.CurrencyTicket, int64(gCopy.RewardTickets), "t"); err != nil {
			return nil, nil, err
		}
		if curr == nil {
			_, curr, _ = sm.store.GetProfileAndCurrencies(ctx, userID)
		}
	}

	now := time.Now().UTC()
	sm.mu.Lock()
	if sm.grants[userID] != nil && sm.grants[userID][cleanSeason] != nil {
		sm.grants[userID][cleanSeason].Claimed = true
		sm.grants[userID][cleanSeason].ClaimedAt = now
		gCopy = *sm.grants[userID][cleanSeason]
	}
	sm.mu.Unlock()
	return &gCopy, curr, nil
}
