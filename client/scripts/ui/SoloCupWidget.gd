extends PanelContainer
class_name SoloCupWidget
## Optional Singleplayer-only 8-minute Galatama Solo Cup against clearly-labeled [AI] anglers.
## NEVER runs in Online Multiplayer rooms (strictly preserves zero-fake-bots online guarantee).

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
var _standings: Dictionary = {} # participant_id -> {name, best_kg, total_kg, count, is_player}
var _fishing_ctrl: Node = null
var _leader_id := ""

var _title_lbl: Label
var _rows_lbl: Label
var _action_btn: Button
var _stop_btn: Button


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.06, 0.12, 0.17, 0.90), 14, Color(0.98, 0.80, 0.28, 0.62), 1))
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	offset_left = 16
	offset_top = 122
	offset_right = 278
	offset_bottom = 224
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
	_title_lbl.text = "🏆 LOMBA SOLO [AI]"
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

	_action_btn = Button.new()
	_action_btn.text = "🏆 Mulai Lomba Solo [AI]"
	_action_btn.custom_minimum_size = Vector2(0, 32)
	_action_btn.add_theme_font_size_override("font_size", 12)
	_action_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.14, 0.42, 0.32, 0.95), 10, Color(0.45, 0.96, 0.72, 0.80), 1))
	_action_btn.pressed.connect(start_cup)
	vb.add_child(_action_btn)

	RoomManager.room_joined.connect(_on_room_changed)
	RoomManager.room_left.connect(func(_r): stop_cup(); visible = false)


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
		visible = false


func _refresh_idle_ui() -> void:
	_title_lbl.text = "🏆 LOMBA SOLO [AI]"
	_rows_lbl.text = "Lomba 8 menit vs 5 peserta [AI] (Induk Terberat)."
	_action_btn.visible = true
	_stop_btn.visible = false
	reset_size()


func start_cup() -> void:
	if RoomManager.current_mode != RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
		return
	is_active = true
	visible = true
	_remaining_sec = CUP_DURATION_SEC
	_ai_tick_cd = randf_range(9.0, 16.0)
	_leader_id = ""
	_standings.clear()
	_standings["player"] = {
		"name": "Kamu",
		"best_kg": 0.0,
		"total_kg": 0.0,
		"count": 0,
		"is_player": true,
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
		}
	_action_btn.visible = false
	_stop_btn.visible = true
	AudioManager.play_toa_announcement()
	RoomManager.room_status_message.emit("🏆 [LOMBA SOLO AI] Ronde 8 menit dimulai! Naikkan Indukan terberat sah di mulut!")
	_refresh_board_ui()


func stop_cup() -> void:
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
		_ai_tick_cd = randf_range(16.0, 28.0)
		_simulate_ai_catch()
	_refresh_board_ui()
	if _remaining_sec <= 0.0:
		_finish_cup()


func _simulate_ai_catch() -> void:
	var bot: Dictionary = AI_ROSTER[randi() % AI_ROSTER.size()]
	var bid := String(bot["id"])
	var rec: Dictionary = _standings.get(bid, {})
	if rec.is_empty():
		return
	var babon_th := float(RoomManager.active_pond_rules.get("babon_threshold_kg", 5.5))
	var skill := float(rec.get("skill", 1.0))
	var roll := randf()
	var wt := 0.0
	if roll < 0.14:
		wt = snappedf(randf_range(babon_th * 0.98, babon_th * 1.38) * skill, 0.01)
	elif roll < 0.55:
		wt = snappedf(randf_range(3.0, babon_th * 0.96) * skill, 0.01)
	else:
		wt = snappedf(randf_range(1.6, 3.2), 0.01)
	rec["count"] = int(rec.get("count", 0)) + 1
	rec["total_kg"] = float(rec.get("total_kg", 0.0)) + wt
	if wt > float(rec.get("best_kg", 0.0)):
		rec["best_kg"] = wt
	_standings[bid] = rec
	_check_leader_announcement(bid, wt)


func _on_player_landed(payload: Dictionary) -> void:
	if not is_active or RoomManager.current_mode != RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
		return
	if not bool(payload.get("is_valid_catch", false)):
		return
	var wt := float(payload.get("weight_kg", 0.0))
	var rec: Dictionary = _standings.get("player", {})
	if rec.is_empty():
		return
	rec["count"] = int(rec.get("count", 0)) + 1
	rec["total_kg"] = float(rec.get("total_kg", 0.0)) + wt
	if wt > float(rec.get("best_kg", 0.0)):
		rec["best_kg"] = wt
	_standings["player"] = rec
	_check_leader_announcement("player", wt)
	_refresh_board_ui()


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


func _check_leader_announcement(catcher_id: String, wt: float) -> void:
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
				RoomManager.room_status_message.emit("📢 [LOMBA SOLO] KAMU MEMIMPIN #1 dengan Induk %.2f kg!" % wt)
			else:
				RoomManager.room_status_message.emit("📢 [LOMBA SOLO] %s mengambil alih #1 (%.2f kg)!" % [String(top.get("name", "[AI]")), wt])


func _refresh_board_ui() -> void:
	var rem_i := int(ceil(_remaining_sec))
	_title_lbl.text = "🏆 LOMBA SOLO [AI]  %02d:%02d" % [rem_i / 60, rem_i % 60]
	var sorted := _sorted_entries()
	var lines: Array[String] = []
	var player_rank := 0
	for i in range(sorted.size()):
		if bool(sorted[i].get("is_player", false)):
			player_rank = i + 1
		if i < 3:
			var e := sorted[i]
			var bw := float(e.get("best_kg", 0.0))
			var medal := "🥇" if i == 0 else ("🥈" if i == 1 else "🥉")
			lines.append("%s %s · %.2f kg" % [medal, String(e.get("name", "")), bw])
	if player_rank > 3:
		var pr: Dictionary = _standings.get("player", {})
		lines.append("#%d Kamu · %.2f kg" % [player_rank, float(pr.get("best_kg", 0.0))])
	_rows_lbl.text = "\n".join(lines)
	reset_size()


func _finish_cup() -> void:
	var sorted := _sorted_entries()
	var player_rank := 1
	var player_best := 0.0
	for i in range(sorted.size()):
		if bool(sorted[i].get("is_player", false)):
			player_rank = i + 1
			player_best = float(sorted[i].get("best_kg", 0.0))
			break
	is_active = false
	AudioManager.play_toa_announcement()
	if player_rank == 1 and player_best > 0.0:
		AudioManager.play_weigh_verdict(true, true)
		HapticManager.fish_caught(true)
		if RoomManager._arena_node != null and RoomManager._arena_node.has_method("trigger_staff_babon_applause"):
			RoomManager._arena_node.trigger_staff_babon_applause()
		RoomManager.room_status_message.emit("🏆 JUARA 1 LOMBA SOLO [AI]! Induk terbaikmu %.2f kg mengalahkan seluruh peserta AI!" % player_best)
	else:
		var win_name := String(sorted[0].get("name", "[AI]")) if not sorted.is_empty() else "[AI]"
		var win_kg := float(sorted[0].get("best_kg", 0.0)) if not sorted.is_empty() else 0.0
		RoomManager.room_status_message.emit("🏁 Lomba Solo selesai! Peringkatmu #%d (%.2f kg) · Juara 1: %s (%.2f kg)." % [player_rank, player_best, win_name, win_kg])
	_refresh_idle_ui()
