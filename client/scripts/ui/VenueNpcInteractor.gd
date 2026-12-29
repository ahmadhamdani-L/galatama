extends Control
class_name VenueNpcInteractor
## Proximity interaction prompt & quick action dialogs for decorative venue staff:
## - Pak Ujang (Warung Kopi): Sip Kopi Tubruk focus buff or jump to Bait/Tackle Shop
## - Kang Dedi (Panitia Timbang): Open Fishpedia (Album Babon) or Start/View Solo AI Cup / Leaderboard

signal open_shop_requested
signal open_fishdex_requested
signal open_leaderboard_requested
signal start_solo_cup_requested

const Widgets = preload("res://scripts/ui/PremiumWidgets.gd")
const PAK_UJANG_POS := Vector3(-31.1, 0.0, -9.9)
const KANG_DEDI_POS := Vector3(-29.7, 0.0, -4.8)
const INTERACT_RADIUS_SQ := 14.5 # ~3.8 m

var coffee_buff_remaining_sec := 0.0
var _near_npc := "" # "" | "pak_ujang" | "kang_dedi"
var _prompt_btn: Button
var _dialog_bg: ColorRect
var _dialog_title: Label
var _dialog_body: Label
var _btn_primary: Button
var _btn_secondary: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 115

	_prompt_btn = Button.new()
	_prompt_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_btn.offset_left = -195
	_prompt_btn.offset_top = -172
	_prompt_btn.offset_right = 195
	_prompt_btn.offset_bottom = -118
	_prompt_btn.add_theme_font_size_override("font_size", 16)
	_prompt_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.08, 0.22, 0.26, 0.95), 18, Color(1.0, 0.82, 0.30, 0.92), 2))
	_prompt_btn.add_theme_stylebox_override("hover", Widgets.make_glass_pill(Color(0.12, 0.30, 0.34, 0.98), 18, Color(1.0, 0.88, 0.44, 1.0), 2))
	_prompt_btn.pressed.connect(_open_dialog_for_current)
	_prompt_btn.visible = false
	add_child(_prompt_btn)

	_build_dialog()
	RoomManager.room_left.connect(func(_r): close_dialog(); _prompt_btn.visible = false)


func _build_dialog() -> void:
	_dialog_bg = ColorRect.new()
	_dialog_bg.color = Color(0.0, 0.07, 0.10, 0.68)
	_dialog_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dialog_bg.visible = false
	add_child(_dialog_bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dialog_bg.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(520, 0)
	var sb := Widgets.make_glass_pill(Color(0.06, 0.14, 0.19, 0.97), 20, Color(0.98, 0.80, 0.28, 0.82), 2)
	sb.set_content_margin_all(20)
	card.add_theme_stylebox_override("panel", sb)
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)

	_dialog_title = Label.new()
	_dialog_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dialog_title.add_theme_font_size_override("font_size", 20)
	_dialog_title.modulate = Color(1.0, 0.86, 0.34)
	hdr.add_child(_dialog_title)

	var close_b := Button.new()
	close_b.text = "✕"
	close_b.custom_minimum_size = Vector2(40, 36)
	close_b.pressed.connect(close_dialog)
	hdr.add_child(close_b)

	_dialog_body = Label.new()
	_dialog_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dialog_body.add_theme_font_size_override("font_size", 16)
	_dialog_body.modulate = Color(0.92, 0.97, 0.99)
	vb.add_child(_dialog_body)

	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 10)
	vb.add_child(btns)

	_btn_primary = Button.new()
	_btn_primary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_primary.custom_minimum_size = Vector2(0, 48)
	_btn_primary.add_theme_font_size_override("font_size", 15)
	_btn_primary.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.14, 0.44, 0.34, 0.96), 12, Color(0.45, 0.96, 0.74, 0.90), 2))
	_btn_primary.pressed.connect(_on_primary_pressed)
	btns.add_child(_btn_primary)

	_btn_secondary = Button.new()
	_btn_secondary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_secondary.custom_minimum_size = Vector2(0, 48)
	_btn_secondary.add_theme_font_size_override("font_size", 15)
	_btn_secondary.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.14, 0.24, 0.34, 0.96), 12, Color(0.60, 0.84, 1.0, 0.70), 1))
	_btn_secondary.pressed.connect(_on_secondary_pressed)
	btns.add_child(_btn_secondary)


func is_dialog_open() -> bool:
	return _dialog_bg != null and _dialog_bg.visible


func close_dialog() -> void:
	if _dialog_bg != null:
		_dialog_bg.visible = false


func _process(delta: float) -> void:
	if coffee_buff_remaining_sec > 0.0:
		coffee_buff_remaining_sec = maxf(0.0, coffee_buff_remaining_sec - delta)
	if RoomManager.current_mode == RoomManager.GameMode.NONE or RoomManager._local_player == null:
		_prompt_btn.visible = false
		return
	var p := RoomManager._local_player
	if p.seated_station_id > 0 or is_dialog_open():
		_prompt_btn.visible = false
		return
	var pos: Vector3 = p.global_position
	var d_ujang := Vector2(pos.x - PAK_UJANG_POS.x, pos.z - PAK_UJANG_POS.z).length_squared()
	var d_dedi := Vector2(pos.x - KANG_DEDI_POS.x, pos.z - KANG_DEDI_POS.z).length_squared()
	if d_ujang <= INTERACT_RADIUS_SQ and d_ujang <= d_dedi:
		_near_npc = "pak_ujang"
		_prompt_btn.text = "☕ Ngobrol — Pak Ujang (Warung Kopi)"
		_prompt_btn.visible = true
	elif d_dedi <= INTERACT_RADIUS_SQ:
		_near_npc = "kang_dedi"
		_prompt_btn.text = "🏆 Panitia — Kang Dedi (Rekor & Lomba)"
		_prompt_btn.visible = true
	else:
		_near_npc = ""
		_prompt_btn.visible = false


func _open_dialog_for_current() -> void:
	AudioManager.play_ui_tap()
	if _near_npc == "pak_ujang":
		_dialog_title.text = "☕ Pak Ujang · Warung Kopi Empang"
		_dialog_body.text = "\"Monggo Mas! Mau ngopi dulu biar refleks sentak makin tajam, atau mau belanja stok bahan umpan oplosan?\""
		_btn_primary.text = "☕ Seduh Kopi Tubruk (Fokus 5 Menit)"
		_btn_secondary.text = "🛒 Buka Toko Bahan & Alat"
	elif _near_npc == "kang_dedi":
		_dialog_title.text = "🏆 Kang Dedi · Panitia Timbang Galatama"
		if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
			_dialog_body.text = "\"Siap Mas! Semua tangkapan sah di mulut tercatat di Album Babon. Mau mulai Lomba Solo 8 menit lawan peserta [AI]?\""
			_btn_primary.text = "🏆 Mulai Lomba Solo vs [AI]"
			_btn_secondary.text = "📖 Buka Album Babon (Fishpedia)"
		else:
			_dialog_body.text = "\"Aturan resmi Galatama: wajib sah makan di mulut ya Mas! Mau cek Album Babon pribadi atau klasemen kolam sekarang?\""
			_btn_primary.text = "📖 Buka Album Babon (Fishpedia)"
			_btn_secondary.text = "📊 Lihat Klasemen Kolam"
	else:
		return
	_prompt_btn.visible = false
	_dialog_bg.visible = true


func _on_primary_pressed() -> void:
	AudioManager.play_ui_tap()
	var npc := _near_npc
	close_dialog()
	if npc == "pak_ujang":
		coffee_buff_remaining_sec = 300.0
		HapticManager.play_nibble()
		RoomManager.room_status_message.emit("☕ Kopi Tubruk Pak Ujang mantap! Fokus & refleks sentak aktif 5 menit!")
	elif npc == "kang_dedi":
		if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
			start_solo_cup_requested.emit()
		else:
			open_fishdex_requested.emit()


func _on_secondary_pressed() -> void:
	AudioManager.play_ui_tap()
	var npc := _near_npc
	close_dialog()
	if npc == "pak_ujang":
		open_shop_requested.emit()
	elif npc == "kang_dedi":
		if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
			open_fishdex_requested.emit()
		else:
			open_leaderboard_requested.emit()
