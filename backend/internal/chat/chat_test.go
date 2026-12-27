package chat

import (
	"context"
	"strings"
	"testing"

	"galatama/backend/internal/database"
	"galatama/backend/internal/security"
)

func TestValidateMessageAndReportModeration(t *testing.T) {
	if _, err := ValidateMessage("   \t\n  "); err != ErrEmptyMessage {
		t.Fatalf("expected ErrEmptyMessage, got %v", err)
	}
	if _, err := ValidateMessage(strings.Repeat("a", MaxChatRunes+5)); err != ErrMessageTooLong {
		t.Fatalf("expected ErrMessageTooLong, got %v", err)
	}
	clean, err := ValidateMessage("Mantap!\x07 Jangan pakai cheat atau slotgacor ya")
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if strings.Contains(strings.ToLower(clean), "cheat") || strings.Contains(strings.ToLower(clean), "slotgacor") {
		t.Fatalf("prohibited spam words were not masked: %q", clean)
	}
	if strings.ContainsRune(clean, '\x07') {
		t.Fatalf("control character was not stripped")
	}

	store := database.NewMemoryStore()
	aud := security.NewAuditor(nil, 100)
	ctx := context.Background()
	u1, _, _, _ := store.CreateGuestUser(ctx, "usr_rep1", "d1", "h1", "Reporter", "r1")
	u2, _, _, _ := store.CreateGuestUser(ctx, "usr_rep2", "d2", "h2", "Spammer", "r2")

	if err := ReportPlayerMessage(ctx, store, aud, u1.ID, u1.ID, "rm_1", "hi", "spam"); err != ErrInvalidReport {
		t.Fatalf("self-report should fail with ErrInvalidReport, got %v", err)
	}
	if err := ReportPlayerMessage(ctx, store, aud, u1.ID, u2.ID, "rm_1", "spam text", "harassment"); err != nil {
		t.Fatalf("valid report failed: %v", err)
	}
}
