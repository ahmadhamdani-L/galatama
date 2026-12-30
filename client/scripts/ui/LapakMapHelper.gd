extends RefCounted
class_name LapakMapHelper
## Extracted 50-Lapak Visual Seat Grid & Tournament Schedule card builder (decomposed from UIManager.gd).

const Widgets := preload("res://scripts/ui/PremiumWidgets.gd")
const Art := preload("res://scripts/ui/GalatamaStyle.gd")


static func populate_lapak_grids(grid_a: GridContainer, grid_b: GridContainer, info: Dictionary, on_pick_station: Callable) -> void:
	if grid_a == null or grid_b == null:
		return
	for ch in grid_a.get_children():
		ch.queue_free()
	for ch in grid_b.get_children():
		ch.queue_free()

	var rec_id: int = int(info.get("recommended_id", 13))
	var occ_names: Dictionary = info.get("occupied_names", {})
	var you_tag := LocalizationManager.t("lapak_you_tag") if LocalizationManager != null else "Anda"

	for st_i in range(1, 51):
		var is_occ: bool = occ_names.has(st_i)
		var is_me: bool = (st_i == RoomManager.local_station_id)
		var is_rec: bool = (not is_occ and st_i == rec_id)
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 34)
		btn.add_theme_font_size_override("font_size", 11)
		if is_me:
			btn.text = "✓ #%02d (%s)" % [st_i, you_tag]
			btn.disabled = true
			btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.14, 0.34, 0.24, 0.95), 8, Color(0.36, 0.98, 0.64, 0.90), 2))
		elif is_occ:
			var nm := String(occ_names[st_i]).left(9)
			btn.text = "👤 #%02d %s" % [st_i, nm]
			btn.disabled = true
			btn.tooltip_text = LocalizationManager.t("lapak_occ_tip", [String(occ_names[st_i])]) if LocalizationManager != null else ("Terisi: %s" % String(occ_names[st_i]))
			btn.add_theme_stylebox_override("disabled", Widgets.make_glass_pill(Color(0.12, 0.20, 0.34, 0.90), 8, Color(0.42, 0.72, 1.0, 0.55), 1))
		elif is_rec:
			btn.text = "⭐ #%02d" % st_i
			btn.tooltip_text = LocalizationManager.t("lapak_free_tip", [st_i]) if LocalizationManager != null else ("Kosong — klik untuk duduk di Lapak #%d" % st_i)
			btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.28, 0.22, 0.06, 0.95), 8, Color(1.0, 0.84, 0.22, 0.95), 2))
		else:
			btn.text = "#%02d" % st_i
			btn.tooltip_text = LocalizationManager.t("lapak_free_tip", [st_i]) if LocalizationManager != null else ("Kosong — klik untuk duduk di Lapak #%d" % st_i)
			btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.08, 0.17, 0.14, 0.90), 8, Color(0.32, 0.80, 0.58, 0.42), 1))
		var target_st := st_i
		btn.pressed.connect(func(): on_pick_station.call(target_st))
		if st_i <= 25:
			grid_a.add_child(btn)
		else:
			grid_b.add_child(btn)


static func populate_schedule_list(list_box: VBoxContainer, slots: Array, on_select_pond: Callable) -> void:
	if list_box == null:
		return
	for ch in list_box.get_children():
		ch.queue_free()

	var pond_names := {
		"pond_jakarta_lele": "Kolam Utama Galatama Lele Jakarta",
		"pond_subang": "Kolam Pagi Subang Jaya",
		"pond_bogor_vip": "Kolam VIP Indukan Bogor",
		"pond_cikole": "Kolam Saung Sejuk Cikole",
		"pond_bekasi": "Kolam Monster Malam Bekasi",
	}
	var pond_idx_map := {
		"pond_jakarta_lele": 0, "pond_subang": 1, "pond_bogor_vip": 2, "pond_cikole": 3, "pond_bekasi": 4,
	}

	for sl_raw in slots:
		if typeof(sl_raw) != TYPE_DICTIONARY:
			continue
		var sl: Dictionary = sl_raw
		var is_act: bool = bool(sl.get("is_active", false))
		var hh: int = int(sl.get("start_hour_wib", 0))
		var mm: int = int(sl.get("start_minute_wib", 0))
		var dur_m: int = int(sl.get("duration_minutes", 90))
		var pot: int = int(sl.get("bonus_gold_pot", 500))
		var tix: int = int(sl.get("entry_ticket_cost", 1))
		var pid: String = String(sl.get("pond_id", "pond_jakarta_lele"))
		var p_label: String = LocalizationManager.translate_pond_name(pid, String(pond_names.get(pid, pid))) if (LocalizationManager != null and LocalizationManager.has_method("translate_pond_name")) else String(pond_names.get(pid, pid))

		var card := PanelContainer.new()
		var c_bg := Color(0.14, 0.12, 0.06, 0.96) if is_act else Color(0.08, 0.13, 0.19, 0.94)
		var c_bd := Color(0.98, 0.78, 0.24, 0.92) if is_act else Color(0.55, 0.75, 0.90, 0.26)
		var cs := Widgets.make_glass_pill(c_bg, 16, c_bd, 2 if is_act else 1)
		cs.content_margin_left = 12
		cs.content_margin_right = 12
		cs.content_margin_top = 10
		cs.content_margin_bottom = 10
		card.add_theme_stylebox_override("panel", cs)
		list_box.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var t_pill := PanelContainer.new()
		t_pill.custom_minimum_size = Vector2(92, 56)
		var t_bg := Color(0.55, 0.12, 0.14, 0.96) if is_act else Color(0.06, 0.17, 0.24, 0.95)
		var t_bd := Color(1.0, 0.45, 0.40, 0.90) if is_act else Color(0.98, 0.80, 0.26, 0.55)
		t_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(t_bg, 12, t_bd, 1))
		row.add_child(t_pill)
		var tv := VBoxContainer.new()
		tv.alignment = BoxContainer.ALIGNMENT_CENTER
		tv.add_theme_constant_override("separation", 1)
		t_pill.add_child(tv)
		var tl := Label.new()
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tl.add_theme_font_size_override("font_size", 16)
		tl.modulate = Color(1.0, 0.92, 0.52)
		tl.text = "%02d:%02d" % [hh, mm]
		tv.add_child(tl)
		var tw := Label.new()
		tw.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tw.add_theme_font_size_override("font_size", 10)
		tw.modulate = Color(0.86, 0.92, 0.98)
		tw.text = (LocalizationManager.t("sched_live_badge") if is_act else "WIB") if LocalizationManager != null else ("LIVE" if is_act else "WIB")
		tv.add_child(tw)

		var mid := VBoxContainer.new()
		mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mid.alignment = BoxContainer.ALIGNMENT_CENTER
		mid.add_theme_constant_override("separation", 3)
		row.add_child(mid)
		var ev_t := Label.new()
		ev_t.add_theme_font_size_override("font_size", 14)
		ev_t.modulate = Color.WHITE
		ev_t.text = String(sl.get("title", "Turnamen Galatama"))
		mid.add_child(ev_t)
		var ev_p := Label.new()
		ev_p.add_theme_font_size_override("font_size", 11)
		ev_p.modulate = Color(0.68, 0.88, 0.96)
		ev_p.text = "📍 " + p_label
		mid.add_child(ev_p)
		var ev_m := Label.new()
		ev_m.add_theme_font_size_override("font_size", 11)
		ev_m.modulate = Color(0.82, 0.88, 0.94)
		ev_m.text = LocalizationManager.t("sched_dur_ticket_fmt", [dur_m, tix]) if LocalizationManager != null else ("⏱ %d Menit  •  🎫 %d Tiket" % [dur_m, tix])
		mid.add_child(ev_m)

		var rcol := VBoxContainer.new()
		rcol.alignment = BoxContainer.ALIGNMENT_CENTER
		rcol.add_theme_constant_override("separation", 6)
		row.add_child(rcol)
		var pot_l := Label.new()
		pot_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pot_l.add_theme_font_size_override("font_size", 13)
		pot_l.modulate = Color(1.0, 0.86, 0.30)
		pot_l.text = LocalizationManager.t("sched_pot_fmt", [pot]) if LocalizationManager != null else ("🏆 +%d Gold" % pot)
		rcol.add_child(pot_l)
		var pick_b := Button.new()
		pick_b.custom_minimum_size = Vector2(114, 30)
		pick_b.add_theme_font_size_override("font_size", 11)
		pick_b.text = LocalizationManager.t("sched_pick_btn") if LocalizationManager != null else "Pilih Kolam →"
		Art.primary(pick_b)
		var target_idx: int = int(pond_idx_map.get(pid, 0))
		var slot_copy: Dictionary = sl.duplicate(true)
		pick_b.pressed.connect(func(): on_select_pond.call(target_idx, slot_copy))
		rcol.add_child(pick_b)
