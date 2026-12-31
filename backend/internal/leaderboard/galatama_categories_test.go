package leaderboard

import (
	"testing"
	"time"
)

func TestGalatamaCategoriesAndHallOfFame(t *testing.T) {
	b := NewBoard(ModeHeaviestSingle)
	t0 := time.Now().UTC()

	// Wilayah A (North Bank Lapak 1..25)
	b.RecordCatchWithMeta("u1", "Budi", "av1", "lele_master", 7.450, 12, true, t0)
	b.RecordCatchWithMeta("u2", "Andi", "av1", "lele_master", 5.820, 21, false, t0.Add(time.Second))
	b.RecordCatchWithMeta("u2", "Andi", "av1", "lele_master", 4.100, 21, false, t0.Add(2*time.Second)) // Andi total = 9.920 kg > Budi 7.450 kg!

	// Wilayah B (South Bank Lapak 26..50)
	b.RecordCatchWithMeta("u3", "Panji", "av1", "lele_master", 6.910, 34, false, t0.Add(3*time.Second))
	b.RecordCatchWithMeta("u4", "Dimas", "av1", "lele_master", 4.500, 41, true, t0.Add(4*time.Second))

	cats := b.CategoriesSnapshot()
	if cats.IndukC1 == nil || cats.IndukC1.PlayerID != "u1" || cats.IndukC1.BestFishKg != 7.45 {
		t.Fatalf("expected Induk C1 = u1 (7.450 kg), got %+v", cats.IndukC1)
	}
	if cats.IndukC2 == nil || cats.IndukC2.PlayerID != "u3" || cats.IndukC2.BestFishKg != 6.91 {
		t.Fatalf("expected Induk C2 = u3 (6.910 kg), got %+v", cats.IndukC2)
	}
	if cats.IndukC3 == nil || cats.IndukC3.PlayerID != "u2" || cats.IndukC3.BestFishKg != 5.82 {
		t.Fatalf("expected Induk C3 = u2 (5.820 kg), got %+v", cats.IndukC3)
	}
	if cats.TotalWilayahA == nil || cats.TotalWilayahA.PlayerID != "u2" || cats.TotalWilayahA.TotalWeightKg != 9.92 {
		t.Fatalf("expected TotalWilayahA = u2 (9.920 kg), got %+v", cats.TotalWilayahA)
	}
	if cats.TotalWilayahB == nil || cats.TotalWilayahB.PlayerID != "u3" || cats.TotalWilayahB.TotalWeightKg != 6.91 {
		t.Fatalf("expected TotalWilayahB = u3 (6.910 kg), got %+v", cats.TotalWilayahB)
	}
	if len(cats.RibbonWinners) != 2 {
		t.Fatalf("expected 2 ribbon jackpot winners, got %d", len(cats.RibbonWinners))
	}

	hof := NewHallOfFame()
	if len(hof.ListRecords()) != 0 {
		t.Fatal("an empty pond must not have a record holder")
	}
	hof.RestoreRecord(PondRecordEntry{PondID: "pond_jakarta_lele", HolderName: "Ayu", WeightKg: 9.840, UpdatedUnix: 1234})
	broken, rec := hof.ObserveValidCatch("pond_jakarta_lele", "Budi", "Lele Galatama Sangkuriang", 6.200, 12)
	if broken || rec.HolderName != "Ayu" || rec.UpdatedUnix != 1234 {
		t.Fatalf("6.200 kg should not break historic 9.840 kg Jakarta record")
	}
	broken, rec = hof.ObserveValidCatch("pond_jakarta_lele", "Lelouch", "Lele Galatama Sangkuriang", 10.425, 23)
	if !broken || rec.HolderName != "Lelouch" || rec.WeightKg != 10.425 {
		t.Fatalf("expected 10.425 kg to set new Jakarta Hall of Fame record, got broken=%v rec=%+v", broken, rec)
	}
	if rows := hof.ListRecords(); len(rows) != 1 || rows[0].VenueName != "Kolam Utama Galatama Lele Jakarta" {
		t.Fatalf("expected only the recorded venue, got %+v", rows)
	}
	if ok, _ := hof.ObserveValidCatch("pond_subang", "Budi", "Ikan Mas", 2.4, 9); !ok {
		t.Fatal("first valid catch should set the record even at 2.4 kg")
	}
}
