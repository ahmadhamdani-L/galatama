package main

import (
	"context"
	"errors"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"strconv"
	"syscall"
	"time"

	"galatama/backend/internal/auth"
	"galatama/backend/internal/database"
	"galatama/backend/internal/redis"
	"galatama/backend/internal/server"
	"galatama/backend/internal/shop"
)

func main() {
	logger := slog.New(slog.NewJSONHandler(os.Stdout, &slog.HandlerOptions{
		Level: slog.LevelInfo,
	}))
	slog.SetDefault(logger)

	rootCtx, stopSignals := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stopSignals()

	addr := envOr("SERVER_ADDR", ":8080")
	jwtSecret := envOr("JWT_SECRET", "galatama-dev-jwt-secret-change-in-production")
	googleClientID := os.Getenv("GOOGLE_OAUTH_CLIENT_ID")
	dbURL := os.Getenv("DATABASE_URL")
	redisURL := os.Getenv("REDIS_URL")

	var store database.Store
	if dbURL != "" {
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
		receiptVerifier = gpVerifier
		logger.Info("google_play_verifier_initialized", "package", pkgName)
	}

	inst := server.NewInstance(server.Options{
		RootCtx:     rootCtx,
		Store:       store,
		Coordinator: coord,
		JWTSecret:   jwtSecret,
		GoogleVerifier: &auth.HTTPTokenInfoVerifier{
			AllowedClientID: googleClientID,
		},
		ReceiptVerifier:   receiptVerifier,
		AdMobSecret:       os.Getenv("ADMOB_SSV_SECRET"),
		AdMobPublicKeyPEM: os.Getenv("ADMOB_SSV_PUBLIC_KEY_PEM"),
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
