package friends

import (
	"context"
	"errors"
	"strings"

	"galatama/backend/internal/database"
)

type RelationStatus string

const (
	StatusPending  RelationStatus = "pending"
	StatusAccepted RelationStatus = "accepted"
	StatusBlocked  RelationStatus = "blocked"
)

var (
	ErrBlockedRelation  = errors.New("cannot interact with blocked player")
	ErrInvalidTarget    = errors.New("invalid friend target player id")
	ErrNoPendingRequest = errors.New("no pending friend request from this player")
)

type FriendEntry struct {
	FriendUserID  string `json:"friend_user_id"`
	DisplayName   string `json:"display_name"`
	Status        string `json:"status"`
	InitiatedBy   string `json:"initiated_by"`
	Online        bool   `json:"online"`
	CurrentRoomID string `json:"current_room_id,omitempty"`
}

type Service struct {
	store database.Store
}

func NewService(store database.Store) *Service {
	return &Service{store: store}
}

func (s *Service) SendRequest(ctx context.Context, userID, targetID string) error {
	targetID = strings.TrimSpace(targetID)
	if targetID == "" || userID == targetID {
		return ErrInvalidTarget
	}
	blocked, err := s.store.IsBlockedBetween(ctx, userID, targetID)
	if err != nil {
		return err
	}
	if blocked {
		return ErrBlockedRelation
	}
	return s.store.UpsertFriendRelation(ctx, userID, targetID, string(StatusPending), userID)
}

func (s *Service) AcceptRequest(ctx context.Context, userID, requesterID string) error {
	requesterID = strings.TrimSpace(requesterID)
	if requesterID == "" || userID == requesterID {
		return ErrInvalidTarget
	}
	blocked, err := s.store.IsBlockedBetween(ctx, userID, requesterID)
	if err != nil {
		return err
	}
	if blocked {
		return ErrBlockedRelation
	}
	rels, err := s.store.ListFriendRelations(ctx, userID)
	if err != nil {
		return err
	}
	hasPending := false
	for _, r := range rels {
		if r.FriendUserID == requesterID && r.Status == string(StatusPending) && r.InitiatedBy == requesterID {
			hasPending = true
			break
		}
	}
	if !hasPending {
		return ErrNoPendingRequest
	}
	return s.store.UpsertFriendRelation(ctx, userID, requesterID, string(StatusAccepted), requesterID)
}

func (s *Service) BlockPlayer(ctx context.Context, userID, targetID string) error {
	targetID = strings.TrimSpace(targetID)
	if targetID == "" || userID == targetID {
		return ErrInvalidTarget
	}
	return s.store.UpsertFriendRelation(ctx, userID, targetID, string(StatusBlocked), userID)
}

func (s *Service) ListWithPresence(
	ctx context.Context,
	userID string,
	isOnline func(string) bool,
	activeRoom func(string) string,
) ([]FriendEntry, error) {
	rels, err := s.store.ListFriendRelations(ctx, userID)
	if err != nil {
		return nil, err
	}
	out := make([]FriendEntry, 0, len(rels))
	for _, r := range rels {
		online := false
		rmID := ""
		if r.Status == string(StatusAccepted) {
			if isOnline != nil {
				online = isOnline(r.FriendUserID)
			}
			if activeRoom != nil {
				rmID = activeRoom(r.FriendUserID)
			}
		}
		out = append(out, FriendEntry{
			FriendUserID:  r.FriendUserID,
			DisplayName:   r.DisplayName,
			Status:        r.Status,
			InitiatedBy:   r.InitiatedBy,
			Online:        online,
			CurrentRoomID: rmID,
		})
	}
	return out, nil
}
