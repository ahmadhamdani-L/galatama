extends Control
class_name RacikUmpanOverlay
## Premium Dedicated Bait Preparation & Close-Up Hook Attachment UI (Scene A & Section 7).
## Matches the reference layout:
## - Top-left rounded dark pill: "<- Racik Umpan  ?"
## - Left dark-glass card: Horizontal Ingredient Carousel (Pelet, Tepung, Essen Lele, Kroto, Jagung, Vanili)
##   with gold selection frames, quantity badges, Pond Rule prohibition tags, plus Air/Cairan & Kepadatan sliders.
## - Center open 3D viewport: frames BaitPrepStage3D's wooden tackle table, ceramic bowl, live-morphing 3D dough,
##   and 7-step close-up fingers pressing bait onto the metallic Galatama hook!
## - Right dark-glass card: "Detail Resep" (Aroma, Tekstur, Daya Ikat, Daya Tarik, Target Ikan) + golden "Campur" & "Pasang ke Kail" buttons.

const Widgets := preload("res://scripts/ui/PremiumWidgets.gd")

signal closed_bait_mode()
signal bait_ready_on_hook(bait_id: String, bait_size: String)
signal mix_changed()

const GRID_INGREDIENTS := [
	{"id": "ing_pelet_halus", "name": "Pelet", "price_g": 50},
	{"id": "ing_tepung_pengikat", "name": "Tepung", "price_g": 30},
	{"id": "ing_essen_lele", "name": "Essen Lele", "price_g": 80},
	{"id": "ing_cacing_kalung", "name": "Cacing/Hati", "price_g": 70},
	{"id": "ing_tuna_deho", "name": "Tuna Deho", "price_g": 85},
	{"id": "ing_kacang_mede", "name": "Kacang Mede", "price_g": 65},
	{"id": "ing_roti_santan", "name": "Roti Santan", "price_g": 55},
	{"id": "ing_kroto_kristal", "name": "Kroto", "price_g": 60},
	{"id": "ing_jagung_manis", "name": "Jagung", "price_g": 40},
	{"id": "ing_vanili_wangi", "name": "Vanili", "price_g": 40},
]

const PRESET_SAVE_PATH := "user://saved_oplosan_presets.cfg"
const BUILTIN_PRESETS := [
	{
		"id": "lele_amis",
		"label": "🐍 Lele Amis",
		"qty": {"ing_pelet_halus": 2, "ing_tepung_pengikat": 1, "ing_essen_lele": 1, "ing_cacing_kalung": 1},
		"liquid": 0.48,
		"knead": 0.60,
		"size": "medium",
	},
	{
		"id": "mas_deho",
		"label": "🐟 Mas Deho",
		"qty": {"ing_pelet_halus": 1, "ing_tepung_pengikat": 1, "ing_tuna_deho": 1, "ing_jagung_manis": 1, "ing_vanili_wangi": 1},
		"liquid": 0.50,
		"knead": 0.55,
		"size": "medium",
	},
	{
		"id": "bawal_mede",
		"label": "🔥 Bawal Mede",
		"qty": {"ing_pelet_halus": 2, "ing_tepung_pengikat": 1, "ing_kacang_mede": 2},
		"liquid": 0.46,
		"knead": 0.68,
		"size": "medium",
	},
	{
		"id": "patin_santan",
		"label": "🌊 Patin Santan",
		"qty": {"ing_roti_santan": 2, "ing_tepung_pengikat": 1, "ing_vanili_wangi": 1, "ing_jagung_manis": 1},
		"liquid": 0.52,
		"knead": 0.54,
		"size": "large",
	},
]

var fishing_ctrl: Node = null
var _selected_qty: Dictionary = {
	"ing_pelet_halus": 2,
	"ing_tepung_pengikat": 1,
	"ing_essen_lele": 1,
	"ing_cacing_kalung": 0,
	"ing_tuna_deho": 0,
	"ing_kacang_mede": 0,
	"ing_roti_santan": 0,
	"ing_kroto_kristal": 0,
	"ing_jagung_manis": 0,
	"ing_vanili_wangi": 1,
}
var _liquid_ratio: float = 0.50
var _knead_level: float = 0.54
var _bait_size: String = "medium"
var _mixed_bait_id: String = ""
var _has_mixed_current: bool = false
var _last_profile: Dictionary = {
	"aroma_label": "Gurih Manis",
	"texture_class": "soft_dough",
	"texture_label": "Lembut",
	"binding_label": "Baik",
	"attraction_label": "Tinggi",
	"target_display": "Lele, Bawal",
	"hook_exposure": 0.68,
	"water_stability_sec": 56.0,
	"rejection_chance": 0.08,
	"recipe_advice": "",
	"ingredient_ids": ["ing_pelet_halus", "ing_tepung_pengikat", "ing_essen_lele", "ing_vanili_wangi"],
}
var _offline_stock: Dictionary = {
	"ing_pelet_halus": 6,
	"ing_tepung_pengikat": 5,
	"ing_essen_lele": 4,
	"ing_cacing_kalung": 4,
	"ing_tuna_deho": 4,
	"ing_kacang_mede": 4,
	"ing_roti_santan": 4,
	"ing_kroto_kristal": 3,
	"ing_jagung_manis": 4,
	"ing_vanili_wangi": 4,
}
var _rule_compliant: bool = true
var _rule_warning: String = ""

var _card_buttons: Dictionary = {} # ing_id -> PanelContainer
var _card_qty_labels: Dictionary = {} # ing_id -> Label
var _card_name_labels: Dictionary = {} # ing_id -> Label
var _preset_buttons: Dictionary = {} # preset_id -> Button
var _back_btn: Button
var _liq_lbl: Label
var _knd_lbl: Label
var _detail_title_lbl: Label
var _save_preset_btn: Button
var _carousel := preload("res://scripts/ui/BaitCarousel.gd").new()
var _buy := Button.new()
var _add := Button.new()
var _remove := Button.new()
var _effect_labels := {}
var _counter := Label.new()
var _aroma_lbl: Label
var _tekstur_lbl: Label
var _ikat_lbl: Label
var _tarik_lbl: Label
var _target_lbl: Label
var _suitability_pill: PanelContainer
var _suitability_lbl: Label
var _rule_lbl: Label
var _campur_btn: Button
var _pasang_btn: Button
var _size_btn: Button
var _liq_slider: HSlider
var _knd_slider: HSlider
var _custom_preset_btn: Button
var _proven_pill: PanelContainer
var _proven_lbl: Label
var _proven_apply_btn: Button
var _help_toast: PanelContainer
var _help_lbl: Label
var _emerg_bait_btn: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build_ui()

	InventoryController.bait_recipe_tested.connect(_on_recipe_tested)
	InventoryController.bait_crafted_success.connect(_on_bait_crafted)
	InventoryController.inventory_loaded.connect(func(_i, _p): _refresh_ingredient_cards())
	InventoryController.retention_updated.connect(func(_r, _a): _refresh_emergency_bait_btn())
	InventoryController.action_feedback.connect(_on_inventory_feedback)
	if LocalizationManager != null:
		LocalizationManager.language_changed.connect(func(_l): _apply_racik_localization())
		_apply_racik_localization()


func open_racik_mode(p_fishing: Node) -> void:
	fishing_ctrl = p_fishing
	visible = true
	create_tween().tween_property(self,"modulate:a",1.0,0.15).from(0.0)
	_has_mixed_current = false
	InventoryController.fetch_inventory()

	var stage := _get_stage_3d()
	if stage != null:
		var st_id := maxi(1, RoomManager.local_station_id)
		var st_pos := RoomManager.get_station_world_position(st_id)
		var st_yaw := RoomManager.get_station_yaw(st_id)
		if not stage.hook_attach_animation_finished.is_connected(_on_3d_hook_attach_done):
			stage.hook_attach_animation_finished.connect(_on_3d_hook_attach_done)
		stage.open_stage_at_lapak(st_pos, st_yaw)

	_refresh_ingredient_cards()
	_refresh_emergency_bait_btn()
	_refresh_proven_recipe_banner()
	_evaluate_live_preview()


func close_racik_mode() -> void:
	if not visible:
		return
	visible = false
	var stage := _get_stage_3d()
	var restore_cam: Camera3D = null
	if RoomManager._local_player != null and RoomManager._local_player.has_method("get_camera_3d"):
		restore_cam = RoomManager._local_player.get_camera_3d()
	if stage != null:
		stage.close_stage(restore_cam)
	closed_bait_mode.emit()


func trigger_hook_closeup_preview() -> void:
	var stage := _get_stage_3d()
	if stage != null:
		stage.play_hook_attach_sequence()


func _get_stage_3d() -> Node:
	if RoomManager._arena_node != null:
		return RoomManager._arena_node.get("bait_prep_stage")
	return null


func _build_ui() -> void:
	# 1. Top-Left Back Header Pill ("<- Racik Umpan  ?")
	var header_pill := PanelContainer.new()
	header_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.07, 0.10, 0.14, 0.88), 22))
	header_pill.position = Vector2(20, 16)
	add_child(header_pill)

	var h_row := HBoxContainer.new()
	h_row.add_theme_constant_override("separation", 10)
	header_pill.add_child(h_row)

	var back_btn := Button.new()
	back_btn.flat = true
	back_btn.add_theme_font_size_override("font_size", 18)
	back_btn.text = "←  Racik Umpan"
	back_btn.pressed.connect(close_racik_mode)
	h_row.add_child(back_btn)
	_back_btn = back_btn

	var help_btn := Button.new()
	help_btn.text = "?"
	help_btn.custom_minimum_size = Vector2(28, 28)
	help_btn.pressed.connect(func(): _help_toast.visible = not _help_toast.visible)
	h_row.add_child(help_btn)

	_help_toast = PanelContainer.new()
	_help_toast.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.12, 0.16, 0.94), 14))
	_help_toast.position = Vector2(235, 16)
	_help_toast.custom_minimum_size = Vector2(460, 0)
	_help_toast.visible = false
	add_child(_help_toast)
	_help_lbl = Label.new()
	_help_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help_lbl.add_theme_font_size_override("font_size", 15)
	_help_lbl.text = "Tips Racik Galatama: Padukan Pelet + Tepung (pengikat) + Essen + Vanili/Jagung dengan takaran Air ~50% untuk adonan Lembut Gurih Manis yang awet di kail. Hindari bahan yang dilarang aturan kolam!"
	_help_toast.add_child(_help_lbl)

	# 1B. Top-Center 1-Tap Saved Oplosan Recipe Presets Bar ("Buku Resep Cepat")
	var preset_pill := PanelContainer.new()
	preset_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.07, 0.11, 0.15, 0.88), 18, Color(0.96, 0.80, 0.24, 0.38), 1))
	preset_pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
	preset_pill.offset_left = -280
	preset_pill.offset_top = 16
	preset_pill.offset_right = 335
	preset_pill.offset_bottom = 58
	add_child(preset_pill)

	var pr_row := HBoxContainer.new()
	pr_row.alignment = BoxContainer.ALIGNMENT_CENTER
	pr_row.add_theme_constant_override("separation", 6)
	preset_pill.add_child(pr_row)

	for pr in BUILTIN_PRESETS:
		var p_dict: Dictionary = pr
		var pb := Button.new()
		pb.text = String(p_dict["label"])
		pb.add_theme_font_size_override("font_size", 15)
		pb.pressed.connect(func(): apply_recipe_preset(p_dict))
		pr_row.add_child(pb)
		_preset_buttons[String(p_dict["id"])] = pb

	_custom_preset_btn = Button.new()
	_custom_preset_btn.text = "★ Resepku"
	_custom_preset_btn.add_theme_font_size_override("font_size", 15)
	_custom_preset_btn.pressed.connect(_load_custom_saved_preset)
	pr_row.add_child(_custom_preset_btn)

	var save_pr_btn := Button.new()
	save_pr_btn.text = "Simpan"
	save_pr_btn.add_theme_font_size_override("font_size", 15)
	save_pr_btn.pressed.connect(save_current_recipe_preset)
	pr_row.add_child(save_pr_btn)
	_save_preset_btn = save_pr_btn

	# 1C. Proven Winning Recipe Memory Pill for Current Pond
	_proven_pill = PanelContainer.new()
	_proven_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.21, 0.19, 0.92), 14, Color(0.42, 0.96, 0.72, 0.72), 1))
	_proven_pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_proven_pill.offset_left = -280
	_proven_pill.offset_top = 62
	_proven_pill.offset_right = 335
	_proven_pill.offset_bottom = 96
	_proven_pill.visible = false
	add_child(_proven_pill)
	var prov_row := HBoxContainer.new()
	prov_row.add_theme_constant_override("separation", 8)
	_proven_pill.add_child(prov_row)
	_proven_lbl = Label.new()
	_proven_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_proven_lbl.add_theme_font_size_override("font_size", 13)
	_proven_lbl.modulate = Color(0.74, 1.0, 0.88)
	prov_row.add_child(_proven_lbl)
	_proven_apply_btn = Button.new()
	_proven_apply_btn.text = "Pakai"
	_proven_apply_btn.custom_minimum_size = Vector2(68, 26)
	_proven_apply_btn.add_theme_font_size_override("font_size", 13)
	_proven_apply_btn.pressed.connect(_apply_proven_pond_recipe)
	prov_row.add_child(_proven_apply_btn)

	# 2. Left Card: Horizontal Ingredient Carousel + Air & Kepadatan Sliders
	var left_card := PanelContainer.new()
	left_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.07, 0.10, 0.14, 0.86), 16, Color(0.85, 0.90, 0.96, 0.22), 1))
	left_card.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	left_card.offset_left = 20
	left_card.offset_top = -239
	left_card.offset_right = 460
	left_card.offset_bottom = 239
	add_child(left_card)

	var left_v := VBoxContainer.new()
	left_v.add_theme_constant_override("separation", 8)
	left_card.add_child(left_v)

	left_v.add_child(_carousel)
	_carousel.selected.connect(func(_index): _refresh_stepper())
	for item in GRID_INGREDIENTS:
		var ing_id: String = item["id"]
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(208, 194)
		_card_buttons[ing_id] = card

		var cv := VBoxContainer.new()
		cv.alignment = BoxContainer.ALIGNMENT_CENTER
		cv.add_theme_constant_override("separation", 2)
		card.add_child(cv)

		var art := Widgets.IngredientArtIcon.new(ing_id)
		art.custom_minimum_size = Vector2(100, 100)
		art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cv.add_child(art)

		var nm := Label.new()
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.clip_text = true
		nm.add_theme_font_size_override("font_size", 19)
		nm.text = item["name"]
		cv.add_child(nm)
		_card_name_labels[ing_id] = nm

		var sub := Label.new()
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub.clip_text = true
		sub.add_theme_font_size_override("font_size", 16)
		sub.modulate = Color(0.95, 0.84, 0.48)
		sub.text = "%dG" % int(item.get("price_g", 50))
		cv.add_child(sub)
		_card_qty_labels[ing_id] = sub

		var effect := Label.new()
		effect.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		effect.add_theme_font_size_override("font_size", 15)
		_effect_labels[ing_id] = effect
		cv.add_child(effect)
		_carousel.add_card(card)

	var steps := HBoxContainer.new()
	steps.alignment = BoxContainer.ALIGNMENT_CENTER
	steps.add_theme_constant_override("separation", 9)
	left_v.add_child(steps)
	var back := Button.new()
	var next := Button.new()
	back.text = "◀"
	next.text = "▶"
	_remove.text = "−"
	_add.text = "+"
	back.pressed.connect(func(): _carousel.choose(_carousel.index - 1))
	next.pressed.connect(func(): _carousel.choose(_carousel.index + 1))
	_remove.pressed.connect(func(): _adjust_ing(GRID_INGREDIENTS[_carousel.index].id, -1))
	_add.pressed.connect(func(): _adjust_ing(GRID_INGREDIENTS[_carousel.index].id, 1))
	_buy.pressed.connect(func(): _buy_single_ingredient(GRID_INGREDIENTS[_carousel.index].id))
	for button in [back, _remove, _add, _buy, next]:
		button.custom_minimum_size = Vector2(62, 54)
		button.add_theme_font_size_override("font_size", 22 if button != _buy else 17)
		steps.add_child(button)
	_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_counter.add_theme_font_size_override("font_size", 15)
	left_v.add_child(_counter)

	_emerg_bait_btn = Button.new()
	_emerg_bait_btn.custom_minimum_size = Vector2(0, 32)
	_emerg_bait_btn.add_theme_font_size_override("font_size", 12)
	_emerg_bait_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.11, 0.28, 0.20, 0.96), 12, Color(0.42, 0.96, 0.64, 0.85), 1))
	_emerg_bait_btn.pressed.connect(func():
		AudioManager.play_ui_tap()
		InventoryController.watch_rewarded_ad("emergency_bait_pack")
	)
	left_v.add_child(_emerg_bait_btn)
	_refresh_emergency_bait_btn()

	# Water/Liquid & Kneading Sliders + Hook Bait Size selector
	var liq_row := HBoxContainer.new()
	left_v.add_child(liq_row)
	var liq_l := Label.new()
	liq_l.text = "Takaran Air:"
	liq_l.custom_minimum_size = Vector2(92, 0)
	liq_l.add_theme_font_size_override("font_size", 15)
	liq_row.add_child(liq_l)
	_liq_lbl = liq_l
	_liq_slider = HSlider.new()
	_liq_slider.custom_minimum_size.y = 38
	_liq_slider.min_value = 0.15
	_liq_slider.max_value = 0.88
	_liq_slider.step = 0.03
	_liq_slider.value = _liquid_ratio
	_liq_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_liq_slider.value_changed.connect(func(v): _liquid_ratio = v; _has_mixed_current = false; mix_changed.emit(); _evaluate_live_preview())
	liq_row.add_child(_liq_slider)

	var knd_row := HBoxContainer.new()
	left_v.add_child(knd_row)
	var knd_l := Label.new()
	knd_l.text = "Kepadatan:"
	knd_l.custom_minimum_size = Vector2(92, 0)
	knd_l.add_theme_font_size_override("font_size", 15)
	knd_row.add_child(knd_l)
	_knd_lbl = knd_l
	_knd_slider = HSlider.new()
	_knd_slider.custom_minimum_size.y = 38
	_knd_slider.min_value = 0.15
	_knd_slider.max_value = 0.90
	_knd_slider.step = 0.03
	_knd_slider.value = _knead_level
	_knd_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_knd_slider.value_changed.connect(func(v): _knead_level = v; _has_mixed_current = false; mix_changed.emit(); _evaluate_live_preview())
	knd_row.add_child(_knd_slider)

	_size_btn = Button.new()
	_size_btn.custom_minimum_size.y = 48
	_size_btn.add_theme_font_size_override("font_size", 15)
	_size_btn.text = "Ukuran Umpan di Kail: Sedang (Ujung Kail Terbuka)"
	_size_btn.pressed.connect(_cycle_bait_size)
	left_v.add_child(_size_btn)

	# 3. Right Card: "Detail Resep" + Golden "Campur" & "Pasang ke Kail" Buttons (matching reference image!)
	var right_box := VBoxContainer.new()
	right_box.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	right_box.offset_left = -368
	right_box.offset_top = -249
	right_box.offset_right = -24
	right_box.offset_bottom = 245
	right_box.add_theme_constant_override("separation", 12)
	add_child(right_box)

	var detail_card := PanelContainer.new()
	detail_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.07, 0.10, 0.14, 0.88), 16, Color(0.95, 0.82, 0.42, 0.30), 1))
	right_box.add_child(detail_card)

	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 9)
	detail_card.add_child(dv)

	var dtitle := Label.new()
	dtitle.text = "Detail Resep"
	dtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dtitle.add_theme_font_size_override("font_size", 16)
	dv.add_child(dtitle)
	_detail_title_lbl = dtitle

	var sep := HSeparator.new()
	dv.add_child(sep)

	_aroma_lbl = _add_detail_row(dv, "Aroma : Gurih Manis")
	_tekstur_lbl = _add_detail_row(dv, "Tekstur : Lembut")
	_ikat_lbl = _add_detail_row(dv, "Daya Ikat : Baik")
	_tarik_lbl = _add_detail_row(dv, "Daya Tarik : Tinggi")
	_target_lbl = _add_detail_row(dv, "Target Ikan : Lele, Bawal")

	_suitability_pill = PanelContainer.new()
	_suitability_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.24, 0.16, 0.94), 10, Color(0.32, 0.96, 0.58, 0.75), 1))
	dv.add_child(_suitability_pill)
	_suitability_lbl = Label.new()
	_suitability_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_suitability_lbl.add_theme_font_size_override("font_size", 15)
	_suitability_lbl.modulate = Color(0.75, 1.0, 0.84)
	_suitability_pill.add_child(_suitability_lbl)

	_rule_lbl = Label.new()
	_rule_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rule_lbl.add_theme_font_size_override("font_size", 15)
	_rule_lbl.modulate = Color(0.36, 0.96, 0.58)
	_rule_lbl.text = "✓ Sesuai Aturan Kolam Aktif"
	dv.add_child(_rule_lbl)

	# Bright Golden "Campur" Button matching reference image!
	var gold_sb := Widgets.make_glass_pill(Color(0.96, 0.74, 0.16, 1.0), 14, Color(1.0, 0.92, 0.55, 0.9), 2)
	_campur_btn = Button.new()
	_campur_btn.custom_minimum_size = Vector2(0, 48)
	_campur_btn.add_theme_stylebox_override("normal", gold_sb)
	_campur_btn.add_theme_stylebox_override("hover", Widgets.make_glass_pill(Color(1.0, 0.80, 0.24, 1.0), 14, Color(1.0, 0.95, 0.65, 1.0), 2))
	_campur_btn.add_theme_color_override("font_color", Color(0.08, 0.08, 0.09))
	_campur_btn.add_theme_color_override("font_hover_color", Color(0.05, 0.05, 0.06))
	_campur_btn.add_theme_font_size_override("font_size", 18)
	_campur_btn.text = "Campur"
	_campur_btn.pressed.connect(_on_campur_pressed)
	right_box.add_child(_campur_btn)

	var attach_sb := Widgets.make_glass_pill(Color(0.14, 0.68, 0.42, 0.96), 14, Color(0.45, 0.98, 0.68, 0.85), 2)
	_pasang_btn = Button.new()
	_pasang_btn.custom_minimum_size = Vector2(0, 46)
	_pasang_btn.add_theme_stylebox_override("normal", attach_sb)
	_pasang_btn.add_theme_stylebox_override("hover", Widgets.make_glass_pill(Color(0.18, 0.76, 0.48, 1.0), 14, Color(0.6, 1.0, 0.78, 1.0), 2))
	_pasang_btn.add_theme_font_size_override("font_size", 15)
	_pasang_btn.text = "Pasang Umpan ke Kail ➔"
	_pasang_btn.pressed.connect(_on_pasang_kail_pressed)
	right_box.add_child(_pasang_btn)


func _add_detail_row(parent: VBoxContainer, initial_text: String) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)

	var dot := Widgets.VectorIcon.new("gold", Vector2(14, 14))
	row.add_child(dot)

	var lbl := Label.new()
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.text = initial_text
	row.add_child(lbl)
	return lbl


func _adjust_ing(ing_id: String, delta_q: int) -> void:
	var cur: int = int(_selected_qty.get(ing_id, 0))
	var next_q: int = clampi(cur + delta_q, 0, 4)
	_selected_qty[ing_id] = next_q
	_has_mixed_current = false
	mix_changed.emit()
	if delta_q > 0 and next_q > cur:
		AudioManager.play_ui_tap()
		var stage := _get_stage_3d()
		if stage != null and stage.has_method("trigger_ingredient_drop_vfx"):
			stage.trigger_ingredient_drop_vfx(ing_id)
	_refresh_ingredient_cards()
	_refresh_emergency_bait_btn()
	_refresh_proven_recipe_banner()
	_evaluate_live_preview()


func apply_recipe_preset(preset: Dictionary) -> void:
	AudioManager.play_ui_tap()
	var q_map: Dictionary = preset.get("qty", {})
	var stage := _get_stage_3d()
	var banned_arr: Array = RoomManager.active_pond_rules.get("prohibited_ingredients", [])
	for item in GRID_INGREDIENTS:
		var iid: String = String(item["id"])
		var q: int = int(q_map.get(iid, 0))
		if iid in banned_arr:
			q = 0
		_selected_qty[iid] = clampi(q, 0, 4)
		if q > 0 and stage != null and stage.has_method("trigger_ingredient_drop_vfx"):
			stage.trigger_ingredient_drop_vfx(iid)
	_liquid_ratio = clampf(float(preset.get("liquid", 0.50)), 0.15, 0.88)
	_knead_level = clampf(float(preset.get("knead", 0.54)), 0.15, 0.90)
	var target_sz: String = String(preset.get("size", "medium"))
	_bait_size = target_sz if target_sz in ["small", "medium", "large"] else "medium"
	_sync_size_btn_label()
	if _liq_slider != null:
		_liq_slider.value = _liquid_ratio
	if _knd_slider != null:
		_knd_slider.value = _knead_level
	_has_mixed_current = false
	mix_changed.emit()
	_refresh_ingredient_cards()
	_refresh_emergency_bait_btn()
	_refresh_proven_recipe_banner()
	_evaluate_live_preview()


func save_current_recipe_preset() -> void:
	AudioManager.play_ui_tap()
	var cfg := ConfigFile.new()
	cfg.set_value("custom", "qty", _selected_qty.duplicate())
	cfg.set_value("custom", "liquid", _liquid_ratio)
	cfg.set_value("custom", "knead", _knead_level)
	cfg.set_value("custom", "size", _bait_size)
	cfg.save(PRESET_SAVE_PATH)
	_rule_lbl.text = LocalizationManager.t("racik_saved_ok") if LocalizationManager != null else "✓ Resep favorit disimpan ke [★ Resepku]!"
	_rule_lbl.modulate = Color(1.0, 0.88, 0.36)


func _load_custom_saved_preset() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PRESET_SAVE_PATH) != OK or not cfg.has_section("custom"):
		_rule_lbl.text = LocalizationManager.t("racik_no_saved") if LocalizationManager != null else "Belum ada resep tersimpan — atur takaran lalu klik [💾 Simpan]."
		_rule_lbl.modulate = Color(1.0, 0.80, 0.34)
		return
	apply_recipe_preset({
		"qty": cfg.get_value("custom", "qty", _selected_qty),
		"liquid": float(cfg.get_value("custom", "liquid", 0.50)),
		"knead": float(cfg.get_value("custom", "knead", 0.54)),
		"size": String(cfg.get_value("custom", "size", "medium")),
	})
	_rule_lbl.text = LocalizationManager.t("racik_loaded_ok") if LocalizationManager != null else "✓ [★ Resepku] dimuat ke mangkuk racikan!"
	_rule_lbl.modulate = Color(0.45, 0.98, 0.68)


func _sync_size_btn_label() -> void:
	if _size_btn == null:
		return
	if LocalizationManager != null:
		var skey := "racik_size_" + (_bait_size if _bait_size in ["small", "medium", "large"] else "medium")
		_size_btn.text = LocalizationManager.t(skey)
		return
	if _bait_size == "small":
		_size_btn.text = "Ukuran Umpan di Kail: Kecil (Sensitif Ikan Rame)"
	elif _bait_size == "large":
		_size_btn.text = "Ukuran Umpan di Kail: Besar (Berat Lempar Jauh)"
	else:
		_size_btn.text = "Ukuran Umpan di Kail: Sedang (Ujung Kail Terbuka)"


func _cycle_bait_size() -> void:
	if _bait_size == "small":
		_bait_size = "medium"
	elif _bait_size == "medium":
		_bait_size = "large"
	else:
		_bait_size = "small"
	_sync_size_btn_label()
	_evaluate_live_preview()


func _buy_single_ingredient(ing_id: String) -> void:
	AudioManager.play_ui_tap()
	if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
		_offline_stock[ing_id] = int(_offline_stock.get(ing_id, 0)) + 2
		_refresh_ingredient_cards()
		_rule_lbl.text = LocalizationManager.t("racik_practice_stock_ok") if LocalizationManager != null else "✓ Stok latihan ditambah (+2 unit)."
		_rule_lbl.modulate = Color(0.45, 0.96, 0.65)
		return
	InventoryController.buy_ingredient(ing_id, 1)


func _on_inventory_feedback(msg: String) -> void:
	if not visible:
		return
	_refresh_ingredient_cards()
	if msg.begins_with("Gagal"):
		_rule_lbl.text = "✕ " + msg
		_rule_lbl.modulate = Color(1.0, 0.40, 0.38)
		AudioManager.play_rule_violation()
	elif not _has_mixed_current:
		_rule_lbl.text = "✓ " + msg
		_rule_lbl.modulate = Color(0.45, 0.98, 0.66)


func _get_current_stock_map() -> Dictionary:
	if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
		return _offline_stock.duplicate()
	var stock_map: Dictionary = {}
	for st in InventoryController.inventory_items:
		if typeof(st) == TYPE_DICTIONARY and String(st.get("item_type", "")) == "bait_ingredient":
			stock_map[String(st.get("item_id", ""))] = int(st.get("quantity", 0))
	return stock_map


func _refresh_stepper() -> void:
	var id: String = GRID_INGREDIENTS[_carousel.index].id
	var used := int(_selected_qty.get(id, 0))
	var banned: bool = id in RoomManager.active_pond_rules.get("prohibited_ingredients", [])
	_add.disabled = banned or used >= 4
	_buy.disabled = banned
	_remove.disabled = used == 0
	_counter.text = "%02d / %02d    ·    %s  × %d" % [_carousel.index + 1, GRID_INGREDIENTS.size(), _card_name_labels[id].text, used]


func _refresh_ingredient_cards() -> void:
	_refresh_stepper()
	var stock_map := _get_current_stock_map()

	var banned_arr: Array = RoomManager.active_pond_rules.get("prohibited_ingredients", [])
	var sel_style := Widgets.make_glass_pill(Color(0.18, 0.16, 0.08, 0.90), 12, Color(0.98, 0.78, 0.20, 0.95), 2)
	var ban_style := Widgets.make_glass_pill(Color(0.24, 0.08, 0.09, 0.90), 12, Color(0.95, 0.25, 0.25, 0.85), 2)
	var norm_style := Widgets.make_glass_pill(Color(0.11, 0.15, 0.20, 0.78), 12, Color(0.75, 0.82, 0.90, 0.18), 1)
	for s in [sel_style, ban_style, norm_style]:
		s.content_margin_left = 6
		s.content_margin_right = 6
		s.content_margin_top = 5
		s.content_margin_bottom = 5

	for item in GRID_INGREDIENTS:
		var ing_id: String = item["id"]
		var qty: int = int(_selected_qty.get(ing_id, 0))
		var owned: int = int(stock_map.get(ing_id, 0))
		var is_banned: bool = ing_id in banned_arr

		var card: PanelContainer = _card_buttons[ing_id]
		var score := _ingredient_bonus(ing_id)
		var effect: Label = _effect_labels[ing_id]
		var effect_key := "racik_eff_banned" if is_banned else ("racik_eff_match" if score >= 15 else ("racik_eff_poor" if score < 0 else "racik_eff_neutral"))
		effect.text = LocalizationManager.t(effect_key) if LocalizationManager != null else effect_key
		effect.modulate = Color("#ff997c") if is_banned or score < 0 else Color("#92efd1")
		if is_banned:
			card.add_theme_stylebox_override("panel", ban_style)
		elif qty > 0:
			card.add_theme_stylebox_override("panel", sel_style)
		else:
			card.add_theme_stylebox_override("panel", norm_style)

		var sub: Label = _card_qty_labels[ing_id]
		if is_banned:
			sub.text = (LocalizationManager.t("racik_banned_qty", [qty]) if qty > 0 else LocalizationManager.t("racik_banned_pond")) if LocalizationManager != null else ("DILARANG! (%dx)" % qty if qty > 0 else "DILARANG KOLAM")
			sub.modulate = Color(1.0, 0.42, 0.42)
		elif qty > 0:
			sub.text = LocalizationManager.t("racik_use_stock_fmt", [qty, owned]) if LocalizationManager != null else ("Pakai: %d | Stok: %d" % [qty, owned])
			sub.modulate = Color(1.0, 0.88, 0.36)
		else:
			sub.text = LocalizationManager.t("racik_price_stock_fmt", [int(item.get("price_g", 50)), owned]) if LocalizationManager != null else ("%dG (Stok %d)" % [int(item.get("price_g", 50)), owned])
			sub.modulate = Color(0.82, 0.88, 0.94)


func _evaluate_live_preview() -> void:
	var active_ings: Dictionary = {}
	var total_u: int = 0
	for k in _selected_qty.keys():
		var q: int = int(_selected_qty[k])
		if q > 0:
			active_ings[k] = q
			total_u += q

	if total_u >= 2 and total_u <= 8 and RoomManager.current_mode == RoomManager.GameMode.ONLINE_MULTIPLAYER:
		InventoryController.test_bait_recipe(RoomManager.current_pond_id, active_ings, _liquid_ratio, _knead_level, _bait_size)
	else:
		# Local immediate preview fallback when total < 2 or offline practice
		_apply_local_chemistry_fallback(active_ings, total_u)


func _apply_local_chemistry_fallback(active_ings: Dictionary, total_u: int) -> void:
	if total_u < 2:
		_rule_lbl.text = LocalizationManager.t("racik_min2_warn") if LocalizationManager != null else "Pilih minimal 2 takaran bahan untuk dicampur."
		_rule_lbl.modulate = Color(1.0, 0.80, 0.32)
		return
	var pelet_u: int = int(active_ings.get("ing_pelet_halus", 0))
	var binder_u: int = int(active_ings.get("ing_tepung_pengikat", 0))
	var essen_u: int = int(active_ings.get("ing_essen_lele", 0))
	var meat_u: int = int(active_ings.get("ing_cacing_kalung", 0))
	var fish_p_u: int = int(active_ings.get("ing_tuna_deho", 0))
	var nut_u: int = int(active_ings.get("ing_kacang_mede", 0))
	var creamy_u: int = int(active_ings.get("ing_roti_santan", 0))
	var kroto_u: int = int(active_ings.get("ing_kroto_kristal", 0))
	var jagung_u: int = int(active_ings.get("ing_jagung_manis", 0))
	var vanili_u: int = int(active_ings.get("ing_vanili_wangi", 0))
	var grain_u: int = jagung_u + kroto_u + nut_u
	var sweet_u: int = jagung_u + vanili_u + creamy_u
	var base_solid: int = pelet_u + binder_u + grain_u + meat_u + fish_p_u + creamy_u

	var binder_ratio: float = float(binder_u + creamy_u) / float(total_u)
	var pellet_ratio: float = float(pelet_u) / float(total_u)
	var grain_ratio: float = float(grain_u) / float(total_u)
	var stickiness: float = clampf(0.26 + binder_ratio * 0.82 + _liquid_ratio * 0.32 - grain_ratio * 0.18, 0.12, 0.98)
	var firmness: float = clampf(0.32 + _knead_level * 0.42 + binder_ratio * 0.34 - (_liquid_ratio - 0.48) * 0.48, 0.12, 0.96)

	var tex := "soft_dough"
	var tex_l := "Lembut"
	if _liquid_ratio < 0.26 or base_solid == 0 or (binder_u == 0 and creamy_u == 0 and meat_u == 0 and _liquid_ratio < 0.36):
		tex = "crumbly_bait"
		tex_l = "Remah Mudah Hancur"
		firmness = minf(firmness, 0.28)
		stickiness = minf(stickiness, 0.26)
	elif _liquid_ratio > 0.74 or (stickiness > 0.78 and _liquid_ratio > 0.60):
		tex = "sticky_bait"
		tex_l = "Lengket Liat"
	elif grain_ratio >= 0.42 and binder_u == 0:
		tex = "grain_texture"
		tex_l = "Bulir Kasar"
	elif pellet_ratio >= 0.58 and binder_u == 0 and _knead_level < 0.52:
		tex = "pellet_texture"
		tex_l = "Butiran Pelet"
	elif firmness >= 0.68:
		tex = "firm_dough"
		tex_l = "Kalis Padat"

	var overdosed: bool = essen_u >= 4 or (base_solid == 0 and essen_u >= 2)
	var plain_flour: bool = (binder_u == total_u)
	var aroma_l := "Gurih Standar"
	if overdosed:
		aroma_l = "Overdosis Essen (Terlalu Menyengat)"
	elif plain_flour:
		aroma_l = "Hambar Tepung Polos"
	elif nut_u > 0 and meat_u == 0 and essen_u == 0:
		aroma_l = "Gurih Kacang Mede"
	elif creamy_u > 0 and sweet_u > 0 and meat_u == 0:
		aroma_l = "Santan Wangi Lembut"
	elif meat_u > 0 and sweet_u == 0:
		aroma_l = "Amis Daging Tajam"
	elif fish_p_u > 0:
		aroma_l = "Gurih Deho Wangi"
	elif (pelet_u > 0 or essen_u > 0) and sweet_u > 0:
		aroma_l = "Gurih Manis"
	elif essen_u > 0:
		aroma_l = "Amis Gurih Tajam"
	elif sweet_u > 0 and pelet_u == 0:
		aroma_l = "Manis Wangi"
	elif pelet_u > 0:
		aroma_l = "Hambar Pelet Polos"

	var water_stab: float = clampf(14.0 if tex == "crumbly_bait" else (24.0 + stickiness * 36.0 + firmness * 28.0 - absf(_liquid_ratio - 0.48) * 26.0), 12.0, 92.0)
	var hook_exp: float = 0.82 if _bait_size == "small" else ((0.44 - stickiness * 0.14) if _bait_size == "large" else (0.66 - maxf(0.0, stickiness - 0.75) * 0.25))
	hook_exp = clampf(hook_exp, 0.20, 0.90)
	var is_poor: bool = overdosed or plain_flour or tex == "crumbly_bait" or base_solid == 0
	var rej: float = 0.84 if is_poor else (0.06 if active_ings.size() >= 3 else 0.18)

	var ing_ids: Array = active_ings.keys()
	var banned_arr: Array = RoomManager.active_pond_rules.get("prohibited_ingredients", [])
	_rule_compliant = true
	_rule_warning = ""
	for bid in banned_arr:
		if bid in ing_ids:
			_rule_compliant = false
			var vname := String(RoomManager.active_pond_rules.get("venue_name", "Kolam"))
			var ing_nm := LocalizationManager.translate_ingredient_name(String(bid), String(bid).replace("ing_", "")) if LocalizationManager != null else String(bid).replace("ing_", "")
			_rule_warning = LocalizationManager.t("fish_illegal_bait_fmt", [vname, ing_nm]) if LocalizationManager != null else ("Bahan '%s' dilarang keras oleh aturan kolam ini!" % ing_nm)
			break

	var target_str := "Lele, Ikan Mas"
	if meat_u > 0 or essen_u > 0:
		target_str = "Lele, Bawal"
	elif nut_u > 0:
		target_str = "Bawal, Patin"
	elif creamy_u > 0:
		target_str = "Patin, Ikan Mas"
	elif fish_p_u > 0 or kroto_u > 0:
		target_str = "Mas Babon, Ikan Mas"

	var advice := ""
	if overdosed:
		advice = LocalizationManager.t("racik_adv_overdose") if LocalizationManager != null else "AWAS OVERDOSIS ESSEN! Ikan akan menolak makan."
	elif plain_flour:
		advice = LocalizationManager.t("racik_adv_bland") if LocalizationManager != null else "Tepung polos hambar — ikan tidak mau menyambar!"
	elif tex == "crumbly_bait":
		advice = LocalizationManager.t("racik_adv_fragile") if LocalizationManager != null else "Adonan terlalu rapuh — mudah buyar sebelum dimakan."
	elif sweet_u > 0 and meat_u == 0 and essen_u == 0 and fish_p_u == 0:
		advice = LocalizationManager.t("racik_adv_no_lele") if LocalizationManager != null else "Kurang disukai: Lele. Cocok untuk Patin & Ikan Mas."
	elif meat_u > 0 and fish_p_u == 0 and sweet_u == 0:
		advice = LocalizationManager.t("racik_adv_no_mas") if LocalizationManager != null else "Kurang disukai: Ikan Mas. Mantap untuk Lele Babon!"

	_last_profile["aroma_label"] = aroma_l
	_last_profile["texture_class"] = tex
	_last_profile["texture_label"] = tex_l
	_last_profile["binding_label"] = "Sangat Kuat" if water_stab >= 66.0 else ("Rapuh" if water_stab < 26.0 else "Baik")
	_last_profile["attraction_label"] = "Sangat Rendah (Ditolak)" if is_poor else ("Tinggi (Spesialis)" if active_ings.size() >= 3 else "Sedang")
	_last_profile["target_display"] = target_str
	_last_profile["recipe_advice"] = advice
	_last_profile["is_warning_advice"] = is_poor
	_last_profile["hook_exposure"] = hook_exp
	_last_profile["water_stability_sec"] = water_stab
	_last_profile["rejection_chance"] = rej
	_last_profile["ingredient_ids"] = ing_ids

	_update_detail_labels()
	var stage := _get_stage_3d()
	if stage != null:
		stage.apply_recipe_visuals(tex, active_ings, _liquid_ratio, firmness, _bait_size, hook_exp)


func _on_recipe_tested(res: Dictionary) -> void:
	if typeof(res.get("physics_profile")) == TYPE_DICTIONARY:
		_last_profile = res["physics_profile"]
	_rule_compliant = bool(res.get("rule_compliant", true))
	var v: Dictionary = res.get("rule_verdict", {}) if typeof(res.get("rule_verdict")) == TYPE_DICTIONARY else {}
	_rule_warning = String(v.get("message", ""))
	_update_detail_labels()

	var stage := _get_stage_3d()
	if stage != null:
		stage.apply_recipe_visuals(
			String(_last_profile.get("texture_class", "soft_dough")),
			_selected_qty,
			_liquid_ratio,
			float(_last_profile.get("firmness", _knead_level)),
			_bait_size,
			float(_last_profile.get("hook_exposure", 0.68))
		)


func _refresh_proven_recipe_banner() -> void:
	if _proven_pill == null or _proven_lbl == null:
		return
	if fishing_ctrl == null or not fishing_ctrl.has_method("get_proven_recipe_for_pond"):
		_proven_pill.visible = false
		return
	var pr: Dictionary = fishing_ctrl.get_proven_recipe_for_pond()
	var r_lbl := String(pr.get("recipe_label", ""))
	var wt := float(pr.get("weight_kg", 0.0))
	if r_lbl.is_empty() or wt <= 0.0:
		_proven_pill.visible = false
		return
	var sp_nm := String(pr.get("species_name", "Ikan"))
	_proven_lbl.text = "🏆 Resep Terbukti di Kolam Ini: %s (%.2f kg %s)" % [r_lbl, wt, sp_nm]
	var ings = pr.get("ingredients", {})
	_proven_apply_btn.visible = (typeof(ings) == TYPE_DICTIONARY and not (ings as Dictionary).is_empty())
	_proven_pill.visible = true


func _apply_proven_pond_recipe() -> void:
	if fishing_ctrl == null or not fishing_ctrl.has_method("get_proven_recipe_for_pond"):
		return
	var pr: Dictionary = fishing_ctrl.get_proven_recipe_for_pond()
	var ings = pr.get("ingredients", {})
	if typeof(ings) != TYPE_DICTIONARY or (ings as Dictionary).is_empty():
		return
	var recipe: Dictionary = pr.get("recipe", {})
	if recipe.has("liquid_ratio") and recipe.has("knead_level") and recipe.has("bait_size"):
		apply_recipe_preset({"qty": ings, "liquid": recipe.liquid_ratio, "knead": recipe.knead_level, "size": recipe.bait_size})
		return
	AudioManager.play_ui_tap()
	_selected_qty.clear()
	for k in (ings as Dictionary).keys():
		var q := int((ings as Dictionary)[k])
		if q > 0:
			_selected_qty[String(k)] = q
	_has_mixed_current = false
	_refresh_ingredient_cards()
	_evaluate_live_preview()
	mix_changed.emit()


func _refresh_emergency_bait_btn() -> void:
	if _emerg_bait_btn == null:
		return
	var is_online := RoomManager.current_mode != RoomManager.GameMode.SINGLEPLAYER_PRACTICE
	_emerg_bait_btn.visible = is_online
	if not is_online:
		return
	var rem := InventoryController.get_ad_remaining("emergency_bait_pack")
	var cap := int(InventoryController.ad_ticket_status.get("emergency_bait_cap", 3))
	_emerg_bait_btn.disabled = (rem <= 0)
	if LocalizationManager != null:
		_emerg_bait_btn.text = LocalizationManager.t("ad_emerg_bait_cap") if rem <= 0 else LocalizationManager.t("ad_emerg_bait_btn_fmt", [rem, cap])
	else:
		_emerg_bait_btn.text = "Jatah Bahan Gratis Habis" if rem <= 0 else ("🎬 +4 Bahan Umpan Darurat Gratis (%d/%d)" % [rem, cap])


func _apply_racik_localization() -> void:
	_refresh_emergency_bait_btn()
	if LocalizationManager == null:
		return
	if _help_lbl != null:
		_help_lbl.text = LocalizationManager.t("racik_help_text")
	if _back_btn != null:
		_back_btn.text = LocalizationManager.t("racik_back")
	if _detail_title_lbl != null:
		_detail_title_lbl.text = LocalizationManager.t("racik_detail")
	if _liq_lbl != null:
		_liq_lbl.text = LocalizationManager.t("racik_water")
	if _knd_lbl != null:
		_knd_lbl.text = LocalizationManager.t("racik_knead")
	if _campur_btn != null:
		_campur_btn.text = LocalizationManager.t("racik_mix_btn")
	if _pasang_btn != null and not _pasang_btn.disabled:
		_pasang_btn.text = LocalizationManager.t("racik_attach_btn")
	if _custom_preset_btn != null:
		_custom_preset_btn.text = LocalizationManager.t("racik_my_preset")
	if _save_preset_btn != null:
		_save_preset_btn.text = LocalizationManager.t("racik_save_preset")
	_buy.text = LocalizationManager.t("racik_buy_btn")
	for ing in GRID_INGREDIENTS:
		var iid: String = String(ing["id"])
		if _card_name_labels.has(iid) and is_instance_valid(_card_name_labels[iid]):
			(_card_name_labels[iid] as Label).text = LocalizationManager.translate_ingredient_name(iid, String(ing["name"]))
	for pid_k in _preset_buttons.keys():
		var pb: Button = _preset_buttons[pid_k]
		if is_instance_valid(pb):
			pb.text = LocalizationManager.t("preset_" + String(pid_k))
	if _size_btn != null:
		var skey := "racik_size_" + (_bait_size if _bait_size in ["small", "medium", "large"] else "medium")
		_size_btn.text = LocalizationManager.t(skey)
	_refresh_ingredient_cards()
	_update_detail_labels()


func _update_detail_labels() -> void:
	var k_ar := LocalizationManager.t("racik_aroma") if LocalizationManager != null else "Aroma"
	var k_tx := LocalizationManager.t("racik_texture") if LocalizationManager != null else "Tekstur"
	var k_ik := LocalizationManager.t("racik_binding") if LocalizationManager != null else "Daya Ikat"
	var k_tr := LocalizationManager.t("racik_attract") if LocalizationManager != null else "Daya Tarik"
	var k_tg := LocalizationManager.t("racik_target") if LocalizationManager != null else "Target Ikan"
	var v_ar := String(_last_profile.get("aroma_label", "Gurih Manis"))
	var v_tx := String(_last_profile.get("texture_label", "Lembut"))
	var v_ik := String(_last_profile.get("binding_label", "Baik"))
	var v_tr := String(_last_profile.get("attraction_label", "Tinggi"))
	var v_tg := String(_last_profile.get("target_display", "Lele, Bawal"))
	if LocalizationManager != null:
		v_ar = LocalizationManager.translate_chemistry(v_ar)
		v_tx = LocalizationManager.translate_chemistry(v_tx)
		v_ik = LocalizationManager.translate_chemistry(v_ik)
		v_tr = LocalizationManager.translate_chemistry(v_tr)
		if LocalizationManager.has_method("translate_species_list"):
			v_tg = LocalizationManager.translate_species_list(v_tg)
	_aroma_lbl.text = "%s : %s" % [k_ar, v_ar]
	_tekstur_lbl.text = "%s : %s" % [k_tx, v_tx]
	_ikat_lbl.text = "%s : %s" % [k_ik, v_ik]
	_tarik_lbl.text = "%s : %s" % [k_tr, v_tr]
	_target_lbl.text = "%s : %s" % [k_tg, v_tg]
	_update_pond_bait_suitability_badge()

	if _rule_compliant:
		var adv := String(_last_profile.get("recipe_advice", ""))
		if not adv.is_empty():
			var adv_tr := LocalizationManager.translate_recipe_advice(adv) if (LocalizationManager != null and LocalizationManager.has_method("translate_recipe_advice")) else adv
			_rule_lbl.text = adv_tr
			var is_warn := bool(_last_profile.get("is_warning_advice", false)) or ("AWAS" in adv or "tidak mau" in adv or "rapuh" in adv)
			_rule_lbl.modulate = Color(1.0, 0.62, 0.32) if is_warn else Color(0.55, 0.96, 0.72)
		else:
			var vnm := String(RoomManager.active_pond_rules.get("venue_name", "Galatama"))
			_rule_lbl.text = LocalizationManager.t("racik_valid_pond_fmt", [vnm]) if LocalizationManager != null else ("✓ Sah sesuai aturan %s" % vnm)
			_rule_lbl.modulate = Color(0.36, 0.96, 0.58)
	else:
		_rule_lbl.text = ("✕ " + _rule_warning) if not _rule_warning.is_empty() else (LocalizationManager.t("racik_banned_warn") if LocalizationManager != null else "✕ Bahan ini dilarang di kolam aktif!")
		_rule_lbl.modulate = Color(1.0, 0.36, 0.36)


func _on_campur_pressed() -> void:
	var active_ings: Dictionary = {}
	var total_u: int = 0
	var stock_map := _get_current_stock_map()
	for k in _selected_qty.keys():
		var q: int = int(_selected_qty[k])
		if q > 0:
			var owned: int = int(stock_map.get(k, 0))
			if owned < q:
				var friendly: String = LocalizationManager.translate_ingredient_name(String(k), String(k).replace("ing_", "").replace("_", " ").capitalize()) if LocalizationManager != null else String(k).replace("ing_", "").replace("_", " ").capitalize()
				_rule_lbl.text = LocalizationManager.t("racik_stock_short_fmt", [friendly, owned, q]) if LocalizationManager != null else ("✕ Stok %s kurang (%d/%d) — klik Beli pada kartu bahan!" % [friendly, owned, q])
				_rule_lbl.modulate = Color(1.0, 0.38, 0.36)
				AudioManager.play_rule_violation()
				return
			active_ings[k] = q
			total_u += q
	if total_u < 2 or total_u > 8:
		_rule_lbl.text = LocalizationManager.t("racik_range_warn") if LocalizationManager != null else "Takaran bahan harus antara 2 s.d. 8 unit!"
		_rule_lbl.modulate = Color(1.0, 0.72, 0.25)
		AudioManager.play_rule_violation()
		return

	AudioManager.play_bait_mix()
	var stage := _get_stage_3d()
	if stage != null:
		stage.play_mix_animation()

	var rec_name := "Racikan %s" % String(_last_profile.get("aroma_label", "Galatama")).left(18)
	if InventoryController != null:
		InventoryController.save_last_crafted_recipe(rec_name, active_ings, _liquid_ratio, _knead_level, _bait_size, "lele_master")

	if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
		for k in active_ings.keys():
			_offline_stock[k] = maxi(0, int(_offline_stock.get(k, 0)) - int(active_ings[k]))
		_apply_local_chemistry_fallback(active_ings, total_u)
		_refresh_ingredient_cards()
		_has_mixed_current = true
		mix_changed.emit()
		_mixed_bait_id = "bait_oplosan_offline"
		if fishing_ctrl != null and fishing_ctrl.has_method("apply_offline_crafted_profile"):
			fishing_ctrl.apply_offline_crafted_profile(_last_profile, active_ings, _liquid_ratio, _knead_level, _bait_size)
		_rule_lbl.text = LocalizationManager.t("racik_practice_mixed_ok") if LocalizationManager != null else "✓ Adonan tercampur merata (5 porsi)! Klik Pasang Umpan ke Kail."
		_rule_lbl.modulate = Color(0.45, 1.0, 0.65)
		return

	InventoryController.craft_oplosan_detailed(rec_name, active_ings, _liquid_ratio, _knead_level, _bait_size, "lele_master")


func _on_bait_crafted(c_bait: Dictionary, p_prof: Dictionary) -> void:
	_mixed_bait_id = String(c_bait.get("item_id", "bait_pelet_standar"))
	if not p_prof.is_empty():
		_last_profile = p_prof
		_update_detail_labels()
	_has_mixed_current = true
	mix_changed.emit()
	_rule_lbl.text = LocalizationManager.t("racik_mixed_ok_fmt", [int(c_bait.get("quantity", 5))]) if LocalizationManager != null else ("✓ Adonan siap (%d porsi)! Klik Pasang Umpan ke Kail." % int(c_bait.get("quantity", 5)))
	_rule_lbl.modulate = Color(0.42, 1.0, 0.65)


func _on_pasang_kail_pressed() -> void:
	var chosen_id := _mixed_bait_id if (_has_mixed_current and not _mixed_bait_id.is_empty()) else String(InventoryController.equipped_loadout.get("bait_id", "bait_pelet_standar"))
	if chosen_id.is_empty():
		chosen_id = "bait_pelet_standar"
	_mixed_bait_id = chosen_id

	AudioManager.play_bait_mix()
	# Play 7-step 3D close-up camera animation of hands pressing bait onto metallic Galatama hook!
	var stage := _get_stage_3d()
	if stage != null:
		_pasang_btn.disabled = true
		_pasang_btn.text = LocalizationManager.t("racik_attaching") if LocalizationManager != null else "Memasang Umpan ke Kail..."
		stage.play_hook_attach_sequence()
	else:
		_on_3d_hook_attach_done()


func _on_3d_hook_attach_done() -> void:
	_pasang_btn.disabled = false
	_pasang_btn.text = LocalizationManager.t("racik_attach_btn") if LocalizationManager != null else "Pasang Umpan ke Kail ➔"
	if fishing_ctrl != null:
		fishing_ctrl.request_attach_bait(_mixed_bait_id, _bait_size)
	bait_ready_on_hook.emit(_mixed_bait_id, _bait_size)
	close_racik_mode()


# The card and recipe score share the same pond affinity coefficients.
func _ingredient_bonus(id: String) -> int:
	match RoomManager.current_pond_id:
		"pond_subang", "pond_cikole":
			return {"ing_tuna_deho":22, "ing_jagung_manis":16, "ing_vanili_wangi":14, "ing_kroto_kristal":18, "ing_pelet_halus":8, "ing_cacing_kalung":-24, "ing_essen_lele":-12}.get(id, 0)
		"pond_bogor_vip":
			return {"ing_roti_santan":24, "ing_vanili_wangi":16, "ing_tuna_deho":18, "ing_jagung_manis":12, "ing_pelet_halus":8, "ing_cacing_kalung":-15}.get(id, 0)
		"pond_bekasi":
			return {"ing_kacang_mede":24, "ing_cacing_kalung":20, "ing_essen_lele":18, "ing_pelet_halus":10}.get(id, 0)
		_:
			return {"ing_cacing_kalung":24, "ing_essen_lele":22, "ing_pelet_halus":12, "ing_tepung_pengikat":6, "ing_jagung_manis":-14, "ing_roti_santan":-14, "ing_vanili_wangi":-14}.get(id, 0)


func _update_pond_bait_suitability_badge() -> void:
	if _suitability_pill == null or _suitability_lbl == null:
		return
	var pond_id: String = RoomManager.current_pond_id
	var total_u := 0
	var bonus := 0
	for id in _selected_qty:
		total_u += int(_selected_qty[id])
		bonus += int(_selected_qty[id]) * _ingredient_bonus(id)
	var overdosed := int(_selected_qty.get("ing_essen_lele", 0)) >= 4 or (total_u > 0 and int(_selected_qty.get("ing_tepung_pengikat", 0)) == total_u)
	var score: int = 58
	var pond_target := "Lele"
	var tip_ing := "Cacing/Essen Lele"
	match pond_id:
		"pond_subang", "pond_cikole":
			pond_target = "Ikan Mas"
			tip_ing = "Tuna Deho / Jagung / Vanili"
			score = 48 + bonus
		"pond_bogor_vip":
			pond_target = "Patin & Mas Babon"
			tip_ing = "Roti Santan / Vanili / Deho"
			score = 48 + bonus
		"pond_bekasi":
			pond_target = "Bawal & Lele Monster"
			tip_ing = "Kacang Mede / Cacing / Essen"
			score = 48 + bonus
		_:
			pond_target = "Lele Sangkuriang"
			tip_ing = "Cacing/Hati + Essen Lele"
			score = 44 + bonus
	if overdosed or total_u < 2 or not _rule_compliant:
		score = mini(score, 26)
	score = clampi(score, 18, 98)
	_last_profile["pond_fit"] = score

	var target_tr := LocalizationManager.translate_species_list(pond_target) if (LocalizationManager != null and LocalizationManager.has_method("translate_species_list")) else pond_target
	if score >= 80:
		_suitability_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.25, 0.16, 0.94), 10, Color(0.30, 0.96, 0.58, 0.85), 2))
		_suitability_lbl.modulate = Color(0.76, 1.0, 0.84)
		_suitability_lbl.text = LocalizationManager.t("bait_fit_great_fmt", [score, target_tr]) if LocalizationManager != null else ("✅ SANGAT COCOK (%d%%) untuk %s — Ikan cepat menyambar!" % [score, target_tr])
	elif score >= 55:
		_suitability_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.24, 0.19, 0.07, 0.94), 10, Color(0.98, 0.78, 0.24, 0.82), 2))
		_suitability_lbl.modulate = Color(1.0, 0.93, 0.65)
		_suitability_lbl.text = LocalizationManager.t("bait_fit_ok_fmt", [score, target_tr, tip_ing]) if LocalizationManager != null else ("⚠ STANDAR (%d%%) untuk %s — Tambah %s agar gacor!" % [score, target_tr, tip_ing])
	else:
		_suitability_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.28, 0.08, 0.09, 0.95), 10, Color(1.0, 0.32, 0.30, 0.90), 2))
		_suitability_lbl.modulate = Color(1.0, 0.76, 0.74)
		_suitability_lbl.text = LocalizationManager.t("bait_fit_bad_fmt", [score, target_tr]) if LocalizationManager != null else ("❌ TIDAK COCOK (%d%%) untuk %s — Makan lama (>30 dtk) / Zonk!" % [score, target_tr])
