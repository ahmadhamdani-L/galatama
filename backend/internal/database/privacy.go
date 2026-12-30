package database

import (
	"context"
	"time"
)

type PrivacyRequest struct {
	ID        string    `json:"id"`
	Kind      string    `json:"kind"`
	Contact   string    `json:"contact"`
	PlayerRef string    `json:"player_ref"`
	Message   string    `json:"message"`
	CreatedAt time.Time `json:"created_at"`
}

// A request is a support ticket, never proof of ownership.
type PrivacyInbox interface {
	EnqueuePrivacy(context.Context, PrivacyRequest) error
	PrivacyQueue(context.Context) ([]PrivacyRequest, error)
	ResolvePrivacy(context.Context, string) error
}

func (s *PostgresStore) EnqueuePrivacy(ctx context.Context, p PrivacyRequest) error {
	_, err := s.pool.Exec(ctx, "INSERT INTO privacy_requests(kind,contact,player_ref,message) VALUES($1,$2,$3,$4)", p.Kind, p.Contact, p.PlayerRef, p.Message)
	return err
}
func (s *PostgresStore) PrivacyQueue(ctx context.Context) ([]PrivacyRequest, error) {
	rows, err := s.pool.Query(ctx, "SELECT id::text,kind,contact,player_ref,message,created_at FROM privacy_requests ORDER BY created_at LIMIT 100")
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	list := []PrivacyRequest{}
	for rows.Next() {
		var p PrivacyRequest
		if err := rows.Scan(&p.ID, &p.Kind, &p.Contact, &p.PlayerRef, &p.Message, &p.CreatedAt); err != nil {
			return nil, err
		}
		list = append(list, p)
	}
	return list, rows.Err()
}
func (s *PostgresStore) ResolvePrivacy(ctx context.Context, id string) error {
	tag, err := s.pool.Exec(ctx, "DELETE FROM privacy_requests WHERE id::text=$1", id)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return nil
}
