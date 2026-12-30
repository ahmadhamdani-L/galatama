extends RefCounted
class_name GuideTabBuilder
## Extracted Bait, Species & Tackle Guide tab builder (decomposed from SocialShopModal.gd).

const Widgets := preload("res://scripts/ui/PremiumWidgets.gd")


static func populate(guide_box: VBoxContainer, open_quiz_cb: Callable = Callable()) -> void:
	if guide_box == null:
		return
	for ch in guide_box.get_children():
		ch.queue_free()

	var hdr := Label.new()
	hdr.add_theme_font_size_override("font_size", 15)
	hdr.modulate = Color(1.0, 0.88, 0.42)
	hdr.text = LocalizationManager.t("guide_title") if LocalizationManager != null else "Buku Panduan Umpan, Spesies & Tackle"
	guide_box.add_child(hdr)

	if open_quiz_cb.is_valid():
		var q_card := PanelContainer.new()
		q_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.22, 0.22, 0.96), 14, Color(0.45, 0.96, 0.74, 0.82), 2))
		guide_box.add_child(q_card)
		var q_row := HBoxContainer.new()
		q_row.add_theme_constant_override("separation", 12)
		q_card.add_child(q_row)
		var qv := VBoxContainer.new()
		qv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qv.add_theme_constant_override("separation", 3)
		q_row.add_child(qv)
		var qt := Label.new()
		qt.add_theme_font_size_override("font_size", 14)
		qt.modulate = Color(1.0, 0.88, 0.36)
		qt.text = "★ Latihan 12 Situasi Lapangan Galatama"
		qv.add_child(qt)
		var qb := Label.new()
		qb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		qb.add_theme_font_size_override("font_size", 12)
		qb.modulate = Color(0.86, 0.96, 0.96)
		qb.text = "Uji keputusanmu menghadapi gesrek senar, lele ngebor, gigi bawal, joran patah, hingga verifikasi kail (tanpa risiko kehilangan alat)."
		qv.add_child(qb)
		var qbtn := Button.new()
		qbtn.text = "Buka 12 Kuis"
		qbtn.custom_minimum_size = Vector2(130, 42)
		qbtn.add_theme_font_size_override("font_size", 13)
		qbtn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.14, 0.46, 0.34, 0.96), 10, Color(0.48, 0.98, 0.76, 0.90), 1))
		qbtn.pressed.connect(open_quiz_cb)
		q_row.add_child(qbtn)

	var entries: Array = []
	if LocalizationManager != null:
		entries = [
			["lele_master", LocalizationManager.t("guide_lele_t"), LocalizationManager.t("guide_lele_b")],
			["ikan_mas_babon", LocalizationManager.t("guide_mas_t"), LocalizationManager.t("guide_mas_b")],
			["bawal", LocalizationManager.t("guide_bawal_t"), LocalizationManager.t("guide_bawal_b")],
			["patin", LocalizationManager.t("guide_patin_t"), LocalizationManager.t("guide_patin_b")],
			["gurame", LocalizationManager.t("sp_gurame"), LocalizationManager.t("dex_gurame_h") + "\n" + LocalizationManager.t("dex_gurame_t")],
			["nila_merah", LocalizationManager.t("sp_nila_merah"), LocalizationManager.t("dex_nila_h") + "\n" + LocalizationManager.t("dex_nila_t")],
			["arapaima", LocalizationManager.t("sp_arapaima"), LocalizationManager.t("dex_arapaima_h") + "\n" + LocalizationManager.t("dex_arapaima_t")],
			["", LocalizationManager.t("guide_anti_t"), LocalizationManager.t("guide_anti_b")],
		]
	else:
		entries = [
			["lele_master", "Lele Galatama Sangkuriang", "Amis Tajam + Mud Dive"],
			["ikan_mas_babon", "Ikan Mas & Babon", "Gurih Wangi + Bank Panic Surge"],
			["bawal", "Bawal Merah", "Kacang Mede + Gigi Tajam (PE / Neklin)"],
			["patin", "Patin Jambal", "Roti Santan + Counter-Steer"],
			["gurame", "Gurame Soang Galatama", "Kolam Cikole & Subang · Suka Pandan & Pelet Halus"],
			["nila_merah", "Nila Merah Bangkok", "Aktif Siang · Suka Jagung Manis & Vanili"],
			["arapaima", "Arapaima Gigas (Event Boss)", "Monster Event Bogor VIP & Bekasi · Wajib Carbon/Titan & PE!"],
			["", "Anti-Zonk & Anti Joran Patah", "Seimbangkan joran & senar, hindari overdosis essen!"],
		]
	for item in entries:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.07, 0.12, 0.18, 0.93), 14, Color(0.55, 0.82, 0.95, 0.28), 1))
		guide_box.add_child(card)
		var g_row := HBoxContainer.new()
		g_row.add_theme_constant_override("separation", 12)
		card.add_child(g_row)
		var sp_icon_id := String(item[0])
		if not sp_icon_id.is_empty():
			g_row.add_child(Widgets.FishSilhouetteIcon.new(sp_icon_id, true, false, Vector2(104, 66)))
		var gv := VBoxContainer.new()
		gv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gv.add_theme_constant_override("separation", 4)
		g_row.add_child(gv)
		var gt := Label.new()
		gt.add_theme_font_size_override("font_size", 13)
		gt.modulate = Color(0.98, 0.86, 0.36)
		gt.text = String(item[1])
		gv.add_child(gt)
		var gb := Label.new()
		gb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		gb.add_theme_font_size_override("font_size", 12)
		gb.modulate = Color(0.88, 0.94, 0.98)
		gb.text = String(item[2])
		gv.add_child(gb)
