extends Node3D
class_name BaitPrepStage3D
## Dedicated 3D Close-Up Bait Mixing & Hook Attachment Stage (Scene A & Section 7).
## Renders the wooden Galatama tackle table, stoneware mixing bowl, dynamically morphing 3D bait dough/grain materials
## (Soft Dough, Firm Dough, Pellet Texture, Grain Texture, Sticky Bait, Crumbly Bait), Essen bottle,
## and 7-step close-up articulated hands pressing bait onto a metallic barbless hook with appropriate hook-tip exposure.

const BaitPrepScene := preload("res://assets/models/bait_prep_station.glb")

signal hook_attach_animation_finished()

var _stage_model: Node3D
var _prep_camera: Camera3D
var _key_light: OmniLight3D

var _dough_mesh: MeshInstance3D
var _grains_mesh: MeshInstance3D
var _hook_mesh: MeshInstance3D
var _hook_bait_mesh: MeshInstance3D
var _hand_left: Node3D
var _hand_right: Node3D
var _hand_skel_left: Skeleton3D
var _hand_skel_right: Skeleton3D
var _dough_mat: StandardMaterial3D
var _grain_mat: StandardMaterial3D

var _hand_left_rest: Vector3 = Vector3.ZERO
var _hand_right_rest: Vector3 = Vector3.ZERO
var _hook_rest: Vector3 = Vector3.ZERO
var _hook_bait_rest: Vector3 = Vector3.ZERO

var _is_active: bool = false
var _cam_target_pos: Vector3 = Vector3(0.0, 0.34, 0.40)
var _cam_target_look: Vector3 = Vector3(0.0, 0.05, 0.0)
var _mix_anim_t: float = 0.0
var _attach_anim_t: float = 0.0
var _attach_active: bool = false
var _current_hook_exposure: float = 0.68
var _drop_particles: CPUParticles3D
var _drop_mat: StandardMaterial3D


func _ready() -> void:
	# Place stage slightly offset along local lapak side so real pond sky & trees appear naturally in the background!
	position = Vector3(0.0, 1.05, -12.6)
	visible = false

	_stage_model = BaitPrepScene.instantiate() as Node3D
	add_child(_stage_model)
	_build_tableware()

	_dough_mesh = _find_mesh("BaitDoughMesh")
	_grains_mesh = _find_mesh("BaitGrainsMesh")
	_hook_mesh = _find_mesh("CloseUpHookMesh")
	_hook_bait_mesh = _find_mesh("CloseUpHookBaitMesh")
	_hand_left = _stage_model.find_child("PrepHandLeft", true, false) as Node3D
	_hand_right = _stage_model.find_child("PrepHandRight", true, false) as Node3D
	var rig_l := _stage_model.find_child("PrepHandLeftRig", true, false)
	var rig_r := _stage_model.find_child("PrepHandRightRig", true, false)
	if rig_l != null:
		_hand_skel_left = rig_l.get_node_or_null("Skeleton3D") as Skeleton3D
	if rig_r != null:
		_hand_skel_right = rig_r.get_node_or_null("Skeleton3D") as Skeleton3D

	_dough_mat = StandardMaterial3D.new()
	_dough_mat.albedo_color = Color(0.76, 0.56, 0.26)
	_dough_mat.roughness = 0.65
	var crumbs := NoiseTexture2D.new()
	crumbs.width = 256
	crumbs.height = 256
	crumbs.seamless = true
	var noise := FastNoiseLite.new()
	noise.frequency = 0.27
	crumbs.noise = noise
	_dough_mat.uv1_triplanar = true
	_dough_mat.uv1_scale = Vector3.ONE * 5.0
	_dough_mat.albedo_texture = crumbs
	_dough_mat.normal_enabled = true
	var bump := crumbs.duplicate() as NoiseTexture2D
	bump.as_normal_map = true
	bump.bump_strength = 1.4
	_dough_mat.normal_texture = bump
	if _dough_mesh != null:
		_dough_mesh.material_override = _dough_mat
	if _hook_bait_mesh != null:
		_hook_bait_mesh.material_override = _dough_mat
		_hook_bait_rest = _hook_bait_mesh.position

	_grain_mat = StandardMaterial3D.new()
	_grain_mat.albedo_color = Color(0.88, 0.70, 0.22)
	_grain_mat.roughness = 0.52
	if _grains_mesh != null:
		_grains_mesh.material_override = _grain_mat

	if _hook_mesh != null:
		_hook_rest = _hook_mesh.position
	for h_node in [_hand_left, _hand_right]:
		if h_node is MeshInstance3D:
			var hmi := h_node as MeshInstance3D
			if hmi.mesh != null:
				for si in range(hmi.mesh.get_surface_count()):
					var bmat := hmi.mesh.surface_get_material(si)
					if bmat != null and bmat.resource_name.begins_with("Mat_AnglerHandSkin"):
						var skin_sh := ShaderMaterial.new()
						skin_sh.shader = preload("res://shaders/angler_surface.gdshader")
						skin_sh.set_shader_parameter("pigment", Color(0.50, 0.26, 0.15))
						skin_sh.set_shader_parameter("surface_kind", 0)
						hmi.set_surface_override_material(si, skin_sh)
					elif bmat != null and bmat.resource_name.begins_with("Mat_SleeveCuff"):
						var cuff_sh := ShaderMaterial.new()
						cuff_sh.shader = preload("res://shaders/angler_surface.gdshader")
						cuff_sh.set_shader_parameter("pigment", Color(0.10, 0.11, 0.14))
						cuff_sh.set_shader_parameter("surface_kind", 2)
						hmi.set_surface_override_material(si, cuff_sh)
					elif bmat != null and ("Nail" in bmat.resource_name or "nail" in bmat.resource_name):
						var nail_mat := StandardMaterial3D.new()
						nail_mat.albedo_color = Color(0.64, 0.40, 0.31)
						nail_mat.roughness = 0.36
						nail_mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
						hmi.set_surface_override_material(si, nail_mat)
	if _hand_left != null:
		_hand_left_rest = _hand_left.position
	if _hand_right != null:
		_hand_right_rest = _hand_right.position

	_key_light = OmniLight3D.new()
	_key_light.position = Vector3(0.24, 0.56, 0.36)
	_key_light.light_color = Color(1.0, 0.96, 0.89)
	_key_light.light_energy = 0.36
	_key_light.omni_range = 2.6
	add_child(_key_light)

	_prep_camera = Camera3D.new()
	_prep_camera.fov = 44.0
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		var optics := CameraAttributesPractical.new()
		optics.dof_blur_far_enabled = true
		optics.dof_blur_far_distance = 0.86
		optics.dof_blur_far_transition = 0.55
		optics.dof_blur_amount = 0.13
		_prep_camera.attributes = optics
	_prep_camera.near = 0.03
	_prep_camera.position = Vector3(0.0, 0.34, 0.40)
	add_child(_prep_camera)

	# 3D Ingredient Pour / Drop Micro-Particles falling directly into the mixing bowl when "+" is pressed!
	_drop_mat = StandardMaterial3D.new()
	_drop_mat.albedo_color = Color(0.86, 0.62, 0.24)
	_drop_mat.roughness = 0.35
	var drop_sphere := SphereMesh.new()
	drop_sphere.radius = 0.0065
	drop_sphere.height = 0.013
	drop_sphere.radial_segments = 8
	drop_sphere.rings = 4
	drop_sphere.material = _drop_mat
	_drop_particles = CPUParticles3D.new()
	_drop_particles.position = Vector3(0.0, 0.24, 0.0)
	_drop_particles.emitting = false
	_drop_particles.one_shot = true
	_drop_particles.amount = 18
	_drop_particles.lifetime = 0.44
	_drop_particles.explosiveness = 0.72
	_drop_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_drop_particles.emission_sphere_radius = 0.042
	_drop_particles.direction = Vector3(0.0, -1.0, 0.0)
	_drop_particles.spread = 16.0
	_drop_particles.initial_velocity_min = 0.35
	_drop_particles.initial_velocity_max = 0.65
	_drop_particles.gravity = Vector3(0.0, -3.6, 0.0)
	_drop_particles.mesh = drop_sphere
	add_child(_drop_particles)

	_set_hook_assembly_visible(false)


func _find_mesh(node_name: String) -> MeshInstance3D:
	if _stage_model == null:
		return null
	return _stage_model.find_child(node_name, true, false) as MeshInstance3D


func open_stage_at_lapak(lapak_world_pos: Vector3, lapak_yaw: float) -> void:
	global_position = lapak_world_pos + Vector3(-0.35, 2.2, 0.42).rotated(Vector3.UP, lapak_yaw)
	rotation.y = lapak_yaw + PI
	visible = true
	_is_active = true
	_attach_active = false
	_set_hook_assembly_visible(false)
	_cam_target_pos = Vector3(0.0, 0.52, 0.60)
	_cam_target_look = Vector3(0.0, 0.055, -0.02)
	_prep_camera.position = _cam_target_pos
	_prep_camera.look_at(to_global(_cam_target_look), Vector3.UP)
	_prep_camera.make_current()


func close_stage(restore_camera: Camera3D = null) -> void:
	_is_active = false
	_attach_active = false
	visible = false
	if restore_camera != null:
		restore_camera.make_current()


func is_stage_open() -> bool:
	return _is_active


func apply_recipe_visuals(
	texture_class: String,
	ingredients: Dictionary,
	liquid_ratio: float,
	firmness: float,
	bait_size: String,
	hook_exposure: float = 0.68
) -> void:
	_current_hook_exposure = clampf(hook_exposure, 0.20, 0.90)
	var pelet_q: int = int(ingredients.get("ing_pelet_halus", 0)) + int(ingredients.get("ing_pelet_super", 0))
	var tepung_q: int = int(ingredients.get("ing_tepung_pengikat", 0))
	var jagung_q: int = int(ingredients.get("ing_jagung_manis", 0))
	var kroto_q: int = int(ingredients.get("ing_kroto_kristal", 0))
	var essen_q: int = int(ingredients.get("ing_essen_lele", 0)) + int(ingredients.get("ing_essen_tenggiri", 0))
	var pandan_q: int = int(ingredients.get("ing_essen_pandan", 0))

	# Blend realistic dough color from selected ingredients
	var col := Color(0.73, 0.54, 0.26)
	if tepung_q > pelet_q:
		col = col.lerp(Color(0.88, 0.83, 0.68), 0.48)
	if jagung_q > 0:
		col = col.lerp(Color(0.92, 0.74, 0.22), minf(0.55, float(jagung_q) * 0.24))
	if essen_q > 0:
		col = col.lerp(Color(0.58, 0.36, 0.18), minf(0.45, float(essen_q) * 0.18))
	if pandan_q > 0:
		col = col.lerp(Color(0.48, 0.68, 0.28), minf(0.50, float(pandan_q) * 0.25))

	var rough: float = 0.48
	var dough_sc := Vector3.ONE
	var show_grains: bool = false
	var grain_col := Color(0.86, 0.68, 0.22)

	match texture_class:
		"soft_dough":
			rough = 0.40
			dough_sc = Vector3(1.04, 0.96, 1.04)
			show_grains = (jagung_q + kroto_q) > 0
		"firm_dough":
			rough = 0.58
			dough_sc = Vector3(0.92, 1.12, 0.92)
			show_grains = false
		"pellet_texture":
			rough = 0.70
			col = col.darkened(0.08)
			dough_sc = Vector3(1.0, 0.94, 1.0)
			show_grains = true
			grain_col = Color(0.55, 0.38, 0.18)
		"grain_texture":
			rough = 0.62
			dough_sc = Vector3(1.02, 0.98, 1.02)
			show_grains = true
			grain_col = Color(0.95, 0.92, 0.84) if kroto_q >= jagung_q else Color(0.96, 0.78, 0.18)
		"sticky_bait":
			rough = 0.18 # Wet glossy sticky dough!
			dough_sc = Vector3(1.14, 0.78, 1.14)
			show_grains = (kroto_q > 0)
		"crumbly_bait":
			rough = 0.90 # Dry matte crumbly mixture!
			col = col.lightened(0.10)
			dough_sc = Vector3(1.08, 0.84, 1.08)
			show_grains = true
			grain_col = col.darkened(0.12)

	_dough_mat.albedo_color = col
	_dough_mat.roughness = clampf(rough - (liquid_ratio - 0.5) * 0.15 + (firmness - 0.5) * 0.08, 0.14, 0.94)
	_grain_mat.albedo_color = grain_col

	if _dough_mesh != null:
		_dough_mesh.scale = dough_sc
	if _grains_mesh != null:
		_grains_mesh.visible = show_grains
		_grains_mesh.scale = dough_sc

	# Scale hook-bait proportionally so hook tip remains appropriately exposed!
	if _hook_bait_mesh != null:
		var hb_s: float = 0.78 if bait_size == "small" else (1.16 if bait_size == "large" else 0.96)
		# Higher hook_exposure shifts/tightens bait slightly toward shank so metallic hook tip gleams clearly!
		var tip_clear: float = lerpf(1.12, 0.84, _current_hook_exposure)
		_hook_bait_mesh.scale = Vector3(hb_s * tip_clear, hb_s, hb_s)


func play_mix_animation() -> void:
	_mix_anim_t = 0.85
	_attach_active = false
	_set_hook_assembly_visible(false)
	_cam_target_pos = Vector3(0.0, 0.50, 0.58)
	_cam_target_look = Vector3(0.0, 0.055, -0.02)


func trigger_ingredient_drop_vfx(ing_id: String) -> void:
	if _drop_particles == null or _drop_mat == null:
		return
	if "essen" in ing_id or "pandan" in ing_id:
		_drop_mat.albedo_color = Color(0.24, 0.78, 0.36, 0.88) if "pandan" in ing_id else Color(0.92, 0.52, 0.10, 0.88)
		_drop_mat.roughness = 0.12
	elif "tepung" in ing_id or "vanili" in ing_id:
		_drop_mat.albedo_color = Color(0.96, 0.94, 0.88)
		_drop_mat.roughness = 0.82
	elif "jagung" in ing_id:
		_drop_mat.albedo_color = Color(0.98, 0.80, 0.18)
		_drop_mat.roughness = 0.38
	else:
		_drop_mat.albedo_color = Color(0.62, 0.42, 0.20)
		_drop_mat.roughness = 0.68
	_drop_particles.restart()
	_drop_particles.emitting = true
	if _dough_mesh != null:
		var tw := create_tween()
		tw.tween_property(_dough_mesh, "scale:y", _dough_mesh.scale.y * 1.07, 0.10)
		tw.tween_property(_dough_mesh, "scale:y", _dough_mesh.scale.y, 0.14)


func play_hook_attach_sequence() -> void:
	_set_hook_assembly_visible(true)
	_attach_active = true
	_attach_anim_t = 0.0
	# Zoom camera smoothly into close-up of smooth fingernails, asymmetric pinching fingers, metallic hook eye & exposed barbless point!
	_cam_target_pos = Vector3(0.014, 0.224, 0.228)
	_cam_target_look = Vector3(0.010, 0.198, -0.058)


func _set_hook_assembly_visible(vis: bool) -> void:
	if _hook_mesh != null:
		_hook_mesh.visible = vis
	if _hook_bait_mesh != null:
		_hook_bait_mesh.visible = vis
	if _hand_left != null:
		_hand_left.visible = vis
	if _hand_right != null:
		_hand_right.visible = vis


func _process(delta: float) -> void:
	if not _is_active:
		return

	_prep_camera.position = _prep_camera.position.lerp(_cam_target_pos, minf(1.0, delta * 8.5))
	_prep_camera.look_at(to_global(_cam_target_look), Vector3.UP)

	if _mix_anim_t > 0.0:
		_mix_anim_t = maxf(0.0, _mix_anim_t - delta)
		if _dough_mesh != null:
			_dough_mesh.rotation.y += delta * 9.5
			var pulse: float = 1.0 + sin(_mix_anim_t * 18.0) * 0.06
			_dough_mesh.scale.y = pulse
		if _grains_mesh != null:
			_grains_mesh.rotation.y -= delta * 7.5

	if _attach_active:
		_attach_anim_t += delta
		var p: float = clampf(_attach_anim_t / 1.25, 0.0, 1.0)
		# 7-step choreography:
		# [0.0..0.35]: Hands bring hook & pinch of dough together from bowl
		# [0.35..0.72]: Fingers press & mold bait tightly around hook shank while keeping point exposed
		# [0.72..1.00]: Hands part slightly so angler clearly inspects exposed hook tip & bait!
		if _hand_left != null and _hand_right != null and _hook_bait_mesh != null:
			var pinch_curl := 0.0
			if p < 0.35:
				var u: float = p / 0.35
				pinch_curl = lerpf(0.15, 0.55, u)
				_hand_left.position = _hand_left_rest + Vector3(-0.04 * (1.0 - u), 0.0, 0.0)
				_hand_right.position = _hand_right_rest + Vector3(0.05 * (1.0 - u), -0.04 * (1.0 - u), 0.0)
				_hook_bait_mesh.position = _hook_bait_rest + Vector3(0.03 * (1.0 - u), -0.03 * (1.0 - u), 0.0)
			elif p < 0.72:
				var squeeze: float = sin(((p - 0.35) / 0.37) * PI * 2.0) * 0.008
				pinch_curl = 0.72 + sin(((p - 0.35) / 0.37) * PI * 4.0) * 0.24
				_hand_left.position = _hand_left_rest + Vector3(squeeze, 0.0, 0.0)
				_hand_right.position = _hand_right_rest - Vector3(squeeze, 0.0, 0.0)
				_hook_bait_mesh.position = _hook_bait_rest
			else:
				var inspect_u: float = (p - 0.72) / 0.28
				pinch_curl = lerpf(0.55, 0.08, inspect_u)
				_hand_left.position = _hand_left_rest + Vector3(-0.035 * inspect_u, -0.015 * inspect_u, 0.0)
				_hand_right.position = _hand_right_rest + Vector3(0.055 * inspect_u, -0.025 * inspect_u, 0.0)
			_apply_articulated_finger_curl(pinch_curl)
		if p >= 1.0:
			_attach_active = false
			hook_attach_animation_finished.emit()


func _apply_articulated_finger_curl(curl_amount: float) -> void:
	for pair in [[_hand_skel_left, -1.0, ".L"], [_hand_skel_right, 1.0, ".R"]]:
		var sk: Skeleton3D = pair[0]
		var sgn: float = float(pair[1])
		var sfx: String = String(pair[2])
		if sk == null:
			continue
		var th_idx := sk.find_bone("HandThumb" + sfx)
		if th_idx < 0:
			th_idx = sk.find_bone("HandThumb")
		var ix_idx := sk.find_bone("HandIndex" + sfx)
		if ix_idx < 0:
			ix_idx = sk.find_bone("HandIndex")
		if th_idx >= 0:
			var rest_q := sk.get_bone_rest(th_idx).basis.get_rotation_quaternion()
			sk.set_bone_pose_rotation(th_idx, rest_q * Quaternion.from_euler(Vector3(0.18 * curl_amount, 0.0, -sgn * 0.26 * curl_amount)))
		if ix_idx >= 0:
			var rest_i := sk.get_bone_rest(ix_idx).basis.get_rotation_quaternion()
			sk.set_bone_pose_rotation(ix_idx, rest_i * Quaternion.from_euler(Vector3(-0.24 * curl_amount, 0.0, sgn * 0.16 * curl_amount)))


func _build_tableware() -> void:
	var original := _find_mesh("PrepTableAndBowl")
	if original == null:
		return
	original.hide()
	var table := MeshInstance3D.new()
	var board := BoxMesh.new()
	board.size = Vector3(1.45, 0.05, 0.85)
	table.mesh = board
	table.position.y = -0.025
	var wood := ShaderMaterial.new()
	wood.shader = preload("res://shaders/jati.gdshader")
	table.material_override = wood
	add_child(table)
	for pair in [[Vector3(0.31,0.012,-0.28),Vector3(0.22,0.018,0.15),Color("#385d69")],
			[Vector3(0.32,0.027,-0.28),Vector3(0.19,0.016,0.14),Color("#52737b")]]:
		var towel := MeshInstance3D.new()
		var fold := BoxMesh.new()
		fold.size = pair[1]
		var cotton := ShaderMaterial.new()
		cotton.shader = preload("res://shaders/angler_surface.gdshader")
		cotton.set_shader_parameter("pigment",pair[2])
		cotton.set_shader_parameter("surface_kind",2)
		fold.material = cotton
		towel.mesh = fold
		towel.position = pair[0]
		towel.rotation.y = 0.14
		add_child(towel)
	for part in [[0.06,0.105,0.052,Color("#c99a69")],[0.064,0.013,0.111,Color("#6e3423")]]:
		var jar := MeshInstance3D.new()
		var tin := CylinderMesh.new()
		tin.top_radius = part[0]
		tin.bottom_radius = part[0]
		tin.height = part[1]
		var enamel := StandardMaterial3D.new()
		enamel.albedo_color = part[3]
		tin.material = enamel
		jar.mesh = tin
		jar.position = Vector3(0.16,part[2],-0.21)
		add_child(jar)

	# Revolve a continuous cross section from the base over the lip to the inner floor.
	var profile := PackedVector2Array([
		Vector2(0.001, 0.002), Vector2(0.094, 0.002), Vector2(0.106, 0.008),
		Vector2(0.13, 0.034), Vector2(0.146, 0.068), Vector2(0.157, 0.105),
		Vector2(0.16, 0.108), Vector2(0.159, 0.112), Vector2(0.153, 0.112),
		Vector2(0.15, 0.108), Vector2(0.14, 0.072), Vector2(0.122, 0.038),
		Vector2(0.099, 0.017), Vector2(0.001, 0.017)
	])
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGMENTS := 80
	for i in SEGMENTS:
		var angle := TAU * i / SEGMENTS
		for point in profile:
			surface.add_vertex(Vector3(point.x * cos(angle), point.y, point.x * sin(angle)))
	for i in SEGMENTS:
		for j in profile.size() - 1:
			var a := i * profile.size() + j
			var b := ((i + 1) % SEGMENTS) * profile.size() + j
			for idx in [a, b, a+1, b, b+1, a+1]:
				surface.add_index(idx)
	surface.generate_normals()
	var bowl := MeshInstance3D.new()
	bowl.mesh = surface.commit()
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color("#a69b89")
	steel.metallic = 0.68
	steel.roughness = 0.38
	bowl.material_override = steel
	add_child(bowl)
