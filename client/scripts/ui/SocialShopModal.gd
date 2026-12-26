extends PanelContainer
## Modern Mobile Visual-Card Drawer Modal for GALATAMA INDONESIA ONLINE:
## 0) Klasemen Turnamen (Ranked Medal Cards + Live Timer)
## 1) Chat Kolam & Bisikan (Styled Glass Chat Bubbles + Moderation Chips)
## 2) Toko & Gear (2-Column Illustrated Tackle/Cosmetic Cards + Comparative Stat Bars + Ingredient/Oplosan Grid)
## 3) Komunitas & Akun (Profile ID Card, Friends Online Presence & Room Invite, Clan Directory, Google Link)

const Style := preload("res://scripts/ui/GalatamaStyle.gd")
const Widgets := preload("res://scripts/ui/PremiumWidgets.gd")

var chat_ctrl: Node = null
var lb_ctrl: Node = null
var tourney_ctrl: Node = null
var fishing_ctrl: Node = null

var _drawer_tween: Tween
var _active_tab: int = 0
var _lb_submode: String = "standings" # standings | hall_of_fame | fishdex
var _lb_sub_buttons: Dictionary = {}
var _shop_filter: String = "all" # all | rod_reel | line_bait | ingredients

var _nav_buttons: Array[Button] = []
var _pages: Array[Control] = []
var _filter_buttons: Dictionary = {}

var _gold_chip_lbl: Label
var _dia_chip_lbl: Label
var _tix_chip_lbl: Label
var _feedback_lbl: Label

var _lb_box: VBoxContainer
var _tourney_lbl: Label
var _chat_log: VBoxContainer
var _chat_input: LineEdit
var _shop_box: VBoxContainer
var _social_box: VBoxContainer


func setup(p_chat: Node, p_lb: Node, p_tourney: Node, _card_style: StyleBoxFlat, p_fishing: Node = null) -> void:
	chat_ctrl = p_chat
	lb_ctrl = p_lb
	tourney_ctrl = p_tourney
	fishing_ctrl = p_fishing
	var modal_sb := Widgets.make_glass_pill(Color(0.05, 0.08, 0.12, 0.96), 20, Color(0.95, 0.78, 0.24, 0.52), 2)
	modal_sb.content_margin_left = 18
	modal_sb.content_margin_right = 18
	modal_sb.content_margin_top = 14
	modal_sb.content_margin_bottom = 14
	add_theme_stylebox_override("panel", modal_sb)
	theme = Style.skin()
	_build_drawer_layout()

	if lb_ctrl != null:
		lb_ctrl.leaderboard_updated.connect(_on_leaderboard_updated)
		if lb_ctrl.has_signal("categories_updated"):
			lb_ctrl.categories_updated.connect(func(_c): _refresh_page0())
	if fishing_ctrl != null and fishing_ctrl.has_signal("fishdex_updated"):
		fishing_ctrl.fishdex_updated.connect(func(_e): if _active_tab == 0 and _lb_submode == "fishdex": _refresh_page0())
	RoomManager.pond_records_updated.connect(func(_r): if _active_tab == 0 and _lb_submode == "hall_of_fame": _refresh_page0())
	if tourney_ctrl != null:
		tourney_ctrl.tournament_state_changed.connect(_on_tourney_state)
	if chat_ctrl != null:
		chat_ctrl.chat_message_received.connect(_on_chat_received)
		chat_ctrl.friends_updated.connect(func(_f): _rebuild_social_tab())
		chat_ctrl.clans_updated.connect(func(_c): _rebuild_social_tab())
		chat_ctrl.social_feedback.connect(func(msg): _set_feedback(String(msg)))

	InventoryController.shop_catalog_loaded.connect(func(_c): _rebuild_shop_tab())
	InventoryController.inventory_loaded.connect(func(_i, _p): _rebuild_shop_tab())
	InventoryController.action_feedback.connect(func(msg): _set_feedback(String(msg)))
	EconomyController.balances_updated.connect(func(_g, _d, _t): _refresh_wallet_chips())
	AuthenticationManager.account_linked.connect(func(_p):
		_set_feedback("Akun Guest berhasil ditautkan ke Google!")
		_rebuild_social_tab()
	)
	_refresh_wallet_chips()


func open_tab(tab_idx: int) -> void:
	visible = true
	pivot_offset = size * 0.5
	if _drawer_tween != null:
		_drawer_tween.kill()
	modulate.a = 0.0
	_drawer_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_drawer_tween.tween_property(self, "modulate:a", 1.0, 0.16)
	_drawer_tween.tween_property(self, "scale", Vector2.ONE, 0.18).from(Vector2(0.96, 0.96))
	_refresh_wallet_chips()
	_select_tab(clampi(tab_idx, 0, 3))


func _select_tab(idx: int) -> void:
	_active_tab = idx
	for i in range(_pages.size()):
		_pages[i].visible = (i == idx)
		var nb: Button = _nav_buttons[i]
		if i == idx:
			nb.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.16, 0.34, 0.38, 0.96), 14, Color(0.98, 0.80, 0.24, 0.90), 2))
			nb.modulate = Color(1.0, 0.96, 0.82)
		else:
			nb.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.08, 0.13, 0.18, 0.86), 14, Color(0.55, 0.72, 0.84, 0.20), 1))
			nb.modulate = Color(0.80, 0.88, 0.95)

	if idx == 0:
		RoomManager.fetch_pond_records()
		_refresh_page0()
	elif idx == 2:
		_rebuild_shop_tab()
		InventoryController.fetch_shop_catalog()
		InventoryController.fetch_inventory()
	elif idx == 3:
		_rebuild_social_tab()
		if chat_ctrl != null:
			chat_ctrl.fetch_friends()
			chat_ctrl.fetch_clans()


func _set_feedback(msg: String) -> void:
	if _feedback_lbl != null and not msg.is_empty():
		_feedback_lbl.text = msg


func _refresh_wallet_chips() -> void:
	if _gold_chip_lbl != null:
		_gold_chip_lbl.text = Widgets.format_idr_number(EconomyController.gold_balance)
	if _dia_chip_lbl != null:
		_dia_chip_lbl.text = Widgets.format_idr_number(EconomyController.diamond_balance)
	if _tix_chip_lbl != null:
		_tix_chip_lbl.text = str(EconomyController.ticket_balance)


func _build_drawer_layout() -> void:
	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 10)
	add_child(root_v)

	# 1. Top Header Bar: Title + Live Wallet Balances + Close Button
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	root_v.add_child(top_bar)

	var title_v := VBoxContainer.new()
	title_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_v.add_theme_constant_override("separation", 1)
	top_bar.add_child(title_v)

	var brand_lbl := Label.new()
	brand_lbl.add_theme_font_size_override("font_size", 17)
	brand_lbl.modulate = Color(1.0, 0.90, 0.55)
	brand_lbl.text = "PUSAT KOMPETISI & TOKO GALATAMA"
	title_v.add_child(brand_lbl)

	_feedback_lbl = Label.new()
	_feedback_lbl.add_theme_font_size_override("font_size", 11)
	_feedback_lbl.modulate = Color(0.72, 0.88, 0.92)
	_feedback_lbl.text = "Pilih perlengkapan seimbang sesuai bobot target indukan kolam"
	title_v.add_child(_feedback_lbl)

	_gold_chip_lbl = _add_mini_wallet_chip(top_bar, "gold", "500")
	_dia_chip_lbl = _add_mini_wallet_chip(top_bar, "diamond", "0")
	_tix_chip_lbl = _add_mini_wallet_chip(top_bar, "ticket", "3")

	var close_btn := Button.new()
	close_btn.text = "✕ Tutup"
	close_btn.custom_minimum_size = Vector2(86, 36)
	close_btn.add_theme_font_size_override("font_size", 13)
	close_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.22, 0.10, 0.12, 0.90), 14, Color(1.0, 0.45, 0.45, 0.45), 1))
	close_btn.pressed.connect(func():
		AudioManager.play_ui_tap()
		visible = false
	)
	top_bar.add_child(close_btn)

	# 2. Custom Segmented Pill Navigation Bar
	var nav_row := HBoxContainer.new()
	nav_row.add_theme_constant_override("separation", 8)
	root_v.add_child(nav_row)

	var tab_defs := [
		"Klasemen Kolam",
		"Chat Pemancing",
		"Toko & Alat Pancing",
		"Teman & Klan",
	]
	for ti in range(tab_defs.size()):
		var nb := Button.new()
		nb.text = String(tab_defs[ti])
		nb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nb.custom_minimum_size = Vector2(0, 38)
		nb.add_theme_font_size_override("font_size", 13)
		var captured_idx: int = ti
		nb.pressed.connect(func():
			AudioManager.play_ui_tap()
			_select_tab(captured_idx)
		)
		nav_row.add_child(nb)
		_nav_buttons.append(nb)

	# 3. Content Stack
	var content_holder := Control.new()
	content_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_v.add_child(content_holder)

	# PAGE 0: Leaderboard, Galatama Categories, Pond Hall of Fame & Fishdex
	var lb_page := VBoxContainer.new()
	lb_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	lb_page.add_theme_constant_override("separation", 8)
	content_holder.add_child(lb_page)
	_pages.append(lb_page)

	var lb_sub_row := HBoxContainer.new()
	lb_sub_row.add_theme_constant_override("separation", 6)
	lb_page.add_child(lb_sub_row)
	for spair in [
		["standings", "🏆 Juara & Kategori C1–C3 / Wilayah"],
		["hall_of_fame", "🏛 Rekor Indukan Kolam"],
		["fishdex", "📖 Buku Koleksi Ikan (Fishdex)"],
	]:
		var sid: String = String(spair[0])
		var sb_btn := Button.new()
		sb_btn.text = String(spair[1])
		sb_btn.custom_minimum_size = Vector2(0, 32)
		sb_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb_btn.add_theme_font_size_override("font_size", 12)
		sb_btn.pressed.connect(func():
			AudioManager.play_ui_tap()
			_lb_submode = sid
			if sid == "hall_of_fame":
				RoomManager.fetch_pond_records()
			_refresh_page0()
		)
		lb_sub_row.add_child(sb_btn)
		_lb_sub_buttons[sid] = sb_btn

	var lb_banner := PanelContainer.new()
	lb_banner.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.09, 0.17, 0.22, 0.90), 14, Color(0.98, 0.80, 0.24, 0.35), 1))
	lb_page.add_child(lb_banner)
	_tourney_lbl = Label.new()
	_tourney_lbl.add_theme_font_size_override("font_size", 13)
	_tourney_lbl.modulate = Color(0.96, 0.93, 0.78)
	_tourney_lbl.text = "Klasemen Resmi Galatama — Hanya Tangkapan Sah Kail di Mulut"
	lb_banner.add_child(_tourney_lbl)

	var lb_scroll := ScrollContainer.new()
	lb_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lb_page.add_child(lb_scroll)
	_lb_box = VBoxContainer.new()
	_lb_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lb_box.add_theme_constant_override("separation", 6)
	lb_scroll.add_child(_lb_box)

	# PAGE 1: Chat
	var chat_page := VBoxContainer.new()
	chat_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	chat_page.add_theme_constant_override("separation", 8)
	content_holder.add_child(chat_page)
	_pages.append(chat_page)

	var chat_scroll := ScrollContainer.new()
	chat_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chat_page.add_child(chat_scroll)
	_chat_log = VBoxContainer.new()
	_chat_log.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_log.add_theme_constant_override("separation", 6)
	chat_scroll.add_child(_chat_log)

	var chat_row := HBoxContainer.new()
	chat_row.add_theme_constant_override("separation", 8)
	chat_page.add_child(chat_row)
	_chat_input = LineEdit.new()
	_chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_input.custom_minimum_size = Vector2(0, 38)
	_chat_input.max_length = 160
	_chat_input.placeholder_text = "Tulis pesan sportif ke pemancing sekamar..."
	_chat_input.text_submitted.connect(func(_t): _send_chat())
	chat_row.add_child(_chat_input)
	var send_btn := Button.new()
	send_btn.text = "Kirim Pesan"
	send_btn.custom_minimum_size = Vector2(112, 38)
	Style.primary(send_btn)
	send_btn.pressed.connect(_send_chat)
	chat_row.add_child(send_btn)

	# PAGE 2: Visual Card Shop & Tackle Armory
	var shop_page := VBoxContainer.new()
	shop_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	shop_page.add_theme_constant_override("separation", 8)
	content_holder.add_child(shop_page)
	_pages.append(shop_page)

	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 6)
	shop_page.add_child(filter_row)
	for fpair in [
		["all", "Semua Koleksi"],
		["rod_reel", "Joran & Reel"],
		["line_cosmetic", "Senar & Jersey"],
		["ingredients", "Bahan & Umpan Oplosan"],
	]:
		var fid: String = String(fpair[0])
		var fb := Button.new()
		fb.text = String(fpair[1])
		fb.custom_minimum_size = Vector2(0, 32)
		fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fb.add_theme_font_size_override("font_size", 12)
		fb.pressed.connect(func():
			AudioManager.play_ui_tap()
			_shop_filter = fid
			_rebuild_shop_tab()
		)
		filter_row.add_child(fb)
		_filter_buttons[fid] = fb

	var shop_scroll := ScrollContainer.new()
	shop_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shop_page.add_child(shop_scroll)
	_shop_box = VBoxContainer.new()
	_shop_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shop_box.add_theme_constant_override("separation", 10)
	shop_scroll.add_child(_shop_box)

	# PAGE 3: Friends, Clan & Account
	var soc_page := ScrollContainer.new()
	soc_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	content_holder.add_child(soc_page)
	_pages.append(soc_page)
	_social_box = VBoxContainer.new()
	_social_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_social_box.add_theme_constant_override("separation", 10)
	soc_page.add_child(_social_box)

	_select_tab(0)


func _add_mini_wallet_chip(parent: HBoxContainer, icon_kind: String, init_text: String) -> Label:
	var chip := PanelContainer.new()
	var sb := Widgets.make_glass_pill(Color(0.08, 0.13, 0.18, 0.90), 16)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	chip.add_theme_stylebox_override("panel", sb)
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(chip)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	chip.add_child(row)
	row.add_child(Widgets.VectorIcon.new(icon_kind, Vector2(16, 16)))
	var lbl := Label.new()
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.text = init_text
	row.add_child(lbl)
	return lbl


func _send_chat() -> void:
	if chat_ctrl == null or _chat_input.text.strip_edges().is_empty():
		return
	AudioManager.play_ui_tap()
	chat_ctrl.send_room_chat(_chat_input.text)
	_chat_input.text = ""


func open_fishdex_subtab() -> void:
	_lb_submode = "fishdex"
	open_tab(0)


func open_categories_subtab() -> void:
	_lb_submode = "standings"
	open_tab(0)


func _refresh_page0() -> void:
	for sk in _lb_sub_buttons.keys():
		var sb_b: Button = _lb_sub_buttons[sk]
		var act_s: bool = (String(sk) == _lb_submode)
		sb_b.add_theme_stylebox_override("normal", Widgets.make_glass_pill(
			Color(0.18, 0.34, 0.38, 0.94) if act_s else Color(0.08, 0.12, 0.17, 0.82),
			12,
			Color(0.98, 0.82, 0.28, 0.80) if act_s else Color(0.60, 0.75, 0.88, 0.18),
			1
		))
	if _lb_submode == "hall_of_fame":
		_build_hall_of_fame_view()
	elif _lb_submode == "fishdex":
		_build_fishdex_view()
	elif lb_ctrl != null:
		_render_standings_and_categories(String(lb_ctrl.ranking_mode), lb_ctrl.entries, lb_ctrl.categories)
	else:
		_render_standings_and_categories("heaviest_single", [], {})


func _on_leaderboard_updated(_mode: String, _entries: Array) -> void:
	if _lb_submode == "standings":
		_refresh_page0()


func _render_standings_and_categories(mode: String, entries: Array, cats: Dictionary) -> void:
	if _lb_box == null:
		return
	for c in _lb_box.get_children():
		c.queue_free()
	var mode_id := "INDUK TERBERAT (C1/C2/C3) + TOTAL WILAYAH A & B" if mode == "heaviest_single" else ("TOTAL BERAT TANGKAPAN" if mode == "total_weight" else mode.to_upper())
	_tourney_lbl.text = "Sistem Penilaian: %s  •  Peserta Masuk Klasemen: %d" % [mode_id, entries.size()]

	# Authentic Galatama Championship Category Summary Grid (Induk C1/C2/C3 & Wilayah A/B)
	var cat_grid := GridContainer.new()
	cat_grid.columns = 3
	cat_grid.add_theme_constant_override("h_separation", 8)
	cat_grid.add_theme_constant_override("v_separation", 8)
	_lb_box.add_child(cat_grid)

	var c1: Dictionary = cats.get("induk_c1", {}) if typeof(cats.get("induk_c1")) == TYPE_DICTIONARY else {}
	var c2: Dictionary = cats.get("induk_c2", {}) if typeof(cats.get("induk_c2")) == TYPE_DICTIONARY else {}
	var c3: Dictionary = cats.get("induk_c3", {}) if typeof(cats.get("induk_c3")) == TYPE_DICTIONARY else {}
	var wa: Dictionary = cats.get("total_wilayah_a", {}) if typeof(cats.get("total_wilayah_a")) == TYPE_DICTIONARY else {}
	var wb: Dictionary = cats.get("total_wilayah_b", {}) if typeof(cats.get("total_wilayah_b")) == TYPE_DICTIONARY else {}
	var ribbons: Array = cats.get("ribbon_winners", []) if typeof(cats.get("ribbon_winners")) == TYPE_ARRAY else []

	# Fallback derivation from entries if offline or categories haven't populated yet
	if c1.is_empty() and entries.size() >= 1 and typeof(entries[0]) == TYPE_DICTIONARY:
		c1 = {"display_name": entries[0].get("display_name", "—"), "weight_kg": entries[0].get("best_fish_kg", 0.0), "station_id": entries[0].get("station_id", 0)}
	if c2.is_empty() and entries.size() >= 2 and typeof(entries[1]) == TYPE_DICTIONARY:
		c2 = {"display_name": entries[1].get("display_name", "—"), "weight_kg": entries[1].get("best_fish_kg", 0.0), "station_id": entries[1].get("station_id", 0)}
	if c3.is_empty() and entries.size() >= 3 and typeof(entries[2]) == TYPE_DICTIONARY:
		c3 = {"display_name": entries[2].get("display_name", "—"), "weight_kg": entries[2].get("best_fish_kg", 0.0), "station_id": entries[2].get("station_id", 0)}

	_add_category_podium_card(cat_grid, "🥇 INDUK C1 (TERBERAT I)", c1, false, Color(0.98, 0.80, 0.20))
	_add_category_podium_card(cat_grid, "🥈 INDUK C2 (TERBERAT II)", c2, false, Color(0.80, 0.88, 0.96))
	_add_category_podium_card(cat_grid, "🥉 INDUK C3 (TERBERAT III)", c3, false, Color(0.88, 0.58, 0.30))
	_add_category_podium_card(cat_grid, "🚩 TOTAL WILAYAH A (Lapak 1–25)", wa, true, Color(0.36, 0.92, 0.68))
	_add_category_podium_card(cat_grid, "🚩 TOTAL WILAYAH B (Lapak 26–50)", wb, true, Color(0.38, 0.82, 1.0))

	var rib_card := PanelContainer.new()
	rib_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rib_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.18, 0.08, 0.12, 0.90), 12, Color(0.96, 0.36, 0.38, 0.55), 1))
	cat_grid.add_child(rib_card)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 2)
	rib_card.add_child(rv)
	var r_hdr := Label.new()
	r_hdr.add_theme_font_size_override("font_size", 11)
	r_hdr.modulate = Color(1.0, 0.78, 0.48)
	r_hdr.text = "🎀 JACKPOT IKAN BERPITA"
	rv.add_child(r_hdr)
	var r_val := Label.new()
	r_val.add_theme_font_size_override("font_size", 12)
	r_val.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if ribbons.is_empty():
		r_val.modulate = Color(0.75, 0.82, 0.88)
		r_val.text = "Belum terangkat (+250G)"
	else:
		var last_r: Dictionary = ribbons[ribbons.size() - 1] if typeof(ribbons[ribbons.size() - 1]) == TYPE_DICTIONARY else {}
		r_val.modulate = Color(1.0, 0.92, 0.62)
		r_val.text = "%s (%d ekor berpita)" % [String(last_r.get("display_name", "Pemancing")), ribbons.size()]
	rv.add_child(r_val)

	if entries.is_empty():
		var empty_card := PanelContainer.new()
		empty_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.13, 0.17, 0.80), 14))
		_lb_box.add_child(empty_card)
		var el := Label.new()
		el.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		el.modulate = Color(0.75, 0.84, 0.90)
		el.text = "Belum ada tangkapan sah (kail di mulut) pada sesi ini."
		empty_card.add_child(el)
		return

	for item in entries:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = item
		var rk: int = int(e.get("rank", 0))
		var is_me: bool = (String(e.get("player_id", "")) == AuthenticationManager.player_id)
		var medal_col := Color(0.98, 0.80, 0.20) if rk == 1 else (Color(0.80, 0.86, 0.94) if rk == 2 else (Color(0.86, 0.56, 0.30) if rk == 3 else Color(0.35, 0.52, 0.62)))
		var bg_col := Color(0.11, 0.24, 0.26, 0.94) if is_me else Color(0.08, 0.13, 0.18, 0.88)

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(bg_col, 14, Color(medal_col.r, medal_col.g, medal_col.b, 0.55 if rk <= 3 or is_me else 0.18), 2 if rk == 1 or is_me else 1))
		_lb_box.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)

		var badge := PanelContainer.new()
		badge.custom_minimum_size = Vector2(42, 36)
		badge.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(medal_col.r * 0.28, medal_col.g * 0.28, medal_col.b * 0.28, 0.95), 10, medal_col, 1))
		row.add_child(badge)
		var rlbl := Label.new()
		rlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rlbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		rlbl.add_theme_font_size_override("font_size", 14)
		rlbl.modulate = medal_col.lightened(0.22)
		rlbl.text = "#%d" % rk
		badge.add_child(rlbl)

		var name_v := VBoxContainer.new()
		name_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_v.add_theme_constant_override("separation", 1)
		row.add_child(name_v)
		var nlbl := Label.new()
		nlbl.add_theme_font_size_override("font_size", 14)
		nlbl.text = String(e.get("display_name", "Pemancing")) + ("  (Anda)" if is_me else "")
		name_v.add_child(nlbl)
		var sub := Label.new()
		sub.add_theme_font_size_override("font_size", 11)
		sub.modulate = Color(0.74, 0.85, 0.92)
		sub.text = "Total Tangkapan Sah: %d ekor (%.2f kg)" % [int(e.get("total_catch_count", 0)), float(e.get("total_weight_kg", 0.0))]
		name_v.add_child(sub)

		var score_v := VBoxContainer.new()
		score_v.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(score_v)
		var best_l := Label.new()
		best_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		best_l.add_theme_font_size_override("font_size", 16)
		best_l.modulate = Color(1.0, 0.90, 0.46)
		best_l.text = "%.3f KG" % float(e.get("best_fish_kg", 0.0))
		score_v.add_child(best_l)
		var pts_l := Label.new()
		pts_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pts_l.add_theme_font_size_override("font_size", 11)
		pts_l.modulate = Color(0.55, 0.94, 0.72)
		pts_l.text = "%d Poin" % int(e.get("tournament_points", 0))
		score_v.add_child(pts_l)


func _add_category_podium_card(parent: GridContainer, title_str: String, winner: Dictionary, is_total: bool, accent: Color) -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.14, 0.19, 0.90), 12, Color(accent.r, accent.g, accent.b, 0.48), 1))
	parent.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	card.add_child(v)
	var tl := Label.new()
	tl.add_theme_font_size_override("font_size", 11)
	tl.modulate = accent.lightened(0.20)
	tl.text = title_str
	v.add_child(tl)
	var nl := Label.new()
	nl.add_theme_font_size_override("font_size", 12)
	nl.clip_text = true
	if winner.is_empty() or String(winner.get("display_name", "")).is_empty():
		nl.modulate = Color(0.70, 0.78, 0.86)
		nl.text = "Belum terisi"
	else:
		var w_kg: float = float(winner.get("total_weight_kg" if is_total else "weight_kg", winner.get("best_fish_kg", 0.0)))
		var st_id: int = int(winner.get("station_id", 0))
		var st_str: String = (" (Lapak #%d)" % st_id) if st_id > 0 else ""
		nl.modulate = Color(0.98, 0.97, 0.90)
		nl.text = "%s%s — %.3f kg" % [String(winner.get("display_name", "")), st_str, w_kg]
	v.add_child(nl)


func _build_hall_of_fame_view() -> void:
	if _lb_box == null:
		return
	for c in _lb_box.get_children():
		c.queue_free()
	_tourney_lbl.text = "PAPAN REKOR INDUKAN SEPANJANG MASA — 5 KOLAM GALATAMA INDONESIA"

	var recs: Array = RoomManager.pond_records
	if recs.is_empty():
		recs = [
			{"pond_id": "pond_jakarta_lele", "venue_name": "Kolam Utama Galatama Lele Jakarta", "holder_name": "H. Ridwan", "species_name": "Lele Galatama Sangkuriang", "weight_kg": 9.45},
			{"pond_id": "pond_subang", "venue_name": "Kolam Galatama Subang Jaya", "holder_name": "Kang Asep", "species_name": "Ikan Mas Indukan Babon", "weight_kg": 7.62},
			{"pond_id": "pond_bogor_vip", "venue_name": "Telaga Babon Bogor VIP", "holder_name": "Koh Hendra", "species_name": "Patin Jambal Galatama", "weight_kg": 11.20},
			{"pond_id": "pond_cikole", "venue_name": "Pemancingan Cikole Asri", "holder_name": "Teh Rina", "species_name": "Ikan Mas Indukan Babon", "weight_kg": 6.85},
			{"pond_id": "pond_bekasi", "venue_name": "Arena Master Monster Bekasi", "holder_name": "Bang Jampang", "species_name": "Bawal Merah Monster", "weight_kg": 12.40},
		]

	for r_item in recs:
		if typeof(r_item) != TYPE_DICTIONARY:
			continue
		var rec: Dictionary = r_item
		var sp_nm: String = String(rec.get("species_name", "Lele Galatama"))
		var fam := "carp" if "mas" in sp_nm.to_lower() else ("pacu" if "bawal" in sp_nm.to_lower() else "catfish")
		var is_cur_pond: bool = String(rec.get("pond_id", "")) == RoomManager.current_pond_id

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(
			Color(0.11, 0.22, 0.24, 0.94) if is_cur_pond else Color(0.08, 0.13, 0.18, 0.90),
			14,
			Color(0.98, 0.82, 0.24, 0.82) if is_cur_pond else Color(0.65, 0.80, 0.92, 0.24),
			2 if is_cur_pond else 1
		))
		_lb_box.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)
		row.add_child(Widgets.FishSilhouetteIcon.new(fam, true, true, Vector2(82, 50)))

		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_v.add_theme_constant_override("separation", 2)
		row.add_child(info_v)
		var v_lbl := Label.new()
		v_lbl.add_theme_font_size_override("font_size", 14)
		v_lbl.modulate = Color(1.0, 0.92, 0.56) if is_cur_pond else Color(0.96, 0.98, 1.0)
		v_lbl.text = String(rec.get("venue_name", rec.get("pond_id", "Kolam Galatama"))) + ("  •  KOLAM AKTIF" if is_cur_pond else "")
		info_v.add_child(v_lbl)
		var h_lbl := Label.new()
		h_lbl.add_theme_font_size_override("font_size", 12)
		h_lbl.modulate = Color(0.76, 0.88, 0.95)
		h_lbl.text = "Pemegang Rekor: %s  •  Spesies: %s" % [String(rec.get("holder_name", "—")), sp_nm]
		info_v.add_child(h_lbl)

		var wt_l := Label.new()
		wt_l.add_theme_font_size_override("font_size", 18)
		wt_l.modulate = Color(1.0, 0.88, 0.36)
		wt_l.text = "%.3f KG" % float(rec.get("weight_kg", 0.0))
		row.add_child(wt_l)


func _build_fishdex_view() -> void:
	if _lb_box == null:
		return
	for c in _lb_box.get_children():
		c.queue_free()

	var catalog: Array = []
	var dex_data: Dictionary = {}
	if fishing_ctrl != null:
		catalog = fishing_ctrl.FISHDEX_SPECIES
		dex_data = fishing_ctrl.fishdex_entries
	var unlocked_cnt := 0
	for sp_item in catalog:
		var sid_chk: String = String(sp_item["id"])
		if dex_data.has(sid_chk) and int(dex_data[sid_chk].get("caught_count", 0)) > 0:
			unlocked_cnt += 1
	_tourney_lbl.text = "BUKU KOLEKSI & REKOR PRIBADI PEMANCING  •  Spesies Terkumpul: %d / %d" % [unlocked_cnt, maxi(5, catalog.size())]

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_lb_box.add_child(grid)

	for sp_item in catalog:
		var sp: Dictionary = sp_item
		var sid: String = String(sp["id"])
		var fam: String = String(sp["family"])
		var rec: Dictionary = dex_data.get(sid, {})
		var cnt: int = int(rec.get("caught_count", 0))
		var best_w: float = float(rec.get("best_weight_kg", 0.0))
		var got_rib: bool = bool(rec.get("ribbon_caught", false))
		var is_un: bool = cnt > 0

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(
			Color(0.09, 0.19, 0.22, 0.94) if is_un else Color(0.07, 0.11, 0.15, 0.88),
			14,
			Color(0.36, 0.94, 0.68, 0.72) if is_un else Color(0.55, 0.68, 0.80, 0.20),
			2 if is_un else 1
		))
		grid.add_child(card)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 5)
		card.add_child(cv)

		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 10)
		cv.add_child(top)
		top.add_child(Widgets.FishSilhouetteIcon.new(fam, is_un, got_rib, Vector2(84, 52)))

		var tv := VBoxContainer.new()
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_theme_constant_override("separation", 2)
		top.add_child(tv)

		var nm := Label.new()
		nm.add_theme_font_size_override("font_size", 13)
		nm.modulate = Color(1.0, 0.94, 0.72) if is_un else Color(0.75, 0.82, 0.88)
		nm.text = String(sp["name"]) + (" 🎀" if got_rib else "")
		tv.add_child(nm)

		var st_lbl := Label.new()
		st_lbl.add_theme_font_size_override("font_size", 11)
		st_lbl.modulate = Color(0.48, 0.98, 0.72) if is_un else Color(0.68, 0.76, 0.84)
		st_lbl.text = ("Rekor Pribadi: %.3f KG  •  %d ekor sah" % [best_w, cnt]) if is_un else "Belum pernah dinaikkan (Sah di Mulut)"
		tv.add_child(st_lbl)

		var tip_l := Label.new()
		tip_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tip_l.add_theme_font_size_override("font_size", 10)
		tip_l.modulate = Color(0.78, 0.88, 0.94)
		tip_l.text = "%s\n💡 %s" % [String(sp["habitat"]), String(sp["tip"])]
		cv.add_child(tip_l)


func _on_tourney_state(st: String, rem_sec: int) -> void:
	if _tourney_lbl != null:
		_tourney_lbl.text = "TURNAMEN [%s]  •  Sisa Waktu Ronde: %02d:%02d" % [st.to_upper(), rem_sec / 60, rem_sec % 60]


func _on_chat_received(sender_id: String, disp_name: String, clan_tag: String, channel: String, text: String) -> void:
	if _chat_log == null:
		return
	var is_me: bool = (sender_id == AuthenticationManager.player_id)
	var is_whisper: bool = (channel == "whisper")
	var bg := Color(0.11, 0.27, 0.25, 0.92) if is_me else (Color(0.20, 0.12, 0.28, 0.92) if is_whisper else Color(0.09, 0.15, 0.20, 0.90))
	var brd := Color(0.32, 0.94, 0.65, 0.45) if is_me else (Color(0.84, 0.56, 1.0, 0.48) if is_whisper else Color(0.62, 0.78, 0.90, 0.20))

	var bubble := PanelContainer.new()
	bubble.add_theme_stylebox_override("panel", Widgets.make_glass_pill(bg, 14, brd, 1))
	_chat_log.add_child(bubble)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	bubble.add_child(row)

	var msg_v := VBoxContainer.new()
	msg_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	msg_v.add_theme_constant_override("separation", 2)
	row.add_child(msg_v)

	var author := Label.new()
	author.add_theme_font_size_override("font_size", 11)
	author.modulate = Color(0.58, 0.96, 0.76) if is_me else (Color(0.92, 0.72, 1.0) if is_whisper else Color(0.98, 0.84, 0.38))
	var prefix: String = ("[%s] " % clan_tag) if not clan_tag.is_empty() else ""
	var ch_tag: String = "BISIKAN • " if is_whisper else ""
	author.text = "%s%s%s" % [ch_tag, prefix, disp_name]
	msg_v.add_child(author)

	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 13)
	body.text = text
	msg_v.add_child(body)

	if not is_me and chat_ctrl != null:
		var act_box := HBoxContainer.new()
		act_box.add_theme_constant_override("separation", 4)
		row.add_child(act_box)
		var rep_btn := Button.new()
		rep_btn.text = "Lapor"
		rep_btn.add_theme_font_size_override("font_size", 11)
		rep_btn.pressed.connect(func(): chat_ctrl.report_chat_message(sender_id, text, "chat_abuse"))
		act_box.add_child(rep_btn)

		var blk_btn := Button.new()
		blk_btn.text = "Blokir"
		blk_btn.add_theme_font_size_override("font_size", 11)
		blk_btn.pressed.connect(func(): chat_ctrl.block_player(sender_id))
		act_box.add_child(blk_btn)

	while _chat_log.get_child_count() > 40:
		var oldest := _chat_log.get_child(0)
		_chat_log.remove_child(oldest)
		oldest.queue_free()


func _rebuild_shop_tab() -> void:
	if _shop_box == null:
		return
	for c in _shop_box.get_children():
		c.queue_free()

	for fk in _filter_buttons.keys():
		var fb: Button = _filter_buttons[fk]
		var active_f: bool = (String(fk) == _shop_filter)
		fb.add_theme_stylebox_override("normal", Widgets.make_glass_pill(
			Color(0.18, 0.34, 0.38, 0.94) if active_f else Color(0.08, 0.12, 0.17, 0.82),
			12,
			Color(0.98, 0.82, 0.28, 0.78) if active_f else Color(0.60, 0.75, 0.88, 0.18),
			1
		))

	# 1. Top Featured Tournament Passes & Fast Craft Banner Cards
	if _shop_filter == "all":
		var pass_grid := GridContainer.new()
		pass_grid.columns = 3
		pass_grid.add_theme_constant_override("h_separation", 8)
		pass_grid.add_theme_constant_override("v_separation", 8)
		_shop_box.add_child(pass_grid)

		_add_featured_pass_card(
			pass_grid,
			"ticket",
			Color(0.96, 0.36, 0.34),
			"Tiket Turnamen",
			"Akses 1 sesi turnamen resmi",
			"150 Gold",
			func(): InventoryController.buy_tickets(1, "gold")
		)
		_add_featured_pass_card(
			pass_grid,
			"vip",
			Color(0.98, 0.80, 0.22),
			"VIP Galatama 7 Hari",
			"Lencana VIP & kolam Bogor VIP",
			"50 Berlian",
			func(): InventoryController.buy_vip(7)
		)
		_add_featured_pass_card(
			pass_grid,
			"bait",
			Color(0.32, 0.90, 0.62),
			"Paket Oplosan Babon",
			"Racik 2 Pelet + 1 Essen Pandan",
			"Racik Cepat",
			func(): InventoryController.craft_oplosan("Oplosan Pandan Subang", {"ing_pelet_halus": 2, "ing_essen_pandan": 1}, "ikan_mas_babon")
		)

	var owned_set: Dictionary = {}
	for o in InventoryController.owned_equipment:
		if typeof(o) == TYPE_DICTIONARY:
			owned_set[String(o.get("equipment_id", ""))] = true

	var equipped_ids: Dictionary = {}
	for lk in InventoryController.equipped_loadout.keys():
		equipped_ids[String(InventoryController.equipped_loadout[lk])] = true

	# 2. 2-Column Visual Equipment & Cosmetic Armory Cards
	if _shop_filter in ["all", "rod_reel", "line_cosmetic"]:
		var eq_list: Array = InventoryController.shop_catalog.get("equipment", [])
		var filtered_eq: Array = []
		for item in eq_list:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var cat: String = String(item.get("category", "")).to_lower()
			if _shop_filter == "rod_reel" and not (cat in ["rod", "reel"]):
				continue
			if _shop_filter == "line_cosmetic" and (cat in ["rod", "reel"]):
				continue
			filtered_eq.append(item)

		var cat_rank := {"rod": 0, "reel": 1, "line": 2, "hook": 3, "skin": 4, "hat": 5, "cosmetic": 6}
		filtered_eq.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ra: int = int(cat_rank.get(String(a.get("category", "")).to_lower(), 9))
			var rb: int = int(cat_rank.get(String(b.get("category", "")).to_lower(), 9))
			if ra != rb:
				return ra < rb
			return int(a.get("min_level", 1)) < int(b.get("min_level", 1))
		)

		if not filtered_eq.is_empty():
			var sec_lbl := Label.new()
			sec_lbl.add_theme_font_size_override("font_size", 13)
			sec_lbl.modulate = Color(0.96, 0.86, 0.54)
			sec_lbl.text = "PERLENGKAPAN JORAN, REEL, SENAR & JERSEY KLUB"
			_shop_box.add_child(sec_lbl)

			var eq_grid := GridContainer.new()
			eq_grid.columns = 2
			eq_grid.add_theme_constant_override("h_separation", 10)
			eq_grid.add_theme_constant_override("v_separation", 10)
			_shop_box.add_child(eq_grid)

			for eq_item in filtered_eq:
				var eq: Dictionary = eq_item
				_add_equipment_visual_card(eq_grid, eq, owned_set, equipped_ids)

	# 3. 2-Column Visual Bait Ingredients & Prepared Oplosan Stock Cards
	if _shop_filter in ["all", "ingredients"]:
		var ing_stock: Dictionary = {}
		var prepared_baits: Array = []
		for st_item in InventoryController.inventory_items:
			if typeof(st_item) != TYPE_DICTIONARY:
				continue
			var st: Dictionary = st_item
			var itype: String = String(st.get("item_type", ""))
			if itype == "bait_ingredient":
				ing_stock[String(st.get("item_id", ""))] = int(st.get("quantity", 0))
			elif itype == "prepared_bait":
				prepared_baits.append(st)

		var ing_list: Array = InventoryController.shop_catalog.get("bait_ingredients", [])
		if not ing_list.is_empty():
			var ing_hdr := Label.new()
			ing_hdr.add_theme_font_size_override("font_size", 13)
			ing_hdr.modulate = Color(0.96, 0.86, 0.54)
			ing_hdr.text = "BAHAN BAKU RACIKAN UMPAN & ESSEN GALATAMA"
			_shop_box.add_child(ing_hdr)

			var ing_grid := GridContainer.new()
			ing_grid.columns = 2
			ing_grid.add_theme_constant_override("h_separation", 10)
			ing_grid.add_theme_constant_override("v_separation", 8)
			_shop_box.add_child(ing_grid)

			for raw_ing in ing_list:
				if typeof(raw_ing) != TYPE_DICTIONARY:
					continue
				var ing: Dictionary = raw_ing
				var ing_id: String = String(ing.get("id", ""))
				var owned_qty: int = int(ing_stock.get(ing_id, 0))
				var price_g: int = int(ing.get("gold_price", 20))

				var icard := PanelContainer.new()
				icard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				icard.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.14, 0.19, 0.90), 14, Color(0.65, 0.82, 0.94, 0.22), 1))
				ing_grid.add_child(icard)

				var irow := HBoxContainer.new()
				irow.add_theme_constant_override("separation", 10)
				icard.add_child(irow)

				var art := Widgets.IngredientArtIcon.new(ing_id)
				art.custom_minimum_size = Vector2(48, 48)
				irow.add_child(art)

				var iv := VBoxContainer.new()
				iv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				iv.add_theme_constant_override("separation", 2)
				irow.add_child(iv)

				var iname := Label.new()
				iname.add_theme_font_size_override("font_size", 13)
				iname.text = String(ing.get("name", ing_id))
				iv.add_child(iname)

				var isub := Label.new()
				isub.add_theme_font_size_override("font_size", 11)
				isub.modulate = Color(0.62, 0.92, 0.74) if owned_qty > 0 else Color(0.76, 0.82, 0.88)
				isub.text = "Stok Tas: %d pcs  •  %d Gold/pcs" % [owned_qty, price_g]
				iv.add_child(isub)

				var bbtn := Button.new()
				bbtn.text = "+3 (%dG)" % (price_g * 3)
				bbtn.custom_minimum_size = Vector2(82, 34)
				bbtn.add_theme_font_size_override("font_size", 12)
				Style.primary(bbtn)
				bbtn.pressed.connect(func():
					AudioManager.play_ui_tap()
					InventoryController.buy_ingredient(ing_id, 3)
				)
				irow.add_child(bbtn)

		if not prepared_baits.is_empty():
			var pb_hdr := Label.new()
			pb_hdr.add_theme_font_size_override("font_size", 13)
			pb_hdr.modulate = Color(0.56, 0.96, 0.76)
			pb_hdr.text = "STOK UMPAN OPLOSAN SIAP PAKAI DI TAS ANDA"
			_shop_box.add_child(pb_hdr)

			var pb_grid := GridContainer.new()
			pb_grid.columns = 2
			pb_grid.add_theme_constant_override("h_separation", 10)
			pb_grid.add_theme_constant_override("v_separation", 8)
			_shop_box.add_child(pb_grid)

			var active_bait: String = String(InventoryController.equipped_loadout.get("bait_id", ""))
			for pb in prepared_baits:
				var bid: String = String(pb.get("item_id", ""))
				var bqty: int = int(pb.get("quantity", 0))
				var is_eq_b: bool = (bid == active_bait)
				var bcard := PanelContainer.new()
				bcard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				bcard.add_theme_stylebox_override("panel", Widgets.make_glass_pill(
					Color(0.10, 0.23, 0.22, 0.92) if is_eq_b else Color(0.08, 0.14, 0.18, 0.88),
					14,
					Color(0.32, 0.96, 0.64, 0.65) if is_eq_b else Color(0.65, 0.82, 0.92, 0.20),
					1
				))
				pb_grid.add_child(bcard)

				var brow := HBoxContainer.new()
				brow.add_theme_constant_override("separation", 10)
				bcard.add_child(brow)
				brow.add_child(Widgets.GearArtIcon.new("bait", Color(0.34, 0.94, 0.64), Vector2(44, 44)))

				var bv := VBoxContainer.new()
				bv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				brow.add_child(bv)
				var bl := Label.new()
				bl.clip_text = true
				bl.add_theme_font_size_override("font_size", 12)
				bl.text = bid.trim_prefix("bait_").replace("_", " ").capitalize()
				bv.add_child(bl)
				var bq := Label.new()
				bq.add_theme_font_size_override("font_size", 11)
				bq.modulate = Color(0.76, 0.90, 0.86)
				bq.text = "Sisa Stok: %d porsi" % bqty
				bv.add_child(bq)

				var ebtn := Button.new()
				ebtn.text = "Aktif ✓" if is_eq_b else "Pakai"
				ebtn.disabled = is_eq_b
				ebtn.custom_minimum_size = Vector2(74, 32)
				ebtn.pressed.connect(func():
					AudioManager.play_ui_tap()
					InventoryController.equip_bait(bid)
				)
				brow.add_child(ebtn)


func _add_featured_pass_card(parent: GridContainer, icon_kind: String, accent: Color, title_str: String, sub_str: String, cta_str: String, on_tap: Callable) -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.09, 0.15, 0.21, 0.92), 14, Color(accent.r, accent.g, accent.b, 0.45), 1))
	parent.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	v.add_child(h)
	if icon_kind == "ticket":
		h.add_child(Widgets.VectorIcon.new("ticket", Vector2(28, 28)))
	else:
		h.add_child(Widgets.GearArtIcon.new(icon_kind, accent, Vector2(36, 36)))

	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_theme_constant_override("separation", 1)
	h.add_child(tv)
	var tl := Label.new()
	tl.add_theme_font_size_override("font_size", 13)
	tl.text = title_str
	tv.add_child(tl)
	var sl := Label.new()
	sl.add_theme_font_size_override("font_size", 10)
	sl.modulate = Color(0.75, 0.85, 0.92)
	sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sl.text = sub_str
	tv.add_child(sl)

	var btn := Button.new()
	btn.text = cta_str
	btn.custom_minimum_size = Vector2(0, 30)
	btn.add_theme_font_size_override("font_size", 12)
	Style.primary(btn)
	btn.pressed.connect(func():
		AudioManager.play_ui_tap()
		on_tap.call()
	)
	v.add_child(btn)


func _add_equipment_visual_card(parent: GridContainer, eq: Dictionary, owned_set: Dictionary, equipped_ids: Dictionary) -> void:
	var eq_id: String = String(eq.get("id", ""))
	var cat: String = String(eq.get("category", "rod")).to_lower()
	var is_owned: bool = owned_set.has(eq_id)
	var is_equipped: bool = equipped_ids.has(eq_id)
	var min_lv: int = int(eq.get("min_level", 1))
	var strength_kg: float = float(eq.get("max_tension_kg", 0.0))
	var cast_bonus_m: float = float(eq.get("cast_distance_m", 0.0))
	var drag_smooth: float = float(eq.get("drag_smoothness", 0.0))
	var gold_p: int = int(eq.get("gold_price", 0))
	var dia_p: int = int(eq.get("diamond_price", 0))

	var accent := Color(0.98, 0.78, 0.22)
	if cat == "reel":
		accent = Color(0.36, 0.84, 1.0)
	elif cat == "line":
		accent = Color(0.38, 0.96, 0.74)
	elif cat in ["hat", "skin", "cosmetic"]:
		accent = Color(0.96, 0.52, 0.32)

	var bg := Color(0.10, 0.23, 0.23, 0.95) if is_equipped else Color(0.08, 0.13, 0.19, 0.92)
	var brd := Color(0.30, 0.96, 0.62, 0.85) if is_equipped else (Color(accent.r, accent.g, accent.b, 0.42) if is_owned else Color(0.62, 0.78, 0.92, 0.20))

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(bg, 15, brd, 2 if is_equipped else 1))
	parent.add_child(card)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	v.add_child(top)
	top.add_child(Widgets.GearArtIcon.new(cat, accent, Vector2(52, 52)))

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 2)
	top.add_child(title_col)

	var nm := Label.new()
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nm.add_theme_font_size_override("font_size", 13)
	nm.text = String(eq.get("name", eq_id))
	title_col.add_child(nm)

	var meta := Label.new()
	meta.add_theme_font_size_override("font_size", 11)
	meta.modulate = Color(0.45, 0.98, 0.68) if is_equipped else Color(0.74, 0.84, 0.92)
	var cat_map := {"rod": "Joran", "reel": "Spinning Reel", "line": "Senar Utama", "hook": "Mata Kail", "hat": "Topi", "skin": "Jersey Klub", "cosmetic": "Atribut Pemancing"}
	var cat_label: String = String(cat_map.get(cat, cat.capitalize()))
	meta.text = "%s  •  Min. Lv.%d%s" % [cat_label, min_lv, "  •  TERPASANG" if is_equipped else ("  •  DIMILIKI" if is_owned else "")]
	title_col.add_child(meta)

	# Visual Comparative Stat Bars
	if strength_kg > 0.0:
		_add_stat_bar(v, "Beban Maks", "%.1f kg" % strength_kg, clampf(strength_kg / 24.0, 0.1, 1.0), accent)
	if cast_bonus_m > 0.0:
		_add_stat_bar(v, "Jangkauan", "%.0f m" % cast_bonus_m, clampf(cast_bonus_m / 26.0, 0.1, 1.0), Color(0.36, 0.86, 1.0))
	elif drag_smooth > 0.0:
		_add_stat_bar(v, "Halus Drag", "%d%%" % int(round(drag_smooth * 100.0)), clampf(drag_smooth, 0.1, 1.0), Color(0.38, 0.94, 0.68))

	var cta := Button.new()
	cta.custom_minimum_size = Vector2(0, 32)
	cta.add_theme_font_size_override("font_size", 12)
	if is_equipped:
		cta.text = "Sedang Dipakai ✓"
		cta.disabled = true
	elif is_owned:
		cta.text = "Pasang Perlengkapan"
		Style.primary(cta)
		cta.pressed.connect(func():
			AudioManager.play_ui_tap()
			InventoryController.equip_gear(eq_id)
		)
	elif dia_p > 0 and gold_p <= 0:
		cta.text = "Beli (%d Berlian)" % dia_p
		Style.primary(cta)
		cta.pressed.connect(func():
			AudioManager.play_ui_tap()
			InventoryController.buy_equipment(eq_id, "diamond")
		)
	else:
		cta.text = "Beli (%s Gold)" % Widgets.format_idr_number(gold_p)
		Style.primary(cta)
		cta.pressed.connect(func():
			AudioManager.play_ui_tap()
			InventoryController.buy_equipment(eq_id, "gold")
		)
	v.add_child(cta)


func _add_stat_bar(parent: VBoxContainer, stat_name: String, val_text: String, ratio: float, fill_col: Color) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)

	var sl := Label.new()
	sl.custom_minimum_size = Vector2(68, 0)
	sl.add_theme_font_size_override("font_size", 10)
	sl.modulate = Color(0.76, 0.85, 0.92)
	sl.text = stat_name
	row.add_child(sl)

	var pb := ProgressBar.new()
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pb.custom_minimum_size = Vector2(0, 7)
	pb.show_percentage = false
	pb.max_value = 1.0
	pb.value = clampf(ratio, 0.05, 1.0)
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = Color(0.05, 0.08, 0.11, 0.92)
	bg_sb.set_corner_radius_all(4)
	var fg_sb := StyleBoxFlat.new()
	fg_sb.bg_color = fill_col
	fg_sb.set_corner_radius_all(4)
	pb.add_theme_stylebox_override("background", bg_sb)
	pb.add_theme_stylebox_override("fill", fg_sb)
	row.add_child(pb)

	var vl := Label.new()
	vl.custom_minimum_size = Vector2(46, 0)
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vl.add_theme_font_size_override("font_size", 10)
	vl.modulate = Color(0.96, 0.95, 0.84)
	vl.text = val_text
	row.add_child(vl)


func _rebuild_social_tab() -> void:
	if _social_box == null:
		return
	for c in _social_box.get_children():
		c.queue_free()

	# 1. Angler Identity Card
	var prof_card := PanelContainer.new()
	prof_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.09, 0.16, 0.21, 0.92), 16, Color(0.98, 0.80, 0.24, 0.42), 1))
	_social_box.add_child(prof_card)

	var my_id_row := HBoxContainer.new()
	my_id_row.add_theme_constant_override("separation", 12)
	prof_card.add_child(my_id_row)
	my_id_row.add_child(Widgets.AvatarBadge.new())

	var id_v := VBoxContainer.new()
	id_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	my_id_row.add_child(id_v)
	var nm_l := Label.new()
	nm_l.add_theme_font_size_override("font_size", 15)
	nm_l.text = "%s  •  Lv.%d" % [AuthenticationManager.display_name, maxi(1, int(AuthenticationManager.profile_data.get("level", 1)))]
	id_v.add_child(nm_l)
	var id_lbl := Label.new()
	id_lbl.add_theme_font_size_override("font_size", 11)
	id_lbl.modulate = Color(0.74, 0.86, 0.94)
	id_lbl.text = "ID Pemancing: %s" % AuthenticationManager.player_id
	id_v.add_child(id_lbl)

	var copy_btn := Button.new()
	copy_btn.text = "Salin ID"
	copy_btn.custom_minimum_size = Vector2(88, 34)
	copy_btn.pressed.connect(func():
		DisplayServer.clipboard_set(AuthenticationManager.player_id)
		_set_feedback("Player ID disalin ke clipboard!")
	)
	my_id_row.add_child(copy_btn)

	# 1B. Character Appearance Customization Strip (Jersey & Headgear synced safely with multiplayer)
	var cust_card := PanelContainer.new()
	cust_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.14, 0.19, 0.90), 15, Color(0.45, 0.85, 0.95, 0.35), 1))
	_social_box.add_child(cust_card)
	var cust_v := VBoxContainer.new()
	cust_v.add_theme_constant_override("separation", 6)
	cust_card.add_child(cust_v)
	var cust_hdr := Label.new()
	cust_hdr.add_theme_font_size_override("font_size", 13)
	cust_hdr.modulate = Color(0.96, 0.88, 0.56)
	cust_hdr.text = "KUSTOMISASI PEMANCING (JERSEY & TOPI)"
	cust_v.add_child(cust_hdr)

	var cust_row := HBoxContainer.new()
	cust_row.add_theme_constant_override("separation", 6)
	cust_v.add_child(cust_row)
	var cur_app: Dictionary = AuthenticationManager.profile_data.get("appearance", {})
	var active_skin: String = String(cur_app.get("character_skin", "angler_jacket_blue"))
	var active_hat: String = String(cur_app.get("hat_cosmetic", "cap_galatama"))
	for spair in [
		["angler_jacket_blue", "Jersey Galatama"],
		["angler_batik_gold", "Batik Emas"],
		["angler_emerald_subang", "Subang Hijau"],
		["angler_navy_pro", "Navy Pro"],
	]:
		var sid: String = String(spair[0])
		var sb := Button.new()
		sb.text = String(spair[1])
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.add_theme_font_size_override("font_size", 11)
		sb.disabled = (sid == active_skin)
		sb.pressed.connect(func():
			AudioManager.play_ui_tap()
			if typeof(AuthenticationManager.profile_data.get("appearance")) != TYPE_DICTIONARY:
				AuthenticationManager.profile_data["appearance"] = {}
			AuthenticationManager.profile_data["appearance"]["character_skin"] = sid
			if RoomManager._local_player != null and RoomManager._local_player.get("_humanoid") != null:
				RoomManager._local_player._humanoid.apply_appearance(sid, active_hat, false)
			_set_feedback("Gaya jersey diubah ke %s!" % String(spair[1]))
			_rebuild_social_tab()
		)
		cust_row.add_child(sb)

	var hat_row := HBoxContainer.new()
	hat_row.add_theme_constant_override("separation", 6)
	cust_v.add_child(hat_row)
	for hpair in [["cap_galatama", "Topi Galatama"], ["caping_sunda", "Caping Bambu Sunda"]]:
		var hid: String = String(hpair[0])
		var hb := Button.new()
		hb.text = String(hpair[1])
		hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_theme_font_size_override("font_size", 11)
		hb.disabled = (hid == active_hat)
		hb.pressed.connect(func():
			AudioManager.play_ui_tap()
			if typeof(AuthenticationManager.profile_data.get("appearance")) != TYPE_DICTIONARY:
				AuthenticationManager.profile_data["appearance"] = {}
			AuthenticationManager.profile_data["appearance"]["hat_cosmetic"] = hid
			if RoomManager._local_player != null and RoomManager._local_player.get("_humanoid") != null:
				RoomManager._local_player._humanoid.apply_appearance(active_skin, hid, false)
			_set_feedback("Penutup kepala diubah ke %s!" % String(hpair[1]))
			_rebuild_social_tab()
		)
		hat_row.add_child(hb)

	# 2. Friends & Room Invitation Section
	var f_card := PanelContainer.new()
	f_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.13, 0.18, 0.90), 15))
	_social_box.add_child(f_card)
	var fv := VBoxContainer.new()
	fv.add_theme_constant_override("separation", 8)
	f_card.add_child(fv)

	var f_hdr := Label.new()
	f_hdr.add_theme_font_size_override("font_size", 14)
	f_hdr.modulate = Color(0.96, 0.86, 0.54)
	f_hdr.text = "TEMAN MANCING & UNDANGAN LAPAK"
	fv.add_child(f_hdr)

	var add_f_row := HBoxContainer.new()
	add_f_row.add_theme_constant_override("separation", 8)
	fv.add_child(add_f_row)
	var f_in := LineEdit.new()
	f_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f_in.placeholder_text = "Tempel Player ID teman untuk mengundang..."
	add_f_row.add_child(f_in)
	var f_btn := Button.new()
	f_btn.text = "Tambah Teman"
	Style.primary(f_btn)
	f_btn.pressed.connect(func(): if chat_ctrl != null: chat_ctrl.send_friend_request(f_in.text))
	add_f_row.add_child(f_btn)

	if chat_ctrl != null:
		for f_item in chat_ctrl.friends_list:
			if typeof(f_item) != TYPE_DICTIONARY:
				continue
			var f: Dictionary = f_item
			var fid: String = String(f.get("friend_user_id", ""))
			var st: String = String(f.get("status", ""))
			var is_on: bool = bool(f.get("online", false))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			fv.add_child(row)
			var lbl := Label.new()
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.modulate = Color(0.58, 0.96, 0.74) if is_on else Color(0.84, 0.88, 0.92)
			lbl.text = "%s %s [%s]" % ["●" if is_on else "○", String(f.get("display_name", "")), st.to_upper()]
			row.add_child(lbl)
			if st == "pending" and String(f.get("initiated_by", "")) != AuthenticationManager.player_id:
				var acc_b := Button.new()
				acc_b.text = "Terima"
				acc_b.pressed.connect(func(): chat_ctrl.accept_friend_request(fid))
				row.add_child(acc_b)
			elif st == "accepted" and not RoomManager.current_room_id.is_empty():
				var inv_b := Button.new()
				inv_b.text = "Undang ke Kolam"
				inv_b.pressed.connect(func(): chat_ctrl.invite_friend_to_current_room(fid))
				row.add_child(inv_b)

	# 3. Galatama Clans Directory
	var cl_card := PanelContainer.new()
	cl_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.13, 0.18, 0.90), 15))
	_social_box.add_child(cl_card)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 8)
	cl_card.add_child(cv)

	var clan_hdr := Label.new()
	clan_hdr.add_theme_font_size_override("font_size", 14)
	clan_hdr.modulate = Color(0.96, 0.86, 0.54)
	clan_hdr.text = "KLUB & KLAN GALATAMA INDONESIA"
	cv.add_child(clan_hdr)

	var c_row := HBoxContainer.new()
	c_row.add_theme_constant_override("separation", 8)
	cv.add_child(c_row)
	var tag_in := LineEdit.new()
	tag_in.custom_minimum_size = Vector2(96, 0)
	tag_in.placeholder_text = "TAG (JKT)"
	tag_in.max_length = 6
	c_row.add_child(tag_in)
	var cname_in := LineEdit.new()
	cname_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cname_in.placeholder_text = "Nama Klub Galatama Baru"
	c_row.add_child(cname_in)
	var c_create := Button.new()
	c_create.text = "Bentuk Klub"
	Style.primary(c_create)
	c_create.pressed.connect(func(): if chat_ctrl != null: chat_ctrl.create_clan(tag_in.text, cname_in.text))
	c_row.add_child(c_create)

	if chat_ctrl != null:
		for cl_item in chat_ctrl.clans_list:
			if typeof(cl_item) != TYPE_DICTIONARY:
				continue
			var cl: Dictionary = cl_item
			var cid: String = String(cl.get("id", ""))
			var crow := HBoxContainer.new()
			crow.add_theme_constant_override("separation", 8)
			cv.add_child(crow)
			var clbl := Label.new()
			clbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			clbl.text = "[%s] %s  •  %d Anggota" % [String(cl.get("tag", "")), String(cl.get("name", "")), int(cl.get("member_count", 1))]
			crow.add_child(clbl)
			var jbtn := Button.new()
			jbtn.text = "Gabung"
			jbtn.pressed.connect(func(): chat_ctrl.join_clan(cid))
			crow.add_child(jbtn)

	# 4. Google Account Recovery Linking
	var link_card := PanelContainer.new()
	link_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.13, 0.18, 0.90), 15))
	_social_box.add_child(link_card)
	var lv := HBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	link_card.add_child(lv)
	var g_in := LineEdit.new()
	g_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g_in.placeholder_text = "Token Google Sign-In untuk cadangkan progres akun Guest..."
	lv.add_child(g_in)
	var g_btn := Button.new()
	g_btn.text = "Tautkan Google"
	g_btn.pressed.connect(func():
		if not g_in.text.strip_edges().is_empty():
			AuthenticationManager.link_guest_to_google(g_in.text.strip_edges())
	)
	lv.add_child(g_btn)
