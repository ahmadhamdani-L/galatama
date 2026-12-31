extends SubViewport
## A one-frame studio render. The pond camera, HUD and other players never enter this world.

const Fish := preload("res://scripts/fishing/FishVisualController.gd")
const Album := preload("res://scripts/ui/TrophyAlbum.gd")
const Style := preload("res://scripts/ui/GalatamaStyle.gd")
const VENUES := ["pond_jakarta_lele", "pond_subang", "pond_bogor_vip", "pond_cikole", "pond_bekasi"]
const GOLD := Color("#ffd16b")


func capture(meta: Dictionary, yaw: float) -> Image:
	var key := Fish.resolve_species_key(meta.species_id if not meta.species_id.is_empty() else meta.species, "")
	if key.is_empty() or meta.weight_kg <= 0 or DisplayServer.get_name() == "headless":
		return null
	size = Vector2i(1280, 720)
	own_world_3d = true
	if not OS.has_feature("mobile"):
		msaa_3d = Viewport.MSAA_2X
	render_target_update_mode = SubViewport.UPDATE_ONCE
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CANVAS
	environment.background_canvas_max_layer = -1
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#f2faff")
	environment.ambient_light_energy = 0.86
	find_world_3d().environment = environment

	var background := CanvasLayer.new()
	background.layer = -1
	add_child(background)
	var venue := VENUES.find(meta.pond_id)
	if venue >= 0:
		var backdrop := TextureRect.new()
		backdrop.texture = Style.venue(venue)
		backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		backdrop.size = size
		background.add_child(backdrop)
		var material := ShaderMaterial.new()
		material.shader = preload("res://shaders/trophy_backdrop.gdshader")
		backdrop.material = material
	else:
		var plain := ColorRect.new()
		plain.color = Color("#103942")
		plain.size = size
		background.add_child(plain)
	_pose_fish(key, meta, yaw)
	_caption(meta)
	await RenderingServer.frame_post_draw
	var image := get_texture().get_image()
	if image != null and not image.is_empty():
		image.convert(Image.FORMAT_RGB8)
	return image


func _pose_fish(key: String, meta: Dictionary, yaw: float) -> void:
	var fish := Fish.scene_for_species(key).instantiate() as Node3D
	add_child(fish)
	Fish.apply_lifelike_wet_shader(fish, key)
	Fish.apply_fish_morphology(fish, meta.size_tier, meta.weight_kg)
	Fish.set_fish_thrash_shader(fish, 0.0)
	# Same side and rotation as the inspection camera. Fit the projected bounds,
	# including fins, for both the deep-bodied gourami and the long arapaima.
	fish.rotation = Vector3(0.0, yaw - 1.22, deg_to_rad(-3.0))
	var mesh := fish.find_child("*Mesh", true, false) as MeshInstance3D
	var bounds := mesh.global_transform * mesh.get_aabb()
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = maxf(bounds.size.x * 720.0 / 1100.0, bounds.size.y * 720.0 / 392.0)
	camera.position = bounds.get_center() + Vector3(0, -camera.size * 0.065, 3.0)
	add_child(camera)
	camera.make_current()
	_light(Vector3(-0.6, 1.5, 1.1), Color("#fff1d8"), 1.05)
	_light(Vector3(0.4, 1.0, -1.2), Color("#aeecff"), 1.4)


func _light(direction: Vector3, tint: Color, energy: float) -> void:
	var light := DirectionalLight3D.new()
	light.light_color = tint
	light.light_energy = energy
	light.light_specular = 0.05
	add_child(light)
	light.look_at(-direction, Vector3.UP)


func _caption(meta: Dictionary) -> void:
	var logo := TextureRect.new()
	logo.texture = preload("res://assets/branding/galatama_logo_emblem.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.position = Vector2(-14, 10)
	logo.size = Vector2(310, 124)
	add_child(logo)
	var tone := Color("#81f5c5") if meta.valid else Color("#ff9685")
	_text(Album.verdict(meta), Rect2(302, 32, 928, 42), 25, tone, true, true)
	_text(meta.saved_at.replace("T", " ").left(16), Rect2(750, 74, 480, 34), 21, Color.WHITE, true)
	var rule := ColorRect.new()
	rule.position = Vector2(50, 545)
	rule.size = Vector2(1180, 2)
	rule.color = Color(GOLD, 0.65)
	add_child(rule)
	_text(Album.species(meta), Rect2(48, 562, 812, 72), 46, Color.WHITE, false, true)
	_text(Album.location(meta), Rect2(50, 632, 810, 48), 27, Color("#acdadb"))
	_text(LocalizationManager.format_weight_kg(meta.weight_kg), Rect2(865, 552, 365, 86), 64, GOLD, true, true)
	if meta.length_cm > 0:
		_text(Album.length_text(meta.length_cm), Rect2(865, 632, 365, 48), 30, Color.WHITE, true)


func _text(caption: String, box: Rect2, px: int, color: Color, right := false, bold := false) -> void:
	var label := Label.new()
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.7 if bold else 0.0
	while px > 16 and font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > box.size.x:
		px -= 1
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color("#001921"))
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text = caption
	label.position = box.position
	label.size = box.size
	add_child(label)
