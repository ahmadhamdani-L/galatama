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
	StationID        int       `json:"station_id,omitempty"`
	Rank             int       `json:"rank"`
	BestFishKg       float64   `json:"best_fish_kg"`
	BestSpecies      string    `json:"best_species,omitempty"`
	TotalWeightKg    float64   `json:"total_weight_kg"`
	TotalCatchCount  int       `json:"total_catch_count"`
	WilayahAWeightKg float64   `json:"wilayah_a_weight_kg,omitempty"`
	WilayahBWeightKg float64   `json:"wilayah_b_weight_kg,omitempty"`
	WilayahAStation  int       `json:"-"`
	WilayahBStation  int       `json:"-"`
	RibbonCount      int       `json:"ribbon_count,omitempty"`
	TournamentPoints int       `json:"tournament_points"`
	FirstBestAt      time.Time `json:"-"`
}

// GalatamaCategories models authentic Indonesian Galatama tournament podium divisions:
// Induk Terberat C1 / C2 / C3, Juara Total Berat Wilayah A (Lapak 1-25) & Wilayah B (Lapak 26-50), and Jackpot Ikan Pita winners.
type GalatamaCategories struct {
	IndukC1       *Entry  `json:"induk_c1,omitempty"`
	IndukC2       *Entry  `json:"induk_c2,omitempty"`
	IndukC3       *Entry  `json:"induk_c3,omitempty"`
	TotalWilayahA *Entry  `json:"total_wilayah_a,omitempty"`
	TotalWilayahB *Entry  `json:"total_wilayah_b,omitempty"`
	RibbonWinners []Entry `json:"ribbon_winners,omitempty"`
}

// PondRecordEntry stores the Hall-of-Fame heaviest valid mouth-hooked Babon for a Galatama venue.
type PondRecordEntry struct {
	PondID      string  `json:"pond_id"`
	VenueName   string  `json:"venue_name"`
	HolderName  string  `json:"holder_name"`
	SpeciesName string  `json:"species_name"`
	WeightKg    float64 `json:"weight_kg"`
	StationID   int     `json:"station_id"`
	UpdatedUnix int64   `json:"updated_unix"`
}

type HallOfFame struct {
	mu      sync.RWMutex
	records map[string]PondRecordEntry
}

func NewHallOfFame() *HallOfFame {
	nowU := time.Now().Unix()
	return &HallOfFame{
		records: map[string]PondRecordEntry{
			"pond_jakarta_lele": {PondID: "pond_jakarta_lele", VenueName: "Kolam Utama Galatama Lele Jakarta", HolderName: "H. Ridwan Kemayoran", SpeciesName: "Lele Galatama Sangkuriang", WeightKg: 9.840, StationID: 12, UpdatedUnix: nowU},
			"pond_subang":       {PondID: "pond_subang", VenueName: "Kolam Galatama Subang Jaya", HolderName: "Kang Asep Subang", SpeciesName: "Ikan Mas Indukan Babon", WeightKg: 8.920, StationID: 7, UpdatedUnix: nowU},
			"pond_bogor_vip":    {PondID: "pond_bogor_vip", VenueName: "Telaga Babon Bogor VIP", HolderName: "Koh Hendra Pajajaran", SpeciesName: "Ikan Patin Sungai Master", WeightKg: 11.450, StationID: 21, UpdatedUnix: nowU},
			"pond_cikole":       {PondID: "pond_cikole", VenueName: "Pemancingan Cikole Asri", HolderName: "Mang Deden Lembang", SpeciesName: "Ikan Mas Indukan Babon", WeightKg: 9.310, StationID: 34, UpdatedUnix: nowU},
			"pond_bekasi":       {PondID: "pond_bekasi", VenueName: "Arena Master Monster Bekasi", HolderName: "Bang Baim Patriot", SpeciesName: "Lele Galatama Sangkuriang", WeightKg: 10.680, StationID: 44, UpdatedUnix: nowU},
		},
	}
}

func (h *HallOfFame) ObserveValidCatch(pondID, holderName, speciesName string, weightKg float64, stationID int) (broken bool, rec PondRecordEntry) {
	if h == nil || pondID == "" || weightKg <= 0 {
		return false, PondRecordEntry{}
	}
	h.mu.Lock()
	defer h.mu.Unlock()
	cur, ok := h.records[pondID]
	wRound := math.Round(weightKg*1000) / 1000
	if !ok || wRound > cur.WeightKg {
		venue := cur.VenueName
		if venue == "" {
			venue = pondID
		}
		next := PondRecordEntry{
			PondID:      pondID,
			VenueName:   venue,
			HolderName:  holderName,
			SpeciesName: speciesName,
			WeightKg:    wRound,
			StationID:   stationID,
			UpdatedUnix: time.Now().Unix(),
		}
		h.records[pondID] = next
		return true, next
	}
	return false, cur
}

func (h *HallOfFame) ListRecords() []PondRecordEntry {
	if h == nil {
		return nil
	}
	h.mu.RLock()
	defer h.mu.RUnlock()
	order := []string{"pond_jakarta_lele", "pond_subang", "pond_bogor_vip", "pond_cikole", "pond_bekasi"}
	out := make([]PondRecordEntry, 0, len(h.records))
	seen := make(map[string]bool, len(order))
	for _, pid := range order {
		if r, ok := h.records[pid]; ok {
			out = append(out, r)
			seen[pid] = true
		}
	}
	for pid, r := range h.records {
		if !seen[pid] {
			out = append(out, r)
		}
	}
	return out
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

// Reset clears round entries cleanly (used when transitioning from Qualifier to Grand Final).
func (b *Board) Reset() {
	b.mu.Lock()
	defer b.mu.Unlock()
	b.entries = make(map[string]*Entry)
}

// DualAwards holds the two official Galatama championship winners in Grand Final:
// Total Weight Champion ("Juara Total Berat") and Heaviest Babon Champion ("Juara Indukan Terberat").
type DualAwards struct {
	TotalWeightChampion   *Entry `json:"total_weight_champion,omitempty"`
	HeaviestBabonChampion *Entry `json:"heaviest_babon_champion,omitempty"`
}

func (b *Board) DualAwardsSnapshot() DualAwards {
	b.mu.RLock()
	defer b.mu.RUnlock()
	var bestTotal *Entry
	var bestSingle *Entry
	for _, e := range b.entries {
		if e.TotalCatchCount <= 0 {
			continue
		}
		cp := *e
		if bestTotal == nil || cp.TotalWeightKg > bestTotal.TotalWeightKg ||
			(cp.TotalWeightKg == bestTotal.TotalWeightKg && cp.PlayerID < bestTotal.PlayerID) {
			t := cp
			bestTotal = &t
		}
		if bestSingle == nil || cp.BestFishKg > bestSingle.BestFishKg ||
			(cp.BestFishKg == bestSingle.BestFishKg && cp.PlayerID < bestSingle.PlayerID) {
			s := cp
			bestSingle = &s
		}
	}
	return DualAwards{
		TotalWeightChampion:   bestTotal,
		HeaviestBabonChampion: bestSingle,
	}
}

func (b *Board) RecordCatch(playerID, displayName, avatarID, species string, weightKg float64, caughtAt time.Time) {
	b.RecordCatchWithMeta(playerID, displayName, avatarID, species, weightKg, 0, false, caughtAt)
}

func (b *Board) RecordCatchWithMeta(playerID, displayName, avatarID, species string, weightKg float64, stationID int, isRibbon bool, caughtAt time.Time) {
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
			StationID:   stationID,
			FirstBestAt: caughtAt,
		}
		b.entries[playerID] = e
	}
	if stationID > 0 {
		e.StationID = stationID
	}
	if displayName != "" {
		e.DisplayName = displayName
	}
	wRounded := math.Round(weightKg*1000) / 1000
	e.TotalCatchCount++
	if isRibbon {
		e.RibbonCount++
	}
	e.TotalWeightKg = math.Round((e.TotalWeightKg+wRounded)*1000) / 1000
	if stationID >= 1 && stationID <= 25 {
		e.WilayahAWeightKg = math.Round((e.WilayahAWeightKg+wRounded)*1000) / 1000
		e.WilayahAStation = stationID
	} else if stationID >= 26 && stationID <= 50 {
		e.WilayahBWeightKg = math.Round((e.WilayahBWeightKg+wRounded)*1000) / 1000
		e.WilayahBStation = stationID
	}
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
	e.TournamentPoints = int(math.Round(e.BestFishKg*100)) + e.TotalCatchCount*10 + e.RibbonCount*50
}

func (b *Board) CategoriesSnapshot() GalatamaCategories {
	b.mu.RLock()
	list := make([]Entry, 0, len(b.entries))
	for _, e := range b.entries {
		list = append(list, *e)
	}
	b.mu.RUnlock()

	// Sort by heaviest single fish for Induk C1 / C2 / C3
	bySingle := make([]Entry, len(list))
	copy(bySingle, list)
	sort.Slice(bySingle, func(i, j int) bool {
		if bySingle[i].BestFishKg != bySingle[j].BestFishKg {
			return bySingle[i].BestFishKg > bySingle[j].BestFishKg
		}
		if !bySingle[i].FirstBestAt.Equal(bySingle[j].FirstBestAt) {
			return bySingle[i].FirstBestAt.Before(bySingle[j].FirstBestAt)
		}
		return bySingle[i].PlayerID < bySingle[j].PlayerID
	})

	var cats GalatamaCategories
	if len(bySingle) >= 1 {
		c1 := bySingle[0]
		c1.Rank = 1
		cats.IndukC1 = &c1
	}
	if len(bySingle) >= 2 {
		c2 := bySingle[1]
		c2.Rank = 2
		cats.IndukC2 = &c2
	}
	if len(bySingle) >= 3 {
		c3 := bySingle[2]
		c3.Rank = 3
		cats.IndukC3 = &c3
	}

	// Juara Total Berat Wilayah A (North Bank Lapak 1..25) & Wilayah B (South Bank Lapak 26..50)
	// Attribute each catch strictly to the bank where it was caught so switching lapak never migrates weight across banks.
	for i := range list {
		item := list[i]
		if item.WilayahAWeightKg > 0 {
			if cats.TotalWilayahA == nil || item.WilayahAWeightKg > cats.TotalWilayahA.TotalWeightKg {
				cp := item
				cp.TotalWeightKg = item.WilayahAWeightKg
				if item.WilayahAStation > 0 {
					cp.StationID = item.WilayahAStation
				}
				cats.TotalWilayahA = &cp
			}
		}
		if item.WilayahBWeightKg > 0 {
			if cats.TotalWilayahB == nil || item.WilayahBWeightKg > cats.TotalWilayahB.TotalWeightKg {
				cp := item
				cp.TotalWeightKg = item.WilayahBWeightKg
				if item.WilayahBStation > 0 {
					cp.StationID = item.WilayahBStation
				}
				cats.TotalWilayahB = &cp
			}
		}
		if item.RibbonCount > 0 {
			cats.RibbonWinners = append(cats.RibbonWinners, item)
		}
	}
	return cats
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
