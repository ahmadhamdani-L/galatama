extends Node
class_name ShaderPrewarmer
## Pre-compiles core mobile shaders & PBR material variants in a tiny 32x32 offscreen SubViewport
## during BootSplash so first gameplay frames avoid OpenGL/Vulkan pipeline compilation stutter.

const WaterShader := preload("res://shaders/galatama_water.gdshader")
const ConcreteShader := preload("res://shaders/weathered_concrete.gdshader")
const ClothWindShader := preload("res://shaders/cloth_wind.gdshader")
const SkyShader := preload("res://shaders/jawa.gdshader")
const PBRLib := preload("res://scripts/rendering/PBRMaterialLibrary.gd")

var _vp: SubViewport = null
var _frames_left: int = 0
var _done: bool = false

signal prewarm_completed()


func start_prewarm() -> void:
	if _done:
		return
	if DisplayServer.get_name() == "headless":
		_done = true
		prewarm_completed.emit()
		return
	_vp = SubViewport.new()
	_vp.size = Vector2i(32, 32)
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)

	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 0.0, 3.0)
	cam.current = true
	_vp.add_child(cam)

	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	_vp.add_child(sun)

	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SkyShader
	sky_mat.set_shader_parameter("panorama", preload("res://assets/jawa.png"))
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	var wenv := WorldEnvironment.new()
	wenv.environment = env
	_vp.add_child(wenv)

	var quad := QuadMesh.new()
	quad.size = Vector2(0.4, 0.4)

	var mats: Array[Material] = []
	var wm := ShaderMaterial.new()
	wm.shader = WaterShader
	wm.set_shader_parameter("panorama", preload("res://assets/jawa.png"))
	wm.set_shader_parameter("quality_tier", GraphicsSettingsManager.current_preset if GraphicsSettingsManager != null else 1)
	mats.append(wm)

	var cm := ShaderMaterial.new()
	cm.shader = ConcreteShader
	mats.append(cm)

	var fm := ShaderMaterial.new()
	fm.shader = ClothWindShader
	mats.append(fm)

	mats.append(PBRLib.get_pbr_mat("concrete", Color.WHITE, Vector3.ONE, 0.88, 0.0, 1.0, true, true))
	mats.append(PBRLib.get_pbr_mat("metal", Color.WHITE, Vector3.ONE, 0.32, 0.65, 0.55))

	for i in range(mats.size()):
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.material_override = mats[i]
		mi.position = Vector3(-0.8 + float(i) * 0.4, 0.0, 0.0)
		_vp.add_child(mi)

	_frames_left = 3


func _process(_delta: float) -> void:
	if _done or _vp == null:
		return
	_frames_left -= 1
	if _frames_left <= 0:
		_done = true
		_vp.queue_free()
		_vp = null
		prewarm_completed.emit()
