// Package migrations applies the same SQL for empty databases and existing volumes.
package migrations

import (
	"context"
	"embed"
	"fmt"
	"regexp"
	"strconv"
	"time"

	"github.com/jackc/pgx/v5"
)

//go:embed *.up.sql
var scripts embed.FS

// Older files have their own transaction when run directly with psql.
var outerTransaction = regexp.MustCompile(`(?m)^(BEGIN|COMMIT);[ \t]*\r?$`)

func Apply(parent context.Context, url string) error {
	ctx, cancel := context.WithTimeout(parent, 2*time.Minute)
	defer cancel()
	conn, err := pgx.Connect(ctx, url)
	if err != nil {
		return err
	}
	defer conn.Close(ctx)
	tx, err := conn.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)
	if _, err = tx.Exec(ctx, `SELECT pg_advisory_xact_lock(1024513);
 CREATE TABLE IF NOT EXISTS galatama_schema (
 version INTEGER PRIMARY KEY, applied_at TIMESTAMPTZ DEFAULT NOW() NOT NULL
 )`); err != nil {
		return err
	}
	var current int
	if err = tx.QueryRow(ctx, "SELECT COALESCE(MAX(version),0) FROM galatama_schema").Scan(&current); err != nil {
		return err
	}
	if current == 0 {
		// Before version tracking, postgres initdb ran scripts in name order.
		// Only adopt a known baseline. 11 and 12 use IF NOT EXISTS and are safe to
		// replay even if their columns and tables were installed manually.
		err = tx.QueryRow(ctx, `SELECT CASE
    WHEN to_regclass('public.users') IS NULL THEN 0
    WHEN EXISTS(SELECT 1 FROM pg_constraint WHERE conname='bait_recipes_user_id_bait_item_id_key'
         AND conrelid=to_regclass('public.bait_recipes')) THEN 9
    WHEN to_regclass('public.player_season_pass_claims') IS NOT NULL THEN 8
    WHEN to_regclass('public.player_ad_ticket_progress') IS NOT NULL THEN 7
    WHEN EXISTS(SELECT FROM information_schema.columns WHERE table_schema='public' AND table_name='player_profiles' AND column_name='starlight_cosmetic') THEN 6
    WHEN to_regclass('public.idx_bait_recipes_user_item') IS NOT NULL THEN 3
    WHEN to_regclass('public.chat_reports') IS NOT NULL THEN 2
    WHEN to_regclass('public.player_profiles') IS NOT NULL THEN 1
    ELSE -1 END`).Scan(&current)
		if err != nil {
			return err
		}
		if current < 0 {
			return fmt.Errorf("unrecognized database schema")
		}
		if _, err = tx.Exec(ctx, "INSERT INTO galatama_schema(version) SELECT generate_series(1,$1::integer)", current); err != nil {
			return err
		}
	}
	files, err := scripts.ReadDir(".")
	if err != nil {
		return err
	}
	if current > len(files) {
		return fmt.Errorf("schema %d is newer than this server", current)
	}
	for i, f := range files {
		version, err := strconv.Atoi(f.Name()[:6])
		if err != nil || version != i+1 {
			return fmt.Errorf("unexpected migration sequence at %s", f.Name())
		}
		if version <= current {
			continue
		}
		data, err := scripts.ReadFile(f.Name())
		if err != nil {
			return err
		}
		if _, err = tx.Exec(ctx, outerTransaction.ReplaceAllString(string(data), "")); err != nil {
			return fmt.Errorf("%s: %w", f.Name(), err)
		}
		if _, err = tx.Exec(ctx, "INSERT INTO galatama_schema(version) VALUES ($1)", version); err != nil {
			return err
		}
	}
	return tx.Commit(ctx)
}
