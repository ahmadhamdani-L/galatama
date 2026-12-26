package leaderboard

import (
	"testing"
	"time"
)

func TestLeaderboardRankingAndDeterministicTieBreak(t *testing.T) {
	t0 := time.Date(2026, 12, 25, 10, 0, 0, 0, time.UTC)

	b := NewBoard(ModeHeaviestSingle)
	// Player B catches 7.250 kg first; Player A catches 7.250 kg 10 seconds later -> Player B must rank #1
	b.RecordCatch("usr_B", "Budi", "av1", "ikan_mas", 7.250, t0)
	b.RecordCatch("usr_A", "Andi", "av1", "ikan_mas", 7.250, t0.Add(10*time.Second))
	b.RecordCatch("usr_C", "Candra", "av1", "patin", 9.120, t0.Add(20*time.Second))

	snap := b.Snapshot()
	if len(snap) != 3 {
		t.Fatalf("expected 3 entries, got %d", len(snap))
	}
	if snap[0].PlayerID != "usr_C" || snap[0].Rank != 1 {
		t.Fatalf("expected usr_C rank 1, got %+v", snap[0])
	}
	if snap[1].PlayerID != "usr_B" || snap[1].Rank != 2 {
		t.Fatalf("expected earlier tie-winner usr_B rank 2, got %+v", snap[1])
	}
	if snap[2].PlayerID != "usr_A" || snap[2].Rank != 3 {
		t.Fatalf("expected later tie-holder usr_A rank 3, got %+v", snap[2])
	}
}
