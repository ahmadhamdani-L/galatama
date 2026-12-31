extends Node
## Interfaces local bait attachment, multi-factor casting, feeding cues, hook-setting, mouth-hook vs foul-hook
## validation, and official judge weigh-in results with NetworkManager.

const FishingStateMachineScript := preload("res://scripts/fishing/FishingStateMachine.gd")

signal bait_attached(payload: Dictionary)
signal chum_accepted(payload: Dictionary)
signal cast_accepted(player_id: String, bobber_pos: Vector3, encounter_id: String, distance_m: float, zone: String)
signal cast_tactical_feedback(payload: Dictionary)
signal feeding_cue_received(cue: String, ai_state: String, bait_condition: float)
signal bite_detected(encounter_id: String, intensity: String, window_ms: int)
signal hook_resolved(player_id: String, hooked: bool, reason: String, hook_location: String, foul_hooked: bool)
signal landing_completed(payload: Dictionary)
signal rule_violation_received(verdict: Dictionary)
signal catch_announced(payload: Dictionary)
signal line_cleared(player_id: String, reason: String)
signal fishdex_updated(entries: Dictionary)

const FISHDEX_SAVE_PATH := "user://galatama_fishdex.cfg"
const FISHDEX_SPECIES := [
	{
		"id": "lele_master",
		"name": "Lele Galatama Sangkuriang",
		"family": "catfish",
		"habitat": "Kolam Jakarta & Bekasi · Aktif Malam & Dasar Lumpur",
		"tip": "Gunakan Glosor / Stoper Dasar dengan oplosan Amis Gurih + Vanili.",
	},
	{
		"id": "ikan_mas",
		"name": "Ikan Mas Rame Galatama",
		"family": "carp",
		"habitat": "Kolam Subang & Cikole · Zona Pinggir s.d. Tengah",
		"tip": "Pelampung Stoper Tengah dengan umpan Lembut Gurih Manis / Jagung.",
	},
	{
		"id": "ikan_mas_babon",
		"name": "Ikan Mas Indukan Babon",
		"family": "carp",
		"habitat": "Subang & Telaga Bogor VIP · Zona Dalam",
		"tip": "Lemparan Nitik Zona Dalam dengan oplosan Pandan Wangi / Kroto (jika diizinkan).",
	},
	{
		"id": "patin_galatama",
		"name": "Patin Jambal Galatama",
		"family": "catfish",
		"habitat": "Bogor VIP & Bekasi · Sesi Senja/Malam Stoper Tengah-Gantung",
		"tip": "Suka melayang di Stoper Tengah/Gantung dengan aroma Manis Wangi.",
	},
	{
		"id": "bawal_monster",
		"name": "Bawal Merah Monster",
		"family": "pacu",
		"habitat": "Arena Monster Bekasi & Jakarta · Tarikan Agresif",
		"tip": "Siapkan senar PE Braid & kendurkan Drag saat ikan ngamuk lari!",
	},
	{
		"id": "gurame",
		"name": "Gurame Soang Galatama",
		"family": "gurame",
		"habitat": "Kolam Cikole Asri & Subang · Tenang di Zona Tengah",
		"tip": "Suka umpan wangi Pandan & Pelet Halus dengan stoper tengah.",
	},
	{
		"id": "nila_merah",
		"name": "Nila Merah Bangkok",
		"family": "nila",
		"habitat": "Cikole & Subang · Aktif Siang Zona Pinggir-Tengah",
		"tip": "Gunakan Jagung Manis + Vanili Wangi pada pelampung halus.",
	},
	{
		"id": "arapaima",
		"name": "Arapaima Gigas (Event Boss)",
		"family": "arapaima",
		"habitat": "Telaga Bogor VIP & Bekasi Monster · Zona Palung Dalam",
		"tip": "Monster Event Legendaris! Wajib joran Carbon/Titan, senar PE & umpan Daging/Tuna.",
	},
]

var state_machine: Node
var active_encounter_id: String = ""
var hook_baited: bool = false
var current_bait_id: String = "bait_pelet_standar"
var current_bait_size: String = "medium"
var current_bait_condition: float = 0.0
var current_bait_label: String = "Belum Dipasang"
var current_rig_type: String = "float" # "float" | "glosor"
var current_depth_setting: String = "mid" # "shallow" | "mid" | "bottom"
var last_cast_distance_m: float = 0.0
var last_cast_zone: String = "mid_zone"
var active_hook_location: String = ""
var active_foul_hooked: bool = false
var active_size_tier: String = "medium"
var active_fish_family: String = "catfish"
var last_strike_quality: String = ""
var _last_twitch_msec: int = -10000
var fishdex_entries: Dictionary = {}
var proven_pond_recipes: Dictionary = {} # pond_id -> {recipe_label, weight_kg, species_name, ingredients}

var _hud_elapsed := 0.0
var _practice_chum_used := 0
var _run_pressure := 0.0
var _cast_recipe: Dictionary = {}
var _mixed_recipe: Dictionary = {}
var _practice_distance := 0.0
var _practice_idle := 0.0
var _practice_overtension_sec := 0.0
var _practice_rod_stress_sec := 0.0
var _practice_bawal_chew_sec := 0.0
var _practice_fish_stamina := 1.0
var _practice_ai_phase := "pump_and_reel"
var _practice_ai_phase_t := 1.4
var _practice_pull_dir := 0.0
var _practice_pull_target := 0.0
var _practice_dir_t := 1.2
var _practice_bank_surge_done := false
var _practice_cast_elapsed := 0.0
var _practice_wait_total := 2.6
var _practice_cue_stage := 0
var _practice_pending_reject := false
var _practice_refuse_total := false
var _practice_bite_elapsed := 0.0
var _practice_rolled_fish: Dictionary = {}
var _offline_catches: Array[Dictionary] = []
var _offline_bait_profile: Dictionary = {
	"aroma_label": "Gurih Manis",
	"texture_label": "Lembut",
	"water_stability_sec": 54.0,
	"hook_exposure": 0.68,
	"rejection_chance": 0.0,
	"ingredient_ids": ["ing_pelet_halus"],
}
@onready var _fight = get_node("../FightController")
@onready var _lb_ctrl = get_node_or_null("../LeaderboardController")
var _offline_timer: float = 0.0
var _offline_phase: String = ""


func _ready() -> void:
	MotionFishingController.jerk_detected.connect(_motion_strike)
	state_machine = FishingStateMachineScript.new()
	add_child(state_machine)
	_load_fishdex()
	RoomManager.practice_started.connect(func(): _practice_chum_used = 0)
	NetworkManager.message_received.connect(_on_ws_message)
	RoomManager.station_occupancy_changed.connect(func(_owners):
		if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE and RoomManager.local_station_id == 0:
			_reset_local_state()
	)
	RoomManager.room_left.connect(func(_r): _reset_local_state())


func _reset_local_state() -> void:
	AudioManager.stop_fight_loops()
	MotionFishingController.calibrate()
	_practice_overtension_sec = 0.0
	_practice_rod_stress_sec = 0.0
	_practice_bawal_chew_sec = 0.0
	if _fight != null and _fight.has_method("reset_fight_state"):
		_fight.reset_fight_state()
	elif _fight != null:
		_fight.is_fighting = false
		_fight.can_land = false
		_fight.active_encounter_id = ""
		_fight.current_reel_rate = 0.0
	if not _offline_phase.is_empty():
		if RoomManager._arena_node != null:
			RoomManager._arena_node.fish_visuals.hide_active_fight_fish()
	active_encounter_id = ""
	hook_baited = false
	current_bait_condition = 0.0
	active_hook_location = ""
	active_foul_hooked = false
	_offline_phase = ""
	state_machine.force_state(FishingStateMachineScript.State.IDLE)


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
	if current_rig_type == "glosor":
		wind_resist *= 0.58
		carry_dist *= 1.04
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


func set_rig_type(rt: String) -> void:
	current_rig_type = "glosor" if rt == "glosor" else "float"
	if current_rig_type == "glosor":
		current_depth_setting = "bottom"


func perform_twitch() -> bool:
	var waiting_offline: bool = RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE and _offline_phase == "waiting_bite"
	var waiting_online: bool = RoomManager.current_mode == RoomManager.GameMode.ONLINE_MULTIPLAYER and state_machine.current_state in [FishingStateMachineScript.State.WAITING_BITE, FishingStateMachineScript.State.BOBBER_NIBBLE]
	if not waiting_offline and not waiting_online:
		return false
	var now := Time.get_ticks_msec()
	if now - _last_twitch_msec < 2800:
		return false
	_last_twitch_msec = now
	AudioManager.play_feeding_nibble("subtle_nibble")
	HapticManager.play_nibble()
	if RoomManager._local_player != null:
		var lp = RoomManager._local_player
		if lp.get("_fishing_rig") != null and lp._fishing_rig.has_method("trigger_twitch_pulse"):
			lp._fishing_rig.trigger_twitch_pulse()
		if lp.get("_humanoid") != null:
			lp._humanoid.set_rod_bend(0.32)
			get_tree().create_timer(0.22).timeout.connect(func():
				if is_instance_valid(lp) and lp.get("_humanoid") != null and not lp.reeling:
					lp._humanoid.set_rod_bend(0.08)
			)
	if waiting_offline:
		_offline_timer = maxf(0.35, _offline_timer - 0.70)
	elif waiting_online:
		NetworkManager.send_message("TWITCH_REQUEST", {
			"encounter_id": active_encounter_id,
		})
	return true


func cycle_rig_type() -> String:
	set_rig_type("glosor" if current_rig_type == "float" else "float")
	return current_rig_type


func set_depth_setting(ds: String) -> void:
	if current_rig_type == "glosor":
		current_depth_setting = "bottom"
		return
	if ds in ["shallow", "mid", "bottom"]:
		current_depth_setting = ds


func cycle_depth_setting() -> String:
	if current_rig_type == "glosor":
		current_depth_setting = "bottom"
		return current_depth_setting
	if current_depth_setting == "shallow":
		current_depth_setting = "mid"
	elif current_depth_setting == "mid":
		current_depth_setting = "bottom"
	else:
		current_depth_setting = "shallow"
	return current_depth_setting


static func format_rig_indonesia(rt: String) -> String:
	return "Glosor 🔔" if rt == "glosor" else "Pelampung"


static func format_depth_indonesia(ds: String) -> String:
	match ds:
		"shallow":
			return "Gantung"
		"bottom":
			return "Dasar"
		_:
			return "Tengah"


func _load_fishdex() -> void:
	fishdex_entries.clear()
	proven_pond_recipes.clear()
	var cfg := ConfigFile.new()
	if cfg.load(FISHDEX_SAVE_PATH) != OK:
		return
	for sp in FISHDEX_SPECIES:
		var sid: String = String(sp["id"])
		if cfg.has_section(sid):
			fishdex_entries[sid] = {
				"caught_count": int(cfg.get_value(sid, "caught_count", 0)),
				"best_weight_kg": float(cfg.get_value(sid, "best_weight_kg", 0.0)),
				"best_length_cm": float(cfg.get_value(sid, "best_length_cm", 0.0)),
				"ribbon_caught": bool(cfg.get_value(sid, "ribbon_caught", false)),
				"last_pond_id": String(cfg.get_value(sid, "last_pond_id", "")),
				"best_recipe": String(cfg.get_value(sid, "best_recipe", "")),
			}
	for sec in cfg.get_sections():
		if String(sec).begins_with("pond_recipe_"):
			var pid := String(sec).trim_prefix("pond_recipe_")
			proven_pond_recipes[pid] = {
				"recipe_label": String(cfg.get_value(sec, "recipe_label", "")),
				"weight_kg": float(cfg.get_value(sec, "weight_kg", 0.0)),
				"species_name": String(cfg.get_value(sec, "species_name", "")),
				"recipe": cfg.get_value(sec, "recipe", {}),
				"ingredients": cfg.get_value(sec, "ingredients", {}),
			}


func get_proven_recipe_for_pond(pond_id: String = "") -> Dictionary:
	var pid := pond_id if not pond_id.is_empty() else RoomManager.current_pond_id
	return proven_pond_recipes.get(pid, {})


func record_fishdex_catch(payload: Dictionary) -> void:
	if not bool(payload.get("is_valid_catch", false)):
		return
	var raw_id: String = String(payload.get("species_id", "lele_master"))
	var sid: String = raw_id
	var known_ids := ["lele_master", "ikan_mas", "ikan_mas_babon", "patin_galatama", "bawal_monster", "gurame", "nila_merah", "arapaima"]
	if not (sid in known_ids):
		var lower_nm := String(payload.get("species_name", "")).to_lower()
		if "arapaima" in lower_nm or "arapaima" in sid:
			sid = "arapaima"
		elif "gurame" in lower_nm or "gurame" in sid:
			sid = "gurame"
		elif "nila" in lower_nm or "nila" in sid:
			sid = "nila_merah"
		elif "patin" in lower_nm or "patin" in sid:
			sid = "patin_galatama"
		elif "bawal" in lower_nm or "bawal" in sid:
			sid = "bawal_monster"
		elif "mas" in lower_nm and ("babon" in lower_nm or float(payload.get("weight_kg", 0.0)) >= 4.5):
			sid = "ikan_mas_babon"
		elif "mas" in lower_nm or "carp" in sid:
			sid = "ikan_mas"
		else:
			sid = "lele_master"
	var prev: Dictionary = fishdex_entries.get(sid, {
		"caught_count": 0,
		"best_weight_kg": 0.0,
		"best_length_cm": 0.0,
		"ribbon_caught": false,
		"last_pond_id": "",
		"best_recipe": "",
	})
	var wt: float = float(payload.get("weight_kg", 0.0))
	var ln: float = float(payload.get("length_cm", 0.0))
	var sp_nm: String = String(payload.get("species_name", sid))
	var recipe_txt := current_bait_label if (not current_bait_label.is_empty() and current_bait_label != "Belum Dipasang") else String(_offline_bait_profile.get("aroma_label", "Oplosan"))
	prev["caught_count"] = int(prev.get("caught_count", 0)) + 1
	if wt >= float(prev.get("best_weight_kg", 0.0)):
		prev["best_weight_kg"] = wt
		prev["best_length_cm"] = maxf(ln, float(prev.get("best_length_cm", 0.0)))
		prev["best_recipe"] = recipe_txt
	if bool(payload.get("has_jackpot_ribbon", false)):
		prev["ribbon_caught"] = true
	prev["last_pond_id"] = RoomManager.current_pond_id
	fishdex_entries[sid] = prev

	var pond_id := RoomManager.current_pond_id
	if not pond_id.is_empty():
		var prev_pr: Dictionary = proven_pond_recipes.get(pond_id, {})
		if wt >= float(prev_pr.get("weight_kg", 0.0)):
			proven_pond_recipes[pond_id] = {
				"recipe_label": recipe_txt,
				"weight_kg": wt,
				"species_name": sp_nm,
				"ingredients": _cast_recipe.get("ingredients", {}),
				"recipe": _cast_recipe.duplicate(true),
			}

	var cfg := ConfigFile.new()
	for k in fishdex_entries.keys():
		var rec: Dictionary = fishdex_entries[k]
		cfg.set_value(String(k), "caught_count", int(rec.get("caught_count", 0)))
		cfg.set_value(String(k), "best_weight_kg", float(rec.get("best_weight_kg", 0.0)))
		cfg.set_value(String(k), "best_length_cm", float(rec.get("best_length_cm", 0.0)))
		cfg.set_value(String(k), "ribbon_caught", bool(rec.get("ribbon_caught", false)))
		cfg.set_value(String(k), "last_pond_id", String(rec.get("last_pond_id", "")))
		cfg.set_value(String(k), "best_recipe", String(rec.get("best_recipe", "")))
	for pid in proven_pond_recipes.keys():
		var pr: Dictionary = proven_pond_recipes[pid]
		var sec := "pond_recipe_" + String(pid)
		cfg.set_value(sec, "recipe_label", String(pr.get("recipe_label", "")))
		cfg.set_value(sec, "weight_kg", float(pr.get("weight_kg", 0.0)))
		cfg.set_value(sec, "species_name", String(pr.get("species_name", "")))
		cfg.set_value(sec, "recipe", pr.get("recipe", {}))
		cfg.set_value(sec, "ingredients", pr.get("ingredients", {}))
	cfg.save(FISHDEX_SAVE_PATH)
	fishdex_updated.emit(fishdex_entries)


func apply_offline_crafted_profile(profile: Dictionary, ingredients: Dictionary, liquid := 0.50, knead := 0.54, size := "medium") -> void:
	_mixed_recipe = {"ingredients": ingredients.duplicate(true), "liquid_ratio": liquid, "knead_level": knead, "bait_size": size}
	_offline_bait_profile = profile.duplicate(true)
	_offline_bait_profile["last_ingredients_map"] = ingredients.duplicate(true)


func _capture_cast_recipe() -> void:
	_cast_recipe = {}
	if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
		if current_bait_id == "bait_oplosan_offline":
			_cast_recipe = _mixed_recipe.duplicate(true)
	else:
		for recipe in InventoryController.saved_recipes:
			if recipe is Dictionary and recipe.get("bait_item_id", "") == current_bait_id:
				_cast_recipe = recipe.duplicate(true)
				break
	if not _cast_recipe.is_empty():
		_cast_recipe["bait_size"] = current_bait_size


func _roll_offline_galatama_fish(zone_id: String) -> Dictionary:
	var pond := RoomManager.current_pond_id
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var rib := rng.randf() < 0.22
	var fit := float(_offline_bait_profile.get("pond_fit", 65.0))
	var ings: Array = _offline_bait_profile.get("ingredient_ids", [])
	var aroma_low := String(_offline_bait_profile.get("aroma_label", "")).to_lower()

	# Base pond species weights + strong observable recipe ingredient/aroma pull (#5)
	var w_catfish := 0.55 if pond == "pond_jakarta_lele" else 0.14
	var w_carp := 0.62 if pond in ["pond_subang", "pond_cikole"] else 0.14
	var w_patin := 0.58 if pond == "pond_bogor_vip" else 0.16
	var w_bawal := 0.58 if pond == "pond_bekasi" else 0.16

	for raw_id in ings:
		var iid := String(raw_id)
		match iid:
			"ing_cacing_kalung", "ing_tuna_deho", "ing_essen_lele":
				w_catfish += 0.55
			"ing_kacang_mede":
				w_bawal += 0.72
			"ing_roti_santan":
				w_patin += 0.70
			"ing_kroto_kristal", "ing_jagung_manis", "ing_vanili_wangi":
				w_carp += 0.58
	if "amis" in aroma_low:
		w_catfish += 0.25
	if "kacang" in aroma_low:
		w_bawal += 0.25
	if "santan" in aroma_low or "creamy" in aroma_low:
		w_patin += 0.25
	if "manis" in aroma_low or "wangi" in aroma_low:
		w_carp += 0.22

	var total_w := w_catfish + w_carp + w_patin + w_bawal
	var pick := rng.randf() * total_w
	var chosen := "catfish"
	if pick < w_catfish:
		chosen = "catfish"
	elif pick < w_catfish + w_carp:
		chosen = "carp"
	elif pick < w_catfish + w_carp + w_patin:
		chosen = "patin"
	else:
		chosen = "bawal"

	var fit_babon_bonus := clampf((fit - 65.0) / 100.0, -0.18, 0.28)
	var u := clampf(rng.randf() + fit_babon_bonus, 0.0, 1.0)
	match chosen:
		"carp":
			if (zone_id == "far_deep" and u > 0.35) or u > 0.72:
				var w := snappedf(rng.randf_range(4.6, 7.8), 0.01)
				return {"species_id": "ikan_mas_babon", "species_name": "Ikan Mas Indukan Babon", "family": "carp", "size_tier": "babon" if w >= 5.2 else "large", "rarity": "epic", "weight_kg": w, "length_cm": snappedf(38.0 + w * 4.2, 0.1), "has_jackpot_ribbon": rib}
			var wm := snappedf(rng.randf_range(2.1, 4.4), 0.01)
			return {"species_id": "ikan_mas", "species_name": "Ikan Mas Rame Galatama", "family": "carp", "size_tier": "medium" if wm < 3.4 else "large", "rarity": "common", "weight_kg": wm, "length_cm": snappedf(28.0 + wm * 4.5, 0.1), "has_jackpot_ribbon": false}
		"patin":
			var wp := snappedf(rng.randf_range(3.6 if u < 0.45 else 5.2, 9.4), 0.01)
			return {"species_id": "patin", "species_name": "Patin Jambal Galatama", "family": "patin", "size_tier": "babon" if wp >= 6.5 else "large", "rarity": "rare", "weight_kg": wp, "length_cm": snappedf(42.0 + wp * 3.9, 0.1), "has_jackpot_ribbon": rib}
		"bawal":
			var wbw := snappedf(rng.randf_range(3.2 if u < 0.45 else 4.6, 7.6), 0.01)
			return {"species_id": "bawal", "species_name": "Bawal Merah Monster", "family": "bawal", "size_tier": "babon" if wbw >= 5.8 else "large", "rarity": "uncommon", "weight_kg": wbw, "length_cm": snappedf(30.0 + wbw * 3.4, 0.1), "has_jackpot_ribbon": rib}
		_:
			if (zone_id == "far_deep" and u > 0.42) or u > 0.74:
				var wb := snappedf(rng.randf_range(5.6, 9.8), 0.01)
				return {"species_id": "lele_master", "species_name": "Lele Galatama Sangkuriang", "family": "catfish", "size_tier": "rare_trophy" if wb >= 8.2 else "babon", "rarity": "legendary" if wb >= 8.2 else "rare", "weight_kg": wb, "length_cm": snappedf(46.0 + wb * 3.8, 0.1), "has_jackpot_ribbon": rib}
			var wl := snappedf(rng.randf_range(2.2, 5.2), 0.01)
			return {"species_id": "lele_master", "species_name": "Lele Galatama Sangkuriang", "family": "catfish", "size_tier": "small" if wl < 3.0 else ("medium" if wl < 4.4 else "large"), "rarity": "rare", "weight_kg": wl, "length_cm": snappedf(36.0 + wl * 4.0, 0.1), "has_jackpot_ribbon": rib and wl >= 4.4}


func request_attach_bait(bait_id: String = "", bait_size: String = "medium") -> void:
	var chosen_id := bait_id if not bait_id.is_empty() else String(InventoryController.equipped_loadout.get("bait_id", "bait_pelet_standar"))
	if chosen_id.is_empty():
		chosen_id = "bait_pelet_standar"

	if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
		if chosen_id != "bait_pelet_standar":
			var banned_arr: Array = RoomManager.active_pond_rules.get("prohibited_ingredients", [])
			var used_ings: Array = _offline_bait_profile.get("ingredient_ids", [])
			for bid in banned_arr:
				if bid in used_ings:
					var vname := String(RoomManager.active_pond_rules.get("venue_name", "Kolam"))
					var ing_name := LocalizationManager.translate_ingredient_name(String(bid), String(bid).replace("ing_", "")) if LocalizationManager != null else String(bid).replace("ing_", "")
					var msg := LocalizationManager.t("fish_illegal_bait_fmt", [vname, ing_name]) if LocalizationManager != null else ("Pelanggaran Aturan %s: Bahan '%s' dilarang keras digunakan!" % [vname, ing_name])
					AudioManager.play_rule_violation()
					rule_violation_received.emit({"violated": true, "violation": "illegal_bait", "penalty": "warning", "message": msg})
					RoomManager.room_status_message.emit(msg)
					return
		else:
			_offline_bait_profile = {
				"aroma_label": "Gurih Manis",
				"texture_label": "Lembut",
				"water_stability_sec": 54.0,
				"hook_exposure": 0.82 if bait_size == "small" else (0.44 if bait_size == "large" else 0.68),
				"rejection_chance": 0.0,
				"ingredient_ids": ["ing_pelet_halus"],
			}
		hook_baited = true
		current_bait_id = chosen_id
		current_bait_size = bait_size
		current_bait_condition = 1.0
		var ar := String(_offline_bait_profile.get("aroma_label", "Gurih Manis"))
		var tx := String(_offline_bait_profile.get("texture_label", "Lembut"))
		current_bait_label = "%s (%s)" % [ar, tx]
		state_machine.transition_to(FishingStateMachineScript.State.SEATED_READY)
		AudioManager.play_ui_tap()
		bait_attached.emit({
			"player_id": "offline_local",
			"bait_id": chosen_id,
			"bait_size": bait_size,
			"aroma_label": ar,
			"texture_label": tx,
		})
		return

	if RoomManager.current_mode != RoomManager.GameMode.ONLINE_MULTIPLAYER:
		return
	NetworkManager.send_message("ATTACH_BAIT", {
		"bait_id": chosen_id,
		"bait_size": bait_size,
	})


func request_chum_boman(lateral_aim: float = 0.0, power: float = 0.55) -> void:
	if RoomManager.local_station_id <= 0:
		RoomManager.room_status_message.emit(LocalizationManager.t("ctrl_sit_first") if LocalizationManager != null else "Duduk di salah satu Lapak terlebih dahulu!")
		return
	var clamped_p: float = clampf(power, 0.25, 0.95)
	var est := estimate_cast_landing(clamped_p, lateral_aim, 42.0)
	var bpos: Vector3 = est["landing_pos"]
	var dist_m: float = float(est["distance_m"])

	if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
		var rules_d: Dictionary = RoomManager.active_pond_rules
		if not bool(rules_d.get("allow_chumming_boman", true)) or int(rules_d.get("max_chum_per_session", 3)) <= 0:
			var vname := String(rules_d.get("venue_name", "Kolam"))
			var msg := LocalizationManager.t("fish_chum_banned_fmt", [vname]) if LocalizationManager != null else ("Aturan %s melarang Ngebom/Boman Umpan!" % vname)
			AudioManager.play_rule_violation()
			rule_violation_received.emit({"violated": true, "violation": "illegal_bait", "penalty": "warning", "message": msg})
			return
		if _practice_chum_used >= int(rules_d.get("max_chum_per_session", 3)):
			return
		_practice_chum_used += 1
		AudioManager.play_chum_splash(false)
		if RoomManager._arena_node != null and RoomManager._arena_node.has_method("register_water_splash"):
			RoomManager._arena_node.register_water_splash(bpos, 1.30)
		chum_accepted.emit({
			"player_id": "offline_local",
			"x": bpos.x,
			"z": bpos.z,
			"distance_m": dist_m,
			"scent_plume": 0.65,
			"chum_used": _practice_chum_used,
			"chum_max": int(rules_d.get("max_chum_per_session", 3)),
		})
		return

	if RoomManager.current_mode != RoomManager.GameMode.ONLINE_MULTIPLAYER:
		return
	# Backend ValidateAndComputeCastWithEnv expects local forward dir_z = +1.0 for ALL 50 stations
	# (it internally maps North #1..#25 vs South #26..#50 toward pond center), identical to request_cast().
	var fz: float = 1.0
	var lat_x: float = clampf(lateral_aim, -0.58, 0.58)
	var norm: float = sqrt(lat_x * lat_x + fz * fz)
	NetworkManager.send_message("CHUM_REQUEST", {
		"power": clamped_p,
		"dir_x": lat_x / norm,
		"dir_z": fz / norm,
	})


func request_cast(power: float, lateral_aim: float = 0.0, release_angle_deg: float = 42.0) -> void:
	var clamped_p: float = clampf(power, 0.12, 1.0)
	var est := estimate_cast_landing(clamped_p, lateral_aim, release_angle_deg)

	if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
		if RoomManager.local_station_id <= 0:
			RoomManager.room_status_message.emit(LocalizationManager.t("ctrl_sit_first") if LocalizationManager != null else "Duduk di salah satu Lapak terlebih dahulu sebelum melempar!")
			return
		if not hook_baited:
			RoomManager.room_status_message.emit(LocalizationManager.t("ctrl_bait_first") if LocalizationManager != null else "Pasang umpan ke mata kail terlebih dahulu melalui menu Umpan!")
			return
		var bpos: Vector3 = est["landing_pos"]
		var dist_m: float = float(est["distance_m"])
		var z_id: String = String(est["zone"])
		var f_ms: int = int(est["flight_ms"])
		hook_baited = false
		active_encounter_id = "offline_enc"
		_offline_phase = "waiting_bite"
		_capture_cast_recipe()
		var fit := float(_offline_bait_profile.get("pond_fit", 65.0))
		_practice_wait_total = clampf(2.65 + (65.0 - fit) * 0.085, 1.35, 7.2)
		_offline_timer = _practice_wait_total
		_practice_cast_elapsed = 0.0
		_practice_cue_stage = 0
		_practice_rolled_fish = _roll_offline_galatama_fish(z_id)
		active_size_tier = String(_practice_rolled_fish.get("size_tier", "large"))
		active_fish_family = String(_practice_rolled_fish.get("family", "catfish"))
		var base_rej := float(_offline_bait_profile.get("rejection_chance", 0.0))
		var fit_rej := clampf((52.0 - fit) / 85.0, 0.0, 0.55) if fit < 52.0 else 0.0
		var rej_p := clampf(maxf(base_rej, fit_rej), 0.0, 0.92)
		_practice_pending_reject = (rej_p > 0.0 and randf() < rej_p)
		last_cast_distance_m = dist_m
		last_cast_zone = z_id
		state_machine.transition_to(FishingStateMachineScript.State.WAITING_BITE)
		MotionFishingController.calibrate()
		HapticManager.play_cast_release(clamped_p)
		if RoomManager._local_player != null:
			RoomManager._local_player.on_cast_accepted(bpos, f_ms, dist_m, current_rig_type)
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
		"rig_type": current_rig_type,
		"depth_setting": "bottom" if current_rig_type == "glosor" else current_depth_setting,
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


func _motion_strike(_strength: float, excessive: bool) -> void:
	if state_machine.current_state != FishingStateMachineScript.State.BITING:
		return
	if excessive:
		state_machine.transition_to(FishingStateMachineScript.State.HOOKING)
		if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
			_end_practice_loss("strike_too_strong")
		else:
			request_cancel_cast()
		HapticManager.play_strike(false)
		RoomManager.room_status_message.emit(LocalizationManager.t("fish_strike_too_strong") if LocalizationManager != null else "Sentakan terlalu kuat. Angkat HP sedikit saja.")
		return
	request_hook()


static func evaluate_strike_quality(elapsed_sec: float, window_sec: float) -> String:
	var frac := clampf(elapsed_sec / maxf(0.4, window_sec), 0.0, 1.0)
	if frac >= 0.14 and frac <= 0.52:
		return "perfect"
	if frac <= 0.68:
		return "good"
	return "late"


func request_hook() -> void:
	if active_encounter_id.is_empty() or state_machine.current_state == FishingStateMachineScript.State.HOOKING:
		return
	if not state_machine.transition_to(FishingStateMachineScript.State.HOOKING):
		return
	AudioManager.play_hook_set()
	if RoomManager._local_player != null:
		RoomManager._local_player.on_hook_attempt()

	if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
		if _offline_phase == "biting":
			_offline_phase = "fight"
			_fight.is_fighting = true
			_hud_elapsed = 1.0
			_practice_distance = last_cast_distance_m
			_practice_idle = 0.0
			_offline_timer = 0.0
			_practice_overtension_sec = 0.0
			_practice_rod_stress_sec = 0.0
			_practice_bawal_chew_sec = 0.0
			last_strike_quality = evaluate_strike_quality(_practice_bite_elapsed, 2.2)
			var is_perfect := (last_strike_quality == "perfect")
			_run_pressure = 0.0
			_practice_fish_stamina = 0.88 if is_perfect else 1.0
			_practice_ai_phase = "fish_run" if active_fish_family in ["bawal", "patin", "arapaima"] else "pump_and_reel"
			_practice_ai_phase_t = randf_range(0.95, 1.65)
			_practice_pull_target = (1.0 if randf() > 0.5 else -1.0) * randf_range(0.45, 0.92)
			_practice_pull_dir = _practice_pull_target * 0.4
			_practice_dir_t = randf_range(1.1, 2.0)
			_practice_bank_surge_done = false
			_fight.can_land = false
			_fight.current_reel_rate = 0.0
			# Authentic 6-region hook-location solver: prompt strike with exposed hook sets cleanly in mouth;
			# very late (>1.85s) strike or buried sticky bait (<0.36 exposure) risks foul-hooking body/gill/fin!
			var h_exp := float(_offline_bait_profile.get("hook_exposure", 0.68))
			var h_loc := "mouth"
			if _practice_bite_elapsed > 1.85 or (h_exp < 0.36 and randf() < 0.55):
				var foul_opts := ["body", "gill", "fin", "tail"]
				h_loc = foul_opts[randi() % foul_opts.size()]
			active_hook_location = h_loc
			active_foul_hooked = (h_loc != "mouth")
			HapticManager.play_strike(true, not active_foul_hooked)
			state_machine.transition_to(FishingStateMachineScript.State.FIGHTING)
			hook_resolved.emit("offline_local", true, "foul_hooked" if active_foul_hooked else "mouth_hooked", h_loc, active_foul_hooked)
		elif _offline_phase == "waiting_bite":
			HapticManager.play_strike(false, false)
			hook_resolved.emit("offline_local", false, "early_strike", "", false)
			_end_practice_loss("early_strike", "early_strike")
		return

	if RoomManager.current_mode == RoomManager.GameMode.ONLINE_MULTIPLAYER:
		NetworkManager.send_message("HOOK_REQUEST", {
			"encounter_id": active_encounter_id,
		})


func request_landing() -> void:
	if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
		if _offline_phase == "fight" and _fight.can_land:
			var h_loc := active_hook_location if not active_hook_location.is_empty() else "mouth"
			var is_valid := (h_loc == "mouth")
			var fish := _practice_rolled_fish if not _practice_rolled_fish.is_empty() else _roll_offline_galatama_fish(last_cast_zone)
			var wt := float(fish.get("weight_kg", 4.85))
			var babon_th := float(RoomManager.active_pond_rules.get("babon_threshold_kg", 5.5))
			var is_babon := is_valid and wt >= babon_th
			var loc_labels := {
				"mouth": LocalizationManager.t("hook_loc_mouth") if LocalizationManager != null else "Mulut Ikan (SAH)",
				"body": LocalizationManager.t("hook_loc_body") if LocalizationManager != null else "Badan Ikan (FOUL HOOK - TIDAK SAH)",
				"gill": LocalizationManager.t("hook_loc_gill") if LocalizationManager != null else "Area Insang (FOUL HOOK - TIDAK SAH)",
				"fin": LocalizationManager.t("hook_loc_fin") if LocalizationManager != null else "Sirip Ikan (FOUL HOOK - TIDAK SAH)",
				"tail": LocalizationManager.t("hook_loc_tail") if LocalizationManager != null else "Pangkal Ekor (FOUL HOOK - TIDAK SAH)",
			}
			var notes := "SAH MAKAN DI MULUT — Masuk klasemen latihan & dilepas kembali (Catch & Release)." if is_valid else "DISKUALIFIKASI TANGKAPAN (FOUL HOOK): Kail menancap di luar mulut (%s) — Skor 0 & ikan dilepas kembali!" % h_loc.to_upper()

			_reset_local_state()
			state_machine.force_state(FishingStateMachineScript.State.LANDING_VALIDATION)
			AudioManager.play_net_land(false)
			AudioManager.play_weigh_verdict(is_valid, is_babon)
			HapticManager.play_land_verdict(is_valid, is_babon)
			var sp_id := String(fish.get("species_id", "lele_master"))
			var has_rib := bool(fish.get("has_jackpot_ribbon", false))
			var payload := {
				"player_id": "offline_local",
				"display_name": "Pemancing",
				"species_id": sp_id,
				"species_name": String(fish.get("species_name", "Lele Galatama Sangkuriang")),
				"size_tier": String(fish.get("size_tier", "large")),
				"hook_location": h_loc,
				"hook_location_label": String(loc_labels.get(h_loc, h_loc)),
				"is_valid_catch": is_valid,
				"validation_status": "VALID_MOUTH_HOOK" if is_valid else "INVALID_FOUL_HOOK",
				"referee_notes": notes,
				"released_alive": true,
				"is_babon": is_babon,
				"has_jackpot_ribbon": has_rib,
				"ribbon_bonus_gold": 250 if (is_valid and has_rib) else 0,
				"rarity": String(fish.get("rarity", "rare")),
				"weight_kg": wt,
				"length_cm": float(fish.get("length_cm", 52.0)),
				"gold_awarded": 0,
				"xp_awarded": 0,
			}
			record_fishdex_catch(payload)
			if RoomManager._local_player != null:
				RoomManager._local_player.on_fish_landed(is_valid, sp_id)
				if RoomManager._arena_node != null and RoomManager._arena_node.get("fish_visuals") != null:
					RoomManager._arena_node.fish_visuals.show_landed_fish_inspection(RoomManager._local_player.get_camera_3d(), payload)
			if is_valid and _lb_ctrl != null:
				_offline_catches.append(payload)
				var best_w := 0.0
				var tot_w := 0.0
				for c in _offline_catches:
					var cw := float(c.get("weight_kg", 0.0))
					tot_w += cw
					if cw > best_w:
						best_w = cw
				_lb_ctrl.entries = [{
					"rank": 1,
					"player_id": "offline_local",
					"display_name": "Pemancing (Latihan)",
					"best_fish_kg": best_w,
					"total_weight_kg": tot_w,
					"total_catch_count": _offline_catches.size(),
					"tournament_points": int(round(best_w * 100.0)),
				}]
				_lb_ctrl.leaderboard_updated.emit("heaviest_single", _lb_ctrl.entries)
			elif not is_valid:
				rule_violation_received.emit({"violated": true, "violation": "foul_hook", "penalty": "invalid_catch", "message": notes, "message_code": "srv_viol_foul_hook", "message_args": [h_loc]})
			landing_completed.emit(payload)
			line_cleared.emit("offline_local", "landed")
		return
	if RoomManager.current_mode != RoomManager.GameMode.ONLINE_MULTIPLAYER:
		return
	NetworkManager.send_message("LANDING_REQUEST", {
		"encounter_id": active_encounter_id,
	})


func _end_practice_loss(reason: String, failure_detail: String = "") -> void:
	_reset_local_state()
	state_machine.transition_to(FishingStateMachineScript.State.SEATED_READY)
	if reason == "rod_snapped":
		AudioManager.play_rod_snap()
	elif reason in ["line_snapped", "fish_escaped"]:
		AudioManager.play_rule_violation()
	if RoomManager._local_player != null:
		RoomManager._local_player.on_line_cleared(reason)
	if _fight != null:
		_fight.is_fighting = false
		_fight.can_land = false
		_fight.fight_event_triggered.emit(reason, {"player_id": "offline_local", "event": reason, "reason": failure_detail})
	line_cleared.emit("offline_local", reason)
	match reason:
		"rod_snapped":
			RoomManager.room_status_message.emit(LocalizationManager.t("ctrl_rod_snapped") if LocalizationManager != null else "KRAK! Joran patah karena beban ikan & drag terlalu tinggi! Turunkan drag atau ulur saat ikan lari.")
		"line_snapped":
			if failure_detail == "bawal_teeth_cut":
				RoomManager.room_status_message.emit(LocalizationManager.t("ctrl_bawal_cut") if LocalizationManager != null else "PUTUS DIGIGIT BAWAL! Gunakan senar PE / Neklin untuk menahan gigi tajam Bawal.")
			else:
				RoomManager.room_status_message.emit(LocalizationManager.t("ctrl_line_snapped") if LocalizationManager != null else "SENAR PUTUS! Jangan paksa gulung saat ikan Babon lari kencang.")
		"strike_too_strong":
			return
		"early_strike":
			RoomManager.room_status_message.emit(LocalizationManager.t("alert_early_strike_title") if LocalizationManager != null else "Sentakan terlalu cepat! Tunggu pelampung tenggelam mantap baru sentak.")
		"fish_rejected_bait_empty":
			RoomManager.room_status_message.emit(LocalizationManager.t("ctrl_zonk") if LocalizationManager != null else "ZONK! Ikan mencium umpan lalu menolak pergi — perbaiki racikan umpanmu!")
		"fish_escaped":
			RoomManager.room_status_message.emit(LocalizationManager.t("ctrl_mocel") if LocalizationManager != null else "Ikan lepas (Mocel)! Jaga tegangan senar tetap stabil.")
		_:
			RoomManager.room_status_message.emit(LocalizationManager.t("ctrl_bite_missed") if LocalizationManager != null else "Sambaran terlewat.")


func _practice_fight(delta: float) -> void:
	_offline_timer += delta
	var reeling: bool = _fight.current_reel_rate > 0.4
	var rod_ang: float = _fight.current_rod_angle
	var drag_v: float = _fight.current_drag
	var fish_w: float = float(_practice_rolled_fish.get("weight_kg", 3.5))
	_practice_idle = 0.0 if (reeling or rod_ang >= 56.0) and not _fight.can_land else _practice_idle + delta
	if _practice_idle > 8.5:
		_end_practice_loss("fish_escaped")
		return
	var foul_mult := 1.22 if active_foul_hooked else 1.0
	var weight_load: float = clampf(fish_w / 5.8, 0.52, 2.15)

	# Species-driven dynamic phase state machine with unmistakable blind signatures (#1 & #8)
	_practice_ai_phase_t -= delta
	_practice_dir_t -= delta
	if _practice_dir_t <= 0.0:
		var flip := -signf(_practice_pull_target) if absf(_practice_pull_target) > 0.2 else (1.0 if randf() > 0.5 else -1.0)
		if active_fish_family == "bawal":
			_practice_pull_target = flip * randf_range(0.72, 1.0)
			_practice_dir_t = randf_range(0.60, 1.15)
		elif active_fish_family == "patin":
			_practice_pull_target = flip * randf_range(0.88, 1.0)
			_practice_dir_t = randf_range(1.85, 2.75)
		elif active_fish_family == "catfish":
			_practice_pull_target = flip * randf_range(0.25, 0.62)
			_practice_dir_t = randf_range(1.40, 2.30)
		else:
			_practice_pull_target = flip * randf_range(0.40, 0.85)
			_practice_dir_t = randf_range(1.25, 2.15)
	_practice_pull_dir = lerpf(_practice_pull_dir, _practice_pull_target, minf(1.0, delta * 4.2))

	# Signature Carp / Arapaima near-bank explosion when pulled close to shore!
	if not _practice_bank_surge_done and active_fish_family in ["carp", "arapaima"] and _practice_distance <= 4.8 and _practice_distance > 2.1:
		_practice_bank_surge_done = true
		_practice_ai_phase = "recovery_burst"
		_practice_ai_phase_t = randf_range(1.45, 2.15)
		_practice_fish_stamina = minf(1.0, _practice_fish_stamina + 0.20)
		if RoomManager._local_player != null and RoomManager._arena_node != null and RoomManager._arena_node.has_method("register_water_splash"):
			RoomManager._arena_node.register_water_splash(RoomManager._local_player.get_bobber_world_position(), 1.35)
		AudioManager.play_fish_thrash(false)

	if _practice_ai_phase_t <= 0.0:
		if _practice_fish_stamina <= 0.14:
			_practice_ai_phase = "exhausted"
			_practice_ai_phase_t = randf_range(1.6, 2.6)
		else:
			var roll := randf()
			match active_fish_family:
				"catfish":
					if roll < 0.50 and _practice_distance > 2.4:
						_practice_ai_phase = "mud_dive"
						_practice_ai_phase_t = randf_range(1.50, 2.35)
					elif roll < 0.78:
						_practice_ai_phase = "fish_run"
						_practice_ai_phase_t = randf_range(0.95, 1.55)
					else:
						_practice_ai_phase = "pump_and_reel"
						_practice_ai_phase_t = randf_range(1.25, 1.95)
				"bawal":
					if roll < 0.60:
						_practice_ai_phase = "fish_run"
						_practice_ai_phase_t = randf_range(0.85, 1.45)
					else:
						_practice_ai_phase = "pump_and_reel"
						_practice_ai_phase_t = randf_range(0.95, 1.60)
				"patin":
					if roll < 0.64:
						_practice_ai_phase = "fish_run"
						_practice_ai_phase_t = randf_range(1.65, 2.50)
					else:
						_practice_ai_phase = "pump_and_reel"
						_practice_ai_phase_t = randf_range(1.15, 1.85)
				"arapaima":
					if roll < 0.56:
						_practice_ai_phase = "recovery_burst" if roll < 0.26 else "fish_run"
						_practice_ai_phase_t = randf_range(1.40, 2.25)
					else:
						_practice_ai_phase = "pump_and_reel"
						_practice_ai_phase_t = randf_range(1.10, 1.75)
				_:
					if roll < 0.30:
						_practice_ai_phase = "fish_run"
						_practice_ai_phase_t = randf_range(0.90, 1.45)
					else:
						_practice_ai_phase = "pump_and_reel"
						_practice_ai_phase_t = randf_range(1.50, 2.35)

	var sim_phase := _practice_ai_phase
	var line_out_spd := 0.0
	var hint := ""
	var steer_val: float = _fight.current_rod_steer
	var cs_good: bool = (absf(_practice_pull_dir) > 0.30 and _practice_pull_dir * steer_val <= -0.25)
	var is_heavy := fish_w >= 3.8

	# Drain fish stamina dynamically based on smart player tactics (ulur on run, pump on mud_dive, counter-steer on patin!)
	var stam_drain := delta * (0.048 / clampf(weight_load, 0.72, 1.85))
	if sim_phase in ["fish_run", "recovery_burst"]:
		stam_drain *= 1.85 if not reeling else 0.90
		if cs_good:
			stam_drain *= (1.65 if active_fish_family == "patin" else 1.38)
		var sp_run_mult := 1.35 if active_fish_family == "patin" else (1.22 if sim_phase == "recovery_burst" else 1.0)
		var run_spd := (1.65 if sim_phase == "recovery_burst" else 1.32) * sp_run_mult * clampf(0.75 + weight_load * 0.34, 0.80, 1.75)
		line_out_spd = run_spd if not reeling else run_spd * 0.42
		var run_push := (0.85 if not reeling else (0.34 if is_heavy else 0.08)) * clampf(weight_load, 0.70, 1.55)
		_practice_distance = minf(22.8, _practice_distance + delta * run_push)
		hint = "ulur_senar"
	elif sim_phase == "mud_dive":
		if rod_ang >= 56.0:
			# Pumping rod pries catfish off mud bottom, drains heavy stamina, and gives fast lift recovery!
			stam_drain *= 2.15
			_practice_ai_phase_t -= delta * 1.35
			if reeling:
				_practice_distance = maxf(1.6, _practice_distance - delta * 2.75)
			hint = "pompa_gulung"
		else:
			# Blindly grinding reel while catfish digs into mud stalls progress on big fish!
			if is_heavy:
				_practice_distance = minf(22.5, _practice_distance + delta * (0.16 if reeling else 0.28))
			elif reeling:
				_practice_distance = maxf(1.6, _practice_distance - delta * 0.70)
			hint = "angkat_joran"
	else:
		var tire_bonus := 1.55 if sim_phase == "exhausted" else 1.0
		if reeling:
			var pump_gain := 1.34 if rod_ang >= 56.0 else 1.04
			if cs_good:
				pump_gain += (0.34 if active_fish_family == "patin" else 0.22)
			_practice_distance = maxf(1.6, _practice_distance - delta * (3.25 * tire_bonus / clampf(weight_load * 0.80, 0.75, 1.42)) * pump_gain)
			stam_drain *= 1.35
	_practice_fish_stamina = maxf(0.0, _practice_fish_stamina - stam_drain)

	_fight.can_land = _practice_distance <= 1.90
	if _fight.can_land:
		sim_phase = "net_ready"
		hint = "siap_serok"

	var phase_force := 1.24 if sim_phase == "recovery_burst" else (1.02 if sim_phase == "fish_run" else (0.90 if sim_phase == "mud_dive" else (0.36 if sim_phase == "exhausted" else 0.58)))
	var wave := 0.74 + 0.26 * sin(_offline_timer * (5.6 if active_fish_family == "bawal" else 3.4))
	var stam_factor := lerpf(0.60, 1.10, _practice_fish_stamina)
	var pull := clampf(phase_force * wave * stam_factor * foul_mult * clampf(0.74 + 0.28 * weight_load, 0.78, 1.58), 0.16, 1.60)
	var rod_load := clampf((rod_ang - 48.0) * 0.0035, -0.075, 0.12)
	var tension := clampf(0.20 + rod_load + pull * (0.30 + 0.30 * drag_v) + (0.18 if reeling else 0.0) + (0.24 if sim_phase in ["fish_run", "recovery_burst"] and reeling and drag_v > 0.62 else 0.0), 0.10, 1.16)

	# Beginner-friendly for small fish (<=2.8 kg); punishes blind hold-reel on heavy runs/mud dives (>=3.8 kg)!
	var running := sim_phase in ["fish_run", "recovery_burst"]
	var bad_mud_grind := (sim_phase == "mud_dive" and reeling and rod_ang < 56.0 and fish_w >= 4.2)
	if fish_w >= 3.8 and ((running and reeling) or bad_mud_grind):
		var size_factor := clampf((fish_w - 3.2) / 2.8, 0.38, 1.65)
		var rate := (0.48 + drag_v * 0.85) * size_factor
		if bad_mud_grind:
			rate *= 0.62
		if sim_phase == "recovery_burst":
			rate *= 1.25
		if cs_good:
			rate *= (0.35 if active_fish_family == "patin" else 0.52)
		_run_pressure = minf(0.78, _run_pressure + delta * rate)
	else:
		var cool_rate := 1.45 if not reeling else (0.72 if (sim_phase == "mud_dive" and rod_ang >= 56.0) else 0.38)
		_run_pressure = maxf(0.0, _run_pressure - delta * cool_rate)
	tension = minf(1.16, tension + _run_pressure)
	var rod_stress_ratio: float = 0.0
	if weight_load > 1.12 and drag_v > 0.70 and reeling and tension >= 0.84:
		_practice_rod_stress_sec += delta * (0.65 + (weight_load - 1.0))
	else:
		_practice_rod_stress_sec = maxf(0.0, _practice_rod_stress_sec - delta * 0.78)
	rod_stress_ratio = clampf(_practice_rod_stress_sec / 1.35, 0.0, 1.0)
	if rod_stress_ratio >= 0.42:
		hint = "joran_hampir_patah"
	if _practice_rod_stress_sec >= 1.35:
		_end_practice_loss("rod_snapped", "rod_overload_mismatch")
		return
	if active_fish_family == "bawal" and fish_w >= 3.8 and tension >= 0.76:
		_practice_bawal_chew_sec += delta * (1.25 if reeling else 0.65)
		if _practice_bawal_chew_sec >= 2.2:
			_end_practice_loss("line_snapped", "bawal_teeth_cut")
			return
	else:
		_practice_bawal_chew_sec = maxf(0.0, _practice_bawal_chew_sec - delta * 0.55)
	if tension >= 0.98:
		_practice_overtension_sec += delta
		if _practice_overtension_sec >= 0.52:
			_end_practice_loss("line_snapped", "line_overtension")
			return
	else:
		_practice_overtension_sec = maxf(0.0, _practice_overtension_sec - delta * 1.45)
	tension = minf(tension, 1.0)
	var headshake := clampf(absf(sin(_offline_timer * (7.8 if active_fish_family == "bawal" else 6.1))) * (0.94 if sim_phase in ["fish_run", "recovery_burst"] else 0.45), 0.0, 1.0)
	if cs_good:
		tension = maxf(0.12, tension - (0.14 if active_fish_family == "patin" else 0.09))
		if reeling and not running:
			_practice_distance = maxf(1.6, _practice_distance - delta * (1.05 if active_fish_family == "patin" else 0.75))
	_fight.current_tension = tension
	_fight.current_phase = sim_phase
	_fight.current_line_out_speed = line_out_spd
	_fight.current_fish_pull_dir = _practice_pull_dir
	_fight.current_counter_steer_good = cs_good
	_fight.current_tangle_risk = false
	_fight.current_tackle_hint = hint
	_fight.current_headshake = headshake
	_fight.current_distance_m = _practice_distance
	_fight.current_rod_load_ratio = tension
	HapticManager.update_fight(tension, line_out_spd, headshake, tension, fish_w, sim_phase, _fight.current_reel_rate, drag_v)
	if RoomManager._local_player != null:
		RoomManager._local_player.on_fight_state(_practice_distance, tension, rod_ang, reeling, _fight.can_land, line_out_spd, _practice_pull_dir, headshake)
		if RoomManager._arena_node != null:
			RoomManager._arena_node.fish_visuals.update_active_fight_fish(
				RoomManager._local_player.get_bobber_world_position(),
				RoomManager._local_player.global_position,
				active_size_tier,
				active_hook_location if not active_hook_location.is_empty() else "mouth",
				_practice_distance,
				active_fish_family,
				bool(_practice_rolled_fish.get("has_jackpot_ribbon", false)),
				sim_phase,
				headshake)
	_hud_elapsed += delta
	if _hud_elapsed < 0.066:
		return
	_hud_elapsed = 0.0
	_fight.fight_state_updated.emit({
		"distance_m": _practice_distance,
		"tension": tension,
		"pull_force": pull,
		"phase": sim_phase,
		"line_out_speed_mps": line_out_spd,
		"fish_pull_dir": _practice_pull_dir,
		"fish_pull_axis": _practice_pull_dir,
		"counter_steer_good": cs_good,
		"tackle_hint": hint,
		"rod_stress_ratio": rod_stress_ratio,
		"rod_angle": rod_ang,
		"stamina_ratio": _practice_fish_stamina,
		"can_land": _fight.can_land,
		"drag": _fight.current_drag,
		"foul_hooked": active_foul_hooked,
	})


func _process(delta: float) -> void:
	if RoomManager.current_mode != RoomManager.GameMode.SINGLEPLAYER_PRACTICE or _offline_phase.is_empty():
		return
	if _offline_phase == "fight":
		_practice_fight(delta)
		return
	if _offline_phase == "waiting_bite":
		_practice_cast_elapsed += delta
		var stab := maxf(14.0, float(_offline_bait_profile.get("water_stability_sec", 54.0)))
		current_bait_condition = clampf(1.0 - (_practice_cast_elapsed / stab), 0.0, 1.0)
		if current_bait_condition <= 0.02:
			feeding_cue_received.emit("bait_dissolved", "idle", 0.0)
			AudioManager.play_rule_violation()
			_end_practice_loss("bait_dissolved")
			return
		if _practice_cast_elapsed >= 28.0 and _practice_cue_stage < 3 and _practice_wait_total >= 26.0:
			_practice_cue_stage = 3
			feeding_cue_received.emit("bait_unsuitable_30s", "waiting_slow", current_bait_condition)
		var prog := clampf(_practice_cast_elapsed / maxf(0.5, _practice_wait_total), 0.0, 1.0)
		var b_style := "carp_lift" if active_fish_family == "carp" else ("bawal_snap" if active_fish_family == "bawal" else ("patin_steady" if active_fish_family == "patin" else "catfish_slide"))
		if prog >= 0.30 and _practice_cue_stage < 1:
			_practice_cue_stage = 1
			if RoomManager._local_player != null:
				RoomManager._local_player.on_feeding_cue("water_ripple", b_style, active_fish_family)
			AudioManager.play_feeding_nibble("water_ripple")
			feeding_cue_received.emit("water_ripple", "approaching_bait", current_bait_condition)
		elif prog >= 0.58 and _practice_cue_stage < 2:
			_practice_cue_stage = 2
			if RoomManager._local_player != null:
				RoomManager._local_player.on_feeding_cue("line_movement", b_style, active_fish_family)
			feeding_cue_received.emit("line_movement", "investigating_bait", current_bait_condition)
		elif prog >= 0.82 and _practice_cue_stage < 3:
			_practice_cue_stage = 3
			var rej_ch: float = float(_offline_bait_profile.get("rejection_chance", 0.0))
			if _practice_pending_reject or rej_ch >= 0.78:
				_practice_pending_reject = false
				if rej_ch >= 0.78:
					AudioManager.play_feeding_nibble("fish_rejected_bait")
					feeding_cue_received.emit("fish_rejected_bait_empty", "rejecting_bait", 0.0)
					_end_practice_loss("fish_rejected_bait_empty")
					return
				_offline_timer += 1.6
				_practice_wait_total += 1.6
				AudioManager.play_feeding_nibble("fish_rejected_bait")
				feeding_cue_received.emit("fish_rejected_bait", "rejecting_bait", current_bait_condition)
			else:
				if RoomManager._local_player != null:
					RoomManager._local_player.on_feeding_cue("subtle_nibble", b_style, active_fish_family)
				if current_rig_type == "glosor":
					AudioManager.play_glosor_bell()
				else:
					AudioManager.play_feeding_nibble("subtle_nibble")
				HapticManager.play_nibble()
				feeding_cue_received.emit("subtle_nibble", "testing_bait", current_bait_condition)
	elif _offline_phase == "biting":
		_practice_bite_elapsed += delta

	_offline_timer -= delta
	if _offline_timer <= 0.0:
		if _offline_phase == "waiting_bite":
			_offline_phase = "biting"
			_practice_bite_elapsed = 0.0
			_offline_timer = 2.2
			state_machine.transition_to(FishingStateMachineScript.State.BITING)
			var bs_now := "carp_lift" if active_fish_family == "carp" else ("bawal_snap" if active_fish_family == "bawal" else ("patin_steady" if active_fish_family == "patin" else "catfish_slide"))
			if RoomManager._local_player != null:
				RoomManager._local_player.on_bite_detected(bs_now)
			if current_rig_type == "glosor":
				AudioManager.play_glosor_bell()
			AudioManager.play_bite_alert("normal")
			HapticManager.fish_bite()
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

		"CHUM_ACCEPTED":
			chum_accepted.emit(payload)

		"CAST_ACCEPTED":
			var pid := String(payload.get("player_id", ""))
			var bpos := Vector3(float(payload.get("bobber_x", 0.0)), 0.0, float(payload.get("bobber_z", 0.0)))
			var enc_id := String(payload.get("encounter_id", ""))
			var dist_m := float(payload.get("distance_m", 10.0))
			var z_id := String(payload.get("zone", "mid_zone"))
			if pid == AuthenticationManager.player_id:
				hook_baited = false
				_capture_cast_recipe()
				active_encounter_id = enc_id
				last_cast_distance_m = dist_m
				last_cast_zone = z_id
				current_bait_condition = float(payload.get("bait_condition", 1.0))
				MotionFishingController.calibrate()
				HapticManager.play_cast_release(clampf(dist_m / 22.0, 0.2, 1.0))
				state_machine.transition_to(FishingStateMachineScript.State.WAITING_BITE)
				cast_tactical_feedback.emit(payload)
			cast_accepted.emit(pid, bpos, enc_id, dist_m, z_id)

		"FEEDING_CUE":
			var pid := String(payload.get("player_id", ""))
			if pid == AuthenticationManager.player_id:
				var cue := String(payload.get("cue", ""))
				var ai_st := String(payload.get("ai_state", ""))
				var b_style := String(payload.get("bite_style", ""))
				var f_fam := String(payload.get("fish_family", "lele"))
				current_bait_condition = float(payload.get("bait_condition", current_bait_condition))
				if RoomManager._local_player != null:
					RoomManager._local_player.on_feeding_cue(cue, b_style, f_fam)
				if cue == "false_line_rub":
					AudioManager.play_feeding_nibble("line_movement")
					HapticManager.play_false_rub()
				elif cue in ["water_ripple", "subtle_nibble"]:
					if cue == "subtle_nibble" and current_rig_type == "glosor":
						AudioManager.play_glosor_bell()
					else:
						AudioManager.play_feeding_nibble(cue)
					HapticManager.play_nibble()
				elif cue == "fish_rejected_bait":
					AudioManager.play_feeding_nibble(cue)
				elif cue == "bait_dissolved":
					AudioManager.play_rule_violation()
				if cue == "subtle_nibble" and state_machine.current_state == FishingStateMachineScript.State.WAITING_FOR_BITE:
					state_machine.transition_to(FishingStateMachineScript.State.BOBBER_NIBBLE)
				feeding_cue_received.emit(cue, ai_st, current_bait_condition)

		"BITE_EVENT":
			var pid := String(payload.get("player_id", ""))
			if pid == AuthenticationManager.player_id:
				active_encounter_id = String(payload.get("encounter_id", active_encounter_id))
				current_bait_condition = float(payload.get("bait_condition", current_bait_condition))
				state_machine.transition_to(FishingStateMachineScript.State.BITING)
				var inten := String(payload.get("intensity", "normal"))
				var b_style := String(payload.get("bite_style", ""))
				if RoomManager._local_player != null:
					RoomManager._local_player.on_bite_detected(b_style)
				if current_rig_type == "glosor":
					AudioManager.play_glosor_bell()
				AudioManager.play_bite_alert(inten)
				HapticManager.fish_bite(inten in ["strong", "heavy", "aggressive"])
				bite_detected.emit(
					active_encounter_id,
					inten,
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
				active_fish_family = String(payload.get("fish_family", "catfish"))
				HapticManager.play_strike(hooked, not is_foul)
				if hooked:
					state_machine.transition_to(FishingStateMachineScript.State.FIGHTING)
				else:
					AudioManager.stop_fight_loops()
					HapticManager.reset_fight()
					active_encounter_id = ""
					state_machine.transition_to(FishingStateMachineScript.State.SEATED_READY)
			if not hooked:
				line_cleared.emit(pid, reason)
			hook_resolved.emit(pid, hooked, reason, h_loc, is_foul)

		"FIGHT_EVENT":
			var pid := String(payload.get("player_id", ""))
			var ev := String(payload.get("event", ""))
			if ev in ["bite_missed", "line_snapped", "rod_snapped", "fish_escaped", "line_retrieved"]:
				if pid == AuthenticationManager.player_id:
					AudioManager.stop_fight_loops()
					if ev == "rod_snapped":
						AudioManager.play_rod_snap()
					active_encounter_id = ""
					hook_baited = false
					current_bait_condition = 0.0
					state_machine.transition_to(FishingStateMachineScript.State.SEATED_READY)
				line_cleared.emit(pid, ev)

		"LANDING_RESULT":
			var pid := String(payload.get("player_id", ""))
			if pid == AuthenticationManager.player_id:
				var ok_c := bool(payload.get("is_valid_catch", true))
				var ok_b := bool(payload.get("is_babon", false))
				record_fishdex_catch(payload)
				AudioManager.play_net_land(false)
				AudioManager.play_weigh_verdict(ok_c, ok_b)
				HapticManager.reset_fight()
				HapticManager.play_land_verdict(ok_c, ok_b)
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
			AudioManager.play_rule_violation()
			rule_violation_received.emit(payload)

		"CATCH_ANNOUNCEMENT":
			AudioManager.play_toa_announcement()
			if RoomManager._arena_node != null and RoomManager._arena_node.has_method("trigger_staff_babon_applause"):
				RoomManager._arena_node.trigger_staff_babon_applause()
			catch_announced.emit(payload)
