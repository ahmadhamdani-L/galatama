extends RefCounted
class_name GuideTabBuilder
## Extracted Bait, Species & Tackle Guide tab builder (decomposed from SocialShopModal.gd).

const Widgets := preload("res://scripts/ui/PremiumWidgets.gd")


static func populate(guide_box: VBoxContainer) -> void:
	if guide_box == null:
		return
	for ch in guide_box.get_children():
		ch.queue_free()

	var hdr := Label.new()
	hdr.add_theme_font_size_override("font_size", 15)
	hdr.modulate = Color(1.0, 0.88, 0.42)
	hdr.text = LocalizationManager.t("guide_title") if LocalizationManager != null else "Buku Panduan Umpan, Spesies & Tackle"
	guide_box.add_child(hdr)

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
