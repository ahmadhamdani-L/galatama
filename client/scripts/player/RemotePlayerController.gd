extends Node3D
## Renders a real connected remote angler with 100 ms buffered snapshot interpolation,
## rigged Indonesian HumanoidAnglerVisual (17 blended animations), synchronized 5-bone parabolic rod flex,
## and ballistic 3D bobber trajectory + water splash effects.

const HumanoidVisualScript := preload("res://scripts/player/HumanoidAnglerVisual.gd")
const AnglerFishingRigScript := preload("res://scripts/fishing/AnglerFishingRig3D.gd")

const INTERPOLATION_DELAY_SEC: float = 0.100
const MAX_SNAPSHOT_BUFFER: int = 16

var player_id: String = ""
var display_name: String = "Remote Angler"
var clan_tag: String = ""
var vip_tier: int = 0
var station_id: int = 0
var anim_state: String = "idle"
var rod_equipped: bool = false
var is_connected: bool = true
var is_fighting_remote: bool = false

var _snapshots: Array[Dictionary] = []
var _humanoid: Node3D
var _fishing_rig: Node3D
var _remote_collider: CollisionShape3D
var _name_label: Label3D
var _emote_label: Label3D
var _emote_timer: float = 0.0
var _fight_pulse: float = 0.0
var _lod_frame_counter: int = 0
var _current_lod_tier: int = 0
var _lod_stagger_offset: int = 0
var _distant: MeshInstance3D
var _distant_mesh_key: int = -1
var _appearance := {}
var _equipment := {}
var _bobber := Vector3.ZERO
var _has_line := false
var _rig_type := "float"
var _standing_cast := false
var _heading := 0.0


func _ready() -> void:
	_build_remote_labels()
	_distant = MeshInstance3D.new()
	_distant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_distant)


func _refresh_distant() -> void:
	if _distant.visible:
		_distant.rotation.y = _heading
		var is_stand := (station_id == 0) or _standing_cast
		var variant := absi(player_id.hash()) % 4
		var has_rod := rod_equipped or _has_line
		var next_key := (100 if is_stand else 0) + variant * 4 + int(is_fighting_remote) * 2 + int(has_rod)
		if next_key != _distant_mesh_key:
			_distant_mesh_key = next_key
			var da = preload("res://scripts/player/DistantAngler.gd")
			_distant.mesh = da.standing(variant, is_fighting_remote, has_rod) if is_stand else da.seated(variant, is_fighting_remote, has_rod)


func _update_lod(snapshot := false) -> void:
	var camera := get_viewport().get_camera_3d()
	var reference := camera.global_position if camera else global_position
	var dist := global_position.distance_to(reference)
	var preset := GraphicsSettingsManager.current_preset
	# Keeps immediate left & right neighboring lapaks in full 27-bone rig while collapsing far crowd (both seated & standing!) to 1-draw-call proxies
	var limit := float([4.2, 5.0, 6.8][preset])
	# Hysteresis avoids rebuilding the rig repeatedly at the boundary.
	var far := dist > limit + (1.4 if _humanoid != null else 0.0)
	_name_label.visible = not far and dist < 12.0
	if _remote_collider != null:
		_remote_collider.disabled = (station_id > 0) or far
	if far:
		if _humanoid != null:
			_humanoid.queue_free()
			_fishing_rig.queue_free()
			_humanoid = null
			_fishing_rig = null
		if snapshot or not _distant.visible:
			_distant.show()
			_refresh_distant()
		_current_lod_tier = 2
		return
	_distant.hide()
	if _humanoid == null:
		_humanoid = HumanoidVisualScript.new()
		_humanoid.is_remote_actor = true
		add_child(_humanoid)
		_fishing_rig = AnglerFishingRigScript.new()
		_fishing_rig.is_remote_rig = true
		add_child(_fishing_rig)
		snapshot = true
	if snapshot:
		_humanoid.rotation.y = _heading
		_humanoid.set_stance(station_id > 0 and _standing_cast)
		_humanoid.apply_appearance(String(_appearance.get("character_skin", "angler_jacket_blue")),
				String(_appearance.get("hat_cosmetic", "cap_galatama")), true, player_id + "_" + display_name + "_" + str(station_id))
		if _appearance.has("gender") or _appearance.has("hairstyle") or _appearance.has("skin_tone"):
			_humanoid.apply_character_customization(
				String(_appearance.get("gender", "male")),
				String(_appearance.get("hairstyle", "short")),
				String(_appearance.get("hair_color", "jet_black")),
				String(_appearance.get("skin_tone", "sawo_matang")),
				bool(_appearance.get("wear_cap", true))
			)
		_humanoid.apply_rod_tier_visual(String(_equipment.get("rod_id", "rod_bamboo_starter")))
		_humanoid.set_rod_visible(rod_equipped or _has_line)
		_fishing_rig.set_starlight_style(String(_appearance.get("starlight_cosmetic", "starlight_green")))
		_fishing_rig.set_starlight_active(RoomManager.pond_conditions.get("time_of_day", "day") == "night")
		if _has_line:
			_fishing_rig.rig_mode = _rig_type
			_fishing_rig.show_cast(_bobber)
			_fishing_rig.is_fighting = is_fighting_remote
			_humanoid.play_blended("fish_fight" if is_fighting_remote else "waiting_bite", 0.2)
		else:
			_fishing_rig.clear_cast()
			_sync_locomotion_anim()
	_current_lod_tier = 0 if dist < minf(3.6, limit * 0.55) else 1
	_humanoid.set_lod_tier(_current_lod_tier, preset <= 1)


func apply_initial_snapshot(snap: Dictionary) -> void:
	player_id = String(snap.get("player_id", ""))
	display_name = String(snap.get("display_name", "Angler"))
	clan_tag = String(snap.get("clan_tag", ""))
	vip_tier = int(snap.get("vip_tier", 0))
	station_id = int(snap.get("station_id", 0))
	if _remote_collider != null:
		_remote_collider.disabled = (station_id > 0)
	anim_state = String(snap.get("anim_state", "idle"))
	rod_equipped = bool(snap.get("rod_equipped", false))
	is_connected = bool(snap.get("connected", true))

	_appearance = snap.get("appearance", {})
	_equipment = snap.get("equipment", {})
	_has_line = bool(snap.get("has_bobber", false))
	_bobber = Vector3(float(snap.get("bobber_x", 0)), 0, float(snap.get("bobber_z", 0)))
	_standing_cast = bool(snap.get("standing_cast", false))
	_rig_type = String(snap.get("rig_type", "float"))
	is_fighting_remote = _has_line and String(snap.get("fishing_state", "")) == "fighting"
	var pos := Vector3(
		float(snap.get("x", 0.0)),
		float(snap.get("y", 0.0)),
		float(snap.get("z", 0.0))
	)
	var yaw := float(snap.get("yaw", 0.0))

	global_position = pos
	_heading = yaw
	_update_lod(true)

	_snapshots.clear()
	_snapshots.append({
		"time": Time.get_ticks_msec() / 1000.0,
		"pos": pos,
		"yaw": yaw,
		"anim": anim_state,
	})
	_refresh_nameplate()


func show_bait_change() -> void:
	if station_id > 0 and _humanoid != null:
		_humanoid.play_one_shot("bait_change", 1.45, "waiting_bite")


func on_remote_cast(bobber_pos: Vector3, flight_ms: int = 650, standing := false, rig_type: String = "float") -> void:
	_has_line = true
	_bobber = bobber_pos
	_rig_type = rig_type
	_standing_cast = standing
	if _humanoid != null:
		_humanoid.set_stance(standing)
	rod_equipped = true
	is_fighting_remote = false
	_refresh_distant()
	if _humanoid != null:
		_humanoid.set_rod_visible(true)
		_humanoid.set_rod_bend(0.26)
		_humanoid.play_one_shot("casting_release", 0.65, "waiting_bite", 0.12)
	if _fishing_rig != null and _humanoid != null:
		_fishing_rig.rig_mode = rig_type
		_fishing_rig.launch_ballistic_cast(_humanoid.get_rod_tip_world_position(), bobber_pos, flight_ms)
	get_tree().create_timer(0.45).timeout.connect(func():
		if _humanoid != null and not is_fighting_remote:
			_humanoid.set_rod_bend(0.06)
	)


func on_remote_fight_event(event_name: String) -> void:
	if event_name in ["landed", "bite_missed", "line_snapped", "rod_snapped", "fish_escaped", "line_retrieved"]:
		_has_line = false
		_standing_cast = false
	match event_name:
		"bobber_bite":
			if _fishing_rig != null:
				_fishing_rig.set_bite_active()
			if _humanoid != null:
				_humanoid.set_rod_bend(0.24)
				_humanoid.play_blended("bobber_observation", 0.15)
		"hooked":
			is_fighting_remote = true
			if _fishing_rig != null:
				_fishing_rig.is_biting = false
				_fishing_rig.is_fighting = true
				_fishing_rig.line_tension = 0.60
			if _humanoid != null:
				_humanoid.set_rod_bend(0.72)
				_humanoid.play_one_shot("hook_setting", 0.48, "fish_fight", 0.10)
		"fish_run":
			is_fighting_remote = true
			if _fishing_rig != null:
				_fishing_rig.is_fighting = true
				_fishing_rig.line_tension = 0.88
			if _humanoid != null:
				_humanoid.set_rod_bend(0.95)
				_humanoid.play_blended("rod_bending_heavy", 0.16)
		"pump_and_reel", "exhausted":
			is_fighting_remote = true
			if _fishing_rig != null:
				_fishing_rig.is_fighting = true
				_fishing_rig.line_tension = 0.52
			if _humanoid != null:
				_humanoid.set_rod_bend(0.55)
				_humanoid.play_blended("reeling", 0.18)
		"nettable":
			is_fighting_remote = true
			if _humanoid != null:
				_humanoid.set_landing_net_visible(true)
				_humanoid.play_blended("landing_net_use", 0.18)
		"landed":
			is_fighting_remote = false
			AudioManager.play_net_land(true)
			if _fishing_rig != null:
				_fishing_rig.clear_cast()
			if _humanoid != null:
				_humanoid.set_rod_bend(0.0)
				_humanoid.set_landing_net_visible(true)
				_humanoid.play_one_shot("fish_landing", 0.80, "sitting_lapak" if station_id > 0 else "idle_standing", 0.14)
		"bite_missed", "line_snapped", "rod_snapped", "fish_escaped", "line_retrieved":
			is_fighting_remote = false
			if _fishing_rig != null:
				if event_name == "line_retrieved" and station_id > 0:
					_fishing_rig.retrieve_line()
				else:
					_fishing_rig.clear_cast()
			if _humanoid != null and station_id > 0:
				_humanoid.set_rod_bend(0.0)
				_humanoid.set_landing_net_visible(false)
				var clip: String = {"line_retrieved":"retrieve_line", "bite_missed":"missed_bite"}.get(event_name,"lost_fish")
				_humanoid.play_one_shot(clip, 1.15, "waiting_bite", 0.08)

	_refresh_distant()


func push_network_snapshot(delta_info: Dictionary) -> void:
	var now_sec := Time.get_ticks_msec() / 1000.0
	var pos := Vector3(
		float(delta_info.get("x", global_position.x)),
		float(delta_info.get("y", 0.0)),
		float(delta_info.get("z", global_position.z))
	)
	var yaw := float(delta_info.get("yaw", 0.0))
	var anim := String(delta_info.get("anim", "idle"))
	station_id = int(delta_info.get("station_id", station_id))
	rod_equipped = bool(delta_info.get("rod_equipped", rod_equipped))
	is_connected = true

	if _humanoid != null:
		_humanoid.set_rod_visible(rod_equipped or (_fishing_rig != null and _fishing_rig.has_bobber))

	_snapshots.append({
		"time": now_sec,
		"pos": pos,
		"yaw": yaw,
		"anim": anim,
	})
	while _snapshots.size() > MAX_SNAPSHOT_BUFFER:
		_snapshots.pop_front()
	_refresh_nameplate()


func apply_station_update(new_station_id: int, pos: Vector3, yaw: float) -> void:
	station_id = new_station_id
	if _remote_collider != null:
		_remote_collider.disabled = (station_id > 0)
	_heading = yaw
	if station_id == 0:
		_standing_cast = false
		on_remote_fight_event("line_retrieved")
	_snapshots.clear()
	var now_sec := Time.get_ticks_msec() / 1000.0
	anim_state = "sit" if station_id > 0 else "idle"
	_snapshots.append({
		"time": now_sec,
		"pos": pos,
		"yaw": yaw,
		"anim": anim_state,
	})
	global_position = pos
	_update_lod(true)
	_refresh_nameplate()


func set_connection_state(connected_flag: bool) -> void:
	is_connected = connected_flag
	_refresh_nameplate()


func show_emote_bubble(emote_id: String) -> void:
	if _emote_label != null:
		_emote_label.text = "[ %s ]" % emote_id.to_upper()
		_emote_label.visible = true
		_emote_timer = 2.5
	if _humanoid != null and _humanoid.has_method("play_emote"):
		_humanoid.play_emote(emote_id, 1.65)


func _process(delta: float) -> void:
	if _emote_timer > 0.0:
		_emote_timer -= delta
		if _emote_timer <= 0.0 and _emote_label != null:
			_emote_label.visible = false

	# Staggered distance LOD evaluation across 50 players (never spikes all 49 on the same frame!)
	_lod_frame_counter = (_lod_frame_counter + 1) % 12
	var is_low := (GraphicsSettingsManager != null and GraphicsSettingsManager.current_preset == GraphicsSettingsManager.Preset.LOW)
	if _lod_frame_counter == _lod_stagger_offset:
		_update_lod()

	if is_fighting_remote and _humanoid != null:
		_fight_pulse += delta * 4.8
		_humanoid.set_rod_bend(0.62 + sin(_fight_pulse) * 0.25)

	if _fishing_rig != null and _humanoid != null:
		var active_rig: bool = _fishing_rig.has_bobber or _fishing_rig.is_in_flight or is_fighting_remote
		if active_rig:
			var stride := 6 if (is_low and _current_lod_tier >= 1 and not _fishing_rig.is_in_flight) else (3 if _current_lod_tier >= 1 else 1)
			if stride == 1 or ((_lod_frame_counter + _lod_stagger_offset) % stride == 0):
				_fishing_rig.update_frame(delta * float(stride), _humanoid.get_rod_tip_world_position())

	if _snapshots.is_empty():
		return
	# Stationary seated remote player with no incoming movement snapshots needs zero per-frame lerp!
	if station_id > 0 and _snapshots.size() == 1 and global_position.distance_squared_to(_snapshots[0]["pos"]) < 0.0004:
		return

	var render_time := (Time.get_ticks_msec() / 1000.0) - INTERPOLATION_DELAY_SEC
	while _snapshots.size() >= 2 and float(_snapshots[1]["time"]) <= render_time:
		_snapshots.pop_front()

	if _snapshots.size() >= 2 and float(_snapshots[0]["time"]) <= render_time:
		var s0: Dictionary = _snapshots[0]
		var s1: Dictionary = _snapshots[1]
		var span := maxf(0.001, float(s1["time"]) - float(s0["time"]))
		var alpha := clampf((render_time - float(s0["time"])) / span, 0.0, 1.0)
		var p0: Vector3 = s0["pos"]
		var p1: Vector3 = s1["pos"]
		global_position = p0.lerp(p1, alpha)
		if _humanoid != null:
			_humanoid.rotation.y = lerp_angle(float(s0["yaw"]), float(s1["yaw"]), alpha)
		elif _distant != null and _distant.visible:
			_heading = lerp_angle(float(s0["yaw"]), float(s1["yaw"]), alpha)
			_distant.rotation.y = _heading
		anim_state = String(s1["anim"])
	else:
		var latest: Dictionary = _snapshots[_snapshots.size() - 1]
		var target_pos: Vector3 = latest["pos"]
		global_position = global_position.lerp(target_pos, minf(1.0, delta * 15.0))
		if _humanoid != null:
			_humanoid.rotation.y = lerp_angle(_humanoid.rotation.y, float(latest["yaw"]), minf(1.0, delta * 15.0))
		elif _distant != null and _distant.visible:
			_heading = lerp_angle(_heading, float(latest["yaw"]), minf(1.0, delta * 15.0))
			_distant.rotation.y = _heading
		anim_state = String(latest["anim"])

	if not is_fighting_remote and not (_fishing_rig != null and _fishing_rig.has_bobber):
		_sync_locomotion_anim()


func _sync_locomotion_anim() -> void:
	if _humanoid == null:
		return
	if station_id > 0:
		_humanoid.play_blended("waiting_bite" if rod_equipped else "sitting_lapak", 0.22)
	elif anim_state == "walk":
		_humanoid.play_blended("walking", 0.18, 1.15)
	elif rod_equipped or anim_state == "equip_rod":
		_humanoid.play_blended("rod_holding", 0.22)
	else:
		_humanoid.play_blended("idle_standing", 0.22)


func _refresh_nameplate() -> void:
	if _name_label == null:
		return
	_name_label.position.y = 1.54 if station_id > 0 else 1.92
	var prefix := ("[%s] " % clan_tag) if not clan_tag.is_empty() else ""
	var vip_badge := " [VIP]" if vip_tier > 0 else ""
	var suffix := ""
	if not is_connected:
		suffix = " (Reconnecting...)"
	elif station_id > 0:
		suffix = " [Lapak #%d]" % station_id
	_name_label.text = prefix + display_name + vip_badge + suffix


func _build_remote_labels() -> void:
	var sb := StaticBody3D.new()
	sb.name = "RemoteAnglerColliderBody"
	sb.collision_layer = 1
	sb.collision_mask = 0
	_remote_collider = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.65
	_remote_collider.shape = cap
	_remote_collider.position = Vector3(0.0, 0.85, 0.0)
	sb.add_child(_remote_collider)
	add_child(sb)

	_lod_stagger_offset = absi(get_instance_id()) % 12

	_name_label = Label3D.new()
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.font_size = 20
	_name_label.outline_size = 7
	_name_label.modulate = Color(1.0, 1.0, 1.0)
	_name_label.position = Vector3(0.0, 1.92, 0.0)
	add_child(_name_label)

	_emote_label = Label3D.new()
	_emote_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_emote_label.font_size = 26
	_emote_label.outline_size = 8
	_emote_label.modulate = Color(1.0, 0.90, 0.30)
	_emote_label.position = Vector3(0.0, 2.22, 0.0)
	_emote_label.visible = false
	add_child(_emote_label)
