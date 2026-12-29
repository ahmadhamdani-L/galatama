package room

import (
	"context"
	"errors"
	"math"
	"sort"
	"strings"
	"time"

	"galatama/backend/internal/database"
	"galatama/backend/internal/leaderboard"
)

var (
	ErrClanRequired = errors.New("join a clan before entering a 5v5 Clan War")
	ErrClanTeamFull = errors.New("your clan already has 5 anglers in this Clan War")
	ErrClanMismatch = errors.New("this Clan War is locked between two other clans")
	ErrNotFinalist  = errors.New("you did not advance to the Grand Final — spectate the finalists")
)

const MaxClanWarTeamSize = 5

// ClanWarConfig configures a real-time 5v5 Clan vs Clan room.
type ClanWarConfig struct {
	MatchID         string `json:"match_id"`
	ClanATag        string `json:"clan_a_tag"`
	ClanAName       string `json:"clan_a_name"`
	ClanBTag        string `json:"clan_b_tag,omitempty"` // empty = open challenge; first rival clan locks in
	ClanBName       string `json:"clan_b_name,omitempty"`
	DurationSeconds int    `json:"duration_seconds"`
}

// ClanWarState is the live authoritative 5v5 Clan War scoreboard broadcast on every catch & timer tick.
type ClanWarState struct {
	MatchID       string         `json:"match_id"`
	ClanATag      string         `json:"clan_a_tag"`
	ClanAName     string         `json:"clan_a_name"`
	ClanAWeightKg float64        `json:"clan_a_weight_kg"`
	ClanACatches  int            `json:"clan_a_catches"`
	ClanABestKg   float64        `json:"clan_a_best_kg"`
	ClanAPlayers  int            `json:"clan_a_players"`
	ClanBTag      string         `json:"clan_b_tag"`
	ClanBName     string         `json:"clan_b_name"`
	ClanBWeightKg float64        `json:"clan_b_weight_kg"`
	ClanBCatches  int            `json:"clan_b_catches"`
	ClanBBestKg   float64        `json:"clan_b_best_kg"`
	ClanBPlayers  int            `json:"clan_b_players"`
	LeaderTag     string         `json:"leader_tag,omitempty"`
	WinnerTag     string         `json:"winner_tag,omitempty"`
	State         LifecycleState `json:"state"`
	RemainingSec  int            `json:"remaining_sec"`
}

// BracketState manages a 2-stage Galatama championship: Babak Penyisihan (QUALIFIER) -> Babak Final (FINAL).
type BracketState struct {
	Enabled         bool
	Stage           string // "QUALIFIER" | "FINAL" | "COMPLETED"
	QualifierSec    int
	FinalSec        int
	FinalistCut     int
	FinalistIDs     map[string]bool
	QualifierBoard  []leaderboard.Entry
}

func newClanWarState(cfg *ClanWarConfig) *ClanWarState {
	if cfg == nil {
		return nil
	}
	dur := cfg.DurationSeconds
	if dur < 10 {
		dur = 300
	}
	return &ClanWarState{
		MatchID:      cfg.MatchID,
		ClanATag:     strings.ToUpper(strings.TrimSpace(cfg.ClanATag)),
		ClanAName:    strings.TrimSpace(cfg.ClanAName),
		ClanBTag:     strings.ToUpper(strings.TrimSpace(cfg.ClanBTag)),
		ClanBName:    strings.TrimSpace(cfg.ClanBName),
		State:        StateActive,
		RemainingSec: dur,
	}
}

func newBracketState(cfg *TournamentConfig) *BracketState {
	if cfg == nil || !cfg.BracketMode {
		return nil
	}
	totalDur := cfg.DurationSeconds
	if totalDur < 4 {
		totalDur = 300
	}
	qSec := cfg.QualifierSeconds
	if qSec <= 0 || qSec >= totalDur {
		qSec = int(math.Round(float64(totalDur) * 0.55))
		if qSec < 2 {
			qSec = totalDur / 2
		}
	}
	fSec := totalDur - qSec
	if fSec < 2 {
		fSec = 2
	}
	cut := cfg.FinalistCut
	if cut < 2 {
		cut = 5
	}
	if cut > 10 {
		cut = 10
	}
	return &BracketState{
		Enabled:      true,
		Stage:        "QUALIFIER",
		QualifierSec: qSec,
		FinalSec:     fSec,
		FinalistCut:  cut,
		FinalistIDs:  make(map[string]bool),
	}
}

func (cw *ClanWarState) recountTeams(members map[string]*memberSlot) {
	if cw == nil {
		return
	}
	aCnt, bCnt := 0, 0
	for _, slot := range members {
		tag := strings.ToUpper(strings.TrimSpace(slot.data.ClanTag))
		if tag != "" && tag == cw.ClanATag {
			aCnt++
		} else if tag != "" && cw.ClanBTag != "" && tag == cw.ClanBTag {
			bCnt++
		}
	}
	cw.ClanAPlayers = aCnt
	cw.ClanBPlayers = bCnt
	if cw.ClanAWeightKg > cw.ClanBWeightKg {
		cw.LeaderTag = cw.ClanATag
	} else if cw.ClanBWeightKg > cw.ClanAWeightKg {
		cw.LeaderTag = cw.ClanBTag
	} else {
		cw.LeaderTag = ""
	}
}

func (cw *ClanWarState) validateAndAssignTeam(clanTag string, members map[string]*memberSlot) (string, error) {
	tag := strings.ToUpper(strings.TrimSpace(clanTag))
	if tag == "" {
		return "", ErrClanRequired
	}
	cw.recountTeams(members)
	if tag == cw.ClanATag {
		if cw.ClanAPlayers >= MaxClanWarTeamSize {
			return "", ErrClanTeamFull
		}
		return "A", nil
	}
	if cw.ClanBTag == "" {
		cw.ClanBTag = tag
		if cw.ClanBName == "" {
			cw.ClanBName = tag
		}
		return "B", nil
	}
	if tag == cw.ClanBTag {
		if cw.ClanBPlayers >= MaxClanWarTeamSize {
			return "", ErrClanTeamFull
		}
		return "B", nil
	}
	return "", ErrClanMismatch
}

func (cw *ClanWarState) recordValidCatch(clanTag string, weightKg float64) {
	if cw == nil || weightKg <= 0 {
		return
	}
	tag := strings.ToUpper(strings.TrimSpace(clanTag))
	if tag == cw.ClanATag {
		cw.ClanAWeightKg = math.Round((cw.ClanAWeightKg+weightKg)*1000) / 1000
		cw.ClanACatches++
		if weightKg > cw.ClanABestKg {
			cw.ClanABestKg = weightKg
		}
	} else if cw.ClanBTag != "" && tag == cw.ClanBTag {
		cw.ClanBWeightKg = math.Round((cw.ClanBWeightKg+weightKg)*1000) / 1000
		cw.ClanBCatches++
		if weightKg > cw.ClanBBestKg {
			cw.ClanBBestKg = weightKg
		}
	}
	if cw.ClanAWeightKg > cw.ClanBWeightKg {
		cw.LeaderTag = cw.ClanATag
	} else if cw.ClanBWeightKg > cw.ClanAWeightKg {
		cw.LeaderTag = cw.ClanBTag
	} else {
		cw.LeaderTag = ""
	}
}

func (r *Room) distributeClanWarPrizes(ctx context.Context, cw *ClanWarState, members map[string]*memberSlot) {
	if cw == nil {
		return
	}
	if cw.ClanAWeightKg > cw.ClanBWeightKg {
		cw.WinnerTag = cw.ClanATag
	} else if cw.ClanBWeightKg > cw.ClanAWeightKg {
		cw.WinnerTag = cw.ClanBTag
	} else {
		cw.WinnerTag = "DRAW"
	}
	if r.cfg.Store == nil {
		return
	}
	payCtx, cancel := context.WithTimeout(ctx, 4*time.Second)
	defer cancel()
	for pid, slot := range members {
		tag := strings.ToUpper(strings.TrimSpace(slot.data.ClanTag))
		var gold int64
		if cw.WinnerTag == "DRAW" && (cw.ClanACatches > 0 || cw.ClanBCatches > 0) {
			gold = 250
		} else if tag != "" && tag == cw.WinnerTag {
			gold = 500
		} else if slot.data.SessionCatchCount > 0 {
			gold = 120
		}
		if gold <= 0 {
			continue
		}
		_, _, _ = r.cfg.Store.ApplyCurrencyMutation(payCtx, database.CurrencyMutation{
			UserID:         pid,
			IdempotencyKey: "cw5v5:" + cw.MatchID + ":" + pid,
			Currency:       database.CurrencyGold,
			Delta:          gold,
			Reason:         "clan_war_5v5_reward",
			ReferenceType:  "clan_war_5v5",
			ReferenceID:    cw.MatchID,
		})
	}
}

// advanceQualifierToFinal deterministically picks Top-N qualifiers, resets board for Final stage,
// and returns (finalistIDs, eliminatedIDs, qualifierBoard).
func (bs *BracketState) advanceQualifierToFinal(board *leaderboard.Board, members map[string]*memberSlot) ([]string, []string, []leaderboard.Entry) {
	snap := board.Snapshot()
	bs.QualifierBoard = snap

	// Determine dynamic cut: at least 2, at most FinalistCut, and if >=2 players joined, cut roughly top half
	cut := bs.FinalistCut
	totalEntrants := len(members)
	if len(snap) > totalEntrants {
		totalEntrants = len(snap)
	}
	if totalEntrants >= 4 {
		half := (totalEntrants + 1) / 2
		if half < cut {
			cut = half
		}
	}
	if cut < 2 {
		cut = 2
	}

	bs.FinalistIDs = make(map[string]bool)
	finalistList := make([]string, 0, cut)
	// First take top ranked anglers who caught fish
	for _, e := range snap {
		if len(finalistList) >= cut {
			break
		}
		bs.FinalistIDs[e.PlayerID] = true
		finalistList = append(finalistList, e.PlayerID)
	}
	// If fewer than cut caught fish during qualifier, fill deterministically from connected room members so Final is never empty
	if len(finalistList) < cut {
		memberIDs := make([]string, 0, len(members))
		for pid := range members {
			if !bs.FinalistIDs[pid] {
				memberIDs = append(memberIDs, pid)
			}
		}
		sort.Strings(memberIDs)
		for _, pid := range memberIDs {
			if len(finalistList) >= cut {
				break
			}
			bs.FinalistIDs[pid] = true
			finalistList = append(finalistList, pid)
		}
	}

	eliminatedList := make([]string, 0)
	for pid := range members {
		if !bs.FinalistIDs[pid] {
			eliminatedList = append(eliminatedList, pid)
		}
	}
	sort.Strings(eliminatedList)

	bs.Stage = "FINAL"
	board.Reset()
	return finalistList, eliminatedList, snap
}

func (r *Room) awardDualBracketBonus(ctx context.Context, awards leaderboard.DualAwards) {
	if r.cfg.Store == nil {
		return
	}
	payCtx, cancel := context.WithTimeout(ctx, 4*time.Second)
	defer cancel()
	tid := r.tournamentID()
	if awards.TotalWeightChampion != nil {
		_, _, _ = r.cfg.Store.ApplyCurrencyMutation(payCtx, database.CurrencyMutation{
			UserID:         awards.TotalWeightChampion.PlayerID,
			IdempotencyKey: "bracket_total_champ:" + tid + ":" + awards.TotalWeightChampion.PlayerID,
			Currency:       database.CurrencyGold,
			Delta:          300,
			Reason:         "bracket_total_weight_champion",
			ReferenceType:  "tournament_bracket",
			ReferenceID:    tid,
		})
	}
	if awards.HeaviestBabonChampion != nil {
		_, _, _ = r.cfg.Store.ApplyCurrencyMutation(payCtx, database.CurrencyMutation{
			UserID:         awards.HeaviestBabonChampion.PlayerID,
			IdempotencyKey: "bracket_babon_champ:" + tid + ":" + awards.HeaviestBabonChampion.PlayerID,
			Currency:       database.CurrencyGold,
			Delta:          300,
			Reason:         "bracket_heaviest_babon_champion",
			ReferenceType:  "tournament_bracket",
			ReferenceID:    tid,
		})
	}
}
