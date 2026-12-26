extends Node
## Manages Android Low / Medium / High graphics presets, dynamic shadow budgets, MSAA, shader quality tiers,
## and LOD visibility culling distances. Target: 30+ FPS on budget Android, 60 FPS on mid-range & flagship devices.

enum Preset {
	LOW = 0,
	MEDIUM = 1,
	HIGH = 2,
}

signal preset_changed(new_preset: int)

var current_preset: int = Preset.MEDIUM
var _sun_light: DirectionalLight3D = null
var _world_env: WorldEnvironment = null
var _water_mat: ShaderMaterial = null
var _detail_props_group: Node3D = null


func register_scene_targets(sun: DirectionalLight3D, wenv: WorldEnvironment, water_mat: ShaderMaterial, detail_props: Node3D) -> void:
	_sun_light = sun
	_world_env = wenv
	_water_mat = water_mat
	_detail_props_group = detail_props
	apply_preset(current_preset)


func apply_preset(preset_idx: int) -> void:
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
			_set_detail_lod_scale(0.65)
			_scale_particles(0.45)

		Preset.MEDIUM:
			if vp != null:
				vp.msaa_3d = Viewport.MSAA_2X
				vp.scaling_3d_scale = 0.90
			if _sun_light != null:
				_sun_light.shadow_enabled = true
				_sun_light.directional_shadow_max_distance = 45.0
			if _world_env != null and _world_env.environment != null:
				_world_env.environment.glow_enabled = false
			if _water_mat != null:
				_water_mat.set_shader_parameter("quality_tier", 1)
			_set_detail_lod_scale(1.0)
			_scale_particles(0.78)

		Preset.HIGH:
			if vp != null:
				vp.msaa_3d = Viewport.MSAA_4X
				vp.scaling_3d_scale = 1.0
			if _sun_light != null:
				_sun_light.shadow_enabled = true
				_sun_light.directional_shadow_max_distance = 72.0
			if _world_env != null and _world_env.environment != null:
				_world_env.environment.glow_enabled = true
				_world_env.environment.glow_intensity = 0.35
			if _water_mat != null:
				_water_mat.set_shader_parameter("quality_tier", 2)
			_set_detail_lod_scale(1.4)
			_scale_particles(1.0)

	preset_changed.emit(current_preset)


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
