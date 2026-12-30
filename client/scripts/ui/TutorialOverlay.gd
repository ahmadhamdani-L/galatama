extends Control
class_name TutorialOverlay
## Practice is driven by the real bait, fishing, fight and weigh-in events.
## The situation quiz never fabricates catches, consumes gear or calls the server.
## All visible copy is localized through LocalizationManager (id/en/th/vi/pt).

const Art = preload("res://scripts/ui/GalatamaStyle.gd")
const Widgets = preload("res://scripts/ui/PremiumWidgets.gd")
const Lessons = preload("res://scripts/ui/FishingLessons.gd")
const MINT := Color("#77f1ce")
const GOLD := Color("#ffd165")
const INCIDENT_CFG_PATH := "user://galatama_incident_lessons.cfg"
enum Step { OFF, SEAT, BAIT, MIX, CAST, WAIT, STRIKE, FIGHT, NET, WEIGH, REVIEW }

var current_step := Step.OFF
var completed := false
var _seen_incidents: Dictionary = {}
var _incident_mode := false
var _fish: Node
var _fight: Node
var _hud: Control
var _bait: Control
var _seat: Control
var _panel: PanelContainer
var _mode_badge: Label
var _title: Label
var _body: Label
var _action_panel: PanelContainer
var _action_lbl: Label
var _progress: ProgressBar
var _help: Button
var _skip: Button
var _ring: Panel
var _callout: PanelContainer
var _callout_lbl: Label
var _target: Control
var _pulse_t := 0.0
var _quiz: ColorRect
var _count: Label
var _topic: Label
var _question: Label
var _answers: Array[Button] = []
var _feedback: Label
var _next: Button
var _back: Button
var _index := 0
var _graduating := false
var _valid := false
var _last_station := -1
var _fight_cue := ""
var _last_failure := ""


func _t(key: String, args: Array = []) -> String:
	return LocalizationManager.t(key, args) if LocalizationManager != null else key


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 220
	theme = Art.skin()
	hide()
	_ring = Panel.new()
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ring)
	_callout = PanelContainer.new()
	_callout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var callout_sb := Widgets.make_glass_pill(Color("#ffd165"), 12, Color("#062027"), 2)
	callout_sb.content_margin_left = 12
	callout_sb.content_margin_right = 12
	callout_sb.content_margin_top = 5
	callout_sb.content_margin_bottom = 5
	callout_sb.shadow_size = 6
	callout_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	_callout.add_theme_stylebox_override("panel", callout_sb)
	_callout_lbl = _text(_callout, 15, Color("#062027"))
	_callout_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_callout.hide()
	add_child(_callout)
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	var panel_sb := Widgets.make_glass_pill(Color("#071e26fa"), 18, Color("#ffd165"), 2)
	panel_sb.content_margin_left = 16
	panel_sb.content_margin_right = 16
	panel_sb.content_margin_top = 12
	panel_sb.content_margin_bottom = 12
	panel_sb.shadow_size = 10
	panel_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.5)
	_panel.add_theme_stylebox_override("panel", panel_sb)
	add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_panel.add_child(box)
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 8)
	box.add_child(top_bar)
	var badge_pill := PanelContainer.new()
	badge_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var badge_sb := Widgets.make_glass_pill(Color("#ffd165"), 10, Color("#fff2b2"), 1)
	badge_sb.content_margin_left = 10
	badge_sb.content_margin_right = 10
	badge_sb.content_margin_top = 3
	badge_sb.content_margin_bottom = 3
	badge_pill.add_theme_stylebox_override("panel", badge_sb)
	_mode_badge = _text(badge_pill, 13, Color("#072027"))
	top_bar.add_child(badge_pill)
	var spacer := Control.new()
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(spacer)
	_help = _button(top_bar, _t("tut_btn_situasi"), _open_help)
	_help.custom_minimum_size = Vector2(88, 38)
	_skip = _button(top_bar, _t("tut_btn_skip_tut"), dismiss_and_mark_done)
	_skip.custom_minimum_size = Vector2(126, 38)
	_title = _text(box, 19, GOLD)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body = _text(box, 16, Color("#eaf8fb"))
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_action_panel = PanelContainer.new()
	_action_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var act_sb := Widgets.make_glass_pill(Color("#123c46"), 10, MINT, 1)
	act_sb.content_margin_left = 12
	act_sb.content_margin_right = 12
	act_sb.content_margin_top = 6
	act_sb.content_margin_bottom = 6
	_action_panel.add_theme_stylebox_override("panel", act_sb)
	_action_lbl = _text(_action_panel, 15, MINT)
	_action_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_action_panel)
	_progress = ProgressBar.new()
	_progress.custom_minimum_size.y = 8
	_progress.max_value = Step.WEIGH
	_progress.show_percentage = false
	_progress.add_theme_stylebox_override("background", Widgets.make_glass_pill(Color("#1a3c44"), 4, Color.TRANSPARENT, 0))
	_progress.add_theme_stylebox_override("fill", Widgets.make_glass_pill(MINT, 4, Color.TRANSPARENT, 0))
	box.add_child(_progress)
	_build_quiz()
	_load_seen_incidents()
	if LocalizationManager != null:
		LocalizationManager.language_changed.connect(func(_l): _on_language_changed())
	set_process(false)


func _load_seen_incidents() -> void:
	_seen_incidents.clear()
	var cfg := ConfigFile.new()
	if cfg.load(INCIDENT_CFG_PATH) == OK:
		for k in cfg.get_section_keys("seen"):
			_seen_incidents[String(k)] = bool(cfg.get_value("seen", k, false))


func _mark_incident_seen(key: String) -> void:
	_seen_incidents[key] = true
	var cfg := ConfigFile.new()
	for k in _seen_incidents.keys():
		cfg.set_value("seen", String(k), bool(_seen_incidents[k]))
	cfg.save(INCIDENT_CFG_PATH)


func open_situation_quiz() -> void:
	_incident_mode = false
	show()
	_show_quiz(false, 0)


func _on_language_changed() -> void:
	if _help != null:
		_help.text = _t("tut_btn_situasi")
	if _skip != null:
		_skip.text = _t("tut_btn_skip_tut")
	if not visible:
		return
	if _quiz != null and _quiz.visible:
		_present_case()
	else:
		_sync_phase()


func _text(parent: Control, px: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _button(parent: Control, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(84, 44)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _build_quiz() -> void:
	_quiz = ColorRect.new()
	_quiz.color = Color("#00161eba")
	_quiz.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_quiz.hide()
	add_child(_quiz)
	var center := CenterContainer.new()
	_quiz.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := PanelContainer.new()
	card.custom_minimum_size.x = 680
	var frame := Widgets.make_glass_pill(Color("#08242b"), 22, Color("#40aa99"), 2)
	frame.set_content_margin_all(24)
	card.add_theme_stylebox_override("panel", frame)
	center.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	card.add_child(box)
	var header := HBoxContainer.new()
	box.add_child(header)
	_count = _text(header, 16, MINT)
	_count.size_flags_horizontal = SIZE_EXPAND_FILL
	_back = _button(header, _t("tut_btn_back"), _back_from_quiz)
	_topic = _text(box, 26, GOLD)
	_question = _text(box, 19, Color.WHITE)
	_question.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_question.custom_minimum_size.y = 62
	for i in 2:
		var button := _button(box, "", _answer.bind(i))
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 17)
		button.custom_minimum_size.y = 56
		_answers.append(button)
	_feedback = _text(box, 17, MINT)
	_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback.custom_minimum_size.y = 78
	_next = _button(box, _t("tut_btn_next"), _next_case)
	Art.primary(_next)


func bind_controllers(fishing: Node, fight: Node, hud: Control, bait: Control, seat: Control) -> void:
	_fish = fishing
	_fight = fight
	_hud = hud
	_bait = bait
	_seat = seat
	completed = PlayerOnboarding.status in ["done", "skipped", "existing"]
	RoomManager.station_occupancy_changed.connect(_station_changed)
	RoomManager.room_left.connect(func(_reason): _stop())
	_bait.visibility_changed.connect(_bait_changed)
	_bait.mix_changed.connect(_bait_changed)
	_fish.bait_attached.connect(_bait_attached)
	_fish.cast_accepted.connect(_cast)
	_fish.feeding_cue_received.connect(_feeding)
	_fish.bite_detected.connect(_bite)
	_fish.hook_resolved.connect(_hook)
	_fish.line_cleared.connect(_cleared)
	_fish.landing_completed.connect(_landed)
	_fish.rule_violation_received.connect(_violation)
	_fight.fight_event_triggered.connect(_event)
	_fight.fight_state_updated.connect(_fight_updated)
	_hud.weigh_closed.connect(_weigh_closed)


func maybe_start_for_new_player() -> void:
	if not completed:
		start_tutorial(PlayerOnboarding.status == "review")


func start_tutorial(resume_review := false) -> void:
	if RoomManager.current_mode == RoomManager.GameMode.NONE:
		return
	completed = false
	_valid = false
	_last_station = RoomManager.local_station_id
	_last_failure = ""
	_fight_cue = ""
	show()
	if resume_review:
		_show_quiz(true, PlayerOnboarding.review_index)
		return
	PlayerOnboarding.checkpoint("learning")
	_sync_phase()


func _stop() -> void:
	current_step = Step.OFF
	_incident_mode = false
	_quiz.hide()
	_point(null)
	hide()


func dismiss_and_mark_done() -> void:
	if _incident_mode:
		_stop()
		return
	PlayerOnboarding.checkpoint("skipped")
	completed = true
	_hud.set_onboarding_enabled(false)
	_stop()


func _mine(pid: String) -> bool:
	return pid == "offline_local" if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE else (not pid.is_empty() and pid == AuthenticationManager.player_id)


func _sync_phase() -> void:
	if not visible or _quiz.visible:
		return
	if RoomManager.local_station_id <= 0:
		_guide(Step.SEAT, _t("tut_seat_t"), _t("tut_seat_b"), _seat, _t("tut_act_seat"), _t("tut_ptr_seat"))
	elif _bait.visible:
		_bait_changed()
	elif _hud._phase_mode == "biting":
		_bite("", "", 0)
	elif _hud._phase_mode == "waiting":
		_wait()
	elif _hud._phase_mode == "fighting":
		_fight_cue = ""
		_fight_updated({"can_land": _fight.can_land, "phase": _fight.current_phase, "tension": _fight.current_tension})
	elif _fish.hook_baited:
		_aim()
	else:
		_guide(Step.BAIT, _t("tut_welcome_t", [PlayerOnboarding.local_id]),
			_t("tut_welcome_b", [RoomManager.local_station_id]), _hud._btn_umpan, _t("tut_act_welcome"), _t("tut_ptr_umpan"))


func _station_changed(_owners: Dictionary) -> void:
	if not visible or _last_station == RoomManager.local_station_id:
		return
	_last_station = RoomManager.local_station_id
	_sync_phase()


func _bait_changed() -> void:
	if not visible or _quiz.visible:
		return
	if not _bait.visible:
		if current_step == Step.MIX:
			_sync_phase()
	elif _bait._has_mixed_current:
		_guide(Step.MIX, _t("tut_attach_t"), _t("tut_attach_b"), _bait._pasang_btn, _t("tut_act_attach"), _t("tut_ptr_pasang"))
	else:
		_guide(Step.MIX, _t("tut_mix_t"), _t("tut_mix_b"), _bait._campur_btn, _t("tut_act_mix"), _t("tut_ptr_campur"))


func _bait_attached(payload: Dictionary) -> void:
	if visible and _mine(String(payload.get("player_id", ""))):
		_aim()


func _aim() -> void:
	_guide(Step.CAST, _t("tut_cast_t"), _t("tut_cast_b"), _hud._btn_cast, _t("tut_act_cast"), _t("tut_ptr_cast"))


func _cast(pid: String, _pos: Vector3, _id: String, _dist: float, _zone: String) -> void:
	if visible and _mine(pid):
		_last_failure = ""
		_wait()


func _wait() -> void:
	_guide(Step.WAIT, _t("tut_wait_t"), _t("tut_wait_b"), null, _t("tut_act_wait"))


func _feeding(cue: String, _state: String, _condition: float) -> void:
	if not visible:
		if completed and cue in ["fish_rejected_bait", "fish_rejected_bait_empty", "bait_unsuitable_30s"]:
			_maybe_show_incident_lesson("fish_rejected_bait")
		return
	if current_step != Step.WAIT:
		return
	if cue in ["fish_rejected_bait", "bait_unsuitable_30s"]:
		_guide(Step.WAIT, _t("tut_nobite_t"), _t("tut_nobite_b"), _hud._btn_reel, _t("tut_act_nobite"), _t("tut_ptr_reel"))
	elif cue == "false_line_rub":
		_guide(Step.WAIT, _t("tut_rub_t"), _t("tut_rub_b"), null, _t("tut_act_wait"))


func _bite(_id: String, _intensity: String, _ms: int) -> void:
	if visible:
		var action := _t("tut_strike_tap")
		if MotionFishingController.enabled and MotionFishingController.calibrated:
			action += _t("tut_strike_motion")
		_guide(Step.STRIKE, _t("tut_bite_t"), _t("tut_bite_b", [action]), _hud._btn_cast, _t("tut_act_strike"), _t("tut_ptr_strike"))


func _hook(pid: String, hooked: bool, reason: String, _loc: String, foul: bool) -> void:
	if not visible or not _mine(pid):
		return
	if not hooked:
		_recover(reason)
		return
	_fight_cue = ""
	_guide(Step.FIGHT, _t("tut_foul_t") if foul else _t("tut_hooked_t"), _t("tut_fight_b"), _hud._btn_cast, _t("tut_act_fight"), _t("tut_ptr_fight"))


func _fight_updated(state: Dictionary) -> void:
	if not visible or _quiz.visible or RoomManager.local_station_id <= 0:
		return
	var cue := "reel"
	if bool(state.get("can_land", false)):
		cue = "net"
	elif float(state.get("rod_stress_ratio", 0)) >= 0.42 or float(state.get("tension", 0)) >= 0.84:
		cue = "danger"
	elif state.get("phase", "") in ["fish_run", "recovery_burst"]:
		cue = "run"
	elif state.get("phase", "") == "mud_dive":
		cue = "lift"
	elif bool(state.get("tangle_risk", false)):
		cue = "steer"
	if cue == _fight_cue and current_step in [Step.FIGHT, Step.NET]:
		return
	_fight_cue = cue
	match cue:
		"net":
			_guide(Step.NET, _t("tut_net_t"), _t("tut_net_b"), _hud._btn_cast, _t("tut_act_net"), _t("tut_ptr_net"))
		"danger":
			_guide(Step.FIGHT, _t("tut_danger_t"), _t("tut_danger_b"), _hud._drag_slider, _t("tut_act_danger"), _t("tut_ptr_drag"))
		"run":
			_guide(Step.FIGHT, _t("tut_run_t"), _t("tut_run_b"), null, _t("tut_act_run"))
		"lift":
			_guide(Step.FIGHT, _t("tut_lift_t"), _t("tut_lift_b"), _hud._pump_rod_btn, _t("tut_act_lift"), _t("tut_ptr_lift"))
		"steer":
			_guide(Step.FIGHT, _t("tut_steer_t"), _t("tut_steer_b"), null, _t("tut_act_steer"))
		_:
			_guide(Step.FIGHT, _t("tut_pump_t"), _t("tut_pump_b"), _hud._btn_cast, _t("tut_act_fight"), _t("tut_ptr_fight"))


func _event(event: String, payload: Dictionary) -> void:
	if not _mine(String(payload.get("player_id", ""))):
		return
	if event in ["line_snapped", "rod_snapped", "fish_escaped", "bite_missed"]:
		var reason := String(payload.get("reason", ""))
		var code := event if Lessons.help_for(reason).is_empty() else reason
		if not visible:
			if completed and event in ["line_snapped", "rod_snapped"]:
				_maybe_show_incident_lesson(code)
			return
		_last_failure = event
		_recover(code)


func _maybe_show_incident_lesson(code: String) -> void:
	var bucket := "foul_hook" if code == "foul_hook" else ("fish_rejected_bait" if code in ["fish_rejected_bait", "bait_unsuitable_30s"] else ("rod_snapped" if code in ["rod_snapped", "rod_overload_mismatch"] else "line_snapped"))
	if bool(_seen_incidents.get(bucket, false)):
		return
	var lesson := Lessons.help_for(code)
	if lesson.is_empty():
		return
	_mark_incident_seen(bucket)
	_incident_mode = true
	show()
	_quiz.hide()
	_point(null)
	_panel.show()
	if _mode_badge != null:
		_mode_badge.text = "PELAJARAN KEJADIAN  ·  PERTAMA KALI"
	_title.text = String(lesson[0])
	_body.text = String(lesson[1])
	if _action_panel != null and _action_lbl != null:
		_action_panel.visible = true
		_action_lbl.text = "▶ Tips tersimpan juga di menu Panduan (12 Situasi)."
	_progress.visible = false
	_help.visible = false
	_skip.text = "Mengerti"
	var width := 620.0
	_title.custom_minimum_size.x = width - 36.0
	_body.custom_minimum_size.x = width - 36.0
	if _action_lbl != null:
		_action_lbl.custom_minimum_size.x = width - 64.0
	_panel.custom_minimum_size = Vector2(width, 0)
	_panel.offset_left = -width * 0.5
	_panel.offset_right = width * 0.5
	_panel.offset_top = 74
	_panel.offset_bottom = _panel.offset_top + 1
	_panel.size = Vector2(width, 0)
	_panel.call_deferred("reset_size")


func _cleared(pid: String, reason: String) -> void:
	if not visible or not _mine(pid) or reason == "landed":
		return
	if reason != _last_failure:
		_recover(reason)


func _violation(verdict: Dictionary) -> void:
	if visible and String(verdict.get("violation", "")) == "illegal_bait":
		_recover("illegal_bait")


func _recover(code: String) -> void:
	var lesson := Lessons.help_for(code)
	if lesson.is_empty():
		lesson = [_t("tut_retry_t"), _t("tut_retry_b")]
	_guide(Step.BAIT, String(lesson[0]), String(lesson[1]) + _t("tut_tap_umpan"), _hud._btn_umpan, _t("tut_act_retry"), _t("tut_ptr_umpan"))


func _landed(payload: Dictionary) -> void:
	if not _mine(String(payload.get("player_id", ""))):
		return
	_valid = bool(payload.get("is_valid_catch", false)) and String(payload.get("hook_location", "")) == "mouth"
	if not visible:
		if completed and not _valid:
			_maybe_show_incident_lesson("foul_hook")
		return
	if _valid:
		PlayerOnboarding.checkpoint("done")
		_guide(Step.WEIGH, _t("tut_valid_t"), _t("tut_valid_b"), _hud._release_btn, _t("tut_act_weigh"), _t("tut_ptr_release"))
	else:
		_guide(Step.WEIGH, _t("tut_invalid_t"), _t("tut_invalid_b"), _hud._release_btn, _t("tut_act_weigh"), _t("tut_ptr_release"))


func _weigh_closed() -> void:
	if visible and current_step == Step.WEIGH:
		if _valid:
			PlayerOnboarding.checkpoint("done")
			completed = true
			_hud.set_onboarding_enabled(false)
			_stop()
			RoomManager.room_status_message.emit("Tutorial dasar selesai! Latihan 12 Situasi tersedia kapan saja di menu Panduan.")
		else:
			_recover("foul_hook")


func _guide(step: int, heading: String, body: String, target: Control = null,
		action_hint: String = "", pointer_label: String = "") -> void:
	_incident_mode = false
	current_step = step
	_panel.show()
	_progress.visible = true
	if _skip != null:
		_skip.text = _t("tut_btn_skip_tut")
	if _mode_badge != null:
		_mode_badge.text = _t("tut_mode_badge", [step, Step.WEIGH])
	_title.text = heading
	_body.text = body
	if _action_panel != null and _action_lbl != null:
		_action_panel.visible = not action_hint.is_empty()
		_action_lbl.text = action_hint
	_progress.value = step
	_help.visible = step in [Step.BAIT, Step.CAST, Step.SEAT]
	var width := 430.0 if step == Step.MIX else (540.0 if step == Step.WEIGH else 650.0)
	_title.custom_minimum_size.x = width - 36.0
	_body.custom_minimum_size.x = width - 36.0
	if _action_lbl != null:
		_action_lbl.custom_minimum_size.x = width - 64.0
	_panel.custom_minimum_size = Vector2(width, 0)
	# Keep the presets above the bowl clear. The side cards occupy 460 and 368 px.
	var shift := 46.0 if step == Step.MIX else 0.0
	_panel.offset_left = shift - width * 0.5
	_panel.offset_right = shift + width * 0.5
	_panel.offset_top = 448 if step == Step.MIX else 74
	_panel.offset_bottom = _panel.offset_top + 1
	_panel.size = Vector2(width, 0)
	_panel.call_deferred("reset_size")
	_point(target, pointer_label)


func _point(target: Control, pointer_label: String = "") -> void:
	_target = target
	_pulse_t = 0.0
	_ring.hide()
	if _callout != null:
		_callout.hide()
		if _callout_lbl != null:
			_callout_lbl.text = pointer_label
	set_process(target != null)
	if target != null:
		var round_button := target is Widgets.CircularActionButton
		var style := Widgets.make_glass_pill(Color("#ffd16522"), 90 if round_button else 16, GOLD, 4)
		style.shadow_size = 10
		style.shadow_color = Color("#ffcd5588")
		_ring.add_theme_stylebox_override("panel", style)


func _process(delta: float) -> void:
	if not is_instance_valid(_target) or not _target.is_visible_in_tree() or not visible:
		_ring.hide()
		if _callout != null:
			_callout.hide()
		return
	_pulse_t += delta
	var pulse := 0.5 + 0.5 * sin(_pulse_t * 5.2)
	var grow := lerpf(3.0, 9.0, pulse)
	var rect := _target.get_global_rect().grow(grow)
	_ring.global_position = rect.position
	_ring.size = rect.size
	_ring.modulate = Color(1.0, 1.0, 1.0, lerpf(0.70, 1.0, pulse))
	_ring.show()
	if _callout != null and _callout_lbl != null and not _callout_lbl.text.is_empty():
		_callout.reset_size()
		var vp := get_viewport_rect().size
		var csize := _callout.get_combined_minimum_size()
		var bob := sin(_pulse_t * 5.2) * 5.0
		var target_rect := _target.get_global_rect()
		var cx := clampf(target_rect.get_center().x - csize.x * 0.5, 10.0, maxf(10.0, vp.x - csize.x - 10.0))
		var cy := target_rect.position.y - csize.y - 12.0 - bob
		if current_step == Step.MIX:
			_panel.position.y = maxf(70.0, minf(448.0, vp.y - _panel.size.y - 16.0))
			cy = minf(vp.y - csize.y - 8.0, _bait._pasang_btn.get_global_rect().end.y + 14.0 + bob)
		elif cy < 12.0:
			cy = target_rect.end.y + 12.0 + bob
		_callout.global_position = Vector2(cx, cy)
		_callout.show()


func blocks_gameplay() -> bool:
	return visible and _quiz.visible


func _open_help() -> void:
	_show_quiz(false, 0)


func _show_quiz(graduating: bool, index: int) -> void:
	_graduating = graduating
	current_step = Step.REVIEW
	_index = clampi(index, 0, Lessons.CASES.size() - 1)
	_point(null)
	_panel.hide()
	_quiz.show()
	_present_case()


func _present_case() -> void:
	var lesson: Dictionary = Lessons.get_case(_index)
	_back.text = _t("tut_btn_skip_play") if _graduating else _t("tut_btn_back")
	_count.text = _t("tut_quiz_count", [_index + 1, Lessons.CASES.size()])
	_topic.text = String(lesson["title"])
	_question.text = String(lesson["question"])
	_feedback.text = _t("tut_quiz_prompt_opt") if _graduating else _t("tut_quiz_prompt")
	_feedback.modulate = Color.WHITE
	var opts := [String(lesson["opt_a"]), String(lesson["opt_b"])]
	for i in 2:
		_answers[i].disabled = false
		_answers[i].text = ("A    " if i == 0 else "B    ") + opts[i]
		_answers[i].modulate = Color.WHITE
	_next.text = _t("tut_btn_finish") if _index == Lessons.CASES.size() - 1 else _t("tut_btn_next_case")
	_next.disabled = true


func _answer(n: int) -> void:
	var lesson: Dictionary = Lessons.get_case(_index)
	if n != int(lesson["correct"]):
		_answers[n].modulate = Color("#ff997d")
		_feedback.text = _t("tut_quiz_wrong", [String(lesson["explanation"])])
		return
	_answers[n].modulate = MINT
	for button in _answers:
		button.disabled = true
	_feedback.text = _t("tut_quiz_right", [String(lesson["explanation"])])
	_next.disabled = false


func _next_case() -> void:
	if _next.disabled:
		return
	_index += 1
	if _index < Lessons.CASES.size():
		if _graduating:
			PlayerOnboarding.checkpoint("review", _index)
		_present_case()
	elif _graduating:
		PlayerOnboarding.checkpoint("done")
		completed = true
		_hud.set_onboarding_enabled(false)
		_stop()
		RoomManager.room_status_message.emit(_t("tut_done_toast"))
	else:
		_back_from_quiz()


func _back_from_quiz() -> void:
	if _graduating:
		dismiss_and_mark_done()
	elif completed:
		_stop()
	else:
		_quiz.hide()
		_sync_phase()
