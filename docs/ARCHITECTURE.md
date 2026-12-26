# Galatama Indonesia Online — System Architecture

## 1. Architectural Principles

1. **True Authoritative Realtime Multiplayer**: All players connect over persistent WebSockets (`/ws`) to dedicated Go room actors. Bots are never injected into player slots, stations, or leaderboards.
2. **Strict Mode Separation**: Online multiplayer controllers (`NetworkManager`, `RoomManager`, `RemotePlayerController`) are decoupled from offline practice scenes so single-player logic can never pollute online authority.
3. **Server Authority over Outcomes & Economy**: Fish species, weight, rarity, hook timing, fight line rupture, tournament scoring, and currency balances are computed exclusively on the Go server and persisted transactionally in PostgreSQL.
4. **Mobile-First Bandwidth & Frame Pacing**:
   - Client movement inputs transmit at a capped **15 Hz** only while dirty (`> 2 cm` translation or `> 1.5 deg` rotation).
   - Server room loops tick at **15 Hz** (`66.67 ms`) and emit a single batched delta `PLAYER_MOVED` message per room tick containing only changed players.
   - Godot 4 clients render local movement immediately via **client-side prediction + sequence reconciliation** and render remote anglers at **30–60 FPS** via a **100 ms snapshot interpolation buffer**.

## 2. Room Actor Isolation & Pond Geometry

Each room runs an isolated event loop goroutine owning its state map:
- **Room Types**: `public` (max 50, quickplay matchmade), `private` (max 50, owner rules, invite code + optional password), `tournament` (max 50, server clock, ticket entry, validated rankings), `casual` (max 50, free entry, no timer pressure).
- **Lifecycle**: `WAITING` -> `ACTIVE` -> `ENDING` -> `CLOSED`.
- **Pond Arena Coordinate Space**:
  - Center of pond at `(0, 0, 0)`.
  - Water exclusion rectangle: `X in [-28.0, 28.0]`, `Z in [-12.0, 12.0]`. Players cannot walk on water.
  - Outer venue fence: `X in [-36.0, 36.0]`, `Z in [-20.0, 20.0]`.
  - 50 numbered fishing stations (*Lapak* `1..50`):
    - Stations `1..25`: North bank (`Z = -13.4`, `X` spaced from `-26.4` to `+26.4`, facing `+Z` toward water).
    - Stations `26..50`: South bank (`Z = +13.4`, `X` spaced from `+26.4` to `-26.4`, facing `-Z` toward water).

## 3. Authentic Galatama Pond Rule Presets & Mandatory Mouth-Hook Scoring (`internal/rules`)

- **Venue-Specific Configurable Rules (`internal/rules/rules.go`)**:
  - Each venue (`pond_jakarta_lele`, `pond_subang`, `pond_bogor_vip`, `pond_cikole`, `pond_bekasi`) carries its own `PondRules` preset (published before joining via `GET /api/v1/rooms` and inside `ROOM_SNAPSHOT`): single active rod limit, max hooks per rig (`1` vs `2`), mandatory barbless hooks (`RequireBarbless`), banned treble/garong hooks, max line tension (`kg`), prohibited ingredients (e.g. banning `ing_kroto_kristal` in strict *Galatama Lele Jakarta*), lane drift limits, Babon & Jackpot thresholds, mandatory Catch-and-Release, and escalating `ViolationVerdict` penalties (`warning` -> `invalid_catch` -> `tournament_disqualification`).
- **Mandatory Mouth-Hook Validation (`HookLocation == "mouth"`)**:
  - On `HOOK_REQUEST`, `Encounter.AttemptHookWithRng` evaluates strike timing within the bite window, approach angle, lateral line drag, and bait-to-hook tip exposure across 6 anatomical regions: `mouth`, `head`, `gill`, `body`, `fin`, and `tail`.
  - Foul-hooked fish (`body`, `tail`, `fin`, `gill`, `head`) remain physically hooked and pull sideways with heavier erratic drag (`1.24x`) and higher skin/fin tear-out risk (`1.45x`), **but upon landing (`FinalizeLandingWithRules`), ONLY a mouth-hooked fish (`HookMouth`) counts as a valid catch** (`IsValidCatch = true`). Foul-hooked fish receive `INVALID_FOUL_HOOK`, award **`0` Gold, `0` XP, `0` tournament points**, are **never added to `leaderboard.Board`**, and are immediately released back into the pond.
- **Bait Chemistry, Hook Attachment & 13-Stage Fish Feeding (`internal/inventory`, `internal/fishing`)**:
  - `EvaluateBaitRecipe` computes 6 physical dough textures (`soft_dough`, `firm_dough`, `pellet_texture`, `grain_texture`, `sticky_bait`, `crumbly_bait`), aroma balance (`Gurih Manis`, `Amis Gurih Tajam`, `Overdosis Essen`), `WaterStabilitySec`, `HookExposure`, and fish `RejectionChance`.
  - Players must mount bait onto the hook (`ATTACH_BAIT` -> `BAIT_ATTACHED`) before `CAST_REQUEST` (`ERR_HOOK_NOT_BAITED` otherwise). During waiting, bait degrades in water and fish progress through 13 behavioral states (`swimming`, `searching`, `detecting_bait`, `approaching_bait`, `investigating_bait`, `testing_bait`, `rejecting_bait`, `eating_bait`, `biting`, etc.), emitting `FEEDING_CUE` events and rejecting poor/overdosed recipes without biting.

## 4. Server-Validated Casting Physics & Near/Mid/Far Pond Zones

- **Multi-Factor Distance Formula (`internal/fishing/encounter.go -> ValidateAndComputeCastWithEnv`)**:
  - Evaluates casting power (`0.15..1.0`), rod casting range & power rating, spinning reel smoothness, braided/mono line aerodynamics, bait mass (`BaitWeightGrams`), release elevation angle (`15°..72°`, optimal ballistic factor near `42°`), angler casting skill level (`1..50`), equipment condition/durability (`0.25..1.0`), and active pond wind vector (`WindDirX`, `WindDirZ`, `WindSpeedMPS`).
  - Enforces Galatama lane etiquette (`aimOffsetRad` clamped within `±0.52 rad` and lateral drift capped at `±4.8m` from assigned *Lapak* centerline) and pond water safety margins (`X in [-26.5, 26.5]`, `Z in [-10.8, 10.8]`).
  - Computes realistic projectile `flight_ms` (`380..1250 ms`) and classifies the landing point into three tactical depth zones:
    1. `near_shore` (`< 8.8 m`): Shaded concrete bank overhang & mossy drop-off; favored by ambushing *Patin*, *Lele*, and *Bawal* during rain, breezy water, or higher turbidity.
    2. `mid_zone` (`8.8 – 15.8 m`): Main Galatama feeding shelf (`chumming` lane); balanced activity for *Ikan Mas Galatama* and *Ikan Mas Babon Indukan*.
    3. `far_deep` (`>= 15.8 m`): Aerated center trench near *Kincir Air* paddlewheels; favored by pressured *Babon* during calm/clear weather, while strong winds penalize subtle bite presentation at extreme range so long casts are never automatically superior.
- **Zone-Aware Fish AI (`internal/fishai/model.go -> RollEncounterForZone`)**:
  - Dynamically shifts species affinity weights, trophy weight bonus, and bite timing windows according to `cast_zone`, weather (`clear` / `overcast` / `rain`), wind speed, turbidity, and bait compatibility.

## 5. 3D Visuals, Rigged Galatama Lele, Close-Up Bait Stage & Mobile UI

- **Blender 4.3 glTF 2.0 Pipeline (`tools/generate_galatama_assets.py`)**:
  - Produces **18 lightweight `.glb` models** tailored for Android Mobile Forward rendering:
    - `lele_galatama.glb` (6-bone `Skeleton3D` Indonesian *Clarias* catfish with broad flattened head, wide fleshy mouth, 8 tapered sensory barbels, lateral eyes, sculpted gill opercula, long continuous dorsal & anal fins, pectoral *patil* spines, rounded paddle tail, glossy wet mottled skin, and 4 NLA clips: `swim_cruise`, `fight_mouth`, `fight_foul`, `weigh_present`; non-uniformly scaled across `Small`, `Medium`, `Large`, `Babon`, and `Rare Trophy` morphologies in `FishVisualController.gd`) + `ikan_mas_galatama.glb` (5-bone carp/bawal, zero `CapsuleMesh` fish!).
    - `bait_prep_station.glb` (teak tackle table, thick stoneware mixing bowl, live-morphing `BaitDoughMesh` & `BaitGrainsMesh`, blue-capped `Essen Lele` bottle, measuring spoon, water cup, curved metallic barbless J-hook, monofilament leader, `CloseUpHookBaitMesh`, and articulated `PrepHandLeft/Right` fingers animated in `BaitPrepStage3D.gd`).
    - `angler_humanoid.glb` (19-bone `Skeleton3D`, black & crimson-red tournament jersey with white back fish emblem, 17 NLA animations) + `fishing_rod_spinning.glb` (5-bone parabolic carbon rod & underside spinning reel).
    - Venue props: `lapak_station.glb` (blue molded chair with grey draped towel, blue bucket, black tackle box), `tropical_shade_tree.glb`, `bendera_merah_putih.glb`, `bobber_galatama.glb`, `landing_net_hand.glb`, `umbrella_lapak.glb`, `warung_kopi.glb`, `saung_bambu.glb`, `tropical_coconut_palm.glb`, `tropical_banana_cluster.glb`, `toren_air.glb`, `aerator_kincir.glb`, `galatama_banner.glb`.
  - *Asset Transparency*: All 13 `.glb` models are procedurally constructed semi-stylized Blender meshes rather than hand-painted external art packs, preserving clean bone hierarchies and material slots for seamless artist iteration.
- **State-Driven Visual Synchronization**:
  - Never broadcasts per-bone transforms over WebSockets. Instead, `CAST_ACCEPTED` (`bobber_x`, `bobber_z`, `distance_m`, `cast_zone`, `flight_ms`), `FIGHT_EVENT`, `FIGHT_STATE`, and `PLAYER_MOVED` drive deterministic local animation blending, ballistic bobber arcs, 18-segment catenary fishing lines, and pooled 3D water splashes + shader ripple rings across all 50 room clients.

## 5. Reconnect & Session Security

- **Authentication**:
  - `POST /api/v1/auth/guest` creates a real persistent account with a client-held cryptographic `guest_secret` so the account survives app restarts and can later link to Google via `POST /api/v1/auth/link/google` without losing `player_id`, inventory, or currencies.
  - `POST /api/v1/auth/google` authenticates via Google ID token verification.
  - Access tokens are signed HMAC-SHA256 JWTs (`sub = player_id`). Never trust a client-supplied `player_id` field.
- **Session Resume**:
  - Upon joining a room, the server issues a per-membership `resume_token` and retains disconnected player slots for a configurable grace period (default `60s`), preserving assigned *lapak* station, coordinates, and active encounter state without duplicating catches or payouts.

## 6. Storage Layering

- **PostgreSQL**: Permanent ACID source of truth for accounts, profiles, currencies, immutable `currency_transactions` ledger (with `idempotency_key`), inventory, recipes, catches, tournaments, clans, friends, and purchases.
- **Redis**: Ephemeral room directory, player presence locks, distributed matchmaking index, and sliding-window rate limits.
- **Local Dev Adapter**: When `DATABASE_URL` is omitted in local development or CI tests, the server explicitly logs `storage_mode=memory` and mounts an in-memory repository implementing the exact same Go interfaces while keeping full live WebSocket multiplayer authority.
