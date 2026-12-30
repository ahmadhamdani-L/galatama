package migrations

import (
	"os"
	"regexp"
	"testing"

	"galatama/backend/internal/database"
	"github.com/jackc/pgx/v5"
)

func TestUpgradeWithPlayer(t *testing.T) {
	url := os.Getenv("TEST_UPGRADE_URL")
	if url == "" {
		t.Skip("dedicated empty local upgrade database required")
	}
	config, err := pgx.ParseConfig(url)
	if err != nil || config.Host != "127.0.0.1" || !regexp.MustCompile(`^gala_upgrade_qa(_[0-9]+)?$`).MatchString(config.Database) {
		t.Fatal("expected local disposable upgrade database")
	}
	ctx := t.Context()
	conn, err := pgx.Connect(ctx, url)
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close(ctx)
	files, err := scripts.ReadDir(".")
	if err != nil {
		t.Fatal(err)
	}
	for _, f := range files[:10] {
		data, err := scripts.ReadFile(f.Name())
		if err != nil {
			t.Fatal(err)
		}
		if _, err = conn.Exec(ctx, string(data)); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := conn.Exec(ctx, "INSERT INTO users(auth_provider,guest_device_id) VALUES('guest','upgrade-player')"); err != nil {
		t.Fatal(err)
	}
	var reportID string
	if err := conn.QueryRow(ctx, "INSERT INTO chat_reports(reporter_user_id,reported_user_id,message_excerpt,reason) SELECT id,id,'qa','test' FROM users WHERE guest_device_id='upgrade-player' RETURNING id").Scan(&reportID); err != nil {
		t.Fatal(err)
	}
	for i := 0; i < 2; i++ {
		if err = Apply(ctx, url); err != nil {
			t.Fatal(err)
		}
	}
	var n int
	err = conn.QueryRow(ctx, "SELECT COUNT(*) FROM users WHERE guest_device_id='upgrade-player' AND (SELECT max(version) FROM galatama_schema)=$1 AND to_regclass('public.privacy_requests') IS NOT NULL", len(files)).Scan(&n)
	if err != nil || n != 1 {
		t.Fatalf("upgrade lost data or skipped migrations, n=%d err=%v", n, err)
	}

	store, err := database.NewPostgresStore(ctx, url)
	if err != nil {
		t.Fatal(err)
	}
	defer store.Close()
	reports, err := store.ListChatReports(ctx, 10)
	if err != nil || len(reports) != 1 || reports[0].Status != "open" {
		t.Fatalf("legacy report migration failed: %v %v", reports, err)
	}
	if err := store.ResolveChatReport(ctx, reportID, "resolved"); err != nil {
		t.Fatal(err)
	}
	var status string
	if err := conn.QueryRow(ctx, "SELECT status FROM chat_reports WHERE id=$1", reportID).Scan(&status); err != nil || status != "resolved" {
		t.Fatalf("moderation status not persisted: %v", err)
	}
}
