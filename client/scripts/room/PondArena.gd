extends Node3D
## Builds the authentic Indonesian Galatama Fishing Venue in 3D:
## - Turbid greenish-brown Empang water with depth basin, dual wind ripples & interactive splash/bobber ripple uniforms
## - Weathered concrete perimeter with damp moss stains & expansion joints
## - 50 detailed Galatama Lapak stalls (chair, rod holder, bucket, bait bowl, tackle bag, resting net, numbered sign, umbrellas & roof shelters)
## - Authentic Indonesian storytelling props: Warung Kopi Sederhana, Saung Bambu Sunda, Pohon Kelapa & Pisang, Toren Air Oranye,
##   Kincir Air Aerator, Spanduk Turnamen Galatama, Motorbike Parking Area, and non-competitor venue staff (Umbul Empang).

const FishVisualControllerScript := preload("res://scripts/fishing/FishVisualController.gd")
const PBRLib := preload("res://scripts/rendering/PBRMaterialLibrary.gd")
const WaterShader := preload("res://shaders/galatama_water.gdshader")
const ConcreteShader := preload("res://shaders/weathered_concrete.gdshader")
const ClothWindShader := preload("res://shaders/cloth_wind.gdshader")

const LapakScene := preload("res://assets/models/lapak_station.glb")
const UmbrellaScene := preload("res://assets/models/umbrella_lapak.glb")
const WarungScene := preload("res://assets/models/warung_kopi.glb")
const SaungScene := preload("res://assets/models/saung_bambu.glb")
const BananaScene := preload("res://assets/models/tropical_banana_cluster.glb")
const CoconutPalmScene := preload("res://assets/models/tropical_coconut_palm.glb")
const ShadeTreeScene := preload("res://assets/models/tropical_shade_tree.glb")
const TorenScene := preload("res://assets/models/toren_air.glb")
const AeratorScene := preload("res://assets/models/aerator_kincir.glb")
const BannerScene := preload("res://assets/models/galatama_banner.glb")
const FlagScene := preload("res://assets/models/bendera_merah_putih.glb")
const ScooterScene := preload("res://assets/models/motor_matic_parkir.glb")
const HumanoidVisualScript := preload("res://scripts/player/HumanoidAnglerVisual.gd")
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
var _hotspot_actors: Array[Node3D] = []
var _hotspot_targets: Array[Vector3] = []
var _hotspot_radii: Array[float] = []
var _hotspot_pulse_t: float = 0.0
var _frenzy_remaining: float = 0.0
var _offline_drift_t: float = 0.0
var _rain_particles: CPUParticles3D
var _active_weather: String = "clear"
var _active_time_of_day: String = "day"
var _sky_material: ShaderMaterial
var _night_floodlights: Array[OmniLight3D] = []
var _local_lapak_lamp: OmniLight3D
var _night_lamp_bulbs: Array[MeshInstance3D] = []
var _lamp_bulb_mat: StandardMaterial3D
var _sway_foliage: Array[Node3D] = []
var _aerator_wheels: Array[Node3D] = []
var _flag_cloth_mats: Array[ShaderMaterial] = []
var _venue_staff_anims: Array[AnimationPlayer] = []
var _venue_variant_root: Node3D = null
var _active_venue_style: String = ""
var _main_banner_lbls: Array[Label3D] = []
var _main_banner_default: String = "GALATAMA LELE\nPIALA KOTA JAKARTA"
var _wind_strength_mps: float = 1.8
var _sway_clock: float = 0.0
var _env_night_cur: float = 0.0
var _env_night_tgt: float = 0.0
var _env_dusk_cur: float = 0.0
var _env_dusk_tgt: float = 0.0
var _env_rain_cur: float = 0.0
var _env_rain_tgt: float = 0.0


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
	_build_arena_solid_colliders()
	_build_hotspot_surface_clues_and_rain()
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
	AudioManager.set_pond_ambience_active(true)


func register_water_splash(world_pos: Vector3, strength: float = 1.0) -> void:
	_ripples[_ripple_slot] = Vector4(world_pos.x, world_pos.z, 0.0, clampf(strength, 0.3, 1.5))
	_ripple_slot = (_ripple_slot + 1) % 8
	if fish_visuals != null:
		fish_visuals.trigger_water_splash(world_pos, strength)


func update_pond_wind(wind_dir: Vector2, wind_speed_mps: float, turbidity_val: float) -> void:
	_wind_strength_mps = clampf(wind_speed_mps, 0.3, 5.5)
	for fmat in _flag_cloth_mats:
		if fmat != null:
			fmat.set_shader_parameter("wind_speed", _wind_strength_mps)
	if water_material == null:
		return
	water_material.set_shader_parameter("wind_direction", wind_dir)
	water_material.set_shader_parameter("wind_speed", _wind_strength_mps)
	water_material.set_shader_parameter("turbidity", clampf(turbidity_val + 0.30, 0.35, 0.92))


func trigger_feeding_frenzy(duration_sec: float = 45.0) -> void:
	_frenzy_remaining = maxf(_frenzy_remaining, duration_sec)
	# Immediately kick off lively surface ripples at all active fish hotspots
	for act in _hotspot_actors:
		if is_instance_valid(act) and act.visible:
			_ripples[_ripple_slot] = Vector4(act.position.x, act.position.z, 0.0, 0.78)
			_ripple_slot = (_ripple_slot + 1) % 8


func trigger_staff_babon_applause() -> void:
	for ap in _venue_staff_anims:
		if is_instance_valid(ap) and ap.has_animation("npc_spectator_clap"):
			ap.play("npc_spectator_clap", 0.18)
			get_tree().create_timer(3.2).timeout.connect(func():
				if is_instance_valid(ap):
					var back := "npc_warung_sip" if ap.has_meta("is_warung") and ap.has_animation("npc_warung_sip") else "idle_standing"
					ap.play(back, 0.25)
			)


func apply_pond_atmosphere(conditions: Dictionary, surface_clues: Array) -> void:
	var w: String = String(conditions.get("weather", "clear"))
	var tod: String = String(conditions.get("time_of_day", "day"))
	if tod.is_empty():
		tod = "day"
	var env_dirty := (w != _active_weather) or (tod != _active_time_of_day)
	_active_weather = w
	_active_time_of_day = tod

	if env_dirty:
		var is_night := (tod == "night")
		var is_dusk := (tod == "dusk")
		_env_night_tgt = 1.0 if is_night else 0.0
		_env_dusk_tgt = 1.0 if is_dusk else 0.0
		_env_rain_tgt = 0.78 if w == "light_rain" else 0.0
		if DisplayServer.get_name() == "headless":
			_env_night_cur = _env_night_tgt
			_env_dusk_cur = _env_dusk_tgt
			_env_rain_cur = _env_rain_tgt
		AudioManager.set_night_ambience(is_night)
		if AudioManager.has_method("set_rain_ambience"):
			AudioManager.set_rain_ambience(_env_rain_tgt)
		if _rain_particles != null:
			_rain_particles.emitting = (w == "light_rain")
		_apply_blended_atmosphere_lighting()

		# Sync Starlight phosphor sticks on local & remote rigs!
		RoomManager.sync_starlight_for_time_of_day(is_night or is_dusk)

	for idx in range(_hotspot_actors.size()):
		if idx < surface_clues.size() and typeof(surface_clues[idx]) == TYPE_DICTIONARY:
			var clue: Dictionary = surface_clues[idx]
			_hotspot_targets[idx] = Vector3(float(clue.get("x", 0.0)), 0.015, float(clue.get("z", 0.0)))
			_hotspot_radii[idx] = clampf(float(clue.get("radius_m", 3.2)), 1.8, 5.5)
			_hotspot_actors[idx].visible = true
		else:
			_hotspot_actors[idx].visible = false


func _apply_blended_atmosphere_lighting() -> void:
	var n_f := _env_night_cur
	var d_f := _env_dusk_cur
	var r_f := _env_rain_cur
	var water_n := clampf(n_f + d_f * 0.32, 0.0, 1.0)
	if water_material != null:
		water_material.set_shader_parameter("rain_intensity", r_f)
		water_material.set_shader_parameter("night_factor", water_n)
	if _sky_material != null:
		_sky_material.set_shader_parameter("night_factor", n_f)
		_sky_material.set_shader_parameter("dusk_factor", d_f)

	var fl_level := clampf(n_f + d_f * 0.55, 0.0, 1.0)
	var max_lights := 4
	if GraphicsSettingsManager != null:
		match GraphicsSettingsManager.current_preset:
			GraphicsSettingsManager.Preset.LOW:
				max_lights = 2
			GraphicsSettingsManager.Preset.HIGH:
				max_lights = 6
			_:
				max_lights = 4
	var active_fl := 0
	var stride := maxi(1, int(ceil(float(_night_floodlights.size()) / float(maxi(1, max_lights)))))
	for i in range(_night_floodlights.size()):
		var fl := _night_floodlights[i]
		var allow := fl_level > 0.04 and (i % stride == 0) and active_fl < max_lights
		fl.visible = allow
		if allow:
			active_fl += 1
			fl.omni_range = 20.0 if max_lights <= 4 else 17.5
			fl.light_energy = lerpf(0.0, 2.35 if max_lights <= 4 else 2.10, fl_level)
	if _lamp_bulb_mat != null:
		_lamp_bulb_mat.emission_energy_multiplier = lerpf(0.15, 3.6, fl_level)
	if _local_lapak_lamp != null:
		_local_lapak_lamp.visible = fl_level > 0.04
		_local_lapak_lamp.light_energy = lerpf(0.0, 2.85, fl_level)
		var st_id := maxi(1, RoomManager.local_station_id) if RoomManager != null else 13
		var st_pos := RoomManager.get_station_world_position(st_id) if RoomManager != null else Vector3(0.0, 0.0, -12.6)
		var st_yaw := RoomManager.get_station_yaw(st_id) if RoomManager != null else 0.0
		_local_lapak_lamp.global_position = st_pos + Vector3(0.0, 2.85, -0.35).rotated(Vector3.UP, st_yaw)

	if sun_light != null and world_environment != null and world_environment.environment != null:
		var day_energy := 0.62 if _active_weather == "light_rain" else (0.78 if _active_weather == "overcast" else 1.05)
		var day_amb_e := 0.96 if _active_weather == "light_rain" else (1.06 if _active_weather == "overcast" else 1.18)
		var day_fog_d := 0.0038 if _active_weather == "light_rain" else (0.0024 if _active_weather == "overcast" else 0.0014)

		# Clear, atmospheric illuminated Night Galatama lighting so characters & gear stay 100% readable!
		var sc := Color(1.0, 0.96, 0.88).lerp(Color(1.0, 0.64, 0.36), d_f).lerp(Color(0.68, 0.78, 0.98), n_f)
		var se := lerpf(lerpf(day_energy, 0.74, d_f), 0.48, n_f)
		var ac := Color("#fce4c7").lerp(Color(0.96, 0.72, 0.54), d_f).lerp(Color(0.36, 0.45, 0.62), n_f)
		var ae := lerpf(lerpf(day_amb_e, 0.94, d_f), 0.92, n_f)
		var fc := Color(0.76, 0.83, 0.82).lerp(Color(0.72, 0.54, 0.44), d_f).lerp(Color(0.10, 0.14, 0.22), n_f)
		var fd := lerpf(lerpf(day_fog_d, 0.0020, d_f), 0.0018, n_f)
		sun_light.rotation_degrees.x = lerpf(lerpf(-46.0, -18.0, d_f), -44.0, n_f)
		sun_light.light_color = sc
		sun_light.light_energy = se
		world_environment.environment.ambient_light_color = ac
		world_environment.environment.ambient_light_energy = ae
		world_environment.environment.fog_light_color = fc
		world_environment.environment.fog_density = fd


func _process(delta: float) -> void:
	if water_material == null:
		return
	var needs_env := (absf(_env_night_cur - _env_night_tgt) > 0.002) or (absf(_env_dusk_cur - _env_dusk_tgt) > 0.002) or (absf(_env_rain_cur - _env_rain_tgt) > 0.002)
	if needs_env:
		var env_step := minf(1.0, delta * 2.2)
		_env_night_cur = lerpf(_env_night_cur, _env_night_tgt, env_step)
		_env_dusk_cur = lerpf(_env_dusk_cur, _env_dusk_tgt, env_step)
		_env_rain_cur = lerpf(_env_rain_cur, _env_rain_tgt, env_step)
		_apply_blended_atmosphere_lighting()

	for aw in _aerator_wheels:
		if is_instance_valid(aw):
			aw.rotation.x = fmod(aw.rotation.x + delta * 5.6, TAU)

	_sway_clock += delta * (1.2 + _wind_strength_mps * 0.35)
	var sway_amp := clampf(0.012 + _wind_strength_mps * 0.006, 0.012, 0.045)
	for fi in range(_sway_foliage.size()):
		var fnode := _sway_foliage[fi]
		if is_instance_valid(fnode):
			fnode.rotation.z = sin(_sway_clock + float(fi) * 0.85) * sway_amp
			fnode.rotation.x = cos(_sway_clock * 0.78 + float(fi) * 1.12) * sway_amp * 0.55
	for i in range(8):
		var r: Vector4 = _ripples[i]
		if r.w > 0.001 and r.z < 4.0:
			r.z += delta
			_ripples[i] = r

	# Offline singleplayer practice: drift 4 natural Blukutuk / Klepek hotspots smoothly across the pond!
	if RoomManager.current_mode != RoomManager.GameMode.ONLINE_MULTIPLAYER:
		_offline_drift_t += delta * 0.22
		var offline_pts := [
			Vector3(-12.6 + cos(_offline_drift_t) * 2.2, 0.015, sin(_offline_drift_t * 1.3) * 1.8),
			Vector3(12.4 - cos(_offline_drift_t * 0.9) * 2.1, 0.015, cos(_offline_drift_t * 1.1) * 1.7),
			Vector3(sin(_offline_drift_t * 0.7) * 8.5, 0.015, -4.6 + cos(_offline_drift_t * 0.85) * 1.9),
			Vector3(-3.5 + cos(_offline_drift_t * 0.65) * 7.5, 0.015, 5.2 + sin(_offline_drift_t * 0.95) * 1.8),
		]
		for hi in range(mini(_hotspot_actors.size(), offline_pts.size())):
			_hotspot_targets[hi] = offline_pts[hi]
			_hotspot_radii[hi] = 3.2
			_hotspot_actors[hi].visible = true

	for hi in range(_hotspot_actors.size()):
		var act := _hotspot_actors[hi]
		if act.visible:
			act.position = act.position.lerp(_hotspot_targets[hi], minf(1.0, delta * 2.4))
			var ring_s: float = clampf(_hotspot_radii[hi] * 0.34, 0.75, 1.65)
			act.scale = Vector3(ring_s, 1.0, ring_s)

	# Periodically emit a subtle natural Blukutuk surface ripple from one active fish hotspot (2.5x livelier during Feeding Frenzy!)
	if _frenzy_remaining > 0.0:
		_frenzy_remaining = maxf(0.0, _frenzy_remaining - delta)
	_hotspot_pulse_t += delta
	var pulse_interval := 0.52 if _frenzy_remaining > 0.0 else 1.35
	if _hotspot_pulse_t >= pulse_interval:
		_hotspot_pulse_t = 0.0
		if not _hotspot_actors.is_empty():
			var pick: int = randi() % _hotspot_actors.size()
			if _hotspot_actors[pick].visible:
				var hp: Vector3 = _hotspot_actors[pick].position
				_ripples[_ripple_slot] = Vector4(hp.x, hp.z, 0.0, 0.72 if _frenzy_remaining > 0.0 else 0.42)
				_ripple_slot = (_ripple_slot + 1) % 8

	if _rain_particles != null and _rain_particles.emitting:
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			_rain_particles.global_position = cam.global_position + Vector3(0.0, 7.5, 0.0) - cam.global_transform.basis.z * 7.0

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
	_sky_material = ShaderMaterial.new()
	_sky_material.shader = preload("res://shaders/jawa.gdshader")
	_sky_material.set_shader_parameter("panorama", preload("res://assets/jawa.png"))
	var sky := Sky.new()
	sky.sky_material = _sky_material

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
	# 1. Photorealistic Weathered Concrete Promenade & Outer Ground (world-space triplanar PBR, zero stretching!)
	var concrete_mat := PBRLib.get_pbr_mat("concrete", Color(0.92, 0.91, 0.88), Vector3(0.26, 0.26, 0.26), 0.90, 0.0, 1.10, true, true)

	# Build 4 wide bank slabs around the [-28..28] x [-12..12] water opening (extending 260m to horizon so no floating ground edge ever appears!)
	_add_slab(Vector3(0.0, -0.18, -76.0), Vector3(260.0, 0.36, 128.0), concrete_mat)
	_add_slab(Vector3(0.0, -0.18, 76.0), Vector3(260.0, 0.36, 128.0), concrete_mat)
	_add_slab(Vector3(-79.0, -0.18, 0.0), Vector3(102.0, 0.36, 24.0), concrete_mat)
	_add_slab(Vector3(79.0, -0.18, 0.0), Vector3(102.0, 0.36, 24.0), concrete_mat)

	# Authentic Woven Sundanese Bamboo Empang Perimeter Fence (Pagar Bilik Bambu Keliling Kolam)
	var fence_mat := PBRLib.get_pbr_mat("bamboo", Color(0.84, 0.76, 0.64), Vector3(0.45, 0.45, 0.45), 0.86, 0.0, 1.25, true, true)
	_add_slab(Vector3(0.0, 0.85, -21.2), Vector3(76.0, 1.7, 0.18), fence_mat)
	_add_slab(Vector3(0.0, 0.85, 21.2), Vector3(76.0, 1.7, 0.18), fence_mat)
	_add_slab(Vector3(-37.9, 0.85, 0.0), Vector3(0.18, 1.7, 42.6), fence_mat)
	_add_slab(Vector3(37.9, 0.85, 0.0), Vector3(0.18, 1.7, 42.6), fence_mat)

	# Submerged pond mud floor & wet moss-stained concrete retaining walls (-1.35m deep!)
	var mud_mat := StandardMaterial3D.new()
	mud_mat.albedo_color = Color(0.11, 0.13, 0.08)
	mud_mat.roughness = 0.98
	_add_slab(Vector3(0.0, -1.35, 0.0), Vector3(56.4, 0.20, 24.4), mud_mat)

	var wall_mat := PBRLib.get_pbr_mat("moss_curb", Color(0.84, 0.88, 0.80), Vector3(0.50, 0.50, 0.50), 0.82, 0.0, 1.25, true, true)
	_add_slab(Vector3(0.0, -0.58, -12.12), Vector3(56.6, 1.50, 0.28), wall_mat)
	_add_slab(Vector3(0.0, -0.58, 12.12), Vector3(56.6, 1.50, 0.28), wall_mat)
	_add_slab(Vector3(-28.12, -0.58, 0.0), Vector3(0.28, 1.50, 24.5), wall_mat)
	_add_slab(Vector3(28.12, -0.58, 0.0), Vector3(0.28, 1.50, 24.5), wall_mat)

	# Raised weathered damp concrete pond coping / curb lip with authentic mossy algae stains!
	var curb_mat := PBRLib.get_pbr_mat("moss_curb", Color(0.96, 0.96, 0.92), Vector3(0.45, 0.45, 0.45), 0.78, 0.0, 1.20, true, true)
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
	water_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water_inst.position = Vector3(0.0, -0.04, 0.0)
	add_child(water_inst)


func _add_slab(pos: Vector3, sz: Vector3, mat: Material, cast_shadows: bool = false) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = sz
	b.material = mat
	mi.mesh = b
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	add_child(mi)


func _build_50_authentic_lapak_stalls() -> void:
	var stalls_root := Node3D.new()
	stalls_root.name = "LapakStalls50"
	add_child(stalls_root)

	var badge_mesh := BoxMesh.new()
	badge_mesh.size = Vector3(0.24, 0.028, 0.028)
	var curb_plate_mesh := BoxMesh.new()
	curb_plate_mesh.size = Vector3(0.24, 0.145, 0.024)
	var curb_plate_mat := StandardMaterial3D.new()
	curb_plate_mat.albedo_color = Color(0.92, 0.91, 0.87)
	curb_plate_mat.roughness = 0.72

	# Continuous open-backed corrugated Galatama spectator/rain canopy behind both North & South lapak rows
	# Raised to Y = 3.85m so seated over-the-shoulder cameras stay completely clear beneath the awning!
	_build_bank_shelter_roof(stalls_root, -15.2, 0.08)
	_build_bank_shelter_roof(stalls_root, 15.2, -0.08)

	# Extract shared Lapak Mesh once and GPU-instance all 50 stations via a single MultiMeshInstance3D!
	var proto_lapak := LapakScene.instantiate() as Node3D
	var lapak_mesh: Mesh = null
	var lapak_local_xf := Transform3D.IDENTITY
	for c in proto_lapak.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi != null and mi.mesh != null:
			lapak_mesh = mi.mesh
			lapak_local_xf = mi.transform
			break
	proto_lapak.free()

	var lapak_mm: MultiMesh = null
	if lapak_mesh != null:
		lapak_mm = MultiMesh.new()
		lapak_mm.transform_format = MultiMesh.TRANSFORM_3D
		var surfaces := lapak_mesh.duplicate() as Mesh
		PBRLib.apply_pbr_to_mesh(surfaces)
		lapak_mm.mesh = surfaces
		lapak_mm.instance_count = 50
		var lapak_mmi := MultiMeshInstance3D.new()
		lapak_mmi.name = "LapakStallsMultiMesh50"
		lapak_mmi.multimesh = lapak_mm
		stalls_root.add_child(lapak_mmi)

	curb_plate_mesh.material = curb_plate_mat
	var plates := MultiMesh.new()
	plates.transform_format = MultiMesh.TRANSFORM_3D
	plates.mesh = curb_plate_mesh
	plates.instance_count = 50
	var plate_group := MultiMeshInstance3D.new()
	plate_group.multimesh = plates
	plate_group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stalls_root.add_child(plate_group)

	# GPU-instanced soft Ambient Occlusion Contact Shadows under all 50 lapak chairs & tackle buckets!
	var ao_grad := GradientTexture2D.new()
	ao_grad.width = 64
	ao_grad.height = 64
	ao_grad.fill = GradientTexture2D.FILL_RADIAL
	ao_grad.fill_from = Vector2(0.5, 0.5)
	ao_grad.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(0.03, 0.04, 0.03, 0.58), Color(0.03, 0.04, 0.03, 0.26), Color(0.03, 0.04, 0.03, 0.0)])
	ao_grad.gradient = g
	var ao_mat := StandardMaterial3D.new()
	ao_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ao_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ao_mat.albedo_texture = ao_grad
	var ao_quad := PlaneMesh.new()
	ao_quad.size = Vector2(1.0, 1.0)
	ao_quad.material = ao_mat
	var ao_mm := MultiMesh.new()
	ao_mm.transform_format = MultiMesh.TRANSFORM_3D
	ao_mm.mesh = ao_quad
	ao_mm.instance_count = 100
	var ao_mmi := MultiMeshInstance3D.new()
	ao_mmi.name = "LapakContactShadowsMultiMesh50"
	ao_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ao_mmi.multimesh = ao_mm
	stalls_root.add_child(ao_mmi)

	for st_id in range(1, 51):
		var st_pos := RoomManager.get_station_world_position(st_id)
		var st_yaw := RoomManager.get_station_yaw(st_id)
		var st_xf := Transform3D(Basis(Vector3.UP, st_yaw), st_pos)

		if lapak_mm != null:
			lapak_mm.set_instance_transform(st_id - 1, st_xf * lapak_local_xf)
		var chair_ao_pos := st_pos + Vector3(0.0, 0.014, -0.05).rotated(Vector3.UP, st_yaw)
		var bucket_ao_pos := st_pos + Vector3(0.46, 0.014, 0.42).rotated(Vector3.UP, st_yaw)
		ao_mm.set_instance_transform((st_id - 1) * 2, Transform3D(Basis.from_scale(Vector3(0.95, 1.0, 0.95)), chair_ao_pos))
		ao_mm.set_instance_transform((st_id - 1) * 2 + 1, Transform3D(Basis.from_scale(Vector3(0.62, 1.0, 0.62)), bucket_ao_pos))

		# Place striped Galatama sun umbrellas along the outer promenade lounge (-4.35m behind lapak, well clear of seated angler cameras!)
		if st_id % 6 == 1:
			var umb := UmbrellaScene.instantiate() as Node3D
			var rear_off := Vector3(-1.10, 0.0, -4.35).rotated(Vector3.UP, st_yaw)
			umb.position = st_pos + rear_off
			umb.rotation.y = float(st_id) * 0.7
			PBRLib.apply_pbr_to_node(umb)
			stalls_root.add_child(umb)

		# Authentic Flush Concrete Pond-Curb Number Plate + Slim Top Occupancy Strip (eliminating bulky cube signs on sticks!)
		var plate_local := Vector3(0.28, 0.085, 1.17).rotated(Vector3.UP, st_yaw)
		plates.set_instance_transform(st_id - 1, Transform3D(st_xf.basis, st_pos + plate_local))
		var badge := MeshInstance3D.new()
		badge.mesh = badge_mesh
		badge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		badge.visibility_range_end = 16.0
		badge.material_override = _mat_sign_free
		badge.position = st_pos + Vector3(0.28, 0.165, 1.17).rotated(Vector3.UP, st_yaw)
		badge.rotation.y = st_yaw
		stalls_root.add_child(badge)
		_station_sign_badges[st_id] = badge

		# Crisp dark-navy stenciled lapak number facing the angler & camera (plus water-facing side for opposite bank visibility)
		for side_dir in [-1.0, 1.0]:
			var curb_lbl := Label3D.new()
			curb_lbl.visibility_range_end = 10.0
			curb_lbl.text = "%d" % st_id
			curb_lbl.font_size = 28
			curb_lbl.outline_size = 3
			curb_lbl.modulate = Color(0.10, 0.13, 0.17)
			curb_lbl.outline_modulate = Color(0.94, 0.93, 0.90)
			curb_lbl.position = st_pos + Vector3(0.28, 0.082, 1.17 + side_dir * 0.015).rotated(Vector3.UP, st_yaw)
			curb_lbl.rotation.y = st_yaw + (PI if side_dir < 0.0 else 0.0)
			stalls_root.add_child(curb_lbl)


func _build_bank_shelter_roof(parent: Node3D, z_center: float, tilt_rad: float) -> void:
	var roof_mat := PBRLib.get_pbr_mat("roof", Color(0.95, 0.92, 0.90), Vector3(0.42, 0.42, 0.42), 0.64, 0.18, 1.35, true, true)

	var post_mat := PBRLib.get_pbr_mat("metal", Color(0.28, 0.34, 0.38), Vector3(1.5, 1.5, 1.5), 0.45, 0.58, 0.65, true, false)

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
	post_cyl.radial_segments = 10
	post_cyl.rings = 1
	post_cyl.material = post_mat
	if _lamp_bulb_mat == null:
		_lamp_bulb_mat = StandardMaterial3D.new()
		_lamp_bulb_mat.albedo_color = Color(1.0, 0.93, 0.75)
		_lamp_bulb_mat.emission_enabled = true
		_lamp_bulb_mat.emission = Color(1.0, 0.84, 0.46)
		_lamp_bulb_mat.emission_energy_multiplier = 0.15

	var bulb_box := BoxMesh.new()
	bulb_box.size = Vector3(0.62, 0.08, 0.18)
	bulb_box.material = _lamp_bulb_mat

	for px in range(-27, 28, 9):
		var post := MeshInstance3D.new()
		post.mesh = post_cyl
		post.position = Vector3(float(px), 1.92, z_center + (0.95 if z_center > 0 else -0.95))
		parent.add_child(post)

		# Under-eaves Stadium LED Tube Floodlight Fixture + Night OmniLight3D illuminating lapak & pond edge!
		var lamp_z: float = z_center - signf(z_center) * 1.82
		var bulb_mi := MeshInstance3D.new()
		bulb_mi.mesh = bulb_box
		bulb_mi.position = Vector3(float(px), 3.44, lamp_z)
		parent.add_child(bulb_mi)
		_night_lamp_bulbs.append(bulb_mi)

		if absi(px) <= 18:
			var fl := OmniLight3D.new()
			fl.position = Vector3(float(px), 3.25, lamp_z - signf(z_center) * 0.65)
			fl.light_color = Color(1.0, 0.88, 0.64)
			fl.light_energy = 1.65
			fl.omni_range = 14.5
			fl.omni_attenuation = 1.25
			fl.shadow_enabled = false
			fl.visible = false
			parent.add_child(fl)
			_night_floodlights.append(fl)
	if _local_lapak_lamp == null:
		_local_lapak_lamp = OmniLight3D.new()
		_local_lapak_lamp.light_color = Color(1.0, 0.93, 0.78)
		_local_lapak_lamp.light_energy = 0.0
		_local_lapak_lamp.omni_range = 10.5
		_local_lapak_lamp.omni_attenuation = 1.10
		_local_lapak_lamp.shadow_enabled = false
		_local_lapak_lamp.visible = false
		add_child(_local_lapak_lamp)


func _populate_indonesian_venue_details() -> void:
	# 1. Floating Pond Paddlewheel Aerators (Kincir Air Empang) with real spinning GLB PaddleWheelL/R + water spray!
	for aer_pos in [Vector3(-13.5, -0.04, 0.0), Vector3(13.5, -0.04, 0.0)]:
		var aer := AeratorScene.instantiate() as Node3D
		aer.position = aer_pos
		detail_props_root.add_child(aer)
		for side_pair in [[-1, "PaddleWheelL"], [1, "PaddleWheelR"]]:
			var side: int = int(side_pair[0])
			var wnode := aer.find_child(String(side_pair[1]), true, false) as Node3D
			if wnode != null:
				_aerator_wheels.append(wnode)
			var spray := preload("res://scripts/fishing/WaterSpray.gd").new()
			spray.position = Vector3(side * 0.42, 0.15, 0.22)
			aer.add_child(spray)
			spray.configure(true)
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
	# Wide crisp proportions so typography has generous margin inside the double gold border & flanking medallions!
	_build_stadium_banner(Vector3(2.2, 4.10, 12.95), PI, Vector2(10.6, 2.45), Color(0.09, 0.19, 0.42), Color(1.0, 0.90, 0.36),
		"GALATAMA LELE\nPIALA KOTA JAKARTA", 78)
	_build_stadium_banner(Vector3(-9.4, 3.92, 12.95), PI, Vector2(8.8, 2.15), Color(0.09, 0.11, 0.14), Color(1.0, 0.84, 0.26),
		"Mancing Sportif\nRaih Prestasi!", 72)
	_build_stadium_banner(Vector3(-2.2, 4.10, -12.95), 0.0, Vector2(10.6, 2.45), Color(0.09, 0.19, 0.42), Color(1.0, 0.90, 0.36),
		"GALATAMA LELE\nPIALA KOTA JAKARTA", 78)
	_build_stadium_banner(Vector3(9.4, 3.92, -12.95), 0.0, Vector2(8.8, 2.15), Color(0.09, 0.11, 0.14), Color(1.0, 0.84, 0.26),
		"Mancing Sportif\nRaih Prestasi!", 72)

	for flag_pos in [Vector3(6.2, 0.0, 15.4), Vector3(16.5, 0.0, 15.4), Vector3(-6.2, 0.0, -15.4), Vector3(-16.5, 0.0, -15.4)]:
		var flg := FlagScene.instantiate() as Node3D
		flg.position = flag_pos
		var fcloth := flg.find_child("FlagCloth", true, false) as MeshInstance3D
		if fcloth != null and fcloth.mesh != null:
			for si in range(fcloth.mesh.get_surface_count()):
				var bm := fcloth.mesh.surface_get_material(si)
				var fmat := ShaderMaterial.new()
				fmat.shader = ClothWindShader
				fmat.set_shader_parameter("wind_speed", _wind_strength_mps)
				if bm != null and "Merah" in bm.resource_name:
					fmat.set_shader_parameter("albedo_tint", Color(0.86, 0.10, 0.10))
				else:
					fmat.set_shader_parameter("albedo_tint", Color(0.96, 0.96, 0.96))
				fcloth.set_surface_override_material(si, fmat)
				_flag_cloth_mats.append(fmat)
		detail_props_root.add_child(flg)

	var banner_specs := [
		[Vector3(-29.2, 0.0, 0.0), PI * 0.5, "WAJIB SAH KAIL DI MULUT\nFOUL HOOK TIDAK DIHITUNG", Color(0.12, 0.24, 0.20), Color(0.98, 0.84, 0.26)],
		[Vector3(29.2, 0.0, 0.0), -PI * 0.5, "RACIK OPLOSAN TERBAIKMU\nJUNJUNG SPORTIVITAS", Color(0.14, 0.18, 0.34), Color(0.98, 0.82, 0.24)],
	]
	for bs in banner_specs:
		var bnode := BannerScene.instantiate() as Node3D
		bnode.position = bs[0]
		bnode.rotation.y = bs[1]
		var graphic_mat := StandardMaterial3D.new()
		graphic_mat.albedo_texture = _create_banner_graphic_texture(bs[3], bs[4], true)
		graphic_mat.roughness = 0.56
		for c in bnode.find_children("*", "MeshInstance3D", true, false):
			var mi := c as MeshInstance3D
			if mi != null and mi.mesh != null and mi.mesh.get_surface_count() >= 2:
				mi.set_surface_override_material(1, graphic_mat)
		detail_props_root.add_child(bnode)
		var blbl := Label3D.new()
		blbl.text = bs[2]
		blbl.font_size = 28
		blbl.pixel_size = 0.0040
		blbl.outline_size = 8
		blbl.double_sided = false
		blbl.modulate = bs[4]
		blbl.position = bs[0] + Vector3(0.0, 1.56, 0.0) + Vector3(0.0, 0.0, 0.11).rotated(Vector3.UP, bs[1])
		blbl.rotation.y = bs[1]
		detail_props_root.add_child(blbl)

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
		_sway_foliage.append(ban)

	for p_cfg in [
		[Vector3(-34.5, 0.0, 21.0), 0.4, 1.05],
		[Vector3(-24.0, 0.0, 25.5), 1.8, 1.15],
		[Vector3(24.5, 0.0, 25.0), 2.6, 1.10],
		[Vector3(35.0, 0.0, 20.5), 0.9, 1.00],
		[Vector3(-34.0, 0.0, -21.5), 2.1, 1.08],
		[Vector3(34.5, 0.0, -21.0), 3.0, 1.12],
	]:
		var palm := CoconutPalmScene.instantiate() as Node3D
		palm.position = p_cfg[0]
		palm.rotation.y = p_cfg[1]
		palm.scale = Vector3.ONE * float(p_cfg[2])
		detail_props_root.add_child(palm)
		_sway_foliage.append(palm)

	for t_pos in [Vector3(-42.5, 0.0, -4.0), Vector3(42.5, 0.0, 2.5), Vector3(-12.0, 0.0, 27.5), Vector3(12.5, 0.0, 27.5)]:
		var shade := ShadeTreeScene.instantiate() as Node3D
		shade.position = t_pos
		shade.rotation.y = t_pos.x * 0.3
		detail_props_root.add_child(shade)
		_sway_foliage.append(shade)

	# Apply cached photorealistic PBR Albedo + NormalMap textures across ALL 11 background venue props,
	# including shade trees, palms, banana clusters, warung kopi, saung bambu, toren air, aerators & motorbikes!
	PBRLib.apply_pbr_to_node(detail_props_root)

	# 8. Decorative Non-Competitor Venue Staff (Petugas Umbul / Penjaga Warung)
	# Strictly outside player lapak slots (#1-#50) and well clear of Warung/Banner meshes (zero clipping!).
	_spawn_decorative_venue_staff(Vector3(-31.1, 0.0, -9.9), PI * 0.36, "Pak Ujang (Warung Kopi)", "angler_emerald_subang", "short", "sawo_matang", true)
	_spawn_decorative_venue_staff(Vector3(-29.7, 0.0, -4.8), PI * 0.5, "Kang Dedi (Panitia Timbang)", "angler_navy_pro", "side_part", "kuning_langsat", false)


func _add_venue_sign(pos: Vector3, text_str: String, col: Color, fsize: int = 24) -> void:
	var lbl := Label3D.new()
	lbl.text = text_str
	lbl.font_size = fsize
	lbl.outline_size = 8
	lbl.modulate = col
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position = pos
	detail_props_root.add_child(lbl)


func _build_arena_solid_colliders() -> void:
	var body := StaticBody3D.new()
	body.name = "ArenaSolidColliders"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)

	# 1. Pond water basin + curb wall (impossible to walk into water)
	var basin := StaticBody3D.new()
	basin.collision_layer = 4
	basin.collision_mask = 0
	add_child(basin)
	_add_box_collider(basin, Vector3(0.0, 1.0, 0.0), Vector3(56.8, 2.6, 24.8), 0.0)
	var roofs := StaticBody3D.new()
	roofs.collision_layer = 8
	roofs.collision_mask = 0
	add_child(roofs)
	for bank in [-1.0, 1.0]:
		_add_box_collider(roofs, Vector3(0.0, 3.85, bank * 15.2), Vector3(56.5, 0.95, 4.2), 0.0)

	# 2. Four bamboo perimeter fence walls
	_add_box_collider(body, Vector3(0.0, 1.2, -21.2), Vector3(76.4, 2.8, 0.45), 0.0)
	_add_box_collider(body, Vector3(0.0, 1.2, 21.2), Vector3(76.4, 2.8, 0.45), 0.0)
	_add_box_collider(body, Vector3(-37.9, 1.2, 0.0), Vector3(0.45, 2.8, 43.0), 0.0)
	_add_box_collider(body, Vector3(37.9, 1.2, 0.0), Vector3(0.45, 2.8, 43.0), 0.0)

	# 3. All 50 Lapak station stalls (chair + rod holder + bucket + bait bowl + tackle bag)
	# Leaves clean walkway clearance behind z=+/-14.8 for standing up and strolling between lapak rows!
	for st_id in range(1, 51):
		var st_pos := RoomManager.get_station_world_position(st_id)
		var st_yaw := RoomManager.get_station_yaw(st_id)
		var local_off := Vector3(0.0, 0.62, 0.12).rotated(Vector3.UP, st_yaw)
		_add_box_collider(body, st_pos + local_off, Vector3(1.52, 1.25, 1.68), st_yaw)
		if st_id % 6 == 1:
			var umb_pos := st_pos + Vector3(-1.10, 1.25, -4.35).rotated(Vector3.UP, st_yaw)
			_add_cyl_collider(body, umb_pos, 0.22, 2.5)

	# 4. Shelter roof steel posts (North & South rows)
	for z_center in [-15.2, 15.2]:
		var post_z: float = z_center + (0.95 if z_center > 0.0 else -0.95)
		for px in range(-27, 28, 9):
			_add_cyl_collider(body, Vector3(float(px), 1.92, post_z), 0.13, 3.85)

	# 5. Warung Kopi & Kantin Umpan booths
	_add_box_collider(body, Vector3(-33.8, 1.5, -11.2) + Vector3(0.0, 0.0, 0.10).rotated(Vector3.UP, PI * 0.36), Vector3(4.6, 3.0, 3.4), PI * 0.36)
	_add_box_collider(body, Vector3(32.5, 1.5, 9.0) + Vector3(0.0, 0.0, 0.10).rotated(Vector3.UP, -PI * 0.5), Vector3(4.6, 3.0, 3.4), -PI * 0.5)

	# 6. Four Saung Bambu Sunda gazebos
	for s_cfg in [
		[Vector3(-32.5, 1.5, 6.5), PI * 0.5],
		[Vector3(32.5, 1.5, -7.5), -PI * 0.5],
		[Vector3(-14.0, 1.5, -18.6), 0.0],
		[Vector3(14.0, 1.5, 18.6), PI],
	]:
		_add_box_collider(body, s_cfg[0], Vector3(4.5, 3.0, 4.5), float(s_cfg[1]))

	# 7. Orange Toren Air tower
	_add_box_collider(body, Vector3(-33.5, 2.0, 15.2), Vector3(1.5, 4.0, 1.5), 0.0)

	# 8. Standing tournament banner frames
	_add_box_collider(body, Vector3(-29.2, 1.2, 0.0), Vector3(4.2, 2.4, 0.45), PI * 0.5)
	_add_box_collider(body, Vector3(29.2, 1.2, 0.0), Vector3(4.2, 2.4, 0.45), -PI * 0.5)

	# 9. Four flagpoles
	for flag_pos in [Vector3(6.2, 2.0, 15.4), Vector3(16.5, 2.0, 15.4), Vector3(-6.2, 2.0, -15.4), Vector3(-16.5, 2.0, -15.4)]:
		_add_cyl_collider(body, flag_pos, 0.16, 4.0)

	# 10. Parked motorbikes
	var bike_origin := Vector3(32.0, 0.0, -15.5)
	for bi in range(4):
		var bpos := bike_origin + Vector3(float(bi) * 0.98 - 1.45, 0.60, 0.0)
		_add_box_collider(body, bpos, Vector3(0.76, 1.2, 1.72), 0.24 + float(bi % 2) * 0.06)

	# 11. Banana clusters & coconut palm trunks inside walkable venue
	for b_pos in [
		Vector3(-30.5, 1.3, -16.8), Vector3(-18.5, 1.3, -18.8), Vector3(19.0, 1.3, -18.8),
		Vector3(-19.0, 1.3, 18.8), Vector3(18.5, 1.3, 18.8), Vector3(30.5, 1.3, 16.5),
		Vector3(-35.2, 1.3, 11.5), Vector3(35.2, 1.3, -11.0),
	]:
		_add_cyl_collider(body, b_pos, 0.72, 2.6)
	for p_pos in [
		Vector3(-34.5, 2.0, 21.0), Vector3(35.0, 2.0, 20.5),
		Vector3(-34.0, 2.0, -21.5), Vector3(34.5, 2.0, -21.0),
	]:
		_add_cyl_collider(body, p_pos, 0.44, 4.0)

	# 12. Decorative venue staff (Pak Ujang & Kang Dedi) — synced with visual positions
	_add_cyl_collider(body, Vector3(-31.1, 0.92, -9.9), 0.38, 1.85)
	_add_cyl_collider(body, Vector3(-29.7, 0.92, -4.8), 0.38, 1.85)


func _add_box_collider(parent: StaticBody3D, pos: Vector3, sz: Vector3, yaw: float) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = sz
	cs.shape = sh
	cs.position = pos
	cs.rotation.y = yaw
	parent.add_child(cs)


func _add_cyl_collider(parent: StaticBody3D, pos: Vector3, radius: float, height: float) -> void:
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = radius
	sh.height = height
	cs.shape = sh
	cs.position = pos
	parent.add_child(cs)


func _build_hotspot_surface_clues_and_rain() -> void:
	# Subtle natural Blukutuk (rising mud bubbles) & Klepek (surface boil rings) so observant anglers read live fish hotspots!
	var ring_grad := GradientTexture2D.new()
	ring_grad.width = 96
	ring_grad.height = 96
	ring_grad.fill = GradientTexture2D.FILL_RADIAL
	ring_grad.fill_from = Vector2(0.5, 0.5)
	ring_grad.fill_to = Vector2(1.0, 0.5)
	var rg := Gradient.new()
	rg.offsets = PackedFloat32Array([0.0, 0.45, 0.72, 0.88, 1.0])
	rg.colors = PackedColorArray([
		Color(0.78, 0.86, 0.72, 0.04),
		Color(0.80, 0.88, 0.75, 0.13),
		Color(0.90, 0.96, 0.86, 0.26),
		Color(0.84, 0.92, 0.80, 0.10),
		Color(0.80, 0.88, 0.75, 0.0),
	])
	ring_grad.gradient = rg
	var ring_mat := StandardMaterial3D.new()
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_texture = ring_grad
	var ring_plane := PlaneMesh.new()
	ring_plane.size = Vector2(1.75, 1.75)
	ring_plane.material = ring_mat

	var bub_grad := GradientTexture2D.new()
	bub_grad.width = 32
	bub_grad.height = 32
	bub_grad.fill = GradientTexture2D.FILL_RADIAL
	bub_grad.fill_from = Vector2(0.5, 0.5)
	bub_grad.fill_to = Vector2(1.0, 0.5)
	var bg := Gradient.new()
	bg.offsets = PackedFloat32Array([0.0, 0.65, 0.88, 1.0])
	bg.colors = PackedColorArray([
		Color(0.88, 0.95, 0.90, 0.22),
		Color(0.92, 0.98, 0.94, 0.55),
		Color(0.96, 1.0, 0.98, 0.68),
		Color(0.90, 0.96, 0.92, 0.0),
	])
	bub_grad.gradient = bg
	var bub_mat := StandardMaterial3D.new()
	bub_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bub_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bub_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bub_mat.albedo_texture = bub_grad
	var bub_quad := QuadMesh.new()
	bub_quad.size = Vector2(0.085, 0.085)
	bub_quad.material = bub_mat

	var init_spots := [
		Vector3(-12.8, 0.015, 0.5),
		Vector3(12.8, 0.015, -0.5),
		Vector3(0.0, 0.015, -4.5),
		Vector3(-4.0, 0.015, 5.0),
	]
	for i in range(4):
		var root := Node3D.new()
		root.position = init_spots[i]
		add_child(root)
		var boil := MeshInstance3D.new()
		boil.mesh = ring_plane
		boil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(boil)

		var bubbles := CPUParticles3D.new()
		bubbles.amount = 14
		bubbles.lifetime = 1.4
		bubbles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		bubbles.emission_sphere_radius = 0.72
		bubbles.direction = Vector3(0.0, 1.0, 0.0)
		bubbles.spread = 22.0
		bubbles.initial_velocity_min = 0.14
		bubbles.initial_velocity_max = 0.34
		bubbles.gravity = Vector3(0.0, 0.08, 0.0)
		bubbles.scale_amount_min = 0.55
		bubbles.scale_amount_max = 1.35
		bubbles.mesh = bub_quad
		bubbles.emitting = true
		root.add_child(bubbles)

		_hotspot_actors.append(root)
		_hotspot_targets.append(init_spots[i])
		_hotspot_radii.append(3.2)

	# Camera-anchored light tropical rain streaks (active only when weather == "light_rain")
	_rain_particles = CPUParticles3D.new()
	_rain_particles.emitting = false
	_rain_particles.amount = 140
	_rain_particles.lifetime = 0.85
	_rain_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain_particles.emission_box_extents = Vector3(11.0, 2.0, 9.0)
	_rain_particles.direction = Vector3(-0.14, -1.0, -0.05)
	_rain_particles.spread = 4.0
	_rain_particles.initial_velocity_min = 10.5
	_rain_particles.initial_velocity_max = 13.5
	_rain_particles.gravity = Vector3(0.0, -6.0, 0.0)
	var rain_mat := StandardMaterial3D.new()
	rain_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rain_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	rain_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rain_mat.albedo_color = Color(0.84, 0.91, 0.98, 0.34)
	var rain_q := QuadMesh.new()
	rain_q.size = Vector2(0.016, 0.38)
	rain_q.material = rain_mat
	_rain_particles.mesh = rain_q
	add_child(_rain_particles)


func _create_banner_graphic_texture(base_col: Color, accent_col: Color, is_primary: bool) -> ImageTexture:
	var w := 512
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var dark_edge := base_col.darkened(0.35)
	var mid_glow := base_col.lightened(0.18)
	for y in range(h):
		var vy: float = float(y) / float(h - 1)
		for x in range(w):
			var vx: float = float(x) / float(w - 1)
			var radial: float = 1.0 - clampf(Vector2((vx - 0.5) * 1.4, (vy - 0.5) * 1.8).length(), 0.0, 1.0)
			var c: Color = dark_edge.lerp(mid_glow, radial * 0.85)
			# Dynamic diagonal tournament speed ribbons on left & right wings
			var diag_l: float = vx * 2.2 + vy * 0.55
			var diag_r: float = (1.0 - vx) * 2.2 + (1.0 - vy) * 0.55
			if (diag_l > 0.24 and diag_l < 0.33) or (diag_r > 0.24 and diag_r < 0.33):
				c = c.lerp(accent_col, 0.42)
			elif (diag_l > 0.36 and diag_l < 0.40) or (diag_r > 0.36 and diag_r < 0.40):
				c = c.lerp(Color(0.88, 0.16, 0.16) if is_primary else accent_col.lightened(0.25), 0.48)
			# Crisp double gold tournament border & hem
			var bx: int = mini(x, w - 1 - x)
			var by: int = mini(y, h - 1 - y)
			if bx < 5 or by < 5:
				c = accent_col.darkened(0.18)
			elif (bx >= 9 and bx <= 11 and by >= 9) or (by >= 9 and by <= 11 and bx >= 9):
				c = accent_col.lerp(c, 0.25)
			# Stylized Golden Catfish / Trophy Medallion crests neatly tucked on outer wings (cx=40 & w-40, zero text overlap!)
			for cx_med in [40.0, float(w - 40)]:
				var md := Vector2(float(x) - cx_med, (float(y) - 64.0) * 1.05).length()
				if md < 25.0 and md > 21.5:
					c = accent_col
				elif md <= 21.5:
					c = c.darkened(0.28)
					var sgn_x: float = 1.0 if cx_med < 256.0 else -1.0
					var lx: float = (float(x) - cx_med) * sgn_x
					var ly: float = float(y) - 64.0
					var fish_curve: float = sin((lx + 14.0) * 0.15) * 3.8
					var body_half: float = clampf(7.2 - absf(lx - 1.5) * 0.36, 1.4, 7.2)
					if lx > -15.0 and lx < 14.0 and absf(ly - fish_curve) < body_half:
						c = accent_col.lightened(0.10)
					if lx >= 11.0 and lx <= 18.0 and (absf(ly - (fish_curve - 3.8 - (lx - 11.0) * 0.45)) < 1.1 or absf(ly - (fish_curve + 3.8 + (lx - 11.0) * 0.45)) < 1.1):
						c = accent_col
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


func _build_stadium_banner(pos: Vector3, yaw: float, sz: Vector2, bg_col: Color, text_col: Color, title_text: String, fsize: int) -> void:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	detail_props_root.add_child(holder)

	var fabric := ShaderMaterial.new()
	fabric.shader = preload("res://shaders/banner_cloth.gdshader")
	fabric.set_shader_parameter("dye", bg_col)
	fabric.set_shader_parameter("graphic_tex", _create_banner_graphic_texture(bg_col, text_col, title_text.begins_with("GALATAMA")))
	fabric.set_shader_parameter("has_graphic", true)
	var cloth := QuadMesh.new()
	cloth.size = sz
	cloth.subdivide_width = 36
	cloth.subdivide_depth = 6
	cloth.material = fabric
	var board := MeshInstance3D.new()
	board.mesh = cloth
	holder.add_child(board)

	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.68, 0.72, 0.75)
	pole_mat.metallic = 0.65
	pole_mat.roughness = 0.34
	var rope_mat := StandardMaterial3D.new()
	rope_mat.albedo_color = Color(0.84, 0.78, 0.62)
	rope_mat.roughness = 0.85

	for side in [-1, 1]:
		var pole := MeshInstance3D.new()
		var tube := CylinderMesh.new()
		tube.top_radius = 0.035
		tube.bottom_radius = 0.045
		tube.height = pos.y + sz.y / 2.0
		tube.material = pole_mat
		pole.mesh = tube
		pole.position = Vector3(side * (sz.x / 2.0 + 0.24), sz.y / 2.0 - tube.height / 2.0, 0.0)
		holder.add_child(pole)
		for edge in [-1, 1]:
			var cord := MeshInstance3D.new()
			var tie := CylinderMesh.new()
			tie.top_radius = 0.012
			tie.bottom_radius = 0.012
			tie.height = 0.27
			tie.material = rope_mat
			cord.mesh = tie
			cord.position = Vector3(side * (sz.x / 2.0 + 0.12), edge * (sz.y / 2.0 - 0.05), 0.0)
			cord.rotation.z = PI / 2.0 + side * edge * 0.15
			holder.add_child(cord)

	var lbl := Label3D.new()
	lbl.text = title_text
	if title_text.begins_with("GALATAMA LELE"):
		_main_banner_lbls.append(lbl)
		_main_banner_default = title_text
	lbl.pixel_size = 0.0064
	lbl.font_size = fsize
	lbl.line_spacing = 8.0
	lbl.outline_size = 12
	lbl.outline_modulate = Color(0.03, 0.06, 0.12)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.modulate = text_col
	lbl.position = Vector3(0.0, 0.02, 0.08)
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
	var captions := {
		"pond_subang": "GALATAMA\nSUBANG JAYA",
		"pond_bogor_vip": "TELAGA BABON\nBOGOR VIP",
		"pond_cikole": "PEMANCINGAN\nCIKOLE ASRI",
		"pond_bekasi": "MASTER MONSTER\nBEKASI",
	}
	var next_caption: String = String(captions.get(pond, _main_banner_default))
	for b_lbl in _main_banner_lbls:
		if is_instance_valid(b_lbl):
			b_lbl.text = next_caption
	var tones := {
		"pond_subang": Color("#ffca84"), "pond_bogor_vip": Color("#e9f5ff"),
		"pond_cikole": Color("#d3e5ff"), "pond_bekasi": Color("#ffb9a0"),
	}
	sun_light.light_color = tones.get(pond, Color("#fff5e0"))
	world_environment.environment.fog_density = 0.009 if pond == "pond_cikole" else (0.0035 if pond == "pond_subang" else 0.0014)
	if water_material != null:
		match pond:
			"pond_cikole":
				# Clear emerald mountain spring water
				water_material.set_shader_parameter("shallow_murky_color", Color(0.16, 0.38, 0.28))
				water_material.set_shader_parameter("mid_turbid_color", Color(0.10, 0.28, 0.22))
				water_material.set_shader_parameter("deep_trench_color", Color(0.04, 0.14, 0.13))
				water_material.set_shader_parameter("turbidity", 0.46)
			"pond_bogor_vip":
				# Deep sapphire-jade trophy lake
				water_material.set_shader_parameter("shallow_murky_color", Color(0.14, 0.34, 0.34))
				water_material.set_shader_parameter("mid_turbid_color", Color(0.08, 0.24, 0.26))
				water_material.set_shader_parameter("deep_trench_color", Color(0.03, 0.12, 0.16))
				water_material.set_shader_parameter("turbidity", 0.54)
			"pond_subang":
				# Warm sunlit golden-olive carp pond
				water_material.set_shader_parameter("shallow_murky_color", Color(0.30, 0.34, 0.14))
				water_material.set_shader_parameter("mid_turbid_color", Color(0.19, 0.27, 0.10))
				water_material.set_shader_parameter("deep_trench_color", Color(0.09, 0.16, 0.06))
				water_material.set_shader_parameter("turbidity", 0.68)
			"pond_bekasi":
				# Dark deep monster catfish/arapaima trench
				water_material.set_shader_parameter("shallow_murky_color", Color(0.22, 0.22, 0.14))
				water_material.set_shader_parameter("mid_turbid_color", Color(0.12, 0.16, 0.11))
				water_material.set_shader_parameter("deep_trench_color", Color(0.04, 0.08, 0.07))
				water_material.set_shader_parameter("turbidity", 0.84)
			_:
				# Classic Jakarta Galatama Lele murky greenish-brown empang
				water_material.set_shader_parameter("shallow_murky_color", Color(0.28, 0.30, 0.12))
				water_material.set_shader_parameter("mid_turbid_color", Color(0.16, 0.25, 0.09))
				water_material.set_shader_parameter("deep_trench_color", Color(0.08, 0.16, 0.06))
				water_material.set_shader_parameter("turbidity", 0.74)
	_rebuild_venue_3d_architecture(pond)
	var texture := sponsor_art.get(pond) as Texture2D
	for face in sponsor_faces:
		face.visible = texture != null
		face.get_meta("fallback").visible = texture == null
		if texture:
			var material := StandardMaterial3D.new()
			material.albedo_texture = texture
			material.roughness = 0.95
			face.material_override = material


func _rebuild_venue_3d_architecture(pond: String) -> void:
	var style := "urban"
	if pond == "pond_cikole":
		style = "cikole_nature"
	elif pond == "pond_subang":
		style = "subang_traditional"
	elif pond == "pond_bogor_vip":
		style = "vip_resort"
	elif pond == "pond_bekasi":
		style = "bekasi_monster"
	if _active_venue_style == style and _venue_variant_root != null:
		return
	_active_venue_style = style
	if _venue_variant_root != null:
		_venue_variant_root.queue_free()
	_venue_variant_root = Node3D.new()
	_venue_variant_root.name = "VenueVariant3D_" + style
	add_child(_venue_variant_root)

	if style == "cikole_nature" or style == "subang_traditional":
		# Lush highland mountain silhouette + warm bamboo lantern posts + conifer pine grove (Cikole / Subang)
		var ridge_mat := StandardMaterial3D.new()
		ridge_mat.albedo_color = Color(0.12, 0.24, 0.16)
		ridge_mat.roughness = 0.96
		for ri in range(7):
			var hill := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 2.0 + float(ri % 3) * 1.4
			cm.bottom_radius = 18.0 + float(ri % 2) * 6.0
			cm.height = 14.0 + float((ri * 5) % 9)
			cm.radial_segments = 8
			hill.mesh = cm
			hill.material_override = ridge_mat
			hill.position = Vector3(-54.0 + float(ri) * 18.0, cm.height * 0.42 - 2.0, 44.0 + float(ri % 2) * 8.0)
			_venue_variant_root.add_child(hill)
		var pine_mat := StandardMaterial3D.new()
		pine_mat.albedo_color = Color(0.10, 0.28, 0.13)
		pine_mat.roughness = 0.92
		var lantern_mat := StandardMaterial3D.new()
		lantern_mat.albedo_color = Color(1.0, 0.82, 0.42)
		lantern_mat.emission_enabled = true
		lantern_mat.emission = Color(1.0, 0.72, 0.28)
		lantern_mat.emission_energy_multiplier = 1.6
		for pi in range(10):
			var px := -26.0 + float(pi) * 5.8
			var pine := MeshInstance3D.new()
			var pm := CylinderMesh.new()
			pm.top_radius = 0.15
			pm.bottom_radius = 1.85
			pm.height = 7.4
			pm.radial_segments = 7
			pine.mesh = pm
			pine.material_override = pine_mat
			pine.position = Vector3(px, 3.7, 22.8 + float(pi % 2) * 2.2)
			_venue_variant_root.add_child(pine)
			if pi % 2 == 0:
				var lan := MeshInstance3D.new()
				var lm := SphereMesh.new()
				lm.radius = 0.22
				lm.height = 0.42
				lan.mesh = lm
				lan.material_override = lantern_mat
				lan.position = Vector3(px, 2.75, -17.2)
				_venue_variant_root.add_child(lan)

		if style == "cikole_nature":
			# Distinct Cikole Nature Basin: Timber boardwalk rim, mossy river boulders & floating water lily pads!
			var wood_mat := StandardMaterial3D.new()
			wood_mat.albedo_color = Color(0.36, 0.23, 0.12)
			wood_mat.roughness = 0.84
			for side_z in [-11.88, 11.88]:
				var deck := MeshInstance3D.new()
				var db := BoxMesh.new()
				db.size = Vector3(56.4, 0.09, 0.92)
				deck.mesh = db
				deck.material_override = wood_mat
				deck.position = Vector3(0.0, 0.46, side_z)
				_venue_variant_root.add_child(deck)
			var rock_mat := StandardMaterial3D.new()
			rock_mat.albedo_color = Color(0.28, 0.31, 0.24)
			rock_mat.roughness = 0.94
			for rp in [Vector3(-25.8, 0.24, -10.8), Vector3(25.8, 0.26, -10.6), Vector3(-25.4, 0.22, 10.6), Vector3(25.6, 0.28, 10.8)]:
				var boulder := MeshInstance3D.new()
				var bs := SphereMesh.new()
				bs.radius = 0.72
				bs.height = 0.92
				bs.radial_segments = 10
				boulder.mesh = bs
				boulder.material_override = rock_mat
				boulder.scale = Vector3(1.25, 0.68, 1.05)
				boulder.position = rp
				_venue_variant_root.add_child(boulder)
			var pad_mat := StandardMaterial3D.new()
			pad_mat.albedo_color = Color(0.14, 0.42, 0.16)
			pad_mat.roughness = 0.62
			var lotus_mat := StandardMaterial3D.new()
			lotus_mat.albedo_color = Color(0.98, 0.56, 0.72)
			lotus_mat.roughness = 0.48
			for lp_pos in [Vector3(-23.5, 0.02, -9.2), Vector3(-22.2, 0.02, -8.5), Vector3(23.2, 0.02, -9.0), Vector3(22.0, 0.02, 8.9), Vector3(-22.8, 0.02, 9.1)]:
				var pad := MeshInstance3D.new()
				var pc := CylinderMesh.new()
				pc.top_radius = 0.44
				pc.bottom_radius = 0.44
				pc.height = 0.025
				pc.radial_segments = 12
				pad.mesh = pc
				pad.material_override = pad_mat
				pad.position = lp_pos
				_venue_variant_root.add_child(pad)
				var fl := MeshInstance3D.new()
				var fs := SphereMesh.new()
				fs.radius = 0.11
				fs.height = 0.12
				fl.mesh = fs
				fl.material_override = lotus_mat
				fl.position = lp_pos + Vector3(0.0, 0.06, 0.0)
				_venue_variant_root.add_child(fl)
		else:
			# Distinct Subang Traditional Basin: Red-brick pond coping & floating bamboo Keramba fish pens!
			var brick_mat := StandardMaterial3D.new()
			brick_mat.albedo_color = Color(0.54, 0.24, 0.16)
			brick_mat.roughness = 0.88
			for side_z in [-11.88, 11.88]:
				var coping := MeshInstance3D.new()
				var cb := BoxMesh.new()
				cb.size = Vector3(56.4, 0.10, 0.78)
				coping.mesh = cb
				coping.material_override = brick_mat
				coping.position = Vector3(0.0, 0.46, side_z)
				_venue_variant_root.add_child(coping)
			var bam_mat := StandardMaterial3D.new()
			bam_mat.albedo_color = Color(0.68, 0.56, 0.28)
			bam_mat.roughness = 0.72
			for kx in [-25.2, 25.2]:
				var keramba := Node3D.new()
				keramba.position = Vector3(kx, 0.08, 0.0)
				_venue_variant_root.add_child(keramba)
				for rail in [[Vector3(0, 0, -1.6), Vector3(2.8, 0.12, 0.12)], [Vector3(0, 0, 1.6), Vector3(2.8, 0.12, 0.12)], [Vector3(-1.4, 0, 0), Vector3(0.12, 0.12, 3.2)], [Vector3(1.4, 0, 0), Vector3(0.12, 0.12, 3.2)]]:
					var bm_i := MeshInstance3D.new()
					var bb := BoxMesh.new()
					bb.size = rail[1]
					bm_i.mesh = bb
					bm_i.material_override = bam_mat
					bm_i.position = rail[0]
					keramba.add_child(bm_i)
	elif style == "vip_resort":
		# VIP Resort Bogor: polished marble rim, gold perimeter pillars & twin glowing turquoise center fountains!
		var marble_mat := StandardMaterial3D.new()
		marble_mat.albedo_color = Color(0.88, 0.85, 0.78)
		marble_mat.roughness = 0.28
		marble_mat.metallic = 0.12
		for side_z in [-11.88, 11.88]:
			var mrim := MeshInstance3D.new()
			var mb := BoxMesh.new()
			mb.size = Vector3(56.6, 0.10, 0.95)
			mrim.mesh = mb
			mrim.material_override = marble_mat
			mrim.position = Vector3(0.0, 0.46, side_z)
			_venue_variant_root.add_child(mrim)
		var gold_mat := StandardMaterial3D.new()
		gold_mat.albedo_color = Color(0.88, 0.72, 0.26)
		gold_mat.metallic = 0.78
		gold_mat.roughness = 0.26
		var glow_mat := StandardMaterial3D.new()
		glow_mat.albedo_color = Color(0.42, 0.94, 0.98)
		glow_mat.emission_enabled = true
		glow_mat.emission = Color(0.28, 0.88, 0.96)
		glow_mat.emission_energy_multiplier = 1.8
		for vi in range(8):
			var vx := -24.5 + float(vi) * 7.0
			for side_z in [-16.6, 16.6]:
				var col := MeshInstance3D.new()
				var cyl := CylinderMesh.new()
				cyl.top_radius = 0.16
				cyl.bottom_radius = 0.20
				cyl.height = 3.2
				col.mesh = cyl
				col.material_override = gold_mat
				col.position = Vector3(vx, 1.6, side_z)
				_venue_variant_root.add_child(col)
				var orb := MeshInstance3D.new()
				var sm := SphereMesh.new()
				sm.radius = 0.22
				orb.mesh = sm
				orb.material_override = glow_mat
				orb.position = Vector3(vx, 3.35, side_z)
				_venue_variant_root.add_child(orb)
		# Twin VIP Center Pond Fountains (2-Tier Marble Basin + Underwater LED Ring + Dynamic Arcing Water Jet Particles!)
		var led_ring_mat := StandardMaterial3D.new()
		led_ring_mat.albedo_color = Color(0.45, 0.96, 1.0)
		led_ring_mat.emission_enabled = true
		led_ring_mat.emission = Color(0.24, 0.90, 0.98)
		led_ring_mat.emission_energy_multiplier = 2.2
		var droplet_mesh := SphereMesh.new()
		droplet_mesh.radius = 0.055
		droplet_mesh.height = 0.11
		droplet_mesh.radial_segments = 6
		droplet_mesh.rings = 4
		var drop_mat := StandardMaterial3D.new()
		drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		drop_mat.albedo_color = Color(0.86, 0.97, 1.0, 0.78)
		drop_mat.emission_enabled = true
		drop_mat.emission = Color(0.35, 0.85, 0.95)
		drop_mat.emission_energy_multiplier = 0.45
		droplet_mesh.material = drop_mat
		for fx in [-12.0, 12.0]:
			var pedestal := MeshInstance3D.new()
			var pcyl := CylinderMesh.new()
			pcyl.top_radius = 0.78
			pcyl.bottom_radius = 0.94
			pcyl.height = 0.34
			pedestal.mesh = pcyl
			pedestal.material_override = marble_mat
			pedestal.position = Vector3(fx, 0.08, 0.0)
			_venue_variant_root.add_child(pedestal)

			var tier2 := MeshInstance3D.new()
			var t2c := CylinderMesh.new()
			t2c.top_radius = 0.34
			t2c.bottom_radius = 0.46
			t2c.height = 0.42
			tier2.mesh = t2c
			tier2.material_override = gold_mat
			tier2.position = Vector3(fx, 0.38, 0.0)
			_venue_variant_root.add_child(tier2)

			var led_ring := MeshInstance3D.new()
			var ltor := TorusMesh.new()
			ltor.inner_radius = 0.62
			ltor.outer_radius = 0.72
			ltor.rings = 20
			ltor.ring_segments = 8
			led_ring.mesh = ltor
			led_ring.material_override = led_ring_mat
			led_ring.position = Vector3(fx, 0.26, 0.0)
			_venue_variant_root.add_child(led_ring)

			var spray := CPUParticles3D.new()
			spray.name = "VIPFountainSpray"
			spray.position = Vector3(fx, 0.58, 0.0)
			spray.mesh = droplet_mesh
			spray.amount = 42
			spray.lifetime = 1.05
			spray.preprocess = 0.8
			spray.direction = Vector3(0.0, 1.0, 0.0)
			spray.spread = 22.0
			spray.initial_velocity_min = 3.2
			spray.initial_velocity_max = 4.4
			spray.gravity = Vector3(0.0, -7.8, 0.0)
			spray.scale_amount_min = 0.65
			spray.scale_amount_max = 1.35
			spray.emitting = true
			_venue_variant_root.add_child(spray)
	elif style == "bekasi_monster":
		# Master Monster Bekasi: dark industrial steel gantries, glowing crimson/amber neon pond rim strips & overhead floodlight bars!
		var slate_mat := StandardMaterial3D.new()
		slate_mat.albedo_color = Color(0.16, 0.17, 0.20)
		slate_mat.metallic = 0.35
		slate_mat.roughness = 0.58
		var neon_amber := StandardMaterial3D.new()
		neon_amber.albedo_color = Color(1.0, 0.56, 0.18)
		neon_amber.emission_enabled = true
		neon_amber.emission = Color(1.0, 0.45, 0.12)
		neon_amber.emission_energy_multiplier = 2.1
		var neon_cyan := StandardMaterial3D.new()
		neon_cyan.albedo_color = Color(0.28, 0.88, 1.0)
		neon_cyan.emission_enabled = true
		neon_cyan.emission = Color(0.20, 0.78, 0.98)
		neon_cyan.emission_energy_multiplier = 1.65
		for side_z in [-11.88, 11.88]:
			var rim := MeshInstance3D.new()
			var rb := BoxMesh.new()
			rb.size = Vector3(56.4, 0.09, 0.82)
			rim.mesh = rb
			rim.material_override = slate_mat
			rim.position = Vector3(0.0, 0.46, side_z)
			_venue_variant_root.add_child(rim)
			var strip := MeshInstance3D.new()
			var sb := BoxMesh.new()
			sb.size = Vector3(54.0, 0.06, 0.08)
			strip.mesh = sb
			strip.material_override = neon_amber if side_z < 0.0 else neon_cyan
			strip.position = Vector3(0.0, 0.41, side_z + (0.43 if side_z < 0.0 else -0.43))
			_venue_variant_root.add_child(strip)
		for bi in range(6):
			var bx := -22.5 + float(bi) * 9.0
			for side_z in [-17.2, 17.2]:
				var tower := MeshInstance3D.new()
				var tb := BoxMesh.new()
				tb.size = Vector3(0.32, 6.8, 0.32)
				tower.mesh = tb
				tower.material_override = slate_mat
				tower.position = Vector3(bx, 3.4, side_z)
				_venue_variant_root.add_child(tower)
				var bar := MeshInstance3D.new()
				var bb := BoxMesh.new()
				bb.size = Vector3(1.8, 0.22, 0.28)
				bar.mesh = bb
				bar.material_override = neon_amber
				bar.position = Vector3(bx, 6.75, side_z + (0.35 if side_z < 0.0 else -0.35))
				_venue_variant_root.add_child(bar)
	else:
		# Urban Concrete Galatama (Jakarta): stadium truss gantries along far perimeter
		var steel_mat := StandardMaterial3D.new()
		steel_mat.albedo_color = Color(0.24, 0.28, 0.34)
		steel_mat.metallic = 0.55
		steel_mat.roughness = 0.45
		for ui in range(4):
			var ux := -21.0 + float(ui) * 14.0
			var gantry := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.35, 6.2, 0.35)
			gantry.mesh = bm
			gantry.material_override = steel_mat
			gantry.position = Vector3(ux, 3.1, 21.5)
			_venue_variant_root.add_child(gantry)


func _build_motorbike_parking(origin: Vector3) -> void:
	_add_venue_sign(origin + Vector3(0.0, 1.85, 0.0), "PARKIR MOTOR PEMANCING", Color(0.85, 0.92, 1.0), 20)
	var body_colors := [Color(0.78, 0.14, 0.14), Color(0.11, 0.13, 0.17), Color(0.12, 0.36, 0.74), Color(0.91, 0.91, 0.93)]
	for i in range(4):
		var scooter := ScooterScene.instantiate() as Node3D
		scooter.position = origin + Vector3(float(i) * 0.98 - 1.45, 0.0, 0.0)
		scooter.rotation.y = 0.24 + float(i % 2) * 0.06
		for c in scooter.find_children("*", "MeshInstance3D", true, false):
			var mi := c as MeshInstance3D
			if mi != null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
				var pmat := PBRLib.get_pbr_mat("metal", body_colors[i % body_colors.size()].lightened(0.14), Vector3(3.0, 3.0, 3.0), 0.24, 0.30, 0.16)
				mi.set_surface_override_material(0, pmat)
		detail_props_root.add_child(scooter)


func _spawn_decorative_venue_staff(pos: Vector3, yaw: float, role_label: String,
		skin_id: String = "angler_emerald_subang", hairstyle: String = "short",
		skin_tone: String = "sawo_matang", is_warung: bool = false) -> void:
	# Use HumanoidAnglerVisual so male/female meshes, extra hairstyles, and closed eyelids NEVER stack/clip,
	# and proper AnglerSurfaceShader + FaceAtlasTex + PBR pants/sneakers are applied cleanly!
	var npc := HumanoidVisualScript.new()
	npc.is_remote_actor = true
	npc.position = pos
	npc.rotation.y = yaw
	detail_props_root.add_child(npc)

	npc.apply_appearance(skin_id, "cap_galatama", false, "staff_" + role_label)
	npc.apply_character_customization("male", hairstyle, "dark_brown" if is_warung else "jet_black", skin_tone, true)
	npc.set_facial_expression("happy")
	npc.set_rod_visible(false)
	npc.set_landing_net_visible(false)
	npc._is_remote_visual = true
	npc._prune_unused_remote_meshes()

	# Soft ground contact shadow under feet so NPC sits firmly on concrete promenade
	var ao_grad := GradientTexture2D.new()
	ao_grad.width = 48
	ao_grad.height = 48
	ao_grad.fill = GradientTexture2D.FILL_RADIAL
	ao_grad.fill_from = Vector2(0.5, 0.5)
	ao_grad.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	g.colors = PackedColorArray([Color(0.02, 0.03, 0.02, 0.55), Color(0.02, 0.03, 0.02, 0.22), Color(0.02, 0.03, 0.02, 0.0)])
	ao_grad.gradient = g
	var ao_mat := StandardMaterial3D.new()
	ao_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ao_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ao_mat.albedo_texture = ao_grad
	var ao_mesh := PlaneMesh.new()
	ao_mesh.size = Vector2(0.78, 0.78)
	ao_mesh.material = ao_mat
	var ao_mi := MeshInstance3D.new()
	ao_mi.mesh = ao_mesh
	ao_mi.position = Vector3(0.0, 0.015, 0.0)
	ao_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	npc.add_child(ao_mi)

	var anim: AnimationPlayer = npc._anim_player
	if anim != null:
		if is_warung:
			anim.set_meta("is_warung", true)
		var init_clip := "npc_warung_sip" if (is_warung and anim.has_animation("npc_warung_sip")) else "idle_standing"
		if anim.has_animation(init_clip):
			var a := anim.get_animation(init_clip)
			if a != null:
				a.loop_mode = Animation.LOOP_LINEAR
			anim.play(init_clip)
		_venue_staff_anims.append(anim)

	var tag := Label3D.new()
	tag.text = role_label
	tag.font_size = 20
	tag.outline_size = 6
	tag.visibility_range_end = 18.0
	tag.modulate = Color(0.95, 0.92, 0.78)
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
