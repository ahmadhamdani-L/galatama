extends Control
## Contextual Bottom-Right Circular Action Buttons (Umpan, Serok, Reel + Glowing Gold CAST),
## Curved Segmented Power/Tension Arc Gauge ("Power 78%"), Waiting Anticipation Pills
## ("Menunggu ikan makan..." & "Perhatikan gerakan pelampung!"), and Official Judge Weigh-In / Hook Validation Card.

const Widgets := preload("res://scripts/ui/PremiumWidgets.gd")

signal open_racik_umpan_requested()
signal open_gear_rules_requested()

var fishing_ctrl: Node = null
var fight_ctrl: Node = null
var auto_fish_demo: bool = false
var demo_cast_power: float = 0.78
var force_show_power_arc: bool = false

var _arc_gauge: Control # Widgets.CurvedPowerArcGauge
var _aim_Angle_rad: float = 0.0

var _wait_top_pill: PanelContainer
var _wait_top_lbl: Label
var _wait_bottom_pill: PanelContainer
var _wait_bottom_lbl: Label

var _stance_button: Button
var _preset_pills_box: HBoxContainer
var _rig_stoper_box: HBoxContainer
var _rig_btn: Button
var _depth_btn: Button
var _fight_telemetry_pill: PanelContainer
var _fight_telemetry_lbl: Label
var _spool_dir_widget: Control
var _drag_slider: HSlider
var _drag_pct_lbl: Label
var _updating_drag_slider: bool = false
var _fight_hint_pill: PanelContainer
var _fight_hint_lbl: Label
var _pump_rod_btn: Button
var _distance_capsule: Control # Widgets.FloatingDistanceCapsule
var _coach_pill: PanelContainer
var _coach_lbl: Label
var _onboarding_dismissed: bool = false
const ONBOARDING_SAVE_PATH := "user://galatama_onboarding.cfg"

var _btn_umpan: Control # Widgets.CircularActionButton
var _weight_value: Label
var _weight_roll: Tween
var _weigh_tween: Tween
var _reward_row: HFlowContainer
var _btn_serok: Control
var _btn_reel: Control
var _btn_cast: Control

var _weigh_card: PanelContainer
var _weigh_verdict_pill: PanelContainer
var _weigh_header_lbl: Label
var _weigh_species_lbl: Label
var _weigh_hook_lbl: Label
var _weigh_verdict_lbl: Label
var _weigh_notes_lbl: Label
var _weigh_timer: float = 0.0

var _charging_cast: bool = false
var _cast_power: float = 0.78
var _charge_dir: float = 1.0
var _holding_reel: bool = false
var _pumping_rod: bool = false
var _phase_mode: String = "idle"
var _auto_cast_cooldown: float = 0.60


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(p_fishing: Node, p_fight: Node) -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 0
	offset_top = 0
	offset_right = 0
	offset_bottom = 0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	fishing_ctrl = p_fishing
	fight_ctrl = p_fight
	_load_onboarding_pref()
	_build_hud_elements()

	RoomManager.station_occupancy_changed.connect(func(_s): _refresh_visibility())
	RoomManager.room_joined.connect(func(_i): _refresh_visibility())
	RoomManager.room_left.connect(func(_r): visible = false)

	if fishing_ctrl != null:
		fishing_ctrl.bait_attached.connect(_on_bait_attached)
		fishing_ctrl.cast_accepted.connect(_on_cast_accepted)
		fishing_ctrl.cast_tactical_feedback.connect(_on_cast_tactical_feedback)
		fishing_ctrl.feeding_cue_received.connect(_on_feeding_cue)
		fishing_ctrl.bite_detected.connect(_on_bite_detected)
		fishing_ctrl.hook_resolved.connect(_on_hook_resolved)
		fishing_ctrl.line_cleared.connect(_on_line_cleared)
		fishing_ctrl.landing_completed.connect(_on_landing_completed)
		fishing_ctrl.rule_violation_received.connect(_on_rule_violation)

	if fight_ctrl != null:
		fight_ctrl.fight_state_updated.connect(_on_fight_state_updated)
		fight_ctrl.fight_event_triggered.connect(_on_fight_event)


func apply_joystick_aim(joy_x: float, delta: float) -> void:
	if _phase_mode != "idle" or RoomManager.local_station_id <= 0:
		return
	if absf(joy_x) > 0.06:
		var cam_sign: float = -1.0 if RoomManager.local_station_id <= 25 else 1.0
		_aim_Angle_rad = clampf(_aim_Angle_rad + joy_x * cam_sign * delta * 0.68, -0.52, 0.52)
		_update_live_cast_preview(true)


func _build_hud_elements() -> void:
	# 0. Projected 2D Floating Bobber / Aim Distance Capsule ("14.8 m" / "± 16.5 m" with pointer stem!)
	_distance_capsule = Widgets.FloatingDistanceCapsule.new()
	_distance_capsule.visible = false
	add_child(_distance_capsule)

	# 1. Curved Segmented Power / Fight Tension Arc Gauge on Left-Center of Angler (matching bottom-right reference!)
	_arc_gauge = Widgets.CurvedPowerArcGauge.new()
	_arc_gauge.position = Vector2(80, 250)
	_arc_gauge.visible = false
	add_child(_arc_gauge)

	# Quick Short / Medium / Long Tactical Zone Pills (subtle compact bar above action buttons when aiming)
	_preset_pills_box = HBoxContainer.new()
	_preset_pills_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_preset_pills_box.offset_left = -455
	_preset_pills_box.offset_top = -195
	_preset_pills_box.offset_right = -178
	_preset_pills_box.offset_bottom = -142
	_preset_pills_box.add_theme_constant_override("separation", 6)
	add_child(_preset_pills_box)

	_stance_button = Button.new()
	_stance_button.custom_minimum_size = Vector2(148, 48)
	_stance_button.add_theme_font_size_override("font_size", 14)
	_stance_button.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color("#0a212aea"), 18, Color("#ffcb55")))
	add_child(_stance_button)
	_stance_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_stance_button.offset_left = -166
	_stance_button.offset_right = -18
	_stance_button.offset_top = -201
	_stance_button.offset_bottom = -159
	_stance_button.pressed.connect(func():
		var player = RoomManager._local_player
		if player != null and not _charging_cast and _phase_mode == "idle":
			player.set_cast_stance(not player.is_standing_cast())
			_apply_phase_ui()
	)
	for pair in [["Pendek", 0.22], ["Sedang", 0.52], ["Jauh", 0.88]]:
		var pb := Button.new()
		pb.text = String(pair[0])
		pb.custom_minimum_size = Vector2(80, 48)
		pb.add_theme_font_size_override("font_size", 15)
		pb.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.08, 0.12, 0.16, 0.82), 12))
		var pval: float = float(pair[1])
		pb.pressed.connect(func(): _fire_preset_cast(pval))
		_preset_pills_box.add_child(pb)

	# Compact Rig (Pelampung vs Glosor) & Stoper Depth (Gantung / Tengah / Dasar) Selector Bar
	_rig_stoper_box = HBoxContainer.new()
	_rig_stoper_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_rig_stoper_box.offset_left = -455
	_rig_stoper_box.offset_top = -241
	_rig_stoper_box.offset_right = -18
	_rig_stoper_box.offset_bottom = -205
	_rig_stoper_box.alignment = BoxContainer.ALIGNMENT_END
	_rig_stoper_box.add_theme_constant_override("separation", 6)
	add_child(_rig_stoper_box)

	_rig_btn = Button.new()
	_rig_btn.custom_minimum_size = Vector2(146, 34)
	_rig_btn.add_theme_font_size_override("font_size", 12)
	_rig_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.08, 0.18, 0.22, 0.88), 14, Color(0.42, 0.88, 1.0, 0.55), 1))
	_rig_btn.text = "Teknik: Pelampung"
	_rig_btn.pressed.connect(func():
		if fishing_ctrl != null and _phase_mode == "idle":
			AudioManager.play_ui_tap()
			var rt: String = fishing_ctrl.cycle_rig_type()
			if rt == "glosor":
				AudioManager.play_glosor_bell()
			_refresh_rig_stoper_buttons()
			_update_live_cast_preview(true)
	)
	_rig_stoper_box.add_child(_rig_btn)

	_depth_btn = Button.new()
	_depth_btn.custom_minimum_size = Vector2(138, 34)
	_depth_btn.add_theme_font_size_override("font_size", 12)
	_depth_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.08, 0.14, 0.18, 0.88), 14, Color(0.95, 0.82, 0.34, 0.45), 1))
	_depth_btn.text = "Stoper: Tengah"
	_depth_btn.pressed.connect(func():
		if fishing_ctrl != null and _phase_mode == "idle":
			AudioManager.play_ui_tap()
			fishing_ctrl.cycle_depth_setting()
			_refresh_rig_stoper_buttons()
	)
	_rig_stoper_box.add_child(_depth_btn)

	# 4-Step Non-Blocking First-Time Angler Coach-Mark Bar
	_coach_pill = PanelContainer.new()
	_coach_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.07, 0.16, 0.20, 0.92), 14, Color(0.38, 0.94, 0.72, 0.65), 1))
	_coach_pill.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_coach_pill.offset_left = 256
	_coach_pill.offset_top = 84
	_coach_pill.offset_right = 684
	_coach_pill.offset_bottom = 122
	_coach_pill.visible = false
	add_child(_coach_pill)
	var c_row := HBoxContainer.new()
	c_row.add_theme_constant_override("separation", 8)
	_coach_pill.add_child(c_row)
	_coach_lbl = Label.new()
	_coach_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_coach_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_coach_lbl.add_theme_font_size_override("font_size", 11)
	_coach_lbl.modulate = Color(0.90, 0.98, 0.94)
	_coach_lbl.text = "Panduan 1/4: Ketuk [Umpan] untuk meracik oplosan & memasang kail."
	c_row.add_child(_coach_lbl)
	var c_close := Button.new()
	c_close.flat = true
	c_close.text = "✕"
	c_close.add_theme_font_size_override("font_size", 12)
	c_close.pressed.connect(func(): set_onboarding_enabled(false))
	c_row.add_child(c_close)

	# 2. Top-Right Waiting Status Pill ("Menunggu ikan makan...")
	_wait_top_pill = PanelContainer.new()
	_wait_top_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.06, 0.09, 0.13, 0.86), 20))
	_wait_top_pill.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_wait_top_pill.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_wait_top_pill.offset_left = -356
	_wait_top_pill.offset_top = 98
	_wait_top_pill.offset_right = -18
	_wait_top_pill.offset_bottom = 138
	_wait_top_pill.visible = false
	add_child(_wait_top_pill)

	var wt_row := HBoxContainer.new()
	wt_row.add_theme_constant_override("separation", 10)
	_wait_top_pill.add_child(wt_row)
	wt_row.add_child(Widgets.VectorIcon.new("fish_pill", Vector2(22, 20)))
	_wait_top_lbl = Label.new()
	_wait_top_lbl.add_theme_font_size_override("font_size", 14)
	_wait_top_lbl.text = "Menunggu ikan makan..."
	wt_row.add_child(_wait_top_lbl)

	# 3. Bottom-Center Anticipation / Bite Warning Pill ("!  Perhatikan gerakan pelampung!")
	_wait_bottom_pill = PanelContainer.new()
	_wait_bottom_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.07, 0.10, 0.14, 0.88), 22, Color(0.98, 0.82, 0.25, 0.38), 1))
	_wait_bottom_pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_wait_bottom_pill.offset_left = -180
	_wait_bottom_pill.offset_top = -66
	_wait_bottom_pill.offset_right = 180
	_wait_bottom_pill.offset_bottom = -22
	_wait_bottom_pill.visible = false
	add_child(_wait_bottom_pill)

	var wb_row := HBoxContainer.new()
	wb_row.alignment = BoxContainer.ALIGNMENT_CENTER
	wb_row.add_theme_constant_override("separation", 10)
	_wait_bottom_pill.add_child(wb_row)
	wb_row.add_child(Widgets.VectorIcon.new("warn", Vector2(22, 22)))
	_wait_bottom_lbl = Label.new()
	_wait_bottom_lbl.add_theme_font_size_override("font_size", 14)
	_wait_bottom_lbl.text = "Perhatikan gerakan pelampung!"
	wb_row.add_child(_wait_bottom_lbl)

	# 4. Tarik-Ulur Live Tactical Coaching Pill + Fight Telemetry Pill (Drag +/- & Distance) + ANGKAT JORAN Pump Lever!
	_fight_hint_pill = PanelContainer.new()
	_fight_hint_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.11, 0.14, 0.18, 0.92), 16, Color(0.98, 0.80, 0.24, 0.72), 1))
	_fight_hint_pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_fight_hint_pill.offset_left = -250
	_fight_hint_pill.offset_top = -114
	_fight_hint_pill.offset_right = 250
	_fight_hint_pill.offset_bottom = -74
	_fight_hint_pill.visible = false
	add_child(_fight_hint_pill)

	_fight_hint_lbl = Label.new()
	_fight_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fight_hint_lbl.add_theme_font_size_override("font_size", 13)
	_fight_hint_lbl.modulate = Color(1.0, 0.92, 0.56)
	_fight_hint_lbl.text = "POMPA JORAN & GULUNG BERIRAMA!"
	_fight_hint_pill.add_child(_fight_hint_lbl)

	_pump_rod_btn = Button.new()
	_pump_rod_btn.text = "▲ ANGKAT JORAN"
	_pump_rod_btn.tooltip_text = "Tahan untuk memompa joran ke atas (68°) & mengangkat lele yang ngebor lumpur! [W / ↑]"
	_pump_rod_btn.custom_minimum_size = Vector2(154, 46)
	_pump_rod_btn.add_theme_font_size_override("font_size", 13)
	_pump_rod_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.10, 0.24, 0.28, 0.92), 18, Color(0.38, 0.92, 1.0, 0.78), 2))
	_pump_rod_btn.add_theme_stylebox_override("pressed", Widgets.make_glass_pill(Color(0.18, 0.42, 0.44, 0.98), 18, Color(1.0, 0.86, 0.30, 0.95), 2))
	_pump_rod_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_pump_rod_btn.offset_left = -172
	_pump_rod_btn.offset_top = -202
	_pump_rod_btn.offset_right = -18
	_pump_rod_btn.offset_bottom = -156
	_pump_rod_btn.visible = false
	_pump_rod_btn.button_down.connect(func():
		_pumping_rod = true
		if AudioManager.has_method("play_rod_pump"):
			AudioManager.play_rod_pump()
		else:
			AudioManager.play_ui_tap()
	)
	_pump_rod_btn.button_up.connect(func(): _pumping_rod = false)
	add_child(_pump_rod_btn)

	_fight_telemetry_pill = PanelContainer.new()
	_fight_telemetry_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.05, 0.09, 0.14, 0.92), 18, Color(0.45, 0.82, 0.98, 0.36), 1))
	_fight_telemetry_pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_fight_telemetry_pill.offset_left = -286
	_fight_telemetry_pill.offset_top = -68
	_fight_telemetry_pill.offset_right = 286
	_fight_telemetry_pill.offset_bottom = -16
	_fight_telemetry_pill.visible = false
	add_child(_fight_telemetry_pill)

	var ft_row := HBoxContainer.new()
	ft_row.alignment = BoxContainer.ALIGNMENT_CENTER
	ft_row.add_theme_constant_override("separation", 10)
	_fight_telemetry_pill.add_child(ft_row)

	_spool_dir_widget = Widgets.SpoolAndFishDirWidget.new()
	ft_row.add_child(_spool_dir_widget)

	_fight_telemetry_lbl = Label.new()
	_fight_telemetry_lbl.add_theme_font_size_override("font_size", 12)
	_fight_telemetry_lbl.text = "14.0 m · Joran 48°"
	ft_row.add_child(_fight_telemetry_lbl)

	var drag_box := HBoxContainer.new()
	drag_box.alignment = BoxContainer.ALIGNMENT_CENTER
	drag_box.add_theme_constant_override("separation", 6)
	ft_row.add_child(drag_box)

	_drag_pct_lbl = Label.new()
	_drag_pct_lbl.custom_minimum_size = Vector2(68, 0)
	_drag_pct_lbl.add_theme_font_size_override("font_size", 12)
	_drag_pct_lbl.modulate = Color(1.0, 0.88, 0.46)
	_drag_pct_lbl.text = "Drag 50%"
	drag_box.add_child(_drag_pct_lbl)

	_drag_slider = HSlider.new()
	_drag_slider.min_value = 0.12
	_drag_slider.max_value = 0.95
	_drag_slider.step = 0.01
	_drag_slider.value = 0.50
	_drag_slider.custom_minimum_size = Vector2(118, 24)
	_drag_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_drag_slider.tooltip_text = "Geser jempol untuk menyetel Drag Reel [Q / Z]"
	_drag_slider.value_changed.connect(func(v: float):
		if _updating_drag_slider:
			return
		_drag_pct_lbl.text = "Drag %d%%" % int(round(v * 100.0))
		if fight_ctrl != null:
			fight_ctrl.set_drag(v)
	)
	drag_box.add_child(_drag_slider)

	# 5. Bottom-Right Circular Action Buttons (Umpan, Serok, Reel + Large Glowing Gold CAST Button!)
	_btn_umpan = Widgets.CircularActionButton.new("umpan", "Umpan", Vector2(74, 74), false)
	_btn_umpan.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_btn_umpan.offset_left = -392
	_btn_umpan.offset_top = -96
	_btn_umpan.offset_right = -318
	_btn_umpan.offset_bottom = -22
	_btn_umpan.pressed.connect(func():
		AudioManager.play_ui_tap()
		if _phase_mode == "idle":
			open_racik_umpan_requested.emit()
	)
	add_child(_btn_umpan)

	_btn_serok = Widgets.CircularActionButton.new("serok", "Serok", Vector2(74, 74), false)
	_btn_serok.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_btn_serok.offset_left = -310
	_btn_serok.offset_top = -96
	_btn_serok.offset_right = -236
	_btn_serok.offset_bottom = -22
	_btn_serok.pressed.connect(_on_serok_pressed)
	add_child(_btn_serok)

	_btn_reel = Widgets.CircularActionButton.new("reel", "Reel", Vector2(74, 74), false)
	_btn_reel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_btn_reel.offset_left = -228
	_btn_reel.offset_top = -96
	_btn_reel.offset_right = -154
	_btn_reel.offset_bottom = -22
	_btn_reel.pressed.connect(_on_reel_secondary_pressed)
	add_child(_btn_reel)

	_btn_cast = Widgets.CircularActionButton.new("cast", "CAST", Vector2(128, 128), true)
	_btn_cast.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_btn_cast.offset_left = -146
	_btn_cast.offset_top = -142
	_btn_cast.offset_right = -18
	_btn_cast.offset_bottom = -14
	_btn_cast.hold_started.connect(_on_primary_gold_down)
	_btn_cast.hold_released.connect(_on_primary_gold_up)
	add_child(_btn_cast)

	# 6. Official Galatama Judge Weigh-In & Hook-Location Validation Card
	_build_judge_weigh_card()


func _build_judge_weigh_card() -> void:
	_weigh_card = PanelContainer.new()
	var card_sb := Widgets.make_glass_pill(Color(0.05, 0.09, 0.13, 0.96), 20, Color(0.96, 0.78, 0.22, 0.88), 2)
	card_sb.content_margin_left = 18
	card_sb.content_margin_right = 18
	card_sb.content_margin_top = 16
	card_sb.content_margin_bottom = 16
	_weigh_card.add_theme_stylebox_override("panel", card_sb)
	_weigh_card.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_weigh_card.offset_left = -456
	_weigh_card.offset_top = -196
	_weigh_card.offset_right = -24
	_weigh_card.offset_bottom = 172
	_weigh_card.visible = false
	add_child(_weigh_card)

	var wv := VBoxContainer.new()
	wv.add_theme_constant_override("separation", 8)
	_weigh_card.add_child(wv)

	_weigh_verdict_pill = PanelContainer.new()
	_weigh_verdict_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_weigh_verdict_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.09, 0.28, 0.20, 0.95), 14, Color(0.32, 0.96, 0.62, 0.85), 1))
	wv.add_child(_weigh_verdict_pill)

	_weigh_header_lbl = Label.new()
	_weigh_header_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weigh_header_lbl.add_theme_font_size_override("font_size", 13)
	_weigh_header_lbl.text = "SAH • KAIL DI MULUT"
	_weigh_verdict_pill.add_child(_weigh_header_lbl)

	_weigh_species_lbl = Label.new()
	_weigh_species_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weigh_species_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_weigh_species_lbl.add_theme_font_size_override("font_size", 17)
	wv.add_child(_weigh_species_lbl)

	_weight_value = preload("res://scripts/ui/GalatamaStyle.gd").heading(wv, "0.000 KG", 36)
	_weight_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weight_value.modulate = Color(1.0, 0.92, 0.48)

	_weigh_hook_lbl = Label.new()
	_weigh_hook_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weigh_hook_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_weigh_hook_lbl.add_theme_font_size_override("font_size", 13)
	wv.add_child(_weigh_hook_lbl)

	_reward_row = HFlowContainer.new()
	_reward_row.alignment = FlowContainer.ALIGNMENT_CENTER
	_reward_row.add_theme_constant_override("h_separation", 6)
	_reward_row.add_theme_constant_override("v_separation", 4)
	wv.add_child(_reward_row)

	_weigh_verdict_lbl = Label.new()
	_weigh_verdict_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weigh_verdict_lbl.add_theme_font_size_override("font_size", 13)
	wv.add_child(_weigh_verdict_lbl)

	_weigh_notes_lbl = Label.new()
	_weigh_notes_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_weigh_notes_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weigh_notes_lbl.add_theme_font_size_override("font_size", 11)
	_weigh_notes_lbl.modulate = Color(0.80, 0.88, 0.94)
	wv.add_child(_weigh_notes_lbl)

	var rel_btn := Button.new()
	rel_btn.custom_minimum_size = Vector2(0, 38)
	rel_btn.text = "Lepaskan Hidup ke Kolam (Catch & Release)"
	preload("res://scripts/ui/GalatamaStyle.gd").primary(rel_btn)
	rel_btn.pressed.connect(_dismiss_weigh_card)
	wv.add_child(rel_btn)


func _dismiss_weigh_card() -> void:
	_weigh_card.visible = false
	_weigh_timer = 0.0
	if RoomManager._arena_node != null and RoomManager._arena_node.get("fish_visuals") != null:
		RoomManager._arena_node.fish_visuals.hide_landed_fish_inspection()


func _refresh_visibility() -> void:
	visible = RoomManager.local_station_id > 0
	if not visible:
		_phase_mode = "idle"
		if RoomManager._local_player != null:
			RoomManager._local_player.cancel_cast_windup()
	_apply_phase_ui()
	if visible and _phase_mode == "idle":
		_update_live_cast_preview(true)


func _on_serok_pressed() -> void:
	if _phase_mode == "fighting" and fight_ctrl != null and fight_ctrl.can_land and fishing_ctrl != null:
		fishing_ctrl.request_landing()
	else:
		open_gear_rules_requested.emit()


func _on_reel_secondary_pressed() -> void:
	if _phase_mode == "waiting" and fishing_ctrl != null:
		fishing_ctrl.request_cancel_cast()
	elif _phase_mode == "fighting" and fight_ctrl != null:
		fight_ctrl.adjust_drag(0.08)
	else:
		open_gear_rules_requested.emit()


func _on_primary_gold_down() -> void:
	if _phase_mode == "idle":
		if fishing_ctrl != null and not fishing_ctrl.hook_baited:
			open_racik_umpan_requested.emit()
			return
		_start_cast_charge()
	elif _phase_mode == "waiting" and fishing_ctrl != null:
		# Early jerk during waiting tests premature strike discipline!
		fishing_ctrl.request_hook()
	elif _phase_mode == "biting" and fishing_ctrl != null:
		fishing_ctrl.request_hook()
	elif _phase_mode == "fighting":
		if fight_ctrl != null and fight_ctrl.can_land and fishing_ctrl != null:
			fishing_ctrl.request_landing()
		else:
			_holding_reel = true


func _on_primary_gold_up() -> void:
	if _charging_cast:
		_release_cast_charge()
	_holding_reel = false


func _fire_preset_cast(power_val: float) -> void:
	if _phase_mode != "idle" or fishing_ctrl == null:
		return
	if not fishing_ctrl.hook_baited:
		fishing_ctrl.request_attach_bait("bait_pelet_standar", "medium")
		get_tree().create_timer(0.12).timeout.connect(func():
			_cast_power = clampf(power_val, 0.15, 1.0)
			fishing_ctrl.request_cast(_cast_power, _aim_Angle_rad, 42.0)
		)
		return
	_cast_power = clampf(power_val, 0.15, 1.0)
	_arc_gauge.power_ratio = _cast_power
	_arc_gauge.queue_redraw()
	if RoomManager._local_player != null:
		RoomManager._local_player.cancel_cast_windup()
	fishing_ctrl.request_cast(_cast_power, _aim_Angle_rad, 42.0)


func _start_cast_charge() -> void:
	if _phase_mode != "idle":
		return
	_charging_cast = true
	_cast_power = 0.22
	_charge_dir = 1.0
	_arc_gauge.title_text = "Power"
	_arc_gauge.secondary_ratio = -1.0
	_arc_gauge.power_ratio = _cast_power
	_arc_gauge.visible = true
	_arc_gauge.queue_redraw()
	if RoomManager._local_player != null:
		RoomManager._local_player.begin_cast_windup()


func _release_cast_charge() -> void:
	if not _charging_cast:
		return
	_charging_cast = false
	_arc_gauge.visible = force_show_power_arc
	if RoomManager._local_player != null:
		RoomManager._local_player.cancel_cast_windup()
	if fishing_ctrl != null:
		fishing_ctrl.request_cast(_cast_power, _aim_Angle_rad, 42.0)


func _update_live_cast_preview(show_3d_ring: bool) -> void:
	if fishing_ctrl == null or RoomManager.local_station_id <= 0:
		return
	var est: Dictionary = fishing_ctrl.estimate_cast_landing(_cast_power, _aim_Angle_rad, 42.0)
	var z_id: String = String(est["zone"])
	if show_3d_ring and RoomManager._local_player != null:
		RoomManager._local_player.update_cast_aim_preview(est["landing_pos"], z_id)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or (get_viewport().gui_get_focus_owner() is LineEdit):
		return
	if event is InputEventKey:
		if event.keycode == KEY_SPACE:
			if event.pressed and not event.echo:
				if _phase_mode == "idle" and fishing_ctrl != null and not fishing_ctrl.hook_baited:
					fishing_ctrl.request_attach_bait()
				else:
					_on_primary_gold_down()
			elif not event.pressed:
				_on_primary_gold_up()
		elif event.pressed and not event.echo:
			if event.keycode == KEY_F and _phase_mode == "fighting" and fight_ctrl != null and fight_ctrl.can_land:
				fishing_ctrl.request_landing()
			elif event.keycode == KEY_Q and _phase_mode == "fighting" and fight_ctrl != null:
				fight_ctrl.adjust_drag(-0.08)
			elif event.keycode == KEY_Z and _phase_mode == "fighting" and fight_ctrl != null:
				fight_ctrl.adjust_drag(0.08)
			elif event.keycode == KEY_B and _phase_mode == "idle":
				open_racik_umpan_requested.emit()


func _process(delta: float) -> void:
	if _weigh_timer > 0.0:
		_weigh_timer -= delta
		if _weigh_timer <= 0.0:
			_dismiss_weigh_card()

	if not visible:
		if _distance_capsule != null:
			_distance_capsule.visible = false
		return

	_update_projected_distance_capsule()

	if fishing_ctrl != null:
		_btn_umpan.badge_ratio = 1.0 if fishing_ctrl.hook_baited else (fishing_ctrl.current_bait_condition if _phase_mode == "waiting" else -1.0)
		_btn_umpan.queue_redraw()

	if _phase_mode == "idle" and not (get_viewport().gui_get_focus_owner() is LineEdit):
		var aim_axis := Input.get_axis("move_left", "move_right")
		if absf(aim_axis) > 0.05:
			apply_joystick_aim(aim_axis, delta)

	if _charging_cast:
		_cast_power += _charge_dir * delta * 0.92
		if _cast_power >= 1.0:
			_cast_power = 1.0
			_charge_dir = -1.0
		elif _cast_power <= 0.16:
			_cast_power = 0.16
			_charge_dir = 1.0
		_arc_gauge.power_ratio = _cast_power
		_arc_gauge.queue_redraw()
		_update_live_cast_preview(true)

	if _phase_mode == "fighting" and fight_ctrl != null:
		var key_pump: bool = not (get_viewport().gui_get_focus_owner() is LineEdit) and Input.is_action_pressed("move_forward")
		var pump_active: bool = _pumping_rod or key_pump
		var reel_val: float = 0.86 if _holding_reel else 0.0
		var angle_val: float = 68.0 if pump_active else (53.0 if _holding_reel else 40.0)
		if auto_fish_demo:
			if fight_ctrl.current_phase == "fish_run" or fight_ctrl.current_tension > 0.78:
				reel_val = 0.0 # Smart Tarik-Ulur: Ulur senar when fish surges!
				angle_val = 48.0
			elif fight_ctrl.current_phase == "mud_dive":
				reel_val = 0.35
				angle_val = 68.0 # Lift Babon out of bottom mud!
			else:
				reel_val = 0.88
				angle_val = 55.0
			if fight_ctrl.can_land and fishing_ctrl != null:
				fishing_ctrl.request_landing()
		fight_ctrl.set_local_fight_controls(reel_val, angle_val)
		if _spool_dir_widget != null:
			_spool_dir_widget.reel_in_rate = reel_val
			_spool_dir_widget.line_out_speed = fight_ctrl.current_line_out_speed
		AudioManager.update_fight_audio(true, fight_ctrl.current_tension, reel_val > 0.35 or fight_ctrl.current_line_out_speed > 0.20)
	else:
		_pumping_rod = false
		AudioManager.stop_fight_loops()

	# Do not auto-cast a new round while the Official Panitia Weigh-In Card & 3D Hanging Scale are on screen!
	if auto_fish_demo and fishing_ctrl != null and not _weigh_card.visible:
		if _phase_mode == "idle":
			_auto_cast_cooldown -= delta
			if _auto_cast_cooldown <= 0.0:
				_auto_cast_cooldown = 1.1
				if not fishing_ctrl.hook_baited:
					fishing_ctrl.request_attach_bait("", "medium")
				else:
					_cast_power = clampf(demo_cast_power, 0.18, 0.96)
					_arc_gauge.power_ratio = _cast_power
					fishing_ctrl.request_cast(_cast_power, _aim_Angle_rad, 42.0)
		elif _phase_mode == "biting":
			fishing_ctrl.request_hook()


func set_cast_gauge_preview_mode(enabled: bool, power_pct: float = 0.78) -> void:
	force_show_power_arc = enabled
	_cast_power = clampf(power_pct, 0.16, 1.0)
	_arc_gauge.title_text = "Power"
	_arc_gauge.secondary_ratio = -1.0
	_arc_gauge.power_ratio = _cast_power
	_arc_gauge.visible = enabled
	_arc_gauge.queue_redraw()
	_update_live_cast_preview(true)


func _update_projected_distance_capsule() -> void:
	if _distance_capsule == null:
		return
	var lp := RoomManager._local_player
	if lp == null or lp.get("_fishing_rig") == null or _weigh_card.visible:
		_distance_capsule.visible = false
		return
	var rig = lp._fishing_rig
	if not bool(rig.badge_visible):
		_distance_capsule.visible = false
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.is_position_behind(rig.badge_world_anchor):
		_distance_capsule.visible = false
		return
	var water_2d := cam.unproject_position(rig.badge_world_anchor)
	var vp_sz := get_viewport_rect().size
	var pill_offset := Vector2(36.0, -44.0) if water_2d.x < vp_sz.x * 0.76 else Vector2(-42.0, -44.0)
	var pill_center := (water_2d + pill_offset).clamp(Vector2(64.0, 96.0), vp_sz - Vector2(64.0, 120.0))
	_distance_capsule.label_text = String(rig.badge_text)
	_distance_capsule.position = pill_center - _distance_capsule.size * 0.5
	_distance_capsule.stem_offset = water_2d - pill_center
	_distance_capsule.visible = true
	_distance_capsule.queue_redraw()


func _load_onboarding_pref() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(ONBOARDING_SAVE_PATH) == OK:
		_onboarding_dismissed = bool(cfg.get_value("onboarding", "dismissed", false))


func set_onboarding_enabled(enabled: bool) -> void:
	_onboarding_dismissed = not enabled
	var cfg := ConfigFile.new()
	cfg.set_value("onboarding", "dismissed", _onboarding_dismissed)
	cfg.save(ONBOARDING_SAVE_PATH)
	_apply_phase_ui()


func _refresh_rig_stoper_buttons() -> void:
	if _rig_btn == null or _depth_btn == null or fishing_ctrl == null:
		return
	var rt: String = String(fishing_ctrl.current_rig_type)
	var ds: String = String(fishing_ctrl.current_depth_setting)
	_rig_btn.text = "Teknik: %s" % fishing_ctrl.format_rig_indonesia(rt)
	if rt == "glosor":
		_depth_btn.text = "Timah: Dasar Kolam"
		_depth_btn.disabled = true
	else:
		_depth_btn.text = "Stoper: %s" % fishing_ctrl.format_depth_indonesia(ds)
		_depth_btn.disabled = false


func _apply_phase_ui() -> void:
	var is_idle := (_phase_mode == "idle")
	var is_wait := (_phase_mode == "waiting")
	var is_bite := (_phase_mode == "biting")
	var is_fight := (_phase_mode == "fighting")
	var net_ready: bool = is_fight and fight_ctrl != null and fight_ctrl.can_land

	_stance_button.visible = is_idle
	_stance_button.text = "Duduk lagi" if RoomManager._local_player != null and RoomManager._local_player.is_standing_cast() else "Berdiri di lapak"
	_preset_pills_box.visible = is_idle
	if _rig_stoper_box != null:
		_rig_stoper_box.visible = is_idle
		_refresh_rig_stoper_buttons()
	_pump_rod_btn.visible = is_fight
	_fight_hint_pill.visible = is_fight
	_btn_umpan.visible = true
	_btn_serok.visible = true
	_btn_reel.visible = true
	_btn_umpan.modulate.a = 1.0 if is_idle else 0.44
	_btn_serok.modulate.a = 1.0 if net_ready else 0.46
	_btn_reel.modulate.a = 1.0 if (is_wait or is_fight) else 0.54
	_btn_reel.caption = "Tarik" if is_wait else ("Drag+" if is_fight else "Reel")
	_btn_reel.queue_redraw()
	_wait_top_pill.visible = is_wait or is_bite or force_show_power_arc
	_wait_bottom_pill.visible = is_wait or is_bite or force_show_power_arc
	_fight_telemetry_pill.visible = is_fight
	_arc_gauge.visible = _charging_cast or is_fight or force_show_power_arc

	var baited: bool = (fishing_ctrl != null and fishing_ctrl.hook_baited)
	if _coach_pill != null:
		var cli_auto := "--autostart-online" in OS.get_cmdline_user_args()
		var show_coach := visible and not _onboarding_dismissed and not auto_fish_demo and not force_show_power_arc and not cli_auto
		_coach_pill.visible = show_coach
		if show_coach and _coach_lbl != null:
			if is_fight:
				_coach_lbl.text = "Panduan 4/4: Geser Slider Drag, lepas gulungan saat ikan lari, tahan [▲ ANGKAT JORAN] & [SEROK!]."
			elif is_wait or is_bite:
				_coach_lbl.text = "Panduan 3/4: Jangan sentak saat Gesrek senar! Ketuk [SENTAK!] saat pelampung tenggelam / lonceng bunyi."
			elif baited:
				_coach_lbl.text = "Panduan 2/4: Pilih Teknik Pelampung/Glosor & Stoper, arahkan joystick, lalu tahan [LEMPAR]."
			else:
				_coach_lbl.text = "Panduan 1/4: Ketuk tombol [Umpan] di kanan bawah untuk meracik oplosan & memasang kail."
	_btn_umpan.highlight_active = is_idle and not baited
	_btn_serok.highlight_active = net_ready

	if is_bite:
		_btn_cast.caption = "SENTAK!"
		_btn_cast.highlight_active = true
	elif is_fight:
		_btn_cast.caption = "SEROK!" if (fight_ctrl != null and fight_ctrl.can_land) else "GULUNG"
		_btn_cast.highlight_active = (fight_ctrl != null and fight_ctrl.can_land)
	elif is_wait:
		_btn_cast.caption = "SENTAK"
		_btn_cast.highlight_active = false
	else:
		_btn_cast.caption = "LEMPAR" if baited else "UMPAN"
		_btn_cast.highlight_active = false

	_btn_umpan.queue_redraw()
	_btn_serok.queue_redraw()
	_btn_cast.queue_redraw()


func _on_bait_attached(_payload: Dictionary) -> void:
	if RoomManager._local_player != null:
		RoomManager._local_player.show_bait_change()
	_apply_phase_ui()
	_update_live_cast_preview(true)


func _on_cast_accepted(pid: String, _bpos: Vector3, _enc_id: String, dist_m: float, z_id: String) -> void:
	if pid != AuthenticationManager.player_id and pid != "offline_local":
		return
	_phase_mode = "waiting"
	_wait_top_lbl.text = "Menunggu ikan makan..."
	var is_glosor := fishing_ctrl != null and String(fishing_ctrl.current_rig_type) == "glosor"
	var rig_cue := "Perhatikan ujung joran & lonceng Glosor!" if is_glosor else "Perhatikan gerakan pelampung!"
	_wait_bottom_lbl.text = "%s (%.1f m · %s)" % [rig_cue, dist_m, fishing_ctrl.format_zone_indonesia(z_id)]
	_apply_phase_ui()


func _on_cast_tactical_feedback(payload: Dictionary) -> void:
	var matched := bool(payload.get("hotspot_matched", false))
	var streak := int(payload.get("spot_accuracy_streak", 0))
	if matched and streak >= 2:
		_wait_top_lbl.text = "Lemparan Nitik x%d tepat di Blukutuk Ikan!" % streak
	elif matched:
		_wait_top_lbl.text = "Tepat di titik Blukutuk aktif! Menunggu sambar..."
	elif streak >= 2:
		_wait_top_lbl.text = "Titik Nitik x%d aktif (aroma umpan terkumpul)..." % streak


func _on_feeding_cue(cue: String, _ai_st: String, bait_cond: float) -> void:
	var cond_pct := int(round(bait_cond * 100.0))
	match cue:
		"water_ripple":
			_wait_top_lbl.text = "Blukutuk ikan mendekati titik umpan..."
			_wait_bottom_lbl.text = "Riak halus terlihat di sekitar pelampung! (Umpan %d%%)" % cond_pct
		"false_line_rub":
			_wait_top_lbl.text = "Kumis / ekor ikan menyenggol senar (Gesrek)!"
			_wait_bottom_lbl.text = "AWAS GESREK SENAR — Jangan sentak dulu agar tidak foul-hook!"
		"line_movement":
			_wait_top_lbl.text = "Ikan mengendus aroma umpan..."
			_wait_bottom_lbl.text = "Senar bergerak perlahan — tunggu pelampung tenggelam mantap!"
		"subtle_nibble":
			_wait_top_lbl.text = "Ikan mencicipi umpan..."
			_wait_bottom_lbl.text = "Ketukan halus terasa! Siap sentak saat pelampung dibawa!"
		"fish_rejected_bait":
			_wait_top_lbl.text = "Ikan menolak & menjauh..."
			_wait_bottom_lbl.text = "Umpan diabaikan ikan (Sisa %d%%) — sesuaikan essen dengan cuaca!" % cond_pct
		"bait_dissolved", "fish_rejected_bait_empty":
			_phase_mode = "idle"
			_apply_phase_ui()


func _on_bite_detected(_enc_id: String, intensity: String, _win_ms: int) -> void:
	_phase_mode = "biting"
	_wait_top_lbl.text = "Umpan disambar!"
	_wait_bottom_lbl.text = "Sentak sekarang agar kail terkait di mulut!"
	_apply_phase_ui()


func _on_hook_resolved(pid: String, hooked: bool, reason: String, h_loc: String, is_foul: bool) -> void:
	if pid != AuthenticationManager.player_id and pid != "offline_local":
		return
	if hooked:
		_phase_mode = "fighting"
		_arc_gauge.title_text = "Tegangan"
		if is_foul:
			_fight_telemetry_lbl.text = "PERINGATAN: Gerakan ikan miring tidak wajar (%s)!" % h_loc.to_upper()
	else:
		_phase_mode = "idle"
		_wait_bottom_lbl.text = "Kail lepas (%s) — Pasang umpan kembali." % reason
		_update_live_cast_preview(true)
	_apply_phase_ui()


func _on_fight_state_updated(st: Dictionary) -> void:
	_phase_mode = "fighting"
	var tens: float = float(st.get("tension", 0.0))
	var stam: float = float(st.get("stamina_ratio", 1.0))
	var dist: float = float(st.get("distance_m", 10.0))
	var drag_v: float = float(st.get("drag", 0.5))
	var net_ok: bool = bool(st.get("can_land", false))
	var is_foul: bool = bool(st.get("foul_hooked", false))
	var f_phase: String = String(st.get("phase", "pump_and_reel"))
	var out_spd: float = float(st.get("line_out_speed_mps", 0.0))
	var rod_ang: float = float(st.get("rod_angle", 48.0))
	var hint_txt: String = String(st.get("tackle_hint", ""))

	_arc_gauge.title_text = "Tegangan"
	_arc_gauge.power_ratio = tens
	_arc_gauge.secondary_ratio = stam
	_arc_gauge.queue_redraw()

	if _fight_hint_pill != null and _fight_hint_lbl != null:
		var hint_map := {
			"ulur_senar": "IKAN NGAMUK LARI — LEPAS GULUNGAN (ULUR SENAR)!",
			"angkat_joran": "LELE NGEBOR DASAR LUMPUR — TAHAN TOMBOL ANGKAT JORAN!",
			"joran_mentok": "BEBAN JORAN MENTOK — KURANGI DRAG ATAU ULUR SENAR!",
			"pompa_gulung": "TARIK-ULUR: Pompa Angkat Joran lalu Gulung saat ikan kendor!",
			"siap_serok": "IKAN SUDAH DI BIBIR LAPAK — TEKAN SEROK SEKARANG!",
		}
		if hint_map.has(hint_txt):
			hint_txt = String(hint_map[hint_txt])
		var h_col := Color(0.32, 0.96, 0.64, 0.80)
		if f_phase == "fish_run" or out_spd > 0.15:
			h_col = Color(1.0, 0.42, 0.22, 0.92)
			if hint_txt.is_empty():
				hint_txt = "IKAN LARI (Ulur %.1f m/dtk) — LEPAS GULUNGAN!" % out_spd
		elif f_phase == "mud_dive":
			h_col = Color(0.98, 0.78, 0.20, 0.92)
			if hint_txt.is_empty():
				hint_txt = "LELE NGEBOR LUMPUR — TAHAN TOMBOL ANGKAT JORAN!"
		elif net_ok:
			h_col = Color(0.28, 0.98, 0.58, 0.95)
			hint_txt = "IKAN SUDAH DI BIBIR LAPAK — TEKAN SEROK SEKARANG!"
		elif hint_txt.is_empty():
			hint_txt = "TARIK-ULUR: Pompa Angkat Joran lalu Gulung saat ikan kendor!"
		_fight_hint_lbl.text = hint_txt
		_fight_hint_lbl.modulate = h_col.lightened(0.25)
		_fight_hint_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.06, 0.10, 0.15, 0.93), 16, h_col, 2))

	var spool_str: String = (" · FOUL" if is_foul else "") + (" · SIAP SEROK!" if net_ok else "")
	_fight_telemetry_lbl.text = "%.1f m · Joran %d°%s" % [
		dist,
		int(round(rod_ang)),
		spool_str,
	]
	if _spool_dir_widget != null:
		_spool_dir_widget.line_out_speed = out_spd
		_spool_dir_widget.fish_pull_dir = float(st.get("fish_pull_dir", 0.0))
		_spool_dir_widget.fight_phase = f_phase
		_spool_dir_widget.queue_redraw()
	if _drag_slider != null and not _drag_slider.has_focus():
		_updating_drag_slider = true
		_drag_slider.value = drag_v
		_drag_pct_lbl.text = "Drag %d%%" % int(round(drag_v * 100.0))
		_updating_drag_slider = false
	_apply_phase_ui()


func _on_fight_event(ev: String, payload: Dictionary) -> void:
	var pid := String(payload.get("player_id", ""))
	if pid != AuthenticationManager.player_id:
		return
	if ev in ["line_snapped", "fish_escaped"]:
		_phase_mode = "idle"
		_apply_phase_ui()
		_update_live_cast_preview(true)


func _on_line_cleared(pid: String, reason: String) -> void:
	if pid != AuthenticationManager.player_id and pid != "offline_local":
		return
	if reason in ["bite_missed", "line_retrieved", "line_snapped", "fish_escaped"]:
		_holding_reel = false
		_phase_mode = "idle"
		_apply_phase_ui()
		_update_live_cast_preview(true)


func _on_rule_violation(verdict: Dictionary) -> void:
	_wait_bottom_pill.visible = true
	_wait_bottom_lbl.text = "PELANGGARAN ATURAN: " + String(verdict.get("message", "Ditolak Panitia"))


func _on_landing_completed(payload: Dictionary) -> void:
	var pid := String(payload.get("player_id", ""))
	if pid != AuthenticationManager.player_id and pid != "offline_local":
		return
	_phase_mode = "idle"
	_holding_reel = false
	_apply_phase_ui()

	# Populate Official Judge Weigh-In & Hook-Location Validation Card!
	var is_valid := bool(payload.get("is_valid_catch", true))
	var sp_name := String(payload.get("species_name", "Lele Galatama"))
	var wt := float(payload.get("weight_kg", 0.0))
	var ln := float(payload.get("length_cm", 0.0))
	var h_lbl := String(payload.get("hook_location_label", "Mulut Ikan (SAH)"))
	var gold_a := int(payload.get("gold_awarded", 0))
	var xp_a := int(payload.get("xp_awarded", 0))
	var notes := String(payload.get("referee_notes", ""))

	var is_babon := bool(payload.get("is_babon", false))
	var border_c := Color(0.24, 0.96, 0.56, 0.92) if is_valid else Color(1.0, 0.26, 0.24, 0.95)
	var card_sb := Widgets.make_glass_pill(Color(0.05, 0.09, 0.13, 0.96), 20, border_c, 2)
	card_sb.content_margin_left = 18
	card_sb.content_margin_right = 18
	card_sb.content_margin_top = 16
	card_sb.content_margin_bottom = 16
	_weigh_card.add_theme_stylebox_override("panel", card_sb)
	if _weigh_verdict_pill != null:
		_weigh_verdict_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(
			Color(0.09, 0.28, 0.20, 0.95) if is_valid else Color(0.30, 0.09, 0.10, 0.95),
			14,
			border_c,
			1
		))
	_weigh_header_lbl.text = ("🏆 INDUKAN BABON • SAH DI MULUT" if is_babon else "SAH • KAIL DI MULUT") if is_valid else "DISKUALIFIKASI • FOUL HOOK"
	_weigh_header_lbl.modulate = Color(1.0, 0.92, 0.42) if is_babon else (Color(0.50, 1.0, 0.72) if is_valid else Color(1.0, 0.45, 0.42))
	_weigh_species_lbl.text = sp_name + ("  •  %.1f cm" % ln if ln > 0 else "")
	_weight_value.modulate = Color(1.0, 0.90, 0.38) if is_valid else Color(0.95, 0.52, 0.48)
	if _weight_roll:
		_weight_roll.kill()
	_weight_roll = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_weight_roll.tween_method(func(value: float): _weight_value.text = "%.3f KG" % value, 0.0, wt, 0.58)
	for old in _reward_row.get_children():
		old.queue_free()
	var chips_to_show: Array[String] = []
	if is_valid and bool(payload.get("has_jackpot_ribbon", false)):
		chips_to_show.append("🎀 IKAN PITA +%dG" % maxi(250, int(payload.get("ribbon_bonus_gold", 250))))
	if is_valid and bool(payload.get("is_new_pond_record", false)):
		chips_to_show.append("🏅 REKOR KOLAM BARU!")
	if is_valid and pid != "offline_local":
		chips_to_show.append("◉ +%d Gold" % gold_a)
		chips_to_show.append("✦ +%d XP" % xp_a)
	chips_to_show.append("↺ Catch & Release")
	if is_valid and not _onboarding_dismissed:
		set_onboarding_enabled(false)
	for reward in chips_to_show:
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.11, 0.24, 0.26, 0.92), 12))
		_reward_row.add_child(chip)
		var cl := Label.new()
		cl.add_theme_font_size_override("font_size", 12)
		cl.modulate = Color(0.95, 0.96, 0.86)
		cl.text = reward
		chip.add_child(cl)
	_weigh_hook_lbl.text = "Verifikasi Kail Panitia: %s" % h_lbl
	_weigh_hook_lbl.modulate = Color(0.42, 0.98, 0.66) if is_valid else Color(1.0, 0.42, 0.38)

	if pid == "offline_local":
		_weigh_verdict_lbl.text = "Mode Latihan • Tercatat Sah" if is_valid else "Mode Latihan • Foul-Hook (0 Poin)"
		_weigh_verdict_lbl.modulate = Color(1.0, 0.86, 0.34) if is_valid else Color(1.0, 0.48, 0.44)
	elif is_valid:
		_weigh_verdict_lbl.text = "RESMI MASUK KLASEMEN TURNAMEN"
		_weigh_verdict_lbl.modulate = Color(1.0, 0.88, 0.34)
	else:
		_weigh_verdict_lbl.text = "TIDAK DIHITUNG DI KLASEMEN (0 POIN)"
		_weigh_verdict_lbl.modulate = Color(1.0, 0.50, 0.45)

	_weigh_notes_lbl.text = notes
	_weigh_card.visible = true
	_weigh_card.pivot_offset = _weigh_card.size * 0.5
	if _weigh_tween != null:
		_weigh_tween.kill()
	_weigh_card.modulate.a = 0.0
	_weigh_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_weigh_tween.tween_property(_weigh_card, "modulate:a", 1.0, 0.18)
	_weigh_tween.tween_property(_weigh_card, "scale", Vector2.ONE, 0.22).from(Vector2(0.92, 0.92))
	_weigh_timer = 5.8
