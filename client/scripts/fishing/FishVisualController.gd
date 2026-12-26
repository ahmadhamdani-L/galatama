extends Node3D
## Renders high-detail rigged 3D Indonesian Galatama Lele (lele_galatama.glb with flattened broad head,
## 8 barbels, gills, dorsal/pectoral/caudal fins, wet mottled skin) and Carp (ikan_mas_galatama.glb):
## 1) Non-uniform morphological size variations (Small / Medium / Large / Babon / Rare Trophy) cruising underwater
## 2) Active hooked fish struggling near the surface during fight (mouth-hooked vs sideways foul-hooked!)
## 3) Close-up 3D Judge Hook-Location & Weigh-In presentation showing exact hook region (Mulut vs Badan/Ekor/Sirip/Insang)
## 4) Object-pooled 3D water splash crown bursts. Zero primitive CapsuleMesh fish!

const LeleScene := preload("res://assets/models/lele_galatama.glb")
const CarpScene := preload("res://assets/models/ikan_mas_galatama.glb")

const POOL_SIZE: int = 10

var _ambient_fish: Array[Node3D] = []
var _fish_zones: Array[float] = []
var _fish_phases: Array[float] = []

var _fight_fish_root: Node3D
var _fight_fish_lele: Node3D
var _fight_fish_anim: AnimationPlayer
var _fight_active: bool = false
var _fight_foul: bool = false

var _inspect_root: Node3D
var _inspect_lele: Node3D
var _inspect_carp: Node3D
var _inspect_hook_pin: Node3D
var _inspect_hook_ring_mat: StandardMaterial3D
var _inspect_timer: float = 0.0

var _splash_pool: Array[Node3D] = []
var _splash_timers: Array[float] = []
var _splash_cursor: int = 0


func _ready() -> void:
	_build_underwater_galatama_fish()
	_build_active_fight_fish_actor()
	_build_catch_inspection_actor()
	_build_splash_pool()


func trigger_water_splash(world_pos: Vector3, intensity: float = 1.0) -> void:
	if _splash_pool.is_empty():
		return
	var idx := _splash_cursor
	_splash_cursor = (_splash_cursor + 1) % _splash_pool.size()
	var root := _splash_pool[idx]
	root.global_position = Vector3(world_pos.x, 0.03, world_pos.z)
	root.scale = Vector3.ONE * clampf(intensity, 0.6, 1.8)
	root.visible = true
	_splash_timers[idx] = 0.001


## Applies non-uniform anatomical proportions for Small, Medium, Large, Babon, and Rare Trophy Galatama Lele!
static func apply_fish_morphology(fish_instance: Node3D, size_tier: String, weight_kg: float = 4.0) -> void:
	if fish_instance == null:
		return
	var len_s: float = 0.72
	var width_s: float = 0.70
	var belly_s: float = 0.68
	var head_broad: float = 1.0

	match size_tier:
		"small":
			len_s = 0.56
			width_s = 0.48 # Slender juvenile Lele
			belly_s = 0.48
			head_broad = 0.94
		"medium":
			len_s = 0.74
			width_s = 0.72
			belly_s = 0.70
			head_broad = 1.00
		"large":
			len_s = 0.90
			width_s = 0.96
			belly_s = 0.98
			head_broad = 1.08
		"babon":
			len_s = 1.08
			width_s = 1.22 # Broad heavy head & thick Babon trunk!
			belly_s = 1.28
			head_broad = 1.18
		"rare_trophy":
			len_s = 1.22
			width_s = 1.38 # Massive Indukan Raja proportions!
			belly_s = 1.44
			head_broad = 1.26
		_:
			var w_norm: float = clampf((weight_kg - 1.5) / 9.5, 0.0, 1.0)
			len_s = lerpf(0.58, 1.18, w_norm)
			width_s = lerpf(0.50, 1.34, w_norm * w_norm * 0.4 + w_norm * 0.6)
			belly_s = lerpf(0.50, 1.38, w_norm)

	fish_instance.scale = Vector3(width_s, belly_s, len_s)
	var skel := fish_instance.get_node_or_null("LeleRig/Skeleton3D") as Skeleton3D
	if skel != null:
		var head_idx := skel.find_bone("FishHead")
		if head_idx >= 0:
			skel.set_bone_pose_scale(head_idx, Vector3(head_broad, 1.0, 1.0))


func update_active_fight_fish(world_pos: Vector3, angler_pos: Vector3, size_tier: String, hook_location: String, distance_m: float) -> void:
	if _fight_fish_root == null:
		return
	_fight_active = true
	_fight_foul = (hook_location != "" and hook_location != "mouth")
	_fight_fish_root.visible = distance_m < 14.5

	apply_fish_morphology(_fight_fish_lele, size_tier)
	var submerge_y: float = lerpf(-0.03, -0.18, clampf(distance_m / 12.0, 0.0, 1.0))
	_fight_fish_root.global_position = Vector3(world_pos.x, submerge_y, world_pos.z)

	var to_angler := angler_pos - world_pos
	to_angler.y = 0.0
	if to_angler.length_squared() > 0.01:
		var base_yaw := atan2(to_angler.x, to_angler.z)
		# Mouth-hooked fish faces toward/away along line axis; foul-hooked body/tail fish drags sideways!
		_fight_fish_root.rotation.y = base_yaw + (PI * 0.48 if _fight_foul else 0.0)
		_fight_fish_root.rotation.z = 0.35 if _fight_foul else 0.0

	if _fight_fish_anim != null:
		var target_clip := "fight_foul" if _fight_foul else "fight_mouth"
		if _fight_fish_anim.current_animation != target_clip and _fight_fish_anim.has_animation(target_clip):
			var anim := _fight_fish_anim.get_animation(target_clip)
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR
			_fight_fish_anim.play(target_clip, 0.15, 1.35)


func hide_active_fight_fish() -> void:
	_fight_active = false
	if _fight_fish_root != null:
		_fight_fish_root.visible = false


func show_landed_fish_inspection(cam: Camera3D, payload: Dictionary) -> void:
	hide_active_fight_fish()
	if _inspect_root == null or cam == null:
		return

	var sp_id := String(payload.get("species_id", "lele_master"))
	var size_tier := String(payload.get("size_tier", "large"))
	var weight_kg := float(payload.get("weight_kg", 4.8))
	var hook_loc := String(payload.get("hook_location", "mouth"))
	var is_valid := bool(payload.get("is_valid_catch", true))

	var use_lele := ("lele" in sp_id or "patin" in sp_id)
	_inspect_lele.visible = use_lele
	_inspect_carp.visible = not use_lele
	var active_model := _inspect_lele if use_lele else _inspect_carp
	apply_fish_morphology(active_model, size_tier, weight_kg)

	var ap := active_model.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if ap != null and ap.has_animation("weigh_present"):
		var anim := ap.get_animation("weigh_present")
		if anim != null:
			anim.loop_mode = Animation.LOOP_LINEAR
		ap.play("weigh_present", 0.1)

	# Place glowing hook-validation marker at the exact anatomical hook location!
	# Model nose is at Z ~ 0.02, tail at Z ~ -1.00 in Godot local space
	var pin_local := Vector3(0.0, 0.0, 0.01) # mouth
	match hook_loc:
		"mouth":
			pin_local = Vector3(0.02, -0.01, 0.01)
		"head":
			pin_local = Vector3(0.0, 0.06, -0.10)
		"gill":
			pin_local = Vector3(0.11, 0.0, -0.18)
		"body":
			pin_local = Vector3(0.10, 0.03, -0.46)
		"fin":
			pin_local = Vector3(0.0, 0.12, -0.52)
		"tail":
			pin_local = Vector3(0.04, 0.01, -0.88)
	_inspect_hook_pin.position = pin_local * active_model.scale
	_inspect_hook_ring_mat.albedo_color = Color(0.18, 0.96, 0.48, 0.92) if is_valid else Color(1.0, 0.20, 0.18, 0.95)

	# Present fish clearly in front-left of camera so Judge Weigh-In card on right stays unobstructed
	var cam_xf := cam.global_transform
	_inspect_root.global_position = cam_xf.origin - cam_xf.basis.z * 1.48 - cam_xf.basis.x * 0.34 - cam_xf.basis.y * 0.06
	_inspect_root.rotation = Vector3(0.14, cam.global_rotation.y + PI * 0.42, -0.06)
	_inspect_root.visible = true
	_inspect_timer = 5.5


func hide_landed_fish_inspection() -> void:
	_inspect_timer = 0.0
	if _inspect_root != null:
		_inspect_root.visible = false


func _build_underwater_galatama_fish() -> void:
	var tiers := ["small", "medium", "large", "babon", "rare_trophy", "medium"]
	var z_bands: Array[float] = [-9.4, 9.4, -8.8, 8.8, -5.2, 5.2, -4.4, 4.4, -1.4, 1.4, 0.0, -0.4]
	for i in range(z_bands.size()):
		var holder := Node3D.new()
		var fish_inst: Node3D = (LeleScene.instantiate() if i % 3 != 2 else CarpScene.instantiate()) as Node3D
		var tier: String = tiers[i % tiers.size()]
		if absf(z_bands[i]) < 2.2:
			tier = "babon" if i % 2 == 0 else "rare_trophy"
		apply_fish_morphology(fish_inst, tier)

		var ap := fish_inst.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if ap != null and ap.has_animation("swim_cruise"):
			var anim := ap.get_animation("swim_cruise")
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR
			ap.play("swim_cruise", 0.0, 0.85 + float(i % 4) * 0.12)

		holder.add_child(fish_inst)
		var px: float = -21.0 + float(i % 6) * 8.4
		holder.position = Vector3(px, -0.15, z_bands[i])
		add_child(holder)
		_ambient_fish.append(holder)
		_fish_zones.append(z_bands[i])
		_fish_phases.append(float(i) * 0.91)


func _build_active_fight_fish_actor() -> void:
	_fight_fish_root = Node3D.new()
	_fight_fish_root.visible = false
	add_child(_fight_fish_root)

	_fight_fish_lele = LeleScene.instantiate() as Node3D
	_fight_fish_root.add_child(_fight_fish_lele)
	_fight_fish_anim = _fight_fish_lele.get_node_or_null("AnimationPlayer") as AnimationPlayer


func _build_catch_inspection_actor() -> void:
	_inspect_root = Node3D.new()
	_inspect_root.visible = false
	add_child(_inspect_root)

	_inspect_lele = LeleScene.instantiate() as Node3D
	_inspect_root.add_child(_inspect_lele)

	_inspect_carp = CarpScene.instantiate() as Node3D
	_inspect_carp.visible = false
	_inspect_root.add_child(_inspect_carp)

	_inspect_hook_pin = Node3D.new()
	_inspect_root.add_child(_inspect_hook_pin)

	_inspect_hook_ring_mat = StandardMaterial3D.new()
	_inspect_hook_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_inspect_hook_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_inspect_hook_ring_mat.albedo_color = Color(0.2, 0.95, 0.5, 0.9)

	var ring := TorusMesh.new()
	ring.inner_radius = 0.042
	ring.outer_radius = 0.058
	ring.rings = 16
	ring.ring_segments = 8
	ring.material = _inspect_hook_ring_mat
	var r_mi := MeshInstance3D.new()
	r_mi.mesh = ring
	r_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	_inspect_hook_pin.add_child(r_mi)

	# Metallic hook shank visible right inside the ring
	var hk_mat := StandardMaterial3D.new()
	hk_mat.albedo_color = Color(0.90, 0.92, 0.95)
	hk_mat.metallic = 0.95
	hk_mat.roughness = 0.15
	var hk_cyl := CylinderMesh.new()
	hk_cyl.top_radius = 0.004
	hk_cyl.bottom_radius = 0.004
	hk_cyl.height = 0.09
	hk_cyl.material = hk_mat
	var hk_mi := MeshInstance3D.new()
	hk_mi.mesh = hk_cyl
	hk_mi.position = Vector3(0.0, 0.045, 0.0)
	_inspect_hook_pin.add_child(hk_mi)


func _build_splash_pool() -> void:
	var drop_mat := StandardMaterial3D.new()
	drop_mat.albedo_color = Color(0.86, 0.93, 0.88, 0.82)
	drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.18
	ring_mesh.outer_radius = 0.26
	ring_mesh.rings = 14
	ring_mesh.ring_segments = 8
	ring_mesh.material = drop_mat

	var drop_mesh := SphereMesh.new()
	drop_mesh.radius = 0.045
	drop_mesh.height = 0.11
	drop_mesh.material = drop_mat

	for _p in range(POOL_SIZE):
		var root := Node3D.new()
		root.visible = false
		var ring := MeshInstance3D.new()
		ring.name = "Ring"
		ring.mesh = ring_mesh
		root.add_child(ring)
		for d in range(5):
			var drop := MeshInstance3D.new()
			drop.name = "Drop%d" % d
			drop.mesh = drop_mesh
			root.add_child(drop)
		add_child(root)
		_splash_pool.append(root)
		_splash_timers.append(0.0)


func _process(delta: float) -> void:
	if _inspect_timer > 0.0:
		_inspect_timer -= delta
		if _inspect_timer <= 0.0:
			hide_landed_fish_inspection()

	for i in range(_ambient_fish.size()):
		_fish_phases[i] += delta * 0.42
		var ph: float = _fish_phases[i]
		var node: Node3D = _ambient_fish[i]
		var cx: float = -19.5 + float(i % 6) * 7.8
		var cz: float = _fish_zones[i]
		var nx: float = cx + cos(ph) * 2.8
		var nz: float = clampf(cz + sin(ph * 1.25) * 1.35, -10.8, 10.8)
		var dx: float = nx - node.position.x
		var dz: float = nz - node.position.z
		node.position = Vector3(nx, -0.15, nz)
		if absf(dx) + absf(dz) > 0.0005:
			node.rotation.y = atan2(dx, dz)

	for i in range(_splash_pool.size()):
		var t: float = _splash_timers[i]
		if t <= 0.0:
			continue
		t += delta
		if t >= 0.65:
			_splash_timers[i] = 0.0
			_splash_pool[i].visible = false
			continue
		_splash_timers[i] = t
		var p: float = t / 0.65
		var root := _splash_pool[i]
		var ring := root.get_node_or_null("Ring") as Node3D
		if ring != null:
			var r_sc: float = 0.6 + p * 3.2
			ring.scale = Vector3(r_sc, 0.35 * (1.0 - p), r_sc)
		for d in range(5):
			var drop := root.get_node_or_null("Drop%d" % d) as Node3D
			if drop != null:
				var ang: float = (float(d) / 5.0) * TAU + 0.4
				var rad: float = 0.12 + p * 0.62
				var h: float = sin(p * PI) * 0.52
				drop.position = Vector3(cos(ang) * rad, h, sin(ang) * rad)
