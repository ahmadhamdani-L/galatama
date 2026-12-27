package clan

import (
	"context"
	"testing"

	"galatama/backend/internal/database"
)

func TestClanCreateJoinLeave(t *testing.T) {
	ctx := context.Background()
	store := database.NewMemoryStore()
	svc := NewService(store)

	u1, _, _, _ := store.CreateGuestUser(ctx, "usr_c1", "dc1", "hc1", "KetuaKlub", "rc1")
	u2, _, _, _ := store.CreateGuestUser(ctx, "usr_c2", "dc2", "hc2", "AnggotaKlub", "rc2")

	cl, err := svc.Create(ctx, u1.ID, "JKT", "Galatama Jakarta Club", "Komunitas mancing sportif")
	if err != nil || cl.Tag != "JKT" {
		t.Fatalf("create clan failed: err=%v cl=%+v", err, cl)
	}
	if _, err := svc.Join(ctx, u2.ID, cl.ID); err != nil {
		t.Fatalf("join clan failed: %v", err)
	}
	gotCl, role, err := svc.GetPlayerClan(ctx, u2.ID)
	if err != nil || gotCl == nil || gotCl.ID != cl.ID || role == "" {
		t.Fatalf("get player clan failed: err=%v cl=%+v role=%q", err, gotCl, role)
	}
	all, err := svc.List(ctx)
	if err != nil || len(all) == 0 {
		t.Fatalf("list clans failed: err=%v len=%d", err, len(all))
	}
	if err := svc.Leave(ctx, u2.ID); err != nil {
		t.Fatalf("leave clan failed: %v", err)
	}
}
