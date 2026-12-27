package friends

import (
	"context"
	"testing"

	"galatama/backend/internal/database"
)

func TestFriendsLifecycle(t *testing.T) {
	ctx := context.Background()
	store := database.NewMemoryStore()
	svc := NewService(store)

	u1, _, _, _ := store.CreateGuestUser(ctx, "usr_f1", "df1", "hf1", "AnglerA", "rf1")
	u2, _, _, _ := store.CreateGuestUser(ctx, "usr_f2", "df2", "hf2", "AnglerB", "rf2")

	if err := svc.SendRequest(ctx, u1.ID, u1.ID); err == nil {
		t.Fatalf("self friend request should fail")
	}
	if err := svc.SendRequest(ctx, u1.ID, u2.ID); err != nil {
		t.Fatalf("send request failed: %v", err)
	}
	if err := svc.AcceptRequest(ctx, u2.ID, u1.ID); err != nil {
		t.Fatalf("accept request failed: %v", err)
	}
	list, err := svc.ListWithPresence(
		ctx,
		u1.ID,
		func(uid string) bool { return uid == u2.ID },
		func(uid string) string { return "rm_pub_1" },
	)
	if err != nil || len(list) != 1 || !list[0].Online || list[0].CurrentRoomID != "rm_pub_1" {
		t.Fatalf("unexpected friends presence list: err=%v list=%+v", err, list)
	}
	if err := svc.BlockPlayer(ctx, u1.ID, u2.ID); err != nil {
		t.Fatalf("block player failed: %v", err)
	}
}
