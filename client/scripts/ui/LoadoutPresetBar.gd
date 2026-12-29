extends RefCounted
class_name LoadoutPresetBar
## Modular Per-Pond Loadout Preset UI card (Save / Apply / Auto-Apply on Pond Join).

const Widgets := preload("res://scripts/ui/PremiumWidgets.gd")
const Style := preload("res://scripts/ui/GalatamaStyle.gd")


static func build_into(parent: VBoxContainer) -> PanelContainer:
	var pond_id := RoomManager.current_pond_id if RoomManager != null else "pond_jakarta_lele"
	if pond_id.is_empty():
		pond_id = "pond_jakarta_lele"
	var pond_name := LocalizationManager.translate_pond_name(pond_id, pond_id) if (LocalizationManager != null and LocalizationManager.has_method("translate_pond_name")) else pond_id
	var has_preset := InventoryController != null and InventoryController.has_pond_loadout_preset(pond_id)
	var saved_preset: Dictionary = InventoryController.get_pond_loadout_preset(pond_id) if has_preset else {}

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.16, 0.22, 0.95), 14, Color(0.38, 0.84, 0.96, 0.55), 1))
	parent.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	card.add_child(vbox)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	vbox.add_child(top)

	var title := Label.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 13)
	title.modulate = Color(0.56, 0.92, 1.0)
	title.text = LocalizationManager.t("preset_pond_title", [pond_name]) if LocalizationManager != null else ("Preset Loadout Kolam: %s" % pond_name)
	top.add_child(title)

	var auto_chk := CheckButton.new()
	auto_chk.button_pressed = InventoryController.auto_apply_pond_preset if InventoryController != null else true
	auto_chk.text = LocalizationManager.t("preset_auto_apply") if LocalizationManager != null else "Auto-Pakai"
	auto_chk.add_theme_font_size_override("font_size", 11)
	auto_chk.toggled.connect(func(on: bool):
		AudioManager.play_ui_tap()
		if InventoryController != null:
			InventoryController.set_auto_apply_pond_preset(on)
	)
	top.add_child(auto_chk)

	var summary := Label.new()
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.add_theme_font_size_override("font_size", 11)
	summary.modulate = Color(0.84, 0.92, 0.96)
	if has_preset:
		summary.text = LocalizationManager.t("preset_saved_summary_fmt", [
			String(saved_preset.get("rod_id", "-")),
			String(saved_preset.get("reel_id", "-")),
			String(saved_preset.get("line_id", "-")),
			String(saved_preset.get("bait_id", "-")),
		]) if LocalizationManager != null else ("Tersimpan: %s · %s · %s · %s" % [
			String(saved_preset.get("rod_id", "-")),
			String(saved_preset.get("reel_id", "-")),
			String(saved_preset.get("line_id", "-")),
			String(saved_preset.get("bait_id", "-")),
		])
	else:
		summary.text = LocalizationManager.t("preset_none_saved") if LocalizationManager != null else "Belum ada preset tersimpan untuk kolam ini. Simpan set joran, reel, senar & umpan aktif Anda!"
	vbox.add_child(summary)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	vbox.add_child(btn_row)

	var save_btn := Button.new()
	save_btn.custom_minimum_size = Vector2(0, 34)
	save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_btn.text = LocalizationManager.t("preset_save_btn") if LocalizationManager != null else "Simpan Preset Kolam Ini"
	Style.primary(save_btn)
	save_btn.pressed.connect(func():
		AudioManager.play_ui_tap()
		if InventoryController != null:
			InventoryController.save_pond_loadout_preset(pond_id)
	)
	btn_row.add_child(save_btn)

	var apply_btn := Button.new()
	apply_btn.custom_minimum_size = Vector2(0, 34)
	apply_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	apply_btn.disabled = not has_preset
	apply_btn.text = LocalizationManager.t("preset_apply_btn") if LocalizationManager != null else "Pakai Preset Tersimpan"
	apply_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.11, 0.28, 0.22, 0.94), 10, Color(0.36, 0.94, 0.64, 0.72), 1))
	apply_btn.pressed.connect(func():
		AudioManager.play_ui_tap()
		if InventoryController != null:
			InventoryController.apply_pond_loadout_preset(pond_id, false)
	)
	btn_row.add_child(apply_btn)

	return card
