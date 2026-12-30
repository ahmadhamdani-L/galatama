package database

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"
)

// PostgresStore implements Store against managed PostgreSQL / Supabase PostgreSQL with connection pooling and ACID transactions.
type PostgresStore struct {
	pool *pgxpool.Pool
}

func NewPostgresStore(ctx context.Context, databaseURL string) (*PostgresStore, error) {
	cfg, err := pgxpool.ParseConfig(databaseURL)
	if err != nil {
		return nil, fmt.Errorf("parse DATABASE_URL: %w", err)
	}
	cfg.MaxConns = 32
	cfg.MinConns = 4
	cfg.MaxConnLifetime = 30 * time.Minute
	cfg.MaxConnIdleTime = 5 * time.Minute
	cfg.HealthCheckPeriod = 30 * time.Second

	pool, err := pgxpool.NewWithConfig(ctx, cfg)
	if err != nil {
		return nil, fmt.Errorf("connect postgres pool: %w", err)
	}
	pingCtx, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	if err := pool.Ping(pingCtx); err != nil {
		pool.Close()
		return nil, fmt.Errorf("ping postgres: %w", err)
	}
	return &PostgresStore{pool: pool}, nil
}

func (s *PostgresStore) Mode() string { return "postgres" }

func (s *PostgresStore) Ping(ctx context.Context) error {
	return s.pool.Ping(ctx)
}

func (s *PostgresStore) Close() error {
	s.pool.Close()
	return nil
}

func (s *PostgresStore) CreateGuestUser(ctx context.Context, userID, deviceID, secretHash, displayName, refreshHash string) (*User, *PlayerProfile, *Currencies, error) {
	tx, err := s.pool.BeginTx(ctx, pgx.TxOptions{})
	if err != nil {
		return nil, nil, nil, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	var u User
	err = tx.QueryRow(ctx, `
		INSERT INTO users (id, auth_provider, guest_device_id, guest_secret_hash, refresh_token_hash)
		VALUES ($1, 'guest', $2, $3, $4)
		RETURNING id, auth_provider, COALESCE(guest_device_id,''), COALESCE(guest_secret_hash,''), COALESCE(google_sub,''), COALESCE(email,''), COALESCE(refresh_token_hash,''), is_suspended, COALESCE(suspension_reason,''), last_login_at, created_at, updated_at
	`, userID, deviceID, secretHash, refreshHash).Scan(
		&u.ID, &u.AuthProvider, &u.GuestDeviceID, &u.GuestSecretHash, &u.GoogleSub, &u.Email,
		&u.RefreshTokenHash, &u.IsSuspended, &u.SuspensionReason, &u.LastLoginAt, &u.CreatedAt, &u.UpdatedAt,
	)
	if err != nil {
		return nil, nil, nil, mapPgError(err)
	}

	p, c, err := s.insertStarterProfileAndCurrencies(ctx, tx, userID, displayName)
	if err != nil {
		return nil, nil, nil, err
	}

	if err := tx.Commit(ctx); err != nil {
		return nil, nil, nil, err
	}
	return &u, p, c, nil
}

func (s *PostgresStore) insertStarterProfileAndCurrencies(ctx context.Context, tx pgx.Tx, userID, displayName string) (*PlayerProfile, *Currencies, error) {
	var p PlayerProfile
	err := tx.QueryRow(ctx, `
		INSERT INTO player_profiles (user_id, display_name)
		VALUES ($1, $2)
		RETURNING user_id, display_name, avatar_id, character_skin, hat_cosmetic, COALESCE(starlight_cosmetic,'starlight_green'),
		          COALESCE(gender,'male'), COALESCE(hairstyle,'short'), COALESCE(hair_color,'jet_black'), COALESCE(skin_tone,'sawo_matang'), COALESCE(wear_cap, TRUE),
		          level, xp, vip_tier, vip_expires_at, total_catches, heaviest_catch_kg::float8, tournaments_won, equipped_rod_id, equipped_reel_id, equipped_line_id, equipped_hook_id, COALESCE(equipped_bait_id,'bait_pelet_standar'), created_at, updated_at
	`, userID, displayName).Scan(
		&p.UserID, &p.DisplayName, &p.AvatarID, &p.CharacterSkin, &p.HatCosmetic, &p.StarlightCosmetic,
		&p.Gender, &p.Hairstyle, &p.HairColor, &p.SkinTone, &p.WearCap,
		&p.Level, &p.XP, &p.VIPTier, &p.VIPExpiresAt,
		&p.TotalCatches, &p.HeaviestCatchKg, &p.TournamentsWon, &p.EquippedRodID, &p.EquippedReelID, &p.EquippedLineID, &p.EquippedHookID, &p.EquippedBaitID, &p.CreatedAt, &p.UpdatedAt,
	)
	if err != nil {
		return nil, nil, mapPgError(err)
	}

	var c Currencies
	err = tx.QueryRow(ctx, `
		INSERT INTO currencies (user_id, gold_balance, diamond_balance, ticket_balance)
		VALUES ($1, 500, 0, 3)
		RETURNING user_id, gold_balance, diamond_balance, ticket_balance, version, updated_at
	`, userID).Scan(&c.UserID, &c.GoldBalance, &c.DiamondBalance, &c.TicketBalance, &c.Version, &c.UpdatedAt)
	if err != nil {
		return nil, nil, mapPgError(err)
	}

	_, err = tx.Exec(ctx, `
		INSERT INTO equipment_ownership (user_id, equipment_id, acquired_source)
		VALUES
			($1, 'rod_bamboo_starter', 'starter'),
			($1, 'reel_spin_1000', 'starter'),
			($1, 'line_mono_6lb', 'starter'),
			($1, 'hook_carbon_s6', 'starter'),
			($1, 'skin_angler_jacket_blue', 'starter'),
			($1, 'hat_cap_galatama', 'starter')
		ON CONFLICT DO NOTHING
	`, userID)
	if err != nil {
		return nil, nil, mapPgError(err)
	}

	_, err = tx.Exec(ctx, `
		INSERT INTO player_inventory (user_id, item_type, item_id, quantity, metadata)
		VALUES
			($1, 'prepared_bait', 'bait_pelet_standar', 25, '{"ikan_mas":1.05,"lele_master":1.08}'::jsonb),
			($1, 'bait_ingredient', 'ing_pelet_halus', 4, '{}'::jsonb),
			($1, 'bait_ingredient', 'ing_tepung_pengikat', 4, '{}'::jsonb),
			($1, 'bait_ingredient', 'ing_essen_lele', 4, '{}'::jsonb),
			($1, 'bait_ingredient', 'ing_jagung_manis', 4, '{}'::jsonb),
			($1, 'bait_ingredient', 'ing_vanili_wangi', 4, '{}'::jsonb),
			($1, 'bait_ingredient', 'ing_cacing_kalung', 2, '{}'::jsonb),
			($1, 'bait_ingredient', 'ing_tuna_deho', 2, '{}'::jsonb),
			($1, 'bait_ingredient', 'ing_kacang_mede', 2, '{}'::jsonb),
			($1, 'bait_ingredient', 'ing_roti_santan', 2, '{}'::jsonb)
		ON CONFLICT DO NOTHING
	`, userID)
	if err != nil {
		return nil, nil, mapPgError(err)
	}

	return &p, &c, nil
}

func (s *PostgresStore) GetUserByID(ctx context.Context, userID string) (*User, error) {
	return s.scanUser(ctx, `
		SELECT id, auth_provider, COALESCE(guest_device_id,''), COALESCE(guest_secret_hash,''), COALESCE(google_sub,''), COALESCE(email,''), COALESCE(refresh_token_hash,''), is_suspended, COALESCE(suspension_reason,''), last_login_at, created_at, updated_at
		FROM users WHERE id = $1
	`, userID)
}

func (s *PostgresStore) GetUserByGuestDevice(ctx context.Context, deviceID string) (*User, error) {
	return s.scanUser(ctx, `
		SELECT id, auth_provider, COALESCE(guest_device_id,''), COALESCE(guest_secret_hash,''), COALESCE(google_sub,''), COALESCE(email,''), COALESCE(refresh_token_hash,''), is_suspended, COALESCE(suspension_reason,''), last_login_at, created_at, updated_at
		FROM users WHERE guest_device_id = $1
	`, deviceID)
}

func (s *PostgresStore) GetUserByGoogleSub(ctx context.Context, googleSub string) (*User, error) {
	return s.scanUser(ctx, `
		SELECT id, auth_provider, COALESCE(guest_device_id,''), COALESCE(guest_secret_hash,''), COALESCE(google_sub,''), COALESCE(email,''), COALESCE(refresh_token_hash,''), is_suspended, COALESCE(suspension_reason,''), last_login_at, created_at, updated_at
		FROM users WHERE google_sub = $1
	`, googleSub)
}

func (s *PostgresStore) scanUser(ctx context.Context, query string, arg any) (*User, error) {
	var u User
	err := s.pool.QueryRow(ctx, query, arg).Scan(
		&u.ID, &u.AuthProvider, &u.GuestDeviceID, &u.GuestSecretHash, &u.GoogleSub, &u.Email,
		&u.RefreshTokenHash, &u.IsSuspended, &u.SuspensionReason, &u.LastLoginAt, &u.CreatedAt, &u.UpdatedAt,
	)
	if err != nil {
		return nil, mapPgError(err)
	}
	return &u, nil
}

func (s *PostgresStore) CreateOrLoginGoogleUser(ctx context.Context, newUserID, googleSub, email, displayName, refreshHash string) (*User, *PlayerProfile, *Currencies, error) {
	existing, err := s.GetUserByGoogleSub(ctx, googleSub)
	if err == nil {
		if existing.IsSuspended {
			return nil, nil, nil, ErrSuspended
		}
		if err := s.UpdateRefreshToken(ctx, existing.ID, refreshHash); err != nil {
			return nil, nil, nil, err
		}
		p, c, err := s.GetProfileAndCurrencies(ctx, existing.ID)
		if err != nil {
			return nil, nil, nil, err
		}
		existing.RefreshTokenHash = refreshHash
		return existing, p, c, nil
	}
	if !errors.Is(err, ErrNotFound) {
		return nil, nil, nil, err
	}

	tx, err := s.pool.BeginTx(ctx, pgx.TxOptions{})
	if err != nil {
		return nil, nil, nil, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	var emailParam any
	if email != "" {
		emailParam = email
	}
	var u User
	err = tx.QueryRow(ctx, `
		INSERT INTO users (id, auth_provider, google_sub, email, refresh_token_hash)
		VALUES ($1, 'google', $2, $3, $4)
		RETURNING id, auth_provider, COALESCE(guest_device_id,''), COALESCE(guest_secret_hash,''), COALESCE(google_sub,''), COALESCE(email,''), COALESCE(refresh_token_hash,''), is_suspended, COALESCE(suspension_reason,''), last_login_at, created_at, updated_at
	`, newUserID, googleSub, emailParam, refreshHash).Scan(
		&u.ID, &u.AuthProvider, &u.GuestDeviceID, &u.GuestSecretHash, &u.GoogleSub, &u.Email,
		&u.RefreshTokenHash, &u.IsSuspended, &u.SuspensionReason, &u.LastLoginAt, &u.CreatedAt, &u.UpdatedAt,
	)
	if err != nil {
		return nil, nil, nil, mapPgError(err)
	}

	p, c, err := s.insertStarterProfileAndCurrencies(ctx, tx, newUserID, displayName)
	if err != nil {
		return nil, nil, nil, err
	}
	if err := tx.Commit(ctx); err != nil {
		return nil, nil, nil, err
	}
	return &u, p, c, nil
}

func (s *PostgresStore) LinkGuestToGoogle(ctx context.Context, userID, googleSub, email string) (*User, error) {
	u, err := s.GetUserByID(ctx, userID)
	if err != nil {
		return nil, err
	}
	if u.GoogleSub != "" {
		if u.GoogleSub == googleSub {
			return u, nil
		}
		return nil, ErrAlreadyLinked
	}

	var emailParam any
	if email != "" {
		emailParam = email
	}
	var updated User
	err = s.pool.QueryRow(ctx, `
		UPDATE users
		SET google_sub = $2, email = COALESCE($3, email), auth_provider = 'linked_google', updated_at = NOW()
		WHERE id = $1
		RETURNING id, auth_provider, COALESCE(guest_device_id,''), COALESCE(guest_secret_hash,''), COALESCE(google_sub,''), COALESCE(email,''), COALESCE(refresh_token_hash,''), is_suspended, COALESCE(suspension_reason,''), last_login_at, created_at, updated_at
	`, userID, googleSub, emailParam).Scan(
		&updated.ID, &updated.AuthProvider, &updated.GuestDeviceID, &updated.GuestSecretHash, &updated.GoogleSub, &updated.Email,
		&updated.RefreshTokenHash, &updated.IsSuspended, &updated.SuspensionReason, &updated.LastLoginAt, &updated.CreatedAt, &updated.UpdatedAt,
	)
	if err != nil {
		return nil, mapPgError(err)
	}
	return &updated, nil
}

func (s *PostgresStore) UpdateRefreshToken(ctx context.Context, userID, refreshHash string) error {
	tag, err := s.pool.Exec(ctx, `
		UPDATE users SET refresh_token_hash = $2, last_login_at = NOW(), updated_at = NOW() WHERE id = $1
	`, userID, refreshHash)
	if err != nil {
		return mapPgError(err)
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return nil
}

func (s *PostgresStore) GetProfileAndCurrencies(ctx context.Context, userID string) (*PlayerProfile, *Currencies, error) {
	var p PlayerProfile
	err := s.purchaseDB(ctx).QueryRow(ctx, `
		SELECT pp.user_id::text, pp.display_name, pp.avatar_id, pp.character_skin, pp.hat_cosmetic, COALESCE(pp.starlight_cosmetic,'starlight_green'),
		       COALESCE(pp.gender,'male'), COALESCE(pp.hairstyle,'short'), COALESCE(pp.hair_color,'jet_black'), COALESCE(pp.skin_tone,'sawo_matang'), COALESCE(pp.wear_cap, TRUE),
		       pp.level, pp.xp, pp.vip_tier, pp.vip_expires_at,
		       pp.total_catches, pp.heaviest_catch_kg::float8, pp.tournaments_won, pp.equipped_rod_id, pp.equipped_reel_id, pp.equipped_line_id, pp.equipped_hook_id,
		       COALESCE(pp.equipped_bait_id,'bait_pelet_standar'), COALESCE(cl.tag,''), pp.created_at, pp.updated_at
		FROM player_profiles pp
		LEFT JOIN clan_members cm ON cm.user_id = pp.user_id
		LEFT JOIN clans cl ON cl.id = cm.clan_id
		WHERE pp.user_id = $1
	`, userID).Scan(
		&p.UserID, &p.DisplayName, &p.AvatarID, &p.CharacterSkin, &p.HatCosmetic, &p.StarlightCosmetic,
		&p.Gender, &p.Hairstyle, &p.HairColor, &p.SkinTone, &p.WearCap,
		&p.Level, &p.XP, &p.VIPTier, &p.VIPExpiresAt,
		&p.TotalCatches, &p.HeaviestCatchKg, &p.TournamentsWon, &p.EquippedRodID, &p.EquippedReelID, &p.EquippedLineID, &p.EquippedHookID,
		&p.EquippedBaitID, &p.ClanTag, &p.CreatedAt, &p.UpdatedAt,
	)
	if err != nil {
		return nil, nil, mapPgError(err)
	}

	var c Currencies
	err = s.purchaseDB(ctx).QueryRow(ctx, `
		SELECT user_id, gold_balance, diamond_balance, ticket_balance, version, updated_at
		FROM currencies WHERE user_id = $1
	`, userID).Scan(&c.UserID, &c.GoldBalance, &c.DiamondBalance, &c.TicketBalance, &c.Version, &c.UpdatedAt)
	if err != nil {
		return nil, nil, mapPgError(err)
	}
	return &p, &c, nil
}

func (s *PostgresStore) DeleteUserAccount(ctx context.Context, userID string) error {
	tx, err := s.pool.BeginTx(ctx, pgx.TxOptions{})
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	// 1. Leave any clan cleanly; transfer leadership or delete empty clan before removing user (clans.leader_user_id is ON DELETE RESTRICT).
	var clanID string
	errClan := tx.QueryRow(ctx, `DELETE FROM clan_members WHERE user_id = $1 RETURNING clan_id::text`, userID).Scan(&clanID)
	if errClan == nil && clanID != "" {
		var nextLeader string
		errNext := tx.QueryRow(ctx, `
			SELECT user_id::text FROM clan_members WHERE clan_id = $1 ORDER BY joined_at ASC LIMIT 1
		`, clanID).Scan(&nextLeader)
		if errNext == nil && nextLeader != "" {
			_, _ = tx.Exec(ctx, `UPDATE clans SET leader_user_id = $2, member_count = (SELECT COUNT(*) FROM clan_members WHERE clan_id = $1) WHERE id = $1`, clanID, nextLeader)
			_, _ = tx.Exec(ctx, `UPDATE clan_members SET role = 'leader' WHERE clan_id = $1 AND user_id = $2`, clanID, nextLeader)
		} else {
			_, _ = tx.Exec(ctx, `DELETE FROM clans WHERE id = $1`, clanID)
		}
	}
	// Clean any orphaned clan where userID is still leader
	_, _ = tx.Exec(ctx, `DELETE FROM clans WHERE leader_user_id = $1`, userID)

	// 2. Delete RESTRICT-constrained child rows (catch_records, purchases, currency_transactions) before users cascade.
	if _, err := tx.Exec(ctx, `DELETE FROM catch_records WHERE user_id = $1`, userID); err != nil {
		return mapPgError(err)
	}
	if _, err := tx.Exec(ctx, `DELETE FROM purchases WHERE user_id = $1`, userID); err != nil {
		return mapPgError(err)
	}
	if _, err := tx.Exec(ctx, `DELETE FROM currency_transactions WHERE user_id = $1`, userID); err != nil {
		return mapPgError(err)
	}

	// 3. Delete root user row; remaining dependent tables cascade cleanly.
	tag, err := tx.Exec(ctx, `DELETE FROM users WHERE id = $1`, userID)
	if err != nil {
		return mapPgError(err)
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return tx.Commit(ctx)
}

func (s *PostgresStore) ApplyCurrencyMutation(ctx context.Context, mut CurrencyMutation) (*CurrencyTransaction, *Currencies, error) {
	if mut.Delta == 0 {
		return nil, nil, ErrInvalidAmount
	}

	tx, err := s.purchaseDB(ctx).Begin(ctx)
	if err != nil {
		return nil, nil, err
	}
	defer func() { _ = tx.Rollback(ctx) }()

	// 1. Check idempotency key inside transaction
	var existing CurrencyTransaction
	err = tx.QueryRow(ctx, `
		SELECT id::text, user_id::text, idempotency_key, currency_type, delta, balance_after, reason, COALESCE(reference_type,''), COALESCE(reference_id,''), created_at
		FROM currency_transactions WHERE idempotency_key = $1
	`, mut.IdempotencyKey).Scan(
		&existing.ID, &existing.UserID, &existing.IdempotencyKey, &existing.Currency,
		&existing.Delta, &existing.BalanceAfter, &existing.Reason, &existing.ReferenceType, &existing.ReferenceID, &existing.CreatedAt,
	)
	if err == nil {
		var c Currencies
		err = tx.QueryRow(ctx, `
			SELECT user_id::text, gold_balance, diamond_balance, ticket_balance, version, updated_at
			FROM currencies WHERE user_id = $1
		`, mut.UserID).Scan(&c.UserID, &c.GoldBalance, &c.DiamondBalance, &c.TicketBalance, &c.Version, &c.UpdatedAt)
		if err != nil {
			return nil, nil, mapPgError(err)
		}
		_ = tx.Commit(ctx)
		existing.IdempotentReplay = true
		return &existing, &c, nil
	}
	if !errors.Is(err, pgx.ErrNoRows) {
		return nil, nil, mapPgError(err)
	}

	// 2. Lock currency row FOR UPDATE
	var c Currencies
	err = tx.QueryRow(ctx, `
		SELECT user_id::text, gold_balance, diamond_balance, ticket_balance, version, updated_at
		FROM currencies WHERE user_id = $1 FOR UPDATE
	`, mut.UserID).Scan(&c.UserID, &c.GoldBalance, &c.DiamondBalance, &c.TicketBalance, &c.Version, &c.UpdatedAt)
	if err != nil {
		return nil, nil, mapPgError(err)
	}

	var balanceAfter int64
	switch mut.Currency {
	case CurrencyGold:
		if c.GoldBalance+mut.Delta < 0 {
			return nil, nil, ErrInsufficientFunds
		}
		c.GoldBalance += mut.Delta
		balanceAfter = c.GoldBalance
	case CurrencyDiamond:
		if c.DiamondBalance+mut.Delta < 0 {
			return nil, nil, ErrInsufficientFunds
		}
		c.DiamondBalance += mut.Delta
		balanceAfter = c.DiamondBalance
	case CurrencyTicket:
		next := int64(c.TicketBalance) + mut.Delta
		if next < 0 {
			return nil, nil, ErrInsufficientFunds
		}
		c.TicketBalance = int(next)
		balanceAfter = next
	default:
		return nil, nil, errors.New("unsupported currency")
	}

	err = tx.QueryRow(ctx, `
		UPDATE currencies
		SET gold_balance = $2, diamond_balance = $3, ticket_balance = $4, version = version + 1, updated_at = NOW()
		WHERE user_id = $1
		RETURNING version, updated_at
	`, mut.UserID, c.GoldBalance, c.DiamondBalance, c.TicketBalance).Scan(&c.Version, &c.UpdatedAt)
	if err != nil {
		return nil, nil, mapPgError(err)
	}

	var ledger CurrencyTransaction
	err = tx.QueryRow(ctx, `
		INSERT INTO currency_transactions (user_id, idempotency_key, currency_type, delta, balance_after, reason, reference_type, reference_id)
		VALUES ($1, $2, $3, $4, $5, $6, NULLIF($7,''), NULLIF($8,''))
		RETURNING id::text, user_id::text, idempotency_key, currency_type, delta, balance_after, reason, COALESCE(reference_type,''), COALESCE(reference_id,''), created_at
	`, mut.UserID, mut.IdempotencyKey, string(mut.Currency), mut.Delta, balanceAfter, mut.Reason, mut.ReferenceType, mut.ReferenceID).Scan(
		&ledger.ID, &ledger.UserID, &ledger.IdempotencyKey, &ledger.Currency,
		&ledger.Delta, &ledger.BalanceAfter, &ledger.Reason, &ledger.ReferenceType, &ledger.ReferenceID, &ledger.CreatedAt,
	)
	if err != nil {
		return nil, nil, mapPgError(err)
	}

	if err := tx.Commit(ctx); err != nil {
		return nil, nil, err
	}
	return &ledger, &c, nil
}

func (s *PostgresStore) RecordRoomStart(ctx context.Context, rec RoomHistoryRecord) error {
	var owner any
	if rec.OwnerUserID != "" {
		owner = rec.OwnerUserID
	}
	_, err := s.pool.Exec(ctx, `
		INSERT INTO room_history (room_id, pond_id, room_type, owner_user_id, max_players, peak_players, weather_condition, water_turbidity, started_at)
		VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)
		ON CONFLICT (room_id) DO NOTHING
	`, rec.RoomID, rec.PondID, rec.RoomType, owner, rec.MaxPlayers, rec.PeakPlayers, rec.WeatherCondition, rec.WaterTurbidity, rec.StartedAt)
	return err
}

func (s *PostgresStore) RecordRoomEnd(ctx context.Context, roomID string, peakPlayers int, endedAt time.Time) error {
	_, err := s.pool.Exec(ctx, `
		UPDATE room_history
		SET peak_players = GREATEST(peak_players, $2), ended_at = $3
		WHERE room_id = $1
	`, roomID, peakPlayers, endedAt)
	return err
}

func mapPgError(err error) error {
	if errors.Is(err, pgx.ErrNoRows) {
		return ErrNotFound
	}
	var pgErr *pgconn.PgError
	if errors.As(err, &pgErr) {
		if pgErr.Code == "23505" {
			return ErrConflict
		}
	}
	return err
}
