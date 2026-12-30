extends Node3D
class_name AnglerFishingRig3D
## Renders the authentic 3D Galatama Pelampung (bobber_galatama.glb), ballistic mid-air casting trajectory,
## touchdown splash trigger, live 3D aiming landing-zone ring preview, and 16-segment dynamic catenary fishing line.

const BobberScene := preload("res://assets/models/bobber_galatama.glb")

var has_bobber: bool = false
var is_remote_rig: bool = false
var rig_mode: String = "float" # "float" (Pelampung) | "glosor" (Dasaran Tanpa Pelampung)
var starlight_enabled: bool = false
var is_in_flight: bool = false
var is_biting: bool = false
var _retrieve_time := 0.0
var _retrieve_from: Vector3
var _fight_origin: Vector3
var is_fighting: bool = false
var line_tension: float = 0.1
var target_bobber_world: Vector3 = Vector3.ZERO
var current_bobber_world: Vector3 = Vector3.ZERO

var _flight_start: Vector3 = Vector3.ZERO
var _flight_end: Vector3 = Vector3.ZERO
var _flight_duration: float = 0.65
var _flight_elapsed: float = 0.0
var _flight_arc_height: float = 2.4

var _bobber_root: Node3D
var _bobber_glb: Node3D
var _bobber_starlight: MeshInstance3D
var _bobber_starlight_mat: StandardMaterial3D
var _bobber_starlight_omni: OmniLight3D
var _starlight_style: String = "starlight_green"
var _rod_tip_clip_root: Node3D
var _rod_tip_starlight: MeshInstance3D
var _ripple_mesh: MeshInstance3D
var _line_instance: MeshInstance3D
var _line_im: ImmediateMesh
var _line_mat: StandardMaterial3D

var _aim_marker_root: Node3D
var _aim_ring_mat: StandardMaterial3D
var _aim_arc_instance: MeshInstance3D
var _aim_arc_im: ImmediateMesh
var _dist_pill_lbl: Label3D
var badge_visible: bool = false
var badge_text: String = ""
var badge_world_anchor: Vector3 = Vector3.ZERO
var _feeding_nibble_timer: float = 0.0
var _twitch_pulse_timer: float = 0.0
var line_clip_active: bool = false
var _active_bite_style: String = "catfish_slide" # carp_lift | catfish_slide | bawal_snap | patin_steady
var _bite_elapsed: float = 0.0

var _wave_time: float = 0.0
var _underwater_shadow_root: Node3D
var _shadow_tail: MeshInstance3D
var _shadow_mat: StandardMaterial3D
var _shadow_orbit_angle: float = 0.0
var _shadow_radius: float = 1.65
var _tangle_warn_timer: float = 0.0
var _tangle_ring: MeshInstance3D
var _tangle_ring_mat: StandardMaterial3D


func _ready() -> void:
	top_level = true

	_bobber_root = Node3D.new()
	_bobber_root.visible = false
	add_child(_bobber_root)

	_bobber_glb = BobberScene.instantiate() as Node3D
	_bobber_glb.scale = Vector3(1.15, 1.15, 1.15)
	_bobber_root.add_child(_bobber_glb)

	# Authentic Night Galatama Phosphor-Green Starlight Stick ("Starlight Hijau Fosfor") on Bobber Tip & Rod Tip!
	_bobber_starlight_mat = StandardMaterial3D.new()
	_bobber_starlight_mat.albedo_color = Color(0.32, 1.0, 0.38)
	_bobber_starlight_mat.emission_enabled = true
	_bobber_starlight_mat.emission = Color(0.24, 1.0, 0.32)
	_bobber_starlight_mat.emission_energy_multiplier = 3.8
	var sl_cap := CapsuleMesh.new()
	sl_cap.radius = 0.014
	sl_cap.height = 0.075
	sl_cap.material = _bobber_starlight_mat
	_bobber_starlight = MeshInstance3D.new()
	_bobber_starlight.mesh = sl_cap
	_bobber_starlight.position = Vector3(0.0, 0.48, 0.0)
	_bobber_starlight.visible = false
	_bobber_root.add_child(_bobber_starlight)

	if not is_remote_rig:
		_bobber_starlight_omni = OmniLight3D.new()
		_bobber_starlight_omni.position = Vector3(0.0, 0.50, 0.0)
		_bobber_starlight_omni.light_color = Color(0.30, 1.0, 0.38)
		_bobber_starlight_omni.light_energy = 0.85
		_bobber_starlight_omni.omni_range = 2.4
		_bobber_starlight_omni.visible = false
		_bobber_root.add_child(_bobber_starlight_omni)

	# Rod-Tip Clip Assembly: Twin Metallic Glosor Bells ("Klonceng Ujung Joran") + Phosphor Starlight!
	_rod_tip_clip_root = Node3D.new()
	_rod_tip_clip_root.visible = false
	add_child(_rod_tip_clip_root)
	var bell_mat := StandardMaterial3D.new()
	bell_mat.albedo_color = Color(0.90, 0.82, 0.42)
	bell_mat.metallic = 0.88
	bell_mat.roughness = 0.20
	var bell_sph := SphereMesh.new()
	bell_sph.radius = 0.016
	bell_sph.height = 0.032
	bell_sph.material = bell_mat
	for bx in [-0.018, 0.018]:
		var bell_mi := MeshInstance3D.new()
		bell_mi.mesh = bell_sph
		bell_mi.position = Vector3(bx, 0.022, 0.0)
		_rod_tip_clip_root.add_child(bell_mi)
	var tip_sl_cap := CapsuleMesh.new()
	tip_sl_cap.radius = 0.011
	tip_sl_cap.height = 0.055
	tip_sl_cap.material = _bobber_starlight_mat
	_rod_tip_starlight = MeshInstance3D.new()
	_rod_tip_starlight.mesh = tip_sl_cap
	_rod_tip_starlight.position = Vector3(0.0, 0.036, 0.0)
	_rod_tip_clip_root.add_child(_rod_tip_starlight)

	_ripple_mesh = MeshInstance3D.new()
	var rring := TorusMesh.new()
	rring.inner_radius = 0.24
	rring.outer_radius = 0.30
	rring.rings = 16
	rring.ring_segments = 6
	var rip_mat := StandardMaterial3D.new()
	rip_mat.albedo_color = Color(0.84, 0.94, 0.88, 0.48)
	rip_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rip_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rring.material = rip_mat
	_ripple_mesh.mesh = rring
	_ripple_mesh.position = Vector3(0.0, 0.02, 0.0)
	_bobber_root.add_child(_ripple_mesh)

	# 16-segment dynamic catenary fishing line
	_line_instance = MeshInstance3D.new()
	_line_im = ImmediateMesh.new()
	_line_mat = StandardMaterial3D.new()
	_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_mat.albedo_color = Color(0.92, 0.96, 1.0, 0.92)
	_line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_line_instance.mesh = _line_im
	_line_instance.material_override = _line_mat
	add_child(_line_instance)

	if is_remote_rig:
		return
	# 3D Water Aiming Zone Preview Marker (Local Player Only)
	_aim_marker_root = Node3D.new()
	_aim_marker_root.visible = false
	add_child(_aim_marker_root)

	_aim_ring_mat = StandardMaterial3D.new()
	_aim_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_aim_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_aim_ring_mat.albedo_color = Color(0.18, 0.85, 0.98, 0.72)

	var aim_torus := TorusMesh.new()
	aim_torus.inner_radius = 0.56
	aim_torus.outer_radius = 0.70
	aim_torus.rings = 24
	aim_torus.ring_segments = 6
	aim_torus.material = _aim_ring_mat
	var aim_mi := MeshInstance3D.new()
	aim_mi.mesh = aim_torus
	_aim_marker_root.add_child(aim_mi)

	var inner_torus := TorusMesh.new()
	inner_torus.inner_radius = 0.18
	inner_torus.outer_radius = 0.26
	inner_torus.rings = 18
	inner_torus.ring_segments = 6
	inner_torus.material = _aim_ring_mat
	var inner_mi := MeshInstance3D.new()
	inner_mi.mesh = inner_torus
	_aim_marker_root.add_child(inner_mi)

	# 3D Floating Distance Badge ("14.8 m" / "± 16.5 m") hovering above target ring & active bobber!
	_dist_pill_lbl = Label3D.new()
	_dist_pill_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_dist_pill_lbl.font_size = 32
	_dist_pill_lbl.fixed_size = true
	_dist_pill_lbl.pixel_size = 0.0010
	_dist_pill_lbl.no_depth_test = true
	_dist_pill_lbl.outline_size = 9
	_dist_pill_lbl.modulate = Color(0.92, 0.98, 1.0)
	_dist_pill_lbl.visible = false
	add_child(_dist_pill_lbl)
	var backing := MeshInstance3D.new()
	var pill := QuadMesh.new()
	pill.size = Vector2(0.157,0.048)
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://shaders/distance_badge.gdshader")
	ink.render_priority = 1
	pill.material = ink
	backing.mesh = pill
	backing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dist_pill_lbl.render_priority = 2
	_dist_pill_lbl.add_child(backing)

	_aim_arc_instance = MeshInstance3D.new()
	_aim_arc_im = ImmediateMesh.new()
	_aim_arc_instance.mesh = _aim_arc_im
	var arc_material := StandardMaterial3D.new()
	arc_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	arc_material.albedo_color = Color("#c6f7ff")
	_aim_arc_instance.material_override = arc_material
	add_child(_aim_arc_instance)

	# Underwater Approaching Fish Silhouette (subtle dark shadow circling & lunging toward bobber before bite!)
	_underwater_shadow_root = Node3D.new()
	_underwater_shadow_root.name = "UnderwaterFishShadow"
	_underwater_shadow_root.visible = false
	add_child(_underwater_shadow_root)

	_shadow_mat = StandardMaterial3D.new()
	_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_mat.albedo_color = Color(0.03, 0.06, 0.05, 0.42)
	_shadow_mat.no_depth_test = false

	var body_mi := MeshInstance3D.new()
	var body_sph := SphereMesh.new()
	body_sph.radius = 0.14
	body_sph.height = 0.62
	body_sph.radial_segments = 10
	body_sph.rings = 6
	body_mi.mesh = body_sph
	body_mi.material_override = _shadow_mat
	body_mi.rotation_degrees.x = 90.0
	body_mi.scale = Vector3(0.95, 1.0, 0.36)
	_underwater_shadow_root.add_child(body_mi)

	_shadow_tail = MeshInstance3D.new()
	var tail_prism := PrismMesh.new()
	tail_prism.size = Vector3(0.24, 0.24, 0.05)
	_shadow_tail.mesh = tail_prism
	_shadow_tail.material_override = _shadow_mat
	_shadow_tail.rotation_degrees = Vector3(90.0, 0.0, 180.0)
	_shadow_tail.position = Vector3(0.0, 0.0, 0.34)
	_underwater_shadow_root.add_child(_shadow_tail)

	# Visual Neighbor-Line Tangle Warning Ring (flashes bright crimson-amber when fish crosses into adjacent peg lane!)
	_tangle_ring_mat = StandardMaterial3D.new()
	_tangle_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tangle_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_tangle_ring_mat.albedo_color = Color(1.0, 0.22, 0.12, 0.85)
	var t_torus := TorusMesh.new()
	t_torus.inner_radius = 0.48
	t_torus.outer_radius = 0.62
	t_torus.rings = 20
	t_torus.ring_segments = 6
	t_torus.material = _tangle_ring_mat
	_tangle_ring = MeshInstance3D.new()
	_tangle_ring.name = "NeighborTangleRing"
	_tangle_ring.mesh = t_torus
	_tangle_ring.visible = false
	add_child(_tangle_ring)


func show_aim_preview(rod_tip_world: Vector3, predicted_landing: Vector3, zone_name: String) -> void:
	_aim_marker_root.visible = true
	_aim_marker_root.position = Vector3(predicted_landing.x, 0.03, predicted_landing.z)

	match zone_name:
		"near_shore":
			_aim_ring_mat.albedo_color = Color(0.32, 0.96, 0.58, 0.82)
		"far_deep":
			_aim_ring_mat.albedo_color = Color(0.96, 0.88, 0.26, 0.85)
		_:
			_aim_ring_mat.albedo_color = Color(0.32, 0.92, 0.98, 0.82)

	var origin := RoomManager.get_station_world_position(RoomManager.local_station_id)
	var distance := Vector2(predicted_landing.x - origin.x, predicted_landing.z - origin.z).length()
	badge_text = "± %.1f m" % distance
	badge_world_anchor = Vector3(predicted_landing.x, 0.08, predicted_landing.z)
	badge_visible = not is_remote_rig
	_dist_pill_lbl.visible = false
	_draw_aim_arc(rod_tip_world)


func _draw_aim_arc(tip: Vector3) -> void:
	var landing := _aim_marker_root.position
	var height := clampf(tip.distance_to(landing) * 0.076, 0.48, 1.6)
	_aim_arc_im.clear_surfaces()
	_aim_arc_im.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in 24:
		for end in 2:
			var t := (i + end * 0.62) / 24.0
			var point := tip.lerp(landing, t)
			point.y += 4.0 * height * t * (1.0 - t)
			_aim_arc_im.surface_add_vertex(point)
	_aim_arc_im.surface_end()


func hide_aim_preview() -> void:
	if _aim_marker_root != null:
		_aim_marker_root.visible = false
	if _aim_arc_im != null:
		_aim_arc_im.clear_surfaces()
	if not has_bobber:
		badge_visible = false
	if _dist_pill_lbl != null:
		_dist_pill_lbl.visible = false


func trigger_feeding_nibble(cue: String, bite_style: String = "") -> void:
	if not bite_style.is_empty():
		_active_bite_style = bite_style
	_feeding_nibble_timer = 0.75
	_shadow_radius = 0.42 if cue != "fish_rejected_bait" else 1.85
	if cue in ["water_ripple", "subtle_nibble", "fish_rejected_bait"]:
		_notify_arena_splash(current_bobber_world, 0.42)


func trigger_tangle_warning(duration_sec: float = 2.8) -> void:
	_tangle_warn_timer = maxf(_tangle_warn_timer, duration_sec)


func set_rig_type(rt: String) -> void:
	rig_mode = "glosor" if rt == "glosor" else "float"
	_refresh_rig_accessories()


func set_starlight_active(enabled: bool) -> void:
	starlight_enabled = enabled
	_refresh_rig_accessories()


static var _bobber_hull_cache: Dictionary = {}

func set_starlight_style(style_id: String) -> void:
	_starlight_style = style_id if not style_id.is_empty() else "starlight_green"
	var col := Color(0.28, 1.0, 0.36)
	var body_top := Color(0.95, 0.24, 0.14)
	var body_bot := Color(0.96, 0.96, 0.94)
	match _starlight_style:
		"starlight_cyan":
			col = Color(0.16, 0.94, 1.0)
			body_top = Color(0.08, 0.66, 0.96)
			body_bot = Color(0.10, 0.16, 0.26)
		"starlight_gold":
			col = Color(1.0, 0.84, 0.20)
			body_top = Color(0.98, 0.76, 0.16)
			body_bot = Color(0.58, 0.08, 0.12)
	if _bobber_starlight_mat != null:
		_bobber_starlight_mat.albedo_color = col
		_bobber_starlight_mat.emission = col
	if _bobber_starlight_omni != null:
		_bobber_starlight_omni.light_color = col
	if _bobber_glb != null:
		var cached: Array = _bobber_hull_cache.get(_starlight_style, [])
		if cached.is_empty():
			var top_m := StandardMaterial3D.new()
			top_m.albedo_color = body_top
			top_m.roughness = 0.24
			top_m.metallic = 0.22
			var bot_m := StandardMaterial3D.new()
			bot_m.albedo_color = body_bot
			bot_m.roughness = 0.28
			bot_m.metallic = 0.18
			cached = [top_m, bot_m]
			_bobber_hull_cache[_starlight_style] = cached
		var top_mat: StandardMaterial3D = cached[0]
		var bot_mat: StandardMaterial3D = cached[1]
		for child in _bobber_glb.find_children("*", "MeshInstance3D", true, false):
			var mi := child as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			for s in range(mi.mesh.get_surface_count()):
				mi.set_surface_override_material(s, top_mat if (s % 2 == 0) else bot_mat)


func set_line_style(line_id: String) -> void:
	if _line_mat == null:
		return
	var low := line_id.to_lower()
	if "pe" in low or "braid" in low:
		_line_mat.albedo_color = Color(0.28, 0.94, 0.78, 0.94) # Braided PE Teal-Emerald
	elif "fluoro" in low or "carbon" in low:
		_line_mat.albedo_color = Color(0.84, 0.94, 1.0, 0.80) # Crystal Fluorocarbon
	elif "neklin" in low or "steel" in low or "bawal" in low:
		_line_mat.albedo_color = Color(0.68, 0.74, 0.82, 0.96) # Metallic Steel Anti-Bawal
	else:
		_line_mat.albedo_color = Color(0.92, 0.96, 1.0, 0.90) # Classic Monofilament


func _refresh_rig_accessories() -> void:
	var is_glosor := (rig_mode == "glosor")
	if _bobber_root != null:
		_bobber_root.visible = has_bobber and not is_glosor
	if _bobber_glb != null:
		_bobber_glb.visible = not is_glosor
	if _bobber_starlight != null:
		_bobber_starlight.visible = starlight_enabled and not is_glosor and has_bobber
	if _bobber_starlight_omni != null:
		_bobber_starlight_omni.visible = not is_remote_rig and starlight_enabled and not is_glosor and has_bobber
	if _rod_tip_clip_root != null:
		_rod_tip_clip_root.visible = (has_bobber or is_glosor) and (is_glosor or starlight_enabled)
		if _rod_tip_starlight != null:
			_rod_tip_starlight.visible = starlight_enabled or is_glosor


func launch_ballistic_cast(start_rod_tip: Vector3, bobber_pos: Vector3, flight_ms: int = 650) -> void:
	hide_aim_preview()
	_retrieve_time = 0.0
	has_bobber = true
	is_biting = false
	is_fighting = false
	line_tension = 0.16 if rig_mode == "glosor" else 0.06
	target_bobber_world = Vector3(bobber_pos.x, 0.0, bobber_pos.z)
	_fight_origin = target_bobber_world
	_refresh_rig_accessories()

	if flight_ms <= 60:
		is_in_flight = false
		current_bobber_world = target_bobber_world
		_bobber_root.position = current_bobber_world
		_bobber_root.rotation = Vector3.ZERO
		_bobber_root.visible = true
		_ripple_mesh.visible = true
		return

	is_in_flight = true
	_flight_start = start_rod_tip
	_flight_end = target_bobber_world
	_flight_duration = clampf(float(flight_ms) / 1000.0, 0.35, 1.25)
	# The line leaves the tip after the wrist starts accelerating.
	_flight_elapsed = -0.14
	_flight_duration = maxf(0.21, _flight_duration - 0.14)
	var dist := _flight_start.distance_to(_flight_end)
	AudioManager.play_cast(clampf(dist / 22.0, 0.2, 1.0), is_remote_rig)
	_flight_arc_height = clampf(dist * 0.22, 1.3, 4.8)
	current_bobber_world = _flight_start
	_bobber_root.position = current_bobber_world
	_bobber_root.visible = true
	_ripple_mesh.visible = false


func show_cast(bobber_pos: Vector3) -> void:
	launch_ballistic_cast(bobber_pos + Vector3(0, 1.5, 0), bobber_pos, 0)


func set_distance_badge(dist_m: float, visible_flag: bool, prefix: String = "") -> void:
	badge_visible = visible_flag and not is_remote_rig
	if badge_visible:
		badge_text = "%s%.1f m" % [prefix, dist_m]
		badge_world_anchor = Vector3(target_bobber_world.x, 0.08, target_bobber_world.z)
	if _dist_pill_lbl != null:
		_dist_pill_lbl.visible = false


func set_line_clip_active(clipped: bool) -> void:
	line_clip_active = clipped
	if _aim_ring_mat != null:
		var col := Color(1.0, 0.84, 0.22, 0.92) if clipped else Color(0.28, 0.96, 0.68, 0.82)
		_aim_ring_mat.albedo_color = col
		_aim_ring_mat.emission = col


func trigger_twitch_pulse() -> void:
	if not has_bobber or is_in_flight or is_fighting:
		return
	_twitch_pulse_timer = 0.42
	_feeding_nibble_timer = maxf(_feeding_nibble_timer, 0.45)
	_notify_arena_splash(current_bobber_world, 0.48)


func set_bite_active(bite_style: String = "") -> void:
	if not bite_style.is_empty():
		_active_bite_style = bite_style
	is_in_flight = false
	is_biting = true
	_bite_elapsed = 0.0
	_ripple_mesh.visible = true
	_notify_arena_splash(current_bobber_world, 1.05 if _active_bite_style == "bawal_snap" else 0.85)


func update_fight_visual(angler_pos: Vector3, distance_m: float, tension: float) -> void:
	has_bobber = true
	is_in_flight = false
	is_biting = false
	is_fighting = true
	_ripple_mesh.visible = true
	line_tension = clampf(tension, 0.05, 1.0)

	var dir_vec := _fight_origin - angler_pos
	dir_vec.y = 0.0
	if dir_vec.length_squared() < 0.01:
		dir_vec = Vector3(0.0, 0.0, 1.0 if angler_pos.z < 0.0 else -1.0)
	else:
		dir_vec = dir_vec.normalized()
	var lateral_sway: float = sin(_wave_time * 3.6) * minf(2.2, distance_m * 0.18)
	var perp := Vector3(-dir_vec.z, 0.0, dir_vec.x)
	var next_pt := angler_pos + dir_vec * distance_m + perp * lateral_sway
	next_pt.x = clampf(next_pt.x, -27.2, 27.2)
	next_pt.z = clampf(next_pt.z, -11.2, 11.2)
	next_pt.y = 0.0
	target_bobber_world = next_pt
	set_distance_badge(distance_m, true)
	_bobber_root.visible = true


func retrieve_line() -> void:
	if not has_bobber:
		return
	_retrieve_from = current_bobber_world
	_retrieve_time = 1.05
	badge_visible = false
	if _dist_pill_lbl != null:
		_dist_pill_lbl.hide()
	is_biting = false
	is_fighting = false
	is_in_flight = false


func clear_cast() -> void:
	_retrieve_time = 0.0
	has_bobber = false
	is_in_flight = false
	is_biting = false
	is_fighting = false
	hide_aim_preview()
	badge_visible = false
	if _bobber_root != null:
		_bobber_root.visible = false
	if _rod_tip_clip_root != null:
		_rod_tip_clip_root.visible = false
	if _dist_pill_lbl != null:
		_dist_pill_lbl.visible = false
	if _line_im != null:
		_line_im.clear_surfaces()
	if _underwater_shadow_root != null:
		_underwater_shadow_root.visible = false
	if _tangle_ring != null:
		_tangle_ring.visible = false
	_tangle_warn_timer = 0.0
	_shadow_radius = 1.65


func _notify_arena_splash(pos: Vector3, strength: float) -> void:
	if RoomManager._arena_node != null and RoomManager._arena_node.has_method("register_water_splash"):
		RoomManager._arena_node.register_water_splash(pos, strength)


func update_frame(delta: float, rod_tip_world: Vector3) -> void:
	if _aim_marker_root != null and _aim_marker_root.visible and _retrieve_time <= 0:
		_draw_aim_arc(rod_tip_world)
	if _rod_tip_clip_root != null and _rod_tip_clip_root.visible:
		var bell_jiggle := Vector3.ZERO
		if is_biting or _feeding_nibble_timer > 0.0:
			bell_jiggle = Vector3(sin(_wave_time * 38.0) * 0.012, cos(_wave_time * 42.0) * 0.012, 0.0)
		_rod_tip_clip_root.global_position = rod_tip_world + bell_jiggle
	if not has_bobber:
		return
	_wave_time += delta

	if _retrieve_time > 0.0:
		_retrieve_time = maxf(0.0, _retrieve_time - delta)
		var progress := 1.0 - _retrieve_time / 1.05
		var lift := smoothstep(0.64, 1.0, progress)
		current_bobber_world = _retrieve_from.lerp(rod_tip_world, progress)
		current_bobber_world.y = maxf(0.0, rod_tip_world.y - 0.4) * lift
		_bobber_root.position = current_bobber_world
		_ripple_mesh.visible = lift < 0.05
		if _retrieve_time == 0.0:
			clear_cast()
			return
	elif is_in_flight:
		_flight_elapsed += delta
		if _flight_elapsed < 0.0:
			_flight_start = rod_tip_world
		var u: float = clampf(_flight_elapsed / _flight_duration, 0.0, 1.0)
		var pos := _flight_start.lerp(_flight_end, u)
		pos.y += 4.0 * _flight_arc_height * u * (1.0 - u)
		current_bobber_world = pos
		_bobber_root.position = pos
		_bobber_root.rotation_degrees.x = lerpf(55.0, 0.0, u)

		if u >= 1.0:
			is_in_flight = false
			_bobber_root.rotation = Vector3.ZERO
			_ripple_mesh.visible = true
			var dist := _flight_start.distance_to(_flight_end)
			_notify_arena_splash(_flight_end, clampf(dist / 16.0, 0.55, 1.35))
			AudioManager.play_bobber_splash(dist, is_remote_rig)
	else:
		current_bobber_world = current_bobber_world.lerp(target_bobber_world, minf(1.0, delta * 9.0))
		var bob_y: float = -0.02 + sin(_wave_time * 3.1) * 0.022
		var tilt_z: float = sin(_wave_time * 2.4) * 4.5
		var rip_scale: float = 0.85 + sin(_wave_time * 2.5) * 0.16
		if _twitch_pulse_timer > 0.0:
			_twitch_pulse_timer = maxf(0.0, _twitch_pulse_timer - delta)
			var tp := sin((_twitch_pulse_timer / 0.42) * PI)
			bob_y -= tp * 0.065
			tilt_z += tp * 14.0
			rip_scale += tp * 0.55

		if is_biting:
			_bite_elapsed += delta
			match _active_bite_style:
				"carp_lift":
					# Ikan Mas: pelampung naik pelan (ngangkat) di 0.45s pertama lalu masuk halus!
					if _bite_elapsed < 0.45:
						bob_y = lerpf(-0.02, 0.075, _bite_elapsed / 0.45)
						tilt_z = lerpf(4.0, 26.0, _bite_elapsed / 0.45)
					else:
						bob_y = -0.14 + sin(_wave_time * 13.0) * 0.045
						tilt_z = 16.0 + sin(_wave_time * 14.0) * 10.0
					rip_scale = 1.35 + absf(sin(_wave_time * 11.0)) * 0.55
				"bawal_snap":
					# Bawal Merah: sambaran kilat langsung tenggelam mendadak!
					bob_y = -0.25 + sin(_wave_time * 28.0) * 0.06
					tilt_z = sin(_wave_time * 30.0) * 28.0
					rip_scale = 1.75 + absf(sin(_wave_time * 20.0)) * 0.95
				"patin_steady":
					# Patin Jambal: tarikan stabil memanjang ke samping!
					bob_y = -0.16
					tilt_z = 36.0
					current_bobber_world.x += sin(_wave_time * 3.0) * 0.015
					rip_scale = 1.45 + absf(sin(_wave_time * 9.0)) * 0.65
				_:
					# Lele Galatama (catfish_slide): kedut-kedut lalu meluncur miring!
					bob_y = -0.18 + sin(_wave_time * 19.0) * 0.085
					tilt_z = 24.0 + sin(_wave_time * 22.0) * 16.0
					rip_scale = 1.48 + absf(sin(_wave_time * 14.0)) * 0.85
		elif _feeding_nibble_timer > 0.0:
			_feeding_nibble_timer = maxf(0.0, _feeding_nibble_timer - delta)
			if _active_bite_style == "carp_lift":
				bob_y = 0.025 + sin(_wave_time * 10.0) * 0.025
				tilt_z = 12.0 + sin(_wave_time * 9.0) * 6.0
			else:
				bob_y = -0.05 + sin(_wave_time * 15.0) * 0.038
			tilt_z = sin(_wave_time * 16.0) * 9.5
			rip_scale = 1.18 + absf(sin(_wave_time * 11.0)) * 0.35
		elif is_fighting:
			bob_y = -0.08 + sin(_wave_time * 13.0) * 0.06
			tilt_z = 24.0 + sin(_wave_time * 11.0) * 10.0
			rip_scale = 1.30 + absf(sin(_wave_time * 10.0)) * 0.65
			if fmod(_wave_time, 0.65) < delta * 1.2:
				_notify_arena_splash(current_bobber_world, 0.55)
				if line_tension > 0.62:
					AudioManager.play_fish_thrash(is_remote_rig)

		var is_glosor := (rig_mode == "glosor")
		_bobber_root.position = Vector3(current_bobber_world.x, -0.06 if is_glosor else bob_y, current_bobber_world.z)
		_bobber_root.rotation_degrees = Vector3(0.0, 0.0, tilt_z)
		_ripple_mesh.visible = (not is_glosor) or is_biting or is_fighting or (_feeding_nibble_timer > 0.0)
		_ripple_mesh.scale = Vector3(rip_scale, 1.0, rip_scale)

		# Update underwater approaching fish silhouette (circles closer on nibbles, lunges in on bite!)
		if _underwater_shadow_root != null:
			var show_shadow := (not is_fighting) and (not is_in_flight) and _retrieve_time <= 0.0
			_underwater_shadow_root.visible = show_shadow
			if show_shadow:
				var tgt_r := 0.14 if is_biting else (0.48 if _feeding_nibble_timer > 0.0 else 1.25)
				_shadow_radius = lerpf(_shadow_radius, tgt_r, minf(1.0, delta * 2.8))
				var orbit_spd := 4.8 if is_biting else (2.4 if _feeding_nibble_timer > 0.0 else 0.95)
				_shadow_orbit_angle += delta * orbit_spd
				var sx := current_bobber_world.x + cos(_shadow_orbit_angle) * _shadow_radius
				var sz := current_bobber_world.z + sin(_shadow_orbit_angle) * _shadow_radius
				_underwater_shadow_root.position = Vector3(sx, -0.09 if is_biting else -0.15, sz)
				_underwater_shadow_root.rotation.y = -_shadow_orbit_angle + (PI * 0.5 if not is_biting else 0.0)
				if _shadow_tail != null:
					_shadow_tail.rotation_degrees.y = sin(_wave_time * (18.0 if is_biting else 8.0)) * 22.0
				if _shadow_mat != null:
					_shadow_mat.albedo_color.a = 0.56 if is_biting else (0.44 if _feeding_nibble_timer > 0.0 else 0.28)

		# Update visual neighbor-line tangle warning ring
		if _tangle_ring != null:
			if _tangle_warn_timer > 0.0 and is_fighting:
				_tangle_warn_timer = maxf(0.0, _tangle_warn_timer - delta)
				_tangle_ring.visible = true
				_tangle_ring.position = Vector3(current_bobber_world.x, 0.05, current_bobber_world.z)
				var pulse := 1.0 + sin(_wave_time * 16.0) * 0.24
				_tangle_ring.scale = Vector3(pulse, 1.0, pulse)
				if _tangle_ring_mat != null:
					_tangle_ring_mat.albedo_color.a = 0.55 + absf(sin(_wave_time * 12.0)) * 0.40
			else:
				_tangle_ring.visible = false

	# Color & transparency for realistic monofilament/PE fishing line with reflective glint & dynamic tension vibration!
	_line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_line_mat.roughness = 0.14
	_line_mat.metallic = 0.25
	_line_mat.emission_enabled = is_fighting or starlight_enabled
	if is_fighting:
		if _tangle_warn_timer > 0.0 and int(_wave_time * 12.0) % 2 == 0:
			_line_mat.albedo_color = Color(1.0, 0.14, 0.08, 0.96)
			_line_mat.emission = Color(1.0, 0.16, 0.08)
			_line_mat.emission_energy_multiplier = 2.0
		elif line_tension > 0.80:
			_line_mat.albedo_color = Color(1.0, 0.30, 0.20, 0.86)
			_line_mat.emission = Color(1.0, 0.28, 0.16)
			_line_mat.emission_energy_multiplier = 1.35
		elif line_tension > 0.55:
			_line_mat.albedo_color = Color(1.0, 0.84, 0.36, 0.78)
			_line_mat.emission = Color(0.95, 0.76, 0.24)
			_line_mat.emission_energy_multiplier = 0.80
		else:
			_line_mat.albedo_color = Color(0.76, 0.96, 0.90, 0.68)
			_line_mat.emission = Color(0.42, 0.82, 0.76)
			_line_mat.emission_energy_multiplier = 0.45
	elif starlight_enabled:
		_line_mat.albedo_color = Color(0.74, 0.98, 0.84, 0.72)
		_line_mat.emission = Color(0.32, 0.88, 0.56)
		_line_mat.emission_energy_multiplier = 0.72
	else:
		_line_mat.albedo_color = Color(0.88, 0.95, 1.0, 0.56)
		_line_mat.emission = Color(0.0, 0.0, 0.0)

	# Render 16-segment dynamic catenary line with high-tension transverse harmonic vibration!
	_line_im.clear_surfaces()
	_line_im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	var line_anchor := (_bobber_root.position + Vector3(0.0, 0.04, 0.0)) if rig_mode == "glosor" else (_bobber_root.position + Vector3(0.0, 0.10, 0.0))
	var base_sag: float = 0.045 if rig_mode == "glosor" else 0.52
	var sag: float = 0.22 if is_in_flight else (base_sag * (1.0 - clampf(line_tension, 0.0, 0.96)))
	var vib_amp: float = (line_tension - 0.58) * 0.028 if (is_fighting and line_tension > 0.58) else 0.0
	for si in range(17):
		var u: float = float(si) / 16.0
		var pt := rod_tip_world.lerp(line_anchor, u)
		pt.y -= 4.0 * sag * u * (1.0 - u)
		if vib_amp > 0.0005:
			var env := sin(u * PI)
			pt.x += sin(_wave_time * 52.0 + u * 9.0) * vib_amp * env
			pt.y += cos(_wave_time * 47.0 + u * 7.0) * vib_amp * 0.5 * env
		_line_im.surface_add_vertex(pt)
	_line_im.surface_end()
