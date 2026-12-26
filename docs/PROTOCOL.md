# Galatama Indonesia Online — WebSocket & REST Protocol Specification (v1)

## 1. Envelope Format

All WebSocket frames use UTF-8 compact JSON conforming to Protocol Version `1`. Unknown message types, mismatched protocol versions, or payloads exceeding `8192` bytes are rejected with an `ERROR` frame and logged by `internal/security`.

```json
{
  "v": 1,
  "type": "PLAYER_MOVE",
  "req_id": "c-0042",
  "room_id": "rm_public_01",
  "player_id": "usr_9f8a7b6c",
  "seq": 128,
  "ts": 1798191225123,
  "payload": {}
}
```

| Field | Type | Required | Description |
| :--- | :--- | :--- | :--- |
| `v` | `int` | Yes | Protocol version (`1`). Server rejects unsupported versions (`ERR_UNSUPPORTED_VERSION`). |
| `type` | `string` | Yes | Strictly whitelisted event name (see Sections 2 & 3). |
| `req_id` | `string` | Optional | Client correlation ID echoed on direct replies/`ERROR`. |
| `room_id` | `string` | Context | Populated by server on room-scoped messages; validated against active membership. |
| `player_id` | `string` | Server-set | Overwritten by server from authenticated session; client-supplied values are never trusted. |
| `seq` | `uint64` | Context | Monotonic client input sequence (for movement prediction) or room event sequence. |
| `ts` | `int64` | Yes | Unix epoch milliseconds. |
| `payload` | `object` | Yes | Typed event body. |

---

## 2. Whitelisted Client -> Server Messages

| `type` | Purpose | Payload Schema |
| :--- | :--- | :--- |
| `AUTHENTICATE` | Bind WS to JWT access token (& optional `resume_token`) | `{"token":"<jwt>","client_version":"0.1.0","resume_token":"<opt>"}` |
| `JOIN_ROOM` | Join via QuickPlay, explicit `room_id`, or `invite_code` | `{"mode":"quickplay\|direct\|code","room_type":"public\|private\|tournament\|casual","pond_id":"pond_subang","room_id":"","invite_code":"","password":""}` |
| `LEAVE_ROOM` | Cleanly exit current room & release fishing station | `{}` |
| `ROOM_READY` | Confirm scene load & request full `ROOM_SNAPSHOT` | `{}` |
| `STATION_ACTION` | Claim/sit at a numbered lapak (`1..50`) or stand up | `{"action":"sit\|stand","station_id":12}` |
| `PLAYER_MOVE` | Capped 15 Hz kinematic intent/predicted transform | `{"x":4.2,"y":0.0,"z":-14.5,"yaw":3.14,"anim":"walk","dt":0.066}` |
| `PLAYER_ROTATE` | Lightweight facing/aim update while stationary | `{"yaw":3.14,"anim":"idle"}` |
| `EQUIP_STATE` | Equip or stow fishing rod visual state | `{"rod_equipped":true,"rod_id":"rod_bamboo_starter"}` |
| `ATTACH_BAIT` | Validate pond rules & mount prepared bait onto active hook | `{"bait_id":"bait_oplosan_...","bait_size":"small\|medium\|large"}` |
| `PLAYER_EMOTE` | Trigger rate-limited emote (`wave`,`cheer`,`sigh`,`trophy`) | `{"emote_id":"cheer"}` |
| `CAST_REQUEST` | Request cast at assigned lapak. Optional standing_cast is visual only and echoed in CAST_ACCEPTED | `{"power":0.82,"dir_x":0.0,"dir_z":1.0,"distance":16.5,"standing_cast":true}` |
| `CAST_CANCEL` | Retrieve/cancel active unhooked cast | `{}` |
| `HOOK_REQUEST` | Attempt hook-set on active bite window | `{"encounter_id":"enc_..."}` |
| `REEL_ACTION` | Throttled 10 Hz reel speed & rod angle during fight | `{"encounter_id":"enc_...","reel_rate":0.75,"rod_angle":48.0}` |
| `DRAG_UPDATE` | Adjust reel drag setting (`0.10..0.98`) | `{"encounter_id":"enc_...","drag":0.55}` |
| `LANDING_REQUEST` | Finalize net landing when fish distance <= 2.6m | `{"encounter_id":"enc_..."}` |
| `CHAT_MESSAGE` | Send room or friend whisper message (rate & length limited) | `{"channel":"room\|whisper","target_player_id":"","message":"Mantap babon!"}` |
| `PING` | Measure WebSocket RTT & keep session alive | `{"client_ts":1798191225123}` |

---

## 3. Whitelisted Server -> Client Messages

| `type` | Purpose | Payload Summary |
| :--- | :--- | :--- |
| `AUTHENTICATED` | Confirms WS identity & reports resumable room if any | `{"player_id":"...","display_name":"...","resumable_room_id":"..."}` |
| `ROOM_JOINED` | Confirms membership, assigned station & `resume_token` | `{"room_id":"...","pond_id":"...","room_type":"...","station_id":1,"resume_token":"...","reconnected":false}` |
| `ROOM_SNAPSHOT` | Full authoritative room state, weather, stations & players | `{"room":{...},"players":[...],"stations":{...},"leaderboard":[...]}` |
| `PLAYER_JOINED` | Broadcast when another real player joins or reconnects | `{"player":{...},"reconnected":false}` |
| `PLAYER_LEFT` | Broadcast when a player leaves or enters disconnect grace | `{"player_id":"...","reason":"left\|disconnected\|timeout","grace_seconds":60}` |
| `PLAYER_MOVED` | 15 Hz room-scoped batched delta of changed players + correction | `{"players":[{"player_id":"...","x":...,"y":...,"z":...,"yaw":...,"anim":"...","station_id":0,"fishing_state":"idle","ack_seq":128,"corrected":false}]}` |
| `STATION_UPDATED` | Broadcast when a player sits at or vacates a lapak | `{"player_id":"...","station_id":12,"action":"sit\|stand","x":...,"z":...,"yaw":...}` |
| `PLAYER_EMOTED` | Broadcast validated emote to room | `{"player_id":"...","emote_id":"cheer"}` |
| `BAIT_ATTACHED` | Confirms rule-compliant bait mounted on hook with texture/exposure stats | `{"player_id":"...","bait_id":"...","bait_size":"medium","texture_class":"soft_dough","hook_exposure":0.68}` |
| `CAST_ACCEPTED` | *(Phase 2)* Authoritative bobber landing & cast state | `{"player_id":"...","bobber_x":...,"bobber_z":...,"distance_m":14.8,"zone":"mid_zone"}` |
| `FEEDING_CUE` | Subtle pre-bite fish approach, nibble, rejection, or bait dissolution cue | `{"encounter_id":"...","cue":"water_ripple\|line_movement\|subtle_nibble\|fish_rejected_bait","bait_condition":0.74}` |
| `BITE_EVENT` | *(Phase 2)* Owner gets bite window; observers get public cue | `{"player_id":"...","encounter_id":"...","intensity":"strong"}` |
| `HOOK_RESULT` | *(Phase 3)* Hooking outcome + server-computed anatomical `hook_location` | `{"player_id":"...","encounter_id":"...","hooked":true,"hook_location":"mouth","foul_hooked":false}` |
| `FIGHT_STATE` | *(Phase 3)* 10 Hz authoritative tension/stamina/distance snapshot | `{"encounter_id":"...","tension":0.62,"stamina_ratio":0.44,"distance_m":11.2,"hook_location":"mouth"}` |
| `FIGHT_EVENT` | *(Phase 3)* Significant fight transitions (`fish_run`,`jump`,`line_snap`) | `{"player_id":"...","encounter_id":"...","event":"fish_run"}` |
| `LANDING_RESULT` | *(Phase 4)* Official Judge Weigh-In & Mouth-Hook validation (`is_valid_catch`) | `{"player_id":"...","species_id":"lele_master","weight_kg":6.84,"hook_location":"mouth","is_valid_catch":true,"gold_awarded":280}` |
| `RULE_VIOLATION` | Referee rule violation & penalty verdict (`warning`,`invalid_catch`,`tournament_disqualification`) | `{"violated":true,"violation":"fish_foul_hooking","penalty":"invalid_catch","message":"..."}` |
| `CATCH_ANNOUNCEMENT` | *(Phase 4)* Room-wide trophy / babon catch banner | `{"player_id":"...","display_name":"...","species":"ikan_mas","weight_kg":6.84,"is_trophy":true}` |
| `LEADERBOARD_UPDATE` | *(Phase 4)* Deterministic server-computed standings | `{"mode":"heaviest_single","entries":[...]}` |
| `TOURNAMENT_STATE` | *(Phase 4)* Lifecycle transitions & remaining clock | `{"state":"ACTIVE","remaining_sec":1140}` |
| `CHAT_RECEIVED` | Validated room or whisper chat broadcast (filtered for blocks) | `{"sender_id":"...","display_name":"...","clan_tag":"...","channel":"room","message":"..."}` |
| `INVITATION_RECEIVED` | Live push notification when a friend invites player to a room | `{"from_player_id":"...","from_name":"...","room_id":"...","pond_id":"...","invite_code":"..."}` |
| `ERROR` | Structured validation or rate-limit rejection | `{"code":"ERR_INVALID_MOVE","message":"..."}` |
| `PONG` | Immediate echo for client RTT & clock offset | `{"client_ts":1798191225123,"server_ts":1798191225125}` |

---

## 4. HTTP REST Endpoints (v1)

- `GET /healthz` — Liveness, storage mode, active rooms, connected sockets.
- `GET /metrics` — JSON telemetry snapshot (rooms, players, msg/sec, bytes/sec, tick duration, memory).
- `POST /api/v1/auth/guest` — Register or recover guest account (`display_name`, optional `guest_id` + `guest_secret`).
- `POST /api/v1/auth/google` — Authenticate with Google `id_token`.
- `POST /api/v1/auth/link/google` — Link authenticated guest session to Google account (Bearer token required).
- `POST /api/v1/auth/refresh` — Exchange refresh token for rotated access + refresh tokens.
- `GET /api/v1/me` — Fetch authenticated player profile & currency balances.
- `GET /api/v1/rooms` — Public room browser (filterable by `pond_id` and `room_type`).
- `POST /api/v1/rooms` — Create Private/Public/Tournament/Casual room (returns `room_id` & `invite_code`).
- `POST /api/v1/matchmaking/quickplay` — Allocate best non-full room matching `pond_id` + `room_type` without fragmentation.
- `GET /api/v1/players/{id}` — Public angler profile, online presence, recent catches, and achievements.
- `GET /api/v1/catches` — Authenticated player's catch records and unlocked achievements.
- `GET /api/v1/inventory` — Owned equipment, bait ingredients, prepared baits, and saved oplosan recipes.
- `POST /api/v1/inventory/equip` — Equip owned rod, reel, line, hook, or cosmetic skin/hat (live-synced to active room).
- `POST /api/v1/inventory/equip-bait` — Equip prepared bait or crafted oplosan.
- `POST /api/v1/baits/craft` — Craft & save Galatama oplosan bait recipe from owned ingredients.
- `GET /api/v1/shop/catalog` — Master catalog of equipment, cosmetics, bait ingredients, tickets, VIP, and IAP SKUs.
- `POST /api/v1/shop/buy-equipment` — Server-validated equipment/cosmetic purchase (`idempotency_key` required).
- `POST /api/v1/shop/buy-ingredient` — Purchase bait crafting ingredients (`idempotency_key` required).
- `POST /api/v1/shop/buy-tickets` — Purchase tournament tickets (`idempotency_key` required).
- `POST /api/v1/shop/buy-vip` — Activate VIP pass (`idempotency_key` required).
- `GET /api/v1/friends` — List friends & blocks enriched with realtime online and room presence.
- `POST /api/v1/friends/request` — Send friend request.
- `POST /api/v1/friends/accept` — Accept pending friend request.
- `POST /api/v1/friends/block` — Block player (enforced across room chat, whispers, and invites).
- `POST /api/v1/friends/invite` — Deliver live `INVITATION_RECEIVED` WebSocket push to online friend.
- `GET /api/v1/clans` — List active fishing clans.
- `POST /api/v1/clans` — Create clan with `[TAG]` (live-synced to room nameplate).
- `POST /api/v1/clans/join` & `POST /api/v1/clans/leave` — Join or leave clan.
- `POST /api/v1/chat/report` — Record reviewable moderation report.
- `POST /api/v1/billing/google/verify` — Server-side Google Play Billing receipt verification & idempotent fulfillment.
- `POST /api/v1/ads/admob/ssv` — Server-side AdMob Rewarded Video SSV verification & idempotent fulfillment.
- `GET /api/v1/security/events` — Reviewable anti-cheat & moderation audit telemetry.
