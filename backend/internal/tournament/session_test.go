package tournament_test

import (
	"fmt"
	"testing"

	"galatama/backend/internal/leaderboard"
	"galatama/backend/internal/tournament"
)

func makeEntries(n int) []leaderboard.Entry {
	entries := make([]leaderboard.Entry, 0, n)
	for i := 1; i <= n; i++ {
		entries = append(entries, leaderboard.Entry{
			PlayerID:         fmt.Sprintf("p_%02d", i),
			DisplayName:      fmt.Sprintf("Angler%02d", i),
			Rank:             i,
			BestFishKg:       float64(10-i) * 0.8,
			TotalWeightKg:    float64(15-i) * 0.8,
			TotalCatchCount:  2,
			TournamentPoints: (20 - i) * 100,
		})
	}
	return entries
}

func TestProportionalAntiFarmingPrizesAcrossPlayerCounts(t *testing.T) {
	// Solo 1-player room: must NOT award any ticket (prevents solo infinite ticket farming).
	soloTier := tournament.ResolvePrizeTier(1)
	if soloTier.Tier != tournament.TierMiniMatch || soloTier.Rank1Tickets != 0 {
		t.Fatalf("expected solo tier mini_match with 0 tickets, got %+v", soloTier)
	}
	soloRes := tournament.ComputeResultsAndPrizesForEntrants("t_solo", makeEntries(1), 1)
	if len(soloRes) != 1 || soloRes[0].RewardTickets != 0 || soloRes[0].RewardGold != 200 {
		t.Fatalf("unexpected solo payout: %+v", soloRes)
	}

	// 2-player Mini-Match: Rank 1 gets at most 1 ticket (break-even) + 350 Gold; Rank 2 gets 150 Gold, 0 tickets.
	duoRes := tournament.ComputeResultsAndPrizesForEntrants("t_duo", makeEntries(2), 2)
	if duoRes[0].RewardGold != 350 || duoRes[0].RewardTickets != 1 {
		t.Fatalf("unexpected 2-player Rank 1 payout: %+v", duoRes[0])
	}
	if duoRes[1].RewardGold != 150 || duoRes[1].RewardTickets != 0 {
		t.Fatalf("unexpected 2-player Rank 2 payout: %+v", duoRes[1])
	}

	// 5-player Standard Tier: Rank 1 = 700 Gold / 2 Tickets, Rank 2 = 350 Gold / 1 Ticket, Rank 3 = 200 Gold / 0 Tickets.
	stdTier := tournament.ResolvePrizeTier(5)
	if stdTier.Tier != tournament.TierStandard {
		t.Fatalf("expected standard tier for 5 players, got %+v", stdTier)
	}
	stdRes := tournament.ComputeResultsAndPrizesForEntrants("t_std", makeEntries(5), 5)
	if stdRes[0].RewardGold != 700 || stdRes[0].RewardTickets != 2 ||
		stdRes[1].RewardGold != 350 || stdRes[1].RewardTickets != 1 ||
		stdRes[2].RewardGold != 200 || stdRes[2].RewardTickets != 0 ||
		stdRes[3].RewardGold != 60 || stdRes[3].RewardTickets != 0 {
		t.Fatalf("unexpected 5-player standard payout: %+v", stdRes)
	}

	// 12-player Championship Full Pool: Rank 1 = 1200 Gold / 3 Tickets, Rank 2 = 650 / 2, Rank 3 = 350 / 1.
	champTier := tournament.ResolvePrizeTier(12)
	if champTier.Tier != tournament.TierChampionship {
		t.Fatalf("expected championship tier for 12 players, got %+v", champTier)
	}
	champRes := tournament.ComputeResultsAndPrizesForEntrants("t_champ", makeEntries(12), 12)
	if champRes[0].RewardGold != 1200 || champRes[0].RewardTickets != 3 ||
		champRes[1].RewardGold != 650 || champRes[1].RewardTickets != 2 ||
		champRes[2].RewardGold != 350 || champRes[2].RewardTickets != 1 ||
		champRes[3].RewardGold != 75 || champRes[3].RewardTickets != 0 {
		t.Fatalf("unexpected 12-player championship payout: %+v", champRes)
	}

	// Global Anti-Farming Invariant: total tickets minted MUST ALWAYS be strictly less than total entry tickets burned!
	for _, n := range []int{1, 2, 3, 4, 5, 9, 10, 12, 25, 50} {
		res := tournament.ComputeResultsAndPrizesForEntrants("t_inv", makeEntries(n), n)
		totalTickets := 0
		for _, r := range res {
			totalTickets += r.RewardTickets
		}
		if totalTickets >= n {
			t.Fatalf("anti-farming invariant broken for %d participants: awarded %d tickets >= %d entry tickets", n, totalTickets, n)
		}
	}
}
