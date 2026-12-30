extends PanelContainer
class_name DuelScoreBanner
## Sleek Top-Center Head-to-Head VS Banner for 1v1 Duel rooms (duel_1v1).
## Shows You vs Opponent heaviest valid catch, live balance bar, and intense countdown timer.

const Widgets := preload("res://scripts/ui/PremiumWidgets.gd")

var _my_name_lbl: Label
var _my_score_lbl: Label
var _opp_name_lbl: Label
var _opp_score_lbl: Label
var _timer_lbl: Label
var _vs_badge: PanelContainer
var _bar_me: ColorRect
var _bar_opp: ColorRect
var _lead_state: int = 0 # -1 losing, 0 tied, +1 leading
var _slide_tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := Widgets.make_glass_pill(Color(0.05, 0.09, 0.14, 0.94), 18, Color(0.98, 0.78, 0.24, 0.82), 2)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 8
	add_theme_stylebox_override("panel", sb)
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	offset_left = -225
	offset_right = 225
	offset_top = 10
	offset_bottom = 74
	z_index = 45
	visible = false

	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 5)
	add_child(vb)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	vb.add_child(row)

	# Left: Local player
	var left_v := VBoxContainer.new()
	left_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_v.add_theme_constant_override("separation", 0)
	row.add_child(left_v)

	_my_name_lbl = Label.new()
	_my_name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_my_name_lbl.add_theme_font_size_override("font_size", 11)
	_my_name_lbl.modulate = Color(0.45, 0.96, 0.72)
	_my_name_lbl.clip_text = true
	left_v.add_child(_my_name_lbl)

	_my_score_lbl = Label.new()
	_my_score_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_my_score_lbl.add_theme_font_size_override("font_size", 18)
	_my_score_lbl.modulate = Color.WHITE
	_my_score_lbl.text = "0,00 kg"
	left_v.add_child(_my_score_lbl)

	# Center: VS + Timer
	_vs_badge = PanelContainer.new()
	_vs_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vs_badge.custom_minimum_size = Vector2(96, 40)
	_vs_badge.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.22, 0.14, 0.04, 0.96), 12, Color(1.0, 0.84, 0.24, 0.92), 1))
	row.add_child(_vs_badge)

	var cv := VBoxContainer.new()
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.alignment = BoxContainer.ALIGNMENT_CENTER
	cv.add_theme_constant_override("separation", 0)
	_vs_badge.add_child(cv)

	var vs_l := Label.new()
	vs_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vs_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vs_l.add_theme_font_size_override("font_size", 10)
	vs_l.modulate = Color(1.0, 0.88, 0.36)
	vs_l.text = "DUEL 1v1"
	cv.add_child(vs_l)

	_timer_lbl = Label.new()
	_timer_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_lbl.add_theme_font_size_override("font_size", 15)
	_timer_lbl.modulate = Color.WHITE
	_timer_lbl.text = "03:00"
	cv.add_child(_timer_lbl)

	# Right: Opponent
	var right_v := VBoxContainer.new()
	right_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_v.add_theme_constant_override("separation", 0)
	row.add_child(right_v)

	_opp_name_lbl = Label.new()
	_opp_name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_opp_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_opp_name_lbl.add_theme_font_size_override("font_size", 11)
	_opp_name_lbl.modulate = Color(1.0, 0.56, 0.44)
	_opp_name_lbl.clip_text = true
	right_v.add_child(_opp_name_lbl)

	_opp_score_lbl = Label.new()
	_opp_score_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_opp_score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_opp_score_lbl.add_theme_font_size_override("font_size", 18)
	_opp_score_lbl.modulate = Color.WHITE
	_opp_score_lbl.text = "0,00 kg"
	right_v.add_child(_opp_score_lbl)

	# Slim comparison progress bar
	var bar_track := Control.new()
	bar_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_track.custom_minimum_size = Vector2(0, 6)
	vb.add_child(bar_track)

	_bar_me = ColorRect.new()
	_bar_me.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_me.anchor_left = 0.0
	_bar_me.anchor_right = 0.5
	_bar_me.anchor_top = 0.0
	_bar_me.anchor_bottom = 1.0
	_bar_me.color = Color(0.20, 0.88, 0.56, 0.92)
	bar_track.add_child(_bar_me)

	_bar_opp = ColorRect.new()
	_bar_opp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_opp.anchor_left = 0.5
	_bar_opp.anchor_right = 1.0
	_bar_opp.anchor_top = 0.0
	_bar_opp.anchor_bottom = 1.0
	_bar_opp.color = Color(0.95, 0.34, 0.24, 0.90)
	bar_track.add_child(_bar_opp)


func set_duel_active(active: bool) -> void:
	if visible == active:
		return
	visible = active
	if active and DisplayServer.get_name() != "headless":
		if _slide_tween != null and _slide_tween.is_running():
			_slide_tween.kill()
		modulate.a = 0.0
		offset_top = -36
		offset_bottom = 28
		_slide_tween = create_tween().set_parallel(true)
		_slide_tween.tween_property(self, "modulate:a", 1.0, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_slide_tween.tween_property(self, "offset_top", 10.0, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_slide_tween.tween_property(self, "offset_bottom", 74.0, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func update_timer(remaining_sec: int) -> void:
	var sec := maxi(0, remaining_sec)
	_timer_lbl.text = "%02d:%02d" % [int(sec / 60), sec % 60]
	var urgent := sec > 0 and sec <= 30
	_timer_lbl.modulate = Color(1.0, 0.36, 0.32) if urgent else Color.WHITE
	if _vs_badge != null:
		var bg := Color(0.45, 0.08, 0.10, 0.96) if urgent else Color(0.22, 0.14, 0.04, 0.96)
		var bd := Color(1.0, 0.38, 0.34, 0.96) if urgent else Color(1.0, 0.84, 0.24, 0.92)
		_vs_badge.add_theme_stylebox_override("panel", Widgets.make_glass_pill(bg, 12, bd, 1))


func update_scores(entries: Array) -> void:
	var my_id := AuthenticationManager.player_id if AuthenticationManager != null else ""
	var my_name := AuthenticationManager.display_name if AuthenticationManager != null and not AuthenticationManager.display_name.is_empty() else (LocalizationManager.t("lapak_you_tag") if LocalizationManager != null else "Kamu")
	var my_kg := 0.0
	var opp_name := LocalizationManager.t("duel_waiting_opp") if LocalizationManager != null else "Menunggu lawan..."
	var opp_kg := 0.0

	# Check remote players if opponent hasn't caught a fish yet
	if RoomManager != null:
		for pid in RoomManager._remote_players.keys():
			if String(pid) != my_id:
				var rp = RoomManager._remote_players[pid]
				if is_instance_valid(rp):
					opp_name = String(rp.display_name)
					break

	for item in entries:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = item
		var pid := String(e.get("player_id", e.get("user_id", "")))
		var best := float(e.get("best_fish_kg", e.get("heaviest_kg", 0.0)))
		if pid == my_id:
			my_kg = best
		elif not pid.is_empty():
			opp_name = String(e.get("display_name", opp_name))
			opp_kg = best

	_my_name_lbl.text = my_name
	_opp_name_lbl.text = opp_name
	_my_score_lbl.text = LocalizationManager.format_weight_kg(my_kg, false) if LocalizationManager != null else ("%.2f kg" % my_kg).replace(".", ",")
	_opp_score_lbl.text = LocalizationManager.format_weight_kg(opp_kg, false) if LocalizationManager != null else ("%.2f kg" % opp_kg).replace(".", ",")

	var total := my_kg + opp_kg
	var ratio := 0.5 if total <= 0.001 else clampf(my_kg / total, 0.12, 0.88)
	_bar_me.anchor_right = ratio
	_bar_opp.anchor_left = ratio

	var next_lead := 1 if my_kg > opp_kg + 0.001 else (-1 if opp_kg > my_kg + 0.001 else 0)
	if next_lead != _lead_state:
		_lead_state = next_lead
		_my_score_lbl.modulate = Color(0.42, 1.0, 0.72) if next_lead > 0 else Color.WHITE
		_opp_score_lbl.modulate = Color(1.0, 0.56, 0.44) if next_lead < 0 else Color.WHITE
