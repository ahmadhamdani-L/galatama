extends PanelContainer
class_name PondEventBanner
## Animated TOA Panitia Pond Event Banner (Tebar Indukan / Feeding Frenzy, Last 2 Minutes, Duel Final Sprint).

const Widgets := preload("res://scripts/ui/PremiumWidgets.gd")

var _title_lbl: Label
var _sub_lbl: Label
var _badge_lbl: Label
var _remaining: float = 0.0
var _active: bool = false
var _tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	offset_left = -245
	offset_right = 245
	offset_top = 80
	offset_bottom = 128
	z_index = 46
	visible = false

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	add_child(row)

	var left_v := VBoxContainer.new()
	left_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_v.add_theme_constant_override("separation", 1)
	row.add_child(left_v)

	_title_lbl = Label.new()
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_lbl.add_theme_font_size_override("font_size", 13)
	left_v.add_child(_title_lbl)

	_sub_lbl = Label.new()
	_sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sub_lbl.add_theme_font_size_override("font_size", 11)
	_sub_lbl.modulate = Color(0.90, 0.95, 0.98)
	left_v.add_child(_sub_lbl)

	_badge_lbl = Label.new()
	_badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_badge_lbl.add_theme_font_size_override("font_size", 14)
	row.add_child(_badge_lbl)


func show_pond_event(event_kind: String, title: String, subtitle: String, duration_sec: float = 12.0) -> void:
	var is_urgent := event_kind in ["last_two_minutes", "duel_final_sprint"]
	var bg := Color(0.28, 0.06, 0.08, 0.95) if is_urgent else Color(0.18, 0.13, 0.03, 0.95)
	var bd := Color(1.0, 0.36, 0.32, 0.95) if is_urgent else Color(1.0, 0.84, 0.24, 0.95)
	var sb := Widgets.make_glass_pill(bg, 16, bd, 2)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	add_theme_stylebox_override("panel", sb)

	_title_lbl.text = title
	_title_lbl.modulate = bd.lightened(0.25)
	_sub_lbl.text = subtitle
	_remaining = maxf(3.0, duration_sec)
	_active = true
	_badge_lbl.modulate = bd.lightened(0.22)
	_badge_lbl.text = "%ds" % ceili(_remaining)

	if _tween != null and _tween.is_running():
		_tween.kill()
	visible = true
	if DisplayServer.get_name() != "headless":
		modulate.a = 0.0
		offset_top = 56
		offset_bottom = 104
		_tween = create_tween().set_parallel(true)
		_tween.tween_property(self, "modulate:a", 1.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_tween.tween_property(self, "offset_top", 80.0, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_tween.tween_property(self, "offset_bottom", 128.0, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	if not _active:
		return
	_remaining -= delta
	if _remaining <= 0.0:
		_active = false
		if DisplayServer.get_name() == "headless":
			visible = false
		else:
			if _tween != null and _tween.is_running():
				_tween.kill()
			_tween = create_tween()
			_tween.tween_property(self, "modulate:a", 0.0, 0.25)
			_tween.tween_callback(func(): visible = false)
		return
	_badge_lbl.text = "%ds" % ceili(_remaining)
