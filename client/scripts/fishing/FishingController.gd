extends Node
## Interfaces local bait attachment, multi-factor casting, feeding cues, hook-setting, mouth-hook vs foul-hook
## validation, and official judge weigh-in results with NetworkManager.

const FishingStateMachineScript := preload("res://scripts/fishing/FishingStateMachine.gd")

signal bait_attached(payload: Dictionary)
signal cast_accepted(player_id: String, bobber_pos: Vector3, encounter_id: String, distance_m: float, zone: String)
signal feeding_cue_received(cue: String, ai_state: String, bait_condition: float)
signal bite_detected(encounter_id: String, intensity: String, window_ms: int)
signal hook_resolved(player_id: String, hooked: bool, reason: String, hook_location: String, foul_hooked: bool)
signal landing_completed(payload: Dictionary)
signal rule_violation_received(verdict: Dictionary)
signal catch_announced(payload: Dictionary)
signal line_cleared(player_id: String, reason: String)

var state_machine: Node
var active_encounter_id: String = ""
var hook_baited: bool = false
var current_bait_id: String = "bait_pelet_standar"
var current_bait_size: String = "medium"
var current_bait_condition: float = 0.0
var current_bait_label: String = "Belum Dipasang"
var last_cast_distance_m: float = 0.0
var last_cast_zone: String = "mid_zone"
var active_hook_location: String = ""
var active_foul_hooked: bool = false
var active_size_tier: String = "medium"

var _practice_distance := 0.0
var _practice_idle := 0.0
@onready var _fight = get_node("../FightController")
var _offline_timer: float = 0.0
var _offline_phase: String = ""


func _ready() -> void:
	state_machine = FishingStateMachineScript.new()
	add_child(state_machine)
	NetworkManager.message_received.connect(_on_ws_message)
	RoomManager.station_occupancy_changed.connect(func(_owners):
		if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE and RoomManager.local_station_id == 0:
			_reset_local_state()
	)
	RoomManager.room_left.connect(func(_r): _reset_local_state())


func _reset_local_state() -> void:
	if not _offline_phase.is_empty():
		if RoomManager._arena_node != null:
			RoomManager._arena_node.fish_visuals.hide_active_fight_fish()
		_fight.can_land = false
		_fight.current_reel_rate = 0.0
	active_encounter_id = ""
	hook_baited = false
	current_bait_condition = 0.0
	active_hook_location = ""
	active_foul_hooked = false
	_offline_phase = ""
	state_machine.transition_to(FishingStateMachineScript.State.IDLE)


func estimate_cast_landing(power: float, lateral_aim: float = 0.0, release_angle_deg: float = 42.0) -> Dictionary:
	var st_id: int = maxi(1, RoomManager.local_station_id)
	var st_pos := RoomManager.get_station_world_position(st_id)
	var clamped_p: float = clampf(power, 0.12, 1.0)

	var rod_id := String(InventoryController.equipped_loadout.get("rod_id", "rod_bamboo_starter"))
	var reel_id := String(InventoryController.equipped_loadout.get("reel_id", "reel_spin_1000"))
	var line_id := String(InventoryController.equipped_loadout.get("line_id", "line_mono_6lb"))
	var bait_id := current_bait_id if not current_bait_id.is_empty() else String(InventoryController.equipped_loadout.get("bait_id", "bait_pelet_standar"))

	var rod_cap_m: float = 20.0
	if rod_id == "rod_carbon_subang" or rod_id == "rod_titan_babon":
		rod_cap_m = 25.0

	var reel_smooth: float = 0.75
	if reel_id == "reel_baitcast_3000":
		reel_smooth = 0.88
	elif reel_id == "reel_tournament_5000":
		reel_smooth = 0.96
	var reel_factor: float = 0.93 + 0.12 * reel_smooth

	var line_aero: float = 1.04 if "pe2_braid" in line_id else (0.98 if "fluorocarbon" in line_id else 1.00)
	var bait_weight: float = 1.04 if bait_id != "bait_pelet_standar" else 1.00
	if current_bait_size == "small":
		bait_weight = 0.96
	elif current_bait_size == "large":
		bait_weight = 1.12

	var p_level: int = maxi(1, int(AuthenticationManager.profile_data.get("level", 1)))
	var skill_factor: float = 1.0 + minf(0.08, float(p_level - 1) * 0.005)
	var ang_rad: float = deg_to_rad(clampf(release_angle_deg, 18.0, 68.0) - 42.0)
	var angle_factor: float = clampf(cos(ang_rad * 1.25), 0.80, 1.0)

	var eff_max_m: float = clampf(rod_cap_m * reel_factor * line_aero * bait_weight * skill_factor * angle_factor, 15.0, 23.8)
	var carry_dist: float = 2.2 + pow(clamped_p, 0.94) * (eff_max_m - 2.2)

	var fz: float = 1.0 if st_id <= 25 else -1.0
	var lat_x: float = clampf(lateral_aim, -0.58, 0.58)
	var norm: float = sqrt(lat_x * lat_x + fz * fz)
	var nx: float = lat_x / norm
	var nz: float = fz / norm

	var w_dx: float = float(RoomManager.pond_conditions.get("wind_dir_x", 0.85))
	var w_dz: float = float(RoomManager.pond_conditions.get("wind_dir_z", 0.35))
	var w_spd: float = float(RoomManager.pond_conditions.get("wind_speed_mps", 1.8))
	var wind_resist: float = 1.0 / bait_weight
	var wind_along: float = (w_dx * nx + w_dz * nz) * w_spd

	carry_dist = clampf(carry_dist + wind_along * 0.28 * clamped_p * wind_resist, 3.6, 23.8)
	var bx: float = st_pos.x + nx * carry_dist + (w_dx * w_spd) * 0.16 * clamped_p * wind_resist
	var bz: float = st_pos.z + nz * carry_dist
	bx = clampf(clampf(bx, st_pos.x - 6.5, st_pos.x + 6.5), -26.8, 26.8)
	bz = clampf(bz, -10.8, 10.8)

	var actual_d: float = Vector2(bx - st_pos.x, bz - st_pos.z).length()
	var zone_id: String = "near_shore" if actual_d < 8.8 else ("mid_zone" if actual_d < 15.8 else "far_deep")
	return {
		"landing_pos": Vector3(bx, 0.0, bz),
		"distance_m": actual_d,
		"zone": zone_id,
		"flight_ms": 420 + int(round(actual_d * 26.0)),
	}


static func format_zone_indonesia(zone_id: String) -> String:
	match zone_id:
		"near_shore":
			return "Zona Pinggir"
		"far_deep":
			return "Zona Dalam"
		_:
			return "Zona Tengah"


func request_attach_bait(bait_id: String = "", bait_size: String = "medium") -> void:
	var chosen_id := bait_id if not bait_id.is_empty() else String(InventoryController.equipped_loadout.get("bait_id", "bait_pelet_standar"))
	if chosen_id.is_empty():
		chosen_id = "bait_pelet_standar"

	if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
		hook_baited = true
		current_bait_id = chosen_id
		current_bait_size = bait_size
		current_bait_condition = 1.0
		current_bait_label = "Umpan Siap (100%)"
		state_machine.transition_to(FishingStateMachineScript.State.SEATED_READY)
		bait_attached.emit({
			"player_id": "offline_local",
			"bait_id": chosen_id,
			"bait_size": bait_size,
			"aroma_label": "Gurih Manis",
			"texture_label": "Lembut",
		})
		return

	if RoomManager.current_mode != RoomManager.GameMode.ONLINE_MULTIPLAYER:
		return
	NetworkManager.send_message("ATTACH_BAIT", {
		"bait_id": chosen_id,
		"bait_size": bait_size,
	})


func request_cast(power: float, lateral_aim: float = 0.0, release_angle_deg: float = 42.0) -> void:
	var clamped_p: float = clampf(power, 0.12, 1.0)
	var est := estimate_cast_landing(clamped_p, lateral_aim, release_angle_deg)

	if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
		if RoomManager.local_station_id <= 0:
			RoomManager.room_status_message.emit("Duduk di salah satu Lapak terlebih dahulu sebelum melempar!")
			return
		if not hook_baited:
			RoomManager.room_status_message.emit("Pasang umpan ke mata kail terlebih dahulu melalui menu Umpan!")
			return
		var bpos: Vector3 = est["landing_pos"]
		var dist_m: float = float(est["distance_m"])
		var z_id: String = String(est["zone"])
		var f_ms: int = int(est["flight_ms"])
		hook_baited = false
		active_encounter_id = "offline_enc"
		_offline_phase = "waiting_bite"
		_offline_timer = 2.8
		last_cast_distance_m = dist_m
		last_cast_zone = z_id
		state_machine.transition_to(FishingStateMachineScript.State.WAITING_BITE)
		if RoomManager._local_player != null:
			RoomManager._local_player.on_cast_accepted(bpos, f_ms, dist_m)
		cast_accepted.emit("offline_local", bpos, active_encounter_id, dist_m, z_id)
		return

	if RoomManager.current_mode != RoomManager.GameMode.ONLINE_MULTIPLAYER:
		return
	NetworkManager.send_message("CAST_REQUEST", {
		"standing_cast": RoomManager._local_player != null and RoomManager._local_player.is_standing_cast(),
		"power": snappedf(clamped_p, 0.001),
		"dir_x": snappedf(clampf(lateral_aim, -0.58, 0.58), 0.001),
		"dir_z": 1.0,
		"distance": snappedf(float(est["distance_m"]), 0.01),
		"angle_deg": snappedf(release_angle_deg, 0.5),
	})


func request_cancel_cast() -> void:
	if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
		_reset_local_state()
		if RoomManager._local_player != null:
			RoomManager._local_player.on_line_cleared("line_retrieved")
		line_cleared.emit("offline_local", "line_retrieved")
		return
	if RoomManager.current_mode == RoomManager.GameMode.ONLINE_MULTIPLAYER:
		NetworkManager.send_message("CAST_CANCEL", {})


func request_hook() -> void:
	if RoomManager._local_player != null:
		RoomManager._local_player.on_hook_attempt()

	if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
		if _offline_phase == "biting":
			_offline_phase = "fight"
			_practice_distance = last_cast_distance_m
			_practice_idle = 0.0
			_offline_timer = 0.0
			_fight.can_land = false
			_fight.current_reel_rate = 0.0
			state_machine.transition_to(FishingStateMachineScript.State.FIGHTING)
			hook_resolved.emit("offline_local", true, "", "mouth", false)
		elif _offline_phase == "waiting_bite":
			_end_practice_loss("bite_missed")
		return

	if RoomManager.current_mode == RoomManager.GameMode.ONLINE_MULTIPLAYER:
		NetworkManager.send_message("HOOK_REQUEST", {
			"encounter_id": active_encounter_id,
		})


func request_landing() -> void:
	if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
		if _offline_phase == "fight" and _fight.can_land:
			_reset_local_state()
			state_machine.transition_to(FishingStateMachineScript.State.SEATED_READY)
			if RoomManager._local_player != null:
				RoomManager._local_player.on_fish_landed(true)
			landing_completed.emit({
				"player_id": "offline_local",
				"display_name": "Latihan Offline",
				"species_id": "lele_master",
				"species_name": "Lele Galatama Sangkuriang",
				"size_tier": "large",
				"hook_location": "mouth",
				"hook_location_label": "Mulut Ikan (SAH)",
				"is_valid_catch": true,
				"validation_status": "VALID_MOUTH_HOOK",
				"referee_notes": "SAH MAKAN DI MULUT — Latihan Offline & Ikan Dilepas.",
				"released_alive": true,
				"rarity": "rare",
				"weight_kg": 4.85,
				"gold_awarded": 0,
				"xp_awarded": 0,
			})
			line_cleared.emit("offline_local", "landed")
		return
	if RoomManager.current_mode != RoomManager.GameMode.ONLINE_MULTIPLAYER:
		return
	NetworkManager.send_message("LANDING_REQUEST", {
		"encounter_id": active_encounter_id,
	})


func _end_practice_loss(reason: String) -> void:
	_reset_local_state()
	state_machine.transition_to(FishingStateMachineScript.State.SEATED_READY)
	if RoomManager._local_player != null:
		RoomManager._local_player.on_line_cleared(reason)
	line_cleared.emit("offline_local", reason)
	RoomManager.room_status_message.emit("Ikan lepas! Gulung senar lebih cepat." if reason == "fish_escaped" else "Sambaran terlewat.")


func _practice_fight(delta: float) -> void:
	_offline_timer += delta
	var reeling: bool = _fight.current_reel_rate > 0.4
	_practice_idle = 0.0 if reeling and not _fight.can_land else _practice_idle + delta
	if _practice_idle > 8.0:
		_end_practice_loss("fish_escaped")
		return
	var pull := 0.5 + 0.5 * sin(_offline_timer * 3.6)
	if reeling:
		_practice_distance = maxf(1.6, _practice_distance - delta * (4.2 - 1.7 * pull))
	_fight.can_land = _practice_distance <= 1.8
	var tension := 0.28 + pull * 0.42 + (0.16 if reeling else 0.0)
	if RoomManager._local_player != null:
		RoomManager._local_player.on_fight_state(_practice_distance, tension, 50.0, reeling, _fight.can_land)
		if RoomManager._arena_node != null:
			RoomManager._arena_node.fish_visuals.update_active_fight_fish(
				RoomManager._local_player.get_bobber_world_position(),
				RoomManager._local_player.global_position, "large", "mouth", _practice_distance)
	_fight.fight_state_updated.emit({"distance_m":_practice_distance, "tension":tension,
		"stamina_ratio":_practice_distance / maxf(last_cast_distance_m, 1.0),
		"can_land":_fight.can_land, "drag":_fight.current_drag})


func _process(delta: float) -> void:
	if RoomManager.current_mode != RoomManager.GameMode.SINGLEPLAYER_PRACTICE or _offline_phase.is_empty():
		return
	if _offline_phase == "fight":
		_practice_fight(delta)
		return
	_offline_timer -= delta
	if _offline_timer <= 0.0:
		if _offline_phase == "waiting_bite":
			_offline_phase = "biting"
			_offline_timer = 2.2
			state_machine.transition_to(FishingStateMachineScript.State.BITING)
			if RoomManager._local_player != null:
				RoomManager._local_player.on_bite_detected()
			bite_detected.emit("offline_enc", "normal", 2200)
		elif _offline_phase == "biting":
			_end_practice_loss("bite_missed")


func _on_ws_message(msg_type: String, payload: Dictionary, _env: Dictionary) -> void:
	match msg_type:
		"BAIT_ATTACHED":
			var pid := String(payload.get("player_id", ""))
			if pid == AuthenticationManager.player_id:
				hook_baited = true
				current_bait_id = String(payload.get("bait_id", current_bait_id))
				current_bait_size = String(payload.get("bait_size", "medium"))
				current_bait_condition = 1.0
				current_bait_label = "%s (%s)" % [
					String(payload.get("aroma_label", "Gurih")),
					String(payload.get("texture_label", "Lembut")),
				]
				state_machine.transition_to(FishingStateMachineScript.State.SEATED_READY)
				bait_attached.emit(payload)

		"CAST_ACCEPTED":
			var pid := String(payload.get("player_id", ""))
			var bpos := Vector3(float(payload.get("bobber_x", 0.0)), 0.0, float(payload.get("bobber_z", 0.0)))
			var enc_id := String(payload.get("encounter_id", ""))
			var dist_m := float(payload.get("distance_m", 10.0))
			var z_id := String(payload.get("zone", "mid_zone"))
			if pid == AuthenticationManager.player_id:
				hook_baited = false
				active_encounter_id = enc_id
				last_cast_distance_m = dist_m
				last_cast_zone = z_id
				current_bait_condition = float(payload.get("bait_condition", 1.0))
				state_machine.transition_to(FishingStateMachineScript.State.WAITING_BITE)
			cast_accepted.emit(pid, bpos, enc_id, dist_m, z_id)

		"FEEDING_CUE":
			var pid := String(payload.get("player_id", ""))
			if pid == AuthenticationManager.player_id:
				var cue := String(payload.get("cue", ""))
				var ai_st := String(payload.get("ai_state", ""))
				current_bait_condition = float(payload.get("bait_condition", current_bait_condition))
				if RoomManager._local_player != null:
					RoomManager._local_player.on_feeding_cue(cue)
				feeding_cue_received.emit(cue, ai_st, current_bait_condition)

		"BITE_EVENT":
			var pid := String(payload.get("player_id", ""))
			if pid == AuthenticationManager.player_id:
				active_encounter_id = String(payload.get("encounter_id", active_encounter_id))
				current_bait_condition = float(payload.get("bait_condition", current_bait_condition))
				state_machine.transition_to(FishingStateMachineScript.State.BITING)
				bite_detected.emit(
					active_encounter_id,
					String(payload.get("intensity", "normal")),
					int(payload.get("window_ms", 2200))
				)

		"HOOK_RESULT":
			var pid := String(payload.get("player_id", ""))
			var hooked := bool(payload.get("hooked", false))
			var reason := String(payload.get("reason", ""))
			var h_loc := String(payload.get("hook_location", ""))
			var is_foul := bool(payload.get("foul_hooked", false))
			if pid == AuthenticationManager.player_id:
				hook_baited = false
				current_bait_condition = 0.0
				active_hook_location = h_loc
				active_foul_hooked = is_foul
				active_size_tier = String(payload.get("size_tier", "medium"))
				if hooked:
					state_machine.transition_to(FishingStateMachineScript.State.FIGHTING)
				else:
					active_encounter_id = ""
					state_machine.transition_to(FishingStateMachineScript.State.SEATED_READY)
			if not hooked:
				line_cleared.emit(pid, reason)
			hook_resolved.emit(pid, hooked, reason, h_loc, is_foul)

		"FIGHT_EVENT":
			var pid := String(payload.get("player_id", ""))
			var ev := String(payload.get("event", ""))
			if ev in ["bite_missed", "line_snapped", "fish_escaped", "line_retrieved"]:
				if pid == AuthenticationManager.player_id:
					active_encounter_id = ""
					hook_baited = false
					current_bait_condition = 0.0
					state_machine.transition_to(FishingStateMachineScript.State.SEATED_READY)
				line_cleared.emit(pid, ev)

		"LANDING_RESULT":
			var pid := String(payload.get("player_id", ""))
			if pid == AuthenticationManager.player_id:
				active_encounter_id = ""
				hook_baited = false
				current_bait_condition = 0.0
				state_machine.transition_to(FishingStateMachineScript.State.WEIGHING_VALIDATION)
				var new_gold := int(payload.get("gold_balance", EconomyController.gold_balance))
				EconomyController.apply_server_balances({"gold_balance": new_gold})
				if payload.has("level") and int(payload.get("level", 0)) > 0:
					AuthenticationManager.profile_data["level"] = int(payload["level"])
					AuthenticationManager.profile_data["xp"] = int(payload.get("xp", 0))
			line_cleared.emit(pid, "landed")
			landing_completed.emit(payload)

		"RULE_VIOLATION":
			rule_violation_received.emit(payload)

		"CATCH_ANNOUNCEMENT":
			catch_announced.emit(payload)
