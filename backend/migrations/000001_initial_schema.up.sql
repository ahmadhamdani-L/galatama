-- ============================================================================
-- GALATAMA INDONESIA ONLINE - AUTHORITATIVE POSTGRESQL SCHEMA (MIGRATION 0001)
-- Compatible with Managed PostgreSQL 15+ and Supabase PostgreSQL
-- ============================================================================

BEGIN;

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- 1. USERS (Authentication & Account Linking)
CREATE TABLE IF NOT EXISTS users (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    auth_provider       VARCHAR(24) NOT NULL CHECK (auth_provider IN ('guest', 'google', 'linked_google')),
    guest_device_id     VARCHAR(128) UNIQUE,
    guest_secret_hash   TEXT,
    google_sub          VARCHAR(128) UNIQUE,
    email               VARCHAR(255) UNIQUE,
    refresh_token_hash  TEXT,
    is_suspended        BOOLEAN NOT NULL DEFAULT FALSE,
    suspension_reason   TEXT,
    last_login_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_users_guest_device ON users(guest_device_id) WHERE guest_device_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_users_google_sub ON users(google_sub) WHERE google_sub IS NOT NULL;

-- 2. PLAYER PROFILES (Public Identity, Progression & Appearance)
CREATE TABLE IF NOT EXISTS player_profiles (
    user_id             UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    display_name        VARCHAR(32) NOT NULL,
    avatar_id           VARCHAR(64) NOT NULL DEFAULT 'avatar_default_01',
    character_skin      VARCHAR(64) NOT NULL DEFAULT 'angler_jacket_blue',
    hat_cosmetic        VARCHAR(64) NOT NULL DEFAULT 'cap_galatama',
    level               INT NOT NULL DEFAULT 1 CHECK (level >= 1),
    xp                  BIGINT NOT NULL DEFAULT 0 CHECK (xp >= 0),
    vip_tier            SMALLINT NOT NULL DEFAULT 0 CHECK (vip_tier >= 0),
    vip_expires_at      TIMESTAMPTZ,
    total_catches       INT NOT NULL DEFAULT 0 CHECK (total_catches >= 0),
    heaviest_catch_kg   NUMERIC(8, 3) NOT NULL DEFAULT 0.000 CHECK (heaviest_catch_kg >= 0),
    tournaments_won     INT NOT NULL DEFAULT 0 CHECK (tournaments_won >= 0),
    equipped_rod_id     VARCHAR(64) NOT NULL DEFAULT 'rod_bamboo_starter',
    equipped_reel_id    VARCHAR(64) NOT NULL DEFAULT 'reel_spin_1000',
    equipped_line_id    VARCHAR(64) NOT NULL DEFAULT 'line_mono_6lb',
    equipped_hook_id    VARCHAR(64) NOT NULL DEFAULT 'hook_carbon_s6',
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_player_profiles_display_name ON player_profiles(display_name);

-- 3. CURRENCIES (Authoritative Balances - Mutated Exclusively via DB Transactions)
CREATE TABLE IF NOT EXISTS currencies (
    user_id             UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    gold_balance        BIGINT NOT NULL DEFAULT 500 CHECK (gold_balance >= 0),
    diamond_balance     BIGINT NOT NULL DEFAULT 0 CHECK (diamond_balance >= 0),
    ticket_balance      INT NOT NULL DEFAULT 3 CHECK (ticket_balance >= 0),
    version             BIGINT NOT NULL DEFAULT 1,
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 4. CURRENCY TRANSACTIONS (Immutable Ledger with Idempotency & Anti-Replay)
CREATE TABLE IF NOT EXISTS currency_transactions (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id             UUID NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    idempotency_key     VARCHAR(128) NOT NULL UNIQUE,
    currency_type       VARCHAR(16) NOT NULL CHECK (currency_type IN ('gold', 'diamond', 'ticket')),
    delta               BIGINT NOT NULL CHECK (delta <> 0),
    balance_after       BIGINT NOT NULL CHECK (balance_after >= 0),
    reason              VARCHAR(64) NOT NULL,
    reference_type      VARCHAR(32),
    reference_id        VARCHAR(128),
    metadata            JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_currency_tx_user_created ON currency_transactions(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_currency_tx_reference ON currency_transactions(reference_type, reference_id);

-- 5. EQUIPMENT (Master Gear Catalog - Rods, Reels, Lines, Hooks, Floats, Cosmetics)
CREATE TABLE IF NOT EXISTS equipment (
    id                  VARCHAR(64) PRIMARY KEY,
    category            VARCHAR(24) NOT NULL CHECK (category IN ('rod', 'reel', 'line', 'hook', 'float', 'cosmetic')),
    name                VARCHAR(96) NOT NULL,
    rarity              VARCHAR(16) NOT NULL CHECK (rarity IN ('common', 'uncommon', 'rare', 'epic', 'legendary')),
    min_level           INT NOT NULL DEFAULT 1 CHECK (min_level >= 1),
    gold_price          BIGINT CHECK (gold_price IS NULL OR gold_price >= 0),
    diamond_price       BIGINT CHECK (diamond_price IS NULL OR diamond_price >= 0),
    max_tension_kg      NUMERIC(6, 2) NOT NULL DEFAULT 5.00,
    cast_distance_m     NUMERIC(6, 2) NOT NULL DEFAULT 20.00,
    drag_smoothness     NUMERIC(4, 3) NOT NULL DEFAULT 0.750,
    durability_max      INT NOT NULL DEFAULT 100 CHECK (durability_max > 0),
    stats_json          JSONB NOT NULL DEFAULT '{}'::jsonb,
    is_active           BOOLEAN NOT NULL DEFAULT TRUE,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 6. EQUIPMENT OWNERSHIP (Unique Gear Instances Owned by Players)
CREATE TABLE IF NOT EXISTS equipment_ownership (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id             UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    equipment_id        VARCHAR(64) NOT NULL REFERENCES equipment(id) ON DELETE RESTRICT,
    durability_current  INT NOT NULL DEFAULT 100 CHECK (durability_current >= 0),
    upgrade_level       SMALLINT NOT NULL DEFAULT 0 CHECK (upgrade_level >= 0),
    acquired_source     VARCHAR(32) NOT NULL DEFAULT 'starter',
    acquired_at         TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, equipment_id)
);

CREATE INDEX IF NOT EXISTS idx_equipment_ownership_user ON equipment_ownership(user_id);

-- 7. BAIT INGREDIENTS (Master Catalog for Galatama Oplosan / Umpan Crafting)
CREATE TABLE IF NOT EXISTS bait_ingredients (
    id                  VARCHAR(64) PRIMARY KEY,
    name                VARCHAR(96) NOT NULL,
    ingredient_type     VARCHAR(24) NOT NULL CHECK (ingredient_type IN ('base_pellet', 'essence_aroma', 'protein_booster', 'secret_attractant')),
    gold_price          BIGINT NOT NULL DEFAULT 25 CHECK (gold_price >= 0),
    aroma_profile       JSONB NOT NULL DEFAULT '{}'::jsonb,
    species_affinity    JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 8. PLAYER INVENTORY (Stackable Consumables, Bait Ingredients & Crafted Baits)
CREATE TABLE IF NOT EXISTS player_inventory (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id             UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    item_type           VARCHAR(24) NOT NULL CHECK (item_type IN ('bait_ingredient', 'prepared_bait', 'booster', 'ticket_voucher')),
    item_id             VARCHAR(64) NOT NULL,
    quantity            INT NOT NULL DEFAULT 0 CHECK (quantity >= 0),
    metadata            JSONB NOT NULL DEFAULT '{}'::jsonb,
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, item_type, item_id)
);

CREATE INDEX IF NOT EXISTS idx_player_inventory_user ON player_inventory(user_id);

-- 9. BAIT RECIPES (Player-Saved Galatama Oplosan Formulations)
CREATE TABLE IF NOT EXISTS bait_recipes (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id             UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    recipe_name         VARCHAR(48) NOT NULL,
    ingredients_json    JSONB NOT NULL,
    target_species      VARCHAR(32),
    times_crafted       INT NOT NULL DEFAULT 0 CHECK (times_crafted >= 0),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, recipe_name)
);

CREATE INDEX IF NOT EXISTS idx_bait_recipes_user ON bait_recipes(user_id);

-- 10. ROOM HISTORY (Lifecycle Audit of Multiplayer Pond Sessions)
CREATE TABLE IF NOT EXISTS room_history (
    room_id             VARCHAR(64) PRIMARY KEY,
    pond_id             VARCHAR(48) NOT NULL,
    room_type           VARCHAR(24) NOT NULL CHECK (room_type IN ('public', 'private', 'tournament', 'casual')),
    owner_user_id       UUID REFERENCES users(id) ON DELETE SET NULL,
    max_players         SMALLINT NOT NULL CHECK (max_players BETWEEN 1 AND 50),
    peak_players        SMALLINT NOT NULL DEFAULT 0 CHECK (peak_players >= 0),
    weather_condition   VARCHAR(24) NOT NULL DEFAULT 'clear',
    water_turbidity     NUMERIC(4, 3) NOT NULL DEFAULT 0.350,
    started_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    ended_at            TIMESTAMPTZ,
    summary_json        JSONB NOT NULL DEFAULT '{}'::jsonb
);

CREATE INDEX IF NOT EXISTS idx_room_history_pond_started ON room_history(pond_id, started_at DESC);

-- 11. TOURNAMENTS (Scheduled & Room-Bound Competitive Galatama Sessions)
CREATE TABLE IF NOT EXISTS tournaments (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    room_id             VARCHAR(64) REFERENCES room_history(room_id) ON DELETE SET NULL,
    pond_id             VARCHAR(48) NOT NULL,
    title               VARCHAR(96) NOT NULL,
    ranking_mode        VARCHAR(24) NOT NULL CHECK (ranking_mode IN ('heaviest_single', 'total_weight', 'total_count')),
    entry_ticket_cost   INT NOT NULL DEFAULT 1 CHECK (entry_ticket_cost >= 0),
    entry_gold_cost     BIGINT NOT NULL DEFAULT 0 CHECK (entry_gold_cost >= 0),
    prize_pool_json     JSONB NOT NULL DEFAULT '{}'::jsonb,
    max_participants    SMALLINT NOT NULL DEFAULT 50 CHECK (max_participants BETWEEN 2 AND 50),
    duration_seconds    INT NOT NULL DEFAULT 900 CHECK (duration_seconds >= 60),
    status              VARCHAR(16) NOT NULL CHECK (status IN ('waiting', 'active', 'ending', 'completed', 'cancelled')),
    starts_at           TIMESTAMPTZ NOT NULL,
    ends_at             TIMESTAMPTZ NOT NULL,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_tournaments_status_starts ON tournaments(status, starts_at);

-- 12. TOURNAMENT ENTRIES (Validated Participant Registrations)
CREATE TABLE IF NOT EXISTS tournament_entries (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tournament_id       UUID NOT NULL REFERENCES tournaments(id) ON DELETE CASCADE,
    user_id             UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    station_number      SMALLINT CHECK (station_number BETWEEN 1 AND 50),
    entry_tx_id         UUID REFERENCES currency_transactions(id) ON DELETE SET NULL,
    joined_at           TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (tournament_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_tournament_entries_user ON tournament_entries(user_id);

-- 13. TOURNAMENT RESULTS (Final Server-Validated Standings & Reward Payouts)
CREATE TABLE IF NOT EXISTS tournament_results (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tournament_id       UUID NOT NULL REFERENCES tournaments(id) ON DELETE CASCADE,
    user_id             UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    final_rank          SMALLINT NOT NULL CHECK (final_rank >= 1),
    best_fish_kg        NUMERIC(8, 3) NOT NULL DEFAULT 0.000 CHECK (best_fish_kg >= 0),
    total_weight_kg     NUMERIC(10, 3) NOT NULL DEFAULT 0.000 CHECK (total_weight_kg >= 0),
    total_catch_count   INT NOT NULL DEFAULT 0 CHECK (total_catch_count >= 0),
    tournament_points   INT NOT NULL DEFAULT 0 CHECK (tournament_points >= 0),
    reward_gold         BIGINT NOT NULL DEFAULT 0 CHECK (reward_gold >= 0),
    reward_tickets      INT NOT NULL DEFAULT 0 CHECK (reward_tickets >= 0),
    reward_tx_id        UUID REFERENCES currency_transactions(id) ON DELETE SET NULL,
    recorded_at         TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (tournament_id, user_id),
    UNIQUE (tournament_id, final_rank)
);

CREATE INDEX IF NOT EXISTS idx_tournament_results_user ON tournament_results(user_id, recorded_at DESC);

-- 14. FISHING HISTORY (Every Cast & Encounter Outcome - Landed, Escaped, Line Snap)
CREATE TABLE IF NOT EXISTS fishing_history (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    encounter_id        VARCHAR(64) NOT NULL UNIQUE,
    user_id             UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    room_id             VARCHAR(64) REFERENCES room_history(room_id) ON DELETE SET NULL,
    pond_id             VARCHAR(48) NOT NULL,
    station_number      SMALLINT CHECK (station_number BETWEEN 1 AND 50),
    rod_id              VARCHAR(64) NOT NULL,
    bait_item_id        VARCHAR(64),
    outcome             VARCHAR(24) NOT NULL CHECK (outcome IN ('no_bite', 'missed_hook', 'line_snapped', 'hook_pulled', 'escaped', 'landed')),
    species_id          VARCHAR(48),
    weight_kg           NUMERIC(8, 3) CHECK (weight_kg IS NULL OR weight_kg >= 0),
    fight_duration_ms   INT NOT NULL DEFAULT 0 CHECK (fight_duration_ms >= 0),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_fishing_history_user_created ON fishing_history(user_id, created_at DESC);

-- 15. CATCH RECORDS (Verified Landed Fish, Species Personal Bests & Trophy Status)
CREATE TABLE IF NOT EXISTS catch_records (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    encounter_id        VARCHAR(64) NOT NULL UNIQUE REFERENCES fishing_history(encounter_id) ON DELETE RESTRICT,
    user_id             UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    room_id             VARCHAR(64) REFERENCES room_history(room_id) ON DELETE SET NULL,
    tournament_id       UUID REFERENCES tournaments(id) ON DELETE SET NULL,
    pond_id             VARCHAR(48) NOT NULL,
    species_id          VARCHAR(48) NOT NULL,
    rarity              VARCHAR(16) NOT NULL CHECK (rarity IN ('common', 'uncommon', 'rare', 'babon', 'legendary')),
    weight_kg           NUMERIC(8, 3) NOT NULL CHECK (weight_kg > 0),
    length_cm           NUMERIC(6, 2) NOT NULL CHECK (length_cm > 0),
    is_trophy           BOOLEAN NOT NULL DEFAULT FALSE,
    gold_awarded        BIGINT NOT NULL DEFAULT 0 CHECK (gold_awarded >= 0),
    xp_awarded          INT NOT NULL DEFAULT 0 CHECK (xp_awarded >= 0),
    caught_at           TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_catch_records_user_weight ON catch_records(user_id, weight_kg DESC);
CREATE INDEX IF NOT EXISTS idx_catch_records_species_weight ON catch_records(species_id, weight_kg DESC);
CREATE INDEX IF NOT EXISTS idx_catch_records_tournament ON catch_records(tournament_id, weight_kg DESC) WHERE tournament_id IS NOT NULL;

-- 16. ACHIEVEMENTS (Player Unlocked Milestones & Claimed Rewards)
CREATE TABLE IF NOT EXISTS achievements (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id             UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    achievement_code    VARCHAR(64) NOT NULL,
    progress_value      BIGINT NOT NULL DEFAULT 0 CHECK (progress_value >= 0),
    target_value        BIGINT NOT NULL CHECK (target_value > 0),
    unlocked_at         TIMESTAMPTZ,
    reward_claimed_at   TIMESTAMPTZ,
    UNIQUE (user_id, achievement_code)
);

CREATE INDEX IF NOT EXISTS idx_achievements_user ON achievements(user_id);

-- 17. FRIENDS (Bidirectional Social Graph & Block List)
CREATE TABLE IF NOT EXISTS friends (
    user_id             UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    friend_user_id      UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    status              VARCHAR(16) NOT NULL CHECK (status IN ('pending', 'accepted', 'blocked')),
    initiated_by        UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (user_id, friend_user_id),
    CHECK (user_id <> friend_user_id)
);

CREATE INDEX IF NOT EXISTS idx_friends_target_status ON friends(friend_user_id, status);

-- 18. CLANS (Fishing Clubs / Komunitas Mancing)
CREATE TABLE IF NOT EXISTS clans (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tag                 VARCHAR(6) NOT NULL UNIQUE,
    name                VARCHAR(48) NOT NULL UNIQUE,
    description         TEXT NOT NULL DEFAULT '',
    emblem_id           VARCHAR(48) NOT NULL DEFAULT 'emblem_carp_gold',
    leader_user_id      UUID NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    member_count        SMALLINT NOT NULL DEFAULT 1 CHECK (member_count BETWEEN 1 AND 50),
    total_clan_points   BIGINT NOT NULL DEFAULT 0 CHECK (total_clan_points >= 0),
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 19. CLAN MEMBERS (Membership Roster & Roles)
CREATE TABLE IF NOT EXISTS clan_members (
    clan_id             UUID NOT NULL REFERENCES clans(id) ON DELETE CASCADE,
    user_id             UUID NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE,
    role                VARCHAR(16) NOT NULL CHECK (role IN ('leader', 'officer', 'member')),
    contributed_points  BIGINT NOT NULL DEFAULT 0 CHECK (contributed_points >= 0),
    joined_at           TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (clan_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_clan_members_user ON clan_members(user_id);

-- 20. PURCHASES (Verified IAP / Google Play Billing & Shop Receipts)
CREATE TABLE IF NOT EXISTS purchases (
    id                  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id             UUID NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    store_provider      VARCHAR(24) NOT NULL CHECK (store_provider IN ('google_play', 'internal_shop', 'admob_ssv')),
    product_sku         VARCHAR(96) NOT NULL,
    external_order_id   VARCHAR(192) NOT NULL UNIQUE,
    purchase_token_hash TEXT NOT NULL UNIQUE,
    amount_minor_units  BIGINT NOT NULL DEFAULT 0 CHECK (amount_minor_units >= 0),
    currency_code       CHAR(3) NOT NULL DEFAULT 'IDR',
    status              VARCHAR(20) NOT NULL CHECK (status IN ('pending', 'verified', 'fulfilled', 'refunded', 'rejected')),
    grant_tx_id         UUID REFERENCES currency_transactions(id) ON DELETE SET NULL,
    raw_verification    JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    fulfilled_at        TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_purchases_user_created ON purchases(user_id, created_at DESC);

-- Seed starter equipment catalog so fresh player profiles have valid gear references
INSERT INTO equipment (id, category, name, rarity, min_level, gold_price, max_tension_kg, cast_distance_m, drag_smoothness, durability_max)
VALUES
    ('rod_bamboo_starter', 'rod', 'Joran Galatama Pemula 180cm', 'common', 1, 0, 6.50, 22.00, 0.720, 100),
    ('reel_spin_1000', 'reel', 'Reel Putar Seri 1000', 'common', 1, 0, 6.00, 22.00, 0.750, 100),
    ('line_mono_6lb', 'line', 'Senar Monofilament 6lb', 'common', 1, 0, 5.50, 22.00, 0.780, 100),
    ('hook_carbon_s6', 'hook', 'Kail Karbon Ukuran 6', 'common', 1, 0, 7.00, 22.00, 0.800, 100)
ON CONFLICT (id) DO NOTHING;

COMMIT;
