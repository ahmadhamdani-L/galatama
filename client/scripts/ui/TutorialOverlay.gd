extends PanelContainer
class_name TutorialOverlay
## Non-blocking 1-minute 5-step interactive Galatama coach for first-time players.
## Automatically advances as the player sits, prepares bait, casts, sets the hook, and lands their first fish.

const Widgets := preload("res://scripts/ui/PremiumWidgets.gd")
const SAVE_PATH := "user://galatama_tutorial.cfg"

var current_step: int = 0 # 1..5 active, 0 inactive/done
var completed: bool = false

var _title_lbl: Label
var _body_lbl: Label
var _skip_btn: Button
var _fishing_ctrl: Node = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	offset_left = -265
	offset_right = 265
	offset_top = 66
	offset_bottom = 148
	add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.06, 0.12, 0.18, 0.94), 16, Color(0.98, 0.82, 0.28, 0.85), 2))
	visible = false

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	add_child(vb)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	vb.add_child(top)

	_title_lbl = Label.new()
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.add_theme_font_size_override("font_size", 13)
	_title_lbl.modulate = Color(1.0, 0.88, 0.36)
	top.add_child(_title_lbl)

	_skip_btn = Button.new()
	_skip_btn.custom_minimum_size = Vector2(68, 24)
	_skip_btn.add_theme_font_size_override("font_size", 11)
	_skip_btn.pressed.connect(dismiss_and_mark_done)
	top.add_child(_skip_btn)

	_body_lbl = Label.new()
	_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_lbl.add_theme_font_size_override("font_size", 12)
	_body_lbl.modulate = Color(0.93, 0.97, 1.0)
	vb.add_child(_body_lbl)

	_load_completed_flag()
	if LocalizationManager != null:
		LocalizationManager.language_changed.connect(func(_l): _refresh_text())


func bind_controllers(p_fishing: Node) -> void:
	_fishing_ctrl = p_fishing
	RoomManager.station_occupancy_changed.connect(_on_station_changed)
	if _fishing_ctrl != null:
		_fishing_ctrl.bait_attached.connect(_on_bait_attached)
		_fishing_ctrl.cast_accepted.connect(_on_cast_accepted)
		_fishing_ctrl.hook_resolved.connect(_on_hook_resolved)
		_fishing_ctrl.landing_completed.connect(_on_landing_completed)


func maybe_start_for_new_player() -> void:
	if completed:
		return
	start_tutorial()


func start_tutorial() -> void:
	completed = false
	current_step = 2 if RoomManager.local_station_id > 0 else 1
	visible = true
	_refresh_text()


func dismiss_and_mark_done() -> void:
	completed = true
	current_step = 0
	visible = false
	var cfg := ConfigFile.new()
	cfg.set_value("tutorial", "completed", true)
	cfg.save(SAVE_PATH)


func _load_completed_flag() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		completed = bool(cfg.get_value("tutorial", "completed", false))


func _advance_to(step_num: int) -> void:
	if not visible or current_step <= 0:
		return
	if step_num > current_step:
		current_step = step_num
		_refresh_text()


func _on_station_changed(_owners: Dictionary) -> void:
	if current_step == 1 and RoomManager.local_station_id > 0:
		_advance_to(2)


func _on_bait_attached(_payload: Dictionary) -> void:
	if current_step <= 2:
		_advance_to(3)


func _on_cast_accepted(pid: String, _bpos: Vector3, _eid: String, _dist: float, _zone: String) -> void:
	if pid == AuthenticationManager.player_id or pid == "offline_local":
		if current_step <= 3:
			_advance_to(4)


func _on_hook_resolved(pid: String, hooked: bool, _reason: String, _loc: String, _foul: bool) -> void:
	if (pid == AuthenticationManager.player_id or pid == "offline_local") and hooked:
		if current_step <= 4:
			_advance_to(5)


func _on_landing_completed(payload: Dictionary) -> void:
	var pid := String(payload.get("player_id", ""))
	if (pid == AuthenticationManager.player_id or pid == "offline_local") and visible and current_step >= 1:
		current_step = 6
		_refresh_text()
		var t := get_tree().create_timer(3.2)
		t.timeout.connect(dismiss_and_mark_done)


func _refresh_text() -> void:
	if not visible:
		return
	_skip_btn.text = LocalizationManager.t("tut_skip")
	if current_step >= 6:
		_title_lbl.text = "✓ " + LocalizationManager.t("tut_title", [5])
		_body_lbl.text = LocalizationManager.t("tut_done")
		return
	var clamped := clampi(current_step, 1, 5)
	_title_lbl.text = LocalizationManager.t("tut_title", [clamped])
	_body_lbl.text = LocalizationManager.t("tut_step_%d" % clamped)
