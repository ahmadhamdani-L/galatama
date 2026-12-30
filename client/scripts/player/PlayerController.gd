extends CharacterBody3D
## Local predicted angler controller using the rigged Indonesian HumanoidAnglerVisual,
## 17 blended skeletal animations, 5-bone parabolic rod flex, and 3D ballistic casting trajectory.

const HumanoidVisualScript := preload("res://scripts/player/HumanoidAnglerVisual.gd")
const AnglerFishingRigScript := preload("res://scripts/fishing/AnglerFishingRig3D.gd")

const WALK_SPEED_MPS: float = 4.2
const NET_SEND_INTERVAL_SEC: float = 1.0 / 15.0
const OUTER_HALF_X: float = 36.0
const OUTER_HALF_Z: float = 20.0
const WATER_LIMIT_X: float = 28.6
const WATER_LIMIT_Z: float = 12.6

var display_name: String = "Angler"
var clan_tag: String = ""
var vip_tier: int = 0
var seated_station_id: int = 0
var rod_equipped: bool = false
var mobile_input_vector: Vector2 = Vector2.ZERO

var _send_accum: float = 0.0
var _suppress_move_until_msec: int = 0
var _last_sent_pos: Vector3 = Vector3(9999, 9999, 9999)
var _last_sent_yaw: float = 9999.0
var _last_sent_anim: String = ""
var _predicted_history: Dictionary = {}
var _emote_timer: float = 0.0
var _is_charging_cast: bool = false

var _humanoid: Node3D
var _fishing_rig: Node3D
var _body_collider: CollisionShape3D
var _name_label: Label3D
var _emote_label: Label3D
var _breath_time := 0.0
var _strike_kick := 0.0
var _cast_punch := 0.0
var _fight_tension_cam := 0.0
var _fight_rod_lift_cam := 0.0
var _fight_pull_dir_cam := 0.0
var _is_fighting_cam := false
var _bobber_focus_target := 0.0
var _bobber_focus_cur := 0.0
var _landing_climax_timer := 0.0
var controls_blocked := false
var reeling := false
var _camera_pivot := preload("res://scripts/player/FishingOrbit.gd").new()
var _camera_3d: Camera3D


func _ready() -> void:
	_build_humanoid_and_camera()
	_fishing_rig = AnglerFishingRigScript.new()
	add_child(_fishing_rig)
	InventoryController.inventory_loaded.connect(_on_local_inventory_synced)


func _on_local_inventory_synced(_inv: Dictionary, prof: Dictionary) -> void:
	if _humanoid == null:
		return
	var rod_id := String(prof.get("equipped_rod_id", InventoryController.equipped_loadout.get("rod_id", "rod_bamboo_starter")))
	var reel_id := String(prof.get("equipped_reel_id", InventoryController.equipped_loadout.get("reel_id", "reel_basic_1000")))
	var line_id := String(prof.get("equipped_line_id", InventoryController.equipped_loadout.get("line_id", "line_mono_8lb")))
	var skin := String(prof.get("character_skin", "angler_jacket_blue"))
	var starlight_id := String(prof.get("starlight_cosmetic", "starlight_green"))
	_humanoid.apply_appearance(skin, "", false)
	_humanoid.apply_rod_tier_visual(rod_id)
	if _humanoid.has_method("apply_reel_tier_visual"):
		_humanoid.apply_reel_tier_visual(reel_id)
	if _fishing_rig != null:
		if _fishing_rig.has_method("set_starlight_style"):
			_fishing_rig.set_starlight_style(starlight_id)
		if _fishing_rig.has_method("set_line_style"):
			_fishing_rig.set_line_style(line_id)


func setup_local(p_name: String, pos: Vector3, yaw_rad: float, snap: Dictionary = {}) -> void:
	display_name = p_name
	global_position = pos
	_camera_pivot.center_on(pos, atan2(pos.x, pos.z))
	if _humanoid != null:
		_humanoid.rotation.y = yaw_rad
	if not snap.is_empty():
		apply_cosmetics_and_bobber_from_snapshot(snap)
	_refresh_nameplate()
	_last_sent_pos = pos
	_last_sent_yaw = yaw_rad


func apply_cosmetics_and_bobber_from_snapshot(snap: Dictionary) -> void:
	clan_tag = String(snap.get("clan_tag", clan_tag))
	vip_tier = int(snap.get("vip_tier", vip_tier))
	rod_equipped = bool(snap.get("rod_equipped", rod_equipped))

	var app: Dictionary = snap.get("appearance", {})
	var eq: Dictionary = snap.get("equipment", {})
	var skin := String(app.get("character_skin", "angler_jacket_blue"))
	var starlight_id := String(app.get("starlight_cosmetic", "starlight_green"))
	var rod_id := String(eq.get("rod_id", InventoryController.equipped_loadout.get("rod_id", "rod_bamboo_starter")))
	var reel_id := String(eq.get("reel_id", InventoryController.equipped_loadout.get("reel_id", "reel_basic_1000")))
	var line_id := String(eq.get("line_id", InventoryController.equipped_loadout.get("line_id", "line_mono_8lb")))
	if _humanoid != null:
		_humanoid.apply_appearance(skin, "", false)
		if app.has("gender") or app.has("hairstyle") or app.has("skin_tone"):
			_humanoid.apply_character_customization(
				String(app.get("gender", "male")),
				String(app.get("hairstyle", "short")),
				String(app.get("hair_color", "jet_black")),
				String(app.get("skin_tone", "sawo_matang")),
				bool(app.get("wear_cap", true))
			)
		_humanoid.apply_rod_tier_visual(rod_id)
		if _humanoid.has_method("apply_reel_tier_visual"):
			_humanoid.apply_reel_tier_visual(reel_id)
		_humanoid.set_rod_visible(rod_equipped)
	if _fishing_rig != null:
		if _fishing_rig.has_method("set_starlight_style"):
			_fishing_rig.set_starlight_style(starlight_id)
		if _fishing_rig.has_method("set_line_style"):
			_fishing_rig.set_line_style(line_id)

	if bool(snap.get("has_bobber", false)) and _fishing_rig != null:
		rod_equipped = true
		_humanoid.set_rod_visible(true)
		_fishing_rig.show_cast(Vector3(float(snap.get("bobber_x", 0.0)), 0.0, float(snap.get("bobber_z", 0.0))))
	_refresh_nameplate()


func set_cast_stance(standing: bool) -> void:
	if seated_station_id > 0 and not _is_charging_cast:
		_humanoid.set_stance(standing)


func is_standing_cast() -> bool:
	return _humanoid != null and _humanoid.standing_cast


func show_bait_change() -> void:
	if seated_station_id > 0:
		_humanoid.set_rod_visible(true)
		_humanoid.play_one_shot("bait_change", 1.45, "waiting_bite")


func begin_cast_windup() -> void:
	if seated_station_id <= 0 or _humanoid == null:
		return
	_is_charging_cast = true
	rod_equipped = true
	_humanoid.set_rod_visible(true)
	_humanoid.set_rod_bend(-0.38)
	_humanoid.play_blended("casting_prepare", 0.14)


func update_cast_aim_preview(predicted_landing: Vector3, zone_name: String) -> void:
	if _fishing_rig != null and _humanoid != null:
		_fishing_rig.show_aim_preview(_humanoid.get_rod_tip_world_position(), predicted_landing, zone_name)


func cancel_cast_windup() -> void:
	_is_charging_cast = false
	if _fishing_rig != null:
		_fishing_rig.hide_aim_preview()
	if _humanoid != null:
		_humanoid.set_rod_bend(0.0)


func get_camera_3d() -> Camera3D:
	return _camera_3d


func get_bobber_world_position() -> Vector3:
	if _fishing_rig != null:
		return _fishing_rig.current_bobber_world
	return global_position


func on_cast_accepted(bobber_pos: Vector3, flight_ms: int = 650, dist_m: float = 0.0, rig_type: String = "float") -> void:
	reeling = false
	_is_charging_cast = false
	_is_fighting_cam = false
	_fight_tension_cam = 0.0
	_bobber_focus_target = 0.0
	_landing_climax_timer = 0.0
	if flight_ms > 0:
		_cast_punch = 1.0
	rod_equipped = true
	if _humanoid != null:
		_humanoid.set_rod_visible(true)
		if flight_ms > 0:
			_humanoid.set_rod_bend(0.28)
			_humanoid.play_one_shot("casting_release", 0.65, "waiting_bite", 0.10)
		else:
			_humanoid.play_blended("waiting_bite")
	if _fishing_rig != null and _humanoid != null:
		_fishing_rig.rig_mode = rig_type
		_fishing_rig.launch_ballistic_cast(_humanoid.get_rod_tip_world_position(), bobber_pos, flight_ms)
		if dist_m > 0.5:
			_fishing_rig.set_distance_badge(dist_m, true)
	get_tree().create_timer(0.45).timeout.connect(func():
		if _humanoid != null and _fishing_rig.has_bobber and not _fishing_rig.is_fighting:
			_humanoid.set_rod_bend(0.11 if rig_type == "glosor" else 0.06)
	)


func on_feeding_cue(cue: String, bite_style: String = "", fish_family: String = "lele") -> void:
	if cue == "subtle_nibble":
		_bobber_focus_target = 0.72
	elif cue in ["water_ripple", "line_movement", "false_line_rub"]:
		_bobber_focus_target = maxf(_bobber_focus_target, 0.45)
	elif cue in ["fish_rejected_bait", "bait_unsuitable_30s", "bait_dissolved"]:
		_bobber_focus_target = 0.0
	if _fishing_rig != null:
		_fishing_rig.trigger_feeding_nibble(cue, bite_style)
		if RoomManager._arena_node != null and RoomManager._arena_node.get("fish_visuals") != null and cue in ["water_ripple", "line_movement", "subtle_nibble"]:
			RoomManager._arena_node.fish_visuals.show_approaching_fish(_fishing_rig.current_bobber_world, fish_family, cue)
	if _humanoid != null and cue in ["line_movement", "subtle_nibble"]:
		_humanoid.set_rod_bend(0.14)
		_humanoid.play_blended("bobber_observation", 0.18)
		get_tree().create_timer(0.55).timeout.connect(func():
			if _humanoid != null and _fishing_rig != null and _fishing_rig.has_bobber and not _fishing_rig.is_biting and not _fishing_rig.is_fighting:
				_humanoid.set_rod_bend(0.06)
				_humanoid.play_blended("waiting_bite", 0.24)
		)


func on_bite_detected(bite_style: String = "") -> void:
	_bobber_focus_target = 1.0
	_strike_kick = maxf(_strike_kick, 0.45)
	if _humanoid != null:
		_humanoid.set_rod_bend(0.22)
		_humanoid.play_blended("bobber_observation", 0.12)
	if _fishing_rig != null:
		_fishing_rig.set_bite_active(bite_style)


func on_hook_attempt() -> void:
	_bobber_focus_target = 0.0
	_strike_kick = 1.35
	if _humanoid != null:
		_humanoid.set_rod_bend(0.72)
		_humanoid.play_one_shot("hook_setting", 0.50, "fish_fight", 0.08)


func on_fight_state(distance_m: float, tension: float, rod_angle_deg: float, is_reeling: bool = false, can_land: bool = false, line_out_speed: float = 0.0, pull_dir: float = 0.0, headshake: float = 0.0) -> void:
	_is_fighting_cam = true
	_fight_tension_cam = clampf(tension, 0.0, 1.0)
	_fight_rod_lift_cam = clampf((rod_angle_deg - 45.0) / 30.0, -0.5, 1.0)
	_fight_pull_dir_cam = lerpf(_fight_pull_dir_cam, clampf(pull_dir, -1.0, 1.0), 0.25)
	if tension > 0.80 or headshake > 0.65:
		_strike_kick = maxf(_strike_kick, maxf(tension * 0.56, headshake * 0.42))
	if _humanoid != null:
		_humanoid.set_rod_visible(true)
		var pump_bonus: float = maxf(0.0, _fight_rod_lift_cam) * 0.16
		_humanoid.set_rod_bend(0.22 + tension * 0.86 + pump_bonus)
		if _humanoid.has_method("set_fight_physics"):
			_humanoid.set_fight_physics(line_out_speed, pull_dir, headshake)
		if can_land and distance_m <= 2.6:
			_humanoid.set_landing_net_visible(true)
			_humanoid.play_blended("landing_net_use", 0.18)
		elif rod_angle_deg >= 62.0:
			_humanoid.set_landing_net_visible(false)
			_humanoid.play_blended("rod_pump_lift", 0.14)
		elif line_out_speed > 0.18 and not is_reeling:
			_humanoid.set_landing_net_visible(false)
			_humanoid.play_blended("line_pay_out", 0.16)
		elif tension > 0.78:
			_humanoid.set_landing_net_visible(false)
			_humanoid.play_blended("rod_bending_heavy", 0.16)
		elif is_reeling:
			_humanoid.set_landing_net_visible(false)
			_humanoid.play_blended("reeling", 0.16, 1.38)
		else:
			_humanoid.set_landing_net_visible(false)
			_humanoid.play_blended("fish_fight", 0.20)
	if _fishing_rig != null:
		_fishing_rig.update_fight_visual(global_position, distance_m, tension)


func on_fish_landed(is_valid_catch: bool = true, species := "lele_master") -> void:
	on_line_cleared()
	if is_valid_catch:
		_landing_climax_timer = 0.85
		_strike_kick = maxf(_strike_kick, 0.65)
	if _humanoid != null:
		_humanoid.show_net_catch(species)
		if is_valid_catch:
			if _humanoid.has_method("set_facial_expression"):
				_humanoid.set_facial_expression("happy", 3.6)
			_humanoid.play_one_shot("fish_landing", 0.85, "waiting_bite" if (seated_station_id > 0 and rod_equipped) else ("sitting_lapak" if seated_station_id > 0 else "idle_standing"), 0.12)
		else:
			if _humanoid.has_method("set_facial_expression"):
				_humanoid.set_facial_expression("shocked", 2.8)
			# Foul-hooked invalid catch: inspect & release calmly without celebration!
			_humanoid.play_one_shot("looking_pond", 0.90, "sitting_lapak" if seated_station_id > 0 else "idle_standing", 0.16)


func on_line_cleared(reason: String = "") -> void:
	if _humanoid != null:
		_humanoid.motion_lift = 0.0
		_humanoid.motion_steer = 0.0
	reeling = false
	_is_charging_cast = false
	_is_fighting_cam = false
	_fight_tension_cam = 0.0
	_fight_rod_lift_cam = 0.0
	_fight_pull_dir_cam = 0.0
	_bobber_focus_target = 0.0
	if _humanoid != null:
		if reason == "rod_snapped":
			# Dramatic 3D whip-back flex recoil + golden splinter spark burst at the rod tip!
			_humanoid.set_rod_bend(1.15)
			_spawn_rod_snap_splinter_vfx()
			get_tree().create_timer(0.14).timeout.connect(func():
				if is_instance_valid(_humanoid):
					_humanoid.set_rod_bend(0.0)
			)
		else:
			_humanoid.set_rod_bend(0.0)
		_humanoid.set_landing_net_visible(false)
		if seated_station_id > 0:
			match reason:
				"line_snapped", "rod_snapped", "fish_escaped":
					if _humanoid.has_method("set_facial_expression"):
						_humanoid.set_facial_expression("shocked", 2.6)
					_humanoid.play_one_shot("lost_fish", 1.18, "waiting_bite", 0.06)
				"line_retrieved":
					_humanoid.play_one_shot("retrieve_line", 1.24, "waiting_bite")
				"bite_missed":
					if _humanoid.has_method("set_facial_expression"):
						_humanoid.set_facial_expression("shocked", 2.0)
					_humanoid.play_one_shot("missed_bite", 0.92, "waiting_bite")
				_:
					_humanoid.play_blended("waiting_bite" if rod_equipped else "sitting_lapak", 0.20)
	if _fishing_rig != null:
		if reason == "line_retrieved":
			_fishing_rig.retrieve_line()
		else:
			_fishing_rig.clear_cast()


func apply_local_character_custom(custom: Dictionary) -> void:
	HumanoidVisualScript.save_local_customization(custom)
	if _humanoid != null and _humanoid.has_method("apply_character_customization"):
		_humanoid.apply_character_customization(
			String(custom.get("gender", "male")),
			String(custom.get("hairstyle", "short")),
			String(custom.get("hair_color", "jet_black")),
			String(custom.get("skin_tone", "sawo_matang")),
			bool(custom.get("wear_cap", true))
		)


func apply_station_state(station_id: int, pos: Vector3, yaw_rad: float) -> void:
	var prev_station := seated_station_id
	seated_station_id = station_id
	velocity = Vector3.ZERO
	if _body_collider != null:
		_body_collider.disabled = (station_id > 0)
	global_position = pos if station_id > 0 else _clamp_to_walkway(pos)
	if prev_station != station_id:
		mobile_input_vector = Vector2.ZERO
		if station_id > 0:
			_camera_pivot.center_on(global_position, yaw_rad + PI)
	if station_id == 0:
		_humanoid.set_stance(false)
		on_line_cleared()
		if _humanoid != null:
			var next_stand := "rod_holding" if rod_equipped else "idle_standing"
			if prev_station > 0:
				_humanoid.play_one_shot("stand_up", 0.42, next_stand, 0.14)
			else:
				_humanoid.play_blended(next_stand, 0.20)
	else:
		# Automatically ready spinning rod in both hands when sitting at a Galatama lapak
		if not rod_equipped:
			rod_equipped = true
			if RoomManager.current_mode == RoomManager.GameMode.ONLINE_MULTIPLAYER:
				NetworkManager.send_message("EQUIP_STATE", {
					"rod_equipped": true,
					"rod_id": String(InventoryController.equipped_loadout.get("rod_id", "rod_bamboo_starter")),
				})
		if _humanoid != null:
			_humanoid.rotation.y = yaw_rad
			_humanoid.set_rod_visible(rod_equipped)
			var next_sit := "waiting_bite" if rod_equipped else "sitting_lapak"
			if prev_station == 0:
				_humanoid.play_one_shot("sit_down", 0.44, next_sit, 0.14)
			else:
				_humanoid.play_blended(next_sit, 0.20)
	_refresh_nameplate()


func _refresh_nameplate() -> void:
	if _name_label == null:
		return
	var prefix := ("[%s] " % clan_tag) if not clan_tag.is_empty() else ""
	var vip_badge := " [VIP]" if vip_tier > 0 else ""
	if seated_station_id > 0:
		# Local player identity & lapak are shown in the sleek HUD top-left & bottom-left pills (matching reference image!)
		_name_label.visible = false
	else:
		_name_label.visible = true
		_name_label.position.y = 1.92
		_name_label.text = "%s%s%s" % [prefix, display_name, vip_badge]


func reconcile_from_server(delta_info: Dictionary) -> void:
	var ack_seq := int(delta_info.get("ack_seq", 0))
	var corrected := bool(delta_info.get("corrected", false))
	var auth_pos := Vector3(
		float(delta_info.get("x", global_position.x)),
		0.0,
		float(delta_info.get("z", global_position.z))
	)
	for k in _predicted_history.keys():
		if int(k) < ack_seq:
			_predicted_history.erase(k)
	if seated_station_id > 0:
		return
	if corrected:
		global_position = global_position.lerp(auth_pos, 0.65)
	elif _predicted_history.has(ack_seq):
		var predicted_at_seq: Vector3 = _predicted_history[ack_seq]
		if predicted_at_seq.distance_to(auth_pos) > 0.45:
			global_position = global_position.lerp(auth_pos, 0.5)
	_predicted_history.erase(ack_seq)


func show_emote_bubble(emote_id: String) -> void:
	if _emote_label != null:
		_emote_label.text = "[ %s ]" % emote_id.to_upper()
		_emote_label.visible = true
		_emote_timer = 2.5
	if _humanoid != null and _humanoid.has_method("play_emote"):
		_humanoid.play_emote(emote_id, 1.65)


func toggle_equip_rod() -> void:
	rod_equipped = not rod_equipped
	if _humanoid != null:
		_humanoid.set_rod_visible(rod_equipped)
		if seated_station_id == 0:
			_humanoid.play_blended("rod_holding" if rod_equipped else "idle_standing", 0.20)
	if RoomManager.current_mode == RoomManager.GameMode.ONLINE_MULTIPLAYER:
		NetworkManager.send_message("EQUIP_STATE", {
			"rod_equipped": rod_equipped,
			"rod_id": String(InventoryController.equipped_loadout.get("rod_id", "rod_bamboo_starter")),
		})


func trigger_emote(emote_id: String) -> void:
	if RoomManager.current_mode == RoomManager.GameMode.ONLINE_MULTIPLAYER:
		NetworkManager.send_message("PLAYER_EMOTE", {"emote_id": emote_id})
	else:
		show_emote_bubble(emote_id)


func _unhandled_input(event: InputEvent) -> void:
	if controls_blocked or get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if event.is_action_pressed("interact_station"):
		if seated_station_id > 0:
			RoomManager.request_stand_station()
		else:
			var near_id := RoomManager.find_nearest_free_station(global_position)
			if near_id > 0:
				RoomManager.request_sit_station(near_id)
	elif event.is_action_pressed("toggle_rod"):
		toggle_equip_rod()
	elif event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_X and seated_station_id == 0:
			var near_id := RoomManager.find_nearest_free_station(global_position)
			if near_id > 0:
				RoomManager.request_sit_station(near_id)
		elif event.button_index == JOY_BUTTON_Y and seated_station_id == 0:
			toggle_equip_rod()
		elif event.button_index == JOY_BUTTON_LEFT_STICK and seated_station_id > 0:
			RoomManager.request_stand_station()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				trigger_emote("wave")
			KEY_2:
				trigger_emote("cheer")
			KEY_3:
				trigger_emote("trophy")
			KEY_4:
				trigger_emote("laugh")


func _process(delta: float) -> void:
	if _fishing_rig != null and _humanoid != null:
		_fishing_rig.update_frame(delta, _humanoid.get_rod_tip_world_position())


func _physics_process(delta: float) -> void:
	if _emote_timer > 0.0:
		_emote_timer -= delta
		if _emote_timer <= 0.0 and _emote_label != null:
			_emote_label.visible = false

	if _camera_pivot != null and _camera_3d != null:
		var target_cam_pos := Vector3(0.38, 1.02, 2.05)
		var target_look := Vector3(0.0, -0.70, -5.5)
		if seated_station_id > 0 and _humanoid != null:
			# Cinematic over-the-right-shoulder framing matching reference image:
			# Angler in black/red jersey & blue chair with towel on left-third; pond, bobber & stadium banners across center-right!
			target_cam_pos = Vector3(0.61, 0.28, 1.25)
			target_look = Vector3(-0.48, -1.52, -9.5)
			if is_standing_cast():
				target_cam_pos = Vector3(0.74, 0.76, 1.32)
				target_look.y = -1.16
		_breath_time += delta
		_strike_kick = move_toward(_strike_kick, 0.0, delta * 2.6)
		_cast_punch = move_toward(_cast_punch, 0.0, delta * 2.8)
		_landing_climax_timer = maxf(0.0, _landing_climax_timer - delta)
		if _fishing_rig == null or not _fishing_rig.has_bobber or _is_fighting_cam:
			_bobber_focus_target = 0.0
		_bobber_focus_cur = lerpf(_bobber_focus_cur, _bobber_focus_target, minf(1.0, delta * 4.5))
		var breath_y: float = 0.008 * sin(_breath_time * 1.65)
		var breath_x: float = 0.005 * cos(_breath_time * 0.95)
		var tension_tremor: float = 0.0
		if _is_fighting_cam and _fight_tension_cam > 0.46:
			tension_tremor = (_fight_tension_cam - 0.46) * 0.044 * sin(_breath_time * 46.0)
		target_cam_pos.x += breath_x + tension_tremor * 0.65
		target_cam_pos.y += breath_y + 0.044 * _strike_kick * sin(_breath_time * 38.0) + tension_tremor
		if _is_fighting_cam:
			# Warm, intimate battle framing: lean camera laterally with fish run & tighten FOV under heavy tension!
			target_cam_pos.x += _fight_pull_dir_cam * 0.14
			target_cam_pos.z -= 0.10 + maxf(0.0, _fight_rod_lift_cam) * 0.09
			target_look.x += _fight_pull_dir_cam * 1.15
			target_look.y += _fight_rod_lift_cam * 0.42
		elif _bobber_focus_cur > 0.01 and _fishing_rig != null and _fishing_rig.has_bobber and seated_station_id > 0:
			# Smooth auto-focus toward the bobber when fish nibbles/bites so mobile players read bobber dips clearly!
			var bob_local := _camera_pivot.to_local(_fishing_rig.current_bobber_world)
			target_look = target_look.lerp(bob_local, _bobber_focus_cur * 0.56)
			target_cam_pos.z -= _bobber_focus_cur * 0.16
		elif _landing_climax_timer > 0.0:
			var clx := sin((_landing_climax_timer / 0.85) * PI)
			target_cam_pos.y += clx * 0.12
			target_cam_pos.z -= clx * 0.22
		var target_fov: float = 60.0
		if _is_charging_cast:
			target_fov = 56.2
		elif _is_fighting_cam:
			target_fov = 56.4 - _fight_tension_cam * 6.8 + _strike_kick * 2.2
		elif _bobber_focus_cur > 0.01:
			target_fov = lerpf(60.0, 42.0, _bobber_focus_cur) + _strike_kick * 1.6
		elif _landing_climax_timer > 0.0:
			target_fov = lerpf(60.0, 47.0, sin((_landing_climax_timer / 0.85) * PI))
		else:
			target_fov = 60.0 + _cast_punch * 2.8 + _strike_kick * 2.2
		_camera_3d.fov = lerpf(_camera_3d.fov, target_fov, minf(1.0, delta * 6.5))
		_camera_pivot.follow(_camera_3d, global_position, target_cam_pos, target_look, delta)

	if seated_station_id > 0:
		return

	var input_dir := Vector2.ZERO
	if not controls_blocked and not (get_viewport().gui_get_focus_owner() is LineEdit):
		input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		var jx := Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
		var jy := Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)
		var jvec := Vector2(jx if absf(jx) > 0.16 else 0.0, jy if absf(jy) > 0.16 else 0.0)
		if jvec.length_squared() > input_dir.length_squared():
			input_dir = jvec.limit_length(1.0)
	if not controls_blocked and mobile_input_vector.length_squared() > 0.01:
		input_dir = mobile_input_vector

	var net_anim := "idle"
	if input_dir.length_squared() > 0.001:
		var input_mag := clampf(input_dir.length(), 0.25, 1.0)
		var direction := camera_relative(input_dir.normalized())
		var sprint_mult := 1.25 if Input.is_key_pressed(KEY_SHIFT) else 1.0
		var move_speed := WALK_SPEED_MPS * input_mag * sprint_mult
		# Physics-driven CharacterBody3D sliding so walking anglers cannot clip through lapak stalls,
		# pond curb, shelter posts, Warung Kopi, Saung Bambu, motorbikes, trees, or bamboo fences.
		velocity = direction * move_speed
		move_and_slide()
		global_position = _clamp_to_walkway(Vector3(global_position.x, 0.0, global_position.z))
		var target_yaw := atan2(direction.x, direction.z)
		if _humanoid != null:
			var yaw_diff := absf(angle_difference(_humanoid.rotation.y, target_yaw))
			_humanoid.rotation.y = lerp_angle(_humanoid.rotation.y, target_yaw, minf(1.0, delta * 14.0))
			var norm_spd := clampf(get_real_velocity().length() / (WALK_SPEED_MPS * 1.25), 0.0, 1.0)
			if _humanoid.has_method("set_locomotion_speed"):
				_humanoid.set_locomotion_speed(maxf(0.45 * input_mag, norm_spd))
			_humanoid.play_blended("turning" if yaw_diff > 0.85 else ("walk_brisk" if sprint_mult > 1.05 else "walking"), 0.18, 1.15)
		net_anim = "walk"
	else:
		velocity = Vector3.ZERO
		if _humanoid != null:
			if _humanoid.has_method("set_locomotion_speed"):
				_humanoid.set_locomotion_speed(0.0)
			_humanoid.play_blended("rod_holding" if rod_equipped else "idle_standing", 0.22)
		net_anim = "equip_rod" if rod_equipped else "idle"

	if RoomManager.current_mode != RoomManager.GameMode.ONLINE_MULTIPLAYER:
		return
	if seated_station_id > 0 or Time.get_ticks_msec() < _suppress_move_until_msec:
		return

	_send_accum += delta
	if _send_accum >= NET_SEND_INTERVAL_SEC:
		var cur_yaw: float = _humanoid.rotation.y if _humanoid != null else 0.0
		var pos_changed: bool = global_position.distance_to(_last_sent_pos) > 0.02
		var yaw_changed: bool = absf(angle_difference(cur_yaw, _last_sent_yaw)) > 0.025
		var anim_changed: bool = (net_anim != _last_sent_anim and net_anim == "walk")

		if pos_changed or yaw_changed or anim_changed:
			var seq := NetworkManager.next_sequence()
			_predicted_history[seq] = global_position
			NetworkManager.send_message("PLAYER_MOVE", {
				"x": snappedf(global_position.x, 0.001),
				"y": 0.0,
				"z": snappedf(global_position.z, 0.001),
				"yaw": snappedf(cur_yaw, 0.001),
				"anim": net_anim,
				"dt": snappedf(_send_accum, 0.001),
			}, seq)
			_last_sent_pos = global_position
			_last_sent_yaw = cur_yaw
			_last_sent_anim = net_anim
		_send_accum = 0.0


func camera_relative(axis: Vector2) -> Vector3:
	var right := _camera_3d.global_basis.x
	right.y = 0.0
	right = right.normalized()
	return right * axis.x + right.cross(Vector3.UP) * axis.y


func aim_sign() -> float:
	# Casting protocol uses world X, regardless of bank.
	return -1.0 if _camera_3d.global_basis.x.x < 0.0 else 1.0


func steer_sign() -> float:
	# Fight telemetry is relative to the seated angler.
	return aim_sign() * (-1.0 if seated_station_id <= 25 else 1.0)


func _clamp_to_walkway(pos: Vector3) -> Vector3:
	var out := Vector3(
		clampf(pos.x, -OUTER_HALF_X, OUTER_HALF_X),
		0.0,
		clampf(pos.z, -OUTER_HALF_Z, OUTER_HALF_Z)
	)
	if absf(out.x) < WATER_LIMIT_X and absf(out.z) < WATER_LIMIT_Z:
		var pen_x: float = WATER_LIMIT_X - absf(out.x)
		var pen_z: float = WATER_LIMIT_Z - absf(out.z)
		if pen_x < pen_z:
			out.x = WATER_LIMIT_X if out.x >= 0.0 else -WATER_LIMIT_X
		else:
			out.z = WATER_LIMIT_Z if out.z >= 0.0 else -WATER_LIMIT_Z
	return out


func _build_humanoid_and_camera() -> void:
	# Configure 3D capsule physics body for obstacle-aware XZ sliding
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 2
	collision_mask = 1 | 4
	safe_margin = 0.02
	_body_collider = CollisionShape3D.new()
	_body_collider.name = "AnglerBodyCollider"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.30
	cap.height = 1.65
	_body_collider.shape = cap
	_body_collider.position = Vector3(0.0, 0.85, 0.0)
	add_child(_body_collider)

	_humanoid = HumanoidVisualScript.new()
	add_child(_humanoid)
	_humanoid.apply_appearance("angler_jacket_blue", "cap_galatama", false)

	_name_label = Label3D.new()
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.font_size = 21
	_name_label.outline_size = 7
	_name_label.modulate = Color(0.45, 1.0, 0.65)
	_name_label.position = Vector3(0.0, 1.92, 0.0)
	_name_label.text = display_name
	add_child(_name_label)

	_emote_label = Label3D.new()
	_emote_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_emote_label.font_size = 26
	_emote_label.outline_size = 8
	_emote_label.modulate = Color(1.0, 0.90, 0.30)
	_emote_label.position = Vector3(0.0, 2.22, 0.0)
	_emote_label.visible = false
	add_child(_emote_label)

	add_child(_camera_pivot)

	_camera_3d = Camera3D.new()
	_camera_3d.near = 0.045
	_camera_3d.fov = 60.0
	_camera_3d.position = Vector3(0.38, 1.02, 2.05)
	_camera_3d.look_at_from_position(Vector3(0.38, 1.02, 2.05), Vector3(0.0, -0.70, -5.5), Vector3.UP)
	_camera_3d.current = true
	_camera_pivot.add_child(_camera_3d)


func _spawn_rod_snap_splinter_vfx() -> void:
	if not is_inside_tree():
		return
	var tip_pos: Vector3 = global_position + Vector3(0.0, 1.6, 0.8)
	if _humanoid != null and _humanoid.has_method("get_rod_tip_world_position"):
		tip_pos = _humanoid.get_rod_tip_world_position()
	var vfx := CPUParticles3D.new()
	vfx.one_shot = true
	vfx.explosiveness = 0.92
	vfx.amount = 14
	vfx.lifetime = 0.55
	vfx.initial_velocity_min = 1.6
	vfx.initial_velocity_max = 3.8
	vfx.spread = 80.0
	vfx.gravity = Vector3(0.0, -7.2, 0.0)
	var m := BoxMesh.new()
	m.size = Vector3(0.04, 0.04, 0.14)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.78, 0.30)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.52, 0.16)
	m.material = mat
	vfx.mesh = m
	get_tree().root.add_child(vfx)
	vfx.global_position = tip_pos
	vfx.emitting = true
	get_tree().create_timer(0.85).timeout.connect(func():
		if is_instance_valid(vfx):
			vfx.queue_free()
	)
