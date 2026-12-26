extends Control
class_name RacikUmpanOverlay
## Premium Dedicated Bait Preparation & Close-Up Hook Attachment UI (Scene A & Section 7).
## Matches the reference layout:
## - Top-left rounded dark pill: "<- Racik Umpan  ?"
## - Left dark-glass card: 2x3 Illustrated Ingredient Grid (Pelet, Tepung, Essen Lele, Kroto, Jagung, Vanili)
##   with gold selection frames, quantity badges, Pond Rule prohibition tags, plus Air/Cairan & Kepadatan sliders.
## - Center open 3D viewport: frames BaitPrepStage3D's wooden tackle table, ceramic bowl, live-morphing 3D dough,
##   and 7-step close-up fingers pressing bait onto the metallic Galatama hook!
## - Right dark-glass card: "Detail Resep" (Aroma, Tekstur, Daya Ikat, Daya Tarik, Target Ikan) + golden "Campur" & "Pasang ke Kail" buttons.

const Widgets := preload("res://scripts/ui/PremiumWidgets.gd")

signal closed_bait_mode()
signal bait_ready_on_hook(bait_id: String, bait_size: String)

const GRID_INGREDIENTS := [
	{"id": "ing_pelet_halus", "name": "Pelet", "price_str": "50 Gold"},
	{"id": "ing_tepung_pengikat", "name": "Tepung", "price_str": "30 Gold"},
	{"id": "ing_essen_lele", "name": "Essen Lele", "price_str": "80 Gold"},
	{"id": "ing_kroto_kristal", "name": "Kroto", "price_str": "60 Gold"},
	{"id": "ing_jagung_manis", "name": "Jagung", "price_str": "40 Gold"},
	{"id": "ing_vanili_wangi", "name": "Vanili", "price_str": "40 Gold"},
]

const PRESET_SAVE_PATH := "user://saved_oplosan_presets.cfg"
const BUILTIN_PRESETS := [
	{
		"id": "hujan_amis",
		"label": "🌧 Amis Hujan",
		"qty": {"ing_pelet_halus": 2, "ing_tepung_pengikat": 1, "ing_essen_lele": 2, "ing_kroto_kristal": 0, "ing_jagung_manis": 0, "ing_vanili_wangi": 0},
		"liquid": 0.48,
		"knead": 0.58,
		"size": "medium",
	},
	{
		"id": "terik_pandan",
		"label": "☀ Gurih Terik",
		"qty": {"ing_pelet_halus": 2, "ing_tepung_pengikat": 1, "ing_essen_lele": 0, "ing_kroto_kristal": 0, "ing_jagung_manis": 1, "ing_vanili_wangi": 1},
		"liquid": 0.50,
		"knead": 0.54,
		"size": "medium",
	},
	{
		"id": "malam_babon",
		"label": "🌙 Babon Malam",
		"qty": {"ing_pelet_halus": 2, "ing_tepung_pengikat": 1, "ing_essen_lele": 1, "ing_kroto_kristal": 0, "ing_jagung_manis": 1, "ing_vanili_wangi": 1},
		"liquid": 0.52,
		"knead": 0.64,
		"size": "large",
	},
]

var fishing_ctrl: Node = null
var _selected_qty: Dictionary = {
	"ing_pelet_halus": 2,
	"ing_tepung_pengikat": 1,
	"ing_essen_lele": 1,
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
	"ingredient_ids": ["ing_pelet_halus", "ing_tepung_pengikat", "ing_essen_lele", "ing_vanili_wangi"],
}
var _offline_stock: Dictionary = {
	"ing_pelet_halus": 6,
	"ing_tepung_pengikat": 5,
	"ing_essen_lele": 4,
	"ing_kroto_kristal": 3,
	"ing_jagung_manis": 4,
	"ing_vanili_wangi": 4,
}
var _rule_compliant: bool = true
var _rule_warning: String = ""

var _card_buttons: Dictionary = {} # ing_id -> PanelContainer
var _card_qty_labels: Dictionary = {} # ing_id -> Label
var _aroma_lbl: Label
var _tekstur_lbl: Label
var _ikat_lbl: Label
var _tarik_lbl: Label
var _target_lbl: Label
var _rule_lbl: Label
var _campur_btn: Button
var _pasang_btn: Button
var _size_btn: Button
var _liq_slider: HSlider
var _knd_slider: HSlider
var _custom_preset_btn: Button
var _help_toast: PanelContainer
var _help_lbl: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build_ui()

	InventoryController.bait_recipe_tested.connect(_on_recipe_tested)
	InventoryController.bait_crafted_success.connect(_on_bait_crafted)
	InventoryController.inventory_loaded.connect(func(_i, _p): _refresh_ingredient_cards())
	InventoryController.action_feedback.connect(_on_inventory_feedback)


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
	_help_lbl.add_theme_font_size_override("font_size", 12)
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
		pb.add_theme_font_size_override("font_size", 12)
		pb.pressed.connect(func(): apply_recipe_preset(p_dict))
		pr_row.add_child(pb)

	_custom_preset_btn = Button.new()
	_custom_preset_btn.text = "★ Resepku"
	_custom_preset_btn.add_theme_font_size_override("font_size", 12)
	_custom_preset_btn.pressed.connect(_load_custom_saved_preset)
	pr_row.add_child(_custom_preset_btn)

	var save_pr_btn := Button.new()
	save_pr_btn.text = "💾 Simpan"
	save_pr_btn.add_theme_font_size_override("font_size", 12)
	save_pr_btn.pressed.connect(save_current_recipe_preset)
	pr_row.add_child(save_pr_btn)

	# 2. Left Card: 2x3 Illustrated Ingredient Grid + Air & Kepadatan Sliders
	var left_card := PanelContainer.new()
	left_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.07, 0.10, 0.14, 0.86), 16, Color(0.85, 0.90, 0.96, 0.22), 1))
	left_card.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	left_card.offset_left = 20
	left_card.offset_top = -205
	left_card.offset_right = 368
	left_card.offset_bottom = 150
	add_child(left_card)

	var left_v := VBoxContainer.new()
	left_v.add_theme_constant_override("separation", 8)
	left_card.add_child(left_v)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	left_v.add_child(grid)

	for item in GRID_INGREDIENTS:
		var ing_id: String = item["id"]
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(102, 118)
		grid.add_child(card)
		_card_buttons[ing_id] = card

		var cv := VBoxContainer.new()
		cv.alignment = BoxContainer.ALIGNMENT_CENTER
		cv.add_theme_constant_override("separation", 2)
		card.add_child(cv)

		var art := Widgets.IngredientArtIcon.new(ing_id)
		art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cv.add_child(art)

		var nm := Label.new()
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.add_theme_font_size_override("font_size", 13)
		nm.text = item["name"]
		cv.add_child(nm)

		var sub := Label.new()
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub.add_theme_font_size_override("font_size", 11)
		sub.modulate = Color(0.95, 0.84, 0.48)
		sub.text = item["price_str"]
		cv.add_child(sub)
		_card_qty_labels[ing_id] = sub

		# Stepper row (- / + / Beli)
		var step_row := HBoxContainer.new()
		step_row.alignment = BoxContainer.ALIGNMENT_CENTER
		step_row.add_theme_constant_override("separation", 4)
		cv.add_child(step_row)

		var m_btn := Button.new()
		m_btn.text = "-"
		m_btn.custom_minimum_size = Vector2(24, 22)
		m_btn.add_theme_font_size_override("font_size", 11)
		m_btn.pressed.connect(func(): _adjust_ing(ing_id, -1))
		step_row.add_child(m_btn)

		var p_btn := Button.new()
		p_btn.text = "+"
		p_btn.custom_minimum_size = Vector2(24, 22)
		p_btn.add_theme_font_size_override("font_size", 11)
		p_btn.pressed.connect(func(): _adjust_ing(ing_id, 1))
		step_row.add_child(p_btn)

		var b_btn := Button.new()
		b_btn.text = "Beli"
		b_btn.custom_minimum_size = Vector2(36, 22)
		b_btn.add_theme_font_size_override("font_size", 10)
		b_btn.pressed.connect(func(): _buy_single_ingredient(ing_id))
		step_row.add_child(b_btn)

	# Water/Liquid & Kneading Sliders + Hook Bait Size selector
	var liq_row := HBoxContainer.new()
	left_v.add_child(liq_row)
	var liq_l := Label.new()
	liq_l.text = "Takaran Air:"
	liq_l.custom_minimum_size = Vector2(92, 0)
	liq_l.add_theme_font_size_override("font_size", 12)
	liq_row.add_child(liq_l)
	_liq_slider = HSlider.new()
	_liq_slider.min_value = 0.15
	_liq_slider.max_value = 0.88
	_liq_slider.step = 0.03
	_liq_slider.value = _liquid_ratio
	_liq_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_liq_slider.value_changed.connect(func(v): _liquid_ratio = v; _has_mixed_current = false; _evaluate_live_preview())
	liq_row.add_child(_liq_slider)

	var knd_row := HBoxContainer.new()
	left_v.add_child(knd_row)
	var knd_l := Label.new()
	knd_l.text = "Kepadatan:"
	knd_l.custom_minimum_size = Vector2(92, 0)
	knd_l.add_theme_font_size_override("font_size", 12)
	knd_row.add_child(knd_l)
	_knd_slider = HSlider.new()
	_knd_slider.min_value = 0.15
	_knd_slider.max_value = 0.90
	_knd_slider.step = 0.03
	_knd_slider.value = _knead_level
	_knd_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_knd_slider.value_changed.connect(func(v): _knead_level = v; _has_mixed_current = false; _evaluate_live_preview())
	knd_row.add_child(_knd_slider)

	_size_btn = Button.new()
	_size_btn.add_theme_font_size_override("font_size", 12)
	_size_btn.text = "Ukuran Umpan di Kail: Sedang (Ujung Kail Terbuka)"
	_size_btn.pressed.connect(_cycle_bait_size)
	left_v.add_child(_size_btn)

	# 3. Right Card: "Detail Resep" + Golden "Campur" & "Pasang ke Kail" Buttons (matching reference image!)
	var right_box := VBoxContainer.new()
	right_box.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	right_box.offset_left = -304
	right_box.offset_top = -175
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

	var sep := HSeparator.new()
	dv.add_child(sep)

	_aroma_lbl = _add_detail_row(dv, "Aroma : Gurih Manis")
	_tekstur_lbl = _add_detail_row(dv, "Tekstur : Lembut")
	_ikat_lbl = _add_detail_row(dv, "Daya Ikat : Baik")
	_tarik_lbl = _add_detail_row(dv, "Daya Tarik : Tinggi")
	_target_lbl = _add_detail_row(dv, "Target Ikan : Lele, Bawal")

	_rule_lbl = Label.new()
	_rule_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rule_lbl.add_theme_font_size_override("font_size", 12)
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
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.text = initial_text
	row.add_child(lbl)
	return lbl


func _adjust_ing(ing_id: String, delta_q: int) -> void:
	var cur: int = int(_selected_qty.get(ing_id, 0))
	var next_q: int = clampi(cur + delta_q, 0, 4)
	_selected_qty[ing_id] = next_q
	_has_mixed_current = false
	if delta_q > 0 and next_q > cur:
		AudioManager.play_ui_tap()
		var stage := _get_stage_3d()
		if stage != null and stage.has_method("trigger_ingredient_drop_vfx"):
			stage.trigger_ingredient_drop_vfx(ing_id)
	_refresh_ingredient_cards()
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
	_refresh_ingredient_cards()
	_evaluate_live_preview()


func save_current_recipe_preset() -> void:
	AudioManager.play_ui_tap()
	var cfg := ConfigFile.new()
	cfg.set_value("custom", "qty", _selected_qty.duplicate())
	cfg.set_value("custom", "liquid", _liquid_ratio)
	cfg.set_value("custom", "knead", _knead_level)
	cfg.set_value("custom", "size", _bait_size)
	cfg.save(PRESET_SAVE_PATH)
	_rule_lbl.text = "✓ Resep favorit disimpan ke [★ Resepku]!"
	_rule_lbl.modulate = Color(1.0, 0.88, 0.36)


func _load_custom_saved_preset() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PRESET_SAVE_PATH) != OK or not cfg.has_section("custom"):
		_rule_lbl.text = "Belum ada resep tersimpan — atur takaran lalu klik [💾 Simpan]."
		_rule_lbl.modulate = Color(1.0, 0.80, 0.34)
		return
	apply_recipe_preset({
		"qty": cfg.get_value("custom", "qty", _selected_qty),
		"liquid": float(cfg.get_value("custom", "liquid", 0.50)),
		"knead": float(cfg.get_value("custom", "knead", 0.54)),
		"size": String(cfg.get_value("custom", "size", "medium")),
	})
	_rule_lbl.text = "✓ [★ Resepku] dimuat ke mangkuk racikan!"
	_rule_lbl.modulate = Color(0.45, 0.98, 0.68)


func _sync_size_btn_label() -> void:
	if _size_btn == null:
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
		_rule_lbl.text = "✓ Stok latihan ditambah (+2 unit)."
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


func _refresh_ingredient_cards() -> void:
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
		if is_banned and qty > 0:
			card.add_theme_stylebox_override("panel", ban_style)
		elif qty > 0:
			card.add_theme_stylebox_override("panel", sel_style)
		else:
			card.add_theme_stylebox_override("panel", norm_style)

		var sub: Label = _card_qty_labels[ing_id]
		if is_banned:
			sub.text = "DILARANG! (%dx)" % qty if qty > 0 else "DILARANG KOLAM"
			sub.modulate = Color(1.0, 0.42, 0.42)
		elif qty > 0:
			sub.text = "Pakai: %d | Stok: %d" % [qty, owned]
			sub.modulate = Color(1.0, 0.88, 0.36)
		else:
			sub.text = "%s (Stok %d)" % [item["price_str"], owned]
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
		_rule_lbl.text = "Pilih minimal 2 takaran bahan untuk dicampur."
		_rule_lbl.modulate = Color(1.0, 0.80, 0.32)
		return
	var pelet_u: int = int(active_ings.get("ing_pelet_halus", 0))
	var binder_u: int = int(active_ings.get("ing_tepung_pengikat", 0))
	var essen_u: int = int(active_ings.get("ing_essen_lele", 0))
	var kroto_u: int = int(active_ings.get("ing_kroto_kristal", 0))
	var jagung_u: int = int(active_ings.get("ing_jagung_manis", 0))
	var vanili_u: int = int(active_ings.get("ing_vanili_wangi", 0))
	var grain_u: int = jagung_u + kroto_u
	var sweet_u: int = jagung_u + vanili_u
	var base_solid: int = pelet_u + binder_u + grain_u

	var binder_ratio: float = float(binder_u) / float(total_u)
	var pellet_ratio: float = float(pelet_u) / float(total_u)
	var grain_ratio: float = float(grain_u) / float(total_u)
	var stickiness: float = clampf(0.26 + binder_ratio * 0.85 + _liquid_ratio * 0.32 - grain_ratio * 0.18, 0.12, 0.98)
	var firmness: float = clampf(0.32 + _knead_level * 0.42 + binder_ratio * 0.34 - (_liquid_ratio - 0.48) * 0.48, 0.12, 0.96)

	var tex := "soft_dough"
	var tex_l := "Lembut"
	if _liquid_ratio < 0.26 or base_solid == 0 or (binder_u == 0 and _liquid_ratio < 0.36):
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
	var aroma_l := "Gurih Standar"
	if overdosed:
		aroma_l = "Overdosis Essen (Terlalu Menyengat)"
	elif (pelet_u > 0 or essen_u > 0) and sweet_u > 0:
		aroma_l = "Gurih Manis"
	elif essen_u > 0:
		aroma_l = "Amis Gurih Tajam"
	elif sweet_u > 0 and pelet_u == 0:
		aroma_l = "Manis Wangi"
	elif pelet_u > 0:
		aroma_l = "Hambar Pelet Polos"

	var water_stab: float = clampf(15.0 if tex == "crumbly_bait" else (24.0 + stickiness * 36.0 + firmness * 28.0 - absf(_liquid_ratio - 0.48) * 26.0), 14.0, 92.0)
	var hook_exp: float = 0.82 if _bait_size == "small" else ((0.44 - stickiness * 0.14) if _bait_size == "large" else (0.66 - maxf(0.0, stickiness - 0.75) * 0.25))
	hook_exp = clampf(hook_exp, 0.20, 0.90)
	var rej: float = 0.58 if (overdosed or tex == "crumbly_bait" or base_solid == 0) else (0.08 if active_ings.size() >= 3 else 0.18)

	var ing_ids: Array = active_ings.keys()
	var banned_arr: Array = RoomManager.active_pond_rules.get("prohibited_ingredients", [])
	_rule_compliant = true
	_rule_warning = ""
	for bid in banned_arr:
		if bid in ing_ids:
			_rule_compliant = false
			_rule_warning = "Bahan '%s' dilarang keras oleh aturan kolam ini!" % String(bid).replace("ing_", "")
			break

	_last_profile["aroma_label"] = aroma_l
	_last_profile["texture_class"] = tex
	_last_profile["texture_label"] = tex_l
	_last_profile["binding_label"] = "Sangat Kuat" if water_stab >= 66.0 else ("Rapuh" if water_stab < 26.0 else "Baik")
	_last_profile["attraction_label"] = "Rendah" if overdosed or tex == "crumbly_bait" else ("Tinggi (Spesialis)" if active_ings.size() >= 3 else "Sedang")
	_last_profile["target_display"] = "Ikan Mas, Babon" if kroto_u > 0 else ("Lele, Bawal" if essen_u > 0 else "Lele, Ikan Mas")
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


func _update_detail_labels() -> void:
	_aroma_lbl.text = "Aroma : %s" % String(_last_profile.get("aroma_label", "Gurih Manis"))
	_tekstur_lbl.text = "Tekstur : %s" % String(_last_profile.get("texture_label", "Lembut"))
	_ikat_lbl.text = "Daya Ikat : %s" % String(_last_profile.get("binding_label", "Baik"))
	_tarik_lbl.text = "Daya Tarik : %s" % String(_last_profile.get("attraction_label", "Tinggi"))
	_target_lbl.text = "Target Ikan : %s" % String(_last_profile.get("target_display", "Lele, Bawal"))

	if _rule_compliant:
		_rule_lbl.text = "✓ Sah sesuai aturan %s" % String(RoomManager.active_pond_rules.get("venue_name", "Kolam Galatama"))
		_rule_lbl.modulate = Color(0.36, 0.96, 0.58)
	else:
		_rule_lbl.text = "✕ " + (_rule_warning if not _rule_warning.is_empty() else "Bahan ini dilarang di kolam aktif!")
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
				var friendly: String = String(k).replace("ing_", "").replace("_", " ").capitalize()
				_rule_lbl.text = "✕ Stok %s kurang (%d/%d) — klik Beli pada kartu bahan!" % [friendly, owned, q]
				_rule_lbl.modulate = Color(1.0, 0.38, 0.36)
				AudioManager.play_rule_violation()
				return
			active_ings[k] = q
			total_u += q
	if total_u < 2 or total_u > 8:
		_rule_lbl.text = "Takaran bahan harus antara 2 s.d. 8 unit!"
		_rule_lbl.modulate = Color(1.0, 0.72, 0.25)
		AudioManager.play_rule_violation()
		return

	AudioManager.play_bait_mix()
	var stage := _get_stage_3d()
	if stage != null:
		stage.play_mix_animation()

	if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
		for k in active_ings.keys():
			_offline_stock[k] = maxi(0, int(_offline_stock.get(k, 0)) - int(active_ings[k]))
		_apply_local_chemistry_fallback(active_ings, total_u)
		_refresh_ingredient_cards()
		_has_mixed_current = true
		_mixed_bait_id = "bait_oplosan_offline"
		if fishing_ctrl != null and fishing_ctrl.has_method("apply_offline_crafted_profile"):
			fishing_ctrl.apply_offline_crafted_profile(_last_profile, active_ings)
		_rule_lbl.text = "✓ Adonan tercampur merata (5 porsi)! Klik Pasang Umpan ke Kail."
		_rule_lbl.modulate = Color(0.45, 1.0, 0.65)
		return

	var rec_name := "Racikan %s" % String(_last_profile.get("aroma_label", "Galatama")).left(18)
	InventoryController.craft_oplosan_detailed(rec_name, active_ings, _liquid_ratio, _knead_level, _bait_size, "lele_master")


func _on_bait_crafted(c_bait: Dictionary, p_prof: Dictionary) -> void:
	_mixed_bait_id = String(c_bait.get("item_id", "bait_pelet_standar"))
	if not p_prof.is_empty():
		_last_profile = p_prof
		_update_detail_labels()
	_has_mixed_current = true
	_rule_lbl.text = "✓ Adonan siap (%d porsi)! Klik Pasang Umpan ke Kail." % int(c_bait.get("quantity", 5))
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
		_pasang_btn.text = "Memasang Umpan ke Kail..."
		stage.play_hook_attach_sequence()
	else:
		_on_3d_hook_attach_done()


func _on_3d_hook_attach_done() -> void:
	_pasang_btn.disabled = false
	_pasang_btn.text = "Pasang Umpan ke Kail ➔"
	if fishing_ctrl != null:
		fishing_ctrl.request_attach_bait(_mixed_bait_id, _bait_size)
	bait_ready_on_hook.emit(_mixed_bait_id, _bait_size)
	close_racik_mode()
