extends Control
class_name FightFeedbackWidgets
## Polished, non-blocking fishing combat feedback:
## 1) Animated Strike Timing Callout ("SENTAK SEMPURNA!" / "SENTAK TEPAT!" / "HAMPIR TELAT!")
## 2) Directional Counter-Steer Chevrons (Left / Right) + Species Trait Pill during fight.

const Widgets := preload("res://scripts/ui/PremiumWidgets.gd")

var _strike_card: PanelContainer
var _strike_lbl: Label
var _strike_sub: Label
var _strike_tween: Tween

var _steer_root: Control
var _left_pill: PanelContainer
var _left_lbl: Label
var _right_pill: PanelContainer
var _right_lbl: Label
var _trait_pill: PanelContainer
var _trait_lbl: Label
var _pulse_clock: float = 0.0
var _active_steer_dir: int = 0 # -1 = steer left, +1 = steer right, 0 = hidden
var _steer_good: bool = false
var _tangle_danger: bool = false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_strike_callout()
	_build_counter_steer_and_trait()


func _build_strike_callout() -> void:
	_strike_card = PanelContainer.new()
	_strike_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := Widgets.make_glass_pill(Color(0.06, 0.11, 0.16, 0.94), 18, Color(1.0, 0.84, 0.24, 0.96), 2)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	_strike_card.add_theme_stylebox_override("panel", sb)
	_strike_card.set_anchors_preset(Control.PRESET_CENTER)
	_strike_card.offset_left = -180
	_strike_card.offset_right = 180
	_strike_card.offset_top = -155
	_strike_card.offset_bottom = -95
	_strike_card.visible = false
	add_child(_strike_card)

	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 2)
	_strike_card.add_child(vb)

	_strike_lbl = Label.new()
	_strike_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strike_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_strike_lbl.add_theme_font_size_override("font_size", 19)
	vb.add_child(_strike_lbl)

	_strike_sub = Label.new()
	_strike_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strike_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_strike_sub.add_theme_font_size_override("font_size", 11)
	vb.add_child(_strike_sub)


func _build_counter_steer_and_trait() -> void:
	_steer_root = Control.new()
	_steer_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_steer_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_steer_root.visible = false
	add_child(_steer_root)

	# Species tactical trait badge tucked neatly above the Duel Tug-of-War bar
	_trait_pill = PanelContainer.new()
	_trait_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tsb := Widgets.make_glass_pill(Color(0.05, 0.11, 0.16, 0.86), 12, Color(0.45, 0.86, 0.98, 0.45), 1)
	tsb.content_margin_left = 12
	tsb.content_margin_right = 12
	tsb.content_margin_top = 3
	tsb.content_margin_bottom = 3
	_trait_pill.add_theme_stylebox_override("panel", tsb)
	_trait_pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_trait_pill.offset_left = -165
	_trait_pill.offset_right = 165
	_trait_pill.offset_top = -196
	_trait_pill.offset_bottom = -172
	_steer_root.add_child(_trait_pill)

	_trait_lbl = Label.new()
	_trait_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_trait_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_trait_lbl.add_theme_font_size_override("font_size", 11)
	_trait_lbl.modulate = Color(0.84, 0.95, 1.0)
	_trait_pill.add_child(_trait_lbl)

	# Left directional counter-steer chevron pill
	_left_pill = PanelContainer.new()
	_left_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_left_pill.offset_left = -418
	_left_pill.offset_right = -258
	_left_pill.offset_top = -164
	_left_pill.offset_bottom = -124
	_left_pill.visible = false
	_steer_root.add_child(_left_pill)
	_left_lbl = Label.new()
	_left_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_left_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_left_lbl.add_theme_font_size_override("font_size", 12)
	_left_pill.add_child(_left_lbl)

	# Right directional counter-steer chevron pill
	_right_pill = PanelContainer.new()
	_right_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right_pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_right_pill.offset_left = 258
	_right_pill.offset_right = 418
	_right_pill.offset_top = -164
	_right_pill.offset_bottom = -124
	_right_pill.visible = false
	_steer_root.add_child(_right_pill)
	_right_lbl = Label.new()
	_right_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_right_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_right_lbl.add_theme_font_size_override("font_size", 12)
	_right_pill.add_child(_right_lbl)


func show_strike_quality(quality: String) -> void:
	if _strike_card == null:
		return
	var title := ""
	var sub := ""
	var border_col := Color(1.0, 0.84, 0.24, 0.96)
	var bg_col := Color(0.14, 0.11, 0.04, 0.94)
	match quality:
		"perfect":
			title = LocalizationManager.t("strike_perfect_t") if LocalizationManager != null else "⚡ SENTAK SEMPURNA!"
			sub = LocalizationManager.t("strike_perfect_s") if LocalizationManager != null else "Kail menancap mantap · Stamina ikan -12%"
			border_col = Color(1.0, 0.86, 0.24, 0.98)
			bg_col = Color(0.16, 0.12, 0.03, 0.95)
		"good":
			title = LocalizationManager.t("strike_good_t") if LocalizationManager != null else "✓ SENTAK TEPAT!"
			sub = LocalizationManager.t("strike_good_s") if LocalizationManager != null else "Tarik-ulur stabil, jaga tegangan senar"
			border_col = Color(0.28, 0.96, 0.62, 0.95)
			bg_col = Color(0.05, 0.16, 0.12, 0.94)
		_:
			title = LocalizationManager.t("strike_late_t") if LocalizationManager != null else "⚠ HAMPIR TELAT!"
			sub = LocalizationManager.t("strike_late_s") if LocalizationManager != null else "Kail menancap tipis — hati-hati mocel!"
			border_col = Color(1.0, 0.56, 0.24, 0.95)
			bg_col = Color(0.18, 0.09, 0.04, 0.94)

	var sb := Widgets.make_glass_pill(bg_col, 18, border_col, 2)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	_strike_card.add_theme_stylebox_override("panel", sb)
	_strike_lbl.text = title
	_strike_lbl.modulate = border_col.lightened(0.22)
	_strike_sub.text = sub
	_strike_sub.modulate = Color(0.92, 0.96, 0.98)

	if _strike_tween != null and _strike_tween.is_running():
		_strike_tween.kill()
	_strike_card.visible = true
	_strike_card.pivot_offset = _strike_card.size * 0.5
	_strike_card.modulate.a = 0.0
	_strike_card.scale = Vector2(0.72, 0.72)
	_strike_card.offset_top = -148
	_strike_card.offset_bottom = -88
	if DisplayServer.get_name() == "headless":
		_strike_card.modulate.a = 1.0
		_strike_card.scale = Vector2.ONE
		return
	_strike_tween = create_tween()
	_strike_tween.set_parallel(true)
	_strike_tween.tween_property(_strike_card, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_strike_tween.tween_property(_strike_card, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_strike_tween.tween_property(_strike_card, "offset_top", -168.0, 0.30).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_strike_tween.tween_property(_strike_card, "offset_bottom", -108.0, 0.30).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_strike_tween.chain().tween_interval(0.85)
	_strike_tween.chain().tween_property(_strike_card, "modulate:a", 0.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_strike_tween.chain().tween_callback(func(): _strike_card.visible = false)


func update_fight_cues(active: bool, screen_pull_dir: float, steer_good: bool, tangle_risk: bool, fish_family: String, phase: String) -> void:
	if _steer_root == null:
		return
	_steer_root.visible = active
	if not active:
		_active_steer_dir = 0
		_left_pill.visible = false
		_right_pill.visible = false
		return

	# Species tactical trait badge
	var trait_key := "trait_catfish"
	var fallback_trait := "🐟 LELE · Awas Ngebor Lumpur (Angkat Joran!)"
	match fish_family:
		"bawal", "pacu":
			trait_key = "trait_bawal"
			fallback_trait = "🦷 BAWAL · Gigi Tajam & Sprint Mendadak!"
		"patin":
			trait_key = "trait_patin"
			fallback_trait = "⚡ PATIN · Lari Menyamping — Counter-Steer!"
		"carp":
			trait_key = "trait_carp"
			fallback_trait = "👑 IKAN MAS · Awas Ledakan Dekat Bibir Kolam!"
		"arapaima":
			trait_key = "trait_arapaima"
			fallback_trait = "🐉 ARAPAIMA BOSS · Mainkan Drag & Pompa Joran!"
	_trait_lbl.text = LocalizationManager.t(trait_key) if LocalizationManager != null else fallback_trait

	# Show counter-steer arrow in OPPOSITE direction of fish pull when significant
	_steer_good = steer_good
	_tangle_danger = tangle_risk
	if absf(screen_pull_dir) >= 0.32 or tangle_risk:
		_active_steer_dir = -1 if screen_pull_dir > 0.0 else 1
	else:
		_active_steer_dir = 0

	var show_l := (_active_steer_dir < 0)
	var show_r := (_active_steer_dir > 0)
	_left_pill.visible = show_l
	_right_pill.visible = show_r

	var col := Color(0.26, 0.96, 0.62, 0.92) if steer_good else (Color(1.0, 0.26, 0.24, 0.96) if tangle_risk else Color(1.0, 0.82, 0.24, 0.92))
	var bg := Color(0.05, 0.16, 0.12, 0.90) if steer_good else (Color(0.22, 0.05, 0.06, 0.92) if tangle_risk else Color(0.14, 0.10, 0.03, 0.90))
	var sb := Widgets.make_glass_pill(bg, 14, col, 2)
	if show_l:
		_left_pill.add_theme_stylebox_override("panel", sb)
		var ltxt := LocalizationManager.t("steer_good_left") if (steer_good and LocalizationManager != null) else (LocalizationManager.t("steer_left") if LocalizationManager != null else "◀◀ TAHAN KIRI")
		_left_lbl.text = ltxt
		_left_lbl.modulate = col.lightened(0.24)
	if show_r:
		_right_pill.add_theme_stylebox_override("panel", sb)
		var rtxt := LocalizationManager.t("steer_good_right") if (steer_good and LocalizationManager != null) else (LocalizationManager.t("steer_right") if LocalizationManager != null else "TAHAN KANAN ▶▶")
		_right_lbl.text = rtxt
		_right_lbl.modulate = col.lightened(0.24)
	if phase == "mud_dive":
		_trait_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.20, 0.13, 0.03, 0.92), 12, Color(1.0, 0.80, 0.22, 0.90), 2))
	else:
		_trait_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.05, 0.11, 0.16, 0.86), 12, Color(0.45, 0.86, 0.98, 0.45), 1))


func _process(delta: float) -> void:
	if _active_steer_dir == 0 or not _steer_root.visible:
		return
	_pulse_clock += delta * (9.0 if _tangle_danger else 5.5)
	var pulse := 0.86 + 0.14 * sin(_pulse_clock)
	var target_pill := _left_pill if _active_steer_dir < 0 else _right_pill
	if target_pill != null and target_pill.visible:
		target_pill.modulate.a = pulse
