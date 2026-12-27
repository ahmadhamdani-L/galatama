package tournament

import (
	"time"

	"galatama/backend/internal/database"
	"galatama/backend/internal/leaderboard"
)

type PrizeTier string

const (
	TierMiniMatch    PrizeTier = "mini_match"
	TierStandard     PrizeTier = "standard"
	TierChampionship PrizeTier = "championship"
)

type PrizeSummary struct {
	Tier             PrizeTier `json:"prize_tier"`
	ParticipantCount int       `json:"participant_count"`
	Label            string    `json:"prize_tier_label"`
	Rank1Gold        int64     `json:"rank1_gold"`
	Rank1Tickets     int       `json:"rank1_tickets"`
}

type Session struct {
	TournamentID    string
	RoomID          string
	PondID          string
	Title           string
	RankingMode     leaderboard.RankingMode
	EntryTicketCost int
	DurationSeconds int
	StartsAt        time.Time
	EndsAt          time.Time
}

// ResolvePrizeTier scales tournament prize pools fairly by actual participant count so 1-3 player
// rooms cannot farm surplus entry tickets while full 10+ player Galatama lobbies award full prizes.
func ResolvePrizeTier(participantCount int) PrizeSummary {
	if participantCount < 1 {
		participantCount = 1
	}
	switch {
	case participantCount >= 10:
		return PrizeSummary{
			Tier:             TierChampionship,
			ParticipantCount: participantCount,
			Label:            "Kejuaraan Penuh (10+ Peserta)",
			Rank1Gold:        1200,
			Rank1Tickets:     3,
		}
	case participantCount >= 4:
		return PrizeSummary{
			Tier:             TierStandard,
			ParticipantCount: participantCount,
			Label:            "Turnamen Standar (4-9 Peserta)",
			Rank1Gold:        700,
			Rank1Tickets:     2,
		}
	case participantCount >= 2:
		return PrizeSummary{
			Tier:             TierMiniMatch,
			ParticipantCount: participantCount,
			Label:            "Mini-Match (2-3 Peserta)",
			Rank1Gold:        350,
			Rank1Tickets:     1,
		}
	default:
		return PrizeSummary{
			Tier:             TierMiniMatch,
			ParticipantCount: 1,
			Label:            "Sesi Solo (1 Peserta — Anti-Farming)",
			Rank1Gold:        200,
			Rank1Tickets:     0,
		}
	}
}

// ComputeResultsAndPrizes builds deterministic Top-N results using len(entries) as participant count.
func ComputeResultsAndPrizes(tournamentID string, entries []leaderboard.Entry) []database.TournamentResultRecord {
	return ComputeResultsAndPrizesForEntrants(tournamentID, entries, len(entries))
}

// ComputeResultsAndPrizesForEntrants computes deterministic Top-N prizes scaled by active room entrants
// so total awarded tickets are always strictly less than total entry tickets consumed.
func ComputeResultsAndPrizesForEntrants(tournamentID string, entries []leaderboard.Entry, participantCount int) []database.TournamentResultRecord {
	if len(entries) > participantCount {
		participantCount = len(entries)
	}
	results := make([]database.TournamentResultRecord, 0, len(entries))
	for _, e := range entries {
		var gold int64
		var tickets int

		switch {
		case participantCount >= 10:
			switch e.Rank {
			case 1:
				gold = 1200
				tickets = 3
			case 2:
				gold = 650
				tickets = 2
			case 3:
				gold = 350
				tickets = 1
			default:
				if e.TotalCatchCount > 0 {
					gold = 75
				}
			}
		case participantCount >= 4:
			switch e.Rank {
			case 1:
				gold = 700
				tickets = 2
			case 2:
				gold = 350
				tickets = 1
			case 3:
				gold = 200
			default:
				if e.TotalCatchCount > 0 {
					gold = 60
				}
			}
		case participantCount >= 2:
			switch e.Rank {
			case 1:
				gold = 350
				tickets = 1 // Break-even refund max; zero net ticket inflation
			case 2:
				gold = 150
			default:
				if e.TotalCatchCount > 0 {
					gold = 75
				}
			}
		default:
			// Solo 1-player tournament room: Gold participation only, 0 tickets (prevents solo ticket farming)
			if e.Rank == 1 && e.TotalCatchCount > 0 {
				gold = 200
			}
		}

		results = append(results, database.TournamentResultRecord{
			TournamentID:     tournamentID,
			UserID:           e.PlayerID,
			DisplayName:      e.DisplayName,
			FinalRank:        e.Rank,
			BestFishKg:       e.BestFishKg,
			TotalWeightKg:    e.TotalWeightKg,
			TotalCatchCount:  e.TotalCatchCount,
			TournamentPoints: e.TournamentPoints,
			RewardGold:       gold,
			RewardTickets:    tickets,
		})
	}
	return results
}
