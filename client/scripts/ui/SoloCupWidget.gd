extends PanelContainer
class_name SoloCupWidget
## Optional Singleplayer-only 8-minute Galatama Solo Cup against clearly-labeled [AI] anglers.
## - NEVER runs in Online Multiplayer rooms (strictly preserves zero-fake-bots online guarantee).
## - Features persistent final standings card with exact kg margin, best catch, recipe used, and Play Again (#10).
## - Features live pond presence: AI lapak water splashes, fighting/escaped/foul-hook commentary, and weigh-ins (#11).

const Widgets = preload("res://scripts/ui/PremiumWidgets.gd")

const AI_ROSTER := [
	{"id": "ai_asep", "name": "[AI] Mang Asep", "lapak": 4, "skill": 0.92},
	{"id": "ai_budi", "name": "[AI] Mas Budi", "lapak": 19, "skill": 1.00},
	{"id": "ai_eko", "name": "[AI] Kang Eko", "lapak": 28, "skill": 1.06},
	{"id": "ai_roni", "name": "[AI] Bang Roni", "lapak": 37, "skill": 0.96},
	{"id": "ai_hendra", "name": "[AI] Pak Hendra", "lapak": 44, "skill": 1.03},
]

const CUP_DURATION_SEC := 480.0 # 8 minutes

var is_active := false
var _remaining_sec := 0.0
var _ai_tick_cd := 0.0
var _standings: Dictionary = {} # participant_id -> {name, best_kg, total_kg, count, is_player, lapak, best_species, best_recipe}
var _fishing_ctrl: Node = null
var _leader_id := ""
var _live_event_line := ""
var _cup_ticket := 0

var _title_lbl: Label
var _rows_lbl: Label
var _event_lbl: Label
var _action_btn: Button
var _stop_btn: Button

var _results_layer: CanvasLayer
var _results_backdrop: ColorRect
var _res_title_lbl: Label
var _res_margin_lbl: Label
var _res_rows_lbl: Label
var _res_player_lbl: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.06, 0.12, 0.17, 0.90), 14, Color(0.98, 0.80, 0.28, 0.62), 1))
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	offset_left = 16
	offset_top = 122
	offset_right = 286
	offset_bottom = 232
	visible = false

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	add_child(vb)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	vb.add_child(hdr)

	_title_lbl = Label.new()
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.add_theme_font_size_override("font_size", 13)
	_title_lbl.modulate = Color(1.0, 0.86, 0.34)
	_title_lbl.text = "★ LOMBA SOLO [AI]"
	hdr.add_child(_title_lbl)

	_stop_btn = Button.new()
	_stop_btn.text = "✕"
	_stop_btn.custom_minimum_size = Vector2(26, 24)
	_stop_btn.add_theme_font_size_override("font_size", 12)
	_stop_btn.pressed.connect(stop_cup)
	_stop_btn.visible = false
	hdr.add_child(_stop_btn)

	_rows_lbl = Label.new()
	_rows_lbl.add_theme_font_size_override("font_size", 12)
	_rows_lbl.modulate = Color(0.90, 0.96, 0.99)
	_rows_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rows_lbl.text = "Tantang 5 pemancing [AI] dalam lomba 8 menit Induk Terberat!"
	vb.add_child(_rows_lbl)

	_event_lbl = Label.new()
	_event_lbl.add_theme_font_size_override("font_size", 11)
	_event_lbl.modulate = Color(0.64, 0.96, 0.84)
	_event_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_event_lbl.visible = false
	vb.add_child(_event_lbl)

	_action_btn = Button.new()
	_action_btn.text = "★ Mulai Lomba Solo [AI]"
	_action_btn.custom_minimum_size = Vector2(0, 32)
	_action_btn.add_theme_font_size_override("font_size", 12)
	_action_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.14, 0.42, 0.32, 0.95), 10, Color(0.45, 0.96, 0.72, 0.80), 1))
	_action_btn.pressed.connect(start_cup)
	vb.add_child(_action_btn)

	_build_results_modal()

	RoomManager.room_joined.connect(_on_room_changed)
	RoomManager.room_left.connect(func(_r): stop_cup(); close_results(); visible = false)


func _build_results_modal() -> void:
	_results_layer = CanvasLayer.new()
	_results_layer.layer = 95
	add_child(_results_layer)

	_results_backdrop = ColorRect.new()
	_results_backdrop.color = Color(0.0, 0.06, 0.09, 0.78)
	_results_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_results_backdrop.visible = false
	_results_layer.add_child(_results_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_results_backdrop.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(560, 0)
	var sb := Widgets.make_glass_pill(Color(0.05, 0.13, 0.18, 0.98), 20, Color(0.98, 0.82, 0.30, 0.90), 2)
	sb.set_content_margin_all(22)
	card.add_theme_stylebox_override("panel", sb)
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	_res_title_lbl = Label.new()
	_res_title_lbl.add_theme_font_size_override("font_size", 22)
	_res_title_lbl.modulate = Color(1.0, 0.86, 0.34)
	_res_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_res_title_lbl)

	_res_margin_lbl = Label.new()
	_res_margin_lbl.add_theme_font_size_override("font_size", 16)
	_res_margin_lbl.modulate = Color(0.56, 0.98, 0.80)
	_res_margin_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_res_margin_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_res_margin_lbl)

	var tbl_box := PanelContainer.new()
	var tsb := Widgets.make_glass_pill(Color(0.08, 0.17, 0.22, 0.94), 12, Color(0.45, 0.82, 0.90, 0.35), 1)
	tsb.set_content_margin_all(12)
	tbl_box.add_theme_stylebox_override("panel", tsb)
	vb.add_child(tbl_box)

	_res_rows_lbl = Label.new()
	_res_rows_lbl.add_theme_font_size_override("font_size", 14)
	_res_rows_lbl.modulate = Color(0.93, 0.97, 1.0)
	tbl_box.add_child(_res_rows_lbl)

	var sum_box := PanelContainer.new()
	var ssb := Widgets.make_glass_pill(Color(0.09, 0.22, 0.20, 0.92), 12, Color(0.42, 0.94, 0.72, 0.60), 1)
	ssb.set_content_margin_all(12)
	sum_box.add_theme_stylebox_override("panel", ssb)
	vb.add_child(sum_box)

	_res_player_lbl = Label.new()
	_res_player_lbl.add_theme_font_size_override("font_size", 14)
	_res_player_lbl.modulate = Color(0.84, 1.0, 0.92)
	_res_player_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sum_box.add_child(_res_player_lbl)

	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 12)
	vb.add_child(btns)

	var again_btn := Button.new()
	again_btn.text = "★ Main Lagi"
	again_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	again_btn.custom_minimum_size = Vector2(0, 48)
	again_btn.add_theme_font_size_override("font_size", 16)
	again_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.14, 0.46, 0.34, 0.98), 12, Color(0.48, 0.98, 0.76, 0.92), 2))
	again_btn.pressed.connect(func():
		close_results()
		start_cup()
	)
	btns.add_child(again_btn)

	var close_btn := Button.new()
	close_btn.text = "Tutup"
	close_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	close_btn.custom_minimum_size = Vector2(0, 48)
	close_btn.add_theme_font_size_override("font_size", 16)
	close_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.14, 0.22, 0.30, 0.95), 12, Color(0.65, 0.80, 0.92, 0.50), 1))
	close_btn.pressed.connect(close_results)
	btns.add_child(close_btn)


func is_results_open() -> bool:
	return _results_backdrop != null and _results_backdrop.visible


func close_results() -> void:
	if _results_backdrop != null:
		_results_backdrop.visible = false


func bind_fishing_controller(p_fishing: Node) -> void:
	_fishing_ctrl = p_fishing
	if _fishing_ctrl != null and _fishing_ctrl.has_signal("landing_completed"):
		if not _fishing_ctrl.landing_completed.is_connected(_on_player_landed):
			_fishing_ctrl.landing_completed.connect(_on_player_landed)


func _on_room_changed(_info: Dictionary) -> void:
	if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
		visible = true
		if not is_active:
			_refresh_idle_ui()
	else:
		stop_cup()
		close_results()
		visible = false


func _refresh_idle_ui() -> void:
	_title_lbl.text = "★ LOMBA SOLO [AI]"
	_rows_lbl.text = "Lomba 8 menit vs 5 peserta [AI] (Induk Terberat)."
	_event_lbl.visible = false
	_action_btn.visible = true
	_stop_btn.visible = false
	reset_size()


func start_cup() -> void:
	if RoomManager.current_mode != RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
		return
	close_results()
	_cup_ticket += 1
	is_active = true
	visible = true
	_remaining_sec = CUP_DURATION_SEC
	_ai_tick_cd = randf_range(7.0, 12.0)
	_leader_id = ""
	_live_event_line = "Peserta [AI] sudah melempar di Lapak #4, #19, #28, #37, #44."
	_standings.clear()
	_standings["player"] = {
		"name": "Kamu",
		"best_kg": 0.0,
		"total_kg": 0.0,
		"count": 0,
		"is_player": true,
		"lapak": RoomManager.local_station_id,
		"best_species": "-",
		"best_recipe": "-",
	}
	for bot in AI_ROSTER:
		_standings[String(bot["id"])] = {
			"name": String(bot["name"]),
			"best_kg": 0.0,
			"total_kg": 0.0,
			"count": 0,
			"is_player": false,
			"skill": float(bot["skill"]),
			"lapak": int(bot["lapak"]),
			"best_species": "-",
			"best_recipe": "-",
		}
	_action_btn.visible = false
	_stop_btn.visible = true
	_event_lbl.visible = true
	_event_lbl.text = _live_event_line
	AudioManager.play_toa_announcement()
	RoomManager.room_status_message.emit("[LOMBA SOLO AI] Ronde 8 menit dimulai! Naikkan Indukan terberat sah di mulut!")
	_refresh_board_ui()


func stop_cup() -> void:
	_cup_ticket += 1
	is_active = false
	_remaining_sec = 0.0
	if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
		_refresh_idle_ui()


func _process(delta: float) -> void:
	if not is_active:
		return
	if RoomManager.current_mode != RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
		stop_cup()
		return
	_remaining_sec = maxf(0.0, _remaining_sec - delta)
	_ai_tick_cd -= delta
	if _ai_tick_cd <= 0.0:
		_ai_tick_cd = randf_range(14.0, 24.0)
		_trigger_ai_pond_event()
	_refresh_board_ui()
	if _remaining_sec <= 0.0:
		_finish_cup()


func _ai_water_spot(lapak_id: int) -> Vector3:
	var st_pos := RoomManager.get_station_world_position(lapak_id)
	var st_yaw := RoomManager.get_station_yaw(lapak_id)
	var dist := randf_range(7.5, 13.5)
	var spot := st_pos + Vector3(randf_range(-1.4, 1.4), 0.0, dist).rotated(Vector3.UP, st_yaw)
	spot.x = clampf(spot.x, -26.0, 26.0)
	spot.z = clampf(spot.z, -10.5, 10.5)
	spot.y = 0.0
	return spot


func _trigger_ai_pond_event() -> void:
	var bot: Dictionary = AI_ROSTER[randi() % AI_ROSTER.size()]
	var bid := String(bot["id"])
	var lapak := int(bot["lapak"])
	var bname := String(bot["name"])
	var spot := _ai_water_spot(lapak)

	# Stage 1: Visible strike splash on the pond right in front of the AI's lapak (#11)!
	if RoomManager._arena_node != null:
		if RoomManager._arena_node.has_method("register_water_splash"):
			RoomManager._arena_node.register_water_splash(spot, 1.15)
		if RoomManager._arena_node.get("fish_visuals") != null:
			RoomManager._arena_node.fish_visuals.trigger_water_splash(spot, 1.05)
	AudioManager.play_bobber_splash(16.0, true)
	_live_event_line = "● Lapak #%d · %s strike! Pelampung disambar!" % [lapak, bname]
	_event_lbl.text = _live_event_line

	var ticket := _cup_ticket
	get_tree().create_timer(2.2, false).timeout.connect(func():
		if ticket != _cup_ticket or not is_active:
			return
		_resolve_ai_pond_event(bid, lapak, bname, spot)
	)


func _resolve_ai_pond_event(bid: String, lapak: int, bname: String, spot: Vector3) -> void:
	var rec: Dictionary = _standings.get(bid, {})
	if rec.is_empty():
		return
	var outcome_roll := randf()
	if outcome_roll < 0.14:
		_live_event_line = "● Lapak #%d · %s mocel saat mendekati serokan!" % [lapak, bname]
		_event_lbl.text = _live_event_line
		return
	if outcome_roll < 0.22:
		_live_event_line = "● Lapak #%d · %s foul-hook (kail di badan, 0 poin)." % [lapak, bname]
		_event_lbl.text = _live_event_line
		return

	var babon_th := float(RoomManager.active_pond_rules.get("babon_threshold_kg", 5.5))
	var skill := float(rec.get("skill", 1.0))
	var roll := randf()
	var wt := 0.0
	if roll < 0.16:
		wt = snappedf(randf_range(babon_th * 0.96, babon_th * 1.36) * skill, 0.01)
	elif roll < 0.58:
		wt = snappedf(randf_range(3.0, babon_th * 0.95) * skill, 0.01)
	else:
		wt = snappedf(randf_range(1.6, 3.2), 0.01)

	if RoomManager._arena_node != null and RoomManager._arena_node.has_method("register_water_splash"):
		var bank_spot := RoomManager.get_station_world_position(lapak) + Vector3(0.0, 0.0, 2.0).rotated(Vector3.UP, RoomManager.get_station_yaw(lapak))
		RoomManager._arena_node.register_water_splash(bank_spot, 1.0)
	AudioManager.play_net_land(true)

	rec["count"] = int(rec.get("count", 0)) + 1
	rec["total_kg"] = float(rec.get("total_kg", 0.0)) + wt
	if wt > float(rec.get("best_kg", 0.0)):
		rec["best_kg"] = wt
	_standings[bid] = rec
	_live_event_line = "● Panitia timbang %s (#%d): %s SAH" % [bname, lapak, _fmt_kg(wt)]
	_event_lbl.text = _live_event_line
	_check_leader_announcement(bid, wt, lapak)
	_refresh_board_ui()


func _on_player_landed(payload: Dictionary) -> void:
	if not is_active or RoomManager.current_mode != RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
		return
	if not bool(payload.get("is_valid_catch", false)):
		_live_event_line = "● Tangkapanmu foul-hook — tidak masuk skor lomba."
		_event_lbl.text = _live_event_line
		return
	var wt := float(payload.get("weight_kg", 0.0))
	var rec: Dictionary = _standings.get("player", {})
	if rec.is_empty():
		return
	rec["count"] = int(rec.get("count", 0)) + 1
	rec["total_kg"] = float(rec.get("total_kg", 0.0)) + wt
	if wt > float(rec.get("best_kg", 0.0)):
		rec["best_kg"] = wt
		rec["best_species"] = String(payload.get("species_name", "Ikan"))
		var b_lbl := String(_fishing_ctrl.current_bait_label) if _fishing_ctrl != null else ""
		if b_lbl.is_empty() or b_lbl == "Belum Dipasang":
			b_lbl = "Pelet Standar"
		rec["best_recipe"] = b_lbl
	_standings["player"] = rec
	_live_event_line = "● Panitia timbang Kamu: %s SAH di mulut!" % _fmt_kg(wt)
	_event_lbl.text = _live_event_line
	_check_leader_announcement("player", wt, RoomManager.local_station_id)
	_refresh_board_ui()


func _fmt_kg(wt: float) -> String:
	return ("%.2f kg" % wt).replace(".", ",")


func _sorted_entries() -> Array[Dictionary]:
	var arr: Array[Dictionary] = []
	for k in _standings.keys():
		var d: Dictionary = _standings[k].duplicate()
		d["id"] = k
		arr.append(d)
	arr.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ba := float(a.get("best_kg", 0.0))
		var bb := float(b.get("best_kg", 0.0))
		if absf(ba - bb) > 0.005:
			return ba > bb
		return float(a.get("total_kg", 0.0)) > float(b.get("total_kg", 0.0))
	)
	return arr


func _check_leader_announcement(catcher_id: String, wt: float, lapak: int) -> void:
	var sorted := _sorted_entries()
	if sorted.is_empty():
		return
	var top := sorted[0]
	var top_id := String(top.get("id", ""))
	if top_id == catcher_id and float(top.get("best_kg", 0.0)) > 0.0:
		if top_id != _leader_id or wt >= float(top.get("best_kg", 0.0)) - 0.001:
			_leader_id = top_id
			AudioManager.play_toa_announcement()
			if top_id == "player":
				if RoomManager._arena_node != null and RoomManager._arena_node.has_method("trigger_staff_babon_applause"):
					RoomManager._arena_node.trigger_staff_babon_applause()
				RoomManager.room_status_message.emit("[TOA PANITIA] KAMU MEMIMPIN #1 (Lapak #%d) dengan Induk %s!" % [lapak, _fmt_kg(wt)])
			else:
				RoomManager.room_status_message.emit("[TOA PANITIA] %s (Lapak #%d) mengambil alih #1 (%s)!" % [String(top.get("name", "[AI]")), lapak, _fmt_kg(wt)])


func _refresh_board_ui() -> void:
	var rem_i := int(ceil(_remaining_sec))
	_title_lbl.text = "★ LOMBA SOLO [AI]  %02d:%02d" % [rem_i / 60, rem_i % 60]
	var sorted := _sorted_entries()
	var lines: Array[String] = []
	var player_rank := 0
	for i in range(sorted.size()):
		if bool(sorted[i].get("is_player", false)):
			player_rank = i + 1
		if i < 3:
			var e := sorted[i]
			var bw := float(e.get("best_kg", 0.0))
			lines.append("#%d %s · %s" % [i + 1, String(e.get("name", "")), _fmt_kg(bw)])
	if player_rank > 3:
		var pr: Dictionary = _standings.get("player", {})
		lines.append("#%d Kamu · %s" % [player_rank, _fmt_kg(float(pr.get("best_kg", 0.0)))])
	_rows_lbl.text = "\n".join(lines)
	reset_size()


func _finish_cup() -> void:
	_cup_ticket += 1
	var sorted := _sorted_entries()
	var player_rank := 1
	var player_rec: Dictionary = _standings.get("player", {})
	var player_best := float(player_rec.get("best_kg", 0.0))
	for i in range(sorted.size()):
		if bool(sorted[i].get("is_player", false)):
			player_rank = i + 1
			break
	is_active = false
	AudioManager.play_toa_announcement()

	# Populate persistent Final Results Modal (#10)
	if player_rank == 1 and player_best > 0.0:
		AudioManager.play_weigh_verdict(true, true)
		HapticManager.fish_caught(true)
		if RoomManager._arena_node != null and RoomManager._arena_node.has_method("trigger_staff_babon_applause"):
			RoomManager._arena_node.trigger_staff_babon_applause()
		_res_title_lbl.text = "★ JUARA 1 LOMBA SOLO [AI]!"
		var runner_kg := float(sorted[1].get("best_kg", 0.0)) if sorted.size() > 1 else 0.0
		var lead := maxf(0.0, player_best - runner_kg)
		_res_margin_lbl.text = "Unggul +%s dari peringkat #2 (%s)!" % [_fmt_kg(lead), String(sorted[1].get("name", "[AI]")) if sorted.size() > 1 else "-"]
	else:
		_res_title_lbl.text = "HASIL AKHIR LOMBA SOLO · PERINGKAT #%d" % player_rank
		var champ_name := String(sorted[0].get("name", "[AI]")) if not sorted.is_empty() else "[AI]"
		var champ_kg := float(sorted[0].get("best_kg", 0.0)) if not sorted.is_empty() else 0.0
		var gap := maxf(0.0, champ_kg - player_best)
		_res_margin_lbl.text = "Kalah %s dari juara #1 (%s · %s) — target ronde berikutnya!" % [_fmt_kg(gap), champ_name, _fmt_kg(champ_kg)]

	var table_lines: Array[String] = []
	for i in range(sorted.size()):
		var e := sorted[i]
		var tag := " (KAMU)" if bool(e.get("is_player", false)) else (" · Lapak #%d" % int(e.get("lapak", 0)))
		table_lines.append("#%d  %s%s  —  Induk %s  (%d ekor)" % [
			i + 1,
			String(e.get("name", "")),
			tag,
			_fmt_kg(float(e.get("best_kg", 0.0))),
			int(e.get("count", 0)),
		])
	_res_rows_lbl.text = "\n".join(table_lines)

	var best_sp := String(player_rec.get("best_species", "-"))
	var best_rec := String(player_rec.get("best_recipe", "-"))
	if player_best > 0.0:
		_res_player_lbl.text = "Tangkapan Terbaikmu: %s (%s)\nResep yang Dipakai: %s" % [best_sp, _fmt_kg(player_best), best_rec]
	else:
		_res_player_lbl.text = "Belum ada tangkapan sah di mulut pada ronde ini.\nCoba racik umpan sesuai kolam dan tekan Main Lagi!"

	_results_backdrop.visible = true
	_refresh_idle_ui()
