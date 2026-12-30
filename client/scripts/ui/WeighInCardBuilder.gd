extends RefCounted
class_name WeighInCardBuilder
## Extracted Official Judge Weigh-In Verdict Card builder (decomposed from FishingHUDPanel.gd).

const Widgets := preload("res://scripts/ui/PremiumWidgets.gd")
const Style := preload("res://scripts/ui/GalatamaStyle.gd")


static func build(host: Control, on_photo: Callable, on_release: Callable, on_double_gold: Callable = Callable()) -> Dictionary:
	var weigh_card := PanelContainer.new()
	var card_sb := Widgets.make_glass_pill(Color(0.05, 0.09, 0.13, 0.96), 20, Color(0.96, 0.78, 0.22, 0.88), 2)
	card_sb.content_margin_left = 18
	card_sb.content_margin_right = 18
	card_sb.content_margin_top = 16
	card_sb.content_margin_bottom = 16
	weigh_card.add_theme_stylebox_override("panel", card_sb)
	weigh_card.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	weigh_card.offset_left = -456
	weigh_card.offset_top = -196
	weigh_card.offset_right = -24
	weigh_card.offset_bottom = 172
	weigh_card.visible = false
	host.add_child(weigh_card)

	var wv := VBoxContainer.new()
	wv.add_theme_constant_override("separation", 8)
	weigh_card.add_child(wv)

	var verdict_pill := PanelContainer.new()
	verdict_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	verdict_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.09, 0.28, 0.20, 0.95), 14, Color(0.32, 0.96, 0.62, 0.85), 1))
	wv.add_child(verdict_pill)

	var header_lbl := Label.new()
	header_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header_lbl.add_theme_font_size_override("font_size", 13)
	header_lbl.text = LocalizationManager.t("hud_weigh_valid") if LocalizationManager != null else "SAH • KAIL DI MULUT"
	verdict_pill.add_child(header_lbl)

	var species_lbl := Label.new()
	species_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	species_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	species_lbl.add_theme_font_size_override("font_size", 17)
	wv.add_child(species_lbl)

	var weight_val := Style.heading(wv, "0,00 KG", 36)
	weight_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	weight_val.modulate = Color(1.0, 0.92, 0.48)

	var hook_lbl := Label.new()
	hook_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hook_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hook_lbl.add_theme_font_size_override("font_size", 13)
	wv.add_child(hook_lbl)

	var reward_row := HFlowContainer.new()
	reward_row.alignment = FlowContainer.ALIGNMENT_CENTER
	reward_row.add_theme_constant_override("h_separation", 6)
	reward_row.add_theme_constant_override("v_separation", 4)
	wv.add_child(reward_row)

	var verdict_lbl := Label.new()
	verdict_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	verdict_lbl.add_theme_font_size_override("font_size", 13)
	wv.add_child(verdict_lbl)

	var notes_lbl := Label.new()
	notes_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notes_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notes_lbl.add_theme_font_size_override("font_size", 11)
	notes_lbl.modulate = Color(0.80, 0.88, 0.94)
	wv.add_child(notes_lbl)

	var spin_hint_lbl := Label.new()
	spin_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	spin_hint_lbl.add_theme_font_size_override("font_size", 11)
	spin_hint_lbl.modulate = Color(0.56, 0.92, 0.98)
	spin_hint_lbl.text = LocalizationManager.t("weigh_spin_hint") if LocalizationManager != null else "Geser area kiri 360° untuk putar ikan 3D"
	wv.add_child(spin_hint_lbl)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 8)
	wv.add_child(action_row)

	var photo_btn := Button.new()
	photo_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	photo_btn.custom_minimum_size = Vector2(0, 36)
	photo_btn.add_theme_font_size_override("font_size", 12)
	photo_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.10, 0.24, 0.34, 0.94), 14, Color(0.42, 0.90, 1.0, 0.78), 1))
	photo_btn.text = LocalizationManager.t("weigh_photo_btn") if LocalizationManager != null else "Simpan Foto Babon"
	photo_btn.pressed.connect(on_photo)
	action_row.add_child(photo_btn)

	var double_gold_btn := Button.new()
	double_gold_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	double_gold_btn.custom_minimum_size = Vector2(0, 36)
	double_gold_btn.add_theme_font_size_override("font_size", 12)
	double_gold_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.42, 0.28, 0.04, 0.96), 14, Color(1.0, 0.84, 0.26, 0.92), 2))
	double_gold_btn.text = LocalizationManager.t("ad_double_catch_btn_fmt", [100]) if LocalizationManager != null else "🎬 2× Gold (+100G)"
	double_gold_btn.visible = false
	if on_double_gold.is_valid():
		double_gold_btn.pressed.connect(on_double_gold)
	action_row.add_child(double_gold_btn)

	var rel_btn := Button.new()
	rel_btn.custom_minimum_size = Vector2(0, 38)
	rel_btn.text = LocalizationManager.t("weigh_release_btn") if LocalizationManager != null else "Lepaskan Hidup ke Kolam (Catch & Release)"
	Style.primary(rel_btn)
	rel_btn.pressed.connect(on_release)
	wv.add_child(rel_btn)

	var shutter_flash := ColorRect.new()
	shutter_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	shutter_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shutter_flash.color = Color(1.0, 1.0, 1.0, 0.0)
	shutter_flash.visible = false
	host.add_child(shutter_flash)

	return {
		"card": weigh_card,
		"verdict_pill": verdict_pill,
		"header_lbl": header_lbl,
		"species_lbl": species_lbl,
		"weight_val": weight_val,
		"hook_lbl": hook_lbl,
		"reward_row": reward_row,
		"verdict_lbl": verdict_lbl,
		"notes_lbl": notes_lbl,
		"spin_hint_lbl": spin_hint_lbl,
		"photo_btn": photo_btn,
		"double_gold_btn": double_gold_btn,
		"release_btn": rel_btn,
		"shutter_flash": shutter_flash,
	}
