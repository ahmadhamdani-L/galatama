# Verification record

These are selected results from local runs on 28 December 2026 WIB. Temporary paths, identifiers and provider credentials are excluded. The source snapshot and limitations are in the [audit](README.md). Only the last complete run of the unchanged suite is listed. An earlier sandboxed invocation could not bind its HTTP test listeners.

## Unchanged suite

Go 1.27.1 on darwin/arm64. A fresh database received all eight migrations. Redis was empty. The optional integration test used PostgreSQL 16.10 and Redis 7.4.12. Individual tests also use in-memory services and HTTP doubles. The Go coverage tool reported 73.0% across internal packages. [Coverage by package](coverage.csv) merges repeated instrumented blocks by source span before counting statements.

```text
--- PASS: TestGuestGoogleRefreshAndMiddleware (0.00s)
--- PASS: TestValidateMessageAndReportModeration (0.00s)
--- PASS: TestClanCreateJoinLeave (0.00s)
--- PASS: TestEconomyGrantSpendAndIdempotency (0.00s)
--- PASS: TestHotspotsAndProximity (0.00s)
--- PASS: TestBaitSuitabilityAffectsBiteDelayRealistically (0.00s)
--- PASS: TestPreBiteStateProgression (0.00s)
--- PASS: TestCastingDistanceShortMediumLongWindAndGear (0.00s)
--- PASS: TestZoneFishAIEcologicalVariation (0.02s)
--- PASS: TestPondHotspotsScentPlumeAndWeatherDrift (0.00s)
--- PASS: TestFalseLineRubGesrekSenarAndTarikUlurMudDivePhysics (0.00s)
--- PASS: TestSpeciesAllometricGrowthAndFishRecoveryBurst (0.00s)
--- PASS: TestCounterSteerAndNeighborTanglePhysics (0.00s)
--- PASS: TestSpeciesTasteMatrixTotalRefusalAndRightSkewedSizes (0.01s)
--- PASS: TestBabonForceReelSnapsUndersizedLine (0.00s)
--- PASS: TestStrongLineOnWeakRodSnapsRodBlank (0.00s)
--- PASS: TestSpeciesFightSignaturesBawalTeethAndCarpBankSurge (0.00s)
--- PASS: TestFriendsLifecycle (0.00s)
--- PASS: TestBaitCraftingCrossUserIsolationAndServerRestartPersistence (0.00s)
--- PASS: TestGalatamaCategoriesAndHallOfFame (0.00s)
--- PASS: TestLeaderboardRankingAndDeterministicTieBreak (0.00s)
--- PASS: TestPondRulePresetsDistinctAndConfigurable (0.00s)
--- PASS: TestMandatoryMouthHookValidation (0.00s)
--- PASS: TestValidatePlayerMovement_LegalAndClamped (0.00s)
--- PASS: TestValidateClientVersion (0.00s)
--- PASS: TestTokenBucket (0.00s)
--- PASS: TestBusiestRoomColdStartMatchmakingAndTelemetry (0.02s)
--- PASS: TestFullFishingLifecycleAntiCheatLeaderboardAndTournament (14.11s)
--- PASS: TestShopBaitCraftingSocialFriendsClanAndMonetizationSecurity (0.08s)
--- PASS: TestMidFightDisconnectReconnectAndTournamentQueue (0.86s)
--- PASS: TestAuthenticGalatamaAcceptanceSuite_Tests1To15 (8.01s)
--- PASS: TestAuthGuestRecoveryGoogleLinkAndRefresh (0.01s)
--- PASS: TestRealtimeRoomIsolationMovementStationsAndReconnect (0.21s)
--- PASS: TestQuickPlayRoomPackingAndCapacityOverflow (0.01s)
--- PASS: TestRestartPersistenceProfileAndGlobalLeaderboard_Memory (0.14s)
--- PASS: TestLivePostgres16AndRedis7Integration (0.21s)
--- PASS: TestTwoAdsForOneTicketWithDailyCapAndRetentionQuests (0.02s)
--- PASS: TestScheduledTournamentsChumBomanAndPrestigeCosmetics (0.02s)
--- PASS: TestSecurityHeadersHealthzMetricsAndAuditScoping (0.01s)
--- PASS: TestWebSocketReplayGuardAndGracefulShutdown (0.13s)
--- PASS: TestGearDurabilityRepairAndLapakRotation (0.01s)
--- PASS: TestGooglePlayAndroidPublisherOAuth2VerifierAndAdMobECDSA (0.14s)
--- PASS: TestProportionalAntiFarmingPrizesAcrossPlayerCounts (0.00s)
--- PASS: TestProtocolWhitelistAndEnvelope (0.00s)
```

## Additional regression expectations

Failure is meaningful here. These separate tests assert desirable outcomes, some of which require the product decisions noted in the audit. The sequence of tests differs across runs. TestStore originally ran against PostgreSQL before adding two import lines and additional standalone memory tests. The named subtests are unchanged. Tests using a fake store inject a write failure, with no database outage implied. [Test source and reproduction notes](fixtures.md).

### In-memory store with race detector


```text
=== RUN   TestDailyFailure
    retry=daily check-in already claimed today, net gold=0
--- FAIL: TestDailyFailure (0.00s)
=== RUN   TestSeasonFailure
    first=500 retry=409 net gold=0
--- FAIL: TestSeasonFailure (0.00s)
=== RUN   TestRecipeFailure
    error=context deadline exceeded ingredient delta=-4
--- FAIL: TestRecipeFailure (0.00s)
=== RUN   TestBadResponseToUnavailableGuest
    unknown recovery silently created a replacement account
--- FAIL: TestBadResponseToUnavailableGuest (0.00s)
=== RUN   TestFullRoom
    admission=room has reached maximum player capacity tickets 3 -> 2
--- FAIL: TestFullRoom (0.00s)
=== RUN   TestStore
=== RUN   TestStore/IngredientRetry
    one logical purchase, ingredient delta=2 gold delta=-50
=== RUN   TestStore/VIPDuration
    expired membership still gets VIP reward
    7-day renewal reduced remaining time by 23.0 days
=== RUN   TestStore/SeasonCatalog
    two independent tier-1 grants, gold delta=350
=== RUN   TestStore/RecipeHistory
=== RUN   TestStore/History
=== RUN   TestStore/ClanExit
--- FAIL: TestStore (0.00s)
    --- FAIL: TestStore/IngredientRetry (0.00s)
    --- FAIL: TestStore/VIPDuration (0.00s)
    --- FAIL: TestStore/SeasonCatalog (0.00s)
    --- PASS: TestStore/RecipeHistory (0.00s)
    --- PASS: TestStore/History (0.00s)
    --- PASS: TestStore/ClanExit (0.00s)
=== RUN   TestConcurrentRetry
    8 copies of same purchase returned 8 items for 50 gold
--- FAIL: TestConcurrentRetry (0.00s)
=== RUN   TestExpiredTournament
    listed state=ENDING, remaining=0, players=0
--- FAIL: TestExpiredTournament (12.00s)
=== RUN   TestRepeatedOrder
    same verified purchase changes VIP expiry by 21.033ms, diamond delta=0
--- FAIL: TestRepeatedOrder (0.02s)
=== RUN   TestFinalizeRetry
    one tournament wins=2
--- FAIL: TestFinalizeRetry (0.00s)
=== RUN   TestBankTotals
    station 3 catch 4kg, station 40 catch 1kg, A=<nil> B=5 kg (includes the 4 kg from A)
--- FAIL: TestBankTotals (0.00s)
FAIL
FAIL	galatama/backend/audit	12.790s
FAIL
```

### PostgreSQL store, selected TestStore subtests

```text
=== RUN   TestStore
=== RUN   TestStore/IngredientRetry
    one logical purchase, ingredient delta=2 gold delta=-50
=== RUN   TestStore/VIPDuration
    expired membership still gets VIP reward
    7-day renewal reduced remaining time by 23.0 days
=== RUN   TestStore/SeasonCatalog
    two independent tier-1 grants, gold delta=350
=== RUN   TestStore/RecipeHistory
    original ingredient count 3 after cold reload 1
=== RUN   TestStore/History
    valid=false hook="" species name=""
    foul_hooked -> ERROR: new row for relation "fishing_history" violates check constraint "fishing_history_outcome_check" (SQLSTATE 23514)
    rod_snapped -> ERROR: new row for relation "fishing_history" violates check constraint "fishing_history_outcome_check" (SQLSTATE 23514)
    bait_dissolved -> ERROR: new row for relation "fishing_history" violates check constraint "fishing_history_outcome_check" (SQLSTATE 23514)
    rejected_bait -> ERROR: new row for relation "fishing_history" violates check constraint "fishing_history_outcome_check" (SQLSTATE 23514)
    hook_slipped -> ERROR: new row for relation "fishing_history" violates check constraint "fishing_history_outcome_check" (SQLSTATE 23514)
=== RUN   TestStore/ClanExit
    empty clan remains with count=1
=== RUN   TestStore/TournamentEntry
    tournaments=1 entry rows=0 ticket delta=-1
--- FAIL: TestStore (0.05s)
    --- FAIL: TestStore/IngredientRetry (0.01s)
    --- FAIL: TestStore/VIPDuration (0.01s)
    --- FAIL: TestStore/SeasonCatalog (0.00s)
    --- FAIL: TestStore/RecipeHistory (0.01s)
    --- FAIL: TestStore/History (0.01s)
    --- FAIL: TestStore/ClanExit (0.00s)
    --- FAIL: TestStore/TournamentEntry (0.00s)
FAIL
FAIL	galatama/backend/audit	0.267s
FAIL
```


## Database reconciliation

PostgreSQL received the same SQL used in CI. The resulting public schema contained 24 tables, 37 equipment rows and 14 bait ingredients. An independent database went from all eight up migrations through all eight down migrations in reverse order to zero public tables, then back through all eight up migrations. The extension remained installed. This is a disposable schema check. It does not demonstrate rollback with retained player data.

The following two runs shared a fresh database, a local server and no other users. Totals were sampled after each harness completed. The second row is cumulative.

| Boundary | Users | Room history | Tournaments | Entries | Entry ledger | Catch ledger | SQL catches | Gold from catches |
|---|---:|---:|---:|---:|---|---|---:|---:|
| Public done | 50 | 1 | 0 | 0 | 0 | 26 | 26 | 2,794 |
| Tournament done | 100 | 2 | 1 | 0 | 50 debits of one ticket | 48 | 48 | 4,819 |

Errors counted from PostgreSQL server logs during those two runs included 50 invalid UUID conversions on tournament entry and one missing species_name column on startup. The same missing column was independently logged during the successful CI-equivalent run. No production database was contacted.

## Load runs

Each simulation has 50 players per room, a 20% reconnect fraction, normal chat, no invalid probes and a 0.25 bite delay multiplier. The built-in server runs in the same process as simulated clients. CPU and memory statistics there cover both. The SQL runs use a separate game server. The harness labels a single sample as peak, so use it only as a sample.

### Memory, public, one room

```text
Joined Players            : 50 / 50 (Join Failures: 0 | Peak Active Rooms: 1, Peak Active Sockets: 50)
Reconnect Recovery        : 10 / 10 (100.0% success)
Realtime Fishing Activity : 40 Casts Accepted | 17 Valid Catches | 0 Foul Hooks | 11 Escapes/Snaps
Server Tick & Queue Health: TickDelay avg=0.002ms max=0.020ms | RoomMaxQueue=47 (dropped=0) | WSMaxQueue=41 (dropped=0)
HTTP Auth/DB Latency (ms)  : p50=1.86ms | p95=3.10ms | p99=3.11ms (n=50)
WebSocket PING RTT (ms)    : p50=0.09ms | p95=0.20ms | p99=0.23ms (n=550)
Server Throughput In      : 312.5 msg/s | 44.74 KB/s total (0.89 KB/s per player)
Server Throughput Out     : 2054.9 msg/s | 2082.04 KB/s total (41.64 KB/s per player)
Server CPU Usage          : 1069 ms CPU over 12.01s wall (8.9% of 1 core)
Server Memory (Peak)      : HeapAlloc = 3.47 MB | Sys = 22.02 MB | Goroutines = 210
Protocol Errors Emitted   : 0
```

### Memory, public, four rooms

```text
Joined Players            : 200 / 200 (Join Failures: 0 | Peak Active Rooms: 4, Peak Active Sockets: 200)
Reconnect Recovery        : 40 / 40 (100.0% success)
Realtime Fishing Activity : 160 Casts Accepted | 80 Valid Catches | 0 Foul Hooks | 19 Escapes/Snaps
Server Tick & Queue Health: TickDelay avg=0.001ms max=0.087ms | RoomMaxQueue=23 (dropped=0) | WSMaxQueue=45 (dropped=0)
HTTP Auth/DB Latency (ms)  : p50=1.33ms | p95=4.02ms | p99=5.07ms (n=200)
WebSocket PING RTT (ms)    : p50=0.08ms | p95=0.12ms | p99=0.54ms (n=2200)
Server Throughput In      : 1249.4 msg/s | 178.52 KB/s total (0.89 KB/s per player)
Server Throughput Out     : 8798.9 msg/s | 8676.74 KB/s total (43.38 KB/s per player)
Server CPU Usage          : 3946 ms CPU over 12.01s wall (32.8% of 1 core)
Server Memory (Peak)      : HeapAlloc = 16.45 MB | Sys = 47.27 MB | Goroutines = 813
Protocol Errors Emitted   : 0
```

### PostgreSQL and Redis, public

```text
Joined Players            : 50 / 50 (Join Failures: 0 | Peak Active Rooms: 1, Peak Active Sockets: 50)
Reconnect Recovery        : 10 / 10 (100.0% success)
Realtime Fishing Activity : 40 Casts Accepted | 26 Valid Catches | 0 Foul Hooks | 3 Escapes/Snaps
Server Tick & Queue Health: TickDelay avg=0.024ms max=2.856ms | RoomMaxQueue=50 (dropped=0) | WSMaxQueue=45 (dropped=0)
HTTP Auth/DB Latency (ms)  : p50=47.21ms | p95=56.10ms | p99=56.49ms (n=50)
WebSocket PING RTT (ms)    : p50=0.33ms | p95=0.95ms | p99=1.50ms (n=650)
Server Throughput In      : 308.6 msg/s | 44.07 KB/s total (0.88 KB/s per player)
Server Throughput Out     : 1948.1 msg/s | 2233.07 KB/s total (44.66 KB/s per player)
Server CPU Usage          : 1012 ms CPU over 14.07s wall (7.2% of 1 core)
Server Memory (Peak)      : HeapAlloc = 11.86 MB | Sys = 34.33 MB | Goroutines = 109
Protocol Errors Emitted   : 0
```

### PostgreSQL and Redis, tournament

```text
Joined Players            : 50 / 50 (Join Failures: 0 | Peak Active Rooms: 2, Peak Active Sockets: 50)
Reconnect Recovery        : 10 / 10 (100.0% success)
Realtime Fishing Activity : 40 Casts Accepted | 22 Valid Catches | 0 Foul Hooks | 5 Escapes/Snaps
Server Tick & Queue Health: TickDelay avg=0.028ms max=8.417ms | RoomMaxQueue=50 (dropped=0) | WSMaxQueue=46 (dropped=0)
HTTP Auth/DB Latency (ms)  : p50=19.24ms | p95=25.05ms | p99=26.89ms (n=50)
WebSocket PING RTT (ms)    : p50=0.27ms | p95=0.69ms | p99=1.04ms (n=650)
Server Throughput In      : 309.1 msg/s | 44.17 KB/s total (0.88 KB/s per player)
Server Throughput Out     : 1972.4 msg/s | 2106.22 KB/s total (42.12 KB/s per player)
Server CPU Usage          : 991 ms CPU over 14.03s wall (7.1% of 1 core)
Server Memory (Peak)      : HeapAlloc = 9.55 MB | Sys = 38.33 MB | Goroutines = 110
Protocol Errors Emitted   : 0
```

## Godot observations

Times start after the test script begins. Frame counters are single-frame samples at the end of each interval. Memory values are bytes as reported by Godot. The renderer is desktop OpenGL Compatibility on an Apple M3 with a 60 FPS limit and dummy audio. The scale run adds stationary remote scene instances in station order, skipping local station 13. Remote snapshots are synthetic. Their rods and bobbers are active. They do not participate in matchmaking, so the displayed player count still reflects the one local player.

### Boot scene and offline practice, three presets, four seconds each

```text
AUTH ms=3229 size=(1280, 720)
EMPTY_SUCCESS events=1 player_id_empty=true
PRACTICE ms=2358
MESHES peci=false bucket=false glasses=false lids=true faces=2
PROFILE Low n=206 fps=51.4 median_ms=18.528 p95_ms=24.35 p99_ms=30.775 draws=487.0 prim=60280.0 vram=137367430.0 tex=124031074.0 nodes=1616 ram=370857139.0 physics=0.000023
PROFILE Medium n=220 fps=54.8 median_ms=17.782 p95_ms=22.207 p99_ms=26.696 draws=1097.0 prim=230534.0 vram=150815062.0 tex=137467954.0 nodes=1616 ram=370994059.0 physics=0.000031
PROFILE High n=143 fps=35.5 median_ms=19.315 p95_ms=62.003 p99_ms=93.28 draws=1184.0 prim=246122.0 vram=170994262.0 tex=157640050.0 nodes=1616 ram=371068183.0 physics=0.000085
LEAVE practice auth=true lobby=false HUD=false mode=0
```

### Separate one-step crowd test

```text
AUTH ms=3228 size=(1280, 720)
PRACTICE ms=1224
PROFILE Medium n=207 fps=51.7 median_ms=17.859 p95_ms=26.863 p99_ms=32.618 draws=1090.0 prim=226672.0 vram=150815062.0 tex=137467954.0 nodes=1616 ram=371158831.0 physics=0.000039
49 REMOTE first frame ms=1044
PROFILE Low n=28 fps=6.9 median_ms=144.327 p95_ms=145.311 p99_ms=146.002 draws=1175.0 prim=173232.0 vram=180185808.0 tex=124519864.0 nodes=3968 ram=409105320.0 physics=0.000044
AFTER LEAVE nodes=1566 ram=373619830.0
```

### Low, five seconds at each density

```text
AUTH ms=2943 size=(1280, 720)
PRACTICE ms=1236
PROFILE Low n=260 fps=51.8 median_ms=18.515 p95_ms=24.433 p99_ms=30.955 draws=488.0 prim=60478.0 vram=137367430.0 tex=124031074.0 nodes=1616 ram=370803171.0 physics=0.000053
REMOTE=9 first frame ms=171
PROFILE Low n=300 fps=59.8 median_ms=16.589 p95_ms=17.923 p99_ms=21.062 draws=493.0 prim=61888.0 vram=145299248.0 tex=124192184.0 nodes=2048 ram=377645024.0 physics=0.000035
REMOTE=24 first frame ms=206
PROFILE Low n=190 fps=38.0 median_ms=26.134 p95_ms=29.216 p99_ms=31.215 draws=574.0 prim=83666.0 vram=158381708.0 tex=124315064.0 nodes=2768 ram=388942483.0 physics=0.000029
REMOTE=49 first frame ms=734
PROFILE Low n=35 fps=6.9 median_ms=144.818 p95_ms=146.657 p99_ms=164.117 draws=1177.0 prim=173286.0 vram=180185808.0 tex=124519864.0 nodes=3968 ram=408311236.0 physics=0.000045
AFTER LEAVE nodes=1566 ram=372989906.0
WARNING: ObjectDB instances leaked at exit (run with --verbose for details).
```

### Upcoming event, real local guest and WebSocket

```text
AUTH_SOCKET=true upcoming=true seconds=26161 enabled=true visible=true tickets=3
JOIN type=tournament HUD tickets=3 timer=01:45:30
AFTER MANUAL REFRESH tickets=2
LEFT lobby=true
WARNING: ObjectDB instances leaked at exit (run with --verbose for details).
```

### Injected controller events with a disconnected refresh target

```text
END frame=00:00:00
END after process=01:45:31
AFTER_LEAVE mode=0 is_fighting=true can_land=true retains_id=true
NORESUME mode=2 stale_id=true lobby=false HUD=true reconnect=false
401 inflight=false queue=0 feedback=0
EMPTY_MUTATION feedback=["Berhasil diperbarui di server!"]
```

### Existing QA script with redirected image output

```text
QA_LOCALE_OK: All 5 JSON locales loaded cleanly
QA_FAIL: missing new 3D cosmetic/eyelid meshes on HumanoidAnglerVisual!
```

## Images

[First nine frames](views/grid1.jpg) cover five languages, two lobby views and the pond. [Frames 10–18](views/grid2.jpg) cover mixing, a staged fight, store, progression, species guide, staged weigh-in, settings and rank. [Frames 19–27](views/grid3.jpg) include chat, store, settings, mixing, social, standings, quests, station map and a staged strike. The script explicitly changes scenes and controller state. Several late frames include a dark overlay because the capture script hides the rules panel without closing its backdrop. These frames do not establish an end-user navigation failure. The screenshots contain local fixtures only.

Separate samples show [boot](views/splash.jpg), [schedule](views/audit_fix_metal_01_schedule_modal.jpg), [tablet](views/tablet_settings.jpg), [wide practice](views/wide.jpg) and the [49 remote visual fixture](views/crowd49.jpg). The schedule capture used Compatibility regardless of the filename generated by the script.
## Current-tree follow-up

These checks ran after the captured source baseline because additional edits and a new test file appeared in the workspace.

- GOCACHE was placed in the temporary audit directory. The command go test -race -count=1 ./... passed across all Go packages after the sandbox blocked local HTTP test listeners on its first attempt.
- The command go test -race ./internal/server -run '^TestAuditBlocker' -count=1 passed. It ran TestAuditBlocker1_TournamentEntryUsesUUIDAndRefundsOnFailure, TestAuditBlocker2_DurableTournamentRewardRecoveryOnStorageFailure and TestAuditBlocker3_NoDuplicateInventoryGrantOnPurchaseRetry.
- No TEST_DATABASE_URL, TEST_REDIS_URL, DATABASE_URL or REDIS_URL was set for these current-tree checks. They do not verify current changes against PostgreSQL or Redis.
- New tournament and reward tests use the memory store and local fakes. PostgreSQL integration results elsewhere in this report apply to the earlier captured source snapshot.
