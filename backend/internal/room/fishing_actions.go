package room

import (
	"context"
	"math"
	"strings"
	"time"

	"galatama/backend/internal/chat"
	"galatama/backend/internal/database"
	"galatama/backend/internal/fishai"
	"galatama/backend/internal/fishing"
	"galatama/backend/internal/inventory"
	"galatama/backend/internal/player"
	"galatama/backend/internal/rules"
)

func fishFamilyForSpecies(speciesID string) string {
	low := strings.ToLower(speciesID)
	switch {
	case strings.Contains(low, "patin"):
		return "patin"
	case strings.Contains(low, "bawal"):
		return "bawal"
	case strings.Contains(low, "lele"):
		return "catfish"
	default:
		return "carp"
	}
}

func (r *Room) tournamentID() string {
	if r.cfg.Tournament != nil && r.cfg.Tournament.TournamentID != "" {
		return r.cfg.Tournament.TournamentID
	}
	return ""
}

func (r *Room) pondRules() rules.PondRules {
	return rules.ForPond(r.cfg.PondID)
}

func (r *Room) stepFishingEncounters(acc *roomStateAccess, dtSec float64) {
	now := time.Now()
	for pid, enc := range acc.encounters {
		slot, ok := acc.members[pid]
		if !ok {
			delete(acc.encounters, pid)
			continue
		}
		ev := enc.Step(now, dtSec, acc.rng)
		switch ev.Type {
		case "feeding_cue", "fish_rejected_bait":
			acc.sendDirect(slot.sub, "", "FEEDING_CUE", map[string]any{
				"player_id":        pid,
				"encounter_id":     enc.EncounterID,
				"cue":              ev.Cue,
				"ai_state":         string(enc.AIState),
				"bite_style":       enc.Rolled.BiteStyle,
				"fish_family":      fishFamilyForSpecies(enc.SpeciesID),
				"bait_condition":   math.Round(enc.BaitCondition*100) / 100,
				"bait_suitability": enc.Rolled.BaitSuitability,
				"wait_elapsed_sec": int(now.Sub(enc.CastAt).Seconds()),
			})

		case "bait_dissolved":
			slot.data.HasActiveBobber = false
			slot.data.HookBaited = false
			if slot.data.StationID > 0 {
				slot.data.FishingState = player.FishingSeated
				slot.data.AnimState = player.AnimSit
			} else {
				slot.data.FishingState = player.FishingIdle
				slot.data.AnimState = player.AnimIdle
			}
			delete(acc.encounters, pid)
			r.persistFailedAttempt(enc)
			acc.sendDirect(slot.sub, "", "FEEDING_CUE", map[string]any{
				"player_id":      pid,
				"encounter_id":   enc.EncounterID,
				"cue":            ev.Cue,
				"ai_state":       string(enc.AIState),
				"bait_condition": 0.0,
			})
			acc.broadcast("FIGHT_EVENT", map[string]any{
				"player_id":    pid,
				"encounter_id": enc.EncounterID,
				"event":        ev.PublicEvent,
				"outcome":      enc.ResultState,
			}, "")

		case "bite":
			slot.data.FishingState = player.FishingBiting
			windowMs := int(enc.BiteExpiresAt.Sub(now).Milliseconds())
			if windowMs < 500 {
				windowMs = 500
			}
			acc.sendDirect(slot.sub, "", "BITE_EVENT", map[string]any{
				"player_id":      pid,
				"encounter_id":   enc.EncounterID,
				"intensity":      enc.Rolled.Intensity,
				"bite_style":     enc.Rolled.BiteStyle,
				"window_ms":      windowMs,
				"bait_condition": math.Round(enc.BaitCondition*100) / 100,
			})
			acc.broadcast("FIGHT_EVENT", map[string]any{
				"player_id": pid,
				"event":     "bobber_bite",
				"intensity": enc.Rolled.Intensity,
			}, pid)

		case "bite_missed", "line_snapped", "rod_snapped", "escaped":
			r.escapesOrSnaps.Add(1)
			slot.data.HasActiveBobber = false
			slot.data.HookBaited = false
			if slot.data.StationID > 0 {
				slot.data.FishingState = player.FishingSeated
				slot.data.AnimState = player.AnimSit
			} else {
				slot.data.FishingState = player.FishingIdle
				slot.data.AnimState = player.AnimIdle
			}
			delete(acc.encounters, pid)
			r.persistFailedAttempt(enc)
			rodDur := -1
			if ev.Type == "rod_snapped" && r.cfg.Store != nil && enc.Gear.RodID != "" {
				dctx, dcancel := context.WithTimeout(context.Background(), 1500*time.Millisecond)
				if updatedEq, errD := r.cfg.Store.AdjustEquipmentDurability(dctx, pid, enc.Gear.RodID, -35); errD == nil && updatedEq != nil {
					rodDur = updatedEq.DurabilityCurrent
				}
				dcancel()
			}
			evPayload := map[string]any{
				"player_id":      pid,
				"encounter_id":   enc.EncounterID,
				"event":          ev.PublicEvent,
				"outcome":        enc.ResultState,
				"reason":         enc.FailureReason,
				"rod_power_kg":   math.Round(enc.Gear.RodPowerKg*10) / 10,
				"line_power_kg":  math.Round(enc.Gear.LinePowerKg*10) / 10,
				"drag_pct":       int(math.Round(enc.DragConfiguration * 100)),
				"fish_size_hint": enc.Rolled.SizeTier,
			}
			if ev.Type == "rod_snapped" {
				evPayload["rod_id"] = enc.Gear.RodID
				if rodDur >= 0 {
					evPayload["rod_durability"] = rodDur
				}
			}
			acc.broadcast("FIGHT_EVENT", evPayload, "")

		case "neighbor_tangle":
			acc.sendDirect(slot.sub, "", "FIGHT_STATE", enc.ClientFightSnapshot())
			acc.sendDirect(slot.sub, "", "RULE_VIOLATION", rules.ViolationVerdict{
				Violated:    true,
				Violation:   rules.ViolationInvalidZone,
				Penalty:     rules.PenaltyWarning,
				Message:     "Ikan melintas ke jalur lapak sebelah! Arahkan joran berlawanan (Counter-Steer) agar senar tidak kusut!",
				MessageCode: "srv_viol_neighbor_tangle",
				StrikeCount: slot.data.RuleStrikes,
			})
			acc.broadcast("FIGHT_EVENT", map[string]any{
				"player_id":    pid,
				"encounter_id": enc.EncounterID,
				"event":        "neighbor_tangle",
			}, "")

		case "phase_changed":
			acc.sendDirect(slot.sub, "", "FIGHT_STATE", enc.ClientFightSnapshot())
			acc.broadcast("FIGHT_EVENT", map[string]any{
				"player_id":    pid,
				"encounter_id": enc.EncounterID,
				"event":        ev.PublicEvent,
			}, "")

		case "fight_tick":
			acc.sendDirect(slot.sub, "", "FIGHT_STATE", enc.ClientFightSnapshot())
		}
	}
}

// HandleAttachBait validates pond equipment/bait rules and mounts bait onto the angler's active hook.
func (r *Room) HandleAttachBait(playerID, reqID, baitID, baitSize string) {
	r.enqueueAsync(func(acc *roomStateAccess) {
		slot, ok := acc.members[playerID]
		if !ok || !slot.data.Connected {
			return
		}
		if slot.data.Disqualified {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_DISQUALIFIED",
				"message": "Anda telah didiskualifikasi dari sesi turnamen ini akibat pelanggaran aturan.",
			})
			return
		}
		if acc.bracket != nil && acc.bracket.Enabled && acc.bracket.Stage == "FINAL" && !acc.bracket.FinalistIDs[playerID] {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_NOT_FINALIST",
				"message": ErrNotFinalist.Error(),
			})
			return
		}
		if _, busy := acc.encounters[playerID]; busy {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_ALREADY_FISHING",
				"message": "Gulung senar terlebih dahulu sebelum memasang umpan baru.",
			})
			return
		}

		cleanBait := strings.TrimSpace(baitID)
		if cleanBait == "" {
			cleanBait = slot.data.Equipment.BaitID
		}
		if cleanBait == "" {
			cleanBait = "bait_pelet_standar"
		}
		cleanSize := strings.TrimSpace(baitSize)
		if cleanSize != "small" && cleanSize != "large" {
			cleanSize = "medium"
		}

		// Verify player holds prepared bait stack if non-starter bait is chosen
		if r.cfg.Store != nil && cleanBait != "bait_pelet_standar" {
			ctx, cancel := context.WithTimeout(context.Background(), 1500*time.Millisecond)
			inv, errI := r.cfg.Store.ListPlayerInventory(ctx, playerID)
			cancel()
			hasStock := false
			if errI == nil {
				for _, st := range inv {
					if st.ItemType == "prepared_bait" && st.ItemID == cleanBait && st.Quantity > 0 {
						hasStock = true
						break
					}
				}
			}
			if !hasStock {
				acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
					"code":    "ERR_BAIT_OUT_OF_STOCK",
					"message": "Stok racikan umpan tersebut habis — racik kembali di meja Racik Umpan.",
				})
				return
			}
		}

		slot.data.Equipment.BaitID = cleanBait
		_, _, baitProf, rodIt, lineIt, hookIt := r.resolvePlayerGearAndBaitFull(slot.data, cleanSize)

		// Enforce active pond rules on rod, line, hook, and bait ingredients!
		pr := r.pondRules()
		verdict := pr.ValidateEquipmentAndBait(1, rodIt, lineIt, hookIt, baitProf.IngredientIDs, slot.data.RuleStrikes)
		if verdict.Violated {
			slot.data.RuleStrikes = verdict.StrikeCount
			slot.data.Disqualified = verdict.Disqualified
			if r.auditor != nil {
				r.auditor.Record(playerID, r.cfg.RoomID, "galatama_rule_violation", "medium", map[string]any{
					"violation": verdict.Violation,
					"penalty":   verdict.Penalty,
				})
			}
			acc.sendDirect(slot.sub, reqID, "RULE_VIOLATION", verdict)
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_RULE_VIOLATION",
				"message": verdict.Message,
			})
			return
		}

		slot.data.HookBaited = true
		slot.data.BaitedItemID = cleanBait
		slot.data.BaitedSize = cleanSize
		slot.data.RodEquipped = true

		acc.broadcast("BAIT_ATTACHED", map[string]any{
			"player_id":           playerID,
			"bait_id":             cleanBait,
			"bait_size":           cleanSize,
			"texture_class":       baitProf.TextureClass,
			"texture_label":       baitProf.TextureLabel,
			"aroma_label":         baitProf.AromaLabel,
			"quality_tier":        baitProf.QualityTier,
			"hook_exposure":       baitProf.HookExposure,
			"water_stability_sec": baitProf.WaterStabilitySec,
		}, "")
	})
}

// HandleChumRequest lets a seated angler toss a deliberate "Ngebom / Boman" pellet ball to build a scent plume
// and draw nearby fish hotspots closer, strictly enforced by active pond rules and session caps.
func (r *Room) HandleChumRequest(playerID, reqID string, power, dirX, dirZ float64) {
	r.enqueueAsync(func(acc *roomStateAccess) {
		if *acc.state != StateActive {
			return
		}
		slot, ok := acc.members[playerID]
		if !ok || !slot.data.Connected {
			return
		}
		if slot.data.Disqualified {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_DISQUALIFIED",
				"message": "Anda telah didiskualifikasi dari sesi turnamen ini.",
			})
			return
		}
		if slot.data.StationID < 1 {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_MUST_SIT_AT_STATION",
				"message": "Duduk di lapak terlebih dahulu untuk melempar bom umpan.",
			})
			return
		}
		if _, fighting := acc.encounters[playerID]; fighting {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_ALREADY_FISHING",
				"message": "Gulung kail dulu sebelum melempar bom umpan.",
			})
			return
		}
		pr := r.pondRules()
		if !pr.AllowChummingBoman || pr.MaxChumPerSession <= 0 {
			acc.sendDirect(slot.sub, reqID, "RULE_VIOLATION", rules.ViolationVerdict{
				Violated:    true,
				Violation:   rules.ViolationIllegalBait,
				Penalty:     rules.PenaltyWarning,
				Message:     "Aturan " + pr.VenueName + " melarang Ngebom/Boman Umpan!",
				MessageCode: "srv_viol_chum_forbidden",
				MessageArgs: []string{pr.VenueName},
				StrikeCount: slot.data.RuleStrikes,
			})
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":         "ERR_CHUM_FORBIDDEN",
				"message":      "Aturan " + pr.VenueName + " melarang Ngebom/Boman Umpan.",
				"message_args": []string{pr.VenueName},
			})
			return
		}
		if slot.data.ChumUsedCount >= pr.MaxChumPerSession {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_CHUM_LIMIT_REACHED",
				"message": "Kuota Bom Umpan sesi ini sudah habis.",
			})
			return
		}
		now := time.Now()
		if !slot.data.LastChumAt.IsZero() && now.Sub(slot.data.LastChumAt) < 4*time.Second {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_CHUM_COOLDOWN",
				"message": "Tunggu beberapa detik sebelum melempar bom umpan lagi.",
			})
			return
		}

		if power < 0.2 {
			power = 0.55
		}
		if power > 1.0 {
			power = 1.0
		}
		gear, _, _, _, _, _ := r.resolvePlayerGearAndBaitFull(slot.data, "medium")
		cast, err := fishing.ValidateAndComputeCastWithEnv(fishing.CastInput{
			StationID:    slot.data.StationID,
			StationTf:    slot.data.Transform,
			Power:        power,
			DirX:         dirX,
			DirZ:         dirZ,
			RigType:      "float",
			Gear:         gear,
			WindDirX:     acc.conditions.WindDirX,
			WindDirZ:     acc.conditions.WindDirZ,
			WindSpeedMPS: acc.conditions.WindSpeedMPS,
		})
		if err != nil {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_INVALID_CHUM_POS",
				"message": err.Error(),
			})
			return
		}

		// Consume 1 Pelet Halus if stocked; allow 1 free starter panitia pellet ball on first chum if stock is 0
		consumedPelet := false
		if r.cfg.Store != nil {
			cCtx, cCancel := context.WithTimeout(context.Background(), 1500*time.Millisecond)
			_, errAdj := r.cfg.Store.AdjustInventoryItem(cCtx, playerID, "bait_ingredient", "ing_pelet_halus", -1, nil)
			cCancel()
			if errAdj == nil {
				consumedPelet = true
			} else if slot.data.ChumUsedCount > 0 {
				acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
					"code":    "ERR_NO_CHUM_PELET",
					"message": "Stok Pelet Halus habis — beli Pelet di Toko untuk Ngebom Umpan!",
				})
				return
			}
		}

		slot.data.ChumUsedCount++
		slot.data.LastChumAt = now
		slot.data.HasLastSpot = true
		slot.data.LastSpotX = cast.BobberX
		slot.data.LastSpotZ = cast.BobberZ
		slot.data.ScentPlume = math.Min(1.0, math.Round((slot.data.ScentPlume+0.48)*100)/100)

		// Pull the nearest active fish hotspot 25% closer to the freshly chummed spot
		if acc.hotspots != nil && len(*acc.hotspots) > 0 {
			bestIdx := 0
			bestD := 9999.0
			hsList := *acc.hotspots
			for i := range hsList {
				d := math.Hypot(hsList[i].X-cast.BobberX, hsList[i].Z-cast.BobberZ)
				if d < bestD {
					bestD = d
					bestIdx = i
				}
			}
			hsList[bestIdx].X = math.Round((hsList[bestIdx].X+(cast.BobberX-hsList[bestIdx].X)*0.28)*100) / 100
			hsList[bestIdx].Z = math.Round((hsList[bestIdx].Z+(cast.BobberZ-hsList[bestIdx].Z)*0.28)*100) / 100
			hsList[bestIdx].Strength = math.Min(1.0, hsList[bestIdx].Strength+0.12)
		}

		acc.broadcast("CHUM_ACCEPTED", map[string]any{
			"player_id":      playerID,
			"display_name":   slot.data.DisplayName,
			"x":              cast.BobberX,
			"z":              cast.BobberZ,
			"distance_m":     cast.DistanceM,
			"scent_plume":    slot.data.ScentPlume,
			"chum_used":      slot.data.ChumUsedCount,
			"chum_max":       pr.MaxChumPerSession,
			"consumed_pelet": consumedPelet,
		}, "")
	})
}

func (r *Room) HandleCastRequest(playerID, reqID string, power, dirX, dirZ, reqDist, releaseAngleDeg float64, standing bool) {
	r.HandleCastRequestFull(playerID, reqID, power, dirX, dirZ, reqDist, releaseAngleDeg, standing, "float", "mid")
}

func (r *Room) HandleCastRequestFull(playerID, reqID string, power, dirX, dirZ, reqDist, releaseAngleDeg float64, standing bool, rigType, depthSetting string) {
	r.enqueueAsync(func(acc *roomStateAccess) {
		if *acc.state != StateActive {
			if slot, ok := acc.members[playerID]; ok {
				acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
					"code":    "ERR_ROOM_NOT_ACTIVE",
					"message": "fishing session is not active",
				})
			}
			return
		}
		slot, ok := acc.members[playerID]
		if !ok || !slot.data.Connected {
			return
		}
		if slot.data.Disqualified {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_DISQUALIFIED",
				"message": "Anda telah didiskualifikasi dari sesi turnamen ini akibat pelanggaran aturan.",
			})
			return
		}
		if acc.bracket != nil && acc.bracket.Enabled && acc.bracket.Stage == "FINAL" && !acc.bracket.FinalistIDs[playerID] {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_NOT_FINALIST",
				"message": ErrNotFinalist.Error(),
			})
			return
		}
		if slot.data.StationID < 1 {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_MUST_SIT_AT_STATION",
				"message": fishing.ErrMustSitToCast.Error(),
			})
			return
		}
		if _, busy := acc.encounters[playerID]; busy {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_ALREADY_FISHING",
				"message": fishing.ErrAlreadyFishing.Error(),
			})
			return
		}
		if !slot.data.HookBaited {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_HOOK_NOT_BAITED",
				"message": fishing.ErrHookNotBaited.Error(),
			})
			return
		}

		_ = reqDist
		gear, baitAffinity, baitProf, rodIt, lineIt, hookIt := r.resolvePlayerGearAndBaitFull(slot.data, slot.data.BaitedSize)

		// Block casting if equipped rod is snapped/broken (durability == 0) until repaired or swapped!
		if gear.RodDurabilityCurrent == 0 && gear.DurabilityRatio == 0.0 && r.cfg.Store != nil {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_ROD_BROKEN",
				"message": "Joran Anda patah (Durabilitas 0%)! Perbaiki di Toko atau ganti joran yang lebih kuat.",
			})
			return
		}

		// Re-verify pond rules at cast moment so swapping illegal gear after baiting is blocked
		pr := r.pondRules()
		verdict := pr.ValidateEquipmentAndBait(1, rodIt, lineIt, hookIt, baitProf.IngredientIDs, slot.data.RuleStrikes)
		if verdict.Violated {
			slot.data.RuleStrikes = verdict.StrikeCount
			slot.data.Disqualified = verdict.Disqualified
			slot.data.HookBaited = false
			acc.sendDirect(slot.sub, reqID, "RULE_VIOLATION", verdict)
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_RULE_VIOLATION",
				"message": verdict.Message,
			})
			return
		}

		cleanRig := "float"
		if strings.ToLower(strings.TrimSpace(rigType)) == "glosor" {
			cleanRig = "glosor"
		}
		cleanDepth := strings.ToLower(strings.TrimSpace(depthSetting))
		if cleanDepth != "shallow" && cleanDepth != "bottom" {
			cleanDepth = "mid"
		}
		if cleanRig == "glosor" {
			cleanDepth = "bottom"
		}

		cast, err := fishing.ValidateAndComputeCastWithEnv(fishing.CastInput{
			StationID:       slot.data.StationID,
			StationTf:       slot.data.Transform,
			Power:           power,
			DirX:            dirX,
			DirZ:            dirZ,
			ReleaseAngleDeg: releaseAngleDeg,
			RigType:         cleanRig,
			Gear:            gear,
			WindDirX:        acc.conditions.WindDirX,
			WindDirZ:        acc.conditions.WindDirZ,
			WindSpeedMPS:    acc.conditions.WindSpeedMPS,
		})
		if err != nil {
			if r.auditor != nil {
				r.auditor.Record(playerID, r.cfg.RoomID, "invalid_cast_input", "low", map[string]any{"err": err.Error()})
			}
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_INVALID_CAST",
				"message": err.Error(),
			})
			return
		}

		zoneVerdict := pr.ValidateZoneAndCast(cast.Zone, cast.DistanceM, math.Abs(cast.BobberX-slot.data.Transform.X), slot.data.RuleStrikes)
		if zoneVerdict.Violated {
			slot.data.RuleStrikes = zoneVerdict.StrikeCount
			slot.data.Disqualified = zoneVerdict.Disqualified
			acc.sendDirect(slot.sub, reqID, "RULE_VIOLATION", zoneVerdict)
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_RULE_VIOLATION",
				"message": zoneVerdict.Message,
			})
			return
		}

		// Track consistent spot-baiting ("nitik / ngebom") & room aroma saturation ("bait pressure")
		if slot.data.HasLastSpot {
			spotDist := math.Hypot(cast.BobberX-slot.data.LastSpotX, cast.BobberZ-slot.data.LastSpotZ)
			if spotDist <= 1.85 {
				slot.data.ScentPlume = math.Min(1.0, math.Round((slot.data.ScentPlume+0.34)*100)/100)
			} else if spotDist > 3.6 {
				slot.data.ScentPlume = math.Max(0.0, math.Round((slot.data.ScentPlume*0.25)*100)/100)
			}
		} else {
			slot.data.HasLastSpot = true
			slot.data.ScentPlume = 0.12
		}
		slot.data.LastSpotX = cast.BobberX
		slot.data.LastSpotZ = cast.BobberZ

		var hsProx float64
		var spooked bool
		if acc.hotspots != nil {
			hsProx, spooked = fishai.EvaluateHotspotProximity(*acc.hotspots, cast.BobberX, cast.BobberZ, cast.Power, slot.data.BaitedSize)
		}

		baitPressure := 0.0
		if acc.aromaCasts != nil && acc.totalRoomCasts != nil && baitProf.AromaLabel != "" {
			acc.aromaCasts[baitProf.AromaLabel]++
			*acc.totalRoomCasts++
			if *acc.totalRoomCasts >= 6 {
				share := float64(acc.aromaCasts[baitProf.AromaLabel]) / float64(*acc.totalRoomCasts)
				if share > 0.55 {
					baitPressure = math.Min(1.0, (share-0.55)/0.45)
				}
			}
		}

		now := time.Now()
		rolled := fishai.RollEncounterForZone(acc.rng, fishai.EncounterRollContext{
			PondID:           r.cfg.PondID,
			Weather:          acc.conditions.Weather,
			TimeOfDay:        acc.conditions.TimeOfDay,
			RigType:          cleanRig,
			DepthSetting:     cleanDepth,
			WaterTempC:       acc.conditions.WaterTempC,
			WindSpeedMPS:     acc.conditions.WindSpeedMPS,
			Turbidity:        acc.conditions.Turbidity,
			Zone:             cast.Zone,
			PlayerLevel:      gear.PlayerLevel,
			BaitAffinity:     baitAffinity,
			BaitQualityTier:  baitProf.QualityTier,
			AromaLabel:       baitProf.AromaLabel,
			PreferredAroma:   acc.conditions.PreferredAroma,
			BaitPressure:     baitPressure,
			HotspotProximity: hsProx,
			ScentPlume:       slot.data.ScentPlume,
			LineVisibility:   gear.LineVisibility,
			HeavySplashSpook: spooked,
			RejectionChance:  baitProf.RejectionChance,
			DelayScale:       r.cfg.BiteDelayScale,
		})
		enc := fishing.NewEncounter(playerID, slot.data.StationID, cast, gear, rolled, now)
		acc.encounters[playerID] = enc

		// Bait is now deployed in the water; next cast will require fresh bait attachment
		slot.data.HookBaited = false
		slot.data.RodEquipped = true
		slot.data.StandingCast = standing
		slot.data.RigType = cleanRig
		slot.data.DepthSetting = cleanDepth
		slot.data.HasActiveBobber = true
		slot.data.BobberX = cast.BobberX
		slot.data.BobberZ = cast.BobberZ
		slot.data.FishingState = player.FishingWaiting
		slot.data.AnimState = player.AnimCast

		acc.broadcast("CAST_ACCEPTED", map[string]any{
			"player_id":      playerID,
			"encounter_id":   enc.EncounterID,
			"station_id":     slot.data.StationID,
			"bobber_x":       cast.BobberX,
			"bobber_z":       cast.BobberZ,
			"distance_m":     cast.DistanceM,
			"power":          cast.Power,
			"zone":           cast.Zone,
			"standing_cast":  standing,
			"rig_type":       cleanRig,
			"depth_setting":  cleanDepth,
			"flight_ms":      cast.FlightDurationMs,
			"bait_id":        gear.BaitID,
			"bait_condition": 1.0,
			"hotspot_matched": hsProx >= 0.45,
			"hotspot_hit":    hsProx >= 0.45,
			"hotspot_score":  hsProx,
			"scent_plume":    slot.data.ScentPlume,
			"spooked":        spooked,
		}, "")
	})
}

func (r *Room) HandleTwitchRequest(playerID, reqID string) {
	r.enqueueAsync(func(acc *roomStateAccess) {
		slot, ok := acc.members[playerID]
		if !ok {
			return
		}
		enc, has := acc.encounters[playerID]
		if !has {
			return
		}
		applied, saved := enc.ApplyTwitch(time.Now())
		if !applied {
			return
		}
		acc.sendDirect(slot.sub, reqID, "TWITCH_ACCEPTED", map[string]any{
			"player_id":      playerID,
			"encounter_id":   enc.EncounterID,
			"twitch_count":   enc.TwitchCount,
			"saved_ms":       int(saved.Milliseconds()),
			"bait_condition": math.Round(enc.BaitCondition*100) / 100,
		})
	})
}

func (r *Room) HandleCancelCast(playerID, reqID string) {
	r.enqueueAsync(func(acc *roomStateAccess) {
		slot, ok := acc.members[playerID]
		if !ok {
			return
		}
		enc, has := acc.encounters[playerID]
		if !has {
			return
		}
		delete(acc.encounters, playerID)
		slot.data.HasActiveBobber = false
		slot.data.HookBaited = false
		if slot.data.StationID > 0 {
			slot.data.FishingState = player.FishingSeated
			slot.data.AnimState = player.AnimSit
		} else {
			slot.data.FishingState = player.FishingIdle
			slot.data.AnimState = player.AnimIdle
		}
		enc.ResultState = "no_bite"
		r.persistFailedAttempt(enc)
		acc.broadcast("FIGHT_EVENT", map[string]any{
			"player_id":    playerID,
			"encounter_id": enc.EncounterID,
			"event":        "line_retrieved",
			"outcome":      "no_bite",
		}, "")
	})
}

func (r *Room) HandleHookRequest(playerID, reqID, encounterID string) {
	r.enqueueAsync(func(acc *roomStateAccess) {
		slot, ok := acc.members[playerID]
		if !ok || !slot.data.Connected {
			return
		}
		enc, has := acc.encounters[playerID]
		if !has {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_NO_ENCOUNTER",
				"message": fishing.ErrNoActiveEncounter.Error(),
			})
			return
		}
		if encounterID != "" && encounterID != enc.EncounterID {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_ENCOUNTER_MISMATCH",
				"message": fishing.ErrEncounterMismatch.Error(),
			})
			return
		}

		hooked, hookLoc, reason := enc.AttemptHookWithRng(time.Now(), acc.rng)
		slot.data.HookBaited = false
		if hooked {
			slot.data.FishingState = player.FishingFighting
			slot.data.AnimState = player.AnimFight
			acc.broadcast("HOOK_RESULT", map[string]any{
				"player_id":     playerID,
				"encounter_id":  enc.EncounterID,
				"hooked":        true,
				"hook_location": string(hookLoc),
				"foul_hooked":   !hookLoc.IsMouthValid(),
				"size_tier":     enc.Rolled.SizeTier,
				"species_id":    enc.SpeciesID,
				"fish_family":   fishFamilyForSpecies(enc.SpeciesID),
				"rod_power_kg":  math.Round(enc.Gear.RodPowerKg*10) / 10,
				"line_power_kg": math.Round(enc.Gear.LinePowerKg*10) / 10,
				"reason":        reason,
			}, "")
			acc.sendDirect(slot.sub, reqID, "FIGHT_STATE", enc.ClientFightSnapshot())
		} else {
			delete(acc.encounters, playerID)
			slot.data.HasActiveBobber = false
			slot.data.FishingState = player.FishingSeated
			slot.data.AnimState = player.AnimSit
			r.persistFailedAttempt(enc)
			acc.broadcast("HOOK_RESULT", map[string]any{
				"player_id":     playerID,
				"encounter_id":  enc.EncounterID,
				"hooked":        false,
				"hook_location": "",
				"foul_hooked":   false,
				"reason":        reason,
			}, "")
		}
	})
}

func (r *Room) HandleReelAction(playerID, reqID, encounterID string, reelRate, rodAngleDeg float64) {
	r.HandleReelActionFull(playerID, reqID, encounterID, reelRate, rodAngleDeg, 0.0)
}

func (r *Room) HandleReelActionFull(playerID, reqID, encounterID string, reelRate, rodAngleDeg, rodSteer float64) {
	r.enqueueAsync(func(acc *roomStateAccess) {
		slot, ok := acc.members[playerID]
		if !ok || !slot.data.Connected {
			return
		}
		enc, has := acc.encounters[playerID]
		if !has || enc.HookedAt.IsZero() {
			return
		}
		if encounterID != "" && encounterID != enc.EncounterID {
			return
		}
		anomaly, err := enc.ApplyReelInputFull(reelRate, rodAngleDeg, rodSteer)
		if anomaly && r.auditor != nil {
			r.auditor.Record(playerID, r.cfg.RoomID, "fight_reel_input_anomaly", "medium", map[string]any{
				"reel_rate": reelRate,
				"rod_angle": rodAngleDeg,
				"rod_steer": rodSteer,
			})
		}
		if err != nil {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_INVALID_FIGHT_INPUT",
				"message": err.Error(),
			})
		}
	})
}

func (r *Room) HandleDragUpdate(playerID, reqID, encounterID string, drag float64) {
	r.enqueueAsync(func(acc *roomStateAccess) {
		slot, ok := acc.members[playerID]
		if !ok || !slot.data.Connected {
			return
		}
		enc, has := acc.encounters[playerID]
		if !has {
			return
		}
		if encounterID != "" && encounterID != enc.EncounterID {
			return
		}
		anomaly, err := enc.ApplyDragInput(drag)
		if anomaly && r.auditor != nil {
			r.auditor.Record(playerID, r.cfg.RoomID, "fight_drag_input_anomaly", "medium", map[string]any{"drag": drag})
		}
		if err != nil {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_INVALID_DRAG",
				"message": err.Error(),
			})
		}
	})
}

func (r *Room) HandleLandingRequest(playerID, reqID, encounterID string) {
	r.enqueueAsync(func(acc *roomStateAccess) {
		if *acc.state != StateActive {
			return
		}
		slot, ok := acc.members[playerID]
		if !ok || !slot.data.Connected {
			return
		}
		enc, has := acc.encounters[playerID]
		if !has {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_NO_ENCOUNTER",
				"message": fishing.ErrNoActiveEncounter.Error(),
			})
			return
		}
		if encounterID != "" && encounterID != enc.EncounterID {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_ENCOUNTER_MISMATCH",
				"message": fishing.ErrEncounterMismatch.Error(),
			})
			return
		}

		now := time.Now()
		pr := r.pondRules()
		finalized, err := enc.FinalizeLandingWithRules(now, slot.data.VIPActive, pr, slot.data.Disqualified, slot.data.RuleStrikes)
		if err != nil {
			if enc.FishDistanceM > 6.0 && r.auditor != nil {
				r.auditor.Record(playerID, r.cfg.RoomID, "premature_landing_attempt", "high", map[string]any{
					"distance_m": enc.FishDistanceM,
				})
			}
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_LANDING_INVALID",
				"message": err.Error(),
			})
			return
		}

		delete(acc.encounters, playerID)
		slot.data.HasActiveBobber = false
		slot.data.HookBaited = false
		slot.data.FishingState = player.FishingSeated

		var newGold int64
		var newLevel int
		var newXP int64

		// Always read current balance so UI stays synced even when foul-hook awards 0 Gold
		catchPersisted := true
		if r.cfg.Store != nil {
			ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
			if prof0, curr0, err0 := r.cfg.Store.GetProfileAndCurrencies(ctx, playerID); err0 == nil {
				if curr0 != nil {
					newGold = curr0.GoldBalance
				}
				if prof0 != nil {
					newLevel = prof0.Level
					newXP = prof0.XP
				}
			}

			// 1. Commit authoritative catch / attempt record FIRST before mutating bait or gear wear (B14).
			if finalized.IsValidCatch {
				attempt := database.FishingAttempt{
					EncounterID:     finalized.EncounterID,
					UserID:          playerID,
					RoomID:          r.cfg.RoomID,
					PondID:          r.cfg.PondID,
					StationNumber:   slot.data.StationID,
					RodID:           enc.Gear.RodID,
					BaitItemID:      enc.Gear.BaitID,
					Outcome:         "landed",
					HookLocation:    string(finalized.HookLocation),
					SpeciesID:       finalized.SpeciesID,
					WeightKg:        finalized.WeightKg,
					FightDurationMs: finalized.FightDurationMs,
					CreatedAt:       now.UTC(),
				}
				catchRec := database.CatchRecord{
					EncounterID:  finalized.EncounterID,
					UserID:       playerID,
					RoomID:       r.cfg.RoomID,
					TournamentID: r.tournamentID(),
					PondID:       r.cfg.PondID,
					SpeciesID:    finalized.SpeciesID,
					SpeciesName:  finalized.SpeciesName,
					Rarity:       finalized.Rarity,
					WeightKg:     finalized.WeightKg,
					LengthCm:     finalized.LengthCm,
					HookLocation: string(finalized.HookLocation),
					IsValidCatch: true,
					IsTrophy:     finalized.IsTrophy,
					GoldAwarded:  finalized.GoldAwarded,
					XPAwarded:    finalized.XPAwarded,
					CaughtAt:     now.UTC(),
				}
				_, prof, curr, _, errDB := r.cfg.Store.RecordLandedCatch(ctx, attempt, catchRec, "catch_reward:"+finalized.EncounterID)
				if errDB != nil {
					catchPersisted = false
					if r.logger != nil {
						r.logger.Error("record_landed_catch_failed", "encounter_id", finalized.EncounterID, "user_id", playerID, "error", errDB)
					}
				} else {
					slot.data.AnimState = player.AnimCelebrate
					slot.data.LastCatchSpecies = finalized.SpeciesID
					slot.data.LastCatchWeightKg = finalized.WeightKg
					slot.data.SessionCatchCount++
					if prof != nil && curr != nil {
						newGold = curr.GoldBalance
						newLevel = prof.Level
						newXP = prof.XP
					}
					if r.cfg.OnValidCatch != nil {
						r.cfg.OnValidCatch(playerID, finalized.WeightKg)
					}
				}
			} else {
				// FOUL-HOOKED FISH: Record audit attempt ONLY — ZERO official catch record, ZERO Gold, ZERO XP!
				slot.data.AnimState = player.AnimSit
				if errAtt := r.cfg.Store.RecordFishingAttempt(ctx, database.FishingAttempt{
					EncounterID:     finalized.EncounterID,
					UserID:          playerID,
					RoomID:          r.cfg.RoomID,
					PondID:          r.cfg.PondID,
					StationNumber:   slot.data.StationID,
					RodID:           enc.Gear.RodID,
					BaitItemID:      enc.Gear.BaitID,
					Outcome:         "foul_hooked",
					HookLocation:    string(finalized.HookLocation),
					SpeciesID:       finalized.SpeciesID,
					WeightKg:        finalized.WeightKg,
					FightDurationMs: finalized.FightDurationMs,
					CreatedAt:       now.UTC(),
				}); errAtt != nil && r.logger != nil {
					r.logger.Warn("record_foul_attempt_failed", "encounter_id", finalized.EncounterID, "error", errAtt)
				}
			}

			// 2. Apply bait consumption & gear wear only after catch settlement succeeded (never burn stock on failed DB write).
			if catchPersisted {
				if enc.Gear.BaitID != "" && enc.Gear.BaitID != "bait_pelet_standar" {
					st, errB := r.cfg.Store.AdjustInventoryItem(ctx, playerID, "prepared_bait", enc.Gear.BaitID, -1, nil)
					if errB != nil || (st != nil && st.Quantity <= 0) {
						_, _ = r.cfg.Store.EquipBait(ctx, playerID, "bait_pelet_standar")
						slot.data.Equipment.BaitID = "bait_pelet_standar"
					}
				}
				wearPts := 1
				if finalized.WeightKg >= 5.0 {
					wearPts = 2
				}
				if finalized.WeightKg >= 8.5 {
					wearPts = 3
				}
				if enc.Gear.RodID != "" {
					if _, errW := r.cfg.Store.AdjustEquipmentDurability(ctx, playerID, enc.Gear.RodID, -wearPts); errW != nil && r.logger != nil {
						r.logger.Warn("rod_wear_update_failed", "user_id", playerID, "rod_id", enc.Gear.RodID, "error", errW)
					}
				}
				if enc.Gear.ReelID != "" {
					if _, errW := r.cfg.Store.AdjustEquipmentDurability(ctx, playerID, enc.Gear.ReelID, -wearPts); errW != nil && r.logger != nil {
						r.logger.Warn("reel_wear_update_failed", "user_id", playerID, "reel_id", enc.Gear.ReelID, "error", errW)
					}
				}
				if enc.Gear.LineID != "" {
					if _, errW := r.cfg.Store.AdjustEquipmentDurability(ctx, playerID, enc.Gear.LineID, -(wearPts + 1)); errW != nil && r.logger != nil {
						r.logger.Warn("line_wear_update_failed", "user_id", playerID, "line_id", enc.Gear.LineID, "error", errW)
					}
				}
			}
			cancel()
		} else if finalized.IsValidCatch {
			slot.data.AnimState = player.AnimCelebrate
			slot.data.LastCatchSpecies = finalized.SpeciesID
			slot.data.LastCatchWeightKg = finalized.WeightKg
			slot.data.SessionCatchCount++
		}

		// MANDATORY GALATAMA RULE: ONLY mouth-hooked valid catches enter official leaderboard & trophy announcements!
		newPondRecord := false
		if finalized.IsValidCatch {
			r.validCatches.Add(1)
			acc.board.RecordCatchWithMeta(
				playerID,
				slot.data.DisplayName,
				slot.data.Appearance.AvatarID,
				finalized.SpeciesID,
				finalized.WeightKg,
				slot.data.StationID,
				finalized.HasJackpotRibbon,
				now.UTC(),
			)
			if acc.clanWar != nil {
				acc.clanWar.recordValidCatch(slot.data.ClanTag, finalized.WeightKg)
				acc.clanWar.recountTeams(acc.members)
				acc.broadcast("CLAN_WAR_STATE", *acc.clanWar, "")
			}
			if r.cfg.HallOfFame != nil {
				newPondRecord, _ = r.cfg.HallOfFame.ObserveValidCatch(
					r.cfg.PondID,
					slot.data.DisplayName,
					finalized.SpeciesName,
					finalized.WeightKg,
					slot.data.StationID,
				)
			}
		} else {
			r.foulHooks.Add(1)
			acc.sendDirect(slot.sub, reqID, "RULE_VIOLATION", rules.ViolationVerdict{
				Violated:    true,
				Violation:   rules.ViolationFoulHook,
				Penalty:     rules.PenaltyInvalidCatch,
				Message:     finalized.RefereeNotes,
				StrikeCount: slot.data.RuleStrikes,
			})
		}

		acc.broadcast("LANDING_RESULT", map[string]any{
			"player_id":           playerID,
			"display_name":        slot.data.DisplayName,
			"encounter_id":        finalized.EncounterID,
			"species_id":          finalized.SpeciesID,
			"species_name":        finalized.SpeciesName,
			"size_tier":           finalized.SizeTier,
			"rarity":              finalized.Rarity,
			"weight_kg":           finalized.WeightKg,
			"length_cm":           finalized.LengthCm,
			"hook_location":       string(finalized.HookLocation),
			"hook_location_label": finalized.HookLocationLabel,
			"is_valid_catch":      finalized.IsValidCatch,
			"validation_status":   finalized.ValidationStatus,
			"referee_notes":       finalized.RefereeNotes,
			"released_alive":      finalized.ReleasedAlive,
			"is_babon":            finalized.IsBabon,
			"is_jackpot":          finalized.IsJackpot,
			"has_jackpot_ribbon":  finalized.HasJackpotRibbon,
			"ribbon_bonus_gold":   finalized.RibbonBonusGold,
			"is_new_pond_record":  newPondRecord,
			"is_trophy":           finalized.IsTrophy,
			"gold_awarded":        finalized.GoldAwarded,
			"xp_awarded":          finalized.XPAwarded,
			"fight_duration_ms":   finalized.FightDurationMs,
			"gold_balance":        newGold,
			"level":               newLevel,
			"xp":                  newXP,
		}, "")

		if finalized.IsValidCatch && (finalized.IsTrophy || finalized.HasJackpotRibbon || finalized.WeightKg >= 4.5) {
			acc.broadcast("CATCH_ANNOUNCEMENT", map[string]any{
				"player_id":          playerID,
				"display_name":       slot.data.DisplayName,
				"clan_tag":           slot.data.ClanTag,
				"species_id":         finalized.SpeciesID,
				"species_name":       finalized.SpeciesName,
				"rarity":             finalized.Rarity,
				"weight_kg":          finalized.WeightKg,
				"hook_location":      string(finalized.HookLocation),
				"is_babon":           finalized.IsBabon,
				"is_jackpot":         finalized.IsJackpot,
				"has_jackpot_ribbon": finalized.HasJackpotRibbon,
				"is_new_pond_record": newPondRecord,
				"is_trophy":          finalized.IsTrophy,
				"station_id":         slot.data.StationID,
			}, "")
		}

		if finalized.IsValidCatch {
			acc.broadcast("LEADERBOARD_UPDATE", map[string]any{
				"mode":       acc.rankMode,
				"entries":    acc.board.Snapshot(),
				"categories": acc.board.CategoriesSnapshot(),
			}, "")
		}
	})
}

// InspectOrMutateEncounterForTest runs fn safely inside the single-goroutine room actor for deterministic Go acceptance tests.
// Never exposed over HTTP or WebSocket.
func (r *Room) InspectOrMutateEncounterForTest(playerID string, fn func(enc *fishing.Encounter)) bool {
	done := make(chan bool, 1)
	r.enqueueAsync(func(acc *roomStateAccess) {
		enc, ok := acc.encounters[playerID]
		if ok && enc != nil && fn != nil {
			fn(enc)
		}
		done <- ok
	})
	return <-done
}

func (r *Room) HandleRoomChat(playerID, reqID, rawText string) {
	r.enqueueAsync(func(acc *roomStateAccess) {
		slot, ok := acc.members[playerID]
		if !ok || !slot.data.Connected {
			return
		}
		now := time.Now()
		if now.Sub(slot.data.LastChatAt) < 1100*time.Millisecond {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_CHAT_RATE_LIMITED",
				"message": "please wait before sending another chat message",
			})
			return
		}
		clean, err := chat.ValidateMessage(rawText)
		if err != nil {
			acc.sendDirect(slot.sub, reqID, "ERROR", map[string]any{
				"code":    "ERR_INVALID_CHAT",
				"message": err.Error(),
			})
			return
		}
		slot.data.LastChatAt = now

		payload := map[string]any{
			"sender_id":    playerID,
			"display_name": slot.data.DisplayName,
			"clan_tag":     slot.data.ClanTag,
			"channel":      "room",
			"message":      clean,
			"ts":           now.UnixMilli(),
		}

		for targetID, targetSlot := range acc.members {
			if !targetSlot.data.Connected || targetSlot.sub == nil {
				continue
			}
			if targetID != playerID && acc.isBlocked(playerID, targetID) {
				continue
			}
			acc.sendDirect(targetSlot.sub, "", "CHAT_RECEIVED", payload)
		}
	})
}

func (r *Room) RefreshPlayerProfile(playerID string, prof *database.PlayerProfile) {
	if prof == nil {
		return
	}
	r.enqueueAsync(func(acc *roomStateAccess) {
		slot, ok := acc.members[playerID]
		if !ok {
			return
		}
		slot.data.DisplayName = prof.DisplayName
		slot.data.ClanTag = prof.ClanTag
		slot.data.VIPTier = prof.VIPTier
		slot.data.VIPActive = prof.IsVIPActive(time.Now().UTC())
		wc := prof.WearCap
		slot.data.Appearance = player.Appearance{
			AvatarID:          prof.AvatarID,
			CharacterSkin:     prof.CharacterSkin,
			HatCosmetic:       prof.HatCosmetic,
			StarlightCosmetic: prof.StarlightCosmetic,
			Gender:            prof.Gender,
			Hairstyle:         prof.Hairstyle,
			HairColor:         prof.HairColor,
			SkinTone:          prof.SkinTone,
			WearCap:           &wc,
		}
		slot.data.Equipment = player.EquipmentConfig{
			RodID:  prof.EquippedRodID,
			ReelID: prof.EquippedReelID,
			LineID: prof.EquippedLineID,
			HookID: prof.EquippedHookID,
			BaitID: prof.EquippedBaitID,
		}
		acc.broadcast("PLAYER_JOINED", map[string]any{
			"player":          slot.data.Snapshot(),
			"profile_updated": true,
		}, "")
	})
}

func (r *Room) resolvePlayerGearAndBaitFull(
	rp *player.RoomPlayer,
	baitSize string,
) (
	fishing.GearStats,
	map[string]float64,
	inventory.BaitPhysicsProfile,
	database.EquipmentItem,
	database.EquipmentItem,
	database.EquipmentItem,
) {
	baitProf := inventory.DefaultStarterBaitProfile()
	if r.cfg.BaitLookup != nil && rp.Equipment.BaitID != "" && rp.Equipment.BaitID != "bait_pelet_standar" {
		baitProf = r.cfg.BaitLookup(rp.PlayerID, rp.Equipment.BaitID)
	}
	if baitSize == "small" {
		baitProf.HookExposure = math.Min(0.90, baitProf.HookExposure+0.12)
		baitProf.BaitWeightRatio = 0.96
	} else if baitSize == "large" {
		baitProf.HookExposure = math.Max(0.20, baitProf.HookExposure-0.16)
		baitProf.BaitWeightRatio = 1.12
	}

	gear := fishing.GearStats{
		RodID:             rp.Equipment.RodID,
		ReelID:            rp.Equipment.ReelID,
		LineID:            rp.Equipment.LineID,
		HookID:            rp.Equipment.HookID,
		BaitID:            rp.Equipment.BaitID,
		MaxTensionKg:         6.2,
		LinePowerKg:          5.8,
		RodPowerKg:           6.5,
		CastDistanceM:        20.0,
		DragSmoothness:       0.75,
		LineAeroFactor:       1.00,
		LineVisibility:       0.16,
		LineStretch:          0.14,
		IsBarbless:           true,
		BaitWeightRatio:      baitProf.BaitWeightRatio,
		DurabilityRatio:      1.00,
		RodDurabilityCurrent: 100,
		HookExposure:         baitProf.HookExposure,
		WaterStabilitySec: baitProf.WaterStabilitySec,
		BaitQualityTier:   baitProf.QualityTier,
		BaitTextureClass:  baitProf.TextureClass,
		PlayerLevel:       1,
	}
	affinity := baitProf.SpeciesAffinity
	if len(affinity) == 0 {
		affinity = map[string]float64{"lele_master": 1.08, "ikan_mas": 1.05}
	}

	rodIt := database.EquipmentItem{ID: "rod_bamboo_starter", Name: "Joran Standar", MaxTensionKg: 6.5, CastDistanceM: 20.0}
	lineIt := database.EquipmentItem{ID: "line_mono_6lb", Name: "Senar 6lb", MaxTensionKg: 5.8}
	hookIt := database.EquipmentItem{
		ID:           "hook_carbon_s6",
		Name:         "Kail Tunggal Barbless #6",
		MaxTensionKg: 7.0,
		Stats:        map[string]string{"hook_type": "single_barbless", "hook_size": "6", "barbless": "true", "max_hooks": "1"},
	}

	if r.cfg.Store == nil {
		return gear, affinity, baitProf, rodIt, lineIt, hookIt
	}

	ctx, cancel := context.WithTimeout(context.Background(), 1500*time.Millisecond)
	defer cancel()

	if prof, _, errP := r.cfg.Store.GetProfileAndCurrencies(ctx, rp.PlayerID); errP == nil && prof != nil {
		gear.PlayerLevel = prof.Level
	}

	catalog, err := r.cfg.Store.ListEquipmentCatalog(ctx)
	if err == nil {
		byID := make(map[string]database.EquipmentItem, len(catalog))
		for _, it := range catalog {
			byID[it.ID] = it
		}
		if v, ok := byID[rp.Equipment.RodID]; ok {
			rodIt = v
		}
		reel := byID[rp.Equipment.ReelID]
		if v, ok := byID[rp.Equipment.LineID]; ok {
			lineIt = v
		}
		if v, ok := byID[rp.Equipment.HookID]; ok {
			hookIt = v
		}

		minLink := 100.0
		for _, v := range []float64{rodIt.MaxTensionKg, reel.MaxTensionKg, lineIt.MaxTensionKg, hookIt.MaxTensionKg} {
			if v > 0 && v < minLink {
				minLink = v
			}
		}
		if minLink < 100.0 {
			gear.MaxTensionKg = minLink
		}
		if lineIt.MaxTensionKg > 0 {
			gear.LinePowerKg = lineIt.MaxTensionKg
		}
		if rodIt.MaxTensionKg > 0 {
			gear.RodPowerKg = rodIt.MaxTensionKg
		}
		if rodIt.CastDistanceM > 0 {
			gear.CastDistanceM = rodIt.CastDistanceM
		}
		if reel.DragSmoothness > 0 {
			gear.DragSmoothness = reel.DragSmoothness
		}
		if strings.Contains(lineIt.ID, "neklin") {
			gear.LineAeroFactor = 0.96
			gear.LineStretch = 0.01 // Wire/Neklin leader: zero stretch & 100% immune to Bawal razor teeth!
			gear.LineVisibility = 0.30
		} else if strings.Contains(lineIt.ID, "pe2_braid") || strings.Contains(lineIt.ID, "pe5_monster") {
			gear.LineAeroFactor = 1.05
			gear.LineStretch = 0.02
			gear.LineVisibility = 0.34
		} else if strings.Contains(lineIt.ID, "fluorocarbon") {
			gear.LineAeroFactor = 0.98
			gear.LineStretch = 0.07
			gear.LineVisibility = 0.24
		} else {
			gear.LineStretch = 0.14
			gear.LineVisibility = 0.16
		}
		gear.IsBarbless = hookIt.Stats["barbless"] != "false"
		if owned, errO := r.cfg.Store.ListOwnedEquipment(ctx, rp.PlayerID); errO == nil {
			for _, o := range owned {
				if o.EquipmentID == rodIt.ID && rodIt.DurabilityMax > 0 {
					gear.RodDurabilityCurrent = o.DurabilityCurrent
					gear.DurabilityRatio = float64(o.DurabilityCurrent) / float64(rodIt.DurabilityMax)
					break
				}
			}
		}
	}

	if rp.Equipment.BaitID != "" && strings.TrimSpace(rp.Equipment.BaitID) != "bait_pelet_standar" {
		inv, errI := r.cfg.Store.ListPlayerInventory(ctx, rp.PlayerID)
		if errI == nil {
			for _, st := range inv {
				if st.ItemType == "prepared_bait" && st.ItemID == rp.Equipment.BaitID && st.Quantity > 0 && len(st.Affinity) > 0 {
					affinity = st.Affinity
					break
				}
			}
		}
	}
	return gear, affinity, baitProf, rodIt, lineIt, hookIt
}

func (r *Room) persistFailedAttempt(enc *fishing.Encounter) {
	if r.cfg.Store == nil || enc == nil {
		return
	}
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	_ = r.cfg.Store.RecordFishingAttempt(ctx, database.FishingAttempt{
		EncounterID:     enc.EncounterID,
		UserID:          enc.PlayerID,
		RoomID:          r.cfg.RoomID,
		PondID:          r.cfg.PondID,
		StationNumber:   enc.StationID,
		RodID:           enc.Gear.RodID,
		BaitItemID:      enc.Gear.BaitID,
		Outcome:         enc.ResultState,
		HookLocation:    string(enc.HookLocation),
		SpeciesID:       enc.SpeciesID,
		WeightKg:        enc.FishWeightKg,
		FightDurationMs: int(enc.FightDuration.Milliseconds()),
		CreatedAt:       time.Now().UTC(),
	})
}

func (r *Room) distributeTournamentPrizes(ctx context.Context, results []database.TournamentResultRecord) {
	if r.cfg.Store == nil {
		return
	}
	tID := r.tournamentID()
	if tID == "" {
		tID = r.cfg.RoomID
	}

	type pendingMut struct {
		mut database.CurrencyMutation
	}
	pending := make([]pendingMut, 0, len(results)*2)
	for _, res := range results {
		if res.RewardGold > 0 {
			pending = append(pending, pendingMut{mut: database.CurrencyMutation{
				UserID:         res.UserID,
				IdempotencyKey: "tourney_prize_gold:" + tID + ":" + res.UserID,
				Currency:       database.CurrencyGold,
				Delta:          res.RewardGold,
				Reason:         "tournament_prize",
				ReferenceType:  "tournament",
				ReferenceID:    tID,
			}})
		}
		if res.RewardTickets > 0 {
			pending = append(pending, pendingMut{mut: database.CurrencyMutation{
				UserID:         res.UserID,
				IdempotencyKey: "tourney_prize_ticket:" + tID + ":" + res.UserID,
				Currency:       database.CurrencyTicket,
				Delta:          int64(res.RewardTickets),
				Reason:         "tournament_prize",
				ReferenceType:  "tournament",
				ReferenceID:    tID,
			}})
		}
	}

	// Persist payouts into durable outbox FIRST when supported so even a process crash recovers them on restart (B13).
	if outbox, ok := r.cfg.Store.(database.TournamentPayoutOutbox); ok && len(pending) > 0 {
		outItems := make([]database.TournamentPayoutOutboxItem, 0, len(pending))
		for _, item := range pending {
			outItems = append(outItems, database.TournamentPayoutOutboxItem{
				IdempotencyKey: item.mut.IdempotencyKey,
				TournamentID:   tID,
				UserID:         item.mut.UserID,
				Currency:       item.mut.Currency,
				Delta:          item.mut.Delta,
			})
		}
		eCtx, cancel := context.WithTimeout(ctx, 4*time.Second)
		if errE := outbox.EnqueueTournamentPayouts(eCtx, outItems); errE != nil && r.logger != nil {
			r.logger.Error("tournament_payout_outbox_enqueue_failed", "tournament_id", tID, "error", errE)
		}
		cancel()
	}

	attemptDelivery := func(dCtx context.Context, list []pendingMut, needFinalize bool) ([]pendingMut, bool) {
		if outbox, ok := r.cfg.Store.(database.TournamentPayoutOutbox); ok && len(list) > 0 {
			oCtx, cancel := context.WithTimeout(dCtx, 4*time.Second)
			_, remCount, errO := outbox.DrainPendingTournamentPayouts(oCtx, len(list)+16)
			cancel()
			if errO == nil && remCount == 0 {
				list = nil
			}
		}
		remaining := make([]pendingMut, 0)
		for _, item := range list {
			cCtx, cancel := context.WithTimeout(dCtx, 4*time.Second)
			_, _, err := r.cfg.Store.ApplyCurrencyMutation(cCtx, item.mut)
			cancel()
			if err != nil {
				remaining = append(remaining, item)
				if r.logger != nil {
					r.logger.Error("tournament_prize_payout_failed",
						"tournament_id", tID,
						"user_id", item.mut.UserID,
						"currency", item.mut.Currency,
						"delta", item.mut.Delta,
						"error", err,
					)
				}
			}
		}
		stillNeedFinalize := needFinalize
		if needFinalize && r.tournamentID() != "" {
			fCtx, cancel := context.WithTimeout(dCtx, 4*time.Second)
			errF := r.cfg.Store.FinalizeTournamentResults(fCtx, r.tournamentID(), results)
			cancel()
			if errF != nil {
				if r.logger != nil {
					r.logger.Error("finalize_tournament_results_failed", "tournament_id", r.tournamentID(), "error", errF)
				}
			} else {
				stillNeedFinalize = false
			}
		}
		return remaining, stillNeedFinalize
	}

	// Fast synchronous attempts (3 retries with short backoff) before returning control to room loop
	rem, needFin := attemptDelivery(ctx, pending, true)
	for retry := 1; retry <= 2 && (len(rem) > 0 || needFin); retry++ {
		select {
		case <-ctx.Done():
			break
		case <-time.After(time.Duration(retry*150) * time.Millisecond):
		}
		rem, needFin = attemptDelivery(ctx, rem, needFin)
	}

	// If storage is temporarily down, continue durable background idempotent retry so zero player rewards are ever lost!
	if len(rem) > 0 || needFin {
		go func(remCopy []pendingMut, finCopy bool) {
			backoff := 500 * time.Millisecond
			for attempt := 1; attempt <= 20 && (len(remCopy) > 0 || finCopy); attempt++ {
				select {
				case <-ctx.Done():
					// Final best-effort flush on graceful shutdown
					bgCtx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
					remCopy, finCopy = attemptDelivery(bgCtx, remCopy, finCopy)
					cancel()
					return
				case <-time.After(backoff):
				}
				remCopy, finCopy = attemptDelivery(ctx, remCopy, finCopy)
				if backoff < 10*time.Second {
					backoff *= 2
				}
			}
			if len(remCopy) == 0 && !finCopy && r.logger != nil {
				r.logger.Info("tournament_prize_payout_recovered", "tournament_id", tID)
			}
		}(rem, needFin)
	}
}
