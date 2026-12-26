package tournament

import (
	"time"

	"galatama/backend/internal/database"
	"galatama/backend/internal/leaderboard"
)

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

// ComputeResultsAndPrizes builds deterministic Top-N results and server-controlled Gold/Ticket prizes.
func ComputeResultsAndPrizes(tournamentID string, entries []leaderboard.Entry) []database.TournamentResultRecord {
	results := make([]database.TournamentResultRecord, 0, len(entries))
	for _, e := range entries {
		var gold int64
		var tickets int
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
				gold = 75 // Participation finish bonus for valid catches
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
