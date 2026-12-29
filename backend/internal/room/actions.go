package room

import (
	"context"
	"math"
	"time"

	"galatama/backend/internal/player"
	"galatama/backend/internal/security"
)

// Join admits a newly authenticated player or reconnects an existing player within the grace window.
func (r *Room) Join(ctx context.Context, req JoinRequest) (*JoinResult, error) {
	var res *JoinResult
	var joinErr error

	// Pre-fetch player's blocked peers outside the 15 Hz room actor loop so chat moderation is O(1) zero-I/O
	var initialBlocked []string
	if r.cfg.Store != nil && req.PlayerID != "" {
		bCtx, cancel := context.WithTimeout(ctx, 1200*time.Millisecond)
		if rels, errR := r.cfg.Store.ListFriendRelations(bCtx, req.PlayerID); errR == nil {
			for _, rel := range rels {
				if rel.Status == "blocked" && rel.FriendUserID != "" {
					initialBlocked = append(initialBlocked, rel.FriendUserID)
				}
			}
		}
		cancel()
	}

	err := r.enqueue(ctx, func(acc *roomStateAccess) {
		for _, bPeer := range initialBlocked {
			acc.addBlockEdge(req.PlayerID, bPeer)
		}
		if *acc.state == StateClosed || *acc.state == StateEnding {
			joinErr = ErrRoomClosed
			return
		}

		now := time.Now()

		// Check if player already occupies a slot in this room (reconnect or duplicate tab replacement)
		if existing, exists := acc.members[req.PlayerID]; exists {
			if !existing.data.Connected && req.ResumeToken != "" && !verifyResumeToken(req.ResumeToken, existing.data.ResumeTokenHash) {
				joinErr = ErrInvalidResume
				return
			}
			resumeRaw, resumeHash := generateResumeToken()
			existing.data.Connected = true
			existing.data.DisconnectedAt = time.Time{}
			existing.data.ResumeTokenHash = resumeHash
			existing.sub = req.Subscriber
			acc.updateSummary()

			res = &JoinResult{
				RoomSummary: r.GetSummary(),
				StationID:   existing.data.StationID,
				Transform:   existing.data.Transform,
				ResumeToken: resumeRaw,
				Reconnected: true,
			}
			acc.broadcast("PLAYER_JOINED", map[string]any{
				"player":      existing.data.Snapshot(),
				"reconnected": true,
			}, req.PlayerID)
			return
		}

		if len(acc.members) >= r.cfg.MaxPlayers {
			joinErr = ErrRoomFull
			return
		}

		// Real-Time 5v5 Clan War team validation & opposite-side station allocation (#1..#5 vs #26..#30)
		cwSide := ""
		if acc.clanWar != nil {
			side, cwErr := acc.clanWar.validateAndAssignTeam(req.ClanTag, acc.members)
			if cwErr != nil {
				joinErr = cwErr
				return
			}
			cwSide = side
		}

		*acc.joinSpawnCounter++
		spawnTf := player.SpawnWalkwayTransform(*acc.joinSpawnCounter)
		stationID := 0
		if cwSide == "A" {
			for st := 1; st <= 5; st++ {
				if acc.stations[st] == "" {
					stationID = st
					break
				}
			}
		} else if cwSide == "B" {
			for st := 26; st <= 30; st++ {
				if acc.stations[st] == "" {
					stationID = st
					break
				}
			}
		}
		if stationID == 0 {
			stationID = acc.allocateFreeStation()
		}
		anim := player.AnimIdle
		fishState := player.FishingIdle
		if stationID > 0 {
			acc.stations[stationID] = req.PlayerID
			if stTf, ok := player.StationTransform(stationID); ok {
				spawnTf = stTf
			}
			// Spawn players standing right behind their assigned lapak so they can immediately walk OR sit
			if spawnTf.Z < 0 {
				spawnTf.Z -= 1.2
			} else {
				spawnTf.Z += 1.2
			}
		}

		resumeRaw, resumeHash := generateResumeToken()
		rp := &player.RoomPlayer{
			PlayerID:        req.PlayerID,
			DisplayName:     req.DisplayName,
			ClanTag:         req.ClanTag,
			VIPTier:         req.VIPTier,
			VIPActive:       req.VIPActive,
			Appearance:      req.Appearance,
			Equipment:       req.Equipment,
			StationID:       0, // Claimed when sitting via STATION_ACTION, while pre-positioned near stationID
			Transform:       spawnTf,
			AnimState:       anim,
			FishingState:    fishState,
			RodEquipped:     false,
			Connected:       true,
			JoinedAt:        now,
			LastMoveAt:      now,
			ResumeTokenHash: resumeHash,
		}
		// Release pre-allocated lookup flag until explicit sit so walkway spawning never blocks stations permanently
		if stationID > 0 {
			acc.stations[stationID] = ""
		}

		acc.members[req.PlayerID] = &memberSlot{
			data: rp,
			sub:  req.Subscriber,
		}
		if len(acc.members) > *acc.peakPlayers {
			*acc.peakPlayers = len(acc.members)
		}
		acc.updateSummary()

		res = &JoinResult{
			RoomSummary: r.GetSummary(),
			StationID:   0,
			Transform:   rp.Transform,
			ResumeToken: resumeRaw,
			Reconnected: false,
		}

		acc.broadcast("PLAYER_JOINED", map[string]any{
			"player":      rp.Snapshot(),
			"reconnected": false,
		}, req.PlayerID)
	})
	if err != nil {
		return nil, err
	}
	return res, joinErr
}

// RegisterBlockRelation updates the O(1) in-memory room block graph immediately when a block occurs via REST.
func (r *Room) RegisterBlockRelation(userA, userB string) {
	r.enqueueAsync(func(acc *roomStateAccess) {
		acc.addBlockEdge(userA, userB)
	})
}

// Leave cleanly removes a player from the room and releases any occupied station.
func (r *Room) Leave(ctx context.Context, playerID, reason string) error {
	return r.enqueue(ctx, func(acc *roomStateAccess) {
		acc.evictMember(playerID, reason)
	})
}

// NotifyDisconnect transitions an unexpectedly dropped socket into the reconnect grace state without losing station or progress.
func (r *Room) NotifyDisconnect(playerID, sessionID string) {
	r.enqueueAsync(func(acc *roomStateAccess) {
		slot, ok := acc.members[playerID]
		if !ok {
			return
		}
		// Ignore stale disconnect callback if player already reconnected on a newer socket session
		if slot.sub != nil && sessionID != "" && slot.sub.SessionID() != sessionID {
			return
		}
		if !slot.data.Connected {
			return
		}
		slot.data.Connected = false
		slot.data.DisconnectedAt = time.Now()
		slot.sub = nil
		acc.broadcast("PLAYER_LEFT", map[string]any{
			"player_id":     playerID,
			"reason":        "disconnected",
			"grace_seconds": int(r.cfg.ReconnectGrace.Seconds()),
		}, playerID)
	})
}

// RequestSnapshot sends a full ROOM_SNAPSHOT directly to the requesting subscriber and restores any active fishing encounter state upon reconnect.
func (r *Room) RequestSnapshot(playerID, reqID string) {
	r.enqueueAsync(func(acc *roomStateAccess) {
		slot, ok := acc.members[playerID]
		if !ok || slot.sub == nil {
			return
		}
		acc.sendDirect(slot.sub, reqID, "ROOM_SNAPSHOT", acc.buildSnapshotPayload())

		// Restore active fishing encounter seamlessly after reconnect
		if enc, active := acc.encounters[playerID]; active && enc.ResultState == "active" {
			acc.sendDirect(slot.sub, "", "CAST_ACCEPTED", map[string]any{
				"player_id":     playerID,
				"encounter_id":  enc.EncounterID,
				"station_id":    enc.StationID,
				"bobber_x":      enc.BobberX,
				"bobber_z":      enc.BobberZ,
				"distance_m":    enc.FishDistanceM,
				"reconnected":   true,
				"standing_cast": slot.data.StandingCast,
			})
			now := time.Now()
			if !enc.HookedAt.IsZero() {
				acc.sendDirect(slot.sub, "", "HOOK_RESULT", map[string]any{
					"player_id":     playerID,
					"encounter_id":  enc.EncounterID,
					"hooked":        true,
					"hook_location": string(enc.HookLocation),
					"foul_hooked":   !enc.HookLocation.IsMouthValid(),
					"size_tier":     enc.Rolled.SizeTier,
					"fish_family":   fishFamilyForSpecies(enc.SpeciesID),
					"reason":        "reconnected",
				})
				acc.sendDirect(slot.sub, "", "FIGHT_STATE", enc.ClientFightSnapshot())
			} else if !now.Before(enc.BiteAt) && now.Before(enc.BiteExpiresAt) {
				remMs := int(enc.BiteExpiresAt.Sub(now).Milliseconds())
				if remMs < 400 {
					remMs = 400
				}
				acc.sendDirect(slot.sub, "", "BITE_EVENT", map[string]any{
					"player_id":    playerID,
					"encounter_id": enc.EncounterID,
					"intensity":    enc.Rolled.Intensity,
					"window_ms":    remMs,
				})
			}
		}
	})
}

// HandleMove validates client kinematics against arena bounds, pond water exclusion, and walk speed limits.
func (r *Room) HandleMove(in MoveInput, reqID string) {
	r.enqueueAsync(func(acc *roomStateAccess) {
		slot, ok := acc.members[in.PlayerID]
		if !ok || !slot.data.Connected {
			return
		}
		if slot.data.StationID > 0 {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_SEATED_AT_STATION",
				"message": ErrActionWhileSeated.Error(),
			})
			return
		}
		// Reject out-of-order stale sequence numbers
		if in.Seq > 0 && in.Seq <= slot.data.LastInputSeq {
			return
		}

		now := time.Now()
		elapsedWall := now.Sub(slot.data.LastMoveAt).Seconds()
		validated, err := security.ValidatePlayerMovement(
			slot.data.Transform.X,
			slot.data.Transform.Z,
			in.X,
			in.Y,
			in.Z,
			in.Yaw,
			in.DT,
			elapsedWall,
		)
		if err != nil {
			if r.auditor != nil {
				r.auditor.Record(in.PlayerID, r.cfg.RoomID, "invalid_move_float", "medium", map[string]any{
					"error": err.Error(),
				})
			}
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_INVALID_MOVE",
				"message": err.Error(),
			})
			return
		}

		if validated.SpeedAnomaly && r.auditor != nil {
			r.auditor.Record(in.PlayerID, r.cfg.RoomID, "movement_speed_anomaly", "medium", map[string]any{
				"prev_x": slot.data.Transform.X,
				"prev_z": slot.data.Transform.Z,
				"req_x":  in.X,
				"req_z":  in.Z,
				"dt":     in.DT,
			})
		}

		movedDist := math.Hypot(validated.X-slot.data.Transform.X, validated.Z-slot.data.Transform.Z)
		yawDiff := math.Abs(validated.Yaw - slot.data.Transform.Yaw)
		nextAnim := player.SanitizeClientAnim(in.Anim, false)
		if movedDist > 0.01 && nextAnim == player.AnimIdle {
			nextAnim = player.AnimWalk
		}

		slot.data.Transform.X = validated.X
		slot.data.Transform.Y = validated.Y
		slot.data.Transform.Z = validated.Z
		slot.data.Transform.Yaw = validated.Yaw
		slot.data.AnimState = nextAnim
		slot.data.LastMoveAt = now
		if in.Seq > 0 {
			slot.data.LastInputSeq = in.Seq
		}

		if movedDist > 0.005 || yawDiff > 0.01 || validated.Corrected {
			slot.dirtyMove = true
			if validated.Corrected {
				slot.lastCorrected = true
			}
		}
	})
}

// HandleRotate updates stationary facing direction.
func (r *Room) HandleRotate(playerID string, seq uint64, yaw float64, anim string) {
	r.enqueueAsync(func(acc *roomStateAccess) {
		slot, ok := acc.members[playerID]
		if !ok || !slot.data.Connected {
			return
		}
		if math.IsNaN(yaw) || math.IsInf(yaw, 0) {
			return
		}
		normYaw := math.Mod(yaw, 2*math.Pi)
		if normYaw > math.Pi {
			normYaw -= 2 * math.Pi
		} else if normYaw < -math.Pi {
			normYaw += 2 * math.Pi
		}
		if slot.data.StationID == 0 {
			slot.data.Transform.Yaw = normYaw
			slot.data.AnimState = player.SanitizeClientAnim(anim, false)
		}
		if seq > slot.data.LastInputSeq {
			slot.data.LastInputSeq = seq
		}
		slot.dirtyMove = true
	})
}

// HandleStationAction lets a player claim/sit at Lapak 1..50 or stand back onto the walkway.
func (r *Room) HandleStationAction(playerID, reqID, action string, stationID int) {
	r.enqueueAsync(func(acc *roomStateAccess) {
		slot, ok := acc.members[playerID]
		if !ok || !slot.data.Connected {
			return
		}

		switch action {
		case "sit":
			stTf, valid := player.StationTransform(stationID)
			if !valid {
				acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
					"code":    "ERR_INVALID_STATION",
					"message": ErrInvalidStation.Error(),
				})
				return
			}
			occupant := acc.stations[stationID]
			if occupant != "" && occupant != playerID {
				acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
					"code":    "ERR_STATION_OCCUPIED",
					"message": ErrStationOccupied.Error(),
				})
				return
			}
			// Release previous station if switching lapak
			if prev := slot.data.StationID; prev >= 1 && prev <= player.MaxStationsPerPond && acc.stations[prev] == playerID {
				acc.stations[prev] = ""
			}
			acc.stations[stationID] = playerID
			slot.data.StationID = stationID
			slot.data.Transform = stTf
			slot.data.AnimState = player.AnimSit
			slot.data.FishingState = player.FishingSeated
			slot.data.LastMoveAt = time.Now()
			slot.dirtyMove = false

			acc.broadcast("STATION_UPDATED", map[string]any{
				"player_id":  playerID,
				"station_id": stationID,
				"action":     "sit",
				"x":          stTf.X,
				"y":          stTf.Y,
				"z":          stTf.Z,
				"yaw":        stTf.Yaw,
			}, "")

		case "draw":
			// Authentic Galatama "Kocok / Undian Lapak" — server fairly draws a random unoccupied lapak (1..50)!
			if enc, active := acc.encounters[playerID]; active {
				delete(acc.encounters, playerID)
				slot.data.HasActiveBobber = false
				enc.ResultState = "no_bite"
				r.persistFailedAttempt(enc)
			}
			freeList := make([]int, 0, player.MaxStationsPerPond)
			for s := 1; s <= player.MaxStationsPerPond; s++ {
				if acc.stations[s] == "" || acc.stations[s] == playerID {
					freeList = append(freeList, s)
				}
			}
			if len(freeList) == 0 {
				acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
					"code":    "ERR_ROOM_FULL",
					"message": "Seluruh 50 lapak sedang terisi penuh.",
				})
				return
			}
			drawnID := freeList[acc.rng.Intn(len(freeList))]
			stTf, _ := player.StationTransform(drawnID)
			if prev := slot.data.StationID; prev >= 1 && prev <= player.MaxStationsPerPond && acc.stations[prev] == playerID {
				acc.stations[prev] = ""
			}
			acc.stations[drawnID] = playerID
			slot.data.StationID = drawnID
			slot.data.Transform = stTf
			slot.data.AnimState = player.AnimSit
			slot.data.FishingState = player.FishingSeated
			slot.data.LastMoveAt = time.Now()
			slot.dirtyMove = false

			acc.broadcast("STATION_UPDATED", map[string]any{
				"player_id":      playerID,
				"station_id":     drawnID,
				"action":         "draw",
				"drawn_randomly": true,
				"x":              stTf.X,
				"y":              stTf.Y,
				"z":              stTf.Z,
				"yaw":            stTf.Yaw,
			}, "")

		case "stand":
			if enc, active := acc.encounters[playerID]; active {
				delete(acc.encounters, playerID)
				slot.data.HasActiveBobber = false
				enc.ResultState = "no_bite"
				r.persistFailedAttempt(enc)
				acc.broadcast("FIGHT_EVENT", map[string]any{
					"player_id":    playerID,
					"encounter_id": enc.EncounterID,
					"event":        "line_retrieved",
					"outcome":      "no_bite",
				}, "")
			}
			prev := slot.data.StationID
			if prev >= 1 && prev <= player.MaxStationsPerPond && acc.stations[prev] == playerID {
				acc.stations[prev] = ""
			}
			slot.data.StandingCast = false
			slot.data.StationID = 0
			if slot.data.Transform.Z < 0 {
				slot.data.Transform.Z = -14.8
			} else {
				slot.data.Transform.Z = 14.8
			}
			slot.data.AnimState = player.AnimIdle
			slot.data.FishingState = player.FishingIdle
			slot.data.LastMoveAt = time.Now()
			slot.dirtyMove = false

			acc.broadcast("STATION_UPDATED", map[string]any{
				"player_id":  playerID,
				"station_id": 0,
				"prev_id":    prev,
				"action":     "stand",
				"x":          round3(slot.data.Transform.X),
				"y":          round3(slot.data.Transform.Y),
				"z":          round3(slot.data.Transform.Z),
				"yaw":        round3(slot.data.Transform.Yaw),
			}, "")

		default:
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_INVALID_ACTION",
				"message": "station action must be 'sit', 'stand', or 'draw'",
			})
		}
	})
}

// HandleRotateLapaks performs authentic Galatama mid-tournament lapak rotation, fairly shuffling all seated anglers to fresh stations.
func (r *Room) HandleRotateLapaks(requesterID, reqID string) {
	r.enqueueAsync(func(acc *roomStateAccess) {
		slot, ok := acc.members[requesterID]
		if !ok || !slot.data.Connected {
			return
		}
		if r.cfg.OwnerPlayerID != "" && requesterID != r.cfg.OwnerPlayerID && r.cfg.RoomType == TypePrivate {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_FORBIDDEN",
				"message": "hanya pemilik kolam yang dapat mengocok ulang seluruh lapak",
			})
			return
		}
		seated := make([]*memberSlot, 0, len(acc.members))
		for _, m := range acc.members {
			if m.data.StationID > 0 {
				seated = append(seated, m)
			}
		}
		if len(seated) == 0 {
			return
		}
		// Clear old occupancy and active lines cleanly
		for s := 1; s <= player.MaxStationsPerPond; s++ {
			acc.stations[s] = ""
		}
		pool := make([]int, player.MaxStationsPerPond)
		for i := 0; i < player.MaxStationsPerPond; i++ {
			pool[i] = i + 1
		}
		acc.rng.Shuffle(len(pool), func(i, j int) { pool[i], pool[j] = pool[j], pool[i] })

		for idx, m := range seated {
			if enc, active := acc.encounters[m.data.PlayerID]; active {
				delete(acc.encounters, m.data.PlayerID)
				m.data.HasActiveBobber = false
				enc.ResultState = "no_bite"
				r.persistFailedAttempt(enc)
			}
			newStation := pool[idx]
			stTf, _ := player.StationTransform(newStation)
			acc.stations[newStation] = m.data.PlayerID
			m.data.StationID = newStation
			m.data.Transform = stTf
			m.data.AnimState = player.AnimSit
			m.data.FishingState = player.FishingSeated
			m.data.LastMoveAt = time.Now()
			acc.broadcast("STATION_UPDATED", map[string]any{
				"player_id":      m.data.PlayerID,
				"station_id":     newStation,
				"action":         "rotate",
				"drawn_randomly": true,
				"x":              stTf.X,
				"y":              stTf.Y,
				"z":              stTf.Z,
				"yaw":            stTf.Yaw,
			}, "")
		}
	})
}

// HandleSetTimeOfDay switches or cycles the pond's time-of-day ("day", "dusk", "night") and broadcasts POND_ATMOSPHERE.
func (r *Room) HandleSetTimeOfDay(playerID, reqID, requested string) {
	r.enqueueAsync(func(acc *roomStateAccess) {
		if _, ok := acc.members[playerID]; !ok {
			return
		}
		next := requested
		if next != "day" && next != "dusk" && next != "night" {
			switch acc.conditions.TimeOfDay {
			case "day":
				next = "dusk"
			case "dusk":
				next = "night"
			default:
				next = "day"
			}
		}
		acc.conditions.TimeOfDay = next
		switch next {
		case "night":
			acc.conditions.TimeLabel = "Malam Galatama (Starlight)"
			acc.conditions.TemperatureC = 24.4
			acc.conditions.PreferredAroma = "Amis Gurih Tajam"
		case "dusk":
			acc.conditions.TimeLabel = "Sore Senja"
			acc.conditions.TemperatureC = 27.2
		default:
			acc.conditions.TimeLabel = "Siang Galatama"
			acc.conditions.TemperatureC = 30.2
		}
		acc.updateSummary()
		acc.broadcast("POND_ATMOSPHERE", map[string]any{
			"conditions":      *acc.conditions,
			"surface_clues":   *acc.hotspots,
			"weather_changed": true,
		}, "")
	})
}

var allowedSkins = map[string]bool{
	"angler_jacket_blue":    true,
	"angler_batik_gold":     true,
	"angler_emerald_subang": true,
	"angler_navy_pro":       true,
	"jersey_merah_putih":    true,
	"hoodie_malam_neon":     true,
	"kemeja_jawara_sunda":   true,
}

var allowedHats = map[string]bool{
	"cap_galatama":  true,
	"caping_sunda":  true,
	"bucket_empang": true,
	"kacamata_pro":  true,
	"peci_jawara":   true,
}

var allowedStarlights = map[string]bool{
	"starlight_green": true,
	"starlight_cyan":  true,
	"starlight_gold":  true,
}

// HandleEquipState toggles equipped rod appearance and synchronizes it to room peers.
func (r *Room) HandleEquipState(playerID string, rodEquipped bool, rodID string) {
	r.HandleEquipStateFull(playerID, rodEquipped, rodID, "", "")
}

// HandleEquipStateFull synchronizes rod equip toggle and whitelisted jersey/hat/starlight cosmetic updates to all room peers.
func (r *Room) HandleEquipStateFull(playerID string, rodEquipped bool, rodID, skinID, hatID string) {
	r.HandleEquipStateWithStarlight(playerID, rodEquipped, rodID, skinID, hatID, "")
}

func (r *Room) HandleEquipStateWithStarlight(playerID string, rodEquipped bool, rodID, skinID, hatID, starlightID string) {
	r.enqueueAsync(func(acc *roomStateAccess) {
		slot, ok := acc.members[playerID]
		if !ok || !slot.data.Connected {
			return
		}
		appearanceChanged := false
		if skinID != "" && allowedSkins[skinID] && slot.data.Appearance.CharacterSkin != skinID {
			slot.data.Appearance.CharacterSkin = skinID
			appearanceChanged = true
		}
		if hatID != "" && allowedHats[hatID] && slot.data.Appearance.HatCosmetic != hatID {
			slot.data.Appearance.HatCosmetic = hatID
			appearanceChanged = true
		}
		if starlightID != "" && allowedStarlights[starlightID] && slot.data.Appearance.StarlightCosmetic != starlightID {
			slot.data.Appearance.StarlightCosmetic = starlightID
			appearanceChanged = true
		}
		if appearanceChanged {
			acc.broadcast("PLAYER_JOINED", map[string]any{
				"player":          slot.data.Snapshot(),
				"profile_updated": true,
			}, "")
			if rodID == "" {
				return
			}
		}
		slot.data.RodEquipped = rodEquipped
		if rodID != "" {
			slot.data.Equipment.RodID = rodID
		}
		if slot.data.StationID == 0 && rodEquipped {
			slot.data.AnimState = player.AnimEquipRod
		} else if slot.data.StationID == 0 {
			slot.data.AnimState = player.AnimIdle
		}
		slot.dirtyMove = true
	})
}

// HandleEmote validates emote ID and 1.5s per-player cooldown before broadcasting to the room.
func (r *Room) HandleEmote(playerID, reqID, emoteID string) {
	r.enqueueAsync(func(acc *roomStateAccess) {
		slot, ok := acc.members[playerID]
		if !ok || !slot.data.Connected {
			return
		}
		if !allowedEmotes[emoteID] {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_INVALID_EMOTE",
				"message": ErrInvalidEmote.Error(),
			})
			return
		}
		now := time.Now()
		if now.Sub(slot.data.LastEmoteAt) < 1500*time.Millisecond {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_COOLDOWN",
				"message": security.ErrCooldownActive.Error(),
			})
			return
		}
		slot.data.LastEmoteAt = now
		acc.broadcast("PLAYER_EMOTED", map[string]any{
			"player_id": playerID,
			"emote_id":  emoteID,
		}, "")
	})
}
