extends Control
## Contextual Bottom-Right Circular Action Buttons (Umpan, Serok, Reel + Glowing Gold CAST),
## Curved Segmented Power/Tension Arc Gauge ("Power 78%"), Waiting Anticipation Pills
## ("Menunggu ikan makan..." & "Perhatikan gerakan pelampung!"), and Official Judge Weigh-In / Hook Validation Card.

const TrophyPhoto := preload("res://scripts/ui/TrophyPhoto.gd")
const Album := preload("res://scripts/ui/TrophyAlbum.gd")
const Widgets := preload("res://scripts/ui/PremiumWidgets.gd")

signal open_racik_umpan_requested()
signal open_gear_rules_requested()
signal weigh_closed()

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
var _tactics_toggle_btn: Button
var _tactics_drawer: PanelContainer
var _tactics_open: bool = false
var _preset_pills_box: HBoxContainer
var _rig_stoper_box: HBoxContainer
var _rig_btn: Button
var _depth_btn: Button
var _chum_btn: Button
var _rod_dur_pill: Button
var _rod_dur_lbl: Button
var _last_rod_dur_pct: int = 100
var _preset_zone_btns: Array[Button] = []
var _release_btn: Button
var _photo_btn: Button
var _weigh_spin_hint_lbl: Label
var _shutter_flash: ColorRect
var _chum_used_local: int = 0
var _last_photo_path: String = ""
var _last_weigh_meta: Dictionary = {}
var _photo_in_progress := false
var _strike_sweet_green: ColorRect
var _strike_sweet_gold: ColorRect
var _strike_late_red: ColorRect
var _strike_cb_symbols: Label
var _fight_telemetry_pill: PanelContainer
var _fight_telemetry_lbl: Label
var _spool_dir_widget: Control
var _drag_slider: HSlider
var _drag_pct_lbl: Label
var _updating_drag_slider: bool = false
var _fight_hint_pill: PanelContainer
var _fight_hint_lbl: Label
var _duel_tug_panel: PanelContainer
var _duel_fish_lbl: Label
var _duel_you_lbl: Label
var _duel_stam_lbl: Label
var _duel_track: Control
var _duel_fill_fish: ColorRect
var _duel_fill_you: ColorRect
var _duel_marker: ColorRect
var _duel_balance: float = 0.5

var _strike_timing_panel: PanelContainer
var _strike_prompt_lbl: Label
var _strike_track: Control
var _strike_cursor: ColorRect
var _bite_window_sec: float = 2.0
var _bite_elapsed_sec: float = 0.0

var _wait_elapsed_sec: float = 0.0
var _wait_30s_alert_shown: bool = false

var _event_alert_card: PanelContainer
var _event_alert_title: Label
var _rule_warning_banner: PanelContainer
var _rule_warning_hdr: Label
var _rule_warning_msg: Label
var _rule_warning_timer: float = 0.0
var _event_alert_body: Label
var _event_alert_btn: Button
var _event_alert_btn2: Button
var _event_alert_timer: float = 0.0
var _event_alert_action: Callable = Callable()
var _event_alert_action2: Callable = Callable()
var _double_gold_btn: Button
var _last_catch_id: String = ""
var _last_catch_gold: int = 0
var _double_gold_claimed_catch_id: String = ""
const FAILURE_BAIT_LOCK_SEC: float = 3.0
var _bait_lock_timer: float = 0.0
var _bait_lock_last_sec: int = 0

var _pump_rod_btn: Button
var _steer_left_btn: Button
var _steer_right_btn: Button
var _steering_dir: float = 0.0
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
var _fight_feedback: Control # FightFeedbackWidgets
var _line_clip_btn: Button
var _twitch_btn: Button
var _quick_recraft_btn: Button
var _line_clip_enabled: bool = false
var _line_clip_power: float = 0.65
var _line_clip_angle: float = 0.0
var _line_clip_dist_m: float = 13.0
var _twitch_cooldown: float = 0.0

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
var _gp_r2_down: bool = false
var _pumping_rod: bool = false
var _phase_mode: String = "idle"
var _last_net_ready := false
var _last_hint_color := Color.TRANSPARENT
var _load_label: Label
var stick := Vector2.ZERO
var tutorial_active := false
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
	InventoryController.reward_incomplete.connect(_on_reward_incomplete)

	RoomManager.station_occupancy_changed.connect(func(_s): _refresh_visibility())
	RoomManager.practice_started.connect(func(): _chum_used_local = 0)
	RoomManager.room_joined.connect(func(_i):
		_chum_used_local = 0
		_refresh_chum_button()
		_refresh_visibility()
	)
	RoomManager.room_left.connect(func(_r):
		_chum_used_local = 0
		visible = false
	)
	RoomManager.pond_rules_updated.connect(func(_a, _all): _refresh_chum_button())
	InventoryController.inventory_loaded.connect(func(_inv, _prof): _refresh_rod_durability_badge())
	if LocalizationManager != null:
		LocalizationManager.language_changed.connect(func(_l): _apply_hud_localization())
		_apply_hud_localization()

	if fishing_ctrl != null:
		fishing_ctrl.bait_attached.connect(_on_bait_attached)
		fishing_ctrl.chum_accepted.connect(_on_chum_accepted)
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
	if _phase_mode != "idle" or RoomManager.local_station_id <= 0 or RoomManager._local_player == null:
		return
	if absf(joy_x) > 0.06:
		var cam_sign: float = RoomManager._local_player.aim_sign()
		_aim_Angle_rad = clampf(_aim_Angle_rad + joy_x * cam_sign * delta * 0.68, -0.52, 0.52)
		_update_live_cast_preview(true)


func _place(ctrl: Control, x: float, y: float, w: float, h: float) -> void:
	ctrl.offset_left = x
	ctrl.offset_top = y
	ctrl.offset_right = x + w
	ctrl.offset_bottom = y + h


func adapt_layout(scale_factor: float) -> void:
	if _btn_cast == null:
		return
	var font := roundi(16 * scale_factor)
	for lbl in [_fight_telemetry_lbl, _drag_pct_lbl, _duel_fish_lbl, _duel_you_lbl, _duel_stam_lbl,
			_fight_hint_lbl, _wait_bottom_lbl, _coach_lbl, _weigh_notes_lbl, _weigh_verdict_lbl, _weigh_hook_lbl,
			_steer_left_btn, _steer_right_btn, _pump_rod_btn, _tactics_toggle_btn, _rig_btn, _depth_btn, _chum_btn,
			_stance_button, _rod_dur_pill, _event_alert_body, _rule_warning_msg, _photo_btn, _release_btn]:
		lbl.add_theme_font_size_override("font_size", font)
	for lbl in [_wait_top_lbl, _strike_prompt_lbl, _weigh_species_lbl, _event_alert_title]:
		lbl.add_theme_font_size_override("font_size", font + 3)
	_weight_value.add_theme_font_size_override("font_size", font + 26)
	_place(_fight_telemetry_pill, -276, -78, 552, 68)
	_place(_fight_hint_pill, -276, -128, 552, 44)
	_place(_duel_tug_panel, -276, -196, 552, 44)
	_place(_wait_bottom_pill, -240, -138, 480, 52)
	_wait_top_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wait_bottom_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_place(_wait_top_pill, -260, 120, 520, 54)
	_place(_strike_timing_panel, -266, -164, 532, 78)
	_place(_coach_pill, -290, 102, 580, 60)
	_place(_tactics_toggle_btn, -340, -228, 290, 48)
	_place(_tactics_drawer, -640, -370, 590, 134)
	_place(_pump_rod_btn, -286, -256, 204, 56)
	_place(_steer_left_btn, -286, -320, 98, 54)
	_place(_steer_right_btn, -178, -320, 98, 54)
	var primary := 136.0 * scale_factor
	_place(_btn_cast, -primary - 38, -172, primary, primary)
	_place(_btn_serok, -304, -189, 86, 84)
	_place(_btn_reel, -304, -98, 86, 84)
	_place(_btn_umpan, -408, -119, 94, 94)
	_arc_gauge.position = Vector2(34, size.y - 473)
	for lbl in [_wait_top_lbl, _wait_bottom_lbl, _fight_hint_lbl, _coach_lbl]:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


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

	# Collapsible Premium "Teknik & Taktik" Drawer (Closed by default for clean screen; tap to toggle Pelampung/Stoper/Bom/Jarak/Berdiri!)
	_tactics_toggle_btn = Button.new()
	_tactics_toggle_btn.custom_minimum_size = Vector2(210, 36)
	_tactics_toggle_btn.add_theme_font_size_override("font_size", 12)
	_tactics_toggle_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.06, 0.13, 0.19, 0.92), 18, Color(0.98, 0.80, 0.28, 0.68), 1))
	_tactics_toggle_btn.add_theme_stylebox_override("hover", Widgets.make_glass_pill(Color(0.10, 0.20, 0.28, 0.96), 18, Color(1.0, 0.86, 0.36, 0.92), 1))
	_tactics_toggle_btn.text = "⚙ Teknik: Pelampung · Tengah ▴"
	_tactics_toggle_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_tactics_toggle_btn.offset_left = -282
	_tactics_toggle_btn.offset_top = -226
	_tactics_toggle_btn.offset_right = -72
	_tactics_toggle_btn.offset_bottom = -190
	_tactics_toggle_btn.pressed.connect(func():
		AudioManager.play_ui_tap()
		_tactics_open = not _tactics_open
		_apply_phase_ui()
	)
	add_child(_tactics_toggle_btn)

	_tactics_drawer = PanelContainer.new()
	var td_sb := Widgets.make_glass_pill(Color(0.05, 0.10, 0.15, 0.94), 16, Color(0.98, 0.80, 0.28, 0.55), 1)
	td_sb.content_margin_left = 10
	td_sb.content_margin_right = 10
	td_sb.content_margin_top = 8
	td_sb.content_margin_bottom = 8
	_tactics_drawer.add_theme_stylebox_override("panel", td_sb)
	_tactics_drawer.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_tactics_drawer.offset_left = -526
	_tactics_drawer.offset_top = -336
	_tactics_drawer.offset_right = -72
	_tactics_drawer.offset_bottom = -232
	_tactics_drawer.visible = false
	add_child(_tactics_drawer)

	var td_vbox := VBoxContainer.new()
	td_vbox.add_theme_constant_override("separation", 6)
	_tactics_drawer.add_child(td_vbox)

	# Row 1 inside collapsible drawer: Rig (Pelampung vs Glosor), Stoper Depth, Chum/Boman & Rod Durability
	_rig_stoper_box = HBoxContainer.new()
	_rig_stoper_box.alignment = BoxContainer.ALIGNMENT_END
	_rig_stoper_box.add_theme_constant_override("separation", 6)
	td_vbox.add_child(_rig_stoper_box)

	# Row 2 inside collapsible drawer: Quick Short/Med/Long Cast + Sit/Stand Stance
	_preset_pills_box = HBoxContainer.new()
	_preset_pills_box.alignment = BoxContainer.ALIGNMENT_END
	_preset_pills_box.add_theme_constant_override("separation", 6)
	td_vbox.add_child(_preset_pills_box)

	for pair in [["Pendek", 0.22], ["Sedang", 0.52], ["Jauh", 0.88]]:
		var pb := Button.new()
		pb.text = String(pair[0])
		pb.custom_minimum_size = Vector2(78, 38)
		pb.add_theme_font_size_override("font_size", 13)
		pb.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.08, 0.13, 0.18, 0.90), 12, Color(0.45, 0.82, 0.98, 0.35), 1))
		var pval: float = float(pair[1])
		pb.pressed.connect(func(): _fire_preset_cast(pval))
		_preset_pills_box.add_child(pb)
		_preset_zone_btns.append(pb)

	_stance_button = Button.new()
	_stance_button.custom_minimum_size = Vector2(138, 38)
	_stance_button.add_theme_font_size_override("font_size", 12)
	_stance_button.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color("#0a212aea"), 14, Color("#ffcb55"), 1))
	_stance_button.pressed.connect(func():
		var player = RoomManager._local_player
		if player != null and not _charging_cast and _phase_mode == "idle":
			player.set_cast_stance(not player.is_standing_cast())
			_apply_phase_ui()
	)
	_preset_pills_box.add_child(_stance_button)

	# Line Clip ("Nitik Spot") button inside collapsible tactics drawer
	_line_clip_btn = Button.new()
	_line_clip_btn.custom_minimum_size = Vector2(126, 38)
	_line_clip_btn.add_theme_font_size_override("font_size", 11)
	_line_clip_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.08, 0.14, 0.19, 0.90), 14, Color(0.55, 0.78, 0.90, 0.40), 1))
	_line_clip_btn.text = LocalizationManager.t("hud_nitik_off") if LocalizationManager != null else "📌 Nitik: OFF"
	_line_clip_btn.pressed.connect(_toggle_line_clip)
	_preset_pills_box.add_child(_line_clip_btn)

	# 1-Tap Re-Craft favorite bait pill (only shown when idle, unbaited & a previous recipe exists)
	_quick_recraft_btn = Button.new()
	_quick_recraft_btn.custom_minimum_size = Vector2(210, 36)
	_quick_recraft_btn.add_theme_font_size_override("font_size", 12)
	_quick_recraft_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.16, 0.12, 0.04, 0.94), 18, Color(1.0, 0.82, 0.26, 0.85), 1))
	_quick_recraft_btn.text = LocalizationManager.t("hud_quick_recraft") if LocalizationManager != null else "⚡ Racik Ulang Cepat"
	_quick_recraft_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_quick_recraft_btn.offset_left = -282
	_quick_recraft_btn.offset_top = -268
	_quick_recraft_btn.offset_right = -72
	_quick_recraft_btn.offset_bottom = -232
	_quick_recraft_btn.visible = false
	_quick_recraft_btn.pressed.connect(_on_quick_recraft_pressed)
	add_child(_quick_recraft_btn)

	# Active Twitch ("Goda Umpan") pill while waiting (zero overlap with wait pill / fight controls)
	_twitch_btn = Button.new()
	_twitch_btn.custom_minimum_size = Vector2(168, 36)
	_twitch_btn.add_theme_font_size_override("font_size", 12)
	_twitch_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.06, 0.16, 0.22, 0.92), 18, Color(0.38, 0.92, 0.96, 0.72), 1))
	_twitch_btn.text = LocalizationManager.t("hud_twitch_btn") if LocalizationManager != null else "〰 Goda Umpan"
	_twitch_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_twitch_btn.offset_left = -84
	_twitch_btn.offset_top = -110
	_twitch_btn.offset_right = 84
	_twitch_btn.offset_bottom = -74
	_twitch_btn.visible = false
	_twitch_btn.pressed.connect(_on_twitch_pressed)
	add_child(_twitch_btn)

	# Animated Strike Callout + Directional Counter-Steer + Species Trait overlay
	_fight_feedback = preload("res://scripts/ui/FightFeedbackWidgets.gd").new()
	add_child(_fight_feedback)

	_rig_btn = Button.new()
	_rig_btn.custom_minimum_size = Vector2(126, 36)
	_rig_btn.add_theme_font_size_override("font_size", 11)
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
	_depth_btn.custom_minimum_size = Vector2(114, 36)
	_depth_btn.add_theme_font_size_override("font_size", 11)
	_depth_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.08, 0.14, 0.18, 0.88), 14, Color(0.95, 0.82, 0.34, 0.45), 1))
	_depth_btn.text = "Stoper: Tengah"
	_depth_btn.pressed.connect(func():
		if fishing_ctrl != null and _phase_mode == "idle":
			AudioManager.play_ui_tap()
			fishing_ctrl.cycle_depth_setting()
			_refresh_rig_stoper_buttons()
	)
	_rig_stoper_box.add_child(_depth_btn)

	# Deliberate "Ngebom Umpan" (Chumming / Boman) Tactical Button (rule-aware per pond!)
	_chum_btn = Button.new()
	_chum_btn.custom_minimum_size = Vector2(82, 34)
	_chum_btn.add_theme_font_size_override("font_size", 11)
	_chum_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.22, 0.14, 0.06, 0.90), 14, Color(0.98, 0.72, 0.24, 0.72), 1))
	_chum_btn.text = "Bom (3)"
	_chum_btn.pressed.connect(func():
		if fishing_ctrl != null and _phase_mode == "idle":
			AudioManager.play_ui_tap()
			fishing_ctrl.request_chum_boman(_aim_Angle_rad, _cast_power)
	)
	_rig_stoper_box.add_child(_chum_btn)

	# 1-Tap Clickable Live Rod Durability & Instant Repair Button (Green -> Amber -> Red PATAH 0% -> tap repairs rod!)
	_rod_dur_pill = Button.new()
	_rod_dur_pill.custom_minimum_size = Vector2(96, 34)
	_rod_dur_pill.add_theme_font_size_override("font_size", 11)
	_rod_dur_pill.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.08, 0.16, 0.14, 0.88), 14, Color(0.36, 0.92, 0.62, 0.55), 1))
	_rod_dur_pill.modulate = Color(0.76, 0.98, 0.84)
	_rod_dur_pill.text = "Joran 100%"
	_rod_dur_pill.pressed.connect(_on_hud_rod_repair_pressed)
	_rig_stoper_box.add_child(_rod_dur_pill)
	_rod_dur_lbl = _rod_dur_pill
	_refresh_rod_durability_badge()

	# 4-Step Non-Blocking First-Time Angler Coach-Mark Bar
	_coach_pill = PanelContainer.new()
	_coach_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.07, 0.16, 0.20, 0.92), 14, Color(0.38, 0.94, 0.72, 0.65), 1))
	_coach_pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_coach_pill.offset_left = -240
	_coach_pill.offset_top = 104
	_coach_pill.offset_right = 240
	_coach_pill.offset_bottom = 142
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

	# 2. Premium Top-Center Live Fish Activity Status Pill (ZERO overlap with Top-Right Ronde 1/1 card!)
	_wait_top_pill = PanelContainer.new()
	var wtp_sb := Widgets.make_glass_pill(Color(0.05, 0.11, 0.16, 0.92), 20, Color(0.36, 0.88, 0.98, 0.58), 1)
	wtp_sb.content_margin_left = 16
	wtp_sb.content_margin_right = 16
	wtp_sb.content_margin_top = 7
	wtp_sb.content_margin_bottom = 7
	_wait_top_pill.add_theme_stylebox_override("panel", wtp_sb)
	_wait_top_pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_wait_top_pill.offset_left = -225
	_wait_top_pill.offset_top = 104
	_wait_top_pill.offset_right = 225
	_wait_top_pill.offset_bottom = 140
	_wait_top_pill.z_index = 40
	_wait_top_pill.visible = false
	add_child(_wait_top_pill)

	var wt_row := HBoxContainer.new()
	wt_row.alignment = BoxContainer.ALIGNMENT_CENTER
	wt_row.add_theme_constant_override("separation", 10)
	_wait_top_pill.add_child(wt_row)
	wt_row.add_child(Widgets.VectorIcon.new("fish_pill", Vector2(20, 18)))
	_wait_top_lbl = Label.new()
	_wait_top_lbl.add_theme_font_size_override("font_size", 13)
	_wait_top_lbl.modulate = Color(0.92, 0.98, 1.0)
	_wait_top_lbl.text = "Menunggu ikan makan..."
	wt_row.add_child(_wait_top_lbl)

	# 3. Bottom-Center Anticipation / Bite Warning Pill ("!  Perhatikan gerakan pelampung!")
	_wait_bottom_pill = PanelContainer.new()
	_wait_bottom_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.07, 0.10, 0.14, 0.88), 22, Color(0.98, 0.82, 0.25, 0.38), 1))
	_wait_bottom_pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_wait_bottom_pill.offset_left = -240
	_wait_bottom_pill.offset_top = -138
	_wait_bottom_pill.offset_right = 240
	_wait_bottom_pill.offset_bottom = -86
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
	_pump_rod_btn.text = LocalizationManager.t("hud_pump_rod") if LocalizationManager != null else "▲ ANGKAT JORAN"
	_pump_rod_btn.tooltip_text = LocalizationManager.t("hud_tip_pump") if LocalizationManager != null else "Tahan untuk memompa joran ke atas (68°) [W / ↑]"
	_pump_rod_btn.custom_minimum_size = Vector2(154, 46)
	_pump_rod_btn.add_theme_font_size_override("font_size", 13)
	_pump_rod_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.10, 0.24, 0.28, 0.92), 18, Color(0.38, 0.92, 1.0, 0.78), 2))
	_pump_rod_btn.add_theme_stylebox_override("pressed", Widgets.make_glass_pill(Color(0.18, 0.42, 0.44, 0.98), 18, Color(1.0, 0.86, 0.30, 0.95), 2))
	_pump_rod_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_pump_rod_btn.offset_left = -202
	_pump_rod_btn.offset_top = -222
	_pump_rod_btn.offset_right = -44
	_pump_rod_btn.offset_bottom = -174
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

	# Counter-Steer Left / Right Buttons (ergonomic mobile thumb reach!)
	_steer_left_btn = Button.new()
	_steer_left_btn.text = LocalizationManager.t("hud_steer_left") if LocalizationManager != null else "◀ KIRI"
	_steer_left_btn.tooltip_text = LocalizationManager.t("hud_tip_steer_l") if LocalizationManager != null else "Tahan untuk mengarahkan joran ke KIRI [A / ←]"
	_steer_left_btn.custom_minimum_size = Vector2(76, 42)
	_steer_left_btn.add_theme_font_size_override("font_size", 12)
	_steer_left_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.08, 0.16, 0.22, 0.90), 14, Color(0.45, 0.85, 0.98, 0.55), 1))
	_steer_left_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_steer_left_btn.offset_left = -202
	_steer_left_btn.offset_top = -270
	_steer_left_btn.offset_right = -126
	_steer_left_btn.offset_bottom = -228
	_steer_left_btn.visible = false
	_steer_left_btn.button_down.connect(func(): _steering_dir = -1.0)
	_steer_left_btn.button_up.connect(func(): if _steering_dir < 0.0: _steering_dir = 0.0)
	add_child(_steer_left_btn)

	_steer_right_btn = Button.new()
	_steer_right_btn.text = LocalizationManager.t("hud_steer_right") if LocalizationManager != null else "KANAN ▶"
	_steer_right_btn.tooltip_text = LocalizationManager.t("hud_tip_steer_r") if LocalizationManager != null else "Tahan untuk mengarahkan joran ke KANAN [D / →]"
	_steer_right_btn.custom_minimum_size = Vector2(76, 42)
	_steer_right_btn.add_theme_font_size_override("font_size", 12)
	_steer_right_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.08, 0.16, 0.22, 0.90), 14, Color(0.45, 0.85, 0.98, 0.55), 1))
	_steer_right_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_steer_right_btn.offset_left = -120
	_steer_right_btn.offset_top = -270
	_steer_right_btn.offset_right = -44
	_steer_right_btn.offset_bottom = -228
	_steer_right_btn.visible = false
	_steer_right_btn.button_down.connect(func(): _steering_dir = 1.0)
	_steer_right_btn.button_up.connect(func(): if _steering_dir > 0.0: _steering_dir = 0.0)
	add_child(_steer_right_btn)

	_fight_telemetry_pill = PanelContainer.new()
	_fight_telemetry_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.05, 0.09, 0.14, 0.92), 18, Color(0.45, 0.82, 0.98, 0.36), 1))
	_fight_telemetry_pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_fight_telemetry_pill.offset_left = -286
	_fight_telemetry_pill.offset_top = -68
	_fight_telemetry_pill.offset_right = 286
	_fight_telemetry_pill.offset_bottom = -16
	_fight_telemetry_pill.visible = false
	add_child(_fight_telemetry_pill)

	var ft_box := VBoxContainer.new()
	_fight_telemetry_pill.add_child(ft_box)
	_load_label = Label.new()
	_load_label.visible = false
	_load_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_load_label.add_theme_font_size_override("font_size", 17)
	ft_box.add_child(_load_label)
	var ft_row := HBoxContainer.new()
	ft_row.alignment = BoxContainer.ALIGNMENT_CENTER
	ft_row.add_theme_constant_override("separation", 10)
	ft_box.add_child(ft_row)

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
	_drag_slider.custom_minimum_size = Vector2(150, 44)
	_drag_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_drag_slider.tooltip_text = LocalizationManager.t("hud_tip_drag") if LocalizationManager != null else "Geser untuk menyetel Drag Reel [Q / Z]"
	_drag_slider.value_changed.connect(func(v: float):
		if _updating_drag_slider:
			return
		_drag_pct_lbl.text = LocalizationManager.t("hud_drag_pct_fmt", [int(round(v * 100.0))]) if LocalizationManager != null else ("Drag %d%%" % int(round(v * 100.0)))
		if fight_ctrl != null:
			fight_ctrl.set_drag(v)
	)
	drag_box.add_child(_drag_slider)

	# 5. Ergonomic Mobile Thumb-Zone Action Cluster (shifted comfortably inward & higher from phone bezels!)
	_btn_umpan = Widgets.CircularActionButton.new("umpan", "Umpan", Vector2(72, 72), false)
	_btn_umpan.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_btn_umpan.offset_left = -444
	_btn_umpan.offset_top = -132
	_btn_umpan.offset_right = -372
	_btn_umpan.offset_bottom = -60
	_btn_umpan.pressed.connect(func():
		if _bait_lock_timer > 0.0:
			return
		AudioManager.play_ui_tap()
		if _phase_mode == "idle":
			open_racik_umpan_requested.emit()
	)
	add_child(_btn_umpan)

	_btn_serok = Widgets.CircularActionButton.new("serok", "Serok", Vector2(72, 72), false)
	_btn_serok.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_btn_serok.offset_left = -362
	_btn_serok.offset_top = -132
	_btn_serok.offset_right = -290
	_btn_serok.offset_bottom = -60
	_btn_serok.pressed.connect(_on_serok_pressed)
	add_child(_btn_serok)

	_btn_reel = Widgets.CircularActionButton.new("reel", "Reel", Vector2(72, 72), false)
	_btn_reel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_btn_reel.offset_left = -280
	_btn_reel.offset_top = -132
	_btn_reel.offset_right = -208
	_btn_reel.offset_bottom = -60
	_btn_reel.pressed.connect(_on_reel_secondary_pressed)
	add_child(_btn_reel)

	_btn_cast = Widgets.CircularActionButton.new("cast", "CAST", Vector2(120, 120), true)
	_btn_cast.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_btn_cast.offset_left = -192
	_btn_cast.offset_top = -176
	_btn_cast.offset_right = -72
	_btn_cast.offset_bottom = -56
	_btn_cast.hold_started.connect(_on_primary_gold_down)
	_btn_cast.hold_released.connect(_on_primary_gold_up)
	_btn_cast.hold_canceled.connect(cancel_controls)
	add_child(_btn_cast)

	# 5b. High-Visibility TOP-CENTER Rule Violation Warning Banner (Never hidden at the bottom!)
	_rule_warning_banner = PanelContainer.new()
	_rule_warning_banner.z_index = 160
	var rwb := Widgets.make_glass_pill(Color(0.24, 0.05, 0.07, 0.96), 16, Color(1.0, 0.36, 0.24, 0.95), 2)
	rwb.content_margin_left = 16
	rwb.content_margin_right = 14
	rwb.content_margin_top = 10
	rwb.content_margin_bottom = 10
	_rule_warning_banner.add_theme_stylebox_override("panel", rwb)
	_rule_warning_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_rule_warning_banner.offset_left = -310
	_rule_warning_banner.offset_top = 74
	_rule_warning_banner.offset_right = 310
	_rule_warning_banner.offset_bottom = 140
	_rule_warning_banner.visible = false
	add_child(_rule_warning_banner)

	var rw_row := HBoxContainer.new()
	rw_row.add_theme_constant_override("separation", 12)
	_rule_warning_banner.add_child(rw_row)
	var rw_ic := Widgets.VectorIcon.new("warn", Vector2(28, 28))
	rw_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rw_row.add_child(rw_ic)
	var rw_col := VBoxContainer.new()
	rw_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rw_col.add_theme_constant_override("separation", 2)
	rw_row.add_child(rw_col)
	_rule_warning_hdr = Label.new()
	_rule_warning_hdr.add_theme_font_size_override("font_size", 12)
	_rule_warning_hdr.modulate = Color(1.0, 0.80, 0.32)
	_rule_warning_hdr.text = LocalizationManager.t("hud_rule_warn_hdr") if LocalizationManager != null else "⚠️ PERINGATAN PELANGGARAN ATURAN KOLAM"
	rw_col.add_child(_rule_warning_hdr)
	_rule_warning_msg = Label.new()
	_rule_warning_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rule_warning_msg.add_theme_font_size_override("font_size", 13)
	_rule_warning_msg.modulate = Color(1.0, 0.96, 0.96)
	rw_col.add_child(_rule_warning_msg)
	var rw_cls := Button.new()
	rw_cls.text = "✕"
	rw_cls.custom_minimum_size = Vector2(30, 30)
	rw_cls.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rw_cls.pressed.connect(func(): _rule_warning_banner.visible = false)
	rw_row.add_child(rw_cls)

	# 6. Official Galatama Judge Weigh-In & Hook-Location Validation Card
	_build_judge_weigh_card()
	# 7. Skill-Based Strike Timing Sweet-Spot Bar, Tug-of-War Fight Duel Meter & Premium Event Alert Card
	_build_strike_duel_and_alert_ui()


func _build_strike_duel_and_alert_ui() -> void:
	# A) Strike Timing Sweet-Spot Bar (appears during BITING so player must time Sentak in Green/Gold sweet spot!)
	_strike_timing_panel = PanelContainer.new()
	var st_sb := Widgets.make_glass_pill(Color(0.06, 0.09, 0.14, 0.94), 16, Color(1.0, 0.84, 0.24, 0.92), 2)
	st_sb.content_margin_left = 14
	st_sb.content_margin_right = 14
	st_sb.content_margin_top = 8
	st_sb.content_margin_bottom = 10
	_strike_timing_panel.add_theme_stylebox_override("panel", st_sb)
	_strike_timing_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_strike_timing_panel.offset_left = -215
	_strike_timing_panel.offset_top = -152
	_strike_timing_panel.offset_right = 215
	_strike_timing_panel.offset_bottom = -82
	_strike_timing_panel.visible = false
	add_child(_strike_timing_panel)

	var st_vb := VBoxContainer.new()
	st_vb.add_theme_constant_override("separation", 6)
	_strike_timing_panel.add_child(st_vb)

	_strike_prompt_lbl = Label.new()
	_strike_prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_strike_prompt_lbl.add_theme_font_size_override("font_size", 13)
	_strike_prompt_lbl.modulate = Color(1.0, 0.94, 0.56)
	_strike_prompt_lbl.text = LocalizationManager.t("strike_bar_prompt") if LocalizationManager != null else "⚡ SENTAK TEPAT DI ZONA HIJAU/EMAS!"
	st_vb.add_child(_strike_prompt_lbl)

	_strike_track = Control.new()
	_strike_track.custom_minimum_size = Vector2(396, 18)
	st_vb.add_child(_strike_track)

	var st_bg := ColorRect.new()
	st_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	st_bg.color = Color(0.14, 0.17, 0.22, 0.95)
	_strike_track.add_child(st_bg)

	# Sweet spot 0%..68% (Gold peak 15%..55%, Emerald edges, Red late danger 68%..100%)
	_strike_sweet_green = ColorRect.new()
	_strike_sweet_green.anchor_left = 0.0
	_strike_sweet_green.anchor_right = 0.68
	_strike_sweet_green.anchor_top = 0.0
	_strike_sweet_green.anchor_bottom = 1.0
	_strike_sweet_green.color = Color(0.16, 0.86, 0.46, 0.85)
	_strike_track.add_child(_strike_sweet_green)

	_strike_sweet_gold = ColorRect.new()
	_strike_sweet_gold.anchor_left = 0.14
	_strike_sweet_gold.anchor_right = 0.52
	_strike_sweet_gold.anchor_top = 0.0
	_strike_sweet_gold.anchor_bottom = 1.0
	_strike_sweet_gold.color = Color(1.0, 0.84, 0.22, 0.94)
	_strike_track.add_child(_strike_sweet_gold)

	_strike_late_red = ColorRect.new()
	_strike_late_red.anchor_left = 0.68
	_strike_late_red.anchor_right = 1.0
	_strike_late_red.anchor_top = 0.0
	_strike_late_red.anchor_bottom = 1.0
	_strike_late_red.color = Color(0.92, 0.22, 0.22, 0.88)
	_strike_track.add_child(_strike_late_red)

	_strike_cb_symbols = Label.new()
	_strike_cb_symbols.set_anchors_preset(Control.PRESET_FULL_RECT)
	_strike_cb_symbols.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_strike_cb_symbols.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_strike_cb_symbols.add_theme_font_size_override("font_size", 11)
	_strike_cb_symbols.modulate = Color(0.05, 0.08, 0.12)
	_strike_cb_symbols.text = "  ✓        ★ SWEET ★        ✓             ✖"
	_strike_cb_symbols.visible = false
	_strike_track.add_child(_strike_cb_symbols)
	if GraphicsSettingsManager != null:
		if not GraphicsSettingsManager.colorblind_changed.is_connected(_apply_colorblind_palette):
			GraphicsSettingsManager.colorblind_changed.connect(_apply_colorblind_palette)
		_apply_colorblind_palette(GraphicsSettingsManager.colorblind_mode)

	_strike_cursor = ColorRect.new()
	_strike_cursor.color = Color(1.0, 1.0, 1.0, 0.98)
	_strike_cursor.size = Vector2(8, 22)
	_strike_cursor.position = Vector2(0, -2)
	_strike_track.add_child(_strike_cursor)

	# B) Warm Tug-of-War Fight Duel Meter (above _fight_hint_pill during FISH_FIGHT!)
	_duel_tug_panel = PanelContainer.new()
	var dt_sb := Widgets.make_glass_pill(Color(0.05, 0.09, 0.14, 0.90), 14, Color(0.98, 0.72, 0.24, 0.62), 1)
	dt_sb.content_margin_left = 12
	dt_sb.content_margin_right = 12
	dt_sb.content_margin_top = 5
	dt_sb.content_margin_bottom = 7
	_duel_tug_panel.add_theme_stylebox_override("panel", dt_sb)
	_duel_tug_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_duel_tug_panel.offset_left = -250
	_duel_tug_panel.offset_top = -168
	_duel_tug_panel.offset_right = 250
	_duel_tug_panel.offset_bottom = -120
	_duel_tug_panel.visible = false
	add_child(_duel_tug_panel)

	var dt_vb := VBoxContainer.new()
	dt_vb.add_theme_constant_override("separation", 4)
	_duel_tug_panel.add_child(dt_vb)

	var dt_hdr := HBoxContainer.new()
	dt_vb.add_child(dt_hdr)

	_duel_fish_lbl = Label.new()
	_duel_fish_lbl.add_theme_font_size_override("font_size", 11)
	_duel_fish_lbl.modulate = Color(1.0, 0.56, 0.42)
	_duel_fish_lbl.text = LocalizationManager.t("duel_tug_fish") if LocalizationManager != null else "🐟 IKAN LARI"
	dt_hdr.add_child(_duel_fish_lbl)

	_duel_stam_lbl = Label.new()
	_duel_stam_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_duel_stam_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_duel_stam_lbl.add_theme_font_size_override("font_size", 11)
	_duel_stam_lbl.modulate = Color(1.0, 0.90, 0.48)
	_duel_stam_lbl.text = "Tenaga Ikan: 100%"
	dt_hdr.add_child(_duel_stam_lbl)

	_duel_you_lbl = Label.new()
	_duel_you_lbl.add_theme_font_size_override("font_size", 11)
	_duel_you_lbl.modulate = Color(0.42, 0.98, 0.72)
	_duel_you_lbl.text = LocalizationManager.t("duel_tug_you") if LocalizationManager != null else "KAMU TARIK 🎣"
	dt_hdr.add_child(_duel_you_lbl)

	_duel_track = Control.new()
	_duel_track.custom_minimum_size = Vector2(468, 12)
	dt_vb.add_child(_duel_track)

	var dt_bg := ColorRect.new()
	dt_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	dt_bg.color = Color(0.10, 0.14, 0.19, 0.95)
	_duel_track.add_child(dt_bg)

	_duel_fill_fish = ColorRect.new()
	_duel_fill_fish.anchor_left = 0.0
	_duel_fill_fish.anchor_right = 0.5
	_duel_fill_fish.anchor_top = 0.0
	_duel_fill_fish.anchor_bottom = 1.0
	_duel_fill_fish.color = Color(0.95, 0.34, 0.22, 0.90)
	_duel_track.add_child(_duel_fill_fish)

	_duel_fill_you = ColorRect.new()
	_duel_fill_you.anchor_left = 0.5
	_duel_fill_you.anchor_right = 1.0
	_duel_fill_you.anchor_top = 0.0
	_duel_fill_you.anchor_bottom = 1.0
	_duel_fill_you.color = Color(0.18, 0.88, 0.56, 0.90)
	_duel_track.add_child(_duel_fill_you)

	_duel_marker = ColorRect.new()
	_duel_marker.color = Color(1.0, 0.96, 0.70, 1.0)
	_duel_marker.size = Vector2(8, 16)
	_duel_marker.position = Vector2(230, -2)
	_duel_track.add_child(_duel_marker)

	# C) Premium Top-Center Informative Event Alert Card (30s Unsuitable Bait, Babon Hooked, Rod Snap, Line Snap, Late Strike, Mocel, Zonk!)
	_event_alert_card = PanelContainer.new()
	var ea_sb := Widgets.make_glass_pill(Color(0.05, 0.09, 0.14, 0.95), 16, Color(0.98, 0.78, 0.24, 0.90), 2)
	ea_sb.content_margin_left = 16
	ea_sb.content_margin_right = 14
	ea_sb.content_margin_top = 10
	ea_sb.content_margin_bottom = 10
	_event_alert_card.add_theme_stylebox_override("panel", ea_sb)
	_event_alert_card.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_event_alert_card.offset_left = -265
	_event_alert_card.offset_top = 112
	_event_alert_card.offset_right = 265
	_event_alert_card.offset_bottom = 204
	_event_alert_card.visible = false
	add_child(_event_alert_card)

	var ea_row := HBoxContainer.new()
	ea_row.add_theme_constant_override("separation", 10)
	_event_alert_card.add_child(ea_row)

	var ea_vb := VBoxContainer.new()
	ea_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ea_vb.add_theme_constant_override("separation", 4)
	ea_row.add_child(ea_vb)

	_event_alert_title = Label.new()
	_event_alert_title.add_theme_font_size_override("font_size", 14)
	_event_alert_title.modulate = Color(1.0, 0.90, 0.44)
	ea_vb.add_child(_event_alert_title)

	_event_alert_body = Label.new()
	_event_alert_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_event_alert_body.add_theme_font_size_override("font_size", 12)
	_event_alert_body.modulate = Color(0.92, 0.95, 0.98)
	ea_vb.add_child(_event_alert_body)

	var ea_right := VBoxContainer.new()
	ea_right.alignment = BoxContainer.ALIGNMENT_CENTER
	ea_right.add_theme_constant_override("separation", 6)
	ea_row.add_child(ea_right)

	var ea_close := Button.new()
	ea_close.flat = true
	ea_close.text = "✕"
	ea_close.add_theme_font_size_override("font_size", 13)
	ea_close.pressed.connect(func():
		_event_alert_card.visible = false
		_event_alert_timer = 0.0
	)
	ea_right.add_child(ea_close)

	_event_alert_btn = Button.new()
	_event_alert_btn.custom_minimum_size = Vector2(130, 32)
	_event_alert_btn.add_theme_font_size_override("font_size", 12)
	_event_alert_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.88, 0.62, 0.14, 0.96), 12, Color(1.0, 0.92, 0.48, 0.92), 1))
	_event_alert_btn.visible = false
	_event_alert_btn.pressed.connect(func():
		_event_alert_card.visible = false
		_event_alert_timer = 0.0
		if _event_alert_action.is_valid():
			_event_alert_action.call()
	)
	ea_right.add_child(_event_alert_btn)

	_event_alert_btn2 = Button.new()
	_event_alert_btn2.custom_minimum_size = Vector2(130, 32)
	_event_alert_btn2.add_theme_font_size_override("font_size", 12)
	_event_alert_btn2.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.10, 0.36, 0.24, 0.96), 12, Color(0.42, 0.98, 0.66, 0.92), 1))
	_event_alert_btn2.visible = false
	_event_alert_btn2.pressed.connect(func():
		_event_alert_card.visible = false
		_event_alert_timer = 0.0
		if _event_alert_action2.is_valid():
			_event_alert_action2.call()
	)
	ea_right.add_child(_event_alert_btn2)


func _show_event_alert(title: String, body: String, accent: Color, duration_sec: float = 6.2, action_text: String = "", action_cb: Callable = Callable(), action2_text: String = "", action2_cb: Callable = Callable()) -> void:
	if _event_alert_card == null:
		return
	var sb := Widgets.make_glass_pill(Color(0.05, 0.09, 0.14, 0.96), 16, accent, 2)
	sb.content_margin_left = 16
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	_event_alert_card.add_theme_stylebox_override("panel", sb)
	_event_alert_title.text = title
	_event_alert_title.modulate = accent.lightened(0.24)
	_event_alert_body.text = body
	_event_alert_action = action_cb
	_event_alert_action2 = action2_cb
	if not action_text.is_empty() and action_cb.is_valid():
		_event_alert_btn.text = action_text
		_event_alert_btn.visible = true
	else:
		_event_alert_btn.visible = false
	if _event_alert_btn2 != null:
		if not action2_text.is_empty() and action2_cb.is_valid():
			_event_alert_btn2.text = action2_text
			_event_alert_btn2.visible = true
		else:
			_event_alert_btn2.visible = false
	_event_alert_card.visible = true
	_coach_pill.hide()
	_wait_top_pill.hide()
	_place(_event_alert_card, -265, 190 if tutorial_active else 122, 530, 94)
	_event_alert_card.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_event_alert_card, "modulate:a", 1.0, 0.16)
	_event_alert_timer = duration_sec


func show_strike_timing_preview(progress_ratio: float = 0.34) -> void:
	if _strike_timing_panel == null or _strike_track == null or _strike_cursor == null:
		return
	_strike_timing_panel.visible = true
	var tw := maxf(360.0, _strike_track.size.x)
	_strike_cursor.position.x = clampf(progress_ratio, 0.0, 0.98) * (tw - _strike_cursor.size.x)


func show_demo_event_alert(kind: String) -> void:
	match kind:
		"bait_30s":
			_show_event_alert(
				LocalizationManager.t("alert_30s_title") if LocalizationManager != null else "⚠️ Umpan Tidak Cocok!",
				LocalizationManager.t("alert_30s_body") if LocalizationManager != null else "30 detik berlalu tanpa sambaran — racik ulang umpanmu!",
				Color(1.0, 0.72, 0.22, 0.95),
				8.0,
				LocalizationManager.t("alert_30s_btn") if LocalizationManager != null else "🥣 Racik Ulang Umpan",
				func(): open_racik_umpan_requested.emit()
			)
		"babon":
			_show_event_alert(
				LocalizationManager.t("alert_babon_title") if LocalizationManager != null else "🚨 TANGKAPAN SANGAT BESAR (BABON)!",
				LocalizationManager.t("alert_babon_body") if LocalizationManager != null else "Tarikan sangat berat! Jangan paksa gulung saat ikan lari — mainkan Drag & Tarik-Ulur!",
				Color(1.0, 0.80, 0.20, 0.96),
				8.0
			)
		"rod_snap":
			_show_event_alert(
				LocalizationManager.t("alert_rod_snap_title") if LocalizationManager != null else "💥 JORAN PATAH!",
				LocalizationManager.t("alert_rod_snap_body_fmt", [85, 6.5]) if LocalizationManager != null else "Beban tarikan melebihi kekuatan joran (Drag 85%, Kapasitas 6.5 kg).",
				Color(1.0, 0.28, 0.26, 0.96),
				8.0
			)


func _build_judge_weigh_card() -> void:
	var built: Dictionary = preload("res://scripts/ui/WeighInCardBuilder.gd").build(self, _on_save_trophy_photo_pressed, _dismiss_weigh_card, _on_double_catch_gold_pressed)
	_weigh_card = built["card"]
	_weigh_verdict_pill = built["verdict_pill"]
	_weigh_header_lbl = built["header_lbl"]
	_weigh_species_lbl = built["species_lbl"]
	_weight_value = built["weight_val"]
	_weigh_hook_lbl = built["hook_lbl"]
	_reward_row = built["reward_row"]
	_weigh_verdict_lbl = built["verdict_lbl"]
	_weigh_notes_lbl = built["notes_lbl"]
	_weigh_spin_hint_lbl = built["spin_hint_lbl"]
	_photo_btn = built["photo_btn"]
	_double_gold_btn = built["double_gold_btn"]
	_release_btn = built["release_btn"]
	_shutter_flash = built["shutter_flash"]


func _on_double_catch_gold_pressed() -> void:
	AudioManager.play_ui_tap()
	if _last_catch_gold <= 0 or _last_catch_id.is_empty() or _double_gold_btn == null or _double_gold_btn.disabled:
		return
	var cid := _last_catch_id
	_double_gold_claimed_catch_id = cid
	_double_gold_btn.disabled = true
	_double_gold_btn.text = LocalizationManager.t("ad_double_catch_watching") if LocalizationManager != null else "🎬 Memutar Iklan..."
	_weigh_timer = maxf(_weigh_timer, 12.0)
	InventoryController.watch_rewarded_ad("double_catch_gold", cid)


func _on_reward_incomplete(custom_data: String) -> void:
	if _last_catch_id.is_empty() or custom_data != "double_catch_gold:" + _last_catch_id:
		return
	_double_gold_claimed_catch_id = ""
	_double_gold_btn.disabled = false
	_double_gold_btn.text = LocalizationManager.t("ad_double_catch_btn_fmt", [clampi(_last_catch_gold, 40, 600)])


func _apply_hud_localization() -> void:
	if LocalizationManager == null:
		return
	if _btn_umpan != null:
		_btn_umpan.caption = LocalizationManager.t("hud_bait")
		_btn_umpan.queue_redraw()
	if _btn_serok != null:
		_btn_serok.caption = LocalizationManager.t("hud_net")
		_btn_serok.queue_redraw()
	if _btn_reel != null:
		_btn_reel.caption = LocalizationManager.t("hud_reel")
		_btn_reel.queue_redraw()
	if _btn_cast != null:
		_btn_cast.caption = LocalizationManager.t("hud_strike") if _phase_mode == "biting" else LocalizationManager.t("hud_cast")
		_btn_cast.queue_redraw()
	if _preset_zone_btns.size() >= 3:
		_preset_zone_btns[0].text = LocalizationManager.t("hud_short")
		_preset_zone_btns[1].text = LocalizationManager.t("hud_mid")
		_preset_zone_btns[2].text = LocalizationManager.t("hud_far")
	if _pump_rod_btn != null:
		_pump_rod_btn.text = LocalizationManager.t("hud_pump_rod")
		_pump_rod_btn.tooltip_text = LocalizationManager.t("hud_tip_pump")
	if _steer_left_btn != null:
		_steer_left_btn.text = LocalizationManager.t("hud_steer_left")
		_steer_left_btn.tooltip_text = LocalizationManager.t("hud_tip_steer_l")
	if _steer_right_btn != null:
		_steer_right_btn.text = LocalizationManager.t("hud_steer_right")
		_steer_right_btn.tooltip_text = LocalizationManager.t("hud_tip_steer_r")
	if _drag_slider != null:
		_drag_slider.tooltip_text = LocalizationManager.t("hud_tip_drag")
	if _rule_warning_hdr != null:
		_rule_warning_hdr.text = LocalizationManager.t("hud_rule_warn_hdr")
	if _wait_top_lbl != null and _phase_mode == "waiting":
		_wait_top_lbl.text = LocalizationManager.t("hud_waiting_top")
	if _wait_bottom_lbl != null and _phase_mode == "waiting":
		_wait_bottom_lbl.text = LocalizationManager.t("hud_waiting_bottom")
	if _release_btn != null:
		_release_btn.text = LocalizationManager.t("hud_release_btn")
	if _weigh_spin_hint_lbl != null:
		_weigh_spin_hint_lbl.text = LocalizationManager.t("weigh_spin_hint")
	if _photo_btn != null:
		_photo_btn.text = LocalizationManager.t("weigh_photo_btn")
	if _strike_prompt_lbl != null:
		_strike_prompt_lbl.text = LocalizationManager.t("strike_bar_prompt")
	if _duel_fish_lbl != null:
		_duel_fish_lbl.text = "◀ IKAN LARI"
	if _duel_you_lbl != null:
		_duel_you_lbl.text = "KAMU TARIK ▶"
	_refresh_chum_button()
	_refresh_rig_stoper_buttons()
	_refresh_rod_durability_badge()
	_apply_phase_ui()


func _refresh_chum_button() -> void:
	if _chum_btn == null:
		return
	var rules_d: Dictionary = RoomManager.active_pond_rules
	var allow_c: bool = bool(rules_d.get("allow_chumming_boman", true))
	var max_c: int = int(rules_d.get("max_chum_per_session", 3))
	if not allow_c or max_c <= 0:
		_chum_btn.disabled = true
		_chum_btn.text = LocalizationManager.t("hud_chum_off") if LocalizationManager != null else "No Bom"
		_chum_btn.modulate = Color(0.65, 0.65, 0.70, 0.75)
	else:
		var rem: int = maxi(0, max_c - _chum_used_local)
		_chum_btn.disabled = (rem <= 0)
		_chum_btn.text = LocalizationManager.t("hud_chum_btn", [rem]) if LocalizationManager != null else ("Bom (%d)" % rem)
		_chum_btn.modulate = Color.WHITE if rem > 0 else Color(0.68, 0.68, 0.72, 0.78)


func _on_chum_accepted(payload: Dictionary) -> void:
	var pid := String(payload.get("player_id", ""))
	if pid == AuthenticationManager.player_id or pid == "offline_local":
		_chum_used_local = int(payload.get("chum_used", _chum_used_local + 1))
		_refresh_chum_button()
		var dist_m: float = float(payload.get("distance_m", 10.0))
		if _wait_bottom_pill != null and _wait_bottom_lbl != null:
			_wait_bottom_pill.visible = true
			_wait_bottom_lbl.text = LocalizationManager.t("hud_chum_tossed", [dist_m]) if LocalizationManager != null else ("Bom umpan mendarat (%.1f m)! Aroma & ikan mendekat!" % dist_m)


func _apply_colorblind_palette(enabled: bool) -> void:
	if _strike_sweet_green != null:
		_strike_sweet_green.color = Color(0.22, 0.58, 0.88, 0.92) if enabled else Color(0.16, 0.86, 0.46, 0.85)
	if _strike_sweet_gold != null:
		_strike_sweet_gold.color = Color(0.98, 0.90, 0.26, 0.98) if enabled else Color(1.0, 0.84, 0.22, 0.94)
	if _strike_late_red != null:
		_strike_late_red.color = Color(0.84, 0.37, 0.0, 0.95) if enabled else Color(0.92, 0.22, 0.22, 0.88)
	if _strike_cb_symbols != null:
		_strike_cb_symbols.visible = enabled


func _on_save_trophy_photo_pressed() -> void:
	if _photo_in_progress or _photo_btn.disabled or not _weigh_card.visible or _last_weigh_meta.is_empty():
		return
	_photo_in_progress = true
	_photo_btn.disabled = true
	_weigh_timer = maxf(_weigh_timer, 7.5)
	var meta := _last_weigh_meta
	meta["saved_at"] = Time.get_datetime_string_from_system()
	var yaw := 0.0
	if RoomManager._arena_node != null and RoomManager._arena_node.get("fish_visuals") != null:
		yaw = RoomManager._arena_node.fish_visuals.get_inspected_fish_yaw()
	var studio := TrophyPhoto.new()
	add_child(studio)
	var image := await studio.capture(meta, yaw)
	studio.queue_free()
	_photo_in_progress = false
	var path := Album.save(image, meta)
	# A different catch may already own the card when rendering finishes.
	if not is_same(meta, _last_weigh_meta) or not _weigh_card.visible:
		return
	if path.is_empty():
		_photo_btn.disabled = false
		_weigh_notes_lbl.text = LocalizationManager.t("album_save_failed")
		return
	_last_photo_path = path
	_photo_btn.text = LocalizationManager.t("weigh_photo_saved")
	_weigh_notes_lbl.text = LocalizationManager.t("album_saved_toast")
	AudioManager.play_camera_shutter()
	_shutter_flash.visible = true
	_shutter_flash.color = Color(1.0, 1.0, 1.0, 0.76)
	var tw := create_tween()
	tw.tween_property(_shutter_flash, "color:a", 0.0, 0.24)
	tw.tween_callback(_shutter_flash.hide)


func _input(event: InputEvent) -> void:
	if _weigh_card == null or not _weigh_card.visible:
		return
	var drag_dx := 0.0
	if event is InputEventMouseMotion and (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT:
		var mm := event as InputEventMouseMotion
		if not _weigh_card.get_global_rect().has_point(mm.position):
			drag_dx = mm.relative.x
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if not _weigh_card.get_global_rect().has_point(sd.position):
			drag_dx = sd.relative.x
	if absf(drag_dx) > 0.01 and RoomManager._arena_node != null and RoomManager._arena_node.get("fish_visuals") != null:
		RoomManager._arena_node.fish_visuals.rotate_inspected_fish_yaw(drag_dx * 0.012)
		_weigh_timer = maxf(_weigh_timer, 8.0)
		if _photo_btn.disabled and not _photo_in_progress:
			_photo_btn.disabled = false
			_photo_btn.text = LocalizationManager.t("weigh_photo_btn")


func _dismiss_weigh_card() -> void:
	var was_visible := _weigh_card != null and _weigh_card.visible
	_weigh_card.visible = false
	_apply_phase_ui()
	_weigh_timer = 0.0
	if RoomManager._arena_node != null and RoomManager._arena_node.get("fish_visuals") != null:
		RoomManager._arena_node.fish_visuals.hide_landed_fish_inspection()
	if was_visible:
		weigh_closed.emit()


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


func _lock_bait_after_failure(duration_sec: float = FAILURE_BAIT_LOCK_SEC) -> void:
	_bait_lock_timer = maxf(_bait_lock_timer, duration_sec)
	_bait_lock_last_sec = ceili(_bait_lock_timer)
	_holding_reel = false
	_pumping_rod = false
	_charging_cast = false


func is_bait_locked() -> bool:
	return _bait_lock_timer > 0.0


func _on_primary_gold_down() -> void:
	if _phase_mode == "idle":
		if fishing_ctrl != null and not fishing_ctrl.hook_baited:
			if _bait_lock_timer > 0.0:
				return
			open_racik_umpan_requested.emit()
			return
		_start_cast_charge()
	elif _phase_mode == "waiting" and fishing_ctrl != null:
		# Early jerk during waiting tests premature strike discipline!
		fishing_ctrl.request_hook()
	elif _phase_mode == "biting" and fishing_ctrl != null:
		_evaluate_and_fire_strike()
	elif _phase_mode == "fighting":
		if fight_ctrl != null and fight_ctrl.can_land and fishing_ctrl != null:
			fishing_ctrl.request_landing()
		else:
			_holding_reel = true


func _on_primary_gold_up() -> void:
	if _charging_cast:
		_release_cast_charge()
	_holding_reel = false


func cancel_controls() -> void:
	stick = Vector2.ZERO
	_pumping_rod = false
	_steering_dir = 0.0
	_holding_reel = false
	if _charging_cast:
		_charging_cast = false
		_arc_gauge.visible = force_show_power_arc
		if RoomManager._local_player != null:
			RoomManager._local_player.cancel_cast_windup()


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


func _evaluate_and_fire_strike() -> void:
	if fishing_ctrl == null:
		return
	fishing_ctrl.request_hook()


func _toggle_line_clip() -> void:
	AudioManager.play_ui_tap()
	_line_clip_enabled = not _line_clip_enabled
	if _line_clip_enabled:
		_line_clip_power = clampf(_cast_power, 0.18, 1.0)
		_line_clip_angle = _aim_Angle_rad
		if fishing_ctrl != null:
			var est: Dictionary = fishing_ctrl.estimate_cast_landing(_line_clip_power, _line_clip_angle, 42.0)
			_line_clip_dist_m = float(est.get("distance_m", 13.0))
	if RoomManager._local_player != null and RoomManager._local_player.get("_fishing_rig") != null:
		RoomManager._local_player._fishing_rig.set_line_clip_active(_line_clip_enabled)
	_refresh_line_clip_button()
	_update_live_cast_preview(true)


func _refresh_line_clip_button() -> void:
	if _line_clip_btn == null:
		return
	if _line_clip_enabled:
		_line_clip_btn.text = LocalizationManager.t("hud_nitik_on_fmt", [_line_clip_dist_m]) if LocalizationManager != null else ("📌 Nitik: %.1f m" % _line_clip_dist_m)
		_line_clip_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.24, 0.18, 0.04, 0.95), 14, Color(1.0, 0.84, 0.24, 0.94), 2))
	else:
		_line_clip_btn.text = LocalizationManager.t("hud_nitik_off") if LocalizationManager != null else "📌 Nitik: OFF"
		_line_clip_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.08, 0.14, 0.19, 0.90), 14, Color(0.55, 0.78, 0.90, 0.40), 1))


func _on_twitch_pressed() -> void:
	if _phase_mode != "waiting" or fishing_ctrl == null or _twitch_cooldown > 0.0:
		return
	if fishing_ctrl.perform_twitch():
		_twitch_cooldown = 2.8
		if _wait_top_lbl != null:
			_wait_top_lbl.text = LocalizationManager.t("hud_twitch_sent") if LocalizationManager != null else "〰 Umpan digoda pelan — menarik perhatian ikan..."


func _on_quick_recraft_pressed() -> void:
	if fishing_ctrl == null or _phase_mode != "idle":
		return
	AudioManager.play_bait_mix()
	if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
		fishing_ctrl.request_attach_bait("bait_oplosan_offline", String(InventoryController.last_crafted_recipe.get("bait_size", "medium")))
		_apply_phase_ui()
		return
	if InventoryController != null and InventoryController.quick_recraft_last_bait():
		get_tree().create_timer(0.35).timeout.connect(func():
			if fishing_ctrl != null and _phase_mode == "idle":
				fishing_ctrl.request_attach_bait(String(InventoryController.equipped_loadout.get("bait_id", "bait_pelet_standar")), String(InventoryController.last_crafted_recipe.get("bait_size", "medium")))
		)
	else:
		open_racik_umpan_requested.emit()


func _start_cast_charge() -> void:
	if _phase_mode != "idle":
		return
	_charging_cast = true
	if _line_clip_enabled:
		_aim_Angle_rad = _line_clip_angle
	_cast_power = 0.22
	_charge_dir = 1.0
	_arc_gauge.title_text = LocalizationManager.t("hud_power_title") if LocalizationManager != null else "Power"
	_arc_gauge.secondary_ratio = _line_clip_power if _line_clip_enabled else -1.0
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
	if _line_clip_enabled:
		_cast_power = clampf(_line_clip_power + randf_range(-0.015, 0.015), 0.15, 1.0)
		_aim_Angle_rad = _line_clip_angle
		HapticManager.play_nibble()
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
	if not visible or RoomManager._local_player == null or RoomManager._local_player.controls_blocked or (get_viewport().gui_get_focus_owner() is LineEdit):
		return
	if event is InputEventKey:
		if event.keycode == KEY_SPACE:
			if event.pressed and not event.echo:
				if _phase_mode == "idle" and fishing_ctrl != null and not fishing_ctrl.hook_baited:
					if _bait_lock_timer > 0.0:
						return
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
			elif event.keycode == KEY_B and _phase_mode == "idle" and _bait_lock_timer <= 0.0:
				open_racik_umpan_requested.emit()
	elif event is InputEventJoypadButton:
		match event.button_index:
			JOY_BUTTON_A:
				if event.pressed:
					if _weigh_card != null and _weigh_card.visible:
						_dismiss_weigh_card()
					elif _phase_mode == "idle" and fishing_ctrl != null and not fishing_ctrl.hook_baited:
						if _bait_lock_timer > 0.0:
							return
						fishing_ctrl.request_attach_bait()
					else:
						_on_primary_gold_down()
				else:
					_on_primary_gold_up()
			JOY_BUTTON_Y:
				_pumping_rod = event.pressed
				if event.pressed and AudioManager.has_method("play_rod_pump"):
					AudioManager.play_rod_pump()
			JOY_BUTTON_X:
				if event.pressed and _phase_mode == "fighting" and fight_ctrl != null and fight_ctrl.can_land and fishing_ctrl != null:
					fishing_ctrl.request_landing()
			JOY_BUTTON_B:
				if event.pressed:
					if _weigh_card != null and _weigh_card.visible:
						_dismiss_weigh_card()
					elif _phase_mode == "waiting" and fishing_ctrl != null:
						fishing_ctrl.request_cancel_cast()
					elif _charging_cast:
						cancel_controls()
			JOY_BUTTON_LEFT_SHOULDER:
				if event.pressed and _phase_mode == "fighting" and fight_ctrl != null:
					fight_ctrl.adjust_drag(-0.08)
			JOY_BUTTON_RIGHT_SHOULDER:
				if event.pressed and _phase_mode == "fighting" and fight_ctrl != null:
					fight_ctrl.adjust_drag(0.08)
			JOY_BUTTON_BACK:
				if event.pressed and _phase_mode == "idle" and _bait_lock_timer <= 0.0:
					open_racik_umpan_requested.emit()
	elif event is InputEventJoypadMotion:
		var jm := event as InputEventJoypadMotion
		if jm.axis == JOY_AXIS_TRIGGER_RIGHT:
			var pressed_r2: bool = jm.axis_value > 0.45
			if pressed_r2 and not _gp_r2_down:
				_gp_r2_down = true
				_on_primary_gold_down()
			elif not pressed_r2 and _gp_r2_down:
				_gp_r2_down = false
				_on_primary_gold_up()
		elif jm.axis == JOY_AXIS_TRIGGER_LEFT:
			_pumping_rod = jm.axis_value > 0.45


func _process(delta: float) -> void:
	if _weigh_timer > 0.0:
		_weigh_timer -= delta
		if _weigh_timer <= 0.0:
			_dismiss_weigh_card()
		elif RoomManager._arena_node != null and RoomManager._arena_node.get("fish_visuals") != null:
			RoomManager._arena_node.fish_visuals.keep_inspection_visible(_weigh_timer)

	if _event_alert_timer > 0.0:
		_event_alert_timer -= delta
		if _event_alert_timer <= 0.0 and _event_alert_card != null:
			_event_alert_card.visible = false
			_apply_phase_ui()

	if _bait_lock_timer > 0.0:
		_bait_lock_timer = maxf(0.0, _bait_lock_timer - delta)
		var rem_sec := ceili(_bait_lock_timer)
		if rem_sec != _bait_lock_last_sec:
			_bait_lock_last_sec = rem_sec
			_apply_phase_ui()

	if _rule_warning_timer > 0.0:
		_rule_warning_timer -= delta
		if _rule_warning_timer <= 0.0 and _rule_warning_banner != null:
			_rule_warning_banner.visible = false

	if _phase_mode == "waiting":
		_wait_elapsed_sec += delta
		if _twitch_cooldown > 0.0:
			_twitch_cooldown = maxf(0.0, _twitch_cooldown - delta)
			if _twitch_btn != null:
				_twitch_btn.disabled = _twitch_cooldown > 0.0
				_twitch_btn.text = ("〰 %.1fs" % _twitch_cooldown) if _twitch_cooldown > 0.0 else (LocalizationManager.t("hud_twitch_btn") if LocalizationManager != null else "〰 Goda Umpan")
		if _wait_elapsed_sec >= 30.0 and not _wait_30s_alert_shown:
			_wait_30s_alert_shown = true
			_trigger_30s_unsuitable_bait_alert()
	elif _phase_mode == "biting":
		_bite_elapsed_sec += delta
		if _strike_timing_panel != null and _strike_timing_panel.visible and _strike_track != null and _strike_cursor != null:
			var frac: float = clampf(_bite_elapsed_sec / maxf(0.4, _bite_window_sec), 0.0, 1.0)
			var tw: float = maxf(360.0, _strike_track.size.x)
			_strike_cursor.position.x = frac * (tw - _strike_cursor.size.x)
			_strike_cursor.color = Color(1.0, 0.32, 0.28) if frac > 0.68 else Color(1.0, 0.98, 0.80)

	if not visible:
		if _distance_capsule != null:
			_distance_capsule.visible = false
		return

	_update_projected_distance_capsule()
	var player := RoomManager._local_player
	if player == null:
		return
	var motion := MotionFishingController
	var use_motion: bool = motion.enabled and not auto_fish_demo and not player.controls_blocked and _phase_mode in ["waiting", "biting", "fighting"]
	if use_motion:
		motion.sample(Input.get_accelerometer(), Input.get_gyroscope(), delta, _phase_mode == "biting")
	var lift := motion.lift if use_motion and motion.calibrated else 0.0
	player._humanoid.motion_lift = lift
	player._humanoid.motion_steer = 0.0
	player.reeling = false
	if player.controls_blocked:
		if _phase_mode == "fighting":
			fight_ctrl.set_local_fight_controls(0.0, 40.0)
		return

	if fishing_ctrl != null:
		var badge := 1.0 if fishing_ctrl.hook_baited else (snappedf(fishing_ctrl.current_bait_condition, 0.01) if _phase_mode == "waiting" else -1.0)
		if _btn_umpan.badge_ratio != badge:
			_btn_umpan.badge_ratio = badge
			if _phase_mode == "waiting":
				_btn_umpan.caption = "%d%%" % roundi(badge * 100)
			_btn_umpan.queue_redraw()

	if _phase_mode == "idle" and not (get_viewport().gui_get_focus_owner() is LineEdit):
		var gp_x := Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
		if absf(gp_x) < 0.16:
			gp_x = (-1.0 if Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_LEFT) else (1.0 if Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_RIGHT) else 0.0))
		var aim_axis := stick.x if absf(stick.x) > 0.06 else (gp_x if absf(gp_x) > 0.06 else Input.get_axis("move_left", "move_right"))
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
		var focus_line := get_viewport().gui_get_focus_owner() is LineEdit
		var key_pump: bool = not focus_line and Input.is_action_pressed("move_forward")
		var key_steer: float = 0.0 if focus_line else Input.get_axis("move_left", "move_right")
		var gp_steer: float = Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
		if absf(gp_steer) < 0.16:
			gp_steer = (-1.0 if Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_LEFT) else (1.0 if Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_RIGHT) else 0.0))
		var screen_steer := _steering_dir if absf(_steering_dir) > 0.1 else (stick.x if absf(stick.x) > 0.08 else (gp_steer if absf(gp_steer) > 0.08 else key_steer))
		var steer_val: float = screen_steer * player.steer_sign()
		var pump_active: bool = _pumping_rod or key_pump or stick.y < -0.62
		var reel_val: float = 0.86 if _holding_reel else 0.0
		var angle_val: float = 68.0 if pump_active else (53.0 if _holding_reel else 40.0)
		if not pump_active and use_motion and motion.calibrated:
			angle_val = clampf(angle_val + lift * (20.0 if _holding_reel else 29.0), 22.0, 75.0)
			if lift < -0.22 and fight_ctrl.current_tension < 0.76 and fight_ctrl.current_phase != "fish_run" and not fight_ctrl.can_land:
				reel_val = maxf(reel_val, 0.62)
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
			if absf(fight_ctrl.current_fish_pull_dir) > 0.25:
				steer_val = -signf(fight_ctrl.current_fish_pull_dir) * 0.85
			if fight_ctrl.can_land and fishing_ctrl != null:
				fishing_ctrl.request_landing()
		player._humanoid.motion_steer = steer_val
		player.reeling = reel_val > 0.35
		fight_ctrl.set_local_fight_controls(reel_val, angle_val, steer_val)
		if _steer_left_btn != null and _steer_right_btn != null:
			var pull_a: float = fight_ctrl.current_fish_pull_dir * player.steer_sign()
			_steer_left_btn.modulate = Color(0.45, 1.0, 0.72) if pull_a > 0.30 else Color.WHITE
			_steer_right_btn.modulate = Color(0.45, 1.0, 0.72) if pull_a < -0.30 else Color.WHITE
		if _spool_dir_widget != null:
			_spool_dir_widget.reel_in_rate = reel_val
			_spool_dir_widget.line_out_speed = fight_ctrl.current_line_out_speed
		AudioManager.update_fight_audio(true, fight_ctrl.current_tension, reel_val > 0.35 or fight_ctrl.current_line_out_speed > 0.20)
	else:
		_pumping_rod = false
		_steering_dir = 0.0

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
	_arc_gauge.title_text = LocalizationManager.t("hud_power_title") if LocalizationManager != null else "Power"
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
	var water_2d := cam.unproject_position(rig.badge_world_anchor) - global_position
	var vp_sz := size
	if not Rect2(Vector2.ZERO, vp_sz).has_point(water_2d):
		_distance_capsule.visible = false
		return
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
	if LocalizationManager != null:
		_rig_btn.text = LocalizationManager.t("hud_rig_glosor" if rt == "glosor" else "hud_rig_float")
		if rt == "glosor":
			_depth_btn.text = LocalizationManager.t("hud_depth_bottom")
			_depth_btn.disabled = true
		else:
			var dkey := "hud_depth_shallow" if ds == "shallow" else ("hud_depth_bottom" if ds == "bottom" else "hud_depth_mid")
			_depth_btn.text = LocalizationManager.t(dkey)
			_depth_btn.disabled = false
	else:
		_rig_btn.text = "Teknik: %s" % fishing_ctrl.format_rig_indonesia(rt)
		if rt == "glosor":
			_depth_btn.text = "Timah: Dasar Kolam"
			_depth_btn.disabled = true
		else:
			_depth_btn.text = "Stoper: %s" % fishing_ctrl.format_depth_indonesia(ds)
			_depth_btn.disabled = false


	if _tactics_toggle_btn != null:
		var arrow := "▾" if _tactics_open else "▴"
		var short_rig := "Glosor" if rt == "glosor" else "Pelampung"
		var short_dep := "Dasar" if (rt == "glosor" or ds == "bottom") else ("Dangkal" if ds == "shallow" else "Tengah")
		if LocalizationManager != null:
			var r_full := LocalizationManager.t("hud_rig_glosor" if rt == "glosor" else "hud_rig_float")
			var r_parts := r_full.split(":")
			short_rig = r_parts[r_parts.size() - 1].strip_edges()
			var d_key := "hud_depth_bottom" if (rt == "glosor" or ds == "bottom") else ("hud_depth_shallow" if ds == "shallow" else "hud_depth_mid")
			var d_full := LocalizationManager.t(d_key)
			var d_parts := d_full.split(":")
			short_dep = d_parts[d_parts.size() - 1].strip_edges()
		_tactics_toggle_btn.text = "⚙ %s · %s  %s" % [short_rig, short_dep, arrow]


func _apply_phase_ui() -> void:
	var weighing := _weigh_card.visible
	var is_idle := _phase_mode == "idle" and not weighing
	var is_wait := (_phase_mode == "waiting")
	var is_bite := (_phase_mode == "biting")
	var is_fight := (_phase_mode == "fighting")
	var net_ready: bool = is_fight and fight_ctrl != null and fight_ctrl.can_land
	_last_net_ready = net_ready

	if _tactics_toggle_btn != null:
		_tactics_toggle_btn.visible = is_idle
	if _tactics_drawer != null:
		_tactics_drawer.visible = is_idle and _tactics_open
	_stance_button.visible = is_idle
	var standing_now: bool = (RoomManager._local_player != null and RoomManager._local_player.is_standing_cast())
	_stance_button.text = (LocalizationManager.t("hud_sit_again") if standing_now else LocalizationManager.t("hud_stand_peg")) if LocalizationManager != null else ("Duduk lagi" if standing_now else "Berdiri di lapak")
	_preset_pills_box.visible = is_idle
	if _rig_stoper_box != null:
		_rig_stoper_box.visible = is_idle
		_refresh_rig_stoper_buttons()
	_pump_rod_btn.visible = is_fight
	if _steer_left_btn != null:
		_steer_left_btn.visible = is_fight
	if _steer_right_btn != null:
		_steer_right_btn.visible = is_fight
	_fight_hint_pill.visible = is_fight
	if _duel_tug_panel != null:
		_duel_tug_panel.visible = is_fight
	if _strike_timing_panel != null:
		_strike_timing_panel.visible = is_bite
	_btn_umpan.visible = is_idle or is_wait
	_btn_serok.visible = is_fight
	_btn_cast.visible = not weighing
	_btn_reel.visible = not weighing
	_place(_btn_reel, -304, -98 if is_fight else -119, 86, 84)
	var bait_locked := is_idle and _bait_lock_timer > 0.0
	var lock_sec_txt := "%ds" % maxi(1, ceili(_bait_lock_timer))
	_btn_umpan.modulate.a = 0.36 if bait_locked else 1.0
	_btn_umpan.mouse_filter = Control.MOUSE_FILTER_IGNORE if (is_wait or bait_locked) else Control.MOUSE_FILTER_STOP
	_btn_umpan.caption = ("%d%%" % roundi(fishing_ctrl.current_bait_condition * 100)) if is_wait else (lock_sec_txt if bait_locked else LocalizationManager.t("hud_bait_upper"))
	_btn_serok.modulate.a = 1.0 if net_ready else 0.46
	_btn_reel.modulate.a = 1.0 if (is_wait or is_fight) else 0.54
	var lbl_pull := LocalizationManager.t("hud_reel_pull") if LocalizationManager != null else "Tarik"
	var lbl_drag := LocalizationManager.t("hud_drag_plus") if LocalizationManager != null else "Drag+"
	var lbl_reel := LocalizationManager.t("hud_reel") if LocalizationManager != null else "Reel"
	_btn_reel.caption = lbl_pull if is_wait else (lbl_drag if is_fight else lbl_reel)
	_btn_reel.queue_redraw()
	_wait_top_pill.visible = (is_wait or is_bite or force_show_power_arc) and not _event_alert_card.visible
	_wait_top_pill.offset_top = 192 if tutorial_active else 120
	_wait_top_pill.offset_bottom = _wait_top_pill.offset_top + 54
	_wait_bottom_pill.visible = is_wait or is_bite or force_show_power_arc
	if _twitch_btn != null:
		_twitch_btn.visible = is_wait and not tutorial_active
	_fight_telemetry_pill.visible = is_fight
	_arc_gauge.visible = _charging_cast or is_fight or force_show_power_arc

	var baited: bool = (fishing_ctrl != null and fishing_ctrl.hook_baited)
	if _quick_recraft_btn != null:
		_quick_recraft_btn.visible = is_idle and not baited and not _tactics_open and not tutorial_active and InventoryController != null and InventoryController.has_last_crafted_recipe()
	if _fight_feedback != null and not is_fight:
		_fight_feedback.update_fight_cues(false, 0.0, false, false, "catfish", "none")
	if _coach_pill != null:
		var cli_auto := "--autostart-online" in OS.get_cmdline_user_args()
		var show_coach := is_idle and not tutorial_active and not _event_alert_card.visible and visible and not _onboarding_dismissed and not auto_fish_demo and not force_show_power_arc and not cli_auto
		_coach_pill.visible = show_coach
		if show_coach and _coach_lbl != null:
			if is_fight:
				_coach_lbl.text = LocalizationManager.t("coach_4") if LocalizationManager != null else "Panduan 4/4: Geser Slider Drag, lepas gulungan saat ikan lari, tahan [▲ ANGKAT JORAN] & [SEROK!]."
			elif is_wait or is_bite:
				_coach_lbl.text = LocalizationManager.t("coach_3") if LocalizationManager != null else "Panduan 3/4: Jangan sentak saat Gesrek senar! Ketuk [SENTAK!] saat pelampung tenggelam / lonceng bunyi."
			elif baited:
				_coach_lbl.text = LocalizationManager.t("coach_2") if LocalizationManager != null else "Panduan 2/4: Pilih Teknik Pelampung/Glosor & Stoper, arahkan joystick, lalu tahan [LEMPAR]."
			else:
				_coach_lbl.text = LocalizationManager.t("coach_1") if LocalizationManager != null else "Panduan 1/4: Ketuk tombol [Umpan] di kanan bawah untuk meracik oplosan & memasang kail."
	_btn_umpan.highlight_active = is_idle and not baited and not bait_locked
	_btn_serok.highlight_active = net_ready

	_btn_cast.modulate.a = 1.0
	_btn_cast.mouse_filter = Control.MOUSE_FILTER_STOP
	if is_bite:
		_btn_cast.caption = LocalizationManager.t("hud_strike") if LocalizationManager != null else "SENTAK!"
		_btn_cast.highlight_active = true
	elif is_fight:
		var net_now_txt := LocalizationManager.t("hud_net_now") if LocalizationManager != null else "SEROK!"
		var reel_now_txt := LocalizationManager.t("hud_reel_hold") if LocalizationManager != null else "GULUNG"
		_btn_cast.caption = net_now_txt if (fight_ctrl != null and fight_ctrl.can_land) else reel_now_txt
		_btn_cast.highlight_active = (fight_ctrl != null and fight_ctrl.can_land)
	elif is_wait:
		_btn_cast.caption = LocalizationManager.t("hud_wait_strike") if LocalizationManager != null else "SENTAK"
		_btn_cast.highlight_active = false
	else:
		var cast_txt := LocalizationManager.t("hud_cast_upper") if LocalizationManager != null else "LEMPAR"
		var bait_txt := LocalizationManager.t("hud_bait_upper") if LocalizationManager != null else "UMPAN"
		if not baited and bait_locked:
			_btn_cast.caption = lock_sec_txt
			_btn_cast.modulate.a = 0.38
			_btn_cast.mouse_filter = Control.MOUSE_FILTER_IGNORE
		else:
			_btn_cast.caption = cast_txt if baited else bait_txt
		_btn_cast.highlight_active = false

	_btn_umpan.queue_redraw()
	_btn_serok.queue_redraw()
	_btn_cast.queue_redraw()


func _on_bait_attached(_payload: Dictionary) -> void:
	_bait_lock_timer = 0.0
	_bait_lock_last_sec = 0
	if RoomManager._local_player != null:
		RoomManager._local_player.show_bait_change()
	_apply_phase_ui()
	_update_live_cast_preview(true)


func _on_cast_accepted(pid: String, _bpos: Vector3, _enc_id: String, dist_m: float, z_id: String) -> void:
	if pid != AuthenticationManager.player_id and pid != "offline_local":
		return
	_bait_lock_timer = 0.0
	_bait_lock_last_sec = 0
	_phase_mode = "waiting"
	_event_alert_card.hide()
	_wait_elapsed_sec = 0.0
	_wait_30s_alert_shown = false
	_wait_top_lbl.text = LocalizationManager.t("hud_waiting_top") if LocalizationManager != null else "Menunggu ikan makan..."
	var is_glosor := fishing_ctrl != null and String(fishing_ctrl.current_rig_type) == "glosor"
	var rig_cue := (LocalizationManager.t("hud_wait_glosor") if is_glosor else LocalizationManager.t("hud_wait_float")) if LocalizationManager != null else ("Perhatikan ujung joran & lonceng Glosor!" if is_glosor else "Perhatikan gerakan pelampung!")
	_wait_bottom_lbl.text = "%s (%.1f m)" % [rig_cue, dist_m]
	_apply_phase_ui()


func _trigger_30s_unsuitable_bait_alert() -> void:
	AudioManager.play_rule_violation()
	var title := LocalizationManager.t("alert_30s_title") if LocalizationManager != null else "⚠️ Wah, Sepertinya Umpanmu Tidak Cocok!"
	var body := LocalizationManager.t("alert_30s_body") if LocalizationManager != null else "Sudah 30 detik tidak dimakan ikan! Coba racik ulang umpan yang lebih sesuai dengan selera kolam ini."
	var btn_txt := LocalizationManager.t("alert_30s_btn") if LocalizationManager != null else "🥣 Racik Ulang Umpan"
	_show_event_alert(title, body, Color(1.0, 0.72, 0.22, 0.96), 8.5, btn_txt, func():
		if fishing_ctrl != null and _phase_mode == "waiting":
			fishing_ctrl.request_cancel_cast()
		open_racik_umpan_requested.emit()
	)


func _on_cast_tactical_feedback(payload: Dictionary) -> void:
	var matched := bool(payload.get("hotspot_matched", false))
	var streak := int(payload.get("spot_accuracy_streak", 0))
	if matched and streak >= 2:
		_wait_top_lbl.text = LocalizationManager.t("hud_nitik_both", [streak]) if LocalizationManager != null else ("Lemparan Nitik x%d tepat di Blukutuk Ikan!" % streak)
	elif matched:
		_wait_top_lbl.text = LocalizationManager.t("hud_nitik_spot") if LocalizationManager != null else "Tepat di titik Blukutuk aktif! Menunggu sambar..."
	elif streak >= 2:
		_wait_top_lbl.text = LocalizationManager.t("hud_nitik_streak", [streak]) if LocalizationManager != null else ("Titik Nitik x%d aktif (aroma umpan terkumpul)..." % streak)


func _on_feeding_cue(cue: String, _ai_st: String, bait_cond: float) -> void:
	var cond_pct := int(round(bait_cond * 100.0))
	match cue:
		"water_ripple":
			_wait_top_lbl.text = LocalizationManager.t("hud_cue_ripple_t") if LocalizationManager != null else "Blukutuk ikan mendekati titik umpan..."
			_wait_bottom_lbl.text = LocalizationManager.t("hud_cue_ripple_b", [cond_pct]) if LocalizationManager != null else ("Riak halus di sekitar pelampung! (Umpan %d%%)" % cond_pct)
		"false_line_rub":
			_wait_top_lbl.text = LocalizationManager.t("hud_cue_rub_t") if LocalizationManager != null else "Kumis / ekor ikan menyenggol senar (Gesrek)!"
			_wait_bottom_lbl.text = LocalizationManager.t("hud_cue_rub_b") if LocalizationManager != null else "AWAS GESREK SENAR — Jangan sentak dulu agar tidak foul-hook!"
		"line_movement":
			_wait_top_lbl.text = LocalizationManager.t("hud_cue_line_t") if LocalizationManager != null else "Ikan mengendus aroma umpan..."
			_wait_bottom_lbl.text = LocalizationManager.t("hud_cue_line_b") if LocalizationManager != null else "Senar bergerak perlahan — tunggu pelampung tenggelam mantap!"
		"subtle_nibble":
			_wait_top_lbl.text = LocalizationManager.t("hud_cue_nibble_t") if LocalizationManager != null else "Ikan mencicipi umpan..."
			_wait_bottom_lbl.text = LocalizationManager.t("hud_cue_nibble_b") if LocalizationManager != null else "Ketukan halus terasa! Siap sentak saat pelampung dibawa!"
		"fish_rejected_bait":
			_wait_top_lbl.text = LocalizationManager.t("hud_cue_rej_t") if LocalizationManager != null else "Ikan menolak & menjauh..."
			_wait_bottom_lbl.text = LocalizationManager.t("hud_cue_rej_b", [cond_pct]) if LocalizationManager != null else ("Umpan diabaikan ikan (Sisa %d%%)" % cond_pct)
		"bait_unsuitable_30s":
			_wait_30s_alert_shown = true
			_wait_top_lbl.text = LocalizationManager.t("alert_30s_title") if LocalizationManager != null else "⚠️ Umpan kurang diminati ikan..."
			_wait_bottom_lbl.text = LocalizationManager.t("alert_30s_body") if LocalizationManager != null else "Sudah ~30 detik tanpa sambaran — racik ulang umpanmu!"
			_trigger_30s_unsuitable_bait_alert()
		"bait_dissolved":
			_phase_mode = "idle"
			_lock_bait_after_failure()
			_wait_bottom_lbl.text = LocalizationManager.t("hud_cue_dissolve") if LocalizationManager != null else "Umpan hancur di air — tambah Tepung agar lebih kalis!"
			_apply_phase_ui()
		"fish_rejected_bait_empty":
			_phase_mode = "idle"
			_lock_bait_after_failure()
			_wait_bottom_lbl.text = LocalizationManager.t("hud_cue_zonk") if LocalizationManager != null else "ZONK! Ikan menolak pergi — racikan tidak sesuai selera spesies!"
			_show_event_alert(
				LocalizationManager.t("alert_zonk_title") if LocalizationManager != null else "🐟 ZONK! Umpan Ditolak Ikan!",
				LocalizationManager.t("alert_zonk_body") if LocalizationManager != null else "Ikan mencium umpanmu lalu pergi. Sesuaikan aroma & tekstur dengan ikan target!",
				Color(1.0, 0.56, 0.24, 0.94),
				6.5,
				LocalizationManager.t("alert_30s_btn") if LocalizationManager != null else "🥣 Racik Ulang Umpan",
				func(): open_racik_umpan_requested.emit()
			)
			_apply_phase_ui()


func _on_bite_detected(_enc_id: String, intensity: String, win_ms: int) -> void:
	_phase_mode = "biting"
	_event_alert_card.hide()
	_bite_window_sec = clampf(float(win_ms) / 1000.0, 1.1, 3.5)
	_bite_elapsed_sec = 0.0
	if _strike_cursor != null:
		_strike_cursor.position.x = 0.0
	_wait_top_lbl.text = LocalizationManager.t("hud_bite_top") if LocalizationManager != null else "Umpan disambar!"
	_wait_bottom_lbl.text = LocalizationManager.t("hud_bite_bottom") if LocalizationManager != null else "Sentak sekarang agar kail terkait di mulut!"
	if MotionFishingController.enabled and MotionFishingController.calibrated:
		_wait_bottom_lbl.text = LocalizationManager.t("hud_bite_motion_hint") if LocalizationManager != null else "Angkat HP sedikit atau tekan SENTAK!"
	_apply_phase_ui()


func _on_hook_resolved(pid: String, hooked: bool, reason: String, h_loc: String, is_foul: bool) -> void:
	if pid != AuthenticationManager.player_id and pid != "offline_local":
		return
	if hooked:
		_phase_mode = "fighting"
		_duel_balance = 0.46
		_arc_gauge.title_text = LocalizationManager.t("hud_tension_title") if LocalizationManager != null else "Tegangan"
		if is_foul:
			_fight_telemetry_lbl.text = LocalizationManager.t("hud_foul_warn", [h_loc.to_upper()]) if LocalizationManager != null else ("PERINGATAN: Gerakan ikan miring (%s)!" % h_loc.to_upper())
		if not is_foul and _fight_feedback != null:
			var quality := String(fishing_ctrl.last_strike_quality) if (fishing_ctrl != null and not String(fishing_ctrl.last_strike_quality).is_empty()) else "good"
			_fight_feedback.show_strike_quality(quality)
			if quality == "perfect":
				AudioManager.play_glosor_bell()

	else:
		_phase_mode = "idle"
		_lock_bait_after_failure()
		_wait_bottom_lbl.text = LocalizationManager.t("hud_hook_miss", [reason]) if LocalizationManager != null else ("Kail lepas (%s) — Pasang umpan kembali." % reason)
		if reason in ["early_strike", "false_rub_missed"]:
			_show_event_alert(
				LocalizationManager.t("alert_early_strike_title") if LocalizationManager != null else "⚡ Sentakan Terlalu Cepat!",
				LocalizationManager.t("alert_early_strike_body") if LocalizationManager != null else "Ikan belum menelan umpan penuh! Tunggu pelampung tenggelam mantap baru tekan SENTAK.",
				Color(1.0, 0.64, 0.24, 0.94),
				5.2
			)
		elif reason in ["late_strike", "late_strike_spit"]:
			_show_event_alert(
				LocalizationManager.t("alert_late_strike_title") if LocalizationManager != null else "⏱ Sentakan Terlambat!",
				LocalizationManager.t("alert_late_strike_body") if LocalizationManager != null else "Ikan sudah memuntahkan umpan! Sentak lebih cepat saat indikator di zona hijau/emas.",
				Color(1.0, 0.42, 0.30, 0.94),
				5.2
			)
		_update_live_cast_preview(true)
	_apply_phase_ui()


func _on_fight_state_updated(st: Dictionary) -> void:
	var entering := _phase_mode != "fighting"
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

	_arc_gauge.title_text = LocalizationManager.t("hud_tension_title") if LocalizationManager != null else "Tegangan"
	_arc_gauge.power_ratio = tens
	_arc_gauge.secondary_ratio = stam
	_arc_gauge.queue_redraw()

	if _fight_hint_pill != null and _fight_hint_lbl != null:
		var hint_keys := {
			"joran_hampir_patah": "hint_joran_hampir_patah",
			"ulur_senar": "hint_ulur_senar",
			"angkat_joran": "hint_angkat_joran",
			"joran_mentok": "hint_joran_mentok",
			"pompa_gulung": "hint_pompa_gulung",
			"siap_serok": "hint_siap_serok",
			"serok_sekarang": "hint_siap_serok",
			"gulung_pelan": "hint_gulung_pelan",
		}
		var raw_hint := hint_txt
		if hint_keys.has(hint_txt) and LocalizationManager != null:
			hint_txt = LocalizationManager.t(String(hint_keys[hint_txt]))
		var h_col := Color(0.32, 0.96, 0.64, 0.80)
		if raw_hint == "joran_hampir_patah" or float(st.get("rod_stress_ratio", 0.0)) >= 0.42:
			h_col = Color(1.0, 0.18, 0.18, 0.98)
		elif f_phase == "fish_run" or out_spd > 0.15:
			h_col = Color(1.0, 0.42, 0.22, 0.92)
			if hint_txt.is_empty():
				hint_txt = LocalizationManager.t("hint_fish_run_fmt", [out_spd]) if LocalizationManager != null else ("IKAN LARI (Ulur %.1f m/dtk) — LEPAS GULUNGAN!" % out_spd)
		elif f_phase == "mud_dive":
			h_col = Color(0.98, 0.78, 0.20, 0.92)
			if hint_txt.is_empty():
				hint_txt = LocalizationManager.t("hint_angkat_joran") if LocalizationManager != null else "LELE NGEBOR LUMPUR — TAHAN TOMBOL ANGKAT JORAN!"
		elif net_ok:
			h_col = Color(0.28, 0.98, 0.58, 0.95)
			hint_txt = LocalizationManager.t("hint_siap_serok") if LocalizationManager != null else "IKAN SUDAH DI BIBIR LAPAK — TEKAN SEROK SEKARANG!"
		elif hint_txt.is_empty():
			hint_txt = LocalizationManager.t("hint_pompa_gulung") if LocalizationManager != null else "TARIK-ULUR: Pompa Angkat Joran lalu Gulung saat ikan kendor!"
		_fight_hint_lbl.text = hint_txt
		_fight_hint_lbl.modulate = h_col.lightened(0.25)
		if h_col != _last_hint_color:
			_last_hint_color = h_col
			_fight_hint_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.06, 0.10, 0.15, 0.93), 16, h_col, 2))

	var load_pct := roundi(100 * clampf(float(st.get("pull_force", st.get("rod_load_ratio", tens))), 0, 1))
	var line_key := "hud_load_line_crit" if tens >= 0.84 else ("hud_load_line_slack" if tens < 0.2 else "hud_load_line_safe")
	var reel_key := "hud_load_reel_out" if out_spd > 0.12 else ("hud_load_reel_in" if fight_ctrl.current_reel_rate > 0.35 else "hud_load_reel_idle")
	var line_state := LocalizationManager.t(line_key) if LocalizationManager != null else ("KRITIS" if tens >= 0.84 else ("Kendur" if tens < 0.2 else "Aman"))
	var reel_state := LocalizationManager.t(reel_key) if LocalizationManager != null else ("Ulur" if out_spd > 0.12 else ("Gulung" if fight_ctrl.current_reel_rate > 0.35 else "Siaga"))
	var cb_on := GraphicsSettingsManager != null and GraphicsSettingsManager.colorblind_mode
	var cb_sym := ("✖ " if tens >= 0.84 else ("▲ " if tens < 0.2 else "● ")) if cb_on else ""
	_load_label.text = cb_sym + (LocalizationManager.t("hud_load_fmt", [line_state, roundi(tens * 100), load_pct, reel_state]) if LocalizationManager != null else ("Senar %s %d%%   ·   Tarikan %d%%   ·   Reel %s" % [line_state, roundi(tens * 100), load_pct, reel_state]))
	if cb_on:
		_load_label.modulate = Color("#ff7f0e") if tens >= 0.84 else (Color("#f0e442") if tens < 0.2 else Color("#56b4e9"))
	else:
		_load_label.modulate = Color("#ff907a") if tens >= 0.84 else Color("#9bf4da")
	var ready_tag := LocalizationManager.t("hud_ready_net_tag") if LocalizationManager != null else " · SIAP SEROK!"
	var spool_str: String = (" · FOUL" if is_foul else "") + (ready_tag if net_ok else "")
	_fight_telemetry_lbl.text = LocalizationManager.t("hud_rod_angle_fmt", [dist, int(round(rod_ang)), spool_str]) if LocalizationManager != null else ("%.1f m · Joran %d°%s" % [dist, int(round(rod_ang)), spool_str])
	if _spool_dir_widget != null:
		var screen_pull: float = float(fight_ctrl.current_fish_pull_dir) * float(RoomManager._local_player.steer_sign()) if RoomManager._local_player != null else 0.0
		_spool_dir_widget.line_out_speed = out_spd
		_spool_dir_widget.fish_pull_dir = screen_pull
		_spool_dir_widget.fight_phase = f_phase
		_spool_dir_widget.queue_redraw()
		if _fight_feedback != null:
			_fight_feedback.update_fight_cues(
				true,
				screen_pull,
				fight_ctrl.current_counter_steer_good if fight_ctrl != null else false,
				fight_ctrl.current_tangle_risk if fight_ctrl != null else false,
				String(fishing_ctrl.active_fish_family) if fishing_ctrl != null else "catfish",
				f_phase
			)
	if _duel_tug_panel != null and _duel_track != null:
		var target_bal: float = 0.50
		if net_ok:
			target_bal = 0.90
		elif f_phase == "fish_run" or out_spd > 0.15:
			target_bal = clampf(0.28 - out_spd * 0.08 - tens * 0.10, 0.08, 0.36)
		elif f_phase == "mud_dive":
			target_bal = 0.34 if rod_ang < 56.0 else 0.62
		else:
			var dist_prog: float = clampf(1.0 - dist / maxf(8.0, fishing_ctrl.last_cast_distance_m if fishing_ctrl != null else 14.0), 0.0, 1.0)
			target_bal = clampf(0.48 + dist_prog * 0.34 + (0.08 if _holding_reel else -0.06), 0.18, 0.88)
		_duel_balance = lerpf(_duel_balance, target_bal, 0.24)
		_duel_fill_fish.anchor_right = _duel_balance
		_duel_fill_you.anchor_left = _duel_balance
		var dtw: float = maxf(420.0, _duel_track.size.x)
		_duel_marker.position.x = clampf(_duel_balance * dtw - _duel_marker.size.x * 0.5, 0.0, dtw - _duel_marker.size.x)
		var stam_pct: int = clampi(int(round(stam * 100.0)), 0, 100)
		_duel_stam_lbl.text = LocalizationManager.t("duel_stamina_fmt", [stam_pct]) if LocalizationManager != null else ("Tenaga Ikan: %d%%" % stam_pct)
	if _drag_slider != null and not _drag_slider.has_focus():
		_updating_drag_slider = true
		_drag_slider.value = drag_v
		_drag_pct_lbl.text = LocalizationManager.t("hud_drag_pct_fmt", [int(round(drag_v * 100.0))]) if LocalizationManager != null else ("Drag %d%%" % int(round(drag_v * 100.0)))
		_updating_drag_slider = false
	if entering or _last_net_ready != net_ok:
		_apply_phase_ui()


func _on_fight_event(ev: String, payload: Dictionary) -> void:
	var pid := String(payload.get("player_id", ""))
	if pid != AuthenticationManager.player_id and pid != "offline_local":
		return
	if ev == "neighbor_tangle":
		if RoomManager._local_player != null and RoomManager._local_player.get("_fishing_rig") != null:
			var rig = RoomManager._local_player.get("_fishing_rig")
			if rig.has_method("trigger_tangle_warning"):
				rig.trigger_tangle_warning(3.0)
		return
	if ev in ["line_snapped", "rod_snapped", "fish_escaped"]:
		var reason := String(payload.get("reason", ""))
		var drag_pct: int = int(payload.get("drag_pct", int(round((fight_ctrl.current_drag if fight_ctrl != null else 0.5) * 100.0))))
		var rod_kg: float = float(payload.get("rod_power_kg", 6.5))
		var line_kg: float = float(payload.get("line_power_kg", 8.0))
		_phase_mode = "idle"
		_lock_bait_after_failure()
		_wait_bottom_pill.visible = true
		if ev == "rod_snapped":
			var rem_dur := int(payload.get("rod_durability", -1))
			var dur_txt := (" (%d%%)" % rem_dur) if rem_dur >= 0 else ""
			_wait_bottom_lbl.text = LocalizationManager.t("hud_err_rod_snap", [dur_txt]) if LocalizationManager != null else ("KRAK! JORAN PATAH%s — Perbaiki atau upgrade joran!" % dur_txt)
			if rem_dur >= 0:
				_update_rod_durability_visual(rem_dur)
			var can_ad_repair := (RoomManager.current_mode != RoomManager.GameMode.SINGLEPLAYER_PRACTICE) and InventoryController.get_ad_remaining("free_rod_repair") > 0
			var ad_rep_txt := (LocalizationManager.t("ad_free_repair_btn") if LocalizationManager != null else "🎬 Servis Gratis") if can_ad_repair else ""
			var ad_rep_cb := Callable(self, "_on_hud_free_rod_repair_ad_pressed") if can_ad_repair else Callable()
			_show_event_alert(
				LocalizationManager.t("alert_rod_snap_title") if LocalizationManager != null else "💥 JORAN PATAH!",
				LocalizationManager.t("alert_rod_snap_body_fmt", [drag_pct, rod_kg]) if LocalizationManager != null else ("Beban tarikan melebihi kapasitas joran (Drag %d%%, Joran %.1f kg). Turunkan drag atau perbaiki joran!" % [drag_pct, rod_kg]),
				Color(1.0, 0.26, 0.24, 0.98),
				8.0,
				LocalizationManager.t("hud_rod_broken") if LocalizationManager != null else "🔧 Perbaiki",
				_on_hud_rod_repair_pressed,
				ad_rep_txt,
				ad_rep_cb
			)
		elif ev == "line_snapped" and reason == "bawal_teeth_cut":
			_wait_bottom_lbl.text = LocalizationManager.t("hud_err_bawal_cut") if LocalizationManager != null else "PUTUS DIGIGIT BAWAL! Gunakan senar PE / Fluorocarbon / Neklin!"
			_show_event_alert(
				LocalizationManager.t("alert_bawal_cut_title") if LocalizationManager != null else "🦷 PUTUS DIGIGIT BAWAL!",
				LocalizationManager.t("alert_bawal_cut_body") if LocalizationManager != null else "Gigi tajam Bawal memotong senar biasa! Gunakan senar PE / Fluorocarbon / Neklin di Toko.",
				Color(1.0, 0.34, 0.24, 0.96),
				7.0
			)
		elif ev == "line_snapped":
			_wait_bottom_lbl.text = LocalizationManager.t("hud_err_line_snap") if LocalizationManager != null else "SENAR PUTUS! Ulur saat lari atau upgrade senar di Toko!"
			_show_event_alert(
				LocalizationManager.t("alert_line_snap_title") if LocalizationManager != null else "✂️ SENAR PUTUS!",
				LocalizationManager.t("alert_line_snap_body_fmt", [line_kg]) if LocalizationManager != null else ("Tegangan melebihi daya tahan senar (%.1f kg). Lepas gulungan saat ikan lari & mainkan Drag!" % line_kg),
				Color(1.0, 0.32, 0.24, 0.96),
				7.0
			)
		else:
			_wait_bottom_lbl.text = LocalizationManager.t("hud_err_escaped") if LocalizationManager != null else "IKAN LEPAS (Mocel)! Jaga ketegangan senar."
			_show_event_alert(
				LocalizationManager.t("alert_mocel_title") if LocalizationManager != null else "💨 IKAN LEPAS (MOCEL)!",
				LocalizationManager.t("alert_mocel_body") if LocalizationManager != null else "Senar terlalu kendur sehingga kail terlepas. Jaga tegangan tetap stabil saat bertarung!",
				Color(1.0, 0.62, 0.24, 0.94),
				6.0
			)
		_apply_phase_ui()
		_update_live_cast_preview(true)


func _on_line_cleared(pid: String, reason: String) -> void:
	if pid != AuthenticationManager.player_id and pid != "offline_local":
		return
	if reason == "strike_too_strong":
		_show_event_alert(
			LocalizationManager.t("hud_strike_strong_t") if LocalizationManager != null else "Sentakan terlalu kuat",
			LocalizationManager.t("hud_strike_strong_b") if LocalizationManager != null else "Cukup angkat HP sedikit saat ikan menyambar.",
			Color("#ff9873"),
			3.0
		)
	if reason == "bite_missed":
		_show_event_alert(
			LocalizationManager.t("alert_late_strike_title") if LocalizationManager != null else "⏱ Sambaran Terlewat!",
			LocalizationManager.t("alert_late_strike_body") if LocalizationManager != null else "Kamu terlambat menyentak! Segera tekan SENTAK saat bar timing di zona hijau/emas.",
			Color(1.0, 0.44, 0.28, 0.95),
			5.5
		)
	if reason in ["early_strike", "bite_missed", "line_snapped", "rod_snapped", "fish_escaped", "bait_dissolved", "fish_rejected_bait_empty", "strike_too_strong"]:
		_lock_bait_after_failure()
	if reason in ["early_strike", "bite_missed", "line_retrieved", "line_snapped", "rod_snapped", "fish_escaped", "bait_dissolved", "fish_rejected_bait_empty", "strike_too_strong"]:
		_holding_reel = false
		_phase_mode = "idle"
		_apply_phase_ui()
		_update_live_cast_preview(true)


func _refresh_rod_durability_badge() -> void:
	if _rod_dur_lbl == null or _rod_dur_pill == null:
		return
	_update_rod_durability_visual(InventoryController.get_equipped_rod_durability_pct())


func _on_hud_free_rod_repair_ad_pressed() -> void:
	AudioManager.play_ui_tap()
	var rod_id := String(InventoryController.equipped_loadout.get("rod_id", "rod_bamboo_starter"))
	InventoryController.watch_rewarded_ad("free_rod_repair", rod_id)


func _on_hud_rod_repair_pressed() -> void:
	AudioManager.play_ui_tap()
	var rod_id := String(InventoryController.equipped_loadout.get("rod_id", "rod_bamboo_starter"))
	if _last_rod_dur_pct >= 100:
		open_gear_rules_requested.emit()
		return
	if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
		_update_rod_durability_visual(100)
		if _wait_bottom_pill != null and _wait_bottom_lbl != null:
			_wait_bottom_pill.visible = true
			_wait_bottom_lbl.text = LocalizationManager.t("hud_rod_repaired") if LocalizationManager != null else "✓ Joran berhasil diperbaiki (100%)!"
		return
	InventoryController.repair_equipment(rod_id)
	if _wait_bottom_pill != null and _wait_bottom_lbl != null:
		_wait_bottom_pill.visible = true
		_wait_bottom_lbl.text = LocalizationManager.t("hud_rod_repairing") if LocalizationManager != null else "🔧 Memperbaiki joran..."


func _update_rod_durability_visual(pct: int) -> void:
	if _rod_dur_lbl == null or _rod_dur_pill == null:
		return
	var clamped := clampi(pct, 0, 100)
	_last_rod_dur_pct = clamped
	if clamped <= 0:
		_rod_dur_lbl.text = LocalizationManager.t("hud_rod_broken") if LocalizationManager != null else "🔧 PATAH 0%"
		_rod_dur_lbl.modulate = Color(1.0, 0.42, 0.42)
		_rod_dur_pill.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.32, 0.06, 0.08, 0.95), 14, Color(1.0, 0.28, 0.28, 0.95), 2))
	elif clamped <= 30:
		_rod_dur_lbl.text = ("🔧 " + LocalizationManager.t("hud_rod_dur_fmt", [clamped])) if LocalizationManager != null else ("🔧 Joran %d%%" % clamped)
		_rod_dur_lbl.modulate = Color(1.0, 0.68, 0.34)
		_rod_dur_pill.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.24, 0.14, 0.06, 0.92), 14, Color(1.0, 0.56, 0.22, 0.85), 2))
	elif clamped <= 55:
		_rod_dur_lbl.text = LocalizationManager.t("hud_rod_dur_fmt", [clamped]) if LocalizationManager != null else ("Joran %d%%" % clamped)
		_rod_dur_lbl.modulate = Color(1.0, 0.88, 0.44)
		_rod_dur_pill.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.16, 0.15, 0.08, 0.88), 14, Color(0.96, 0.82, 0.28, 0.65), 1))
	else:
		_rod_dur_lbl.text = LocalizationManager.t("hud_rod_dur_fmt", [clamped]) if LocalizationManager != null else ("Joran %d%%" % clamped)
		_rod_dur_lbl.modulate = Color(0.76, 0.98, 0.84)
		_rod_dur_pill.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.08, 0.16, 0.14, 0.88), 14, Color(0.36, 0.92, 0.62, 0.55), 1))


func show_rule_warning(msg: String) -> void:
	if _rule_warning_banner == null:
		return
	_rule_warning_hdr.text = LocalizationManager.t("warn_rule_hdr") if LocalizationManager != null else "⚠️ PERINGATAN PELANGGARAN ATURAN KOLAM"
	_rule_warning_msg.text = msg
	_rule_warning_timer = 5.0
	_rule_warning_banner.visible = true
	_rule_warning_banner.modulate.a = 0.0
	_rule_warning_banner.offset_top = 54
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_rule_warning_banner, "offset_top", 74.0, 0.24)
	tw.tween_property(_rule_warning_banner, "modulate:a", 1.0, 0.20)
	if AudioManager.has_method("play_rule_violation"):
		AudioManager.play_rule_violation()
	if HapticManager != null and HapticManager.has_method("play_nibble"):
		HapticManager.play_nibble()


func _on_rule_violation(verdict: Dictionary) -> void:
	var vm := LocalizationManager.translate_rule_violation(verdict) if (LocalizationManager != null and LocalizationManager.has_method("translate_rule_violation")) else String(verdict.get("message", "Rule Violation"))
	show_rule_warning(vm)


func _on_landing_completed(payload: Dictionary) -> void:
	var pid := String(payload.get("player_id", ""))
	if pid != AuthenticationManager.player_id and pid != "offline_local":
		return
	_phase_mode = "idle"
	_holding_reel = false

	# Populate Official Judge Weigh-In & Hook-Location Validation Card!
	var is_valid := bool(payload.get("is_valid_catch", true))
	var sp_name := String(payload.get("species_name", ""))
	var wt := float(payload.get("weight_kg", 0.0))
	var ln := float(payload.get("length_cm", 0.0))
	_last_weigh_meta = {
		"species": sp_name,
		"species_id": String(payload.get("species_id", "")),
		"size_tier": String(payload.get("size_tier", "large")),
		"weight_kg": wt,
		"length_cm": ln,
		"pond_id": RoomManager.current_pond_id,
		"pond": String(RoomManager.active_pond_rules.get("venue_name", "")),
		"station_id": RoomManager.local_station_id,
		"valid": is_valid,
		"is_babon": bool(payload.get("is_babon", false)),
		"practice": pid == "offline_local",
	}
	_last_photo_path = ""
	_photo_btn.disabled = false
	sp_name = Album.species(_last_weigh_meta)
	var h_loc_code := String(payload.get("hook_location", "mouth"))
	var h_lbl := String(payload.get("hook_location_label", "Mulut Ikan (SAH)"))
	if LocalizationManager != null and LocalizationManager.has_method("translate_hook_location"):
		h_lbl = LocalizationManager.translate_hook_location(h_loc_code, h_lbl)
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
	if LocalizationManager != null:
		_weigh_header_lbl.text = (LocalizationManager.t("weigh_babon_valid") if is_babon else LocalizationManager.t("weigh_valid_hdr")) if is_valid else LocalizationManager.t("weigh_foul_hdr")
	else:
		_weigh_header_lbl.text = ("🏆 INDUKAN BABON • SAH DI MULUT" if is_babon else "SAH • KAIL DI MULUT") if is_valid else "DISKUALIFIKASI • FOUL HOOK"
	_weigh_header_lbl.modulate = Color(1.0, 0.92, 0.42) if is_babon else (Color(0.50, 1.0, 0.72) if is_valid else Color(1.0, 0.45, 0.42))
	_weigh_species_lbl.text = sp_name + ("  •  " + Album.length_text(ln) if ln > 0 else "")
	_weight_value.modulate = Color(1.0, 0.90, 0.38) if is_valid else Color(0.95, 0.52, 0.48)
	if _weight_roll:
		_weight_roll.kill()
	_weight_roll = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_weight_roll.tween_method(func(value: float):
		_weight_value.text = LocalizationManager.format_weight_kg(value, true) if LocalizationManager != null else ("%.2f KG" % value).replace(".", ",")
	, 0.0, wt, 0.58)
	for old in _reward_row.get_children():
		old.queue_free()
	var chips_to_show: Array[String] = []
	if is_valid and bool(payload.get("has_jackpot_ribbon", false)):
		var rib_g := maxi(250, int(payload.get("ribbon_bonus_gold", 250)))
		chips_to_show.append(LocalizationManager.t("weigh_ribbon_chip_fmt", [rib_g]) if LocalizationManager != null else ("🎀 IKAN PITA +%dG" % rib_g))
	if is_valid and bool(payload.get("is_new_pond_record", false)):
		chips_to_show.append(LocalizationManager.t("weigh_record_chip") if LocalizationManager != null else "🏅 REKOR KOLAM BARU!")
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
	_weigh_hook_lbl.text = LocalizationManager.t("weigh_hook_verify_fmt", [h_lbl]) if LocalizationManager != null else ("Verifikasi Kail Panitia: %s" % h_lbl)
	_weigh_hook_lbl.modulate = Color(0.42, 0.98, 0.66) if is_valid else Color(1.0, 0.42, 0.38)

	if pid == "offline_local":
		_weigh_verdict_lbl.text = (LocalizationManager.t("weigh_practice_in") if is_valid else LocalizationManager.t("weigh_practice_out")) if LocalizationManager != null else ("Mode Latihan • Tercatat Sah" if is_valid else "Mode Latihan • Foul-Hook (0 Poin)")
		_weigh_verdict_lbl.modulate = Color(1.0, 0.86, 0.34) if is_valid else Color(1.0, 0.48, 0.44)
	elif is_valid:
		_weigh_verdict_lbl.text = LocalizationManager.t("weigh_official_in") if LocalizationManager != null else "RESMI MASUK KLASEMEN TURNAMEN"
		_weigh_verdict_lbl.modulate = Color(1.0, 0.88, 0.34)
	else:
		_weigh_verdict_lbl.text = LocalizationManager.t("weigh_official_out") if LocalizationManager != null else "TIDAK DIHITUNG DI KLASEMEN (0 POIN)"
		_weigh_verdict_lbl.modulate = Color(1.0, 0.50, 0.45)

	if LocalizationManager != null:
		_weigh_notes_lbl.text = LocalizationManager.t("weigh_note_valid") if is_valid else LocalizationManager.t("weigh_note_foul_fmt", [h_lbl])
	else:
		_weigh_notes_lbl.text = notes
	if _photo_btn != null and LocalizationManager != null:
		_photo_btn.text = LocalizationManager.t("weigh_photo_btn")
	_last_catch_id = String(payload.get("catch_id", payload.get("encounter_id", "")))
	_last_catch_gold = gold_a
	if _double_gold_btn != null:
		var can_double := is_valid and gold_a > 0 and pid != "offline_local" and InventoryController.get_ad_remaining("double_catch_gold") > 0 and not _last_catch_id.is_empty() and _last_catch_id != _double_gold_claimed_catch_id
		_double_gold_btn.visible = can_double
		_double_gold_btn.disabled = false
		if can_double:
			var bonus_preview := clampi(gold_a, 40, 600)
			_double_gold_btn.text = LocalizationManager.t("ad_double_catch_btn_fmt", [bonus_preview]) if LocalizationManager != null else ("🎬 2× Gold (+%dG)" % bonus_preview)
	_weigh_card.visible = true
	# A foul-hook verdict is already shown on this card.
	_rule_warning_banner.hide()
	_rule_warning_timer = 0.0
	_event_alert_card.hide()
	_event_alert_timer = 0.0
	_apply_phase_ui()
	_weigh_card.pivot_offset = _weigh_card.size * 0.5
	if _weigh_tween != null:
		_weigh_tween.kill()
	_weigh_card.modulate.a = 0.0
	_weigh_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_weigh_tween.tween_property(_weigh_card, "modulate:a", 1.0, 0.18)
	_weigh_tween.tween_property(_weigh_card, "scale", Vector2.ONE, 0.22).from(Vector2(0.92, 0.92))
	_weigh_timer = 14.0 if tutorial_active else 5.8
