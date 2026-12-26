package clan

import (
	"context"
	"errors"
	"regexp"
	"strings"

	"galatama/backend/internal/database"
)

type Role string

const (
	RoleLeader  Role = "leader"
	RoleOfficer Role = "officer"
	RoleMember  Role = "member"
)

var (
	ErrInvalidClanTag  = errors.New("clan tag must be 2-6 alphanumeric characters")
	ErrInvalidClanName = errors.New("clan name must be 3-36 characters")
	clanTagRe          = regexp.MustCompile(`^[A-Z0-9]{2,6}$`)
)

type Service struct {
	store database.Store
}

func NewService(store database.Store) *Service {
	return &Service{store: store}
}

func (s *Service) Create(ctx context.Context, leaderUserID, tag, name, description string) (*database.ClanRecord, error) {
	cleanTag := strings.ToUpper(strings.TrimSpace(tag))
	if !clanTagRe.MatchString(cleanTag) {
		return nil, ErrInvalidClanTag
	}
	cleanName := strings.TrimSpace(name)
	if len(cleanName) < 3 || len(cleanName) > 36 {
		return nil, ErrInvalidClanName
	}
	return s.store.CreateClan(ctx, database.ClanRecord{
		Tag:          cleanTag,
		Name:         cleanName,
		Description:  strings.TrimSpace(description),
		EmblemID:     "emblem_carp_gold",
		LeaderUserID: leaderUserID,
	})
}

func (s *Service) Join(ctx context.Context, userID, clanID string) (*database.ClanRecord, error) {
	return s.store.JoinClan(ctx, strings.TrimSpace(clanID), userID)
}

func (s *Service) Leave(ctx context.Context, userID string) error {
	return s.store.LeaveClan(ctx, userID)
}

func (s *Service) GetPlayerClan(ctx context.Context, userID string) (*database.ClanRecord, string, error) {
	return s.store.GetPlayerClan(ctx, userID)
}

func (s *Service) List(ctx context.Context) ([]database.ClanRecord, error) {
	return s.store.ListClans(ctx)
}
