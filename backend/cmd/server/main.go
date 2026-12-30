package main

import (
	"context"
	"errors"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"regexp"
	"strconv"
	"strings"
	"syscall"
	"time"

	"galatama/backend/internal/auth"
	"galatama/backend/internal/database"
	"galatama/backend/internal/redis"
	"galatama/backend/internal/server"
	"galatama/backend/internal/shop"
	"galatama/backend/migrations"
)

func main() {
	logger := slog.New(slog.NewJSONHandler(os.Stdout, &slog.HandlerOptions{
		Level: slog.LevelInfo,
	}))
	slog.SetDefault(logger)

	rootCtx, stopSignals := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stopSignals()

	appEnv := strings.ToLower(strings.TrimSpace(envOr("APP_ENV", "development")))
	addr := envOr("SERVER_ADDR", ":8080")
	const devJWTSecret = "galatama-dev-jwt-secret-change-in-production"
	jwtSecret := envOr("JWT_SECRET", devJWTSecret)
	production := appEnv == "production" || appEnv == "prod"
	if production {
		if !validProductionSecret(jwtSecret) {
			logger.Error("unsafe_production_jwt_secret",
				"hint", "APP_ENV=production requires JWT_SECRET with at least 32 high-entropy bytes",
			)
			os.Exit(1)
		}
		if !validProductionDatabase(os.Getenv("DATABASE_URL")) {
			logger.Error("missing_production_database_url",
				"hint", "APP_ENV=production requires a DATABASE_URL without example credentials",
			)
			os.Exit(1)
		}
		if strings.TrimSpace(os.Getenv("REDIS_URL")) == "" {
			logger.Error("missing_production_redis_url",
				"hint", "APP_ENV=production requires REDIS_URL (in-memory coordinator fallback is forbidden in production)",
			)
			os.Exit(1)
		}
	} else if jwtSecret == devJWTSecret {
		logger.Warn("using_dev_default_jwt_secret", "env", appEnv)
	}

	var allowedOrigins []string
	if rawOrigins := strings.TrimSpace(os.Getenv("ALLOWED_ORIGINS")); rawOrigins != "" {
		for _, part := range strings.Split(rawOrigins, ",") {
			if p := strings.TrimSpace(part); p != "" {
				allowedOrigins = append(allowedOrigins, p)
			}
		}
	}
	adminAPIKey := strings.TrimSpace(os.Getenv("ADMIN_API_KEY"))
	if production && adminAPIKey != "" && (!validProductionSecret(adminAPIKey) || adminAPIKey == jwtSecret) {
		logger.Error("unsafe_production_admin_key")
		os.Exit(1)
	}
	googleClientID := strings.TrimSpace(os.Getenv("GOOGLE_OAUTH_CLIENT_ID"))
	if strings.Contains(strings.ToLower(googleClientID), "change_me") {
		googleClientID = ""
	}
	if production && os.Getenv("ENABLE_BILLING") == "true" && os.Getenv("GOOGLE_PLAY_SERVICE_ACCOUNT_JSON") == "" {
		logger.Error("billing_enabled_without_service_account")
		os.Exit(1)
	}
	if production && os.Getenv("ENABLE_ADS") == "true" && !validRewardedUnits(os.Getenv("ADMOB_REWARDED_UNIT_ID")) {
		logger.Error("configure_all_five_admob_units_in_placement_order")
		os.Exit(1)
	}
	if production && (os.Getenv("BILLING_SANDBOX_SECRET") != "" || os.Getenv("ADMOB_SSV_SECRET") != "") {
		logger.Error("sandbox_secrets_are_not_permitted_in_production")
		os.Exit(1)
	}
	dbURL := os.Getenv("DATABASE_URL")
	redisURL := os.Getenv("REDIS_URL")

	var store database.Store
	if dbURL != "" {
		if os.Getenv("AUTO_MIGRATE") == "true" {
			if err := migrations.Apply(rootCtx, dbURL); err != nil {
				logger.Error("migration_failed", "error", err)
				os.Exit(1)
			}
		}
		pgStore, err := database.NewPostgresStore(rootCtx, dbURL)
		if err != nil {
			logger.Error("failed_to_connect_postgresql", "error", err)
			os.Exit(1)
		}
		store = pgStore
		logger.Info("storage_initialized", "mode", "postgres")
	} else {
		store = database.NewMemoryStore()
		logger.Warn("storage_initialized_dev_memory_mode",
			"mode", "memory",
			"hint", "set DATABASE_URL to enable PostgreSQL permanent persistence",
		)
	}
	defer func() { _ = store.Close() }()

	var coord redis.Coordinator
	if redisURL != "" {
		rdCoord, err := redis.NewRedisCoordinator(rootCtx, redisURL)
		if err != nil {
			logger.Error("failed_to_connect_redis", "error", err)
			os.Exit(1)
		}
		coord = rdCoord
		logger.Info("coordinator_initialized", "mode", "redis")
	} else {
		coord = redis.NewMemoryCoordinator()
		logger.Info("coordinator_initialized", "mode", "memory")
	}
	defer func() { _ = coord.Close() }()

	biteScale := 1.0
	if rawScale := os.Getenv("BITE_DELAY_SCALE"); rawScale != "" {
		if parsed, errS := strconv.ParseFloat(rawScale, 64); errS == nil && parsed > 0 {
			biteScale = parsed
		}
	}

	var receiptVerifier shop.ReceiptVerifier = &shop.HMACReceiptVerifier{
		ServerSecret: os.Getenv("BILLING_SANDBOX_SECRET"),
	}
	if saJSON := os.Getenv("GOOGLE_PLAY_SERVICE_ACCOUNT_JSON"); saJSON != "" {
		pkgName := envOr("GOOGLE_PLAY_PACKAGE_NAME", "id.galatama.online")
		gpVerifier, errGP := shop.NewGooglePlayVerifierFromServiceAccountJSON(pkgName, []byte(saJSON))
		if errGP != nil {
			logger.Error("invalid_google_play_service_account_json", "error", errGP)
			os.Exit(1)
		}
		gpVerifier.RequireAccountID = production
		receiptVerifier = gpVerifier
		logger.Info("google_play_verifier_initialized", "package", pkgName)
	}

	inst := server.NewInstance(server.Options{
		Production: production, GoogleClientID: googleClientID, TrustProxy: os.Getenv("TRUST_PROXY") == "true",
		BillingEnabled: os.Getenv("GOOGLE_PLAY_SERVICE_ACCOUNT_JSON") != "" && os.Getenv("ENABLE_BILLING") == "true",
		AdsEnabled:     production && os.Getenv("ENABLE_ADS") == "true" && os.Getenv("ADMOB_REWARDED_UNIT_ID") != "",
		RootCtx:        rootCtx,
		Store:          store,
		Coordinator:    coord,
		JWTSecret:      jwtSecret,
		AdminAPIKey:    adminAPIKey,
		AllowedOrigins: allowedOrigins,
		GoogleVerifier: &auth.HTTPTokenInfoVerifier{
			AllowedClientID: googleClientID,
			RequireAudience: appEnv == "production" || appEnv == "prod",
		},
		ReceiptVerifier:   receiptVerifier,
		AdMobSecret:       os.Getenv("ADMOB_SSV_SECRET"),
		AdMobPublicKeyPEM: os.Getenv("ADMOB_SSV_PUBLIC_KEY_PEM"),
		AdMobAdUnitID:     os.Getenv("ADMOB_REWARDED_UNIT_ID"),
		Logger:            logger,
		TickRateHz:        15,
		ReconnectGrace:    60 * time.Second,
		BiteDelayScale:    biteScale,
	})

	httpSrv := &http.Server{
		Addr:              addr,
		Handler:           inst.Handler,
		ReadHeaderTimeout: 5 * time.Second,
		ReadTimeout:       15 * time.Second,
		WriteTimeout:      15 * time.Second,
		IdleTimeout:       60 * time.Second,
	}

	go func() {
		logger.Info("galatama_multiplayer_server_listening",
			"addr", addr,
			"ws_endpoint", "ws://localhost"+addr+"/ws",
			"tick_rate_hz", 15,
			"max_players_per_room", 50,
		)
		if err := httpSrv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			logger.Error("http_server_failed", "error", err)
			os.Exit(1)
		}
	}()

	<-rootCtx.Done()
	logger.Info("shutting_down_galatama_server")

	shutdownCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	// 1. Drain active WebSocket sessions cleanly with CloseGoingAway frames
	inst.Gateway.Shutdown(shutdownCtx)
	// 2. Close all room actors so room_history records flush before DB close
	inst.Matchmaking.ShutdownAllRooms()
	// 3. Stop HTTP server cleanly
	if err := httpSrv.Shutdown(shutdownCtx); err != nil {
		logger.Error("graceful_shutdown_error", "error", err)
	}
	logger.Info("galatama_server_stopped_cleanly")
}

func envOr(key, fallback string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return fallback
}

func validProductionSecret(raw string) bool {
	value := strings.ToLower(strings.TrimSpace(raw))
	return len(value) >= 32 && !strings.Contains(value, "change-this") && !strings.Contains(value, "change_me") && !strings.Contains(value, "change-in-production") && !strings.Contains(value, "replace_me")
}

func validProductionDatabase(raw string) bool {
	value := strings.ToLower(strings.TrimSpace(raw))
	return value != "" && !strings.Contains(value, "galatama_dev_password") && !strings.Contains(value, "change_me")
}

func validRewardedUnits(raw string) bool {
	format := regexp.MustCompile(`^ca-app-pub-[0-9]+/[0-9]+$`)
	unique := make(map[string]bool)
	units := strings.Split(raw, ",")
	if len(units) != 5 {
		return false
	}
	for _, unit := range units {
		unit = strings.TrimSpace(unit)
		if !format.MatchString(unit) || unique[unit] || strings.HasPrefix(unit, "ca-app-pub-3940256099942544/") {
			return false
		}
		unique[unit] = true
	}
	return true
}
