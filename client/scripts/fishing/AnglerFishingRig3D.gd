extends Node3D
class_name AnglerFishingRig3D
## Renders the authentic 3D Galatama Pelampung (bobber_galatama.glb), ballistic mid-air casting trajectory,
## touchdown splash trigger, live 3D aiming landing-zone ring preview, and 16-segment dynamic catenary fishing line.

const BobberScene := preload("res://assets/models/bobber_galatama.glb")

var has_bobber: bool = false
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
var _ripple_mesh: MeshInstance3D
var _line_instance: MeshInstance3D
var _line_im: ImmediateMesh
var _line_mat: StandardMaterial3D

var _aim_marker_root: Node3D
var _aim_ring_mat: StandardMaterial3D
var _aim_arc_instance: MeshInstance3D
var _aim_arc_im: ImmediateMesh
var _dist_pill_lbl: Label3D
var _feeding_nibble_timer: float = 0.0

var _wave_time: float = 0.0


func _ready() -> void:
	top_level = true

	_bobber_root = Node3D.new()
	_bobber_root.visible = false
	add_child(_bobber_root)

	var bobber_glb := BobberScene.instantiate() as Node3D
	bobber_glb.scale = Vector3(1.15, 1.15, 1.15)
	_bobber_root.add_child(bobber_glb)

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

	_aim_arc_instance = MeshInstance3D.new()
	_aim_arc_im = ImmediateMesh.new()
	_aim_arc_instance.mesh = _aim_arc_im
	var arc_material := StandardMaterial3D.new()
	arc_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	arc_material.albedo_color = Color("#c6f7ff")
	_aim_arc_instance.material_override = arc_material
	add_child(_aim_arc_instance)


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
	_dist_pill_lbl.text = "± %.1f m" % distance
	_dist_pill_lbl.position = predicted_landing + Vector3(distance * (-0.105 if RoomManager.local_station_id <= 25 else 0.105), 0.86, 0)
	_dist_pill_lbl.visible = true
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
	if _dist_pill_lbl != null and not has_bobber:
		_dist_pill_lbl.visible = false


func trigger_feeding_nibble(cue: String) -> void:
	_feeding_nibble_timer = 0.75
	if cue in ["water_ripple", "subtle_nibble", "fish_rejected_bait"]:
		_notify_arena_splash(current_bobber_world, 0.42)


func launch_ballistic_cast(start_rod_tip: Vector3, bobber_pos: Vector3, flight_ms: int = 650) -> void:
	hide_aim_preview()
	_retrieve_time = 0.0
	has_bobber = true
	is_biting = false
	is_fighting = false
	line_tension = 0.06
	target_bobber_world = Vector3(bobber_pos.x, 0.0, bobber_pos.z)
	_fight_origin = target_bobber_world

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
	_flight_arc_height = clampf(dist * 0.22, 1.3, 4.8)
	current_bobber_world = _flight_start
	_bobber_root.position = current_bobber_world
	_bobber_root.visible = true
	_ripple_mesh.visible = false


func show_cast(bobber_pos: Vector3) -> void:
	launch_ballistic_cast(bobber_pos + Vector3(0, 1.5, 0), bobber_pos, 0)


func set_distance_badge(dist_m: float, visible_flag: bool, prefix: String = "") -> void:
	if _dist_pill_lbl == null:
		return
	_dist_pill_lbl.visible = visible_flag
	if visible_flag:
		_dist_pill_lbl.text = "%s%.1f m" % [prefix, dist_m]
		_dist_pill_lbl.position = Vector3(target_bobber_world.x, 0.62, target_bobber_world.z)


func set_bite_active() -> void:
	is_in_flight = false
	is_biting = true
	_ripple_mesh.visible = true
	_notify_arena_splash(current_bobber_world, 0.85)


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
	if _bobber_root != null:
		_bobber_root.visible = false
	if _dist_pill_lbl != null:
		_dist_pill_lbl.visible = false
	if _line_im != null:
		_line_im.clear_surfaces()


func _notify_arena_splash(pos: Vector3, strength: float) -> void:
	if RoomManager._arena_node != null and RoomManager._arena_node.has_method("register_water_splash"):
		RoomManager._arena_node.register_water_splash(pos, strength)


func update_frame(delta: float, rod_tip_world: Vector3) -> void:
	if _aim_marker_root.visible and _retrieve_time <= 0:
		_draw_aim_arc(rod_tip_world)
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
	else:
		current_bobber_world = current_bobber_world.lerp(target_bobber_world, minf(1.0, delta * 9.0))
		var bob_y: float = -0.02 + sin(_wave_time * 3.1) * 0.022
		var tilt_z: float = sin(_wave_time * 2.4) * 4.5
		var rip_scale: float = 0.85 + sin(_wave_time * 2.5) * 0.16

		if is_biting:
			bob_y = -0.16 + sin(_wave_time * 19.0) * 0.095
			tilt_z = sin(_wave_time * 22.0) * 18.0
			rip_scale = 1.45 + absf(sin(_wave_time * 14.0)) * 0.85
		elif _feeding_nibble_timer > 0.0:
			_feeding_nibble_timer = maxf(0.0, _feeding_nibble_timer - delta)
			bob_y = -0.05 + sin(_wave_time * 15.0) * 0.038
			tilt_z = sin(_wave_time * 16.0) * 9.5
			rip_scale = 1.18 + absf(sin(_wave_time * 11.0)) * 0.35
		elif is_fighting:
			bob_y = -0.08 + sin(_wave_time * 13.0) * 0.06
			tilt_z = 24.0 + sin(_wave_time * 11.0) * 10.0
			rip_scale = 1.30 + absf(sin(_wave_time * 10.0)) * 0.65
			if fmod(_wave_time, 0.65) < delta * 1.2:
				_notify_arena_splash(current_bobber_world, 0.55)

		_bobber_root.position = Vector3(current_bobber_world.x, bob_y, current_bobber_world.z)
		_bobber_root.rotation_degrees = Vector3(0.0, 0.0, tilt_z)
		_ripple_mesh.scale = Vector3(rip_scale, 1.0, rip_scale)

	# Color fishing line by tension
	if is_fighting:
		if line_tension > 0.80:
			_line_mat.albedo_color = Color(1.0, 0.24, 0.18, 0.96)
		elif line_tension > 0.55:
			_line_mat.albedo_color = Color(1.0, 0.80, 0.24, 0.95)
		else:
			_line_mat.albedo_color = Color(0.75, 0.98, 0.86, 0.94)
	else:
		_line_mat.albedo_color = Color(0.90, 0.95, 1.0, 0.88)

	# Render 16-segment dynamic catenary line from exact bent RodTip to Bobber eyelet
	_line_im.clear_surfaces()
	_line_im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	var line_anchor := _bobber_root.position + Vector3(0.0, 0.10, 0.0)
	var sag: float = 0.22 if is_in_flight else (0.52 * (1.0 - clampf(line_tension, 0.0, 0.96)))
	var segments: int = 16
	for i in range(segments + 1):
		var t: float = float(i) / float(segments)
		var pt := rod_tip_world.lerp(line_anchor, t)
		pt.y -= sin(t * PI) * sag
		_line_im.surface_add_vertex(pt)
	_line_im.surface_end()
