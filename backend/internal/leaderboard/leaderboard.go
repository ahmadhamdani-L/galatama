package leaderboard

import (
	"math"
	"sort"
	"sync"
	"time"
)

type RankingMode string

const (
	ModeHeaviestSingle RankingMode = "heaviest_single"
	ModeTotalWeight    RankingMode = "total_weight"
	ModeTotalCount     RankingMode = "total_count"
)

type Entry struct {
	PlayerID         string    `json:"player_id"`
	DisplayName      string    `json:"display_name"`
	AvatarID         string    `json:"avatar_id"`
	Rank             int       `json:"rank"`
	BestFishKg       float64   `json:"best_fish_kg"`
	BestSpecies      string    `json:"best_species,omitempty"`
	TotalWeightKg    float64   `json:"total_weight_kg"`
	TotalCatchCount  int       `json:"total_catch_count"`
	TournamentPoints int       `json:"tournament_points"`
	FirstBestAt      time.Time `json:"-"`
}

// Board computes deterministic server-side rankings across all 3 Galatama tournament modes.
// Tie-breaking rule: earlier timestamp achieving the primary score wins; final fallback is lexicographic PlayerID.
type Board struct {
	mu      sync.RWMutex
	mode    RankingMode
	entries map[string]*Entry
}

func NewBoard(mode RankingMode) *Board {
	if mode == "" {
		mode = ModeHeaviestSingle
	}
	return &Board{
		mode:    mode,
		entries: make(map[string]*Entry),
	}
}

func (b *Board) RecordCatch(playerID, displayName, avatarID, species string, weightKg float64, caughtAt time.Time) {
	if weightKg <= 0 || math.IsNaN(weightKg) || math.IsInf(weightKg, 0) {
		return
	}
	b.mu.Lock()
	defer b.mu.Unlock()

	e, exists := b.entries[playerID]
	if !exists {
		e = &Entry{
			PlayerID:    playerID,
			DisplayName: displayName,
			AvatarID:    avatarID,
			FirstBestAt: caughtAt,
		}
		b.entries[playerID] = e
	}
	wRounded := math.Round(weightKg*1000) / 1000
	e.TotalCatchCount++
	e.TotalWeightKg = math.Round((e.TotalWeightKg+wRounded)*1000) / 1000
	if wRounded > e.BestFishKg {
		e.BestFishKg = wRounded
		e.BestSpecies = species
		if b.mode == ModeHeaviestSingle {
			e.FirstBestAt = caughtAt
		}
	}
	if b.mode != ModeHeaviestSingle {
		e.FirstBestAt = caughtAt
	}
	e.TournamentPoints = int(math.Round(e.BestFishKg*100)) + e.TotalCatchCount*10
}

func (b *Board) Snapshot() []Entry {
	b.mu.RLock()
	list := make([]Entry, 0, len(b.entries))
	for _, e := range b.entries {
		list = append(list, *e)
	}
	mode := b.mode
	b.mu.RUnlock()

	sort.Slice(list, func(i, j int) bool {
		a, c := list[i], list[j]
		switch mode {
		case ModeTotalWeight:
			if a.TotalWeightKg != c.TotalWeightKg {
				return a.TotalWeightKg > c.TotalWeightKg
			}
			if a.BestFishKg != c.BestFishKg {
				return a.BestFishKg > c.BestFishKg
			}
		case ModeTotalCount:
			if a.TotalCatchCount != c.TotalCatchCount {
				return a.TotalCatchCount > c.TotalCatchCount
			}
			if a.TotalWeightKg != c.TotalWeightKg {
				return a.TotalWeightKg > c.TotalWeightKg
			}
		default: // ModeHeaviestSingle
			if a.BestFishKg != c.BestFishKg {
				return a.BestFishKg > c.BestFishKg
			}
			if a.TotalWeightKg != c.TotalWeightKg {
				return a.TotalWeightKg > c.TotalWeightKg
			}
		}
		if !a.FirstBestAt.Equal(c.FirstBestAt) {
			return a.FirstBestAt.Before(c.FirstBestAt)
		}
		return a.PlayerID < c.PlayerID
	})

	for idx := range list {
		list[idx].Rank = idx + 1
	}
	return list
}
