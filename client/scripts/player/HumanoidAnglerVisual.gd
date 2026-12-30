extends Node3D
class_name HumanoidAnglerVisual
## Shared rigged Indonesian humanoid angler (27-bone armature with Male & Female sculpt meshes,
## 4 sculpted hairstyles, 8 live UV facial expressions, full AnimationTree StateMachine + BlendSpace1D,
## upper-body emote bone-mask overlay, 5-bone parabolic spinning rod flex, and handheld landing net).

const HumanoidScene := preload("res://assets/models/angler_humanoid.glb")
const SpinningRodScene := preload("res://assets/models/fishing_rod_spinning.glb")
const HandNetScene := preload("res://assets/models/landing_net_hand.glb")
const JerseyAtlasTex := preload("res://assets/textures/angler_jersey_atlas.png")
const FaceAtlasTex := preload("res://assets/textures/angler_face_albedo.png")
const JerseyFoldsTex := preload("res://assets/jersey_folds.png")
const AnglerSurfaceShader := preload("res://shaders/angler_surface.gdshader")
const PBRLib := preload("res://scripts/rendering/PBRMaterialLibrary.gd")

const FACE_TEXTURES := {
	"male": {
		"neutral": preload("res://assets/textures/faces/face_male_neutral.png"),
		"happy": preload("res://assets/textures/faces/face_male_happy.png"),
		"focus": preload("res://assets/textures/faces/face_male_focus.png"),
		"shocked": preload("res://assets/textures/faces/face_male_shocked.png"),
	},
	"female": {
		"neutral": preload("res://assets/textures/faces/face_female_neutral.png"),
		"happy": preload("res://assets/textures/faces/face_female_happy.png"),
		"focus": preload("res://assets/textures/faces/face_female_focus.png"),
		"shocked": preload("res://assets/textures/faces/face_female_shocked.png"),
	},
}

const HAIR_COLORS := {
	"jet_black": Color(0.055, 0.052, 0.058),
	"dark_brown": Color(0.165, 0.102, 0.068),
	"chestnut": Color(0.320, 0.175, 0.098),
	"burgundy": Color(0.285, 0.088, 0.112),
	"ash_silver": Color(0.460, 0.465, 0.485),
}

const SKIN_PRESETS := {
	"sawo_matang": Color(0.655, 0.443, 0.302),
	"cerah": Color(0.790, 0.595, 0.460),
	"kuning_langsat": Color(0.735, 0.525, 0.365),
	"eksotis": Color(0.510, 0.310, 0.195),
}

const CUSTOM_CFG_PATH := "user://angler_character_custom.cfg"

static var _rod_mat_cache: Dictionary = {}
static var _reel_mat_cache: Dictionary = {}
static var _solid_mat_cache: Dictionary = {}
static var _remote_shader_cache: Dictionary = {}

const LOOPING_ANIMS := {
	"idle_standing": true,
	"walking": true,
	"walk_brisk": true,
	"turning": true,
	"sitting_lapak": true,
	"looking_pond": true,
	"rod_holding": true,
	"waiting_bite": true,
	"bobber_observation": true,
	"fish_fight": true,
	"reeling": true,
	"rod_bending_heavy": true,
	"rod_pump_lift": true,
	"line_pay_out": true,
	"catch_celebration": true,
}

const ReelGrip := preload("res://scripts/player/ReelGrip.gd")
var reel_grip := ReelGrip.new()
var crank_bone := -1
var rotor_bone := -1
var spool_bone := -1
var bail_bone := -1
var crank_rest := Quaternion.IDENTITY
var rotor_rest := Quaternion.IDENTITY
var spool_rest := Quaternion.IDENTITY
var bail_rest := Quaternion.IDENTITY
var spool_rest_pos := Vector3.ZERO
var crank_phase := 0.0
var rotor_phase := 0.0
var spool_phase := 0.0
var _bail_open_angle := 0.0
var _blink_timer := 2.4
var _blink_dur := 0.0
var _anim_tree: AnimationTree
var _sm_playback: AnimationNodeStateMachinePlayback
var _sm_states: Dictionary = {}
var _upper_emote_blend: float = 0.0
var _upper_emote_timer: float = 0.0
var _locomotion_speed_cur: float = 0.0
var _locomotion_speed_tgt: float = 0.0
var _line_out_speed_mps := 0.0
var _fish_pull_dir := 0.0
var _headshake_impulse := 0.0
var _bend_velocity := 0.0
var _lateral_bend := 0.0
var _lateral_vel := 0.0
var _headshake_phase := 0.0

var standing_cast := false
var is_remote_actor: bool = false
var lod_tier: int = 0 # 0=Near full, 1=Mid no-IK/no-shadow, 2=Far static pose culling
var _lod_low_preset: bool = false
var _remote_idle_freeze_timer: float = 0.0
var _remote_pruned: bool = false
var character_gender: String = "male"       # "male" | "female"
var character_hairstyle: String = "short"   # "short" | "side_part" | "ponytail" | "bob"
var character_hair_color: String = "jet_black"
var character_skin_tone: String = "sawo_matang"
var character_wear_cap: bool = true
var current_expression: String = "neutral"  # "neutral" | "happy" | "focus" | "shocked"
var _expression_hold_timer: float = 0.0
var _is_remote_visual: bool = false

var _humanoid_root: Node3D
var _skeleton: Skeleton3D
var _anim_player: AnimationPlayer
var _body_mesh: MeshInstance3D
var _female_body_mesh: MeshInstance3D
var _cap_mesh: Node3D
var _caping_mesh: Node3D
var _peci_mesh: Node3D
var _bucket_mesh: Node3D
var _glasses_mesh: Node3D
var _eyelid_mesh: Node3D
var _hair_meshes: Dictionary = {} # hairstyle_id -> MeshInstance3D
var _face_materials: Array[ShaderMaterial] = []

var _rod_grip_attach: BoneAttachment3D
var _rod_instance: Node3D
var _grip_rest: Basis
var motion_lift := 0.0
var motion_steer := 0.0
var _lift := 0.0
var _steer := 0.0
var _rod_skeleton: Skeleton3D
var _rod_tip_marker: Marker3D

var _left_hand_attach: BoneAttachment3D
var _hand_net_instance: Node3D
var _net_catch: Node3D

var _current_anim: String = ""
var _one_shot_timer: float = 0.0
var _fallback_loop_anim: String = "idle_standing"
var _current_bend: float = 0.0
var _target_bend: float = 0.0


static func load_local_customization() -> Dictionary:
	var cfg := ConfigFile.new()
	var out := {
		"gender": "male",
		"hairstyle": "short",
		"hair_color": "jet_black",
		"skin_tone": "sawo_matang",
		"wear_cap": true,
	}
	if cfg.load(CUSTOM_CFG_PATH) == OK:
		out["gender"] = String(cfg.get_value("character", "gender", "male"))
		out["hairstyle"] = String(cfg.get_value("character", "hairstyle", "short"))
		out["hair_color"] = String(cfg.get_value("character", "hair_color", "jet_black"))
		out["skin_tone"] = String(cfg.get_value("character", "skin_tone", "sawo_matang"))
		out["wear_cap"] = bool(cfg.get_value("character", "wear_cap", true))
	return out


static func save_local_customization(data: Dictionary) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("character", "gender", String(data.get("gender", "male")))
	cfg.set_value("character", "hairstyle", String(data.get("hairstyle", "short")))
	cfg.set_value("character", "hair_color", String(data.get("hair_color", "jet_black")))
	cfg.set_value("character", "skin_tone", String(data.get("skin_tone", "sawo_matang")))
	cfg.set_value("character", "wear_cap", bool(data.get("wear_cap", true)))
	cfg.save(CUSTOM_CFG_PATH)


func set_stance(standing: bool) -> void:
	if standing_cast == standing:
		return
	standing_cast = standing
	_one_shot_timer = 0.0
	_current_anim = ""
	var trans_clip := "stand_up" if standing else "sit_down"
	if _anim_player != null and _anim_player.has_animation(trans_clip):
		play_one_shot(trans_clip, 0.42, "waiting_bite", 0.14)
	else:
		play_blended("waiting_bite", 0.35)


func _stance_clip(action: String) -> String:
	if standing_cast and _anim_player != null and _anim_player.has_animation("stand_" + action):
		return "stand_" + action
	return action


func _ready() -> void:
	_humanoid_root = HumanoidScene.instantiate() as Node3D
	add_child(_humanoid_root)

	_skeleton = _humanoid_root.get_node_or_null("AnglerRig/Skeleton3D") as Skeleton3D
	_anim_player = _humanoid_root.get_node_or_null("AnimationPlayer") as AnimationPlayer
	_body_mesh = _humanoid_root.get_node_or_null("AnglerRig/Skeleton3D/AnglerBodyMesh") as MeshInstance3D
	_female_body_mesh = _humanoid_root.get_node_or_null("AnglerRig/Skeleton3D/AnglerFemaleBodyMesh") as MeshInstance3D
	_cap_mesh = _humanoid_root.get_node_or_null("AnglerRig/Skeleton3D/HatCapMesh") as Node3D
	_caping_mesh = _humanoid_root.get_node_or_null("AnglerRig/Skeleton3D/HatCapingMesh") as Node3D
	_peci_mesh = _humanoid_root.get_node_or_null("AnglerRig/Skeleton3D/HatPeciMesh") as Node3D
	_bucket_mesh = _humanoid_root.get_node_or_null("AnglerRig/Skeleton3D/HatBucketMesh") as Node3D
	_glasses_mesh = _humanoid_root.get_node_or_null("AnglerRig/Skeleton3D/AccessoryGlassesMesh") as Node3D
	_eyelid_mesh = _humanoid_root.get_node_or_null("AnglerRig/Skeleton3D/EyelidBlinkMesh") as Node3D

	var h_map := {
		"short": "AnglerRig/Skeleton3D/HairShortMesh",
		"side_part": "AnglerRig/Skeleton3D/HairSidePartMesh",
		"ponytail": "AnglerRig/Skeleton3D/HairPonytailMesh",
		"bob": "AnglerRig/Skeleton3D/HairBobMesh",
	}
	for hk in h_map.keys():
		var hnode := _humanoid_root.get_node_or_null(String(h_map[hk])) as MeshInstance3D
		if hnode != null:
			_hair_meshes[hk] = hnode
			hnode.visible = false

	if _female_body_mesh != null:
		_female_body_mesh.visible = false
	if _caping_mesh != null:
		_caping_mesh.visible = false
	if _peci_mesh != null:
		_peci_mesh.visible = false
	if _bucket_mesh != null:
		_bucket_mesh.visible = false
	if _glasses_mesh != null:
		_glasses_mesh.visible = false
	if _eyelid_mesh != null:
		_eyelid_mesh.visible = false

	_init_surface_materials()
	_configure_animation_loops()
	# Local angler runs full AnimationTree (StateMachine + BlendSpace1D + UpperBlend);
	# Remote anglers use ultra-lightweight direct AnimationPlayer to sustain high FPS with 50 concurrent players!
	if not is_remote_actor:
		_setup_full_animation_state_machine()
	_attach_equipment_to_hands()
	play_blended("idle_standing")


func _init_surface_materials() -> void:
	_face_materials.clear()
	var parts: Array = [_body_mesh, _female_body_mesh, _cap_mesh, _eyelid_mesh]
	for hk in _hair_meshes.keys():
		parts.append(_hair_meshes[hk])
	for part in parts:
		if part is MeshInstance3D and part.mesh != null:
			for index in part.mesh.get_surface_count():
				var base = part.mesh.surface_get_material(index)
				if base is StandardMaterial3D and base.resource_name in ["Mat_Skin", "Mat_Hair", "Mat_Cap"]:
					var detail := ShaderMaterial.new()
					detail.shader = AnglerSurfaceShader
					detail.set_shader_parameter("pigment", base.albedo_color)
					detail.set_shader_parameter("surface_kind", ["Mat_Skin", "Mat_Hair", "Mat_Cap"].find(base.resource_name))
					part.set_surface_override_material(index, detail)
				elif base is StandardMaterial3D and base.resource_name == "Mat_Face":
					var f_def := ShaderMaterial.new()
					f_def.shader = AnglerSurfaceShader
					f_def.set_shader_parameter("surface_kind", 0)
					f_def.set_shader_parameter("use_albedo_tex", true)
					f_def.set_shader_parameter("albedo_tex", FaceAtlasTex)
					f_def.set_shader_parameter("pigment", Color(1.0, 1.0, 1.0))
					f_def.set_shader_parameter("tint_mix", 0.0)
					part.set_surface_override_material(index, f_def)
					_face_materials.append(f_def)
				elif base is StandardMaterial3D and base.resource_name == "Mat_IndonesianJersey":
					var j_def := ShaderMaterial.new()
					j_def.shader = AnglerSurfaceShader
					j_def.set_shader_parameter("surface_kind", 3)
					j_def.set_shader_parameter("use_albedo_tex", true)
					j_def.set_shader_parameter("albedo_tex", JerseyAtlasTex)
					j_def.set_shader_parameter("use_fold_normal", true)
					j_def.set_shader_parameter("fold_normal", JerseyFoldsTex)
					j_def.set_shader_parameter("pigment", Color(1.0, 1.0, 1.0))
					j_def.set_shader_parameter("tint_mix", 0.0)
					part.set_surface_override_material(index, j_def)
				elif base is StandardMaterial3D and base.resource_name.begins_with("Mat_Pants"):
					part.set_surface_override_material(index, PBRLib.get_pbr_mat("cargo", Color(0.84, 0.86, 0.90), Vector3(3.6, 3.6, 3.6), 0.84, 0.0, 1.05))
				elif base is StandardMaterial3D and base.resource_name.begins_with("Mat_Footwear"):
					part.set_surface_override_material(index, PBRLib.get_pbr_mat("sneaker", Color(0.92, 0.94, 0.96), Vector3(4.2, 4.2, 4.2), 0.78, 0.0, 1.15))


func _setup_full_animation_state_machine() -> void:
	if _anim_player == null or _skeleton == null:
		return
	# Full AnimationTree architecture:
	#   MainSM (AnimationNodeStateMachine with dynamic Locomotion BlendSpace1D + all fishing/sitting states)
	#     -> UpperBlend (AnimationNodeBlend2 with upper-body bone mask for emotes over legs!)
	#     -> output
	_anim_tree = AnimationTree.new()
	_anim_tree.name = "AnglerMasterAnimTree"
	var bt := AnimationNodeBlendTree.new()

	var sm := AnimationNodeStateMachine.new()
	_sm_states.clear()

	# 1. Dynamic Locomotion BlendSpace1D (0.0 idle_standing -> 0.55 walking -> 1.0 walk_brisk)
	var loco_bs := AnimationNodeBlendSpace1D.new()
	loco_bs.min_space = 0.0
	loco_bs.max_space = 1.0
	loco_bs.blend_mode = AnimationNodeBlendSpace1D.BLEND_MODE_INTERPOLATED
	if _anim_player.has_animation("idle_standing"):
		var n_idle := AnimationNodeAnimation.new()
		n_idle.animation = "idle_standing"
		loco_bs.add_blend_point(n_idle, 0.0)
	if _anim_player.has_animation("walking"):
		var n_walk := AnimationNodeAnimation.new()
		n_walk.animation = "walking"
		loco_bs.add_blend_point(n_walk, 0.55)
	if _anim_player.has_animation("walk_brisk"):
		var n_brisk := AnimationNodeAnimation.new()
		n_brisk.animation = "walk_brisk"
		loco_bs.add_blend_point(n_brisk, 1.0)
	elif _anim_player.has_animation("walking"):
		var n_walk2 := AnimationNodeAnimation.new()
		n_walk2.animation = "walking"
		loco_bs.add_blend_point(n_walk2, 1.0)
	sm.add_node("locomotion", loco_bs, Vector2(180, 0))
	_sm_states["locomotion"] = true

	# 2. Register every single authored clip in the StateMachine so crossfaded travel() works universally!
	var idx := 0
	for clip_name in _anim_player.get_animation_list():
		if clip_name == "RESET":
			continue
		var an := AnimationNodeAnimation.new()
		an.animation = clip_name
		var gx := float((idx % 5) * 210 + 180)
		var gy := float((idx / 5 + 1) * 95)
		sm.add_node(clip_name, an, Vector2(gx, gy))
		_sm_states[clip_name] = true
		idx += 1

	var start_tr := AnimationNodeStateMachineTransition.new()
	start_tr.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
	sm.add_transition("Start", "locomotion", start_tr)

	# 3. Upper-Body Bone-Mask Blend2 for Emotes over live locomotion/sitting pose!
	var upper_node := AnimationNodeAnimation.new()
	upper_node.animation = "emote_wave" if _anim_player.has_animation("emote_wave") else "idle_standing"
	var blend2 := AnimationNodeBlend2.new()
	blend2.filter_enabled = true
	var skel_rel := String(_humanoid_root.get_path_to(_skeleton))
	for upper_bone in ["Spine", "Chest", "Neck", "Head", "Shoulder.L", "UpperArm.L", "ForeArm.L", "Hand.L", "FingerGrip.L", "Thumb.L", "Shoulder.R", "UpperArm.R", "ForeArm.R", "Hand.R", "FingerGrip.R", "Thumb.R", "RodGrip"]:
		blend2.set_filter_path(NodePath(skel_rel + ":" + upper_bone), true)

	bt.add_node("MainSM", sm, Vector2(0, 0))
	bt.add_node("UpperAnim", upper_node, Vector2(0, 180))
	bt.add_node("UpperBlend", blend2, Vector2(280, 70))
	bt.connect_node("UpperBlend", 0, "MainSM")
	bt.connect_node("UpperBlend", 1, "UpperAnim")
	bt.connect_node("output", 0, "UpperBlend")

	_anim_tree.tree_root = bt
	_humanoid_root.add_child(_anim_tree)
	_anim_tree.anim_player = _anim_tree.get_path_to(_anim_player)
	_anim_tree.active = true
	_anim_tree.set("parameters/UpperBlend/blend_amount", 0.0)
	_anim_tree.set("parameters/MainSM/locomotion/blend_position", 0.0)
	_sm_playback = _anim_tree.get("parameters/MainSM/playback") as AnimationNodeStateMachinePlayback


func set_locomotion_speed(norm_speed: float) -> void:
	_locomotion_speed_tgt = clampf(norm_speed, 0.0, 1.0)


func set_facial_expression(expr: String, hold_sec: float = 0.0) -> void:
	var clean_expr := expr if expr in ["neutral", "happy", "focus", "shocked"] else "neutral"
	if hold_sec > 0.0:
		_expression_hold_timer = maxf(_expression_hold_timer, hold_sec)
	if clean_expr == current_expression and hold_sec <= 0.0:
		return
	current_expression = clean_expr
	_apply_face_texture_for_current_state()


func _apply_face_texture_for_current_state() -> void:
	var g_key := "female" if character_gender == "female" else "male"
	var g_dict: Dictionary = FACE_TEXTURES.get(g_key, FACE_TEXTURES["male"])
	var tex: Texture2D = g_dict.get(current_expression, FaceAtlasTex)
	for fmat in _face_materials:
		if fmat != null:
			fmat.set_shader_parameter("albedo_tex", tex)


func apply_character_customization(gender: String, hairstyle: String, hair_color: String, skin_tone: String, wear_cap: bool = true) -> void:
	character_gender = "female" if gender == "female" else "male"
	character_hairstyle = hairstyle if hairstyle in ["short", "side_part", "ponytail", "bob"] else ("ponytail" if character_gender == "female" else "short")
	character_hair_color = hair_color if HAIR_COLORS.has(hair_color) else "jet_black"
	character_skin_tone = skin_tone if SKIN_PRESETS.has(skin_tone) else "sawo_matang"
	character_wear_cap = wear_cap

	if _body_mesh != null:
		_body_mesh.visible = (character_gender != "female")
	if _female_body_mesh != null:
		_female_body_mesh.visible = (character_gender == "female")

	# Subtle natural stature difference for female angler without shifting hand IK targets noticeably
	if _humanoid_root != null and not _is_remote_visual:
		_humanoid_root.scale = Vector3(0.955, 0.968, 0.955) if character_gender == "female" else Vector3.ONE

	# Toggle active sculpted 3D hairstyle + tint hair shader!
	var h_col: Color = HAIR_COLORS.get(character_hair_color, Color(0.055, 0.052, 0.058))
	for hk in _hair_meshes.keys():
		var hm: MeshInstance3D = _hair_meshes[hk]
		if hm == null:
			continue
		hm.visible = (hk == character_hairstyle)
		if hm.mesh != null:
			for s in range(hm.mesh.get_surface_count()):
				var bm := hm.mesh.surface_get_material(s)
				if bm != null and bm.resource_name == "Mat_Hair":
					var sh := _get_cached_angler_shader("hair_" + h_col.to_html(false), 1, h_col)
					hm.set_surface_override_material(s, sh)

	# Hide cap cleanly if user chooses uncovered hairstyle (or Bob hairstyle where cap clips side layers!)
	if _cap_mesh != null:
		var allow_cap := character_wear_cap and character_hairstyle != "bob"
		_cap_mesh.visible = allow_cap

	# Update skin tone across active male/female body & eyelids!
	var s_col: Color = SKIN_PRESETS.get(character_skin_tone, Color(0.655, 0.443, 0.302))
	for bmesh: MeshInstance3D in [_body_mesh, _female_body_mesh]:
		if bmesh == null or bmesh.mesh == null:
			continue
		for s in range(bmesh.mesh.get_surface_count()):
			var bm: Material = bmesh.mesh.surface_get_material(s)
			if bm == null:
				continue
			if bm.resource_name.begins_with("Mat_Skin"):
				var sk := _get_cached_angler_shader("skin_" + s_col.to_html(false), 0, s_col)
				bmesh.set_surface_override_material(s, sk)
			elif bm.resource_name == "Mat_Hair":
				var hr := _get_cached_angler_shader("hair_" + h_col.to_html(false), 1, h_col)
				bmesh.set_surface_override_material(s, hr)
			elif bm.resource_name == "Mat_Face":
				var fm := bmesh.get_surface_override_material(s) as ShaderMaterial
				if fm != null:
					fm.set_shader_parameter("pigment", s_col.lightened(0.32))
					fm.set_shader_parameter("tint_mix", 0.0 if character_skin_tone == "sawo_matang" else 0.24)
	if _eyelid_mesh is MeshInstance3D and (_eyelid_mesh as MeshInstance3D).mesh != null:
		var lid_sh := _get_cached_angler_shader("skin_" + s_col.to_html(false), 0, s_col, null, false, 0.0)
		(_eyelid_mesh as MeshInstance3D).set_surface_override_material(0, lid_sh)

	_apply_face_texture_for_current_state()
	if _is_remote_visual and not _remote_pruned:
		_prune_unused_remote_meshes()


static func _get_cached_angler_shader(cache_key: String, surface_kind: int, pigment: Color, tex: Texture2D = null, use_folds: bool = false, tint_mix: float = 0.0) -> ShaderMaterial:
	if _remote_shader_cache.has(cache_key):
		return _remote_shader_cache[cache_key] as ShaderMaterial
	var sh := ShaderMaterial.new()
	sh.shader = AnglerSurfaceShader
	sh.set_shader_parameter("surface_kind", surface_kind)
	sh.set_shader_parameter("pigment", pigment)
	if tex != null:
		sh.set_shader_parameter("use_albedo_tex", true)
		sh.set_shader_parameter("albedo_tex", tex)
		sh.set_shader_parameter("tint_mix", tint_mix)
	if use_folds:
		sh.set_shader_parameter("use_fold_normal", true)
		sh.set_shader_parameter("fold_normal", JerseyFoldsTex)
	_remote_shader_cache[cache_key] = sh
	return sh


func _prune_unused_remote_meshes() -> void:
	_remote_pruned = true
	# Free inactive skinned body/hair/hat meshes on remote anglers (cuts ~294 skinned meshes across 49 remote players!)
	if character_gender == "female" and is_instance_valid(_body_mesh):
		_body_mesh.queue_free()
		_body_mesh = null
	elif character_gender != "female" and is_instance_valid(_female_body_mesh):
		_female_body_mesh.queue_free()
		_female_body_mesh = null
	for hk in _hair_meshes.keys():
		var hm: MeshInstance3D = _hair_meshes[hk]
		if hk != character_hairstyle and is_instance_valid(hm):
			hm.queue_free()
			_hair_meshes[hk] = null
	for unused_n in [_caping_mesh, _peci_mesh, _bucket_mesh, _glasses_mesh, _eyelid_mesh]:
		if is_instance_valid(unused_n):
			unused_n.queue_free()
	_caping_mesh = null
	_peci_mesh = null
	_bucket_mesh = null
	_glasses_mesh = null
	_eyelid_mesh = null
	if _cap_mesh != null and not _cap_mesh.visible:
		_cap_mesh.queue_free()
		_cap_mesh = null
	if GraphicsSettingsManager != null and GraphicsSettingsManager.current_preset == GraphicsSettingsManager.Preset.LOW:
		_set_shadow_casting_all(false)


func _set_shadow_casting_all(enabled: bool) -> void:
	var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in find_children("*", "GeometryInstance3D", true, false):
		(c as GeometryInstance3D).cast_shadow = mode


func set_lod_tier(tier: int, is_low_preset: bool = false) -> void:
	var changed := (lod_tier != tier) or (_lod_low_preset != is_low_preset)
	lod_tier = tier
	_lod_low_preset = is_low_preset
	if not is_remote_actor:
		return
	if changed:
		_set_shadow_casting_all((not is_low_preset) and tier == 0)
	if tier >= 1 or is_low_preset:
		reel_grip.active = false
		reel_grip.influence = 0.0
	if _anim_player != null:
		var should_freeze := (tier >= 1) and _one_shot_timer <= 0.0 and _current_anim in ["idle_standing", "sitting_lapak", "waiting_bite", "rod_holding"]
		if should_freeze:
			if _remote_idle_freeze_timer > 0.35:
				_anim_player.active = false
				if _anim_tree != null:
					_anim_tree.active = false
		else:
			_remote_idle_freeze_timer = 0.0
			if not _anim_player.active:
				_anim_player.active = true
			if _anim_tree != null and not _anim_tree.active:
				_anim_tree.active = true


func play_emote(emote_id: String, duration_sec: float = 1.65) -> void:
	if _anim_player == null:
		return
	var low := emote_id.to_lower()
	if low in ["cheer", "trophy", "laugh", "thumbs", "wave"]:
		set_facial_expression("happy", duration_sec + 0.4)
	elif low == "sigh":
		set_facial_expression("shocked", duration_sec)
	var clip_name := "emote_" + low
	if not _anim_player.has_animation(clip_name):
		clip_name = "catch_celebration"
	if _anim_tree != null and _anim_tree.tree_root is AnimationNodeBlendTree:
		var bt := _anim_tree.tree_root as AnimationNodeBlendTree
		var up_n := bt.get_node("UpperAnim") as AnimationNodeAnimation
		if up_n != null:
			up_n.animation = clip_name
			_upper_emote_timer = maxf(0.4, duration_sec)
			return
	play_one_shot(clip_name, duration_sec, _fallback_loop_anim, 0.16)


func _configure_animation_loops() -> void:
	if _anim_player == null:
		return
	for anim_name in _anim_player.get_animation_list():
		var anim := _anim_player.get_animation(anim_name)
		if anim != null:
			if LOOPING_ANIMS.has(anim_name.trim_prefix("stand_")):
				anim.loop_mode = Animation.LOOP_LINEAR
			else:
				anim.loop_mode = Animation.LOOP_NONE


func _attach_equipment_to_hands() -> void:
	if _skeleton == null:
		return

	_rod_grip_attach = BoneAttachment3D.new()
	_rod_grip_attach.bone_name = "RodGrip"
	_skeleton.add_child(_rod_grip_attach)

	_rod_instance = SpinningRodScene.instantiate() as Node3D
	_rod_instance.rotation_degrees = Vector3(-90.0, 145.0, 0.0)
	_grip_rest = _rod_instance.basis
	_rod_instance.visible = false
	PBRLib.apply_pbr_to_node(_rod_instance)
	_rod_grip_attach.add_child(_rod_instance)

	_rod_skeleton = _rod_instance.get_node_or_null("SpinningRodRig/Skeleton3D") as Skeleton3D
	_rod_tip_marker = Marker3D.new()
	_rod_tip_marker.position = Vector3(0.0, 0.0, 2.13)
	_rod_instance.add_child(_rod_tip_marker)
	if _rod_skeleton != null:
		crank_bone = _rod_skeleton.find_bone("ReelCrank")
		rotor_bone = _rod_skeleton.find_bone("ReelRotor")
		spool_bone = _rod_skeleton.find_bone("ReelSpool")
		bail_bone = _rod_skeleton.find_bone("ReelBail")
		if crank_bone >= 0:
			crank_rest = _rod_skeleton.get_bone_rest(crank_bone).basis.get_rotation_quaternion()
		if rotor_bone >= 0:
			rotor_rest = _rod_skeleton.get_bone_rest(rotor_bone).basis.get_rotation_quaternion()
		if bail_bone >= 0:
			bail_rest = _rod_skeleton.get_bone_rest(bail_bone).basis.get_rotation_quaternion()
		if spool_bone >= 0:
			var sp_rest := _rod_skeleton.get_bone_rest(spool_bone)
			spool_rest = sp_rest.basis.get_rotation_quaternion()
			spool_rest_pos = sp_rest.origin
	reel_grip.influence = 0.0
	reel_grip.rod_transform = _rod_instance.transform
	_skeleton.add_child(reel_grip)

	_left_hand_attach = BoneAttachment3D.new()
	_left_hand_attach.bone_name = "Hand.L"
	_skeleton.add_child(_left_hand_attach)

	_hand_net_instance = HandNetScene.instantiate() as Node3D
	_hand_net_instance.rotation_degrees = Vector3(-75.0, 0.0, 0.0)
	_hand_net_instance.visible = false
	PBRLib.apply_pbr_to_node(_hand_net_instance)
	_left_hand_attach.add_child(_hand_net_instance)


const REMOTE_CLUB_PALETTES := [
	[Color(0.13, 0.25, 0.48), Color(0.95, 0.74, 0.18), Color(0.14, 0.16, 0.20), Color(0.08, 0.12, 0.24)],
	[Color(0.11, 0.34, 0.24), Color(0.92, 0.86, 0.62), Color(0.24, 0.23, 0.19), Color(0.09, 0.20, 0.15)],
	[Color(0.42, 0.11, 0.14), Color(0.92, 0.92, 0.94), Color(0.15, 0.15, 0.17), Color(0.24, 0.08, 0.10)],
	[Color(0.15, 0.28, 0.34), Color(0.24, 0.82, 0.88), Color(0.18, 0.21, 0.26), Color(0.10, 0.18, 0.22)],
	[Color(0.46, 0.30, 0.11), Color(0.96, 0.80, 0.28), Color(0.20, 0.18, 0.15), Color(0.26, 0.18, 0.08)],
	[Color(0.18, 0.19, 0.24), Color(0.96, 0.46, 0.14), Color(0.26, 0.28, 0.24), Color(0.12, 0.13, 0.16)],
]

const SKIN_TONES := [
	Color(0.56, 0.32, 0.19),
	Color(0.48, 0.25, 0.14),
	Color(0.62, 0.38, 0.24),
	Color(0.43, 0.22, 0.12),
]

func apply_appearance(skin_id: String, hat_id: String, is_remote: bool = false, variant_key: String = "") -> void:
	_is_remote_visual = is_remote
	var hash_v: int = absi(variant_key.hash()) if not variant_key.is_empty() else 0
	var shirt_col := Color(0.11, 0.12, 0.15)
	var accent_col := Color(0.84, 0.14, 0.15)
	var pants_col := Color(0.13, 0.14, 0.17)
	var cap_col := Color(0.03, 0.04, 0.06)
	var skin_col := Color(0.655, 0.443, 0.302)

	if is_remote:
		var pal: Array = REMOTE_CLUB_PALETTES[hash_v % REMOTE_CLUB_PALETTES.size()]
		shirt_col = pal[0]
		accent_col = pal[1]
		pants_col = pal[2]
		cap_col = pal[3]
		skin_col = SKIN_TONES[hash_v % SKIN_TONES.size()]
		var build_w: float = 0.96 + float(hash_v % 5) * 0.02
		var build_h: float = 0.97 + float((hash_v / 5) % 4) * 0.02
		if _humanoid_root != null:
			_humanoid_root.scale = Vector3(build_w, build_h, build_w)

	if skin_id == "angler_batik_gold":
		shirt_col = Color(0.62, 0.40, 0.10)
		accent_col = Color(0.98, 0.86, 0.32)
	elif skin_id == "angler_emerald_subang":
		shirt_col = Color(0.11, 0.36, 0.24)
		accent_col = Color(0.95, 0.86, 0.45)
	elif skin_id == "angler_navy_pro":
		shirt_col = Color(0.12, 0.24, 0.46)
		accent_col = Color(0.96, 0.76, 0.20)
	elif skin_id == "jersey_merah_putih":
		shirt_col = Color(0.84, 0.12, 0.14)
		accent_col = Color(0.98, 0.98, 0.98)
		pants_col = Color(0.14, 0.15, 0.18)
	elif skin_id == "hoodie_malam_neon":
		shirt_col = Color(0.08, 0.11, 0.18)
		accent_col = Color(0.18, 0.96, 0.92)
		pants_col = Color(0.07, 0.08, 0.12)
	elif skin_id == "kemeja_jawara_sunda":
		shirt_col = Color(0.12, 0.12, 0.13)
		accent_col = Color(0.88, 0.68, 0.24)
		pants_col = Color(0.10, 0.10, 0.11)

	if hat_id == "bucket_empang":
		cap_col = Color(0.32, 0.40, 0.26)
	elif hat_id == "kacamata_pro":
		cap_col = Color(0.09, 0.18, 0.34)
	elif hat_id == "peci_jawara":
		cap_col = Color(0.03, 0.03, 0.04)

	_face_materials.clear()
	for bmesh: MeshInstance3D in [_body_mesh, _female_body_mesh]:
		if bmesh == null or bmesh.mesh == null:
			continue
		for s in range(bmesh.mesh.get_surface_count()):
			var base_mat: Material = bmesh.mesh.surface_get_material(s)
			if base_mat == null:
				continue
			if base_mat.resource_name == "Mat_IndonesianJersey" and base_mat is StandardMaterial3D:
				var j_pig := shirt_col.lightened(0.28) if (is_remote or skin_id != "angler_jacket_blue") else Color(1.0, 1.0, 1.0)
				var j_tmix := 0.56 if is_remote else (0.48 if skin_id != "angler_jacket_blue" else 0.0)
				var j_sh := _get_cached_angler_shader("jrs_%s_%.2f" % [j_pig.to_html(false), j_tmix], 3, j_pig, JerseyAtlasTex, true, j_tmix)
				bmesh.set_surface_override_material(s, j_sh)
			elif base_mat.resource_name == "Mat_Face":
				if is_remote:
					var rem_fcol := skin_col.lightened(0.45)
					var face_sh := _get_cached_angler_shader("face_rem_%s" % rem_fcol.to_html(false), 0, rem_fcol, FaceAtlasTex, false, 0.25)
					bmesh.set_surface_override_material(s, face_sh)
				else:
					var face_sh := ShaderMaterial.new()
					face_sh.shader = AnglerSurfaceShader
					face_sh.set_shader_parameter("surface_kind", 0)
					face_sh.set_shader_parameter("use_albedo_tex", true)
					face_sh.set_shader_parameter("albedo_tex", FaceAtlasTex)
					face_sh.set_shader_parameter("pigment", Color(1.0, 1.0, 1.0))
					face_sh.set_shader_parameter("tint_mix", 0.0)
					bmesh.set_surface_override_material(s, face_sh)
					_face_materials.append(face_sh)
			elif base_mat.resource_name.begins_with("Mat_Skin"):
				bmesh.set_surface_override_material(s, _get_cached_angler_shader("skin_" + skin_col.to_html(false), 0, skin_col))
			elif base_mat.resource_name.begins_with("Mat_ShirtPrimary"):
				bmesh.set_surface_override_material(s, _get_cached_angler_shader("shirt_" + shirt_col.to_html(false), 3, shirt_col, null, true, 0.0))
			elif base_mat.resource_name.begins_with("Mat_ShirtAccent"):
				bmesh.set_surface_override_material(s, _get_cached_solid_mat("acc_" + accent_col.to_html(false), accent_col, 0.50, 0.0))
			elif base_mat.resource_name.begins_with("Mat_Pants"):
				var cargo_tint := pants_col.lightened(0.55) if is_remote else Color(0.84, 0.86, 0.90)
				bmesh.set_surface_override_material(s, PBRLib.get_pbr_mat("cargo", cargo_tint, Vector3(3.6, 3.6, 3.6), 0.84, 0.0, 1.05))
			elif base_mat.resource_name.begins_with("Mat_Footwear"):
				bmesh.set_surface_override_material(s, PBRLib.get_pbr_mat("sneaker", Color(0.92, 0.94, 0.96), Vector3(4.2, 4.2, 4.2), 0.78, 0.0, 1.15))

	if _cap_mesh is MeshInstance3D:
		var cmi := _cap_mesh as MeshInstance3D
		if cmi.mesh != null:
			var mc := _get_cached_angler_shader("cap_" + cap_col.to_html(false), 2, cap_col)
			for s in range(cmi.mesh.get_surface_count()):
				var bm := cmi.mesh.surface_get_material(s)
				if bm != null and bm.resource_name.begins_with("Mat_Cap"):
					cmi.set_surface_override_material(s, mc)

	if _caping_mesh != null:
		_caping_mesh.visible = false
	if _peci_mesh != null:
		_peci_mesh.visible = false
	if _bucket_mesh != null:
		_bucket_mesh.visible = false
	if _glasses_mesh != null:
		_glasses_mesh.visible = false

	# Apply local saved character customization (or deterministic diverse male/female remote variety!)
	if is_remote:
		var rem_gender := "female" if (hash_v % 3 == 0) else "male"
		var rem_hairs := ["ponytail", "bob"] if rem_gender == "female" else ["short", "side_part"]
		var rem_hcolors := ["jet_black", "dark_brown", "chestnut", "burgundy"]
		var rem_skins := ["sawo_matang", "cerah", "kuning_langsat", "eksotis"]
		var rem_cap := (hash_v % 2 == 0)
		apply_character_customization(
			rem_gender,
			rem_hairs[(hash_v / 3) % rem_hairs.size()],
			rem_hcolors[(hash_v / 7) % rem_hcolors.size()],
			rem_skins[hash_v % rem_skins.size()],
			rem_cap
		)
	else:
		var custom := load_local_customization()
		apply_character_customization(
			String(custom["gender"]),
			String(custom["hairstyle"]),
			String(custom["hair_color"]),
			String(custom["skin_tone"]),
			bool(custom["wear_cap"])
		)


func set_rod_visible(vis: bool) -> void:
	if _rod_instance != null:
		_rod_instance.visible = vis


static func _get_cached_solid_mat(key: String, col: Color, rough: float, metal: float) -> StandardMaterial3D:
	if _solid_mat_cache.has(key):
		return _solid_mat_cache[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	_solid_mat_cache[key] = m
	return m


func apply_rod_tier_visual(rod_id: String) -> void:
	if _rod_instance == null:
		return
	var mats: Array = _rod_mat_cache.get(rod_id, [])
	if mats.is_empty():
		var blank_col := Color(0.24, 0.34, 0.22)
		var accent_col := Color(0.76, 0.78, 0.80)
		var metallic := 0.28
		var rough := 0.44
		match rod_id:
			"rod_bamboo_starter":
				blank_col = Color(0.46, 0.36, 0.20)
				accent_col = Color(0.26, 0.34, 0.22)
				metallic = 0.14
				rough = 0.54
			"rod_fiber_harian":
				blank_col = Color(0.14, 0.36, 0.58)
				accent_col = Color(0.84, 0.88, 0.92)
				metallic = 0.32
				rough = 0.36
			"rod_carbon_subang":
				blank_col = Color(0.12, 0.14, 0.18)
				accent_col = Color(0.96, 0.48, 0.14)
				metallic = 0.48
				rough = 0.28
			"rod_graphite_bogor":
				blank_col = Color(0.20, 0.16, 0.34)
				accent_col = Color(0.78, 0.86, 0.96)
				metallic = 0.56
				rough = 0.24
			"rod_titan_babon":
				blank_col = Color(0.14, 0.15, 0.17)
				accent_col = Color(0.96, 0.78, 0.22)
				metallic = 0.72
				rough = 0.20
			"rod_toray_monster":
				blank_col = Color(0.58, 0.08, 0.12)
				accent_col = Color(0.98, 0.86, 0.32)
				metallic = 0.74
				rough = 0.18
			"rod_raja_galatama":
				blank_col = Color(0.92, 0.72, 0.18)
				accent_col = Color(0.12, 0.13, 0.16)
				metallic = 0.86
				rough = 0.16
		var blank_mat := StandardMaterial3D.new()
		blank_mat.albedo_color = blank_col.lightened(0.32)
		blank_mat.albedo_texture = PBRLib.TEX_CARBON
		blank_mat.normal_enabled = true
		blank_mat.normal_texture = PBRLib.NRM_CARBON
		blank_mat.normal_scale = 1.05
		blank_mat.uv1_scale = Vector3(5.0, 5.0, 5.0)
		blank_mat.metallic = metallic
		blank_mat.roughness = rough
		var acc_mat := StandardMaterial3D.new()
		acc_mat.albedo_color = accent_col
		acc_mat.albedo_texture = PBRLib.TEX_METAL
		acc_mat.normal_enabled = true
		acc_mat.normal_texture = PBRLib.NRM_METAL
		acc_mat.normal_scale = 0.55
		acc_mat.uv1_scale = Vector3(3.0, 3.0, 3.0)
		acc_mat.metallic = clampf(metallic + 0.15, 0.2, 0.92)
		acc_mat.roughness = maxf(0.14, rough - 0.08)
		mats = [blank_mat, acc_mat]
		_rod_mat_cache[rod_id] = mats
	var blank_mat: StandardMaterial3D = mats[0]
	var acc_mat: StandardMaterial3D = mats[1]

	for child in _rod_instance.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var m_low := mi.name.to_lower()
		if "reel" in m_low or "spool" in m_low or "rotor" in m_low or "crank" in m_low or "bail" in m_low:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var bmat := mi.mesh.surface_get_material(s)
			var rname := bmat.resource_name if bmat != null else ""
			if "Blank" in rname or "Rod" in rname or "Shaft" in rname:
				mi.set_surface_override_material(s, blank_mat)
			elif "Guide" in rname or "Gold" in rname or "Accent" in rname:
				mi.set_surface_override_material(s, acc_mat)


func apply_reel_tier_visual(reel_id: String) -> void:
	if _rod_instance == null:
		return
	var mats: Array = _reel_mat_cache.get(reel_id, [])
	if mats.is_empty():
		var body_col := Color(0.24, 0.27, 0.31)
		var spool_col := Color(0.76, 0.80, 0.86)
		var metallic := 0.55
		var rough := 0.34
		var low := reel_id.to_lower()
		if "stella" in low or "raja" in low or "master" in low:
			body_col = Color(0.11, 0.12, 0.15)
			spool_col = Color(0.98, 0.80, 0.22)
			metallic = 0.90
			rough = 0.14
		elif "shimano" in low or "pro" in low or "titan" in low or "babon" in low:
			body_col = Color(0.18, 0.22, 0.28)
			spool_col = Color(0.95, 0.72, 0.20)
			metallic = 0.82
			rough = 0.20
		elif "daiwa" in low or "monster" in low or "toray" in low:
			body_col = Color(0.56, 0.10, 0.14)
			spool_col = Color(0.92, 0.84, 0.42)
			metallic = 0.80
			rough = 0.22
		elif "galatama" in low or "3000" in low or "subang" in low or "bogor" in low:
			body_col = Color(0.14, 0.42, 0.52)
			spool_col = Color(0.84, 0.92, 0.96)
			metallic = 0.74
			rough = 0.24
		elif "harian" in low or "2000" in low:
			body_col = Color(0.22, 0.34, 0.48)
			spool_col = Color(0.78, 0.84, 0.90)
			metallic = 0.62
			rough = 0.30
		var body_mat := StandardMaterial3D.new()
		body_mat.albedo_color = body_col.lightened(0.24)
		body_mat.albedo_texture = PBRLib.TEX_METAL
		body_mat.normal_enabled = true
		body_mat.normal_texture = PBRLib.NRM_METAL
		body_mat.normal_scale = 0.55
		body_mat.uv1_scale = Vector3(3.0, 3.0, 3.0)
		body_mat.metallic = metallic
		body_mat.roughness = rough
		var spool_mat := StandardMaterial3D.new()
		spool_mat.albedo_color = spool_col
		spool_mat.albedo_texture = PBRLib.TEX_METAL
		spool_mat.normal_enabled = true
		spool_mat.normal_texture = PBRLib.NRM_METAL
		spool_mat.normal_scale = 0.45
		spool_mat.uv1_scale = Vector3(3.0, 3.0, 3.0)
		spool_mat.metallic = clampf(metallic + 0.10, 0.4, 0.96)
		spool_mat.roughness = maxf(0.12, rough - 0.08)
		mats = [body_mat, spool_mat]
		_reel_mat_cache[reel_id] = mats
	var body_mat: StandardMaterial3D = mats[0]
	var spool_mat: StandardMaterial3D = mats[1]

	for child in _rod_instance.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var m_low := mi.name.to_lower()
		var is_reel_node := ("reel" in m_low or "spool" in m_low or "rotor" in m_low or "crank" in m_low or "bail" in m_low)
		for s in range(mi.mesh.get_surface_count()):
			var bmat := mi.mesh.surface_get_material(s)
			var rname := (bmat.resource_name if bmat != null else "").to_lower()
			if is_reel_node or "reel" in rname or "spool" in rname:
				var use_spool := ("spool" in m_low or "spool" in rname or "bail" in m_low or "crank" in m_low or "gold" in rname)
				mi.set_surface_override_material(s, spool_mat if use_spool else body_mat)


func show_net_catch(species: String) -> void:
	set_landing_net_visible(false)
	var fv_script := preload("res://scripts/fishing/FishVisualController.gd")
	var skey: String = fv_script.resolve_species_key(species)
	var model: PackedScene = fv_script.scene_for_species(skey)
	_net_catch = model.instantiate() as Node3D
	fv_script.apply_lifelike_wet_shader(_net_catch, skey)
	_net_catch.position = Vector3(0.0, -0.026, 1.51)
	_net_catch.scale = Vector3.ONE * 0.58
	_hand_net_instance.add_child(_net_catch)
	_hand_net_instance.show()
	var clips := _net_catch.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if clips:
		var cname := "net_scoop_thrash" if clips.has_animation("net_scoop_thrash") else "weigh_present"
		if clips.has_animation(cname):
			clips.play(cname)


func set_landing_net_visible(vis: bool) -> void:
	if not vis and is_instance_valid(_net_catch):
		_net_catch.queue_free()
		_net_catch = null
	if _hand_net_instance != null:
		_hand_net_instance.visible = vis


func set_rod_bend(bend_factor: float) -> void:
	_target_bend = clampf(bend_factor, -0.55, 1.18)


func set_fight_physics(line_out_mps: float, pull_dir: float, headshake: float = 0.0) -> void:
	_line_out_speed_mps = maxf(0.0, line_out_mps)
	_fish_pull_dir = clampf(pull_dir, -1.0, 1.0)
	_headshake_impulse = clampf(headshake, 0.0, 1.0)


func get_rod_tip_world_position() -> Vector3:
	if _rod_skeleton != null:
		var tip_idx := _rod_skeleton.find_bone("RodTip")
		if tip_idx >= 0:
			var pose_xf := _rod_skeleton.get_bone_global_pose(tip_idx)
			return _rod_skeleton.global_transform * (pose_xf * Vector3(0.0, 0.30, 0.0))
	if _rod_tip_marker != null:
		return _rod_tip_marker.global_position
	return global_position + Vector3(0.0, 1.6, 1.2)


func _auto_expression_for_anim(anim_name: String) -> void:
	if _expression_hold_timer > 0.0:
		return
	if anim_name in ["fish_fight", "rod_bending_heavy", "rod_pump_lift", "hook_setting", "casting_prepare", "reeling", "bobber_observation"]:
		set_facial_expression("focus")
	elif anim_name in ["fish_landing", "catch_celebration"]:
		set_facial_expression("happy", 3.4)
	elif anim_name in ["lost_fish", "missed_bite"]:
		set_facial_expression("shocked", 2.6)
	else:
		set_facial_expression("neutral")


func _travel_state_machine(clip_name: String) -> void:
	if _anim_player != null and _anim_player.has_animation(clip_name):
		if not _anim_player.active:
			_anim_player.active = true
		_remote_idle_freeze_timer = 0.0
		_anim_player.assigned_animation = clip_name
	if _sm_playback != null and _sm_states.has(clip_name):
		_sm_playback.travel(clip_name)
	elif _anim_player != null and _anim_player.has_animation(clip_name):
		_anim_player.play(clip_name, 0.20)


func play_blended(anim_name: String, blend_sec: float = 0.22, speed_scale: float = 1.0) -> void:
	if _anim_player == null or not _anim_player.has_animation(anim_name):
		return
	if anim_name in ["casting_prepare", "idle_standing", "walking", "walk_brisk", "rod_holding"]:
		set_landing_net_visible(false)
	if anim_name in ["casting_prepare", "idle_standing", "walking", "walk_brisk", "rod_holding", "landing_net_use"]:
		_one_shot_timer = 0.0
	if _one_shot_timer > 0.0 and LOOPING_ANIMS.has(anim_name):
		_fallback_loop_anim = anim_name
		return

	_auto_expression_for_anim(anim_name)

	# Drive dynamic Locomotion BlendSpace1D smoothly for idle_standing / walking / walk_brisk!
	if anim_name in ["idle_standing", "walking", "walk_brisk"] and _sm_playback != null and _sm_states.has("locomotion"):
		if anim_name == "idle_standing":
			_locomotion_speed_tgt = 0.0
		elif anim_name == "walking":
			_locomotion_speed_tgt = maxf(_locomotion_speed_tgt, 0.55)
		elif anim_name == "walk_brisk":
			_locomotion_speed_tgt = 1.0
		if _current_anim != anim_name:
			_current_anim = anim_name
			_sm_playback.travel("locomotion")
		if LOOPING_ANIMS.has(anim_name):
			_fallback_loop_anim = anim_name
		return

	if _current_anim == anim_name:
		if _anim_tree == null or not _anim_tree.active:
			_anim_player.speed_scale = speed_scale
		return
	_current_anim = anim_name
	var clip := _stance_clip(anim_name)
	_travel_state_machine(clip)
	if LOOPING_ANIMS.has(anim_name):
		_fallback_loop_anim = anim_name


func play_one_shot(anim_name: String, duration_sec: float, next_loop_anim: String, _blend_sec: float = 0.14) -> void:
	if _anim_player == null or not _anim_player.has_animation(anim_name):
		return
	_fallback_loop_anim = next_loop_anim
	_one_shot_timer = maxf(0.15, duration_sec)
	_current_anim = anim_name
	_auto_expression_for_anim(anim_name)
	var clip := _stance_clip(anim_name)
	if _anim_player != null and _anim_player.has_animation(clip):
		_anim_player.assigned_animation = clip
	if _sm_playback != null and _sm_states.has(clip):
		_sm_playback.start(clip)
	else:
		_anim_player.play(clip, 0.14, _anim_player.get_animation(clip).length / _one_shot_timer)


func _process(delta: float) -> void:
	# Ultra-fast LOD early-out for mid/far stationary remote anglers (dramatically boosts 50-player FPS!)
	if is_remote_actor:
		if _one_shot_timer <= 0.0 and _current_anim in ["idle_standing", "sitting_lapak", "waiting_bite", "rod_holding"]:
			_remote_idle_freeze_timer += delta
			if (lod_tier >= 2 or (_lod_low_preset and lod_tier >= 1)) and _remote_idle_freeze_timer > 0.35:
				if _anim_player != null and _anim_player.active:
					_anim_player.active = false
				if reel_grip.active:
					reel_grip.active = false
				return
		else:
			_remote_idle_freeze_timer = 0.0
			if _anim_player != null and not _anim_player.active:
				_anim_player.active = true

	if _hand_net_instance != null and _hand_net_instance.visible:
		var lifted := 0.0
		if _current_anim == "fish_landing":
			lifted = smoothstep(0.0, 0.68, 0.85 - _one_shot_timer)
		var reach := global_basis.z.normalized() * 1.38 + global_basis.x.normalized() * 0.32
		var rise := lerpf(-_hand_net_instance.global_position.y, 0.12, lifted)
		reach.y = rise
		_hand_net_instance.look_at(_hand_net_instance.global_position + reach, Vector3.UP, true)
		_hand_net_instance.scale = Vector3(1.0, 1.0, clampf(reach.length() / 1.25, 1.0, 1.45))

	if _expression_hold_timer > 0.0:
		_expression_hold_timer -= delta
		if _expression_hold_timer <= 0.0:
			_expression_hold_timer = 0.0
			_auto_expression_for_anim(_current_anim)

	if _one_shot_timer > 0.0:
		_one_shot_timer -= delta
		if _one_shot_timer <= 0.0:
			_one_shot_timer = 0.0
			set_landing_net_visible(false)
			var next_a := _fallback_loop_anim
			_current_anim = ""
			play_blended(next_a, 0.24)

	# Smoothly update Locomotion BlendSpace1D & Upper-Body Emote Blend2 on the always-active AnimationTree!
	if _anim_tree != null and _anim_tree.active:
		_locomotion_speed_cur = lerpf(_locomotion_speed_cur, _locomotion_speed_tgt, minf(1.0, delta * 9.0))
		_anim_tree.set("parameters/MainSM/locomotion/blend_position", _locomotion_speed_cur)
		if _upper_emote_timer > 0.0:
			_upper_emote_timer = maxf(0.0, _upper_emote_timer - delta)
			_upper_emote_blend = move_toward(_upper_emote_blend, 1.0, delta * 7.0)
		else:
			_upper_emote_blend = move_toward(_upper_emote_blend, 0.0, delta * 5.5)
		_anim_tree.set("parameters/UpperBlend/blend_amount", _upper_emote_blend)

	# Real 3D Eyelid Blink shutter every 2.8-5.4 seconds
	_blink_timer -= delta
	if _blink_timer <= 0.0:
		_blink_timer = randf_range(2.8, 5.4)
		_blink_dur = 0.13
	if _blink_dur > 0.0:
		_blink_dur = maxf(0.0, _blink_dur - delta)
		if _eyelid_mesh != null:
			_eyelid_mesh.visible = (_blink_dur > 0.02)
	elif _eyelid_mesh != null and _eyelid_mesh.visible:
		_eyelid_mesh.visible = false

	if not is_remote_actor and _rod_instance != null and _rod_instance.visible:
		# Rotate around the hand in angler space, preserving the animated grip.
		_lift = lerpf(_lift, motion_lift, 1.0 - exp(-delta * 14.0))
		_steer = lerpf(_steer, motion_steer, 1.0 - exp(-delta * 14.0))
		var hand := global_basis.inverse() * _rod_grip_attach.global_basis
		var turn := Basis.from_euler(Vector3(-_lift * 0.39, -_steer * 0.30, 0.0))
		_rod_instance.basis = hand.inverse() * turn * hand * _grip_rest
		reel_grip.rod_transform = _rod_instance.transform

	if _rod_skeleton != null and crank_bone >= 0 and (not is_remote_actor or (lod_tier == 0 and not _lod_low_preset)):
		var is_reeling_anim := _current_anim in ["reeling", "retrieve_line"]
		if is_reeling_anim:
			crank_phase = fmod(crank_phase + delta * TAU * 1.45, TAU)
			rotor_phase = fmod(rotor_phase + delta * TAU * 5.2, TAU)
		_rod_skeleton.set_bone_pose_rotation(crank_bone, crank_rest * Quaternion(Vector3.UP, crank_phase))
		if rotor_bone >= 0:
			_rod_skeleton.set_bone_pose_rotation(rotor_bone, rotor_rest * Quaternion(Vector3.UP, rotor_phase))
		if bail_bone >= 0:
			var target_bail := deg_to_rad(62.0) if (_current_anim in ["casting_prepare", "casting_release"]) else 0.0
			_bail_open_angle = move_toward(_bail_open_angle, target_bail, delta * 9.5)
			_rod_skeleton.set_bone_pose_rotation(bail_bone, bail_rest * Quaternion(Vector3.RIGHT, _bail_open_angle))
		if spool_bone >= 0:
			if _line_out_speed_mps > 0.10:
				spool_phase = fmod(spool_phase - delta * TAU * (1.8 + _line_out_speed_mps * 2.4), TAU)
			elif is_reeling_anim:
				spool_phase = fmod(spool_phase + delta * 0.25, TAU)
			_rod_skeleton.set_bone_pose_rotation(spool_bone, spool_rest * Quaternion(Vector3.UP, spool_phase))
			var osc_offset := sin(crank_phase * 0.65) * 0.0095 if is_reeling_anim else 0.0
			_rod_skeleton.set_bone_pose_position(spool_bone, spool_rest_pos + Vector3(0.0, 0.0, osc_offset))

		var gripping_foregrip := _current_anim in ["rod_pump_lift", "rod_bending_heavy", "hook_setting", "casting_prepare", "casting_release"]
		if gripping_foregrip:
			reel_grip.knob = Vector3(0.0, 0.0, 0.185)
			reel_grip.finger_curl_rad = -0.84
		else:
			var crank_pose := _rod_skeleton.get_bone_global_pose(crank_bone)
			var knob_local := crank_pose * Vector3(0.0, 0.051, 0.025)
			reel_grip.knob = knob_local
			reel_grip.finger_curl_rad = -0.92 if is_reeling_anim else -0.68
		var holding := _rod_instance.visible and _current_anim in ["rod_holding", "waiting_bite", "bobber_observation", "casting_prepare", "casting_release", "hook_setting", "fish_fight", "rod_bending_heavy", "rod_pump_lift", "line_pay_out", "reeling", "retrieve_line"]
		reel_grip.influence = move_toward(reel_grip.influence, float(holding), delta * 7.5)
		reel_grip.active = reel_grip.influence > 0.0

	# Physics-driven damped spring-mass parabolic 5-bone rod flex + lateral pull sway + fish headshake harmonics
	var dt := minf(delta, 0.05)
	_headshake_phase += dt * (18.0 + _headshake_impulse * 14.0)
	var headshake_kick := sin(_headshake_phase) * _headshake_impulse * 0.095 if _target_bend > 0.20 else 0.0
	var spring_k := 135.0
	var damping := 16.5
	var accel := (_target_bend + headshake_kick - _current_bend) * spring_k - _bend_velocity * damping
	_bend_velocity += accel * dt
	_current_bend = clampf(_current_bend + _bend_velocity * dt, -0.62, 1.28)

	var target_lat := _fish_pull_dir * clampf(_current_bend, 0.0, 1.0) * 0.55 if _target_bend > 0.15 else 0.0
	var lat_accel := (target_lat - _lateral_bend) * 90.0 - _lateral_vel * 14.0
	_lateral_vel += lat_accel * dt
	_lateral_bend = clampf(_lateral_bend + _lateral_vel * dt, -0.65, 0.65)
	_headshake_impulse = move_toward(_headshake_impulse, 0.0, dt * 1.4)
	_line_out_speed_mps = move_toward(_line_out_speed_mps, 0.0, dt * 2.5)

	if _rod_skeleton != null:
		var seg_weights := [
			["RodSeg1", 5.8, 3.0],
			["RodSeg2", 11.0, 6.5],
			["RodSeg3", 16.2, 10.5],
			["RodTip", 20.5, 14.0],
		]
		for pair in seg_weights:
			var bidx := _rod_skeleton.find_bone(pair[0])
			if bidx >= 0:
				var pitch_rad := deg_to_rad(-float(pair[1]) * _current_bend)
				var yaw_rad := deg_to_rad(float(pair[2]) * _lateral_bend)
				_rod_skeleton.set_bone_pose_rotation(bidx, Quaternion.from_euler(Vector3(pitch_rad, 0.0, yaw_rad)))
