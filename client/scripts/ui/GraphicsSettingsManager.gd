extends Node
## Manages Android Low / Medium / High graphics presets with persistent player settings,
## dynamic shadow budgets, OmniLight3D floodlight culling for low-end devices, MSAA,
## shader quality tiers, and LOD visibility culling distances.
## Target: 30+ FPS on budget Android, 45-60 FPS on mid-range, 60 FPS on flagship devices.

enum Preset {
	LOW = 0,
	MEDIUM = 1,
	HIGH = 2,
}

const SAVE_PATH := "user://galatama_graphics.cfg"

signal preset_changed(new_preset: int)
signal colorblind_changed(enabled: bool)
signal ui_text_scale_changed(scale: float)

var camera_sensitivity := 1.0
var colorblind_mode: bool = false
var ui_text_scale: float = 1.0
var current_preset: int = Preset.MEDIUM
var _sun_light: DirectionalLight3D = null
var _world_env: WorldEnvironment = null
var _water_mat: ShaderMaterial = null
var _detail_props_group: Node3D = null


func _ready() -> void:
	_load_saved_preset()


func _load_saved_preset() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		camera_sensitivity = clampf(float(cfg.get_value("camera", "sensitivity", 1.0)), 0.35, 2.0)
		colorblind_mode = bool(cfg.get_value("accessibility", "colorblind_mode", false))
		ui_text_scale = clampf(float(cfg.get_value("accessibility", "ui_text_scale", 1.0)), 0.85, 1.30)
		current_preset = clampi(int(cfg.get_value("graphics", "preset", Preset.MEDIUM)), Preset.LOW, Preset.HIGH)
		return
	# Safe conservative default for Android mobile devices when no saved preference exists
	if OS.get_name() == "Android":
		current_preset = Preset.MEDIUM


func set_camera_sensitivity(gain: float) -> void:
	camera_sensitivity = clampf(gain, 0.35, 2.0)
	_save_preset()


func set_colorblind_mode(enabled: bool) -> void:
	colorblind_mode = enabled
	_save_preset()
	colorblind_changed.emit(colorblind_mode)


func set_ui_text_scale(scale_val: float) -> void:
	ui_text_scale = clampf(scale_val, 0.85, 1.30)
	_save_preset()
	ui_text_scale_changed.emit(ui_text_scale)


func _save_preset() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("camera", "sensitivity", camera_sensitivity)
	cfg.set_value("accessibility", "colorblind_mode", colorblind_mode)
	cfg.set_value("accessibility", "ui_text_scale", ui_text_scale)
	cfg.set_value("graphics", "preset", current_preset)
	cfg.save(SAVE_PATH)


func register_scene_targets(sun: DirectionalLight3D, wenv: WorldEnvironment, water_mat: ShaderMaterial, detail_props: Node3D) -> void:
	_sun_light = sun
	_world_env = wenv
	_water_mat = water_mat
	_detail_props_group = detail_props
	apply_preset(current_preset, false)


func apply_preset(preset_idx: int, persist: bool = true) -> void:
	current_preset = clampi(preset_idx, Preset.LOW, Preset.HIGH)
	var vp := get_viewport()

	match current_preset:
		Preset.LOW:
			if vp != null:
				vp.msaa_3d = Viewport.MSAA_DISABLED
				vp.scaling_3d_scale = 0.78
			if _sun_light != null:
				_sun_light.shadow_enabled = false
			if _world_env != null and _world_env.environment != null:
				_world_env.environment.glow_enabled = false
			if _water_mat != null:
				_water_mat.set_shader_parameter("quality_tier", 0)
			_set_detail_lod_scale(0.55)
			_scale_particles(0.35)
			_configure_point_lights(2, 0.72)
			_set_arena_quality_tier(Preset.LOW)

		Preset.MEDIUM:
			if vp != null:
				vp.msaa_3d = Viewport.MSAA_DISABLED
				vp.scaling_3d_scale = 0.86
			if _sun_light != null:
				_sun_light.shadow_enabled = true
				_sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
				_sun_light.directional_shadow_max_distance = 15.0
			if _world_env != null and _world_env.environment != null:
				_world_env.environment.glow_enabled = false
			if _water_mat != null:
				_water_mat.set_shader_parameter("quality_tier", 1)
			_set_detail_lod_scale(0.88)
			_scale_particles(0.72)
			_configure_point_lights(6, 0.85)
			_set_arena_quality_tier(Preset.MEDIUM)

		Preset.HIGH:
			if vp != null:
				vp.msaa_3d = Viewport.MSAA_2X
				vp.scaling_3d_scale = 0.96
			if _sun_light != null:
				_sun_light.shadow_enabled = true
				_sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
				_sun_light.directional_shadow_max_distance = 19.0
			if _world_env != null and _world_env.environment != null:
				_world_env.environment.glow_enabled = true
				_world_env.environment.glow_intensity = 0.32
			if _water_mat != null:
				_water_mat.set_shader_parameter("quality_tier", 2)
			_set_detail_lod_scale(1.25)
			_scale_particles(1.0)
			_configure_point_lights(16, 1.0)
			_set_arena_quality_tier(Preset.HIGH)

	if _detail_props_group != null:
		_detail_props_group.get_parent()._apply_blended_atmosphere_lighting()
	if persist:
		_save_preset()
	preset_changed.emit(current_preset)


func _set_arena_quality_tier(tier: int) -> void:
	var is_low := (tier == Preset.LOW)
	if _detail_props_group == null or _detail_props_group.get_parent() == null:
		return
	var arena_root := _detail_props_group.get_parent()
	# Scale water mesh tessellation per tier (normals & ripples run per-pixel analytically)
	var water_inst := arena_root.get_node_or_null("GalatamaWaterSurface") as MeshInstance3D
	if water_inst != null and water_inst.mesh is PlaneMesh:
		var pm := water_inst.mesh as PlaneMesh
		if tier == Preset.LOW:
			pm.subdivide_width = 16
			pm.subdivide_depth = 8
		elif tier == Preset.MEDIUM:
			pm.subdivide_width = 28
			pm.subdivide_depth = 12
		else:
			pm.subdivide_width = 40
			pm.subdivide_depth = 18
	# On LOW/MEDIUM disable shadow casting on distant decorative props to halve shadow pass draw calls
	for child in _detail_props_group.find_children("*", "GeometryInstance3D", true, false):
		var gi := child as GeometryInstance3D
		if gi != null:
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (tier == Preset.HIGH and gi.global_position.length() < 22.0) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if arena_root.get("fish_visuals") != null:
		var fv = arena_root.get("fish_visuals")
		if fv.get("_ambient_fish") != null:
			var max_amb := 0 if is_low else (6 if tier == Preset.MEDIUM else 8)
			for i in range(fv._ambient_fish.size()):
				var af = fv._ambient_fish[i]
				if is_instance_valid(af):
					var show_af := i < max_amb
					af.visible = show_af
					af.set_process(show_af)
					for ap in af.find_children("*", "AnimationPlayer", true, false):
						(ap as AnimationPlayer).active = show_af


func _configure_point_lights(max_active_lights: int, range_mult: float) -> void:
	if _detail_props_group == null or _detail_props_group.get_parent() == null:
		return
	var arena_root := _detail_props_group.get_parent()
	var seen: int = 0
	for node in arena_root.find_children("*", "OmniLight3D", true, false):
		var ol := node as OmniLight3D
		if ol == null:
			continue
		# Never disable dynamic shadows globally on point lights — always force static/no-shadow on mobile OmniLight3D
		ol.shadow_enabled = false
		if not ol.has_meta("base_omni_range"):
			ol.set_meta("base_omni_range", ol.omni_range)
		var base_r: float = float(ol.get_meta("base_omni_range", ol.omni_range))
		ol.omni_range = base_r * range_mult
		# Preserve weigh-station key/rim lights while throttling wide venue floodlight count on low-end Android
		var in_weigh_rig := ol.get_parent() != null and ol.get_parent().name == ""
		if not in_weigh_rig and ol.omni_range >= 8.0:
			seen += 1
			if seen > max_active_lights:
				ol.light_energy = 0.0
				ol.visible = false


func _scale_particles(ratio: float) -> void:
	if _detail_props_group == null or _detail_props_group.get_parent() == null:
		return
	for node in _detail_props_group.get_parent().find_children("*", "CPUParticles3D", true, false):
		var cp := node as CPUParticles3D
		if cp == null:
			continue
		if not cp.has_meta("base_amount"):
			cp.set_meta("base_amount", cp.amount)
		var base_amt: int = int(cp.get_meta("base_amount", cp.amount))
		cp.amount = maxi(4, int(round(float(base_amt) * clampf(ratio, 0.35, 1.0))))


func preset_name() -> String:
	match current_preset:
		Preset.LOW:
			return "Low"
		Preset.HIGH:
			return "High"
		_:
			return "Medium"


func _set_detail_lod_scale(mult: float) -> void:
	if _detail_props_group == null:
		return
	for child in _detail_props_group.get_children():
		_apply_visibility_range_recursive(child, 52.0 * mult)


func _apply_visibility_range_recursive(node: Node, max_dist: float) -> void:
	if node is GeometryInstance3D:
		node.visibility_range_end = max_dist
		node.visibility_range_end_margin = 4.0
		node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	for c in node.get_children():
		_apply_visibility_range_recursive(c, max_dist)
