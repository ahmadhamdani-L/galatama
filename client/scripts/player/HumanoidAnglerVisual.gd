extends Node3D
class_name HumanoidAnglerVisual
## Shared rigged Indonesian humanoid angler + 5-bone flexible spinning rod + handheld landing net component.
## Used by both LocalPlayer and RemotePlayer so all capsule placeholders are 100% eliminated and all fishing animations blend smoothly.

const HumanoidScene := preload("res://assets/models/angler_humanoid.glb")
const SpinningRodScene := preload("res://assets/models/fishing_rod_spinning.glb")
const HandNetScene := preload("res://assets/models/landing_net_hand.glb")

const LOOPING_ANIMS := {
	"idle_standing": true,
	"walking": true,
	"turning": true,
	"sitting_lapak": true,
	"looking_pond": true,
	"rod_holding": true,
	"waiting_bite": true,
	"bobber_observation": true,
	"fish_fight": true,
	"reeling": true,
	"rod_bending_heavy": true,
	"catch_celebration": true,
}

const ReelGrip := preload("res://scripts/player/ReelGrip.gd")
var reel_grip := ReelGrip.new()
var crank_bone := -1
var crank_phase := 0.0

var standing_cast := false

func set_stance(standing: bool) -> void:
	if standing_cast == standing:
		return
	standing_cast = standing
	_one_shot_timer = 0.0
	_current_anim = ""
	play_blended("waiting_bite", 0.42)


func _stance_clip(action: String) -> String:
	if standing_cast and _anim_player.has_animation("stand_" + action):
		return "stand_" + action
	return action


var _humanoid_root: Node3D
var _skeleton: Skeleton3D
var _anim_player: AnimationPlayer
var _body_mesh: MeshInstance3D
var _cap_mesh: Node3D
var _caping_mesh: Node3D

var _rod_grip_attach: BoneAttachment3D
var _rod_instance: Node3D
var _rod_skeleton: Skeleton3D
var _rod_tip_marker: Marker3D

var _left_hand_attach: BoneAttachment3D
var _hand_net_instance: Node3D

var _current_anim: String = ""
var _one_shot_timer: float = 0.0
var _fallback_loop_anim: String = "idle_standing"
var _current_bend: float = 0.0
var _target_bend: float = 0.0


func _ready() -> void:
	_humanoid_root = HumanoidScene.instantiate() as Node3D
	add_child(_humanoid_root)

	_skeleton = _humanoid_root.get_node_or_null("AnglerRig/Skeleton3D") as Skeleton3D
	_anim_player = _humanoid_root.get_node_or_null("AnimationPlayer") as AnimationPlayer
	_body_mesh = _humanoid_root.get_node_or_null("AnglerRig/Skeleton3D/AnglerBodyMesh") as MeshInstance3D
	_cap_mesh = _humanoid_root.get_node_or_null("AnglerRig/Skeleton3D/HatCapMesh") as Node3D
	_caping_mesh = _humanoid_root.get_node_or_null("AnglerRig/Skeleton3D/HatCapingMesh") as Node3D

	_configure_animation_loops()
	_attach_equipment_to_hands()
	play_blended("idle_standing")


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

	# 1. Right Hand Spinning Rod & Reel Socket
	_rod_grip_attach = BoneAttachment3D.new()
	_rod_grip_attach.bone_name = "RodGrip"
	_skeleton.add_child(_rod_grip_attach)

	_rod_instance = SpinningRodScene.instantiate() as Node3D
	# Align rod +Z blank along RodGrip +Y and roll 145 deg so spinning reel & line guides hang directly underneath
	_rod_instance.rotation_degrees = Vector3(-90.0, 145.0, 0.0)
	_rod_instance.visible = false
	_rod_grip_attach.add_child(_rod_instance)

	_rod_skeleton = _rod_instance.get_node_or_null("SpinningRodRig/Skeleton3D") as Skeleton3D
	_rod_tip_marker = Marker3D.new()
	_rod_tip_marker.position = Vector3(0.0, 0.0, 2.13)
	_rod_instance.add_child(_rod_tip_marker)
	crank_bone = _rod_skeleton.find_bone("ReelCrank")
	reel_grip.influence = 0.0
	reel_grip.rod_transform = _rod_instance.transform
	_skeleton.add_child(reel_grip)

	# 2. Left Hand Serokan (Landing Net) Socket
	_left_hand_attach = BoneAttachment3D.new()
	_left_hand_attach.bone_name = "Hand.L"
	_skeleton.add_child(_left_hand_attach)

	_hand_net_instance = HandNetScene.instantiate() as Node3D
	_hand_net_instance.rotation_degrees = Vector3(-75.0, 0.0, 0.0)
	_hand_net_instance.visible = false
	_left_hand_attach.add_child(_hand_net_instance)


func apply_appearance(skin_id: String, hat_id: String, is_remote: bool = false) -> void:
	# Local angler wears the sleek Black & Crimson-Red Tournament Jersey (matching reference image!);
	# remote competitors wear distinct Navy-Blue / Gold tournament jerseys so peers stand out naturally.
	var shirt_col := Color(0.11, 0.12, 0.15) if not is_remote else Color(0.14, 0.24, 0.44)
	var accent_col := Color(0.84, 0.14, 0.15) if not is_remote else Color(0.92, 0.72, 0.18)
	if skin_id == "angler_batik_gold":
		shirt_col = Color(0.62, 0.40, 0.10)
		accent_col = Color(0.98, 0.86, 0.32)

	if _body_mesh != null and _body_mesh.mesh != null:
		for s in range(_body_mesh.mesh.get_surface_count()):
			var base_mat := _body_mesh.mesh.surface_get_material(s)
			if base_mat == null:
				continue
			if base_mat.resource_name == "Mat_IndonesianJersey" and base_mat is StandardMaterial3D:
				var jersey := base_mat.duplicate() as StandardMaterial3D
				jersey.normal_enabled = true
				jersey.normal_texture = preload("res://assets/jersey_folds.png")
				jersey.normal_scale = 0.58
				jersey.roughness = 0.86
				_body_mesh.set_surface_override_material(s, jersey)
			elif base_mat.resource_name.begins_with("Mat_ShirtPrimary"):
				var m := StandardMaterial3D.new()
				m.albedo_color = shirt_col
				m.roughness = 0.68
				_body_mesh.set_surface_override_material(s, m)
			elif base_mat.resource_name.begins_with("Mat_ShirtAccent"):
				var ma := StandardMaterial3D.new()
				ma.albedo_color = accent_col
				ma.roughness = 0.52
				_body_mesh.set_surface_override_material(s, ma)

	var use_caping := (hat_id == "caping_sunda")
	if _caping_mesh != null:
		_caping_mesh.visible = use_caping
	if _cap_mesh != null:
		_cap_mesh.visible = not use_caping


func set_rod_visible(vis: bool) -> void:
	if _rod_instance != null:
		_rod_instance.visible = vis


var _net_catch: Node3D

func show_net_catch(species: String) -> void:
	set_landing_net_visible(false)
	var model := preload("res://assets/models/lele_galatama.glb") if "lele" in species or "patin" in species else preload("res://assets/models/ikan_mas_galatama.glb")
	_net_catch = model.instantiate() as Node3D
	_net_catch.position = Vector3(0.0, -0.026, 1.51)
	_net_catch.scale = Vector3.ONE * 0.54
	_hand_net_instance.add_child(_net_catch)
	_hand_net_instance.show()
	var clips := _net_catch.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if clips and clips.has_animation("weigh_present"):
		clips.play("weigh_present")


func set_landing_net_visible(vis: bool) -> void:
	if not vis and is_instance_valid(_net_catch):
		_net_catch.queue_free()
		_net_catch = null
	if _hand_net_instance != null:
		_hand_net_instance.visible = vis


func set_rod_bend(bend_factor: float) -> void:
	_target_bend = clampf(bend_factor, -0.55, 1.15)


func get_rod_tip_world_position() -> Vector3:
	if _rod_skeleton != null:
		var tip_idx := _rod_skeleton.find_bone("RodTip")
		if tip_idx >= 0:
			var pose_xf := _rod_skeleton.get_bone_global_pose(tip_idx)
			# Bone tail is +0.30m along local +Y of RodTip bone
			return _rod_skeleton.global_transform * (pose_xf * Vector3(0.0, 0.30, 0.0))
	if _rod_tip_marker != null:
		return _rod_tip_marker.global_position
	return global_position + Vector3(0.0, 1.6, 1.2)


func play_blended(anim_name: String, blend_sec: float = 0.22, speed_scale: float = 1.0) -> void:
	if _anim_player == null or not _anim_player.has_animation(anim_name):
		return
	if anim_name in ["casting_prepare", "idle_standing", "walking", "rod_holding"]:
		set_landing_net_visible(false)
	if anim_name in ["casting_prepare", "idle_standing", "walking", "rod_holding", "landing_net_use"]:
		_one_shot_timer = 0.0
	if _one_shot_timer > 0.0 and LOOPING_ANIMS.has(anim_name):
		_fallback_loop_anim = anim_name
		return
	if _current_anim == anim_name:
		_anim_player.speed_scale = speed_scale
		return
	_current_anim = anim_name
	_anim_player.play(_stance_clip(anim_name), blend_sec, speed_scale)
	if LOOPING_ANIMS.has(anim_name):
		_fallback_loop_anim = anim_name


func play_one_shot(anim_name: String, duration_sec: float, next_loop_anim: String, blend_sec: float = 0.14) -> void:
	if _anim_player == null or not _anim_player.has_animation(anim_name):
		return
	_fallback_loop_anim = next_loop_anim
	_one_shot_timer = maxf(0.15, duration_sec)
	_current_anim = anim_name
	var clip := _stance_clip(anim_name)
	_anim_player.play(clip, blend_sec, _anim_player.get_animation(clip).length / _one_shot_timer)


func _process(delta: float) -> void:
	if _hand_net_instance != null and _hand_net_instance.visible:
		# Keep the hoop upright as the wrist turns. Dip before lifting the catch.
		var lifted := 0.0
		if _current_anim == "fish_landing":
			lifted = smoothstep(0.0, 0.68, 0.85 - _one_shot_timer)
		var reach := global_basis.z.normalized() * 1.38 + global_basis.x.normalized() * 0.32
		var rise := lerpf(-_hand_net_instance.global_position.y, 0.12, lifted)
		reach.y = rise
		_hand_net_instance.look_at(_hand_net_instance.global_position + reach, Vector3.UP, true)
		_hand_net_instance.scale = Vector3(1.0, 1.0, clampf(reach.length() / 1.25, 1.0, 1.45))

	if _one_shot_timer > 0.0:
		_one_shot_timer -= delta
		if _one_shot_timer <= 0.0:
			_one_shot_timer = 0.0
			set_landing_net_visible(false)
			var next_a := _fallback_loop_anim
			_current_anim = ""
			play_blended(next_a, 0.24)

	if crank_bone >= 0:
		if _current_anim in ["reeling", "retrieve_line"]:
			crank_phase = fmod(crank_phase + delta * TAU * 1.4, TAU)
		_rod_skeleton.set_bone_pose_rotation(crank_bone, Quaternion(Vector3.UP, crank_phase))
		var axle := Vector3(0.022, -0.075, -0.005)
		var offset := Vector3(0.048, -0.025, -0.010)
		reel_grip.knob = axle + offset.rotated(Vector3.RIGHT, crank_phase)
		var holding := _rod_instance.visible and _current_anim in ["rod_holding", "waiting_bite", "bobber_observation", "casting_prepare", "casting_release", "hook_setting", "fish_fight", "rod_bending_heavy", "reeling", "retrieve_line"]
		reel_grip.influence = move_toward(reel_grip.influence, float(holding), delta * 7.0)
		reel_grip.active = reel_grip.influence > 0

	# Smoothly interpolate parabolic 5-bone rod flex
	_current_bend = lerpf(_current_bend, _target_bend, minf(1.0, delta * 12.0))
	if _rod_skeleton != null:
		var seg_weights := [
			["RodSeg1", 5.5],
			["RodSeg2", 10.5],
			["RodSeg3", 15.5],
			["RodTip", 19.5],
		]
		for pair in seg_weights:
			var bidx := _rod_skeleton.find_bone(pair[0])
			if bidx >= 0:
				var pitch_rad := deg_to_rad(-float(pair[1]) * _current_bend)
				_rod_skeleton.set_bone_pose_rotation(bidx, Quaternion.from_euler(Vector3(pitch_rad, 0.0, 0.0)))
