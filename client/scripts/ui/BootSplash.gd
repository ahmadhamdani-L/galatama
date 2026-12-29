extends Control
## Premium animated Boot Splash & Threaded Loading Screen for GALATAMA INDONESIA ONLINE.
## Seamlessly picks up from the native zero-Godot boot_splash/image and streams Main.tscn in the background.

const MAIN_SCENE_PATH := "res://scenes/main/Main.tscn"
const SPLASH_TEX := preload("res://assets/branding/galatama_boot_splash.png")
const ICON_TEX := preload("res://assets/branding/galatama_app_icon.png")
const ShaderPrewarmerScript := preload("res://scripts/rendering/ShaderPrewarmer.gd")

const LOADING_TIP_KEYS := [
	"boot_tip_1",
	"boot_tip_2",
	"boot_tip_3",
	"boot_tip_4",
	"boot_tip_5",
]

var _bg_rect: TextureRect
var _stage_lbl: Label
var _pct_lbl: Label
var _tip_lbl: Label
var _bar_fill: ColorRect
var _bar_shimmer: ColorRect
var _bar_track: Panel
var _fade_overlay: ColorRect

var _display_progress: float = 0.0
var _elapsed: float = 0.0
var _min_showcase_sec: float = 0.65
var _transitioning: bool = false
var _threaded_started: bool = false
var _shaders_ready: bool = false
var _prewarmer: Node = null


func _ready() -> void:
	if not "--autostart-online" in OS.get_cmdline_user_args():
		PlayerOnboarding.begin_launch()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()

	if DisplayServer.get_name() == "headless":
		_min_showcase_sec = 0.05
		_shaders_ready = true
		_begin_main_scene_load()
	else:
		_prewarmer = ShaderPrewarmerScript.new()
		add_child(_prewarmer)
		_prewarmer.prewarm_completed.connect(_on_shaders_prewarmed)
		_prewarmer.start_prewarm()


func _on_shaders_prewarmed() -> void:
	_shaders_ready = true
	if not _threaded_started and not _transitioning:
		_begin_main_scene_load()


func _begin_main_scene_load() -> void:
	if _threaded_started:
		return
	# use_sub_threads=false avoids Godot 4.5 concurrent GDScript preload() parse races on Windows/Android.
	var err := ResourceLoader.load_threaded_request(MAIN_SCENE_PATH, "PackedScene", false)
	_threaded_started = (err == OK)
	if not _threaded_started:
		call_deferred("_finish_to_main_fallback")


func _build_ui() -> void:
	var root_bg := ColorRect.new()
	root_bg.color = Color(0.027, 0.070, 0.106, 1.0)
	root_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root_bg)

	_bg_rect = TextureRect.new()
	_bg_rect.texture = SPLASH_TEX
	_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_rect.pivot_offset = Vector2(640.0, 360.0)
	add_child(_bg_rect)

	# Top-left studio badge pill (with official app icon!)
	var badge := PanelContainer.new()
	badge.position = Vector2(24, 20)
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(0.04, 0.10, 0.15, 0.78)
	bsb.border_color = Color(0.95, 0.78, 0.30, 0.65)
	bsb.set_border_width_all(1)
	bsb.set_corner_radius_all(22)
	bsb.content_margin_left = 10
	bsb.content_margin_right = 16
	bsb.content_margin_top = 6
	bsb.content_margin_bottom = 6
	badge.add_theme_stylebox_override("panel", bsb)
	add_child(badge)

	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 10)
	bh.alignment = BoxContainer.ALIGNMENT_CENTER
	badge.add_child(bh)

	var icon_tr := TextureRect.new()
	icon_tr.texture = ICON_TEX
	icon_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_tr.custom_minimum_size = Vector2(30, 30)
	bh.add_child(icon_tr)

	var ver_lbl := Label.new()
	ver_lbl.text = "GALATAMA INDONESIA  •  v1.1"
	ver_lbl.add_theme_font_size_override("font_size", 13)
	ver_lbl.add_theme_color_override("font_color", Color(0.96, 0.88, 0.62))
	bh.add_child(ver_lbl)

	# Bottom sleek frosted-glass loading dock
	var dock := PanelContainer.new()
	dock.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	dock.offset_left = 48
	dock.offset_right = -48
	dock.offset_top = -126
	dock.offset_bottom = -26
	var dsb := StyleBoxFlat.new()
	dsb.bg_color = Color(0.035, 0.086, 0.125, 0.84)
	dsb.border_color = Color(0.94, 0.76, 0.28, 0.55)
	dsb.set_border_width_all(1)
	dsb.set_corner_radius_all(16)
	dsb.content_margin_left = 22
	dsb.content_margin_right = 22
	dsb.content_margin_top = 14
	dsb.content_margin_bottom = 14
	dsb.shadow_color = Color(0.0, 0.0, 0.0, 0.48)
	dsb.shadow_size = 14
	dock.add_theme_stylebox_override("panel", dsb)
	add_child(dock)

	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 8)
	dock.add_child(dv)

	var top_row := HBoxContainer.new()
	dv.add_child(top_row)

	_stage_lbl = Label.new()
	_stage_lbl.text = LocalizationManager.t("boot_stage_1") if LocalizationManager != null else "Menyiapkan Kolam & Shader Air Galatama..."
	_stage_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage_lbl.add_theme_font_size_override("font_size", 15)
	_stage_lbl.add_theme_color_override("font_color", Color(0.92, 0.97, 0.95))
	top_row.add_child(_stage_lbl)

	_pct_lbl = Label.new()
	_pct_lbl.text = "0%"
	_pct_lbl.add_theme_font_size_override("font_size", 16)
	_pct_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.34))
	top_row.add_child(_pct_lbl)

	# Glowing progress bar track
	_bar_track = Panel.new()
	_bar_track.custom_minimum_size = Vector2(0, 14)
	_bar_track.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(0.08, 0.16, 0.22, 0.95)
	tsb.border_color = Color(0.32, 0.66, 0.62, 0.45)
	tsb.set_border_width_all(1)
	tsb.set_corner_radius_all(7)
	_bar_track.add_theme_stylebox_override("panel", tsb)
	dv.add_child(_bar_track)

	_bar_fill = ColorRect.new()
	_bar_fill.color = Color(0.96, 0.78, 0.24, 1.0)
	_bar_fill.anchor_left = 0.0
	_bar_fill.anchor_top = 0.0
	_bar_fill.anchor_bottom = 1.0
	_bar_fill.anchor_right = 0.0
	_bar_track.add_child(_bar_fill)

	_bar_shimmer = ColorRect.new()
	_bar_shimmer.color = Color(1.0, 0.98, 0.84, 0.65)
	_bar_shimmer.size = Vector2(72.0, 14.0)
	_bar_shimmer.position = Vector2(-72.0, 0.0)
	_bar_track.add_child(_bar_shimmer)

	_tip_lbl = Label.new()
	var tip_key: String = LOADING_TIP_KEYS[randi() % LOADING_TIP_KEYS.size()]
	_tip_lbl.text = "💡 " + (LocalizationManager.t(tip_key) if LocalizationManager != null else tip_key)
	_tip_lbl.add_theme_font_size_override("font_size", 13)
	_tip_lbl.add_theme_color_override("font_color", Color(0.70, 0.86, 0.82))
	dv.add_child(_tip_lbl)

	_fade_overlay = ColorRect.new()
	_fade_overlay.color = Color(0.024, 0.058, 0.088, 0.0)
	_fade_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_fade_overlay)


func _process(delta: float) -> void:
	if _transitioning:
		return
	_elapsed += delta

	# Gentle Ken Burns motion on key art
	if _bg_rect != null:
		_bg_rect.pivot_offset = get_viewport_rect().size * 0.5
		var zoom := 1.0 + minf(0.032, _elapsed * 0.014)
		_bg_rect.scale = Vector2(zoom, zoom)

	var real_progress := 0.0
	var status := ResourceLoader.THREAD_LOAD_IN_PROGRESS
	if _threaded_started:
		var arr: Array = []
		status = ResourceLoader.load_threaded_get_status(MAIN_SCENE_PATH, arr)
		if not arr.is_empty():
			real_progress = float(arr[0])
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			real_progress = 1.0
		elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_finish_to_main_fallback()
			return

	var paced_progress := clampf(_elapsed / maxf(0.05, _min_showcase_sec), 0.0, 1.0)
	if not _shaders_ready and _elapsed >= 3.5:
		_on_shaders_prewarmed()
	var target_progress := minf(real_progress, paced_progress) if status != ResourceLoader.THREAD_LOAD_LOADED else paced_progress
	_display_progress = lerpf(_display_progress, maxf(_display_progress, target_progress), minf(1.0, delta * 9.0))
	if paced_progress >= 0.99 and status == ResourceLoader.THREAD_LOAD_LOADED:
		_display_progress = 1.0

	_update_progress_visuals(_display_progress)

	if _display_progress >= 0.995 and status == ResourceLoader.THREAD_LOAD_LOADED and _shaders_ready:
		_transitioning = true
		var packed := ResourceLoader.load_threaded_get(MAIN_SCENE_PATH) as PackedScene
		if packed != null:
			_fade_and_switch(packed)
		else:
			_finish_to_main_fallback()


func _update_progress_visuals(p: float) -> void:
	var pct := clampi(int(round(p * 100.0)), 0, 100)
	if _pct_lbl != null:
		_pct_lbl.text = "%d%%" % pct
	if _bar_fill != null:
		_bar_fill.anchor_right = clampf(p, 0.01, 1.0)
		_bar_fill.color = Color(0.14, 0.78, 0.66).lerp(Color(0.98, 0.80, 0.24), p)
	if _bar_shimmer != null and _bar_track != null:
		var track_w := maxf(100.0, _bar_track.size.x * maxf(0.08, p))
		var sx := fmod(_elapsed * 340.0, track_w + 140.0) - 70.0
		_bar_shimmer.position.x = sx
	if _stage_lbl != null:
		var st_key := "boot_stage_4"
		if pct < 32:
			st_key = "boot_stage_1"
		elif pct < 68:
			st_key = "boot_stage_2"
		elif pct < 96:
			st_key = "boot_stage_3"
		_stage_lbl.text = LocalizationManager.t(st_key) if LocalizationManager != null else st_key


func _fade_and_switch(packed: PackedScene) -> void:
	if DisplayServer.get_name() == "headless":
		get_tree().change_scene_to_packed(packed)
		return
	var tw := create_tween()
	tw.tween_property(_fade_overlay, "color:a", 1.0, 0.26)
	tw.tween_callback(func(): get_tree().change_scene_to_packed(packed))


func _finish_to_main_fallback() -> void:
	if _transitioning:
		return
	_transitioning = true
	var packed := ResourceLoader.load(MAIN_SCENE_PATH, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
	if packed != null:
		get_tree().change_scene_to_packed(packed)
	else:
		get_tree().change_scene_to_file(MAIN_SCENE_PATH)
