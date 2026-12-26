extends Node3D
## Builds the authentic Indonesian Galatama Fishing Venue in 3D:
## - Turbid greenish-brown Empang water with depth basin, dual wind ripples & interactive splash/bobber ripple uniforms
## - Weathered concrete perimeter with damp moss stains & expansion joints
## - 50 detailed Galatama Lapak stalls (chair, rod holder, bucket, bait bowl, tackle bag, resting net, numbered sign, umbrellas & roof shelters)
## - Authentic Indonesian storytelling props: Warung Kopi Sederhana, Saung Bambu Sunda, Pohon Kelapa & Pisang, Toren Air Oranye,
##   Kincir Air Aerator, Spanduk Turnamen Galatama, Motorbike Parking Area, and non-competitor venue staff (Umbul Empang).

const FishVisualControllerScript := preload("res://scripts/fishing/FishVisualController.gd")
const WaterShader := preload("res://shaders/galatama_water.gdshader")
const ConcreteShader := preload("res://shaders/weathered_concrete.gdshader")

const LapakScene := preload("res://assets/models/lapak_station.glb")
const UmbrellaScene := preload("res://assets/models/umbrella_lapak.glb")
const WarungScene := preload("res://assets/models/warung_kopi.glb")
const SaungScene := preload("res://assets/models/saung_bambu.glb")
const BananaScene := preload("res://assets/models/tropical_banana_cluster.glb")
const TorenScene := preload("res://assets/models/toren_air.glb")
const AeratorScene := preload("res://assets/models/aerator_kincir.glb")
const BannerScene := preload("res://assets/models/galatama_banner.glb")
const FlagScene := preload("res://assets/models/bendera_merah_putih.glb")
const HumanoidScene := preload("res://assets/models/angler_humanoid.glb")
const BaitPrepStageScript := preload("res://scripts/fishing/BaitPrepStage3D.gd")

# Optional direct sponsorship artwork, indexed by pond ID. No click handling or tracking.
@export var sponsor_art: Dictionary[String, Texture2D] = {}
var buildings := preload("res://scripts/room/BankBuildings.gd").new()
var sponsor_faces: Array[MeshInstance3D] = []

var fish_visuals: Node3D
var bait_prep_stage: Node3D
var water_material: ShaderMaterial
var sun_light: DirectionalLight3D
var world_environment: WorldEnvironment
var detail_props_root: Node3D

var _station_sign_badges: Dictionary = {} # station_id -> MeshInstance3D
var _mat_sign_free: StandardMaterial3D
var _mat_sign_local: StandardMaterial3D
var _mat_sign_occupied: StandardMaterial3D

# Ring buffer of 8 live shader ripple sources: Vector4(x, z, age_sec, strength)
var _ripples: Array[Vector4] = []
var _ripple_slot: int = 0


func _ready() -> void:
	for _i in range(8):
		_ripples.append(Vector4(0.0, 0.0, 99.0, 0.0))

	_init_badge_materials()
	_build_tropical_lighting()
	_build_pond_basin_and_water()
	_build_50_authentic_lapak_stalls()

	detail_props_root = Node3D.new()
	detail_props_root.name = "IndonesianVenueStorytelling"
	add_child(detail_props_root)
	_populate_indonesian_venue_details()
	add_child(buildings)
	_apply_venue("pond_jakarta_lele")
	RoomManager.room_joined.connect(func(_info): _apply_venue(RoomManager.current_pond_id))
	RoomManager.room_left.connect(func(_reason): _apply_venue("pond_jakarta_lele"))

	fish_visuals = FishVisualControllerScript.new()
	add_child(fish_visuals)

	bait_prep_stage = BaitPrepStageScript.new()
	add_child(bait_prep_stage)

	RoomManager.bind_pond_arena(self)
	RoomManager.station_occupancy_changed.connect(_on_station_occupancy_changed)
	GraphicsSettingsManager.register_scene_targets(sun_light, world_environment, water_material, detail_props_root)


func register_water_splash(world_pos: Vector3, strength: float = 1.0) -> void:
	_ripples[_ripple_slot] = Vector4(world_pos.x, world_pos.z, 0.0, clampf(strength, 0.3, 1.5))
	_ripple_slot = (_ripple_slot + 1) % 8
	if fish_visuals != null:
		fish_visuals.trigger_water_splash(world_pos, strength)


func update_pond_wind(wind_dir: Vector2, wind_speed_mps: float, turbidity_val: float) -> void:
	if water_material == null:
		return
	water_material.set_shader_parameter("wind_direction", wind_dir)
	water_material.set_shader_parameter("wind_speed", clampf(wind_speed_mps, 0.3, 5.5))
	water_material.set_shader_parameter("turbidity", clampf(turbidity_val + 0.30, 0.35, 0.92))


func _process(delta: float) -> void:
	if water_material == null:
		return
	for i in range(8):
		var r: Vector4 = _ripples[i]
		if r.w > 0.001 and r.z < 4.0:
			r.z += delta
			_ripples[i] = r
	water_material.set_shader_parameter("ripple_sources", _ripples)


func _init_badge_materials() -> void:
	_mat_sign_free = StandardMaterial3D.new()
	_mat_sign_free.albedo_color = Color(0.18, 0.56, 0.32)
	_mat_sign_free.roughness = 0.55

	_mat_sign_local = StandardMaterial3D.new()
	_mat_sign_local.albedo_color = Color(0.12, 0.66, 0.96)
	_mat_sign_local.emission_enabled = true
	_mat_sign_local.emission = Color(0.05, 0.30, 0.45)

	_mat_sign_occupied = StandardMaterial3D.new()
	_mat_sign_occupied.albedo_color = Color(0.84, 0.24, 0.18)
	_mat_sign_occupied.roughness = 0.55


func _build_tropical_lighting() -> void:
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = preload("res://shaders/jawa.gdshader")
	sky_mat.set_shader_parameter("panorama", preload("res://assets/jawa.png"))
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color("#fce4c7")
	env.ambient_light_sky_contribution = 0.76
	env.ambient_light_energy = 1.18
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.04
	# Subtle warm tropical atmospheric haze
	env.fog_enabled = true
	env.fog_light_color = Color(0.76, 0.83, 0.82)
	env.fog_density = 0.0014
	env.fog_sky_affect = 0.05

	world_environment = WorldEnvironment.new()
	world_environment.environment = env
	add_child(world_environment)

	sun_light = DirectionalLight3D.new()
	sun_light.rotation_degrees = Vector3(-46.0, -38.0, 0.0)
	sun_light.light_color = Color(1.0, 0.96, 0.88)
	sun_light.light_energy = 1.05
	sun_light.shadow_opacity = 0.66
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_max_distance = 48.0
	add_child(sun_light)


func _build_pond_basin_and_water() -> void:
	# 1. Weathered Concrete Promenade & Outer Tropical Ground (with recessed pond basin!)
	var concrete_mat := ShaderMaterial.new()
	concrete_mat.shader = ConcreteShader

	# Build 4 wide bank slabs around the [-28..28] x [-12..12] water opening (extending 260m to horizon so no floating ground edge ever appears!)
	_add_slab(Vector3(0.0, -0.18, -76.0), Vector3(260.0, 0.36, 128.0), concrete_mat)
	_add_slab(Vector3(0.0, -0.18, 76.0), Vector3(260.0, 0.36, 128.0), concrete_mat)
	_add_slab(Vector3(-79.0, -0.18, 0.0), Vector3(102.0, 0.36, 24.0), concrete_mat)
	_add_slab(Vector3(79.0, -0.18, 0.0), Vector3(102.0, 0.36, 24.0), concrete_mat)

	# Authentic Indonesian Bamboo/Timber Empang Perimeter Wall (Pagar Keliling Kolam)
	var fence_mat := StandardMaterial3D.new()
	fence_mat.albedo_color = Color(0.46, 0.36, 0.22)
	fence_mat.roughness = 0.88
	_add_slab(Vector3(0.0, 0.85, -21.2), Vector3(76.0, 1.7, 0.18), fence_mat)
	_add_slab(Vector3(0.0, 0.85, 21.2), Vector3(76.0, 1.7, 0.18), fence_mat)
	_add_slab(Vector3(-37.9, 0.85, 0.0), Vector3(0.18, 1.7, 42.6), fence_mat)
	_add_slab(Vector3(37.9, 0.85, 0.0), Vector3(0.18, 1.7, 42.6), fence_mat)

	# Submerged pond mud floor & underwater concrete walls (-1.35m deep!)
	var mud_mat := StandardMaterial3D.new()
	mud_mat.albedo_color = Color(0.11, 0.13, 0.08)
	mud_mat.roughness = 0.98
	_add_slab(Vector3(0.0, -1.35, 0.0), Vector3(56.4, 0.20, 24.4), mud_mat)

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.24, 0.27, 0.19) # Moss-stained concrete retaining walls
	wall_mat.roughness = 0.92
	_add_slab(Vector3(0.0, -0.58, -12.12), Vector3(56.6, 1.50, 0.28), wall_mat)
	_add_slab(Vector3(0.0, -0.58, 12.12), Vector3(56.6, 1.50, 0.28), wall_mat)
	_add_slab(Vector3(-28.12, -0.58, 0.0), Vector3(0.28, 1.50, 24.5), wall_mat)
	_add_slab(Vector3(28.12, -0.58, 0.0), Vector3(0.28, 1.50, 24.5), wall_mat)

	# Raised weathered concrete pond coping / curb lip with water stains
	var curb_mat := StandardMaterial3D.new()
	curb_mat.albedo_color = Color(0.45, 0.45, 0.41)
	curb_mat.roughness = 0.88
	_add_slab(Vector3(0.0, 0.08, -12.18), Vector3(56.8, 0.16, 0.38), curb_mat)
	_add_slab(Vector3(0.0, 0.08, 12.18), Vector3(56.8, 0.16, 0.38), curb_mat)
	_add_slab(Vector3(-28.18, 0.08, 0.0), Vector3(0.38, 0.16, 24.7), curb_mat)
	_add_slab(Vector3(28.18, 0.08, 0.0), Vector3(0.38, 0.16, 24.7), curb_mat)

	# 2. Subdivided Animated Galatama Water Surface (Greenish-Brown Turbid Empang Shader)
	water_material = ShaderMaterial.new()
	water_material.shader = WaterShader
	water_material.set_shader_parameter("panorama", preload("res://assets/jawa.png"))
	water_material.set_shader_parameter("ripple_sources", _ripples)

	var water_mesh := PlaneMesh.new()
	water_mesh.size = Vector2(56.0, 24.0)
	water_mesh.subdivide_width = 56
	water_mesh.subdivide_depth = 24
	water_mesh.material = water_material

	var water_inst := MeshInstance3D.new()
	water_inst.name = "GalatamaWaterSurface"
	water_inst.mesh = water_mesh
	water_inst.position = Vector3(0.0, -0.04, 0.0)
	add_child(water_inst)


func _add_slab(pos: Vector3, sz: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = sz
	b.material = mat
	mi.mesh = b
	mi.position = pos
	add_child(mi)


func _build_50_authentic_lapak_stalls() -> void:
	var stalls_root := Node3D.new()
	stalls_root.name = "LapakStalls50"
	add_child(stalls_root)

	var badge_mesh := BoxMesh.new()
	badge_mesh.size = Vector3(0.34, 0.22, 0.06)

	# Continuous open-backed corrugated Galatama spectator/rain canopy behind both North & South lapak rows
	# Raised to Y = 3.85m so seated over-the-shoulder cameras stay completely clear beneath the awning!
	_build_bank_shelter_roof(stalls_root, -15.2, 0.08)
	_build_bank_shelter_roof(stalls_root, 15.2, -0.08)

	for st_id in range(1, 51):
		var st_pos := RoomManager.get_station_world_position(st_id)
		var st_yaw := RoomManager.get_station_yaw(st_id)

		var lapak := LapakScene.instantiate() as Node3D
		lapak.position = st_pos
		lapak.rotation.y = st_yaw
		stalls_root.add_child(lapak)

		# Place striped Galatama sun umbrellas along the outer promenade lounge (-4.35m behind lapak, well clear of seated angler cameras!)
		if st_id % 6 == 1:
			var umb := UmbrellaScene.instantiate() as Node3D
			var rear_off := Vector3(-1.10, 0.0, -4.35).rotated(Vector3.UP, st_yaw)
			umb.position = st_pos + rear_off
			umb.rotation.y = float(st_id) * 0.7
			stalls_root.add_child(umb)

		# Status-colored Numbered Lapak Sign Plate + crisp 3D Number Label
		var sign_local := Vector3(-0.78, 0.34, 0.95).rotated(Vector3.UP, st_yaw)
		var badge := MeshInstance3D.new()
		badge.mesh = badge_mesh
		badge.material_override = _mat_sign_free
		badge.position = st_pos + sign_local
		var stake := MeshInstance3D.new()
		var stake_mesh := CylinderMesh.new()
		stake_mesh.top_radius = 0.016
		stake_mesh.bottom_radius = 0.016
		stake_mesh.height = 0.25
		stake.mesh = stake_mesh
		stake.position = badge.position - Vector3.UP * 0.21
		stalls_root.add_child(stake)
		badge.rotation.y = st_yaw
		stalls_root.add_child(badge)
		_station_sign_badges[st_id] = badge

		var lbl := Label3D.new()
		lbl.text = "%02d" % st_id
		lbl.font_size = 22
		lbl.outline_size = 7
		lbl.position = st_pos + sign_local + Vector3(0.0, 0.0, -0.034).rotated(Vector3.UP, st_yaw)
		lbl.rotation.y = st_yaw + PI
		stalls_root.add_child(lbl)

		# Authentic Painted White/Black Concrete Pond-Curb Number Plate (just like "23" on the concrete wall in reference image!)
		var curb_plate_pos := st_pos + Vector3(0.32, 0.08, 1.18).rotated(Vector3.UP, st_yaw)
		var curb_lbl := Label3D.new()
		curb_lbl.text = "%d" % st_id
		curb_lbl.font_size = 30
		curb_lbl.outline_size = 8
		curb_lbl.modulate = Color(0.95, 0.95, 0.93)
		curb_lbl.position = curb_plate_pos
		curb_lbl.rotation.y = st_yaw + PI
		stalls_root.add_child(curb_lbl)


func _build_bank_shelter_roof(parent: Node3D, z_center: float, tilt_rad: float) -> void:
	var roof_mat := StandardMaterial3D.new()
	roof_mat.albedo_color = Color(0.46, 0.24, 0.19)
	roof_mat.roughness = 0.62
	roof_mat.metallic = 0.32

	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color(0.22, 0.27, 0.29)
	post_mat.metallic = 0.55

	var roof := MeshInstance3D.new()
	var rbox := BoxMesh.new()
	rbox.size = Vector3(56.5, 0.15, 4.2)
	rbox.material = roof_mat
	roof.mesh = rbox
	roof.position = Vector3(0.0, 3.85, z_center)
	roof.rotation.x = tilt_rad * 2.2
	parent.add_child(roof)
	var beam := BoxMesh.new()
	beam.size = Vector3(56.5, 0.16, 0.12)
	beam.material = post_mat
	for height in [3.29, 3.52]:
		var rail := MeshInstance3D.new()
		rail.mesh = beam
		rail.position = Vector3(0, height, z_center - signf(z_center) * 1.94)
		parent.add_child(rail)

	var post_cyl := CylinderMesh.new()
	post_cyl.top_radius = 0.055
	post_cyl.bottom_radius = 0.065
	post_cyl.height = 3.85
	post_cyl.material = post_mat
	for px in range(-27, 28, 9):
		var post := MeshInstance3D.new()
		post.mesh = post_cyl
		post.position = Vector3(float(px), 1.92, z_center + (0.95 if z_center > 0 else -0.95))
		parent.add_child(post)


func _populate_indonesian_venue_details() -> void:
	# 1. Floating Pond Paddlewheel Aerators (Kincir Air Empang) in Far-Deep & Mid Pond Zones + continuous gentle ripples
	for aer_pos in [Vector3(-13.5, -0.04, 0.0), Vector3(13.5, -0.04, 0.0)]:
		var aer := AeratorScene.instantiate() as Node3D
		aer.position = aer_pos
		detail_props_root.add_child(aer)
		_ripples[_ripple_slot] = Vector4(aer_pos.x, aer_pos.z, 0.2, 0.55)
		_ripple_slot = (_ripple_slot + 1) % 8

	# 2. Warung Kopi & Indomie Sederhana (West-North promenade & South-East corner, angled open toward walkway & pond!)
	var warung1 := WarungScene.instantiate() as Node3D
	warung1.position = Vector3(-33.8, 0.0, -11.2)
	warung1.rotation.y = PI * 0.36
	detail_props_root.add_child(warung1)
	_add_venue_sign(Vector3(-32.4, 2.55, -10.8), "WARUNG KOPI & INDOMIE EMPANG", Color(1.0, 0.88, 0.32))

	var warung2 := WarungScene.instantiate() as Node3D
	warung2.position = Vector3(32.5, 0.0, 9.0)
	warung2.rotation.y = -PI * 0.5
	detail_props_root.add_child(warung2)
	_add_venue_sign(Vector3(31.2, 2.55, 9.0), "KANTIN UMPAN & ES TEH", Color(0.95, 0.92, 0.80))

	# 3. Traditional Sundanese Saung Bambu Gazebos around outer perimeter
	for s_cfg in [
		[Vector3(-32.5, 0.0, 6.5), PI * 0.5],
		[Vector3(32.5, 0.0, -7.5), -PI * 0.5],
		[Vector3(-14.0, 0.0, -18.6), 0.0],
		[Vector3(14.0, 0.0, 18.6), PI],
	]:
		var saung := SaungScene.instantiate() as Node3D
		saung.position = s_cfg[0]
		saung.rotation.y = s_cfg[1]
		detail_props_root.add_child(saung)

	# 4. Iconic Orange Toren Air Tower & Pond Filtration Infrastructure
	var toren := TorenScene.instantiate() as Node3D
	toren.position = Vector3(-33.5, 0.0, 15.2)
	detail_props_root.add_child(toren)

	# 5. Stadium-Scale Galatama Tournament Banners ("GALATAMA LELE — PIALA KOTA JAKARTA" & "Mancing Sportif, Raih Prestasi!")
	# Placed right above the opposite bank shelter skyline + Bendera Merah Putih Indonesian flags matching reference image!
	_build_stadium_banner(Vector3(2.0, 4.05, 12.95), PI, Vector2(9.6, 2.35), Color(0.11, 0.22, 0.48), Color(0.98, 0.82, 0.24),
		"GALATAMA LELE\nPIALA KOTA JAKARTA", 96)
	_build_stadium_banner(Vector3(-9.0, 3.85, 12.95), PI, Vector2(8.6, 2.05), Color(0.10, 0.11, 0.13), Color(0.98, 0.78, 0.18),
		"Mancing Sportif\nRaih Prestasi!", 86)
	_build_stadium_banner(Vector3(-2.0, 4.05, -12.95), 0.0, Vector2(9.6, 2.35), Color(0.11, 0.22, 0.48), Color(0.98, 0.82, 0.24),
		"GALATAMA LELE\nPIALA KOTA JAKARTA", 96)
	_build_stadium_banner(Vector3(9.0, 3.85, -12.95), 0.0, Vector2(8.6, 2.05), Color(0.10, 0.11, 0.13), Color(0.98, 0.78, 0.18),
		"Mancing Sportif\nRaih Prestasi!", 86)

	for flag_pos in [Vector3(6.2, 0.0, 15.4), Vector3(16.5, 0.0, 15.4), Vector3(-6.2, 0.0, -15.4), Vector3(-16.5, 0.0, -15.4)]:
		var flg := FlagScene.instantiate() as Node3D
		flg.position = flag_pos
		detail_props_root.add_child(flg)

	var banner_specs := [
		[Vector3(-29.2, 0.0, 0.0), PI * 0.5, "WAJIB SAH KAIL DI MULUT — FOUL HOOK TIDAK DIHITUNG"],
		[Vector3(29.2, 0.0, 0.0), -PI * 0.5, "RACIK UMPAN OPLOSAN TERBAIKMU — JUNJUNG SPORTIVITAS"],
	]
	for bs in banner_specs:
		var bnode := BannerScene.instantiate() as Node3D
		bnode.position = bs[0]
		bnode.rotation.y = bs[1]
		detail_props_root.add_child(bnode)
		_add_venue_sign(bs[0] + Vector3(0.0, 1.56, 0.0), bs[2], Color(1.0, 0.94, 0.65), 20)

	# 6. Small Indonesian Motorbike Parking Corner (Parkiran Motor Matic Pemancing)
	_build_motorbike_parking(Vector3(32.0, 0.0, -15.5))

	var banana_coords := [
		Vector3(-30.5, 0.0, -16.8), Vector3(-18.5, 0.0, -18.8), Vector3(19.0, 0.0, -18.8),
		Vector3(-19.0, 0.0, 18.8), Vector3(18.5, 0.0, 18.8), Vector3(30.5, 0.0, 16.5),
		Vector3(-35.2, 0.0, 11.5), Vector3(35.2, 0.0, -11.0),
	]
	for j in range(banana_coords.size()):
		var ban := BananaScene.instantiate() as Node3D
		ban.position = banana_coords[j]
		ban.rotation.y = float(j) * 0.95
		detail_props_root.add_child(ban)

	# 8. Decorative Non-Competitor Venue Staff (Petugas Umbul / Penjaga Warung)
	# Strictly outside player lapak slots (#1-#50) and clearly labeled as venue staff, NEVER fake competitors!
	_spawn_decorative_venue_staff(Vector3(-32.2, 0.0, -10.5), PI * 0.36, "Pak Ujang (Warung Kopi)")
	_spawn_decorative_venue_staff(Vector3(-29.2, 0.0, -5.2), PI * 0.5, "Kang Dedi (Panitia Timbang)")


func _add_venue_sign(pos: Vector3, text_str: String, col: Color, fsize: int = 24) -> void:
	var lbl := Label3D.new()
	lbl.text = text_str
	lbl.font_size = fsize
	lbl.outline_size = 8
	lbl.modulate = col
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position = pos
	detail_props_root.add_child(lbl)


func _build_stadium_banner(pos: Vector3, yaw: float, sz: Vector2, bg_col: Color, text_col: Color, title_text: String, fsize: int) -> void:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	detail_props_root.add_child(holder)

	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = bg_col
	bmat.roughness = 0.68
	var board := MeshInstance3D.new()
	var bbox := BoxMesh.new()
	bbox.size = Vector3(sz.x, sz.y, 0.08)
	bbox.material = bmat
	board.mesh = bbox
	holder.add_child(board)

	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = text_col
	tmat.roughness = 0.45
	for ty in [-sz.y * 0.48, sz.y * 0.48]:
		var trim := MeshInstance3D.new()
		var tbox := BoxMesh.new()
		tbox.size = Vector3(sz.x + 0.08, 0.07, 0.10)
		tbox.material = tmat
		trim.mesh = tbox
		trim.position = Vector3(0.0, ty, 0.0)
		holder.add_child(trim)

	var lbl := Label3D.new()
	lbl.text = title_text
	if title_text.begins_with("GALATAMA LELE"):
		var captions := {
			"pond_subang": "GALATAMA\nSUBANG JAYA",
			"pond_bogor_vip": "TELAGA BABON\nBOGOR VIP",
			"pond_cikole": "PEMANCINGAN\nCIKOLE ASRI",
			"pond_bekasi": "MASTER MONSTER\nBEKASI",
		}
		RoomManager.room_joined.connect(func(_info):
			lbl.text = captions.get(RoomManager.current_pond_id, title_text)
		)
		RoomManager.room_left.connect(func(_reason): lbl.text = title_text)
	lbl.pixel_size = 0.0083
	lbl.font_size = fsize
	lbl.outline_size = 16
	lbl.modulate = text_col
	lbl.position = Vector3(0.0, 0.0, 0.07)
	holder.add_child(lbl)


	if title_text.begins_with("Mancing Sportif"):
		var face := MeshInstance3D.new()
		var panel := QuadMesh.new()
		panel.size = Vector2(sz.x, sz.y * 0.91)
		face.mesh = panel
		face.position.z = 0.09
		face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		face.set_meta("fallback", lbl)
		holder.add_child(face)
		sponsor_faces.append(face)


func _apply_venue(pond: String) -> void:
	buildings.rebuild(pond)
	var tones := {
		"pond_subang": Color("#ffca84"), "pond_bogor_vip": Color("#e9f5ff"),
		"pond_cikole": Color("#d3e5ff"), "pond_bekasi": Color("#ffb9a0"),
	}
	sun_light.light_color = tones.get(pond, Color("#fff5e0"))
	world_environment.environment.fog_density = 0.009 if pond == "pond_cikole" else 0.0014
	var texture := sponsor_art.get(pond) as Texture2D
	for face in sponsor_faces:
		face.visible = texture != null
		face.get_meta("fallback").visible = texture == null
		if texture:
			var material := StandardMaterial3D.new()
			material.albedo_texture = texture
			material.roughness = 0.95
			face.material_override = material


func _build_motorbike_parking(origin: Vector3) -> void:
	_add_venue_sign(origin + Vector3(0.0, 1.85, 0.0), "PARKIR MOTOR PEMANCING", Color(0.85, 0.92, 1.0), 20)
	var body_colors := [Color(0.78, 0.14, 0.14), Color(0.12, 0.14, 0.18), Color(0.14, 0.38, 0.72), Color(0.90, 0.90, 0.92)]
	var tire_mat := StandardMaterial3D.new()
	tire_mat.albedo_color = Color(0.10, 0.10, 0.11)
	var wheel_mesh := CylinderMesh.new()
	wheel_mesh.top_radius = 0.24
	wheel_mesh.bottom_radius = 0.24
	wheel_mesh.height = 0.10
	wheel_mesh.material = tire_mat

	for i in range(4):
		var scooter := Node3D.new()
		scooter.position = origin + Vector3(float(i) * 0.95 - 1.4, 0.0, 0.0)
		scooter.rotation.y = 0.25

		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = body_colors[i % body_colors.size()]
		bmat.roughness = 0.35
		var chassis := MeshInstance3D.new()
		var cbox := BoxMesh.new()
		cbox.size = Vector3(0.36, 0.52, 1.35)
		cbox.material = bmat
		chassis.mesh = cbox
		chassis.position = Vector3(0.0, 0.48, 0.0)
		scooter.add_child(chassis)

		for wz in [-0.52, 0.52]:
			var w := MeshInstance3D.new()
			w.mesh = wheel_mesh
			w.rotation_degrees.z = 90.0
			w.position = Vector3(0.0, 0.24, wz)
			scooter.add_child(w)
		detail_props_root.add_child(scooter)


func _spawn_decorative_venue_staff(pos: Vector3, yaw: float, role_label: String) -> void:
	var npc := HumanoidScene.instantiate() as Node3D
	npc.position = pos
	npc.rotation.y = yaw
	detail_props_root.add_child(npc)

	# Tint staff shirt olive/khaki + wear traditional bamboo Caping so staff are visually distinct from players
	var body_mi := npc.get_node_or_null("AnglerRig/Skeleton3D/AnglerBodyMesh") as MeshInstance3D
	if body_mi != null and body_mi.mesh != null:
		var staff_shirt := StandardMaterial3D.new()
		staff_shirt.albedo_color = Color(0.28, 0.36, 0.20)
		for s in range(body_mi.mesh.get_surface_count()):
			var bmat := body_mi.mesh.surface_get_material(s)
			if bmat != null and bmat.resource_name.begins_with("Mat_ShirtPrimary"):
				body_mi.set_surface_override_material(s, staff_shirt)
	var cap_mi := npc.get_node_or_null("AnglerRig/Skeleton3D/HatCapMesh") as Node3D
	var caping_mi := npc.get_node_or_null("AnglerRig/Skeleton3D/HatCapingMesh") as Node3D
	if cap_mi != null:
		cap_mi.visible = false
	if caping_mi != null:
		caping_mi.visible = true

	var anim := npc.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if anim != null and anim.has_animation("idle_standing"):
		var a := anim.get_animation("idle_standing")
		if a != null:
			a.loop_mode = Animation.LOOP_LINEAR
		anim.play("idle_standing")

	var tag := Label3D.new()
	tag.text = role_label
	tag.font_size = 22
	tag.outline_size = 7
	tag.modulate = Color(0.86, 0.84, 0.72)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.position = Vector3(0.0, 2.02, 0.0)
	npc.add_child(tag)


func _on_station_occupancy_changed(stations: Dictionary) -> void:
	for st_id in _station_sign_badges.keys():
		var badge: MeshInstance3D = _station_sign_badges[st_id]
		if stations.has(st_id):
			if st_id == RoomManager.local_station_id or String(stations[st_id]) == AuthenticationManager.player_id:
				badge.material_override = _mat_sign_local
			else:
				badge.material_override = _mat_sign_occupied
		else:
			badge.material_override = _mat_sign_free
