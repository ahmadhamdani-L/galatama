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
var _fight_telemetry_pill: PanelContainer
var _fight_telemetry_lbl: Label

var _btn_umpan: Control # Widgets.CircularActionButton
var _btn_serok: Control
var _btn_reel: Control
var _btn_cast: Control

var _weigh_card: PanelContainer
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
	_build_hud_elements()

	RoomManager.station_occupancy_changed.connect(func(_s): _refresh_visibility())
	RoomManager.room_joined.connect(func(_i): _refresh_visibility())
	RoomManager.room_left.connect(func(_r): visible = false)

	if fishing_ctrl != null:
		fishing_ctrl.bait_attached.connect(_on_bait_attached)
		fishing_ctrl.cast_accepted.connect(_on_cast_accepted)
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
	# 1. Curved Segmented Power / Fight Tension Arc Gauge on Left-Center of Angler (matching bottom-right reference!)
	_arc_gauge = Widgets.CurvedPowerArcGauge.new()
	_arc_gauge.position = Vector2(80, 250)
	_arc_gauge.visible = false
	add_child(_arc_gauge)

	# Quick Short / Medium / Long Tactical Zone Pills (subtle compact bar above action buttons when aiming)
	_preset_pills_box = HBoxContainer.new()
	_preset_pills_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_preset_pills_box.offset_left = -395
	_preset_pills_box.offset_top = -172
	_preset_pills_box.offset_right = -155
	_preset_pills_box.offset_bottom = -142
	_preset_pills_box.add_theme_constant_override("separation", 6)
	add_child(_preset_pills_box)

	_stance_button = Button.new()
	_stance_button.custom_minimum_size = Vector2(148, 42)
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
		pb.add_theme_font_size_override("font_size", 11)
		pb.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.08, 0.12, 0.16, 0.82), 12))
		var pval: float = float(pair[1])
		pb.pressed.connect(func(): _fire_preset_cast(pval))
		_preset_pills_box.add_child(pb)

	# 2. Top-Right Waiting Status Pill ("Menunggu ikan makan...")
	_wait_top_pill = PanelContainer.new()
	_wait_top_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.06, 0.09, 0.13, 0.86), 20))
	_wait_top_pill.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_wait_top_pill.offset_left = -275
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

	# 4. Fight Telemetry Pill (Drag +/- & Distance)
	_fight_telemetry_pill = PanelContainer.new()
	_fight_telemetry_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.06, 0.10, 0.14, 0.88), 18))
	_fight_telemetry_pill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_fight_telemetry_pill.offset_left = -195
	_fight_telemetry_pill.offset_top = -68
	_fight_telemetry_pill.offset_right = 195
	_fight_telemetry_pill.offset_bottom = -22
	_fight_telemetry_pill.visible = false
	add_child(_fight_telemetry_pill)

	var ft_row := HBoxContainer.new()
	ft_row.alignment = BoxContainer.ALIGNMENT_CENTER
	ft_row.add_theme_constant_override("separation", 10)
	_fight_telemetry_pill.add_child(ft_row)

	var d_minus := Button.new()
	d_minus.text = "Drag -"
	d_minus.add_theme_font_size_override("font_size", 12)
	d_minus.pressed.connect(func(): if fight_ctrl != null: fight_ctrl.adjust_drag(-0.08))
	ft_row.add_child(d_minus)

	_fight_telemetry_lbl = Label.new()
	_fight_telemetry_lbl.add_theme_font_size_override("font_size", 13)
	_fight_telemetry_lbl.text = "Jarak: 14.0m | Drag: 50%"
	ft_row.add_child(_fight_telemetry_lbl)

	var d_plus := Button.new()
	d_plus.text = "Drag +"
	d_plus.add_theme_font_size_override("font_size", 12)
	d_plus.pressed.connect(func(): if fight_ctrl != null: fight_ctrl.adjust_drag(0.08))
	ft_row.add_child(d_plus)

	# 5. Bottom-Right Circular Action Buttons (Umpan, Serok, Reel + Large Glowing Gold CAST Button!)
	_btn_umpan = Widgets.CircularActionButton.new("umpan", "Umpan", Vector2(74, 74), false)
	_btn_umpan.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_btn_umpan.offset_left = -392
	_btn_umpan.offset_top = -96
	_btn_umpan.offset_right = -318
	_btn_umpan.offset_bottom = -22
	_btn_umpan.pressed.connect(func():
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
	_weigh_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.06, 0.10, 0.14, 0.94), 18, Color(0.96, 0.78, 0.22, 0.85), 2))
	_weigh_card.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_weigh_card.offset_left = -420
	_weigh_card.offset_top = -155
	_weigh_card.offset_right = -32
	_weigh_card.offset_bottom = 90
	_weigh_card.visible = false
	add_child(_weigh_card)

	var wv := VBoxContainer.new()
	wv.add_theme_constant_override("separation", 8)
	_weigh_card.add_child(wv)

	_weigh_header_lbl = Label.new()
	_weigh_header_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weigh_header_lbl.add_theme_font_size_override("font_size", 16)
	_weigh_header_lbl.text = "HASIL TIMBANGAN PANITIA GALATAMA"
	wv.add_child(_weigh_header_lbl)

	wv.add_child(HSeparator.new())

	_weigh_species_lbl = Label.new()
	_weigh_species_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weigh_species_lbl.add_theme_font_size_override("font_size", 18)
	wv.add_child(_weigh_species_lbl)

	_weigh_hook_lbl = Label.new()
	_weigh_hook_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weigh_hook_lbl.add_theme_font_size_override("font_size", 15)
	wv.add_child(_weigh_hook_lbl)

	_weigh_verdict_lbl = Label.new()
	_weigh_verdict_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weigh_verdict_lbl.add_theme_font_size_override("font_size", 14)
	wv.add_child(_weigh_verdict_lbl)

	_weigh_notes_lbl = Label.new()
	_weigh_notes_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_weigh_notes_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weigh_notes_lbl.add_theme_font_size_override("font_size", 12)
	wv.add_child(_weigh_notes_lbl)

	var rel_btn := Button.new()
	rel_btn.custom_minimum_size = Vector2(0, 38)
	rel_btn.text = "Lepaskan kembali ke kolam"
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
		return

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
		var reel_val: float = 0.84 if _holding_reel else 0.12
		var angle_val: float = 55.0 if _holding_reel else 44.0
		if auto_fish_demo:
			reel_val = 0.16 if fight_ctrl.current_tension > 0.78 else 0.88
			angle_val = 52.0
			if fight_ctrl.can_land and fishing_ctrl != null:
				fishing_ctrl.request_landing()
		fight_ctrl.set_local_fight_controls(reel_val, angle_val)

	if auto_fish_demo and fishing_ctrl != null:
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


func _apply_phase_ui() -> void:
	var is_idle := (_phase_mode == "idle")
	var is_wait := (_phase_mode == "waiting")
	var is_bite := (_phase_mode == "biting")
	var is_fight := (_phase_mode == "fighting")

	_stance_button.visible = is_idle
	_stance_button.text = "Duduk lagi" if RoomManager._local_player != null and RoomManager._local_player.is_standing_cast() else "Berdiri di lapak"
	_preset_pills_box.visible = is_idle
	_btn_reel.caption = "Tarik" if is_wait else "Reel"
	_btn_reel.queue_redraw()
	_wait_top_pill.visible = is_wait or is_bite or force_show_power_arc
	_wait_bottom_pill.visible = is_wait or is_bite or force_show_power_arc
	_fight_telemetry_pill.visible = is_fight
	_arc_gauge.visible = _charging_cast or is_fight or force_show_power_arc

	var baited: bool = (fishing_ctrl != null and fishing_ctrl.hook_baited)
	_btn_umpan.highlight_active = is_idle and not baited
	_btn_serok.highlight_active = is_fight and fight_ctrl != null and fight_ctrl.can_land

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
	_wait_bottom_lbl.text = "Perhatikan gerakan pelampung! (%.1f m · %s)" % [dist_m, fishing_ctrl.format_zone_indonesia(z_id)]
	_apply_phase_ui()


func _on_feeding_cue(cue: String, _ai_st: String, bait_cond: float) -> void:
	var cond_pct := int(round(bait_cond * 100.0))
	match cue:
		"water_ripple":
			_wait_top_lbl.text = "Ikan mendekati titik umpan..."
			_wait_bottom_lbl.text = "Riak halus terlihat di sekitar pelampung! (Umpan %d%%)" % cond_pct
		"line_movement":
			_wait_top_lbl.text = "Ikan mengendus aroma umpan..."
			_wait_bottom_lbl.text = "Senar bergerak perlahan — jangan sentak dulu!"
		"subtle_nibble":
			_wait_top_lbl.text = "Ikan mencicipi umpan..."
			_wait_bottom_lbl.text = "Perhatikan gerakan pelampung! Tunggu tenggelam mantap!"
		"fish_rejected_bait":
			_wait_top_lbl.text = "Ikan menolak & menjauh..."
			_wait_bottom_lbl.text = "Umpan diabaikan ikan (Sisa %d%%) — evaluasi aroma/tekstur!" % cond_pct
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

	_arc_gauge.title_text = "Tegangan"
	_arc_gauge.power_ratio = tens
	_arc_gauge.secondary_ratio = stam
	_arc_gauge.queue_redraw()

	_fight_telemetry_lbl.text = "%s%.1f m | Drag %d%%%s" % [
		"Kail di luar mulut · " if is_foul else "",
		dist,
		int(round(drag_v * 100.0)),
		" · SIAP SEROK!" if net_ok else "",
	]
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

	var border_c := Color(0.24, 0.96, 0.56, 0.92) if is_valid else Color(1.0, 0.24, 0.22, 0.95)
	_weigh_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.06, 0.10, 0.14, 0.95), 18, border_c, 2))
	_weigh_header_lbl.text = "TANGKAPAN SAH" if is_valid else "TANGKAPAN TIDAK SAH"
	_weigh_header_lbl.modulate = Color(0.45, 1.0, 0.68) if is_valid else Color(1.0, 0.38, 0.36)
	_weigh_species_lbl.text = "%s — %.3f kg" % [sp_name, wt] + (" (%.1f cm)" % ln if ln > 0 else "")
	_weigh_hook_lbl.text = "Posisi kail • %s" % h_lbl
	_weigh_hook_lbl.modulate = Color(0.38, 0.98, 0.62) if is_valid else Color(1.0, 0.36, 0.34)

	if pid == "offline_local":
		_weigh_verdict_lbl.text = "Latihan • Ikan berhasil diserok"
		_weigh_verdict_lbl.modulate = Color.GOLD
	elif is_valid:
		_weigh_verdict_lbl.text = "Masuk klasemen    +%d Gold  ·  +%d XP" % [gold_a, xp_a]
		_weigh_verdict_lbl.modulate = Color(1.0, 0.88, 0.34)
	else:
		_weigh_verdict_lbl.text = "Tidak masuk klasemen"
		_weigh_verdict_lbl.modulate = Color(1.0, 0.50, 0.45)

	_weigh_notes_lbl.text = notes
	_weigh_card.visible = true
	_weigh_timer = 5.5
