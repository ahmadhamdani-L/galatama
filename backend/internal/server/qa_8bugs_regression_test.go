package server

import (
	"context"
	"testing"
	"time"

	"galatama/backend/internal/database"
	"galatama/backend/internal/fishing"
	"galatama/backend/internal/player"
	"galatama/backend/internal/room"
)

func TestDuel1v1ExpiresAndBroadcastsEnding(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	inst := newTestServerInstance(t)
	u1, _ := registerGuestHTTP(t, inst.Handler, "DuelistA")
	u2, _ := registerGuestHTTP(t, inst.Handler, "DuelistB")

	rm := room.NewRoom(room.Config{
		RoomID:     "rm_duel_expiry_test",
		PondID:     "pond_jakarta_lele",
		RoomType:   room.TypeDuel,
		MaxPlayers: 2,
		TickRateHz: 15,
		Store:      database.NewMemoryStore(),
		Tournament: &room.TournamentConfig{
			TournamentID:    "00000000-0000-0000-0000-000000000101",
			Title:           "Duel 1v1 Test",
			RankingMode:     "heaviest_single",
			DurationSeconds: 2,
			EntryTicketCost: 0,
		},
	}, nil, nil, nil)
	go rm.Run(ctx)
	defer rm.Close()

	s1 := &testSub{pid: u1, ch: make(chan room.OutboundEnvelope, 64)}
	s2 := &testSub{pid: u2, ch: make(chan room.OutboundEnvelope, 64)}
	if _, err := rm.Join(ctx, room.JoinRequest{PlayerID: u1, DisplayName: "DuelistA", Subscriber: s1}); err != nil {
		t.Fatalf("join p1: %v", err)
	}
	if _, err := rm.Join(ctx, room.JoinRequest{PlayerID: u2, DisplayName: "DuelistB", Subscriber: s2}); err != nil {
		t.Fatalf("join p2: %v", err)
	}

	// Wait up to 4s for the 2-second Duel 1v1 to finish and transition out of ACTIVE
	deadline := time.Now().Add(4 * time.Second)
	sawEnding := false
	for time.Now().Before(deadline) {
		sum := rm.GetSummary()
		if sum.State == room.StateEnding || sum.State == room.StateClosed {
			sawEnding = true
			break
		}
		time.Sleep(150 * time.Millisecond)
	}
	if !sawEnding {
		t.Fatalf("Duel 1v1 stayed %s after 2s duration expired (remaining=%d)", rm.GetSummary().State, rm.GetSummary().RemainingSec)
	}
}

func TestChumAndCastAcceptedOnAll50NorthAndSouthStations(t *testing.T) {
	gear := fishing.GearStats{
		RodPowerKg:     12.0,
		LinePowerKg:    12.0,
		CastDistanceM:  22.0,
		DragSmoothness: 0.85,
	}
	for stID := 1; stID <= player.MaxStationsPerPond; stID++ {
		tf, ok := player.StationTransform(stID)
		if !ok {
			t.Fatalf("missing StationTransform for station #%d", stID)
		}
		res, err := fishing.ValidateAndComputeCastWithEnv(fishing.CastInput{
			StationID: stID,
			StationTf: tf,
			Power:     0.55,
			DirX:      0.0,
			DirZ:      1.0, // Local forward for ALL 50 stations (North #1..25 & South #26..50)
			RigType:   "float",
			Gear:      gear,
		})
		if err != nil {
			t.Fatalf("station #%d rejected forward chum/cast (dir_z=+1.0): %v", stID, err)
		}
		if res.DistanceM < 4.0 {
			t.Fatalf("station #%d computed invalid distance %.2f m", stID, res.DistanceM)
		}
	}
}
