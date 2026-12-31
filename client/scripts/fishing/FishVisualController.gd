extends Node3D
## Renders high-detail rigged 3D Indonesian Galatama Lele (lele_galatama.glb with flattened broad head,
## 8 barbels, gills, dorsal/pectoral/caudal fins, wet mottled skin) and Carp (ikan_mas_galatama.glb):
## 1) Non-uniform morphological size variations (Small / Medium / Large / Babon / Rare Trophy) cruising underwater
## 2) Active hooked fish struggling near the surface during fight (mouth-hooked vs sideways foul-hooked!)
## 3) Close-up 3D Judge Hook-Location & Weigh-In presentation showing exact hook region (Mulut vs Badan/Ekor/Sirip/Insang)
## 4) Object-pooled 3D water splash crown bursts. Zero primitive CapsuleMesh fish!

const LeleScene := preload("res://assets/models/lele_galatama.glb")
const CarpScene := preload("res://assets/models/ikan_mas_galatama.glb")
const PatinScene := preload("res://assets/models/patin_jambal.glb")
const BawalScene := preload("res://assets/models/bawal_merah.glb")
const GurameScene := preload("res://assets/models/fish_gurame.glb")
const NilaScene := preload("res://assets/models/fish_nila.glb")
const ArapaimaScene := preload("res://assets/models/fish_arapaima.glb")
const HumanoidScene := preload("res://assets/models/angler_humanoid.glb")
const WetFishShader := preload("res://shaders/fish_wet_skin.gdshader")
const FishTexLele := preload("res://assets/textures/fish_lele_albedo.png")
const FishTexCarp := preload("res://assets/textures/fish_carp_albedo.png")
const FishTexBawal := preload("res://assets/textures/fish_bawal_albedo.png")
const FishTexPatin := preload("res://assets/textures/fish_patin_albedo.png")
const FishTexGurame := preload("res://assets/textures/fish_gurame_albedo.png")
const FishTexNila := preload("res://assets/textures/fish_nila_albedo.png")
const FishTexArapaima := preload("res://assets/textures/fish_arapaima_albedo.png")
const ALL_SPECIES_KEYS := ["lele", "carp", "patin", "bawal", "gurame", "nila", "arapaima"]

const POOL_SIZE: int = 10

var _fight_model := ""
var _fight_size := ""
var _ambient_fish: Array[Node3D] = []
var _fish_zones: Array[float] = []
var _fish_phases: Array[float] = []

var _fight_fish_root: Node3D
var _fight_fish_lele: Node3D
var _fight_fish_carp: Node3D
var _fight_fish_patin: Node3D
var _fight_fish_bawal: Node3D
var _fight_fish_models: Dictionary = {}
var _fight_fish_anims: Dictionary = {}
var _fight_ribbon_tag: Node3D
var _fight_fish_anim: AnimationPlayer
var _fight_fish_carp_anim: AnimationPlayer
var _fight_active: bool = false
var _fight_foul: bool = false
var _fight_splash_cd: float = 0.0
var _mid_jump_elapsed: float = -1.0
var _mid_jump_dur: float = 0.56
var _mid_jump_height: float = 0.65
var _mid_jump_cd: float = 2.4
var _mid_jump_roll_dir: float = 1.0
var _ambient_leap_idx: int = -1
var _ambient_leap_t: float = 0.0
var _ambient_leap_cd: float = 9.5
var _breach_tween: Tween = null

var _approach_fish_root: Node3D
var _approach_models: Dictionary = {}
var _approach_timer: float = 0.0
var _approach_target: Vector3 = Vector3.ZERO
var _approach_origin: Vector3 = Vector3.ZERO

var _inspect_root: Node3D
var _inspect_turntable: Node3D
var _inspect_lele: Node3D
var _inspect_carp: Node3D
var _inspect_patin: Node3D
var _inspect_bawal: Node3D
var _inspect_models: Dictionary = {}
var _inspect_ribbon_tag: Node3D
var _inspect_hook_pin: Node3D
var _panitia_judge: Node3D
var _scale_cam := Camera3D.new()
var _return_cam: Camera3D
var _display := Label3D.new()
var _tray := Node3D.new()
var _sling_root := Node3D.new()
var _hook_halo_mat: StandardMaterial3D
var _inspect_timer: float = 0.0
var _inspect_user_yaw: float = 0.0

var _splash_pool: Array[Node3D] = []

var _splash_cursor: int = 0


func _ready() -> void:
	_build_underwater_galatama_fish()
	_build_active_fight_fish_actor()
	_build_approaching_fish_actor()
	_build_catch_inspection_actor()
	_build_splash_pool()
	# Hidden preloaded variants should not advance skeletons.
	for player in find_children("*", "AnimationPlayer", true, false):
		var model := player.get_parent() as Node3D
		if model != null:
			player.active = model.is_visible_in_tree()
			model.visibility_changed.connect(func(): player.active = model.is_visible_in_tree())


func _build_approaching_fish_actor() -> void:
	# Dedicated underwater 3D fish swimming up to inspect/nose the angler's bait before biting (#15)!
	_approach_fish_root = Node3D.new()
	_approach_fish_root.visible = false
	add_child(_approach_fish_root)
	for skey in ALL_SPECIES_KEYS:
		var inst := scene_for_species(skey).instantiate() as Node3D
		apply_lifelike_wet_shader(inst, skey)
		apply_fish_morphology(inst, "medium")
		inst.visible = (skey == "lele")
		var ap := inst.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if ap != null and ap.has_animation("swim_cruise"):
			var a := ap.get_animation("swim_cruise")
			if a != null:
				a.loop_mode = Animation.LOOP_LINEAR
			ap.play("swim_cruise", 0.0, 1.1)
		_approach_fish_root.add_child(inst)
		_approach_models[skey] = inst


func show_approaching_fish(bobber_world_pos: Vector3, fish_family: String = "lele", cue: String = "water_ripple") -> void:
	if _approach_fish_root == null or _fight_active:
		return
	var skey := resolve_species_key(fish_family)
	for k in _approach_models.keys():
		var m: Node3D = _approach_models[k]
		if m != null:
			m.visible = (String(k) == skey)
	_approach_target = Vector3(bobber_world_pos.x, -0.14 if cue == "subtle_nibble" else -0.22, bobber_world_pos.z)
	if not _approach_fish_root.visible:
		var ang := randf_range(0.0, TAU)
		_approach_origin = _approach_target + Vector3(cos(ang) * 1.65, -0.14, sin(ang) * 1.65)
		_approach_fish_root.global_position = _approach_origin
	_approach_fish_root.visible = true
	_approach_timer = 2.4


func hide_approaching_fish() -> void:
	_approach_timer = 0.0
	if _approach_fish_root != null:
		_approach_fish_root.visible = false


static func set_fish_thrash_shader(fish_instance: Node3D, intensity: float) -> void:
	if fish_instance == null:
		return
	for c in fish_instance.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var om := mi.get_surface_override_material(s)
			if om is ShaderMaterial:
				(om as ShaderMaterial).set_shader_parameter("thrash_intensity", clampf(intensity, 0.0, 1.0))


func trigger_water_splash(world_pos: Vector3, intensity: float = 1.0) -> void:
	if _splash_pool.is_empty():
		return
	var idx := _splash_cursor
	_splash_cursor = (_splash_cursor + 1) % _splash_pool.size()
	var root := _splash_pool[idx]
	root.global_position = Vector3(world_pos.x, 0.03, world_pos.z)
	root.scale = Vector3.ONE * clampf(intensity, 0.6, 1.8)
	root.visible = true
	(root as CPUParticles3D).restart()
	(root as CPUParticles3D).emitting = true


## Applies unmistakable anatomical proportions scaling smoothly from real weight_kg + size_tier
## (Kecil ~1.5kg -> Sedang ~3.5kg -> Besar ~5.5kg -> Babon ~8kg -> Indukan Raja Trophy >10kg)!
static func apply_fish_morphology(fish_instance: Node3D, size_tier: String, weight_kg: float = -1.0) -> void:
	if fish_instance == null:
		return
	var eff_w: float = weight_kg
	if eff_w <= 0.0:
		match size_tier:
			"small":
				eff_w = 1.6
			"medium":
				eff_w = 3.4
			"large":
				eff_w = 5.8
			"babon":
				eff_w = 8.4
			"rare_trophy":
				eff_w = 11.8
			_:
				eff_w = 3.6
	# Continuous weight-driven growth curve: Babon (>7kg) & Trophy (>10kg) look dramatically bigger & thicker than Kecil (<2.4kg)!
	var w_norm: float = clampf((eff_w - 1.2) / 11.0, 0.0, 1.0)
	var len_s: float = lerpf(0.48, 1.34, pow(w_norm, 0.82))
	var width_s: float = lerpf(0.42, 1.52, pow(w_norm, 0.92))
	var belly_s: float = lerpf(0.42, 1.58, pow(w_norm, 0.95))
	var head_broad: float = lerpf(0.92, 1.28, w_norm)

	if size_tier == "babon":
		len_s = maxf(len_s, 1.14)
		width_s = maxf(width_s, 1.32)
		belly_s = maxf(belly_s, 1.38)
		head_broad = maxf(head_broad, 1.22)
	elif size_tier == "rare_trophy":
		len_s = maxf(len_s, 1.28)
		width_s = maxf(width_s, 1.48)
		belly_s = maxf(belly_s, 1.54)
		head_broad = maxf(head_broad, 1.28)

	fish_instance.scale = Vector3(width_s, belly_s, len_s)
	var skel := fish_instance.get_node_or_null("LeleRig/Skeleton3D") as Skeleton3D
	if skel != null:
		var head_idx := skel.find_bone("FishHead")
		if head_idx >= 0:
			skel.set_bone_pose_scale(head_idx, Vector3(head_broad, 1.0, 1.0))


static func resolve_species_key(species_or_family: String, fallback := "lele") -> String:
	var low := species_or_family.to_lower()
	if "arapaima" in low:
		return "arapaima"
	if "gurame" in low or "gourami" in low:
		return "gurame"
	if "nila" in low or "tilapia" in low:
		return "nila"
	if "patin" in low or "jambal" in low or "pangasius" in low:
		return "patin"
	if "lele" in low or "catfish" in low:
		return "lele"
	if "bawal" in low or "pacu" in low:
		return "bawal"
	if "ikan_mas" in low or "ikan mas" in low or "carp" in low or low == "mas":
		return "carp"
	return fallback


static func scene_for_species(species_key: String) -> PackedScene:
	match resolve_species_key(species_key):
		"carp":
			return CarpScene
		"patin":
			return PatinScene
		"bawal":
			return BawalScene
		"gurame":
			return GurameScene
		"nila":
			return NilaScene
		"arapaima":
			return ArapaimaScene
		_:
			return LeleScene


static func texture_for_species(species_key: String) -> Texture2D:
	match resolve_species_key(species_key):
		"carp":
			return FishTexCarp
		"patin":
			return FishTexPatin
		"bawal":
			return FishTexBawal
		"gurame":
			return FishTexGurame
		"nila":
			return FishTexNila
		"arapaima":
			return FishTexArapaima
		_:
			return FishTexLele


static func apply_lifelike_wet_shader(fish_instance: Node3D, species_spec: Variant = "lele") -> void:
	if fish_instance == null:
		return
	var skey: String = "carp" if (typeof(species_spec) == TYPE_BOOL and bool(species_spec)) else ("lele" if typeof(species_spec) == TYPE_BOOL else resolve_species_key(String(species_spec)))
	var sp_tex: Texture2D = texture_for_species(skey)
	for c in fish_instance.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var bmat := mi.mesh.surface_get_material(s)
			if bmat == null:
				continue
			var rname := bmat.resource_name
			if "Iris" in rname or "Pupil" in rname or "Eye" in rname or "Barbel" in rname or "Mouth" in rname:
				continue
			var sh := ShaderMaterial.new()
			sh.shader = WetFishShader
			sh.set_shader_parameter("use_albedo_tex", sp_tex != null)
			if sp_tex != null:
				sh.set_shader_parameter("albedo_tex", sp_tex)
			if "Fin" in rname:
				sh.set_shader_parameter("species_kind", 2)
				if bmat is BaseMaterial3D:
					sh.set_shader_parameter("primary_tint", bmat.albedo_color)
			elif skey == "carp":
				sh.set_shader_parameter("species_kind", 1)
			elif skey == "patin":
				sh.set_shader_parameter("species_kind", 3)
			elif skey == "bawal":
				sh.set_shader_parameter("species_kind", 4)
			else:
				sh.set_shader_parameter("species_kind", 0)
			sh.set_shader_parameter("wetness", 0.95)
			mi.set_surface_override_material(s, sh)


static func _make_jackpot_ribbon_tag() -> Node3D:
	var tag_root := Node3D.new()
	var red_mat := StandardMaterial3D.new()
	red_mat.albedo_color = Color(0.95, 0.14, 0.16)
	red_mat.emission_enabled = true
	red_mat.emission = Color(0.45, 0.05, 0.06)
	red_mat.roughness = 0.35
	var gold_mat := StandardMaterial3D.new()
	gold_mat.albedo_color = Color(0.98, 0.82, 0.20)
	gold_mat.metallic = 0.65
	gold_mat.roughness = 0.25

	var knot := MeshInstance3D.new()
	var ks := CylinderMesh.new()
	ks.top_radius = 0.012
	ks.bottom_radius = 0.014
	ks.height = 0.022
	ks.material = gold_mat
	knot.mesh = ks
	tag_root.add_child(knot)

	for side in [-1.0, 1.0]:
		var streamer := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(0.024, 0.125, 0.005)
		pm.material = red_mat
		streamer.mesh = pm
		streamer.position = Vector3(side * 0.028, 0.056, -0.028)
		streamer.rotation_degrees = Vector3(-28.0, side * 14.0, side * -34.0)
		tag_root.add_child(streamer)
	tag_root.visible = false
	return tag_root


func update_active_fight_fish(world_pos: Vector3, angler_pos: Vector3, size_tier: String, hook_location: String, distance_m: float, fish_family: String = "catfish", has_ribbon: bool = false, phase: String = "", headshake: float = 0.0) -> void:
	hide_approaching_fish()
	if _fight_fish_root == null:
		return
	_fight_active = true
	_fight_foul = (hook_location != "" and hook_location != "mouth")
	_fight_fish_root.visible = distance_m < 24.5

	var skey := resolve_species_key(fish_family)
	var active_fish: Node3D = _fight_fish_models.get(skey, _fight_fish_lele)
	var active_anim: AnimationPlayer = _fight_fish_anims.get(skey, _fight_fish_anim)
	if skey != _fight_model or size_tier != _fight_size:
		_fight_model = skey
		_fight_size = size_tier
		for k in _fight_fish_models:
			_fight_fish_models[k].visible = k == skey
		apply_fish_morphology(active_fish, size_tier)
		set_fish_thrash_shader(active_fish, 0.92)
	if _fight_ribbon_tag != null:
		_fight_ribbon_tag.visible = has_ribbon
		var rib_y := 0.19 if skey == "bawal" else (0.14 if skey == "carp" else (0.11 if skey == "patin" else 0.08))
		_fight_ribbon_tag.position = Vector3(0.0, rib_y * active_fish.scale.y, -0.26 * active_fish.scale.z)

	# Trigger dramatic mid-pond surface jump / tail-slap during explosive runs or heavy headshakes!
	var can_jump := _mid_jump_elapsed < 0.0 and _mid_jump_cd <= 0.0 and distance_m > 3.0 and distance_m < 21.5
	var jump_trigger := (phase in ["fish_run", "recovery_burst"] and headshake >= 0.48) or headshake >= 0.78
	if can_jump and jump_trigger:
		_mid_jump_elapsed = 0.0
		_mid_jump_dur = 0.62 if skey in ["patin", "bawal", "arapaima"] else 0.50
		var tier_boost := 1.25 if size_tier in ["babon", "rare_trophy"] else (1.05 if size_tier == "large" else 0.85)
		var sp_base := 0.86 if skey in ["arapaima", "bawal", "patin"] else (0.64 if skey == "carp" else 0.42)
		_mid_jump_height = clampf(sp_base * tier_boost, 0.36, 1.05)
		_mid_jump_roll_dir = 1.0 if randf() > 0.5 else -1.0
		_mid_jump_cd = randf_range(3.6, 6.2)
		trigger_water_splash(world_pos, 1.35)
		if RoomManager._arena_node != null and RoomManager._arena_node.has_method("register_water_splash"):
			RoomManager._arena_node.register_water_splash(world_pos, 1.30)
		AudioManager.play_fish_thrash(false)

	# Keep struggling hooked fish breaking the water surface clearly with dorsal fin, head, tail boils & mid-pond jumps!
	var boil_bob: float = sin(Time.get_ticks_msec() * 0.014) * 0.028
	var submerge_y: float = lerpf(0.035, -0.075, clampf(distance_m / 15.0, 0.0, 1.0)) + boil_bob
	var jump_pitch := 0.0
	var jump_roll := 0.35 if _fight_foul else 0.0
	if _mid_jump_elapsed >= 0.0:
		var u := clampf(_mid_jump_elapsed / maxf(0.1, _mid_jump_dur), 0.0, 1.0)
		var arc := 4.0 * u * (1.0 - u)
		submerge_y = lerpf(-0.04, _mid_jump_height, arc)
		jump_pitch = lerpf(-0.55, 0.52, u)
		jump_roll += sin(u * PI * 2.0) * 0.48 * _mid_jump_roll_dir
	_fight_fish_root.global_position = Vector3(world_pos.x, submerge_y, world_pos.z)

	var to_angler := angler_pos - world_pos
	to_angler.y = 0.0
	if to_angler.length_squared() > 0.01:
		var base_yaw := atan2(to_angler.x, to_angler.z)
		_fight_fish_root.rotation.y = base_yaw + (PI * 0.48 if _fight_foul else 0.0)
		_fight_fish_root.rotation.x = jump_pitch
		_fight_fish_root.rotation.z = jump_roll

	if active_anim != null:
		var target_clip := "fight_foul" if (_fight_foul and active_anim.has_animation("fight_foul")) else ("fight_mouth" if active_anim.has_animation("fight_mouth") else "swim_cruise")
		if distance_m <= 2.7 and active_anim.has_animation("net_scoop_thrash"):
			target_clip = "net_scoop_thrash"
		if active_anim.current_animation != target_clip and active_anim.has_animation(target_clip):
			var anim := active_anim.get_animation(target_clip)
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR
			active_anim.play(target_clip, 0.15, 1.45)


func hide_active_fight_fish() -> void:
	_fight_active = false
	_mid_jump_elapsed = -1.0
	_mid_jump_cd = 2.0
	if _fight_fish_root != null:
		_fight_fish_root.visible = false


func show_landed_fish_inspection(cam: Camera3D, payload: Dictionary) -> void:
	if _inspect_root == null or cam == null:
		hide_active_fight_fish()
		return

	var sp_id := String(payload.get("species_id", ""))
	if sp_id.is_empty():
		sp_id = String(payload.get("species_name", ""))
	var size_tier := String(payload.get("size_tier", "large"))
	var weight_kg := float(payload.get("weight_kg", 4.8))
	var hook_loc := String(payload.get("hook_location", "mouth"))
	var has_ribbon := bool(payload.get("has_jackpot_ribbon", false))

	var skey := resolve_species_key(sp_id)
	var station := maxi(1, RoomManager.local_station_id)
	var yaw := RoomManager.get_station_yaw(station)
	var st_pos := RoomManager.get_station_world_position(station)
	var lip_pos := st_pos + Vector3(0.0, 0.02, 1.55).rotated(Vector3.UP, yaw)

	# Dramatic 0.52s surface breach right in front of the angler's lapak during serokan scoop!
	if DisplayServer.get_name() != "headless" and _fight_fish_root != null:
		_fight_active = false
		_fight_fish_root.visible = true
		for k in _fight_fish_models.keys():
			var fm: Node3D = _fight_fish_models[k]
			if fm != null:
				fm.visible = (String(k) == skey)
				if fm.visible:
					apply_fish_morphology(fm, size_tier, weight_kg)
					set_fish_thrash_shader(fm, 1.0)
		_fight_fish_root.global_position = Vector3(lip_pos.x, -0.12, lip_pos.z)
		_fight_fish_root.rotation = Vector3(-0.35, yaw + PI, 0.0)
		if _breach_tween != null and _breach_tween.is_running():
			_breach_tween.kill()
		_breach_tween = create_tween()
		_breach_tween.set_parallel(true)
		_breach_tween.tween_property(_fight_fish_root, "global_position:y", 0.54, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_breach_tween.tween_property(_fight_fish_root, "rotation:x", 0.22, 0.24).set_trans(Tween.TRANS_SINE)
		_breach_tween.tween_property(_fight_fish_root, "rotation:z", 0.36, 0.14).set_trans(Tween.TRANS_SINE)
		_breach_tween.chain().tween_property(_fight_fish_root, "global_position:y", 0.14, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_breach_tween.parallel().tween_property(_fight_fish_root, "rotation:z", -0.28, 0.26).set_trans(Tween.TRANS_SINE)
		trigger_water_splash(lip_pos, clampf(1.25 + weight_kg * 0.05, 1.25, 1.85))
		if RoomManager._arena_node != null and RoomManager._arena_node.has_method("register_water_splash"):
			RoomManager._arena_node.register_water_splash(lip_pos, 1.45)
		get_tree().create_timer(0.24).timeout.connect(func():
			trigger_water_splash(lip_pos + Vector3(0.18, 0.0, 0.12), 1.15)
		)
	else:
		hide_active_fight_fish()
		trigger_water_splash(lip_pos, 1.35)
	for k in _inspect_models.keys():
		var im: Node3D = _inspect_models[k]
		if im != null:
			im.visible = (String(k) == skey)
	var active_model: Node3D = _inspect_models.get(skey, _inspect_lele)
	apply_fish_morphology(active_model, size_tier, weight_kg)
	if _inspect_ribbon_tag != null:
		_inspect_ribbon_tag.visible = has_ribbon
		var irib_y := 0.20 if skey == "bawal" else (0.145 if skey == "carp" else (0.115 if skey == "patin" else 0.085))
		_inspect_ribbon_tag.position = Vector3(0.0, irib_y * active_model.scale.y, -0.26 * active_model.scale.z)

	var ap := active_model.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if ap != null and ap.has_animation("weigh_present"):
		var anim := ap.get_animation("weigh_present")
		if anim != null:
			anim.loop_mode = Animation.LOOP_LINEAR
		ap.play("weigh_present", 0.1)
	set_fish_thrash_shader(active_model, 0.34)
	if _panitia_judge != null:
		var jap := _panitia_judge.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if jap != null and jap.has_animation("judge_inspect_weigh"):
			var ja := jap.get_animation("judge_inspect_weigh")
			if ja != null:
				ja.loop_mode = Animation.LOOP_LINEAR
			jap.play("judge_inspect_weigh", 0.18)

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
	_tray.scale = Vector3(maxf(1.0, active_model.scale.x), 1.0, maxf(1.0, active_model.scale.z))
	_sling_root.scale = Vector3(clampf(active_model.scale.x, 0.85, 1.32), 1.0, clampf(active_model.scale.z, 0.82, 1.25))
	# Elevate & tilt fish slightly toward camera (+X) inside centered 360° turntable pivot (Z=-0.44 in _inspect_root)
	_inspect_user_yaw = 0.0
	if _inspect_turntable != null:
		_inspect_turntable.rotation = Vector3.ZERO
	var mesh := active_model.find_child("*Mesh", true, false) as MeshInstance3D
	var center_z := -mesh.get_aabb().get_center().z * active_model.scale.z
	active_model.position = Vector3(0.015, 0.068 + 0.052 * active_model.scale.y, center_z)
	active_model.rotation_degrees = Vector3(0.0, 0.0, -8.0)
	_inspect_hook_pin.position += active_model.position
	if _inspect_ribbon_tag != null and _inspect_ribbon_tag.visible:
		_inspect_ribbon_tag.position += active_model.position
	if _hook_halo_mat != null:
		var is_valid_mouth: bool = (hook_loc == "mouth")
		var hcol := Color(0.16, 0.96, 0.56) if is_valid_mouth else Color(1.0, 0.28, 0.20)
		_hook_halo_mat.albedo_color = Color(hcol.r, hcol.g, hcol.b, 0.88)
		_hook_halo_mat.emission = hcol

	_return_cam = cam
	_inspect_root.rotation = Vector3(0.0, yaw, 0.0)
	_inspect_root.global_position = st_pos + Vector3(1.10, 1.02, -1.60).rotated(Vector3.UP, yaw)
	_display.text = LocalizationManager.format_weight_kg(weight_kg, true) if LocalizationManager != null else ("%.2f KG" % weight_kg).replace(".", ",")
	_inspect_root.visible = true
	# Leave the right-hand weigh card clear of the fish, also on narrow tablets.
	var viewport_size := get_viewport().get_visible_rect().size
	var free_ratio := maxf(0.45, (viewport_size.x - 456.0) / viewport_size.y)
	var length_m := mesh.get_aabb().size.z * active_model.scale.z
	var zoom := maxf(1.0, length_m / (free_ratio * 1.04))
	var focus := Vector3(0.0, 0.24, -0.44)
	_scale_cam.position = focus + Vector3(1.64, 0.24, 0.60) * zoom
	_scale_cam.h_offset = 0.405 * zoom
	_scale_cam.look_at(_inspect_root.to_global(Vector3(0.0, 0.24, -0.44)), Vector3.UP)
	_inspect_timer = 6.2

	# Brief 0.52s bankside serokan breach moment before switching cleanly to close-up Panitia Weigh-Scale camera!
	get_tree().create_timer(0.52).timeout.connect(func():
		hide_active_fight_fish()
		if _inspect_root != null and _inspect_root.visible and _inspect_timer > 0.0:
			RoomManager.set_remote_nameplates_visible(false)
			_scale_cam.make_current()
	)


func keep_inspection_visible(seconds: float) -> void:
	if _inspect_timer > 0.0:
		_inspect_timer = maxf(_inspect_timer, seconds + 0.4)


func rotate_inspected_fish_yaw(delta_rad: float) -> void:
	if _inspect_root == null or not _inspect_root.visible or _inspect_turntable == null:
		return
	_inspect_user_yaw = wrapf(_inspect_user_yaw + delta_rad, -PI, PI)
	_inspect_turntable.rotation.y = _inspect_user_yaw
	_inspect_timer = maxf(_inspect_timer, 7.5)


func get_inspected_fish_yaw() -> float:
	return _inspect_user_yaw


func hide_landed_fish_inspection() -> void:
	RoomManager.set_remote_nameplates_visible(true)
	if is_instance_valid(_return_cam) and _scale_cam.current:
		_return_cam.make_current()
	_return_cam = null
	_inspect_timer = 0.0
	_inspect_user_yaw = 0.0
	if _inspect_turntable != null:
		_inspect_turntable.rotation = Vector3.ZERO
	if _inspect_root != null:
		_inspect_root.visible = false


func _build_underwater_galatama_fish() -> void:
	var tiers := ["small", "medium", "large", "babon", "rare_trophy", "medium"]
	var species_cycle := ["lele", "patin", "carp", "bawal", "lele", "patin", "carp", "bawal", "lele", "patin", "bawal", "carp"]
	var z_bands: Array[float] = [-9.4, 9.4, -8.8, 8.8, -5.2, 5.2, -4.4, 4.4, -1.4, 1.4, 0.0, -0.4]
	for i in range(z_bands.size()):
		var holder := Node3D.new()
		var skey: String = species_cycle[i % species_cycle.size()]
		var fish_inst: Node3D = scene_for_species(skey).instantiate() as Node3D
		apply_lifelike_wet_shader(fish_inst, skey)
		var tier: String = tiers[i % tiers.size()]
		if absf(z_bands[i]) < 2.2:
			tier = "babon" if i % 2 == 0 else "rare_trophy"
		apply_fish_morphology(fish_inst, tier)

		var ap := fish_inst.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if ap != null and ap.has_animation("swim_cruise"):
			var anim := ap.get_animation("swim_cruise")
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR
			var base_spd := 1.12 if skey == "patin" else (1.05 if skey == "bawal" else 0.85)
			ap.play("swim_cruise", 0.0, base_spd + float(i % 4) * 0.10)

		holder.add_child(fish_inst)
		var px: float = -21.0 + float(i % 6) * 8.4
		var depth_y: float = -0.24 if skey == "lele" else (-0.14 if skey == "patin" else -0.17)
		holder.position = Vector3(px, depth_y, z_bands[i])
		add_child(holder)
		_ambient_fish.append(holder)
		_fish_zones.append(z_bands[i])
		_fish_phases.append(float(i) * 0.91)


func _build_active_fight_fish_actor() -> void:
	_fight_fish_root = Node3D.new()
	_fight_fish_root.visible = false
	add_child(_fight_fish_root)

	for skey in ALL_SPECIES_KEYS:
		var inst := scene_for_species(skey).instantiate() as Node3D
		apply_lifelike_wet_shader(inst, skey)
		inst.visible = (skey == "lele")
		_fight_fish_root.add_child(inst)
		_fight_fish_models[skey] = inst
		_fight_fish_anims[skey] = inst.get_node_or_null("AnimationPlayer") as AnimationPlayer

	_fight_fish_lele = _fight_fish_models["lele"]
	_fight_fish_carp = _fight_fish_models["carp"]
	_fight_fish_patin = _fight_fish_models["patin"]
	_fight_fish_bawal = _fight_fish_models["bawal"]
	_fight_fish_anim = _fight_fish_anims["lele"]
	_fight_fish_carp_anim = _fight_fish_anims["carp"]

	_fight_ribbon_tag = _make_jackpot_ribbon_tag()
	_fight_fish_root.add_child(_fight_ribbon_tag)


func _build_catch_inspection_actor() -> void:
	_inspect_root = Node3D.new()
	_inspect_root.visible = false
	add_child(_inspect_root)

	_inspect_turntable = Node3D.new()
	_inspect_turntable.position = Vector3(0.0, 0.0, -0.44)
	_inspect_root.add_child(_inspect_turntable)

	for skey in ALL_SPECIES_KEYS:
		var inst := scene_for_species(skey).instantiate() as Node3D
		apply_lifelike_wet_shader(inst, skey)
		inst.visible = (skey == "lele")
		_inspect_turntable.add_child(inst)
		_inspect_models[skey] = inst

	_inspect_lele = _inspect_models["lele"]
	_inspect_carp = _inspect_models["carp"]
	_inspect_patin = _inspect_models["patin"]
	_inspect_bawal = _inspect_models["bawal"]

	_inspect_ribbon_tag = _make_jackpot_ribbon_tag()
	_inspect_turntable.add_child(_inspect_ribbon_tag)

	_inspect_hook_pin = Node3D.new()
	_inspect_turntable.add_child(_inspect_hook_pin)

	# Dedicated Soft 3-Point Weigh-Station Illumination (golden key + cool pond bounce rim so dark wet fish & scales pop!)
	var key_l := OmniLight3D.new()
	key_l.position = Vector3(1.25, 0.96, 0.04)
	key_l.light_color = Color(1.0, 0.95, 0.86)
	key_l.light_energy = 0.88
	key_l.omni_range = 3.8
	_inspect_root.add_child(key_l)

	var rim_l := OmniLight3D.new()
	rim_l.position = Vector3(-0.62, 0.84, -0.96)
	rim_l.light_color = Color(0.74, 0.92, 1.0)
	rim_l.light_energy = 0.62
	rim_l.omni_range = 3.2
	_inspect_root.add_child(rim_l)

	# Clean Trophy Weigh-In Stage (No humanoid judge character — full studio focus on the wet fish & digital hanging scale!)
	_panitia_judge = null

	_inspect_root.add_child(_scale_cam)
	_scale_cam.current = false
	_scale_cam.fov = 40.0
	_inspect_root.add_child(_tray)
	_inspect_root.add_child(_sling_root)

	# 1. Lower Catch & Release Water Basin Table (Bak Air Timbang Panitia)
	var coating := StandardMaterial3D.new()
	coating.albedo_color = Color("#1e2d35")
	coating.roughness = 0.62
	for item in [[Vector3(0, -0.36, -0.45), Vector3(0.92, 0.08, 1.66)], [Vector3(0, -0.27, -0.45), Vector3(0.70, 0.12, 1.42)]]:
		var base := MeshInstance3D.new()
		var slab := BoxMesh.new()
		slab.size = item[1]
		slab.material = coating
		base.mesh = slab
		base.position = item[0]
		_inspect_root.add_child(base)

	var leg_mat := StandardMaterial3D.new()
	leg_mat.albedo_color = Color(0.58, 0.63, 0.66)
	leg_mat.metallic = 0.68
	leg_mat.roughness = 0.34
	for x in [-0.38, 0.38]:
		for z in [-1.18, 0.26]:
			var leg := MeshInstance3D.new()
			var beam := BoxMesh.new()
			beam.size = Vector3(0.05, 0.72, 0.05)
			beam.material = leg_mat
			leg.mesh = beam
			leg.position = Vector3(x, -0.74, z)
			_inspect_root.add_child(leg)

	# 2. Overhead Galvanized Weigh Gantry Frame + Hanging Digital Crane Scale (Timbangan Gantung Digital Panitia!)
	for z_post in [-1.12, 0.22]:
		var post := MeshInstance3D.new()
		var pcyl := CylinderMesh.new()
		pcyl.top_radius = 0.024
		pcyl.bottom_radius = 0.028
		pcyl.height = 1.24
		pcyl.material = leg_mat
		post.mesh = pcyl
		post.position = Vector3(0.0, 0.30, z_post)
		_inspect_root.add_child(post)
	var crossbar := MeshInstance3D.new()
	var cbox := BoxMesh.new()
	cbox.size = Vector3(0.06, 0.055, 1.44)
	cbox.material = leg_mat
	crossbar.mesh = cbox
	crossbar.position = Vector3(0.0, 0.91, -0.45)
	_inspect_root.add_child(crossbar)

	# Beveled Industrial Digital Crane Scale Housing + Physical Tare/Hold Buttons + Top/Bottom Steel Hooks + Illuminated LCD!
	var scale_body_mat := StandardMaterial3D.new()
	scale_body_mat.albedo_color = Color(0.10, 0.27, 0.52)
	scale_body_mat.roughness = 0.30
	scale_body_mat.metallic = 0.24
	var bezel_trim_mat := StandardMaterial3D.new()
	bezel_trim_mat.albedo_color = Color(0.14, 0.16, 0.19)
	bezel_trim_mat.roughness = 0.45
	var scale_body := MeshInstance3D.new()
	var sbox := BoxMesh.new()
	sbox.size = Vector3(0.11, 0.20, 0.21)
	sbox.material = scale_body_mat
	scale_body.mesh = sbox
	scale_body.position = Vector3(0.0, 0.56, -0.45)
	_inspect_root.add_child(scale_body)

	var bumper := MeshInstance3D.new()
	var bbox := BoxMesh.new()
	bbox.size = Vector3(0.122, 0.032, 0.224)
	bbox.material = bezel_trim_mat
	bumper.mesh = bbox
	bumper.position = Vector3(0.0, 0.65, -0.45)
	_inspect_root.add_child(bumper)

	for btn_i in range(3):
		var pbtn := MeshInstance3D.new()
		var pc := CylinderMesh.new()
		pc.top_radius = 0.011
		pc.bottom_radius = 0.011
		pc.height = 0.012
		var bm_c := StandardMaterial3D.new()
		bm_c.albedo_color = Color(0.92, 0.26, 0.20) if btn_i == 0 else Color(0.95, 0.78, 0.18)
		pc.material = bm_c
		pbtn.mesh = pc
		pbtn.rotation.z = PI * 0.5
		pbtn.position = Vector3(0.058, 0.495, -0.50 + float(btn_i) * 0.05)
		_inspect_root.add_child(pbtn)

	var lcd_bezel := MeshInstance3D.new()
	var lbox := BoxMesh.new()
	lbox.size = Vector3(0.018, 0.082, 0.155)
	var lcd_mat := StandardMaterial3D.new()
	lcd_mat.albedo_color = Color(0.04, 0.13, 0.07)
	lcd_mat.emission_enabled = true
	lcd_mat.emission = Color(0.08, 0.32, 0.14)
	lbox.material = lcd_mat
	lcd_bezel.mesh = lbox
	lcd_bezel.position = Vector3(0.062, 0.57, -0.45)
	_inspect_root.add_child(lcd_bezel)

	_display.pixel_size = 0.00076
	_display.font_size = 38
	_display.outline_size = 6
	_display.modulate = Color("#a8ff96")
	_display.position = Vector3(0.074, 0.57, -0.45)
	_display.rotation.y = PI / 2.0
	_inspect_root.add_child(_display)

	for hook_y in [0.75, 0.44]:
		var shackle := MeshInstance3D.new()
		var scyl := CylinderMesh.new()
		scyl.top_radius = 0.010
		scyl.bottom_radius = 0.010
		scyl.height = 0.11
		scyl.material = leg_mat
		shackle.mesh = scyl
		shackle.position = Vector3(0.0, hook_y, -0.45)
		_inspect_root.add_child(shackle)

	# 3. Suspended Dark-Mesh Wet Weigh Sling / Cradle + 4 Braided Support Straps holding the landed fish!
	var strap_mat := StandardMaterial3D.new()
	strap_mat.albedo_color = Color(0.14, 0.16, 0.19)
	strap_mat.roughness = 0.78
	# Open-Front Translucent Knitted Nylon Weigh Cradle (low front lip on +X so 100% of the fish body is crystal-clear to camera!)
	var mesh_net_mat := StandardMaterial3D.new()
	mesh_net_mat.albedo_color = Color(0.13, 0.18, 0.20, 0.46)
	mesh_net_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh_net_mat.roughness = 0.42

	# Dual top spreader bars (front +X bar dropped low below belly at Y=-0.04 so zero metal bar crosses the fish face/body!)
	for pair_bar in [[-0.20, 0.14], [0.20, -0.04]]:
		var side_x: float = float(pair_bar[0])
		var bar_y: float = float(pair_bar[1])
		var bar := MeshInstance3D.new()
		var bcyl := CylinderMesh.new()
		bcyl.top_radius = 0.010
		bcyl.bottom_radius = 0.010
		bcyl.height = 1.06
		bcyl.material = leg_mat
		bar.mesh = bcyl
		bar.rotation.x = PI / 2.0
		bar.position = Vector3(side_x, bar_y, -0.45)
		_sling_root.add_child(bar)

		for end_z in [-0.90, 0.00]:
			var top_pt := Vector3(0.0, 0.44, -0.45)
			var bot_pt := Vector3(side_x, bar_y, end_z)
			var delta_v := bot_pt - top_pt
			var strap := MeshInstance3D.new()
			var st_cyl := CylinderMesh.new()
			st_cyl.top_radius = 0.0055
			st_cyl.bottom_radius = 0.0055
			st_cyl.height = delta_v.length()
			st_cyl.material = strap_mat
			strap.mesh = st_cyl
			strap.position = (top_pt + bot_pt) * 0.5
			var up_axis := delta_v.normalized()
			var right_axis := up_axis.cross(Vector3.FORWARD)
			if right_axis.length_squared() < 0.001:
				right_axis = Vector3.RIGHT
			else:
				right_axis = right_axis.normalized()
			var fwd_axis := right_axis.cross(up_axis).normalized()
			strap.basis = Basis(right_axis, up_axis, fwd_axis)
			_sling_root.add_child(strap)

	# Asymmetric open-front U-cradle under the fish belly (rear -1.15 rad -> front +0.62 rad so camera sees the entire fish!)
	var hammock_segs := 7
	for hi in range(hammock_segs):
		var u0: float = float(hi) / float(hammock_segs)
		var u1: float = float(hi + 1) / float(hammock_segs)
		var ang0: float = lerpf(-1.16, 0.58, u0)
		var ang1: float = lerpf(-1.16, 0.58, u1)
		var p0 := Vector2(sin(ang0) * 0.21, 0.14 - cos(ang0) * 0.19)
		var p1 := Vector2(sin(ang1) * 0.21, 0.14 - cos(ang1) * 0.19)
		var mid2 := (p0 + p1) * 0.5
		var seg_len := p0.distance_to(p1)
		var panel := MeshInstance3D.new()
		var pbox := BoxMesh.new()
		pbox.size = Vector3(seg_len + 0.004, 0.008, 1.04)
		pbox.material = mesh_net_mat
		panel.mesh = pbox
		panel.position = Vector3(mid2.x, mid2.y, -0.45)
		panel.rotation.z = atan2(p1.y - p0.y, p1.x - p0.x)
		_sling_root.add_child(panel)

	# Lower stainless splash pan inside basin
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color("#5f7d84")
	steel.metallic = 0.64
	steel.roughness = 0.30
	var pan := MeshInstance3D.new()
	var pan_box := BoxMesh.new()
	pan_box.size = Vector3(0.52, 0.03, 1.28)
	pan_box.material = steel
	pan.mesh = pan_box
	pan.position = Vector3(0.0, -0.20, -0.45)
	_tray.add_child(pan)

	# 4. Metallic Barbless Hook Pin + Glowing Judge Inspection Halo Ring (Emerald = Mouth Valid, Crimson = Foul Hook)
	var hk_mat := StandardMaterial3D.new()
	hk_mat.albedo_color = Color(0.90, 0.92, 0.95)
	hk_mat.metallic = 0.95
	hk_mat.roughness = 0.15
	var hk_cyl := CylinderMesh.new()
	hk_cyl.top_radius = 0.004
	hk_cyl.bottom_radius = 0.004
	hk_cyl.height = 0.09
	hk_cyl.radial_segments = 8
	hk_cyl.rings = 1
	hk_cyl.material = hk_mat
	var hk_mi := MeshInstance3D.new()
	hk_mi.mesh = hk_cyl
	hk_mi.position = Vector3(0.0, 0.045, 0.0)
	_inspect_hook_pin.add_child(hk_mi)

	_hook_halo_mat = StandardMaterial3D.new()
	_hook_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hook_halo_mat.albedo_color = Color(0.16, 0.96, 0.56, 0.62)
	_hook_halo_mat.emission_enabled = true
	_hook_halo_mat.emission = Color(0.16, 0.96, 0.56)
	_hook_halo_mat.emission_energy_multiplier = 1.15
	var halo_torus := TorusMesh.new()
	halo_torus.inner_radius = 0.022
	halo_torus.outer_radius = 0.027
	halo_torus.rings = 24
	halo_torus.ring_segments = 10
	halo_torus.material = _hook_halo_mat
	var halo_mi := MeshInstance3D.new()
	halo_mi.mesh = halo_torus
	halo_mi.rotation.z = PI / 2.0
	_inspect_hook_pin.add_child(halo_mi)


func _build_splash_pool() -> void:
	for i in POOL_SIZE:
		var spray := preload("res://scripts/fishing/WaterSpray.gd").new()
		spray.configure(false)
		add_child(spray)
		_splash_pool.append(spray)


func _process(delta: float) -> void:
	if _inspect_timer > 0.0:
		_inspect_timer -= delta
		if _inspect_timer <= 0.0:
			hide_landed_fish_inspection()

	if _approach_timer > 0.0 and _approach_fish_root != null and _approach_fish_root.visible:
		_approach_timer -= delta
		var to_b := _approach_target - _approach_fish_root.global_position
		if to_b.length() > 0.18:
			_approach_fish_root.global_position = _approach_fish_root.global_position.lerp(_approach_target, minf(1.0, delta * 1.45))
			_approach_fish_root.rotation.y = atan2(to_b.x, to_b.z)
		else:
			_approach_fish_root.rotation.y += delta * 0.9
		if _approach_timer <= 0.0:
			_approach_fish_root.visible = false

	if _fight_active and _fight_fish_root != null and _fight_fish_root.visible:
		_mid_jump_cd = maxf(0.0, _mid_jump_cd - delta)
		if _mid_jump_elapsed >= 0.0:
			_mid_jump_elapsed += delta
			if _mid_jump_elapsed >= _mid_jump_dur:
				_mid_jump_elapsed = -1.0
				trigger_water_splash(_fight_fish_root.global_position, 1.25)
				if RoomManager._arena_node != null and RoomManager._arena_node.has_method("register_water_splash"):
					RoomManager._arena_node.register_water_splash(_fight_fish_root.global_position, 1.15)
		_fight_splash_cd -= delta
		if _fight_splash_cd <= 0.0:
			_fight_splash_cd = 0.72
			trigger_water_splash(_fight_fish_root.global_position, 0.72)

	if GraphicsSettingsManager.current_preset == GraphicsSettingsManager.Preset.LOW:
		return
	if not _ambient_fish.is_empty():
		if _ambient_leap_idx >= 0:
			_ambient_leap_t += delta
			if _ambient_leap_t >= 0.68:
				var landed_node: Node3D = _ambient_fish[_ambient_leap_idx]
				if is_instance_valid(landed_node):
					landed_node.rotation.x = 0.0
					trigger_water_splash(landed_node.global_position, 0.75)
					if RoomManager._arena_node != null and RoomManager._arena_node.has_method("register_water_splash"):
						RoomManager._arena_node.register_water_splash(landed_node.global_position, 0.65)
				_ambient_leap_idx = -1
				_ambient_leap_cd = randf_range(11.0, 19.0)
		else:
			_ambient_leap_cd -= delta
			if _ambient_leap_cd <= 0.0:
				_ambient_leap_idx = randi() % _ambient_fish.size()
				_ambient_leap_t = 0.0
				var leap_n: Node3D = _ambient_fish[_ambient_leap_idx]
				if is_instance_valid(leap_n):
					trigger_water_splash(leap_n.global_position, 0.65)
					if RoomManager._arena_node != null and RoomManager._arena_node.has_method("register_water_splash"):
						RoomManager._arena_node.register_water_splash(leap_n.global_position, 0.55)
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
		var ny: float = -0.15
		if i == _ambient_leap_idx:
			var lu := clampf(_ambient_leap_t / 0.68, 0.0, 1.0)
			ny = lerpf(-0.15, 0.44, 4.0 * lu * (1.0 - lu))
			node.rotation.x = lerpf(-0.52, 0.48, lu)
		node.position = Vector3(nx, ny, nz)
		if absf(dx) + absf(dz) > 0.0005:
			node.rotation.y = atan2(dx, dz)

