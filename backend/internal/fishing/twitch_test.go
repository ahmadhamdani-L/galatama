package fishing

import (
	"testing"
	"time"
)

func TestEncounterApplyTwitch(t *testing.T) {
	now := time.Now()
	enc := &Encounter{
		ResultState: "active",
		FightPhase:  PhaseNone,
		CastAt:      now,
		BiteAt:      now.Add(5 * time.Second),
	}

	ok, saved := enc.ApplyTwitch(now.Add(1 * time.Second))
	if !ok || saved != 700*time.Millisecond {
		t.Fatalf("first twitch expected ok=true saved=700ms, got ok=%v saved=%v", ok, saved)
	}

	// Cooldown blocks immediate second twitch
	if ok2, _ := enc.ApplyTwitch(now.Add(2 * time.Second)); ok2 {
		t.Fatalf("expected cooldown to reject rapid second twitch")
	}

	// Second and third twitches succeed after 2.6s cooldown
	if ok2, _ := enc.ApplyTwitch(now.Add(4 * time.Second)); !ok2 {
		t.Fatalf("expected second twitch after cooldown to succeed")
	}
	if ok3, _ := enc.ApplyTwitch(now.Add(7 * time.Second)); !ok3 {
		t.Fatalf("expected third twitch after cooldown to succeed")
	}

	// Fourth twitch capped at 3 per cast
	if ok4, _ := enc.ApplyTwitch(now.Add(10 * time.Second)); ok4 {
		t.Fatalf("expected 4th twitch to be capped at 3 per cast")
	}
}
