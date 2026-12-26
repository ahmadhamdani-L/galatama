# Galatama Indonesia Online — Android Optimization & Production Deployment Guide

## 1. Godot 4 Android Optimization Checklist (Implemented)

- **Renderer & Runtime Quality Presets (`GraphicsSettingsManager.gd`)**:
  - Configured to Godot 4 `mobile` rendering method (`project.godot` -> `renderer/rendering_method="mobile"`) with `ETC2/ASTC` VRAM texture compression (`import_etc2_astc=true`).
  - Exposes three live-switchable Android graphics presets (`Low`, `Medium`, `High`) accessible anytime from the top HUD (`Grafis: Low/Medium/High`):
    - **Low** (30+ FPS target on entry-level Android): `0x MSAA`, directional shadows disabled, glow/fog disabled, `quality_tier = 0` water shader (skips vertex displacement & secondary procedural noise), and `44 m` `visibility_range_end` distance culling on outer venue storytelling props.
    - **Medium** (default balanced premium mobile preset): `2x MSAA`, directional shadows enabled (`38 m` shadow distance), subtle tropical haze, `quality_tier = 1` turbid water shader with vertex waves & interactive splash/bobber ripples, and `68 m` outer prop visibility range.
    - **High** (60 FPS flagship Android / Desktop): `4x MSAA`, crisp `62 m` directional shadows, ACES glow bloom, `quality_tier = 2` dual-octave water ripples, and unrestricted venue prop draw distance.
- **Object Pooling & GPU Efficiency**:
  - `FishVisualController.gd` pre-allocates a 10-slot ring pool of 3D water droplet splash bursts (zero runtime node instantiation/GC churn during 50-player casting & fish fights).
  - `galatama_water.gdshader` evaluates pond depth coloration, wind waves, and up to 8 simultaneous concentric splash/aerator ripple rings analytically without expensive multi-pass planar reflection viewports or `DEPTH_TEXTURE` screen copies.
  - Shared glTF `.glb` meshes and badge `StandardMaterial3D` instances keep draw calls compact across all 50 *Lapak* stations on Adreno / Mali GPUs.
- **Network & CPU Thermal Efficiency**:
  - Local movement transmits only when dirty (`> 2 cm` or `> 1.5 deg`) capped at **15 Hz** (`0 msg/s` while seated fishing!).
  - Fight reel/angle actions transmit only on change capped at **10 Hz**.
  - Remote players interpolate smoothly at **30–60 FPS** from a 100 ms snapshot buffer without running physics colliders (`Node3D` instead of `CharacterBody3D` for remote anglers).
  - Pond underwater fish silhouettes (`FishVisualController.gd`) run purely cosmetic local sine curves without network overhead.

## 2. Exporting Android APK / AAB in Godot 4

1. Open `client/project.godot` in Godot 4.3+ and install Android Build Templates (**Project -> Install Android Build Template**).
2. Open **Project -> Export -> Add... -> Android**:
   - **Package Unique Name**: `id.galatama.online`
   - **Permissions**: Enable `INTERNET` and `ACCESS_NETWORK_STATE`.
   - **Architectures**: Enable `arm64-v8a` (required by Google Play).
   - **Server Endpoint**: Set production `https://api.galatama.example.com` (automatically upgrades WebSocket to `wss://api.galatama.example.com/ws` in `NetworkManager.gd`).
3. For live Google Sign-In, Google Play Billing, and AdMob:
   - Enable the official Godot Android plugins (`GodotGooglePlayBilling`, Google Identity / OAuth2, AdMob) and pass the resulting `id_token` / `purchase_token` to `AuthenticationManager.login_with_google()` and `POST /api/v1/billing/google/verify`.

## 3. Production Backend Deployment Checklist

- **Environment Secrets (Never Hardcode in Client)**:
  - `DATABASE_URL` — Managed PostgreSQL 16 / Supabase PostgreSQL connection string (use direct connection or transaction pooler supporting `FOR UPDATE` transactions).
  - `REDIS_URL` — Managed Redis 7 URL for presence locks, room registry, and HTTP rate limits.
  - `JWT_SECRET` — Cryptographically random 32+ byte secret.
  - `GOOGLE_OAUTH_CLIENT_ID` — Android/Web OAuth 2.0 Client ID for token audience (`aud`) enforcement.
  - `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` & `GOOGLE_PLAY_PACKAGE_NAME` (`id.galatama.online`) — Enables live OAuth2 RS256 Google Play `androidpublisher` v3 purchase verification (`GooglePlayAndroidPublisherVerifier`). Leave `BILLING_SANDBOX_SECRET` unset in production.
  - `ADMOB_SSV_PUBLIC_KEY_PEM` — Official Google AdMob ECDSA P-256 public key PEM for cryptographic Server-Side Verification of rewarded ad callbacks (`ADMOB_SSV_SECRET` remains optional for staging HMAC tests).
- **TLS / WSS Reverse Proxy**:
  - Terminate TLS 1.3 at Cloudflare / Nginx / Envoy and proxy `/ws` with `Connection: Upgrade`, `Upgrade: websocket`, and `proxy_read_timeout 120s` (server heartbeat `PingTickerInterval` is `20s` and `PongReadTimeout` is `45s`).
- **Observability & Graceful Drain**:
  - Poll `GET /healthz` for container readiness and `GET /metrics` for active rooms, CCU, goroutines, heap memory, CPU usage, bandwidth, and `security_events`.
  - Send `SIGTERM` on rolling deploys; `cmd/server` drains connections cleanly with a 10-second shutdown context.

## Uji visual Android 26 Desember 2026

APK debug ARM64 diuji pada emulator Android API 37 menggunakan GPU host, Godot 4.7.2 dan template debug 4.7.2. Paket uji memakai ID `id.galatama.visualqa` dengan ekspor APK standar tanpa Gradle. Preset rilis tetap terpisah. Renderer mobile menggunakan OpenGL Compatibility karena percobaan Vulkan di emulator gagal saat inisialisasi. Login landscape dan latihan di lapak 13 berhasil dirender. Kompilasi shader dan transisi pertama lambat pada emulator. Uji FPS, suhu, konsumsi memori dan pertandingan online di perangkat fisik masih diperlukan.
