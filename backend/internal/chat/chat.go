package chat

import (
	"context"
	"errors"
	"strings"
	"unicode"
	"unicode/utf8"

	"galatama/backend/internal/database"
	"galatama/backend/internal/security"
)

const MaxChatRunes = 160

var (
	ErrEmptyMessage   = errors.New("chat message cannot be empty")
	ErrMessageTooLong = errors.New("chat message exceeds 160 characters")
	ErrInvalidReport  = errors.New("invalid report target or reason")
)

var maskedWords = []string{
	"cheat", "speedhack", "modapk", "judi", "slotgacor",
}

// ValidateMessage strips control characters, enforces rune length limits, and masks prohibited spam keywords.
func ValidateMessage(raw string) (string, error) {
	var b strings.Builder
	b.Grow(len(raw))
	for _, r := range raw {
		if unicode.IsControl(r) && r != ' ' {
			continue
		}
		b.WriteRune(r)
	}
	cleaned := strings.TrimSpace(b.String())
	if cleaned == "" {
		return "", ErrEmptyMessage
	}
	if utf8.RuneCountInString(cleaned) > MaxChatRunes {
		return "", ErrMessageTooLong
	}
	lower := strings.ToLower(cleaned)
	for _, w := range maskedWords {
		if idx := strings.Index(lower, w); idx >= 0 {
			cleaned = cleaned[:idx] + strings.Repeat("*", len(w)) + cleaned[idx+len(w):]
			lower = strings.ToLower(cleaned)
		}
	}
	return cleaned, nil
}

// ReportPlayerMessage persists a reviewable moderation report without auto-banning on a single unverified complaint.
func ReportPlayerMessage(
	ctx context.Context,
	store database.Store,
	auditor *security.Auditor,
	reporterID, reportedID, roomID, excerpt, reason string,
) error {
	reporterID = strings.TrimSpace(reporterID)
	reportedID = strings.TrimSpace(reportedID)
	reason = strings.TrimSpace(reason)
	if reporterID == "" || reportedID == "" || reporterID == reportedID || reason == "" {
		return ErrInvalidReport
	}
	if len(excerpt) > 190 {
		excerpt = excerpt[:190]
	}
	if auditor != nil {
		auditor.Record(reportedID, roomID, "player_chat_reported", "low", map[string]any{
			"reporter_id": reporterID,
			"reason":      reason,
			"excerpt":     excerpt,
		})
	}
	if store == nil {
		return nil
	}
	return store.RecordChatReport(ctx, database.ChatReportRecord{
		ReporterUserID: reporterID,
		ReportedUserID: reportedID,
		RoomID:         roomID,
		MessageExcerpt: excerpt,
		Reason:         reason,
	})
}
