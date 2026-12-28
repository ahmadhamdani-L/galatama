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


func _ready() -> void:
	_build_remote_humanoid()
	_fishing_rig = AnglerFishingRigScript.new()
	_fishing_rig.is_remote_rig = true
	add_child(_fishing_rig)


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

	var app: Dictionary = snap.get("appearance", {})
	var eq: Dictionary = snap.get("equipment", {})
	var skin := String(app.get("character_skin", "angler_jacket_blue"))
	var hat := String(app.get("hat_cosmetic", "cap_galatama"))
	var starlight_id := String(app.get("starlight_cosmetic", "starlight_green"))
	var rod_id := String(eq.get("rod_id", "rod_bamboo_starter"))
	if _humanoid != null:
		var variant_seed: String = player_id + "_" + display_name + "_" + str(station_id)
		_humanoid.apply_appearance(skin, hat, true, variant_seed)
		_humanoid.apply_rod_tier_visual(rod_id)
		_humanoid.set_rod_visible(rod_equipped)
	if _fishing_rig != null and _fishing_rig.has_method("set_starlight_style"):
		_fishing_rig.set_starlight_style(starlight_id)

	var pos := Vector3(
		float(snap.get("x", 0.0)),
		float(snap.get("y", 0.0)),
		float(snap.get("z", 0.0))
	)
	var yaw := float(snap.get("yaw", 0.0))

	global_position = pos
	if _humanoid != null:
		_humanoid.rotation.y = yaw
		_humanoid.set_stance(station_id > 0 and bool(snap.get("standing_cast", false)))

	if bool(snap.get("has_bobber", false)) and _fishing_rig != null and _humanoid != null:
		rod_equipped = true
		_humanoid.set_rod_visible(true)
		_fishing_rig.rig_mode = String(snap.get("rig_type", "float"))
		_fishing_rig.show_cast(Vector3(float(snap.get("bobber_x", 0.0)), 0.0, float(snap.get("bobber_z", 0.0))))
		is_fighting_remote = (String(snap.get("fishing_state", "")) == "fighting")
		if is_fighting_remote:
			_humanoid.play_blended("fish_fight", 0.2)
		else:
			_humanoid.play_blended("waiting_bite", 0.2)
	elif _humanoid != null:
		_sync_locomotion_anim()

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
	_humanoid.set_stance(standing)
	rod_equipped = true
	is_fighting_remote = false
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
	if station_id == 0:
		_humanoid.set_stance(false)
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
	if _humanoid != null:
		_humanoid.rotation.y = yaw
		_sync_locomotion_anim()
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
	if (_lod_frame_counter == _lod_stagger_offset) and _humanoid != null:
		var ref_pos := Vector3.ZERO
		if RoomManager != null and RoomManager._local_player != null:
			ref_pos = RoomManager._local_player.global_position
		var dist_sq := global_position.distance_squared_to(ref_pos)
		var near_sq := 49.0 if is_low else (121.0 if GraphicsSettingsManager.current_preset == GraphicsSettingsManager.Preset.MEDIUM else 256.0)
		var mid_sq := 196.0 if is_low else (484.0 if GraphicsSettingsManager.current_preset == GraphicsSettingsManager.Preset.MEDIUM else 1024.0)
		var next_tier := 0 if dist_sq < near_sq else (1 if dist_sq < mid_sq else 2)
		_current_lod_tier = next_tier
		if _humanoid.has_method("set_lod_tier"):
			_humanoid.set_lod_tier(next_tier, is_low)
		if _name_label != null:
			_name_label.visible = (dist_sq <= mid_sq)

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
		anim_state = String(s1["anim"])
	else:
		var latest: Dictionary = _snapshots[_snapshots.size() - 1]
		var target_pos: Vector3 = latest["pos"]
		global_position = global_position.lerp(target_pos, minf(1.0, delta * 15.0))
		if _humanoid != null:
			_humanoid.rotation.y = lerp_angle(_humanoid.rotation.y, float(latest["yaw"]), minf(1.0, delta * 15.0))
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


func _build_remote_humanoid() -> void:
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
	_humanoid = HumanoidVisualScript.new()
	_humanoid.is_remote_actor = true
	add_child(_humanoid)
	_humanoid.apply_appearance("angler_jacket_blue", "cap_galatama", true)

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
