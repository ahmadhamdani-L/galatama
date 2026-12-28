# Galatama application audit

**Review date** 28 December 2026  
**Audited tree** Local workspace at HEAD 8ab96acf16dc33f207990e3540fb15f0448ffe4d plus the dirty files in the captured workspace  
**Release decision** NOT READY  
**Overall confidence** High for reproduced economy and database defects, moderate for static risks, low for phone performance and production deployment because no physical device or production environment was available

## 1. Executive summary

Galatama has a substantial playable client and a broad Go backend. The backend builds, existing package tests pass, the main Godot scene loads, a local guest can reach a multiplayer pond, and the automated acceptance suite exercises fishing, shops, friends, clans, reconnect and tournament paths.

The tested release state still has serious data-integrity failures. In the audited source snapshot, tournament ticket debits succeeded while PostgreSQL recorded no entrant. Fault-injection tests reproduced lost daily and season rewards and a bait craft that removed ingredients while returning an error. Database checks reproduced duplicate purchases, VIP duration regressions, two distinct tier-one season rewards, malformed tournament history and a Hall of Fame query that fails at startup. These issues affect currency, ownership, progression and competitive results.

The game also has a material crowd-rendering limit. On an Apple M3 desktop running Godot Compatibility, a synthetic fixture with 49 remote anglers reached 6.9 FPS and 147 ms p95 frame time. Phone performance remains unmeasured. Screenshots show a crowded lobby and HUD, overlapping indicators and narrow settings controls.

**Recommendation** Block public production release. Address the P0 data-loss paths, validate all current working-tree changes against PostgreSQL, fix the remaining P1 defects, profile representative Android devices, and produce a signed release AAB with verified Play settings.

The report records an audit of a source snapshot. Later working-tree edits were found during final checks. Three new blocker tests pass, and a full race-enabled Go package run passes on the current tree. That run had no PostgreSQL or Redis connection configured. Current changes need a fresh database integration run and the additional tests in this report before any issue is considered closed.

## 2. Project overview

### Stack and architecture

- Godot 4.5.1 client. The project advertises compatibility with Godot 4.3 and Mobile features. Project version is 1.1.0.
- Go 1.27 backend using Gorilla WebSocket, pgx v5 and go-redis v9.
- PostgreSQL stores durable player, economy, fishing, room and tournament data. Redis is used for presence, rate limits and coordination. In-process manager and room state remain important to routing and live state.
- A Go process can run 15 Hz movement, 10 Hz fight and 1 Hz housekeeping loops per room.
- Godot starts through BootSplash, then opens Main. Nine autoloads own audio, haptics, networking, authentication, economy, inventory, graphics, localization and room state.
- The backend has 52 method and path registrations. See routes.csv.

### Scope and limits

The inventory contains 503 non-generated project files, including 435 tracked paths and local untracked or ignored files. It covers 34 GDScript files, eight scenes, 11 shaders, 60 Go files, 25 Go test files, six Python tools, 16 SQL files and 15 Markdown files. The complete path and size list is scope.csv. Asset metadata and source lookup are in assets.csv.

The review used recursive inventory, static searches, targeted reads of business flows and their storage adapters, existing tests, temporary fault-injection tests, a clean PostgreSQL and Redis environment, local load runs, Godot scene and controller checks, rendered screenshots and Android artifact inspection. It did not inspect every line of every source file manually, exercise a production service, run an external penetration test or profile a physical phone.

The workspace was already dirty before the audit. At the captured test baseline, it had 33 modified tracked paths and 52 untracked paths. The audit did not change application source. Eight additional modifications to already dirty files and one new test file appeared after that snapshot. The relevant files include tournament handling, shop retry handling, room reward delivery, retention and UI settings. The edits are discussed in section 11 and evidence.md. Their author is unknown.

## 3. Quality scorecard

Scores reflect the audited snapshot. They are evidence-weighted release assessments, not automated measurements. The current Go test run is noted separately in section 11.

| Area | Score | Basis |
|---|---:|---|
| Functional correctness | 42 | Fishing and many scripted flows work. Tournament entry, reward retry, history and store edge cases fail targeted tests. |
| Stability | 55 | Existing Go tests and Godot scene checks pass. Client reconnect state and persistent room cleanup have defects. |
| Security | 58 | Auth middleware and message whitelists exist. Production configuration, guest recovery, data handling and billing need further assurance. No penetration test or dependency advisory scan was completed. |
| Performance | 34 | Solo desktop pond is near 52 FPS at Low. A 49-remote scene is 6.9 FPS on the same desktop. Phone, battery and thermal results are unknown. |
| UI/UX | 59 | Strong visual theme and many complete screens. Overlays compete for space, controls can be ambiguous and accessibility was not verified. |
| Architecture | 65 | Client and backend responsibilities are reasonably separated. Memory and SQL stores exist, while in-process room routing and split business mutations constrain reliability and scale. |
| Maintainability | 62 | Packages are discoverable and tests cover many domains. Duplicate season paths, fallback persistence and ignored write failures raise change risk. |
| Data integrity | 30 | Reproduced lost or duplicated currency and inventory outcomes, missing tournament rows and invalid history writes. |
| Testing quality | 68 | Broad Go tests and 73.0% baseline statement coverage. Critical failure boundaries and Android end-to-end coverage remain thin. |
| Release readiness | 24 | No verified production AAB, signing, Android device profile, privacy review or complete backend operations validation. |

## 4. Critical findings

### P0 — block release

1. **Tournament payment and admission diverge.** In the audited snapshot, a room ID was supplied where PostgreSQL expected a tournament UUID. The registration error was ignored. A live SQL probe produced 50 ticket debits and zero entry rows. The current working tree changes to the tournament ID and checks registration errors. A targeted current test passes against the memory store. PostgreSQL verification has not been run on that change.

2. **Failed admission can leave a player charged or registered without admission.** The original snapshot charged before room admission. The current working tree adds refund attempts and a narrow test covers a registration failure. Refund errors are ignored. Registration still occurs before target.Join, so a later join failure can leave an entry without an admitted player. A database outage or retry can still leave incorrect state.

3. **Daily and season rewards can be permanently lost.** Both flows mark the claim before currency credit succeeds. Injected store failure returned an error, but retry returned already claimed and awarded zero currency. This remains in current changes reviewed.

4. **Bait crafting can remove ingredients when recipe persistence fails.** The reproduction consumed four ingredients, returned a deadline error and did not create the expected recipe. Use an atomic transaction or durable compensation.

### P1 — high priority

- PostgreSQL rejects five valid fishing outcomes and omits catch species name. This breaks fishing history and later records.
- Hall of Fame SQL references missing catch columns. PostgreSQL logs an error at startup and the service leaves placeholder rankings.
- Repeated ingredient purchases duplicated inventory in both stores in the audited snapshot. A current change adds replay handling and the current memory regression test passes. SQL and concurrent retry verification remain.
- A seven-day VIP purchase can shorten a longer active pass by 23 days. Expired VIP profiles can still receive VIP rewards. Repeated verified order handling also changes expiry for the same order.
- Two season endpoints award separate tier-one rewards under conflicting season IDs. The client exposes one contract while both routes accept claims.
- The event button is enabled more than seven hours before the advertised start. Clicking it immediately joins a regular tournament room and charges a ticket.
- Client reconnect and leave flows can retain fight state or show a stale online player without a resume action.
- Client mutation handlers can display success for empty HTTP 200 responses. A 401 can discard a request and give no user-facing result.
- The tested 49-remote scene misses a 30 FPS target by a wide margin on the review desktop.
- Release-readiness documentation claims 1,000 concurrent users, zero dropped frames and full reconnect recovery. The available runs reached 200 memory-backed users and 50 SQL-backed users, while tests reproduced critical settlement failures.

## 5. Complete bug report

Locations refer to the audited source snapshot unless marked as a current-tree observation. Reproduction steps use local fixtures or existing client flows. No production account or service was used.

### B01 — Tournament ticket charged with no PostgreSQL entry

- **Severity and status** P0 confirmed in the audited snapshot. A likely correction is present in the current tree and has a passing memory-store test.
- **Location and cause** backend/internal/matchmaking/manager.go:279–296,343–356,545–565 passed the room identifier to RegisterTournamentEntry. backend/internal/database/postgres_gameplay.go:551–564 expects a tournament UUID. The manager ignored the registration error.
- **Reproduction** Run the 50-player tournament load against fresh PostgreSQL and inspect tournament entries and ticket ledger rows.
- **Expected** Each successful entrant has one tournament entry and one ticket debit.
- **Actual** The audited run recorded 50 ticket debits and zero entry rows. PostgreSQL logged invalid UUID conversion.
- **Impact** Players pay without entering. Tournament standings and awards omit them.
- **Recommendation** Use the room’s authoritative tournament UUID. Make debit and entry creation idempotent and recoverable. Validate database outcomes before returning a successful join.
- **Regression** Test concurrent retries and SQL success, duplicate, failed registration and failure-after-debit cases. Verify exactly one entry and one debit or a full refund.

### B02 — Ticket debit and room admission can diverge

- **Severity and status** P0 in the audited snapshot. The current tree adds compensation and passes a targeted registration-failure test. Join failure and SQL cases remain unverified.
- **Location and cause** backend/internal/matchmaking/manager.go:537–566 charged before target.Join. Room capacity is enforced in backend/internal/room/actions.go:35–71. The later change ignores errors from refund mutations and inserts the tournament entry before room admission.
- **Reproduction** Join a full tournament room or inject a store failure after debit. The earlier memory probe reproduced a full-room balance change from three tickets to two.
- **Expected** A failed join leaves no entry and no debit.
- **Actual** The snapshot charged before admission rejection. Current compensation can restore currency while retaining an entry. A failed refund can leave the debit.
- **Impact** A player can lose access or currency. Retrying may encounter a duplicate entry.
- **Recommendation** Reserve and commit the entry only with successful admission. Use a transaction or durable operation state with idempotent refund and cleanup.
- **Regression** Test full room, duplicate request, crash between debit and entry, crash between entry and join, refund outage and retry against PostgreSQL.

### B03 — Retention claim commits before reward credit

- **Severity** P0.
- **Location and cause** backend/internal/economy/retention.go:179–184,330–354,417–437,484–504. The claim marker is persisted before currency mutation. A later currency error does not clear the marker.
- **Reproduction** Inject failure into daily check-in or season-tier currency credit, then retry the claim.
- **Expected** Failed claim stays retryable or reward and claim commit atomically.
- **Actual** Daily retry says it was already claimed with zero gold. Season claim returned HTTP 500 once, then HTTP 409 with zero gold.
- **Impact** Permanently lost rewards and support disputes.
- **Recommendation** Store claim and reward in one transaction, or add a durable pending state and reconcile until the idempotent currency mutation succeeds.
- **Regression** Inject failure before write, after commit but before response, and during retry. Confirm one reward and one claim.

### B04 — Crafting consumes ingredients on recipe persistence failure

- **Severity** P0.
- **Location and cause** backend/internal/inventory/inventory.go:507–574. Ingredient deductions and recipe persistence are separate operations.
- **Reproduction** Fail recipe persistence after ingredient mutation using a local fault-injection store.
- **Expected** Craft commits both changes or leaves ingredients unchanged.
- **Actual** The method returned a deadline error after reducing ingredient count by four.
- **Impact** Player inventory loss with no crafted bait.
- **Recommendation** Use one storage transaction for ingredients and recipe. Otherwise record a durable operation and compensate safely.
- **Regression** Add memory and PostgreSQL fault tests for each write boundary and concurrent duplicate craft requests.

### B05 — Unknown guest recovery creates replacement account

- **Severity** P1, with account access consequences.
- **Location and cause** backend/internal/auth/service.go:134–201 and client/scripts/auth/AuthenticationManager.gd:53–69,218–228. A missing guest-device lookup falls through to guest creation. The client persists returned credentials over existing local values.
- **Reproduction** Submit a validly shaped but unknown guest recovery identity through local auth test.
- **Expected** Recovery failure preserves local credentials and explains that the account could not be found.
- **Actual** Backend created and returned a new account identity. Probe confirmed replacement account creation. It did not establish deletion of the original account.
- **Impact** Existing progress can become inaccessible from that device and credentials can be overwritten.
- **Recommendation** Distinguish first-time creation from recovery. Require explicit intent before replacing credentials. Provide account-link and recovery options.
- **Regression** Test unknown, malformed, expired, correct and mismatched recovery credentials. Confirm old credentials are preserved on errors.

### B06 — Repeated ingredient purchase grants extra inventory

- **Severity and status** P1 confirmed in audited snapshot. Current tree adds replay handling and a current memory regression test passes.
- **Location and cause** backend/internal/shop/catalog.go:185–194, backend/internal/database/memory_store.go:306, backend/internal/database/postgres_store.go:318–338. Currency debit was idempotent while inventory increment ran again.
- **Reproduction** Submit same BuyBaitIngredient request repeatedly with one idempotency key.
- **Expected** One charge and one grant.
- **Actual** Audited stores granted requested quantity again. Eight concurrent memory retries returned eight grants for 50 gold.
- **Impact** Inventory inflation and exploitable economy differences.
- **Recommendation** Current code skips grant on replay. Extend with transaction-bound operation records and return original purchase result.
- **Regression** Current test covers repeated memory requests. Add PostgreSQL and concurrent retries, plus failure between debit and grant.

### B07 — VIP duration shortens and expiry checks are incomplete

- **Severity** P1.
- **Location and cause** backend/internal/shop/catalog.go:239–245, backend/internal/database/postgres_store.go:318–338, backend/internal/server/handlers_gameplay.go:769,812, and backend/internal/room/fishing_actions.go:1122–1123. New VIP expiry is computed from now instead of the later of now and current expiry. Some rewards inspect VIPTier without checking VIPExpiresAt.
- **Reproduction** Apply a 30-day pass, then a seven-day pass. After expiry, attempt VIP-only claim.
- **Expected** Renewal adds duration to current future expiry. Expired membership receives no VIP benefit.
- **Actual** Seven-day purchase reduced remaining duration by 23 days. Expired profile can pass checks based on positive tier.
- **Impact** Paid progression loss and expired benefit access.
- **Recommendation** Base extensions on max of now and current expiry. Centralize an active-membership check.
- **Regression** Test 30 then 7, 7 then 30, expired renewal, expiry boundary and rewards after expiry.

### B08 — Two season claim APIs award tier one twice

- **Severity** P1.
- **Location and cause** backend/internal/economy/retention.go:42–52,226–256,460 and backend/internal/server/http.go:215–217, backend/internal/server/handlers_gameplay.go:645–663,709–777,784–871. Two season definitions use different IDs and rewards. Claim records do not share a canonical tier key.
- **Reproduction** Claim tier one through both authenticated local endpoints.
- **Expected** One product-defined season claim and one tier reward.
- **Actual** Both endpoints accepted the claim in each store adapter and awarded combined 350 gold in test.
- **Impact** Duplicate rewards and unclear season progression.
- **Recommendation** Confirm intended season contract. Expose one canonical service and durable unique claim key across routes.
- **Regression** Claim each route in both orders and concurrently. Verify one accepted reward.

### B09 — Future event button joins immediately

- **Severity** P1.
- **Location and cause** client/scripts/ui/UIManager.gd:1967–1971,2368–2392,2487–2508, client/scripts/room/RoomManager.gd:199–208, backend/internal/tournament/schedule.go:44–55, backend/internal/matchmaking/manager.go:264–300,362–398, backend/internal/websocket/gateway.go:788–799. The button invokes ordinary tournament join without validating start time.
- **Reproduction** Open an upcoming event in local live session and click Join.
- **Expected** Action is disabled until start or queues the player for that event.
- **Actual** Button was enabled with 7 hours 16 minutes remaining. It entered a regular tournament and reduced tickets after refresh.
- **Impact** Unexpected charge and wrong event participation.
- **Recommendation** Bind action to event ID and enforce schedule on server. Return ticket update after successful debit.
- **Regression** Test before start, at start, after end, timezone boundaries, duplicate taps and changed schedule response.

### B10 — PostgreSQL rejects valid fishing outcomes

- **Severity** P1.
- **Location and cause** backend/internal/database/postgres_gameplay.go:390–426,497–516, backend/migrations/000001_initial_schema.up.sql:233–260, backend/internal/room/fishing_actions.go:935–949,1296–1316. SQL outcome constraints omit valid values from room logic. Species name is not inserted into the queried catch-history model.
- **Reproduction** Run selected TestStore/History checks against fresh PostgreSQL schema.
- **Expected** Valid outcomes and caught species persist and read back.
- **Actual** Five outcomes failed SQL check constraint. A valid catch read back with empty hook and species fields.
- **Impact** Incomplete records, inaccurate history and ranking gaps.
- **Recommendation** Align schema constraints and write models with authoritative outcome enum. Persist and select species identifier or name from same source.
- **Regression** Insert and read every outcome, with and without species, in PostgreSQL.

### B11 — Hall of Fame query fails at startup

- **Severity** P1.
- **Location and cause** backend/internal/database/postgres_gameplay.go:950–975, backend/internal/matchmaking/manager.go:87–95, backend/internal/leaderboard/leaderboard.go:60–71, backend/internal/server/handlers_gameplay.go:58–65. Query references cr.species_name and cr.is_valid_catch, absent from SQL table.
- **Reproduction** Start backend against migrated PostgreSQL schema and inspect logs and Hall of Fame response.
- **Expected** Query returns verified records or clean empty result.
- **Actual** PostgreSQL reports missing columns. Manager initialization leaves placeholder leaders.
- **Impact** Public rankings are inaccurate and startup logs show recurring database failures.
- **Recommendation** Query existing schema columns and join history records for species. Remove placeholders from production responses.
- **Regression** Startup and empty or populated leaderboard SQL integration tests.

### B12 — Recipe history loses ingredient count after SQL reload

- **Severity** P1.
- **Location and cause** backend/internal/inventory/inventory.go:407–442, backend/internal/database/postgres_gameplay.go:268–289, backend/internal/database/memory_gameplay.go:261–269, backend/migrations/000001_initial_schema.up.sql:148. Recipe conflict handling keys by recipe name and fallback reconstruction supplies a different count.
- **Reproduction** Save recipe with three ingredients, load with fresh store instance and compare details.
- **Expected** Saved recipe definition remains stable across reads and restarts.
- **Actual** SQL reload reported one ingredient while memory retained three.
- **Impact** Displayed recipe and later crafting can disagree.
- **Recommendation** Persist canonical recipe payload or normalized ingredient rows. Key by owner and stable recipe ID. Remove guessed defaults.
- **Regression** Round-trip multiple recipes with identical names and different ingredients through both stores.

### B13 — Tournament finalization and reward delivery are not durable

- **Severity** P1.
- **Location and cause** backend/internal/room/room.go:310–324,632–675,713–743, backend/internal/room/fishing_actions.go:1319–1353, backend/internal/database/memory_gameplay.go:470–483. Room lifecycle does not reliably remove expired rooms. Repeated finalization can increment wins twice. Snapshot payout errors were ignored.
- **Reproduction** Let tournament expire with no participants and inspect listing. Finalize twice for one result. Inject prize write failure.
- **Expected** Expired rooms close once and every player gets at most one durable award.
- **Actual** Zero-player tournament stayed listed as ENDING after timer reached zero. Duplicate finalization produced two wins. Current tree adds payout retries, but ambiguous commit and retry exhaustion need tests.
- **Impact** Stale rooms, duplicate wins or missing prizes.
- **Recommendation** Make close and award records idempotent by tournament and player. Persist retry state outside process memory and remove closed rooms from matchmaking.
- **Regression** Test empty expiry, restart during finalization, commit-then-timeout, duplicate close and prolonged storage outage.

### B14 — Catch accounting can partially commit

- **Severity and status** P1 risk with high impact. Fault injection not run end to end.
- **Location and cause** backend/internal/room/fishing_actions.go:845–934,959–1008. Wear, stock deduction, currency and valid-catch updates cross separate store calls. Some later errors are ignored.
- **Reproduction** Inject storage failure at each write after fish is hooked in local room test.
- **Expected** Catch state, inventory, currency and leaderboard records commit consistently.
- **Actual** Static inspection shows partial writes can leave wear and stock changed without a complete catch record.
- **Impact** Divergent data and unfair scores.
- **Recommendation** Define one durable catch event and apply related mutations transactionally or through idempotent outbox.
- **Regression** Failure at each write boundary and duplicate catch messages against SQL.

### B15 — Client retains fight and lobby state after leave or reconnect

- **Severity** P1.
- **Location and cause** client/scripts/room/RoomManager.gd:362–373, client/scripts/ui/UIManager.gd:2296–2317, client/scripts/fishing/FightController.gd:65–137, client/scripts/fishing/FishingController.gd:133–149. Leave does not reset all fight flags. Authenticated reconnect does not restore usable room or clear stale mapping.
- **Reproduction** Inject leave during fight, then authenticate after socket drops.
- **Expected** Leave clears local fight state. Reconnect resumes room or returns to lobby with fresh state.
- **Actual** After leave, is_fighting and can_land remained true with retained fish ID. Reconnect showed stale room state with no reconnect action.
- **Impact** Stuck controls, phantom catch state and blocked matchmaking.
- **Recommendation** Centralize room transition cleanup and implement explicit resume token flow. Clear state on failed resume.
- **Regression** Test leave, socket loss, background, auth refresh, full room, server restart and successful resume.

### B16 — Client reports success for empty responses and hides auth failure

- **Severity** P1.
- **Location and cause** client/scripts/auth/AuthenticationManager.gd:177–238, client/scripts/economy/InventoryController.gd:361–377,413–449, client/scripts/network/NetworkManager.gd:154–169. Mutation callbacks accept empty HTTP 200 as success. The 401 path clears an in-flight request without useful retry or feedback.
- **Reproduction** Feed empty HTTP 200 body to inventory mutation callback, then send 401 with outstanding request.
- **Expected** Validate response shape and show clear error or authenticated retry.
- **Actual** Empty 200 displays server success. A 401 loses pending action with no feedback.
- **Impact** UI can diverge from server and users can lose actions.
- **Recommendation** Validate typed response models and treat auth refresh as request lifecycle with bounded retry and visible failure.
- **Regression** Test empty, malformed, 401, 429, 5xx, timeout, reconnect and duplicate response cases.

### B17 — Advertised avatar cosmetics have no corresponding meshes

- **Severity** P1 for purchase correctness, P2 for visuals.
- **Location and cause** client/scripts/player/HumanoidAnglerVisual.gd:199–202,595–600,665–672 expects hat, bucket and glasses meshes. Inspected humanoid GLB contains a cap and eyelid mesh but no bucket or glasses nodes. QA reports missing cosmetic meshes.
- **Reproduction** Equip each listed cosmetic on local avatar and capture character.
- **Expected** Purchased cosmetics render with correct ownership and preview.
- **Actual** Tested visual had no peci, bucket or glasses mesh. Only fallback face lids were present.
- **Impact** Store previews and owned cosmetics do not match rendered result.
- **Recommendation** Add required meshes and exports or remove unsupported items from catalog and preview. Verify imported assets with automated node checks.
- **Regression** Render local and remote avatars with each cosmetic and graphics settings.

### B18 — Regional leaderboard ranking rule is inconsistent

- **Severity and status** P2, product rule needs confirmation.
- **Location and cause** backend/internal/leaderboard/leaderboard.go:146–175,227–240.
- **Reproduction** Submit 4 kg catch at station 3 and 1 kg catch at station 40 to test store.
- **Expected** Specification should define regional, per-station or top-catch ranking.
- **Actual** One test query returned no station-3 result and a 5 kg combined result at station 40.
- **Impact** Local records can appear under unexpected station.
- **Recommendation** Confirm and document ranking rule, then make memory and SQL queries match.
- **Regression** Equivalent station fixtures through both stores, including ties and deleted players.

### B19 — Clan deletion leaves stale member count

- **Severity** P2.
- **Location and cause** backend/internal/database/postgres_gameplay.go:716–729,1019–1028 and backend/internal/database/memory_gameplay.go:601–619.
- **Reproduction** Have last clan member leave and read clan list.
- **Expected** Empty clan is deleted or count becomes zero according to product rules.
- **Actual** Memory and SQL checks left clan count at one after final membership was removed.
- **Impact** Stale clan listings and membership information.
- **Recommendation** Update membership and count in one transaction, then delete or retain empty clan consistently.
- **Regression** Last-member leave, concurrent leave, leader transfer and rejoin through both stores.

### B20 — Release-readiness documentation overstates verification

- **Severity** P1.
- **Location and cause** docs/PRODUCTION_READINESS.md:3,38,53 and docs/ENGINEERING_AUDIT.md:13–24,85–89. The readiness page labels 1,000 concurrent users, zero dropped frames and 100% reconnect recovery as verified. Its cited benchmark section says those loads used MemoryStore and MemoryCoordinator and calls for live PostgreSQL and Redis tests. The current evidence has 200 memory-backed users and 50 SQL-backed users. The same documentation has stale asset and module counts.
- **Reproduction** Compare published readiness claims with load logs, current asset inventory and database results in this report.
- **Expected** Release claims identify date, environment, workload and evidence. Planned checks are labeled as planned.
- **Actual** The page presents unmeasured production outcomes as done while the audit reproduces P0 economy and tournament failures.
- **Impact** Team and release decision-makers can incorrectly treat the product as safe for beta or commercial launch.
- **Recommendation** Update readiness claims to the measured scope, link test artifacts and label remaining work. Regenerate repository counts.
- **Regression** Require an evidence link, date, environment and workload for every release-gate claim. Reconcile the readiness page against CI and load artifacts before each release.

## 6. Feature audit

| Feature | Expected behavior | Actual behavior | Status | Defect | Severity | Recommendation |
|---|---|---|---|---|---|---|
| Guest authentication | Create or recover same guest identity safely | New guest and refresh work. Unknown recovery can create replacement identity | PARTIAL | B05 | P1 | Separate create and recover operations and preserve prior credentials |
| Google sign-in | Verify ID token audience and link right account | Code and local verifier tests exist. Production client and audience config unverified | UNVERIFIED | Risk S02 | P1 | Validate audience and test Android production login |
| Profile | Return correct owner data and safe public fields | Auth route exists. Public response contains profile and recent achievements. Privacy policy absent | PARTIAL | Risk S05 | P2 | Define public fields and consent |
| Main pond and fishing | Cast, bite, fight, catch and persist records | Scene, local join and scripted gameplay tests pass. SQL history mismatch and partial writes remain | PARTIAL | B10, B14 | P1 | Align schema and make catch writes atomic |
| Quick play and room join | Join valid room once with correct state | Routes and local tests work. Admission and payment can diverge | PARTIAL | B02 | P0 | Add durable admission and debit recovery |
| Tournament entry | One debit and entry per admitted player | SQL snapshot had 50 debits and zero entries. Current UUID change has memory test only | FAIL | B01, B02 | P0 | Verify with PostgreSQL and retry cases |
| Tournament lifecycle | Start and close on schedule, pay once | Expired empty room stayed listed. Retry code changed after baseline | PARTIAL | B13 | P1 | Make close and payout durable and idempotent |
| Shop equipment | Charge once and grant one item | General shop tests pass. Retry edge cases need database coverage | PARTIAL | — | P2 | Add transaction and replay tests |
| Bait ingredient shop | One debit and one inventory grant | Snapshot repeated purchase duplicated stock. Current replay fix passes memory test | PARTIAL | B06 | P1 | Run SQL and concurrent retries |
| Bait crafting | Consume inputs and persist one recipe | Normal flow works. Fault injection loses ingredients on recipe write failure | FAIL | B04 | P0 | Make recipe and ingredient mutation atomic |
| VIP pass | Purchase and extend active membership | Duration can shorten. Expired tier may still unlock rewards | FAIL | B07 | P1 | Fix extension and expiry checks |
| Daily and season rewards | One durable reward per valid claim | Claim fault paths lose rewards. Two season APIs can grant the same tier | FAIL | B03, B08 | P0 / P1 | Unify transaction and claim keys |
| Friends and clans | Request, accept, block, invite and leave consistently | Normal lifecycle tests pass. Clan count remains stale after final leave | PARTIAL | B19, risk S06 | P2 | Check authorization and update membership atomically |
| Lobby and schedule | Show schedule and accurate join actions | Screens render. Future event joins ordinary tournament immediately | FAIL | B09 | P1 | Enforce event schedule on server |
| Reconnect | Resume or return cleanly to lobby | Server reconnect tests exist. Injected client retains stale room and fight data | FAIL | B15 | P1 | Add cleanup and end-to-end resume |
| Chat and moderation | Deliver, limit and report messages safely | Whitelist and moderation tests pass. Mobile keyboard and offline UX untested | PARTIAL | — | P2 | Test reconnect, moderation UI and mobile input |
| Settings and localization | Consistent controls and complete translated text | Five locale files load. English gameplay HUD retains Indonesian strings | PARTIAL | UX-04 | P2 | Localize all player-facing strings |
| Ads and billing | Native purchase, server verification and acknowledgement | Server verifier tests exist. Native Android store and ad flows were unavailable | UNVERIFIED | Risk S03 | P1 | Verify test purchase and server callback |
| Android release build | Produce signed installable AAB at supported target | Pack export works. AAB export failed in isolated profile. Local APKs are debug builds | PARTIAL | R01 | P1 | Pin export tooling and verify signed AAB |
| Backend tests | Reproducible race-clean integration tests | Builds and race tests pass. Current run had no database URLs | PARTIAL | — | P1 | Re-run current code with clean PostgreSQL and Redis |
| Migrations | Upgrade and rollback safely | Eight migrations apply and reverse on empty schema. No populated rollback or restore rehearsal | PARTIAL | — | P1 | Test upgrade and backup restore with retained data |
| Account deletion and privacy | Explain and remove stored data | No account deletion route or policy found | NOT IMPLEMENTED | Risk S07 | P1 | Add in-app and web deletion flow and disclosures |
| Release documentation | Report verified test evidence and current limits | Production page claims 1,000 CCU and complete recovery while available evidence is smaller and critical failures reproduce | FAIL | B20 | P1 | Correct claims and link dated evidence |

## 7. UI/UX review

Twenty-seven screenshots cover locales, lobby, pond, bait mixing, staged fight and weigh-in, shop, progression, species guide, settings, rank, chat, social, quests and station map. The capture script drives some screens and controller state directly. Some late frames show a dark overlay because the script hides the rules panel without closing its backdrop. They show rendering, not proof of a normal navigation defect. See image links in evidence.md.

### Login and onboarding

Login is visually coherent and offers guest entry. Splash displays connection language before authentication completes and holds startup for at least 1.85 seconds. Make loading reflect actual work, add a clear first-session path and separate guest recovery from account creation.

### Lobby and event selection

The lobby contains room information, venue thumbnails, multiple tournament and shop actions, currency and navigation controls. At tested 1280×720 and tablet-like layouts, the top area competes with venue cards and the right panel runs close to the upper edge. Reduce competing primary actions, clarify selected venue and next step, and show ticket changes immediately after a join.

Event cards need a disabled or queue state before the scheduled start. A live click currently charges and joins a regular tournament. This is both a flow defect and a presentation problem.

### Fishing HUD and pond

The screen combines weather, currency, coaching, fishing controls, station and fight information. In the 49-player frame, coach text overlaps currency and weather. Two bait buttons are difficult to distinguish. Strike, rod and danger alerts can stack. Keep one primary action visible, collapse secondary information and reserve a consistent position for critical warnings.

Some English HUD views retain Indonesian text such as Pelampung and Tengah. Localize visible strings and test text expansion in Portuguese and Thai.

### Bait mixing and fight

Ingredient selection is understandable but the ten-ingredient list requires scrolling and presents dense options. Show quantity and cost together, group ingredients and confirm before spending. Fight screen can stack rod-snap and danger warnings. Use one prioritized warning state with an accessible summary.

### Shop, progression and cosmetics

Shop and progression have useful categories, but card density and currency affordances need clearer purchase confirmation and error states. Do not advertise cosmetics without rendered meshes. Add an equipped preview matching the actual local and remote avatar.

### Social, rank and station map

Social and standings are legible in captures. Chat and invite errors need visible retry feedback. Station map is small relative to other controls. Increase target size and provide text alternative.

### Settings, accessibility and input

Settings controls are narrow in tablet capture. Increase touch targets to Android guidance of 48 dp, maintain contrast and test screen reader labels. See [Android touch target guidance](https://developer.android.com/develop/ui/compose/accessibility/api-defaults). Physical keyboard behavior, safe areas, rotation, haptics, audio focus, low vision and TalkBack were not verified. Complete these checks before beta.

## 8. Performance and resources

### Measured client results

Rendered tests used Godot 4.5.1 Compatibility on Apple M3 at 1280×720 with 60 FPS cap and dummy audio. Remote players were synthetic stationary scene instances with active rods and bobbers. They did not connect through multiplayer. Results are repeatable scene-cost samples, not device acceptance tests.

| Local plus remote scene | Average FPS | p95 frame time | p99 frame time | Draw calls | Approx process memory | Approx VRAM |
|---|---:|---:|---:|---:|---:|---:|
| 1 local | 51.8 | 24.4 ms | 31.0 ms | 488 | 371 MB | 137 MB |
| 1 local + 9 remote | 59.8 | 17.9 ms | 21.1 ms | 493 | 378 MB | 145 MB |
| 1 local + 24 remote | 38.0 | 29.2 ms | 31.2 ms | 574 | 389 MB | 158 MB |
| 1 local + 49 remote | 6.9 | 146.7 ms | 164.1 ms | 1,177 | 408 MB | 180 MB |

Adding 49 remote visuals caused a 734 ms first-frame pause in one run. A separate single-step fixture measured 1,044 ms for creation. After leaving practice, measured nodes dropped from 3,968 to about 1,566 and process memory from about 408 MB to 373 MB. This shows a large transient crowd cost. It does not establish a leak.

Solo scene averaged about 52 FPS at Low and 55 at Medium. High averaged about 36 FPS with 62 ms p95. Presets need a documented device target and low-end defaults.

### Backend load sample

The local harness ran one 50-player and one four-room 200-player memory configuration, plus two 50-player SQL-backed configurations. All joins and reconnects completed, with zero protocol errors and zero queue drops in recorded runs. HTTP auth p95 ranged from about 3.1 to 56.1 ms. WebSocket p99 ranged from about 0.23 to 1.50 ms. SQL figures are local and exclude Internet latency. CPU and heap values are single samples, not sustained peaks. Full values are in evidence.md.

SQL totals exposed B01. Successful transport and low local latency do not establish correct tournament settlement.

### Assets and next measurements

Asset inventory contains 66 PNGs totaling 83.8 MB source, 26 WAVs totaling about 50.4 seconds and 24 GLBs with about 56,746 triangles across inspected models. Decoded RGBA8 texture memory is about 80 MB before renderer overhead. The crowd sample’s Godot texture allocation was about 125 MB.

The client uses MultiMesh for pond fixtures and a splash pool. Remote player controllers instantiate each character and update visible rig objects. Water shader uses two 8-ring calculations. Profile these paths. Crowd results point first to per-player scene and draw overhead.

Targets and tools

- Hold 30 FPS on target low-end device with p95 below 33 ms in a full representative pond.
- Hold 60 FPS on a mid-range device where thermals allow, with p95 below 16.7 ms.
- Measure startup from process launch, time to login and time to playable frame separately.
- Profile 1, 10, 25 and 50 remote players on low, mid and high Android devices. Record frame pacing, CPU, GPU, memory, battery and a 20-minute thermal run.
- Use Android Perfetto and Android GPU Inspector, plus Xcode Instruments. Capture real skinned characters, fish, water, shadows, text and network snapshots.
- Record server p50, p95 and p99, allocation and heap profiles, database pool waits and room tick lateness. Current room tick counters measure timestamp gaps, not full processing latency.

## 9. Security and privacy

This is a static and local-test review. No external target was scanned and no production credentials were used. Findings below are source-level risks requiring focused security tests.

### S01 — Production configuration can silently use volatile storage

backend/cmd/server/main.go:31–93 can construct a memory-backed store when database configuration is absent. Restart then loses user state. docker-compose.yml:53–63 and deployment sample need a production fail-fast policy for missing database, Redis and signing values.

**Risk** P1 data loss from deployment mistake.  
**Mitigation** Require explicit production mode, reject missing durable storage, validate secret strength and expose only reverse proxy publicly.  
**Verification** Start production mode with each required setting omitted and confirm startup fails before accepting traffic.

### S02 — Google audience configuration can be permissive when absent

backend/internal/auth/service.go:56–93 needs configured audience to enforce intended Android client identity. Source path accepts conditional configuration. Production client ID was not verified.

**Risk** P1 account-linking and identity validation weakness if production lacks expected audience.  
**Mitigation** Fail closed when Google sign-in is enabled without audience.  
**Verification** Test valid tokens for configured audiences and reject wrong, missing and expired audiences.

### S03 — Billing and rewarded-ad paths are unverified

client/scripts/economy/InventoryController.gd:75–99,183–202, backend/internal/server/http.go:94–99 and backend/internal/shop/monetization.go:438–475,523–646 contain verification logic. Godot Android build did not establish working Play Billing and AdMob integration. A same-order VIP renewal path was reproduced in server tests.

**Risk** P1 fraudulent or missing purchase fulfillment and incorrect repeat-order behavior.  
**Mitigation** Use server-verified purchases, bind owner and product, acknowledge or consume purchase, and make fulfillment idempotent. Verify ad callback signature and transaction identity before benefit.  
**Verification** Use Play license testers and AdMob test inventory. Exercise duplicate callbacks and replay, then inspect durable ledger rows.

### S04 — Guest credentials and social token handling need secure storage

client/scripts/auth/AuthenticationManager.gd:35–43,153–174,218–228 persists guest secret and refresh material in local config. client/scripts/ui/UIManager.gd:1648–1702,2163–2174 and client/scripts/ui/SocialShopModal.gd:2088–2097 handle social login input. One social token field is not masked. Keystore integration and log redaction were not verified.

**Risk** P1 account takeover from shared or compromised device.  
**Mitigation** Store secrets in Android Keystore-backed storage. Mask token input, avoid token logs and clear one-time pasted values.  
**Verification** Inspect release storage, backups, crash logs and UI masking on device.

### S05 — Public profile needs an explicit privacy boundary

backend/internal/server/handlers_gameplay.go:22–40 returns profile and recent achievement information publicly. Allowed fields, privacy controls and retention policy are undocumented.

**Risk** P2 unwanted exposure of activity and profile details.  
**Mitigation** Define public fields, user controls and retention.  
**Verification** Test anonymous access to each field and verify removal.

### S06 — Friend and room invitation authorization needs tests

backend/internal/friends/friends.go:56–69,90–99, backend/internal/database/postgres_gameplay.go:592–620 and backend/internal/server/handlers_gameplay.go:402–443 need tests for accept-without-pending, block enforcement and invite membership. Some block lookup errors are ignored.

**Risk** P1 unauthorized friend or room access if stale or failed block checks are treated as permission.  
**Mitigation** Require accepted invite and clear authorization decision for every operation. Return errors when dependency lookups fail.  
**Verification** Test blocked, pending, expired and forged invite paths across both stores.

### S07 — Account deletion and disclosure evidence are absent

Route inventory contains no account deletion endpoint. No privacy policy or verified Data Safety declaration was found in repository. Google Play requires in-app deletion and external web request path for eligible apps. Current Play target guidance requires API 36 for new apps and updates from 31 August 2026, with extension to 1 November 2026. That extension date has passed. See [Google Play target API requirements](https://support.google.com/googleplay/android-developer/answer/11926878?hl=en) and [account deletion requirements](https://support.google.com/googleplay/android-developer/answer/13327111?hl=en).

**Risk** P1 privacy and release compliance.  
**Mitigation** Implement user-visible deletion, define linked data retention and publish accurate disclosures.  
**Verification** Confirm deletion across PostgreSQL, Redis, backups, analytics and support systems. Validate Play Console declarations against observed SDK behavior.

### Other controls reviewed

API uses authenticated route wrappers and WebSocket message allowlists. Request bodies have size limits and token buckets exist. backend/internal/server/http.go:499–557 derives rate-limit identity from direct remote address, so reverse-proxy forwarding needs deliberate trusted-proxy policy. backend/internal/server/http.go:333–335 can return wrapped low-level errors. Review for information disclosure.

Android manifest checks and sampled APK inspection did not show an obvious exported private provider. Local APKs had network permissions and debug build identifiers. This is not a complete manifest, backup, deep-link, WebView or component audit.

No govulncheck advisory scan was available. Module verification, build and vet passed. That establishes checksums and compile checks, not absence of vulnerabilities. See [OWASP MASVS storage controls](https://mas.owasp.org/MASVS/controls/MASVS-STORAGE-1/) and [Secrets Management Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Secrets_Management_Cheat_Sheet.html).

## 10. Architecture and maintainability

### Strengths

- Backend domains are divided into auth, economy, fishing, inventory, matchmaking, room, shop, tournament, server and websocket packages.
- Store interfaces permit memory and PostgreSQL implementations and deterministic tests.
- Auth middleware and server-side message validation are explicit.
- Client uses autoloaded service controllers and separate UI, room, fishing and visual scripts.
- Migrations are sequential and apply to a clean schema.

### Main maintenance risks

- Important operations span service state, in-memory maps, SQL and separate currency mutations. Retry semantics are difficult to reason about.
- Season and retention claims are duplicated across endpoint paths with separate state and reward contracts.
- Persistence and broadcast errors are sometimes ignored, making partial writes hard to distinguish from success.
- Redis presence and room routing are process-centered. Presence expires, and another server process does not automatically provide durable room ownership or routing. Define a single-process deployment limit or distributed room directory. backend/Dockerfile:10–13 forces linux/arm64, which can make amd64 deployments rely on emulation or fail.
- Fallback reconstruction in inventory makes persisted content ambiguous.
- Documentation asset counts are stale and should be generated from repository.

Prefer a small transaction and idempotency layer for currency, inventory, tournament admission, catch settlement and reward claims. Add durable operation records and reconciliation. Avoid broad rewrite before data contracts and critical boundaries are covered.

## 11. Testing and verification

### Completed checks

- Module verification, go vet and go build passed on audited snapshot.
- Baseline race-enabled Go run passed 44 reported tests with one live integration path and reported 73.0% statement coverage across internal packages, 5,936 of 8,137 statements. Per-package values are in coverage.csv. Coverage does not establish correctness of untested boundaries.
- Eight SQL migrations applied to fresh PostgreSQL 16.10 schema. Reversing all eight on an empty disposable schema left zero public tables, then all eight reapplied cleanly. This did not test rollback with user data.
- Local Redis 7.4.12 and PostgreSQL tests ran in isolation. No production services were contacted.
- Four load runs exercised 50 memory, 200 memory, 50 PostgreSQL public and 50 PostgreSQL tournament clients. Transport results were clean. SQL totals exposed tournament entry failures.
- Godot 4.5.1 clean import completed. Five timed project scene starts reached Main. Local guest and room session rendered. Existing upgrade, angler and live QA scripts ran.
- Android export-pack produced client pack. Existing APKs were inspected for size, target, debug state, signing, alignment and native library alignment.
- Temporary fault tests reproduced B03, B04, B05, B06, B07, B08, B12, B13, B18 and B19. PostgreSQL tests reproduced B01, B06–B12 and B19. Test sources and commands are in fixtures.md.

### Current working-tree check after snapshot

Final check found eight additional modifications to already dirty files and one new test file compared with captured baseline. The modified files are backend/internal/database/memory_store.go, backend/internal/database/models.go, backend/internal/database/postgres_store.go, backend/internal/matchmaking/manager.go, backend/internal/room/fishing_actions.go, backend/internal/room/room.go, backend/internal/shop/catalog.go and client/scripts/ui/GraphicsSettingsManager.gd. The new file is backend/internal/server/audit_release_blockers_test.go. Current race-enabled full Go package run passed. Three new TestAuditBlocker tests also passed. The run had no database URLs configured, so it did not validate changed tournament behavior against PostgreSQL. Earlier full PostgreSQL run applies to prior snapshot.

Later code attempts to correct tournament UUID use, registration error handling, compensating refunds, payout retries and ingredient retry duplication. For payout goroutine, verify cancellation and retry exhaustion, durable retry after process exit and commit-then-timeout behavior. New tests exercise memory paths only.

### Godot and Android limits

- A headless threaded-loading check logged resource errors. Separate configured Main scene run loaded successfully, making this inconclusive as startup failure.
- Existing QA checks failed on three absent cosmetic meshes. Broad screenshot script directly changes controller state. Dark overlays in late captures are harness artifacts.
- Release AAB export failed in isolated profile because Godot 4.5.1 Android source template was missing and SDK/JDK paths were not configured. Existing local APKs do not replace signed AAB test. Sampled APKs are 45.37–47.97 MB debug builds with application ID id.galatama.visualqa and version 0.1.0, while the Godot project declares version 1.1.0. Sampled APKs report target API 36. The ignored local export preset declares target API 34 for APK and 35 for AAB, so the intended production artifact target needs correction and verification.
- No physical device, Play Billing test account, accessibility service, thermal run or production crash reporting configuration was available.

### Coverage gaps

Critical SQL failure cases, payout retry, real Android auth, guest recovery, account deletion, billing acknowledgement, schedule enforcement and mobile reconnect need direct tests. Existing tests heavily use in-memory stores and HTTP doubles. Add PostgreSQL contract tests for each money or ownership mutation and end-to-end client tests for event and reconnect state. Current GitHub Actions checks Go packages and selected client key counts, while Android export, Godot UI testing and signed artifact validation are absent.

## 12. Release readiness

**Decision: NOT READY.**

The application is ready for continued internal development and engineering test sessions with disposable data. It is not ready for public beta or production.

Release blockers include reproduced player-value loss, incorrect tournament settlement, inconsistent SQL history and Hall of Fame queries, unverified purchase integration, incomplete privacy and deletion evidence, unverified Android release export and severe crowd frame-time failures.

Before beta, complete P0 data integrity work, verify changed Go code against fresh PostgreSQL and Redis, fix other P1 business defects, and produce a signed Android AAB at current required target API. Test install and upgrade on real devices.

Before production, complete Play Billing and AdMob verification, account deletion and disclosures, device performance and accessibility testing, backup restoration, logging and crash monitoring, proxy and rate-limit policy, capacity planning and rollback rehearsal.

## 13. Prioritized action plan

Complexity uses S for a small localized change, M for one package or flow with database work, and L for cross-service or release work.

| Priority | Problem and root cause | Proposed work and affected files | Dependencies and risk | Verification |
|---|---|---|---|---|
| P0 | Tournament debit, registration and admission diverge across writes | Finish authoritative tournament UUID, recoverable entry and debit flow. matchmaking manager, room admission, database stores and migration | M. Current changes exist. Risk of double debit or ghost entry | Clean PostgreSQL tests for success, duplicate, join rejection, registration failure, crash and ambiguous commit |
| P0 | Daily and season reward markers can precede failed credit | Add atomic claim and reward or durable reconciliation. economy retention, database stores and migrations | M. Product must choose one season contract | Failure injection at each write boundary and SQL concurrent claim tests |
| P0 | Bait deduction can precede failed recipe save | Persist ingredients and recipe in one transaction. inventory service and database stores | M. Schema and legacy recipe compatibility | Rollback and concurrency tests in memory and PostgreSQL |
| P1 | VIP duration and expiry checks disagree | Fix renewal arithmetic, centralize active membership check. shop, profile and gameplay reward checks | S–M. Existing profile data may be stale | Boundary tests for renewal and expired rewards |
| P1 | Duplicate season claim contracts | Select canonical season ID and endpoint. retention, handlers, routes and client | M. Product reward contract | Dual-route and concurrent claim tests |
| P1 | SQL history and Hall of Fame schema mismatch | Align outcome enum, history writes and query columns. PostgreSQL gameplay store and migration | M. Existing rows may need migration | Full enum round-trip and startup query tests |
| P1 | Tournament close and payout retries are not durable | Use idempotent awards and finalization, persist retry work. room and database packages | L. Current retry goroutine is process-bound | Commit-then-timeout, restart and sustained outage tests |
| P1 | Event schedule action ignores event state | Pass event ID and validate start window in client and server | M. Define registration window | Client flow and backend boundary tests with fake clock |
| P1 | Reconnect and leave retain stale client state | Centralize room cleanup and resume in client and server | M. Requires resume contract | Disconnect, background, expiry and room-full scenarios |
| P1 | Client accepts empty response and hides 401 | Validate response bodies and centralize retry feedback. Auth, inventory and network managers | M. Avoid double submission | Empty, malformed, 401, 429, 5xx, timeout and duplicate response tests |
| P1 | Crowd misses frame budget | Profile and reduce per-remote character, rig and draw cost. RemotePlayerController, HumanoidAnglerVisual, PondArena and shaders | L. Art quality and visibility tradeoffs | Android profiles at 1, 10, 25 and 50 remotes |
| P1 | Android target, signing and billing unverified | Pin export template, configure release signing outside repository and verify target. Client export and CI | L. Requires Play Console and testers | Signed AAB, internal track, install, upgrade and purchase tests |
| P1 | Account deletion and disclosures absent | Build deletion route and UI, retention rules and web request page | L. Data mapping and policy | Verify deletion across stores, backups and third parties |
| P1 | Production can fall back to memory storage | Require durable configuration and fail production startup when absent. server and deployment config | S–M. Could expose invalid staging setups | Misconfiguration startup tests |
| P1 | Release documentation exceeds measured evidence | Correct readiness, concurrency, recovery and asset claims. docs/PRODUCTION_READINESS.md, docs/ENGINEERING_AUDIT.md and generated inventory | S. Requires agreement on release gates | Reconcile each claim with dated test artifact |
| P2 | Recipe changes after SQL reload | Normalize and version recipe data. Inventory models and migration | M. Preserve existing player recipes | Round-trip tests and migration fixtures |
| P2 | Profile and invitation boundaries need explicit rules | Define public fields and fail-closed dependency behavior. Handlers, friends and stores | M. Product privacy decision | Authorization matrix and error injection |
| P2 | Clan count and leaderboard rules inconsistent | Make membership count transactional and confirm ranking rule. Database and leaderboard | M. Ranking semantics require product input | Equivalent SQL and memory contract tests |
| P2 | UI crowding and incomplete localization | Rework action hierarchy, warning placement and key coverage. UI and locale files | M. Design and translation review | Screenshot QA on phone and tablet in all locales |
| P2 | Asset and quality docs drift | Generate counts and test cosmetic nodes. Docs, asset scripts and CI | S. Stable generated output needed | CI inventory check against imported assets |

### Suggested sequence

1. Repair P0 money and inventory boundaries.
2. Run current code against clean PostgreSQL and Redis and close SQL findings.
3. Fix schedule, VIP, history, Hall of Fame, reconnect and mutation feedback defects.
4. Establish Android device budgets and optimize crowd rendering from profiles.
5. Complete release export, signing, billing, privacy and operational recovery.
6. Run beta acceptance with migration, restore, crash, support and accessibility procedures.

## 14. Final recommendation

Keep release blocked. The most serious issues involve currency, item ownership and tournament participation. Several current working-tree changes target these areas and their Go tests pass, but they have not received a fresh database-backed integration run. A passing memory test does not close PostgreSQL findings.

Next release gate should be a clean database test of tournament admission, idempotent shop grants, reward retries, crafting, fishing history, Hall of Fame and payout recovery. After that gate passes, require signed Android build and device profile before public beta.
