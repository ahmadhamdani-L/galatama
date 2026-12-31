extends PanelContainer
## Modern Mobile Visual-Card Drawer Modal for GALATAMA INDONESIA ONLINE:
## 0) Klasemen Turnamen (Ranked Medal Cards + Live Timer)
## 1) Chat Kolam & Bisikan (Styled Glass Chat Bubbles + Moderation Chips)
## 2) Toko & Gear (2-Column Illustrated Tackle/Cosmetic Cards + Comparative Stat Bars + Ingredient/Oplosan Grid)
## 3) Komunitas & Akun (Profile ID Card, Friends Online Presence & Room Invite, Clan Directory, Google Link)

const Album := preload("res://scripts/ui/TrophyAlbum.gd")
const Style := preload("res://scripts/ui/GalatamaStyle.gd")
const Widgets := preload("res://scripts/ui/PremiumWidgets.gd")

signal open_situation_quiz_requested

var chat_ctrl: Node = null
var lb_ctrl: Node = null
var tourney_ctrl: Node = null
var fishing_ctrl: Node = null

var _drawer_tween: Tween
var _active_tab: int = 0
var _lb_submode: String = "standings"
var _inspect_popup: PanelContainer
var _inspect_title_lbl: Label
var _inspect_body_lbl: Label
var _shop_alert_backdrop: ColorRect
var _shop_alert_popup: PanelContainer
var _shop_alert_title_lbl: Label
var _shop_alert_body_lbl: Label
var _shop_alert_quests_btn: Button
var _shop_alert_ok_btn: Button
var _cached_achievements: Array = [] # standings | hall_of_fame | fishdex
var _lb_sub_buttons: Dictionary = {}
var _shop_filter: String = "all" # all | rod_reel | line_bait | ingredients

var _nav_buttons: Array[Button] = []
var _pages: Array[Control] = []
var _filter_buttons: Dictionary = {}

var _gold_chip_lbl: Label
var _dia_chip_lbl: Label
var _tix_chip_lbl: Label
var _feedback_lbl: Label
var _brand_lbl: Label
var _close_btn: Button

var _photo_preview: Button
var _lb_box: VBoxContainer
var _tourney_lbl: Label
var _chat_log: VBoxContainer
var _chat_input: LineEdit
var _chat_send_btn: Button
var _qc_buttons: Dictionary = {}
var _shop_box: VBoxContainer
var _social_box: VBoxContainer
var _quests_box: VBoxContainer
var _guide_box: VBoxContainer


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
	visibility_changed.connect(func():
		if not visible:
			close_photo_preview()
	)

	if lb_ctrl != null:
		lb_ctrl.leaderboard_updated.connect(_on_leaderboard_updated)
		if lb_ctrl.has_signal("categories_updated"):
			lb_ctrl.categories_updated.connect(func(_c): if _lb_submode == "standings": _refresh_page0())
	if fishing_ctrl != null and fishing_ctrl.has_signal("fishdex_updated"):
		fishing_ctrl.fishdex_updated.connect(func(_e): if _active_tab == 0 and _lb_submode == "fishdex": _refresh_page0())
	RoomManager.pond_records_updated.connect(func(_r): if _active_tab == 0 and _lb_submode == "hall_of_fame": _refresh_page0())
	if tourney_ctrl != null:
		tourney_ctrl.tournament_state_changed.connect(_on_tourney_state)
	if lb_ctrl != null and lb_ctrl.has_signal("global_leaderboard_updated"):
		lb_ctrl.global_leaderboard_updated.connect(func(_s, _e):
			if _lb_submode == "global_rank":
				_refresh_page0()
		)
	if lb_ctrl != null and lb_ctrl.has_signal("my_catches_updated"):
		lb_ctrl.my_catches_updated.connect(func(_c):
			if _lb_submode == "my_catches":
				_refresh_page0()
		)
	if chat_ctrl != null:
		chat_ctrl.chat_message_received.connect(_on_chat_received)
		chat_ctrl.friends_updated.connect(func(_f): _rebuild_social_tab())
		chat_ctrl.clans_updated.connect(func(_c): _rebuild_social_tab())
		chat_ctrl.bait_trades_updated.connect(func(_t): _rebuild_social_tab())
		chat_ctrl.clan_war_matches_updated.connect(func(_m): _rebuild_social_tab())
		chat_ctrl.social_feedback.connect(func(msg): _set_feedback(String(msg)))

	InventoryController.mobile_changed.connect(func():
		if visible:
			_rebuild_shop_tab()
			_rebuild_social_tab()
			_rebuild_quests_tab()
	)
	InventoryController.shop_catalog_loaded.connect(func(_c): _rebuild_shop_tab())
	InventoryController.inventory_loaded.connect(func(_i, _p): _rebuild_shop_tab())
	InventoryController.action_feedback.connect(func(msg): _set_feedback(String(msg)))
	EconomyController.balances_updated.connect(func(_g, _d, _t): _refresh_wallet_chips())
	AuthenticationManager.account_linked.connect(func(_p):
		_set_feedback(LocalizationManager.t("soc_google_linked_ok") if LocalizationManager != null else "Akun Guest berhasil ditautkan ke Google!")
		_rebuild_social_tab()
	)
	_refresh_wallet_chips()
	InventoryController.retention_updated.connect(func(_r, _a):
		if visible and _active_tab == 2:
			_rebuild_shop_tab()
		elif visible and _active_tab == 4:
			_rebuild_quests_tab()
	)
	InventoryController.season_pass_updated.connect(func(_sp: Dictionary):
		if visible and _active_tab == 4:
			_rebuild_quests_tab()
	)
	InventoryController.season_info_updated.connect(func(_s: Dictionary, _r: Array):
		if visible and _active_tab == 4:
			_rebuild_quests_tab()
	)
	InventoryController.pond_presets_updated.connect(func():
		if visible and _active_tab == 2:
			_rebuild_shop_tab()
	)
	InventoryController.clan_war_updated.connect(func(_entries: Array):
		if visible and _active_tab == 3:
			_rebuild_social_tab()
	)
	if LocalizationManager != null:
		LocalizationManager.language_changed.connect(func(_l):
			_refresh_nav_tab_labels()
			if visible and _active_tab == 0:
				_refresh_page0()
			elif visible and _active_tab == 2:
				_rebuild_shop_tab()
			elif visible and _active_tab == 3:
				_rebuild_social_tab()
			elif visible and _active_tab == 4:
				_rebuild_quests_tab()
			elif visible and _active_tab == 5:
				_rebuild_guide_tab()
		)


func open_tab(tab_idx: int) -> void:
	z_index = 120
	if get_parent() != null:
		get_parent().move_child(self, get_parent().get_child_count() - 1)
	visible = true
	pivot_offset = size * 0.5
	if _drawer_tween != null:
		_drawer_tween.kill()
	modulate.a = 0.0
	_drawer_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_drawer_tween.tween_property(self, "modulate:a", 1.0, 0.16)
	_drawer_tween.tween_property(self, "scale", Vector2.ONE, 0.18).from(Vector2(0.96, 0.96))
	_refresh_wallet_chips()
	_select_tab(clampi(tab_idx, 0, maxi(0, _pages.size() - 1)))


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

	var is_online: bool = NetworkManager.is_socket_authenticated()
	if _feedback_lbl != null:
		if is_online:
			_feedback_lbl.text = LocalizationManager.t("server_synced_ok") if LocalizationManager != null else "Tersinkronisasi dengan server."
		else:
			_feedback_lbl.text = LocalizationManager.t("offline_mode_note") if LocalizationManager != null else "Mode Latihan Offline — Login untuk menyimpan progres & klaim hadiah online."

	if idx == 0:
		if is_online:
			RoomManager.fetch_pond_records()
		_refresh_page0()
	elif idx == 2:
		_rebuild_shop_tab()
		if is_online:
			InventoryController.fetch_shop_catalog()
			InventoryController.fetch_inventory()
			InventoryController.fetch_retention_status()
	elif idx == 3:
		_rebuild_social_tab()
		if is_online:
			InventoryController.fetch_clan_war()
			if chat_ctrl != null:
				chat_ctrl.fetch_friends()
				chat_ctrl.fetch_clans()
				chat_ctrl.fetch_bait_trades()
				chat_ctrl.fetch_clan_war_matches()
				chat_ctrl.fetch_clan_war_matches()
	elif idx == 4:
		_rebuild_quests_tab()
		if is_online:
			InventoryController.fetch_retention_status()
			InventoryController.fetch_season_pass()
			InventoryController.fetch_current_season()
			_fetch_my_achievements_async()
	elif idx == 5:
		_rebuild_guide_tab()


func _refresh_nav_tab_labels() -> void:
	if _nav_buttons.size() < 6 or LocalizationManager == null:
		return
	var keys := ["tab_leaderboard", "tab_chat", "tab_shop", "tab_social", "tab_quests", "tab_guide"]
	for i in range(6):
		_nav_buttons[i].text = LocalizationManager.t(keys[i])
	if _brand_lbl != null:
		_brand_lbl.text = LocalizationManager.t("modal_brand")
	if _close_btn != null:
		_close_btn.text = LocalizationManager.t("modal_close")
	if _feedback_lbl != null:
		_feedback_lbl.text = LocalizationManager.t("server_synced_ok")
	var sub_lkeys := {"standings": "lb_sub_standings", "global_rank": "lb_sub_global", "hall_of_fame": "lb_sub_records", "fishdex": "lb_sub_fishdex", "my_catches": "lb_sub_history", "trophy_album": "album_tab_btn"}
	for sk in sub_lkeys.keys():
		if _lb_sub_buttons.has(sk):
			(_lb_sub_buttons[sk] as Button).text = LocalizationManager.t(String(sub_lkeys[sk]))
	var flt_lkeys := {"all": "shop_filter_all", "rod_reel": "shop_filter_rod_reel", "line_cosmetic": "shop_filter_line_cos", "ingredients": "shop_filter_ing"}
	for fk in flt_lkeys.keys():
		if _filter_buttons.has(fk):
			(_filter_buttons[fk] as Button).text = LocalizationManager.t(String(flt_lkeys[fk]))
	if _chat_input != null:
		_chat_input.placeholder_text = LocalizationManager.t("chat_placeholder")
	if _chat_send_btn != null:
		_chat_send_btn.text = LocalizationManager.t("chat_send_btn")
	for qk in _qc_buttons.keys():
		var qb: Button = _qc_buttons[qk]
		if is_instance_valid(qb):
			qb.text = LocalizationManager.t(String(qk))


func _set_feedback(msg: String) -> void:
	if _feedback_lbl != null and not msg.is_empty():
		_feedback_lbl.text = msg
	var low := msg.to_lower()
	if visible and _active_tab == 2 and ("insufficient" in low or "saldo" in low or "kurang" in low or "not enough" in low or "level" in low or "gagal" in low):
		_show_shop_alert(
			LocalizationManager.t("shop_err_gold_title") if LocalizationManager != null else "Transaksi Belum Dapat Diproses",
			msg,
			"gold" in low or "saldo" in low or "insufficient" in low or "funds" in low
		)


func _show_shop_alert(title_str: String, body_str: String, show_quests_cta: bool = true) -> void:
	if _shop_alert_popup == null:
		_shop_alert_backdrop = ColorRect.new()
		_shop_alert_backdrop.top_level = true
		_shop_alert_backdrop.z_index = 219
		_shop_alert_backdrop.color = Color(0.02, 0.04, 0.08, 0.62)
		_shop_alert_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_shop_alert_backdrop.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				_hide_shop_alert()
		)
		add_child(_shop_alert_backdrop)

		_shop_alert_popup = PanelContainer.new()
		_shop_alert_popup.top_level = true
		_shop_alert_popup.z_index = 220
		var asb := Widgets.make_glass_pill(Color(0.11, 0.07, 0.09, 0.98), 20, Color(0.98, 0.42, 0.30, 0.92), 2)
		asb.content_margin_left = 20
		asb.content_margin_right = 20
		asb.content_margin_top = 18
		asb.content_margin_bottom = 18
		_shop_alert_popup.add_theme_stylebox_override("panel", asb)
		_shop_alert_popup.set_anchors_preset(Control.PRESET_CENTER)
		_shop_alert_popup.offset_left = -245
		_shop_alert_popup.offset_top = -125
		_shop_alert_popup.offset_right = 245
		_shop_alert_popup.offset_bottom = 125
		add_child(_shop_alert_popup)

		var av := VBoxContainer.new()
		av.add_theme_constant_override("separation", 12)
		_shop_alert_popup.add_child(av)

		var ah := HBoxContainer.new()
		ah.add_theme_constant_override("separation", 10)
		av.add_child(ah)
		ah.add_child(Widgets.VectorIcon.new("warn", Vector2(26, 26)))
		_shop_alert_title_lbl = Label.new()
		_shop_alert_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_shop_alert_title_lbl.add_theme_font_size_override("font_size", 16)
		_shop_alert_title_lbl.modulate = Color(1.0, 0.78, 0.36)
		ah.add_child(_shop_alert_title_lbl)

		var cx := Button.new()
		cx.text = "✕"
		cx.custom_minimum_size = Vector2(32, 32)
		cx.pressed.connect(_hide_shop_alert)
		ah.add_child(cx)

		_shop_alert_body_lbl = Label.new()
		_shop_alert_body_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_shop_alert_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_shop_alert_body_lbl.add_theme_font_size_override("font_size", 13)
		_shop_alert_body_lbl.modulate = Color(0.95, 0.94, 0.96)
		av.add_child(_shop_alert_body_lbl)

		var btn_row := HBoxContainer.new()
		btn_row.add_theme_constant_override("separation", 10)
		av.add_child(btn_row)

		_shop_alert_quests_btn = Button.new()
		_shop_alert_quests_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_shop_alert_quests_btn.custom_minimum_size = Vector2(0, 38)
		_shop_alert_quests_btn.add_theme_font_size_override("font_size", 12)
		Style.primary(_shop_alert_quests_btn)
		_shop_alert_quests_btn.pressed.connect(func():
			AudioManager.play_ui_tap()
			_hide_shop_alert()
			_select_tab(4)
		)
		btn_row.add_child(_shop_alert_quests_btn)

		_shop_alert_ok_btn = Button.new()
		_shop_alert_ok_btn.custom_minimum_size = Vector2(108, 38)
		_shop_alert_ok_btn.add_theme_font_size_override("font_size", 12)
		_shop_alert_ok_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.14, 0.18, 0.24, 0.94), 12, Color(0.65, 0.80, 0.92, 0.38), 1))
		_shop_alert_ok_btn.pressed.connect(func():
			AudioManager.play_ui_tap()
			_hide_shop_alert()
		)
		btn_row.add_child(_shop_alert_ok_btn)

	_shop_alert_title_lbl.text = title_str
	_shop_alert_body_lbl.text = body_str
	_shop_alert_quests_btn.text = LocalizationManager.t("shop_err_goto_quests") if LocalizationManager != null else "🎯 Cari Gold di Misi & Absen →"
	_shop_alert_quests_btn.visible = show_quests_cta
	_shop_alert_ok_btn.text = LocalizationManager.t("shop_err_ok") if LocalizationManager != null else "Mengerti"
	_shop_alert_backdrop.visible = true
	_shop_alert_popup.visible = true
	_shop_alert_popup.pivot_offset = Vector2(245, 125)
	_shop_alert_popup.scale = Vector2(0.92, 0.92)
	var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_shop_alert_popup, "scale", Vector2.ONE, 0.22)
	if AudioManager.has_method("play_rule_violation"):
		AudioManager.play_rule_violation()


func _hide_shop_alert() -> void:
	if _shop_alert_popup != null:
		_shop_alert_popup.visible = false
	if _shop_alert_backdrop != null:
		_shop_alert_backdrop.visible = false


func _validate_shop_purchase(item_name: String, currency: String, cost: int, min_lv: int = 1) -> bool:
	if not NetworkManager.is_socket_authenticated():
		_show_shop_alert(
			LocalizationManager.t("shop_err_offline_title") if LocalizationManager != null else "Mode Latihan Offline",
			LocalizationManager.t("shop_err_offline_body") if LocalizationManager != null else "Pembelian membutuhkan login akun online.",
			false
		)
		return false
	var cur_lv: int = int(AuthenticationManager.profile_data.get("level", 1))
	if min_lv > cur_lv:
		_show_shop_alert(
			LocalizationManager.t("shop_err_lvl_title") if LocalizationManager != null else "Level Belum Cukup",
			LocalizationManager.t("shop_err_lvl_body", [item_name, min_lv, cur_lv]) if LocalizationManager != null else ("Butuh minimal Lv.%d" % min_lv),
			false
		)
		return false
	if currency == "diamond":
		var have_d: int = EconomyController.diamond_balance
		if have_d < cost:
			_show_shop_alert(
				LocalizationManager.t("shop_err_dia_title") if LocalizationManager != null else "Saldo Berlian Belum Cukup",
				LocalizationManager.t("shop_err_dia_body", [item_name, cost, have_d, cost - have_d]) if LocalizationManager != null else ("Kurang %d Berlian" % (cost - have_d)),
				true
			)
			return false
	else:
		var have_g: int = EconomyController.gold_balance
		if have_g < cost:
			_show_shop_alert(
				LocalizationManager.t("shop_err_gold_title") if LocalizationManager != null else "Saldo Gold Belum Cukup",
				LocalizationManager.t("shop_err_gold_body", [item_name, Widgets.format_idr_number(cost), Widgets.format_idr_number(have_g), Widgets.format_idr_number(cost - have_g)]) if LocalizationManager != null else ("Kurang %s Gold" % Widgets.format_idr_number(cost - have_g)),
				true
			)
			return false
	return true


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
	brand_lbl.text = LocalizationManager.t("modal_brand") if LocalizationManager != null else "PUSAT KOMPETISI & TOKO GALATAMA"
	title_v.add_child(brand_lbl)
	_brand_lbl = brand_lbl

	_feedback_lbl = Label.new()
	_feedback_lbl.add_theme_font_size_override("font_size", 11)
	_feedback_lbl.modulate = Color(0.72, 0.88, 0.92)
	_feedback_lbl.text = LocalizationManager.t("shop_hint_balance") if LocalizationManager != null else "Pilih perlengkapan seimbang sesuai bobot target indukan kolam"
	title_v.add_child(_feedback_lbl)

	_gold_chip_lbl = _add_mini_wallet_chip(top_bar, "gold", "500")
	_dia_chip_lbl = _add_mini_wallet_chip(top_bar, "diamond", "0")
	_tix_chip_lbl = _add_mini_wallet_chip(top_bar, "ticket", "3")

	var close_btn := Button.new()
	close_btn.text = LocalizationManager.t("modal_close") if LocalizationManager != null else "✕ Tutup"
	close_btn.custom_minimum_size = Vector2(86, 36)
	close_btn.add_theme_font_size_override("font_size", 13)
	close_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.22, 0.10, 0.12, 0.90), 14, Color(1.0, 0.45, 0.45, 0.45), 1))
	close_btn.pressed.connect(func():
		AudioManager.play_ui_tap()
		visible = false
	)
	top_bar.add_child(close_btn)
	_close_btn = close_btn

	# 2. Custom Segmented Pill Navigation Bar
	var nav_row := HBoxContainer.new()
	nav_row.add_theme_constant_override("separation", 8)
	root_v.add_child(nav_row)

	var tab_defs := [
		LocalizationManager.t("tab_leaderboard") if LocalizationManager != null else "Klasemen",
		LocalizationManager.t("tab_chat") if LocalizationManager != null else "Obrolan",
		LocalizationManager.t("tab_shop") if LocalizationManager != null else "Toko & Peralatan",
		LocalizationManager.t("tab_social") if LocalizationManager != null else "Komunitas",
		LocalizationManager.t("tab_quests") if LocalizationManager != null else "Misi & Absen",
		LocalizationManager.t("tab_guide") if LocalizationManager != null else "Panduan Ikan",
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
		["standings", "lb_sub_standings"],
		["global_rank", "lb_sub_global"],
		["hall_of_fame", "lb_sub_records"],
		["fishdex", "lb_sub_fishdex"],
		["my_catches", "lb_sub_history"],
		["trophy_album", "album_tab_btn"],
	]:
		var sid: String = String(spair[0])
		var sb_btn := Button.new()
		sb_btn.text = LocalizationManager.t(String(spair[1])) if LocalizationManager != null else sid
		sb_btn.custom_minimum_size = Vector2(0, 32)
		sb_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb_btn.add_theme_font_size_override("font_size", 11)
		sb_btn.pressed.connect(func():
			AudioManager.play_ui_tap()
			_lb_submode = sid
			if sid == "hall_of_fame":
				RoomManager.fetch_pond_records()
			elif sid == "global_rank" and lb_ctrl != null and lb_ctrl.has_method("fetch_global_leaderboard"):
				lb_ctrl.fetch_global_leaderboard()
			elif sid == "my_catches" and lb_ctrl != null and lb_ctrl.has_method("fetch_my_catches"):
				lb_ctrl.fetch_my_catches()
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
	_tourney_lbl.text = LocalizationManager.t("lb_official_hdr") if LocalizationManager != null else "Klasemen Resmi Galatama — Hanya Tangkapan Sah Kail di Mulut"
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

	# 1-Tap Multilingual Quick-Chat Bar (auto-translates to each recipient's language!)
	var qc_row := HFlowContainer.new()
	qc_row.add_theme_constant_override("h_separation", 6)
	qc_row.add_theme_constant_override("v_separation", 4)
	chat_page.add_child(qc_row)
	for qk in ["qc_babon", "qc_tangle", "qc_amis", "qc_glosor", "qc_gg", "qc_gl"]:
		var qb := Button.new()
		qb.text = LocalizationManager.t(qk) if LocalizationManager != null else qk
		qb.add_theme_font_size_override("font_size", 11)
		qb.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.10, 0.22, 0.28, 0.90), 12, Color(0.42, 0.88, 0.98, 0.45), 1))
		var key_cap: String = qk
		qb.pressed.connect(func():
			AudioManager.play_ui_tap()
			if chat_ctrl != null:
				chat_ctrl.send_room_chat("QC:" + key_cap)
		)
		qc_row.add_child(qb)
		_qc_buttons[key_cap] = qb

	var chat_row := HBoxContainer.new()
	chat_row.add_theme_constant_override("separation", 8)
	chat_page.add_child(chat_row)
	_chat_input = LineEdit.new()
	_chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_input.custom_minimum_size = Vector2(0, 38)
	_chat_input.max_length = 160
	_chat_input.placeholder_text = LocalizationManager.t("chat_placeholder") if LocalizationManager != null else "Tulis pesan..."
	_chat_input.text_submitted.connect(func(_t): _send_chat())
	chat_row.add_child(_chat_input)
	var send_btn := Button.new()
	send_btn.text = LocalizationManager.t("chat_send_btn") if LocalizationManager != null else "Kirim"
	send_btn.custom_minimum_size = Vector2(112, 38)
	Style.primary(send_btn)
	send_btn.pressed.connect(_send_chat)
	chat_row.add_child(send_btn)
	_chat_send_btn = send_btn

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
		["character", "Karakter"],
		["ingredients", "Bahan Umpan"],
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
	shop_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	shop_scroll.scroll_deadzone = 12
	shop_page.add_child(shop_scroll)
	_shop_box = VBoxContainer.new()
	_shop_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shop_box.mouse_filter = Control.MOUSE_FILTER_PASS
	_shop_box.add_theme_constant_override("separation", 10)
	shop_scroll.add_child(_shop_box)
	_shop_box.child_entered_tree.connect(_pass_mouse_for_touch_scroll)

	# PAGE 3: Friends, Clan & Account
	var soc_page := ScrollContainer.new()
	soc_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	soc_page.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	soc_page.scroll_deadzone = 12
	content_holder.add_child(soc_page)
	_pages.append(soc_page)
	_social_box = VBoxContainer.new()
	_social_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_social_box.mouse_filter = Control.MOUSE_FILTER_PASS
	_social_box.add_theme_constant_override("separation", 10)
	soc_page.add_child(_social_box)
	_social_box.child_entered_tree.connect(_pass_mouse_for_touch_scroll)

	# PAGE 4: 7-Day Daily Check-In & Daily Quests ("Misi & Absen")
	var q_page := ScrollContainer.new()
	q_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	q_page.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	q_page.scroll_deadzone = 12
	content_holder.add_child(q_page)
	_pages.append(q_page)
	_quests_box = VBoxContainer.new()
	_quests_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quests_box.mouse_filter = Control.MOUSE_FILTER_PASS
	_quests_box.add_theme_constant_override("separation", 10)
	q_page.add_child(_quests_box)
	_quests_box.child_entered_tree.connect(_pass_mouse_for_touch_scroll)

	# PAGE 5: Authentic Galatama Bait, Species & Tackle Guide ("Panduan Ikan")
	var g_page := ScrollContainer.new()
	g_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	g_page.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	g_page.scroll_deadzone = 12
	content_holder.add_child(g_page)
	_pages.append(g_page)
	_guide_box = VBoxContainer.new()
	_guide_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_guide_box.mouse_filter = Control.MOUSE_FILTER_PASS
	_guide_box.add_theme_constant_override("separation", 10)
	g_page.add_child(_guide_box)
	_guide_box.child_entered_tree.connect(_pass_mouse_for_touch_scroll)

	_select_tab(0)


func _pass_mouse_for_touch_scroll(node: Node) -> void:
	if node is PanelContainer or node is BoxContainer or node is Label or node is GridContainer or node is HFlowContainer:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_PASS
	for c in node.get_children():
		_pass_mouse_for_touch_scroll(c)
	if not node.child_entered_tree.is_connected(_pass_mouse_for_touch_scroll):
		node.child_entered_tree.connect(_pass_mouse_for_touch_scroll)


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
	if _lb_submode == "global_rank":
		_build_global_rank_view()
	elif _lb_submode == "my_catches":
		_build_catch_history_view()
	elif _lb_submode == "hall_of_fame":
		_build_hall_of_fame_view()
	elif _lb_submode == "fishdex":
		_build_fishdex_view()
	elif _lb_submode == "trophy_album":
		_build_trophy_album_view()
	elif lb_ctrl != null:
		_render_standings_and_categories(String(lb_ctrl.ranking_mode), lb_ctrl.entries, lb_ctrl.categories)
	else:
		_render_standings_and_categories("heaviest_single", [], {})


func _build_catch_history_view() -> void:
	if _lb_box == null:
		return
	for c in _lb_box.get_children():
		c.queue_free()
	_tourney_lbl.text = "📜 " + (LocalizationManager.t("lb_history_hdr") if LocalizationManager != null else "RIWAYAT TANGKAPAN PRIBADI ANDA")
	var list: Array = lb_ctrl.my_catches if lb_ctrl != null else []
	if list.is_empty():
		var el := Label.new()
		el.modulate = Color(0.76, 0.85, 0.92)
		el.text = LocalizationManager.t("lb_history_empty") if LocalizationManager != null else "Belum ada riwayat tangkapan tercatat."
		_lb_box.add_child(el)
		return
	for raw in list:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var rec: Dictionary = raw
		var is_val := bool(rec.get("is_valid_catch", true))
		var sp_nm := String(rec.get("species_name", "Lele"))
		var wt := float(rec.get("weight_kg", 0.0))
		var hl := String(rec.get("hook_location", "mouth"))
		var hl_tr := LocalizationManager.translate_hook_location(hl, hl) if LocalizationManager != null else hl
		var g_aw := int(rec.get("gold_awarded", 0))
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.14, 0.19, 0.92), 12, Color(0.32, 0.92, 0.62, 0.50) if is_val else Color(0.95, 0.35, 0.32, 0.50), 1))
		_lb_box.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)
		var tl := Label.new()
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tl.add_theme_font_size_override("font_size", 12)
		var wt_str := LocalizationManager.format_weight_kg(wt, false) if LocalizationManager != null else ("%.2f kg" % wt).replace(".", ",")
		tl.text = "%s  •  %s  •  %s" % [sp_nm, wt_str, hl_tr]
		row.add_child(tl)
		var gl := Label.new()
		gl.add_theme_font_size_override("font_size", 12)
		gl.modulate = Color(1.0, 0.88, 0.36) if is_val else Color(1.0, 0.48, 0.44)
		gl.text = ("+%dG" % g_aw) if is_val else "0G"
		row.add_child(gl)


func _build_global_rank_view() -> void:
	if _lb_box == null:
		return
	for c in _lb_box.get_children():
		c.queue_free()
	var season_lbl := String(lb_ctrl.global_season) if (lb_ctrl != null and not String(lb_ctrl.global_season).is_empty()) else "Musim Nusantara 1"
	var hdr_t := LocalizationManager.t("global_rank_hdr") if LocalizationManager != null else "PAPAN PERINGKAT GLOBAL & PANGKAT MUSIM"
	_tourney_lbl.text = "🌐 %s  •  %s" % [hdr_t, season_lbl]
	var g_list: Array = lb_ctrl.global_entries if lb_ctrl != null else []
	if g_list.is_empty():
		var empty_l := Label.new()
		empty_l.modulate = Color(0.75, 0.85, 0.92)
		empty_l.text = LocalizationManager.t("lb_global_loading") if LocalizationManager != null else "Memuat papan peringkat global..."
		_lb_box.add_child(empty_l)
		return
	for item in g_list:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = item
		var rk: int = int(e.get("rank", 1))
		var dname: String = String(e.get("display_name", "Angler"))
		var ctag: String = String(e.get("clan_tag", ""))
		var tier: String = String(e.get("rank_tier", "Pemula"))
		var best_kg: float = float(e.get("heaviest_catch_kg", 0.0))
		var catches: int = int(e.get("total_catches", 0))
		var card := PanelContainer.new()
		var brd_c := Color(0.98, 0.80, 0.22, 0.85) if rk == 1 else (Color(0.45, 0.90, 1.0, 0.50) if rk <= 3 else Color(0.55, 0.72, 0.86, 0.22))
		card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.14, 0.20, 0.92), 13, brd_c, 2 if rk <= 3 else 1))
		_lb_box.add_child(card)
		var rrow := HBoxContainer.new()
		rrow.add_theme_constant_override("separation", 10)
		card.add_child(rrow)
		var rl := Label.new()
		rl.custom_minimum_size = Vector2(36, 0)
		rl.add_theme_font_size_override("font_size", 15)
		rl.modulate = Color(1.0, 0.88, 0.36) if rk <= 3 else Color(0.80, 0.88, 0.94)
		rl.text = "#%d" % rk
		rrow.add_child(rl)
		var nl := Label.new()
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nl.add_theme_font_size_override("font_size", 13)
		nl.text = ("%s%s  •  [%s]" % ["[" + ctag + "] " if not ctag.is_empty() else "", dname, tier])
		rrow.add_child(nl)
		var sl := Label.new()
		sl.add_theme_font_size_override("font_size", 12)
		sl.modulate = Color(0.48, 0.98, 0.72)
		var bk_str := LocalizationManager.format_weight_kg(best_kg, false) if LocalizationManager != null else ("%.2f kg" % best_kg).replace(".", ",")
		sl.text = LocalizationManager.t("lb_fish_count_fmt", [bk_str, catches]) if LocalizationManager != null else ("%s  (%d ekor)" % [bk_str, catches])
		rrow.add_child(sl)


func _on_leaderboard_updated(_mode: String, _entries: Array) -> void:
	if _lb_submode == "standings":
		_refresh_page0()


func _render_standings_and_categories(mode: String, entries: Array, cats: Dictionary) -> void:
	if _lb_box == null:
		return
	for c in _lb_box.get_children():
		c.queue_free()
	var mode_id := (LocalizationManager.t("lb_mode_induk") if mode == "heaviest_single" else (LocalizationManager.t("lb_mode_total") if mode == "total_weight" else mode.to_upper())) if LocalizationManager != null else ("INDUK TERBERAT (C1/C2/C3) + TOTAL WILAYAH A & B" if mode == "heaviest_single" else ("TOTAL BERAT TANGKAPAN" if mode == "total_weight" else mode.to_upper()))
	_tourney_lbl.text = LocalizationManager.t("lb_scoring_fmt", [mode_id, entries.size()]) if LocalizationManager != null else ("Sistem Penilaian: %s  •  Peserta Masuk Klasemen: %d" % [mode_id, entries.size()])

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

	_add_category_podium_card(cat_grid, LocalizationManager.t("lb_c1") if LocalizationManager != null else "🥇 INDUK C1 (TERBERAT I)", c1, false, Color(0.98, 0.80, 0.20))
	_add_category_podium_card(cat_grid, LocalizationManager.t("lb_c2") if LocalizationManager != null else "🥈 INDUK C2 (TERBERAT II)", c2, false, Color(0.80, 0.88, 0.96))
	_add_category_podium_card(cat_grid, LocalizationManager.t("lb_c3") if LocalizationManager != null else "🥉 INDUK C3 (TERBERAT III)", c3, false, Color(0.88, 0.58, 0.30))
	_add_category_podium_card(cat_grid, LocalizationManager.t("lb_wa") if LocalizationManager != null else "🚩 TOTAL WILAYAH A (Lapak 1–25)", wa, true, Color(0.36, 0.92, 0.68))
	_add_category_podium_card(cat_grid, LocalizationManager.t("lb_wb") if LocalizationManager != null else "🚩 TOTAL WILAYAH B (Lapak 26–50)", wb, true, Color(0.38, 0.82, 1.0))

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
	r_hdr.text = LocalizationManager.t("lb_ribbon_hdr") if LocalizationManager != null else "🎀 JACKPOT IKAN BERPITA"
	rv.add_child(r_hdr)
	var r_val := Label.new()
	r_val.add_theme_font_size_override("font_size", 12)
	r_val.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if ribbons.is_empty():
		r_val.modulate = Color(0.75, 0.82, 0.88)
		r_val.text = LocalizationManager.t("lb_ribbon_empty") if LocalizationManager != null else "Belum terangkat (+250G)"
	else:
		var last_r: Dictionary = ribbons[ribbons.size() - 1] if typeof(ribbons[ribbons.size() - 1]) == TYPE_DICTIONARY else {}
		r_val.modulate = Color(1.0, 0.92, 0.62)
		r_val.text = LocalizationManager.t("lb_ribbon_fmt", [String(last_r.get("display_name", "Angler")), ribbons.size()]) if LocalizationManager != null else ("%s (%d ekor berpita)" % [String(last_r.get("display_name", "Pemancing")), ribbons.size()])
	rv.add_child(r_val)

	if entries.is_empty():
		var empty_card := PanelContainer.new()
		empty_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.13, 0.17, 0.80), 14))
		_lb_box.add_child(empty_card)
		var el := Label.new()
		el.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		el.modulate = Color(0.75, 0.84, 0.90)
		el.text = LocalizationManager.t("lb_empty_valid") if LocalizationManager != null else "Belum ada tangkapan sah (kail di mulut) pada sesi ini."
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
		nlbl.text = String(e.get("display_name", "Angler")) + ((LocalizationManager.t("lb_you_tag") if LocalizationManager != null else "  (Anda)") if is_me else "")
		name_v.add_child(nlbl)
		var sub := Label.new()
		sub.add_theme_font_size_override("font_size", 11)
		sub.modulate = Color(0.74, 0.85, 0.92)
		var tot_w_s := LocalizationManager.format_weight_kg(float(e.get("total_weight_kg", 0.0)), false) if LocalizationManager != null else ("%.2f kg" % float(e.get("total_weight_kg", 0.0))).replace(".", ",")
		sub.text = LocalizationManager.t("lb_valid_sub_fmt", [int(e.get("total_catch_count", 0)), tot_w_s]) if LocalizationManager != null else ("Total Tangkapan Sah: %d ekor (%s)" % [int(e.get("total_catch_count", 0)), tot_w_s])
		name_v.add_child(sub)

		var score_v := VBoxContainer.new()
		score_v.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(score_v)
		var best_l := Label.new()
		best_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		best_l.add_theme_font_size_override("font_size", 16)
		best_l.modulate = Color(1.0, 0.90, 0.46)
		var bf_kg := float(e.get("best_fish_kg", 0.0))
		best_l.text = LocalizationManager.format_weight_kg(bf_kg, true) if LocalizationManager != null else ("%.2f KG" % bf_kg).replace(".", ",")
		score_v.add_child(best_l)
		var pts_l := Label.new()
		pts_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pts_l.add_theme_font_size_override("font_size", 11)
		pts_l.modulate = Color(0.55, 0.94, 0.72)
		pts_l.text = LocalizationManager.t("lb_pts_fmt", [int(e.get("tournament_points", 0))]) if LocalizationManager != null else ("%d Poin" % int(e.get("tournament_points", 0)))
		score_v.add_child(pts_l)

		var target_uid := String(e.get("player_id", ""))
		if not target_uid.is_empty() and target_uid != "offline_local":
			var insp_btn := Button.new()
			insp_btn.custom_minimum_size = Vector2(62, 30)
			insp_btn.add_theme_font_size_override("font_size", 11)
			insp_btn.text = LocalizationManager.t("inspect_btn") if LocalizationManager != null else "Profil"
			insp_btn.pressed.connect(func():
				AudioManager.play_ui_tap()
				_inspect_player_profile(target_uid, String(e.get("display_name", "Angler")))
			)
			row.add_child(insp_btn)


func _inspect_player_profile(target_uid: String, fallback_name: String) -> void:
	if _inspect_popup == null:
		_inspect_popup = PanelContainer.new()
		_inspect_popup.top_level = true
		_inspect_popup.z_index = 200
		_inspect_popup.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.05, 0.10, 0.16, 0.98), 16, Color(0.98, 0.80, 0.24, 0.90), 2))
		_inspect_popup.set_anchors_preset(Control.PRESET_CENTER)
		_inspect_popup.offset_left = -230
		_inspect_popup.offset_top = -95
		_inspect_popup.offset_right = 230
		_inspect_popup.offset_bottom = 95
		add_child(_inspect_popup)
		var iv := VBoxContainer.new()
		iv.add_theme_constant_override("separation", 10)
		_inspect_popup.add_child(iv)
		var ih := HBoxContainer.new()
		iv.add_child(ih)
		_inspect_title_lbl = Label.new()
		_inspect_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_inspect_title_lbl.add_theme_font_size_override("font_size", 15)
		_inspect_title_lbl.modulate = Color(1.0, 0.88, 0.42)
		ih.add_child(_inspect_title_lbl)
		var ic := Button.new()
		ic.text = "✕"
		ic.pressed.connect(func(): _inspect_popup.visible = false)
		ih.add_child(ic)
		_inspect_body_lbl = Label.new()
		_inspect_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_inspect_body_lbl.add_theme_font_size_override("font_size", 13)
		_inspect_body_lbl.modulate = Color(0.92, 0.96, 1.0)
		iv.add_child(_inspect_body_lbl)

	_inspect_title_lbl.text = "%s · %s" % [LocalizationManager.t("inspect_title") if LocalizationManager != null else "PROFIL PEMANCING", fallback_name]
	_inspect_body_lbl.text = LocalizationManager.t("inspect_loading") if LocalizationManager != null else "Memuat profil dari server..."
	_inspect_popup.visible = true

	var req := HTTPRequest.new()
	add_child(req)
	req.request_completed.connect(func(_r: int, code: int, _h: PackedStringArray, body: PackedByteArray):
		req.queue_free()
		if code != 200 or not is_instance_valid(_inspect_body_lbl):
			return
		var parsed = JSON.parse_string(body.get_string_from_utf8())
		if typeof(parsed) != TYPE_DICTIONARY:
			return
		var d: Dictionary = parsed
		var prof: Dictionary = d.get("profile", {}) if typeof(d.get("profile")) == TYPE_DICTIONARY else {}
		var is_on: bool = bool(d.get("online", false))
		var lvl: int = int(prof.get("level", 1))
		var tot_c: int = int(prof.get("total_catches", 0))
		var best_kg: float = float(prof.get("heaviest_catch_kg", 0.0))
		var best_s := LocalizationManager.format_weight_kg(best_kg, false) if LocalizationManager != null else ("%.2f kg" % best_kg).replace(".", ",")
		var achs: Array = d.get("achievements", []) if typeof(d.get("achievements")) == TYPE_ARRAY else []
		var unlocked_cnt: int = 0
		for a in achs:
			if typeof(a) == TYPE_DICTIONARY and bool(a.get("unlocked", false)):
				unlocked_cnt += 1
		var stats_line := LocalizationManager.t("inspect_stats_fmt", [lvl, tot_c, best_s]) if LocalizationManager != null else ("Level %d · Total: %d · Rekor: %s" % [lvl, tot_c, best_s])
		var online_tag := (LocalizationManager.t("inspect_online") if is_on else LocalizationManager.t("inspect_offline")) if LocalizationManager != null else ("🟢 Online" if is_on else "⚪ Offline")
		var ach_line := LocalizationManager.t("inspect_ach_fmt", [unlocked_cnt, 3]) if LocalizationManager != null else ("🏅 Pencapaian: %d / 3" % unlocked_cnt)
		_inspect_body_lbl.text = "%s\n%s\n%s" % [online_tag, stats_line, ach_line]
	)
	var url := NetworkManager.http_base_url + "/api/v1/players/" + target_uid.uri_encode()
	req.request(url)


func _fetch_my_achievements_async() -> void:
	if AuthenticationManager.player_id.is_empty():
		return
	var req := HTTPRequest.new()
	add_child(req)
	req.request_completed.connect(func(_r: int, code: int, _h: PackedStringArray, body: PackedByteArray):
		req.queue_free()
		if code != 200:
			return
		var parsed = JSON.parse_string(body.get_string_from_utf8())
		if typeof(parsed) == TYPE_DICTIONARY and typeof(parsed.get("achievements")) == TYPE_ARRAY:
			_cached_achievements = parsed["achievements"]
			if visible and _active_tab == 4:
				_rebuild_quests_tab()
	)
	req.request(NetworkManager.http_base_url + "/api/v1/players/" + AuthenticationManager.player_id.uri_encode())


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
		nl.text = LocalizationManager.t("lb_unfilled") if LocalizationManager != null else "Belum terisi"
	else:
		var w_kg: float = float(winner.get("total_weight_kg" if is_total else "weight_kg", winner.get("best_fish_kg", 0.0)))
		var st_id: int = int(winner.get("station_id", 0))
		var st_str: String = (LocalizationManager.t("lb_peg_tag_fmt", [st_id]) if LocalizationManager != null else (" (Lapak #%d)" % st_id)) if st_id > 0 else ""
		nl.modulate = Color(0.98, 0.97, 0.90)
		var w_s := LocalizationManager.format_weight_kg(w_kg, false) if LocalizationManager != null else ("%.2f kg" % w_kg).replace(".", ",")
		nl.text = "%s%s — %s" % [String(winner.get("display_name", "")), st_str, w_s]
	v.add_child(nl)


func _build_hall_of_fame_view() -> void:
	if _lb_box == null:
		return
	for c in _lb_box.get_children():
		c.queue_free()
	_tourney_lbl.text = LocalizationManager.t("rec_hof_hdr") if LocalizationManager != null else "PAPAN REKOR INDUKAN SEPANJANG MASA — 5 KOLAM GALATAMA INDONESIA"

	var recs: Array = RoomManager.pond_records
	if recs.is_empty():
		var empty := Label.new()
		empty.text = LocalizationManager.t("rec_empty")
		_lb_box.add_child(empty)
		return

	for r_item in recs:
		if typeof(r_item) != TYPE_DICTIONARY:
			continue
		var rec: Dictionary = r_item
		var sp_nm_raw: String = String(rec.get("species_name", "Lele Galatama"))
		var sp_nm: String = LocalizationManager.translate_species_name(sp_nm_raw) if (LocalizationManager != null and LocalizationManager.has_method("translate_species_name")) else sp_nm_raw
		var sp_key := sp_nm_raw.to_lower()
		var pid_rec: String = String(rec.get("pond_id", ""))
		var is_cur_pond: bool = pid_rec == RoomManager.current_pond_id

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
		row.add_child(Widgets.FishSilhouetteIcon.new(sp_key, true, bool(rec.get("has_jackpot_ribbon", false)), Vector2(96, 60)))

		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_v.add_theme_constant_override("separation", 2)
		row.add_child(info_v)
		var v_lbl := Label.new()
		v_lbl.add_theme_font_size_override("font_size", 14)
		v_lbl.modulate = Color(1.0, 0.92, 0.56) if is_cur_pond else Color(0.96, 0.98, 1.0)
		var v_name := LocalizationManager.translate_pond_name(pid_rec, String(rec.get("venue_name", pid_rec))) if (LocalizationManager != null and LocalizationManager.has_method("translate_pond_name")) else String(rec.get("venue_name", pid_rec))
		v_lbl.text = v_name + ((LocalizationManager.t("rec_active_pond") if LocalizationManager != null else "  •  KOLAM AKTIF") if is_cur_pond else "")
		info_v.add_child(v_lbl)
		var h_lbl := Label.new()
		h_lbl.add_theme_font_size_override("font_size", 12)
		h_lbl.modulate = Color(0.76, 0.88, 0.95)
		h_lbl.text = LocalizationManager.t("rec_holder_fmt", [String(rec.get("holder_name", "—")), sp_nm]) if LocalizationManager != null else ("Pemegang Rekor: %s  •  Spesies: %s" % [String(rec.get("holder_name", "—")), sp_nm])
		info_v.add_child(h_lbl)

		var wt_l := Label.new()
		wt_l.add_theme_font_size_override("font_size", 18)
		wt_l.modulate = Color(1.0, 0.88, 0.36)
		var r_w := float(rec.get("weight_kg", 0.0))
		wt_l.text = LocalizationManager.format_weight_kg(r_w, true) if LocalizationManager != null else ("%.2f KG" % r_w).replace(".", ",")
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
	_tourney_lbl.text = LocalizationManager.t("dex_hdr_fmt", [unlocked_cnt, maxi(5, catalog.size())]) if LocalizationManager != null else ("BUKU KOLEKSI & REKOR PRIBADI PEMANCING  •  Spesies Terkumpul: %d / %d" % [unlocked_cnt, maxi(5, catalog.size())])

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
		top.add_child(Widgets.FishSilhouetteIcon.new(sid, is_un, got_rib, Vector2(96, 60)))

		var tv := VBoxContainer.new()
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_theme_constant_override("separation", 2)
		top.add_child(tv)

		var nm := Label.new()
		nm.add_theme_font_size_override("font_size", 13)
		nm.modulate = Color(1.0, 0.94, 0.72) if is_un else Color(0.75, 0.82, 0.88)
		var loc_sp := LocalizationManager.translate_species_name(sid) if (LocalizationManager != null and LocalizationManager.has_method("translate_species_name")) else String(sp["name"])
		nm.text = loc_sp + (" 🎀" if got_rib else "")
		tv.add_child(nm)

		var st_lbl := Label.new()
		st_lbl.add_theme_font_size_override("font_size", 11)
		st_lbl.modulate = Color(0.48, 0.98, 0.72) if is_un else Color(0.68, 0.76, 0.84)
		var bw_str := LocalizationManager.format_weight_kg(best_w, true) if LocalizationManager != null else ("%.2f KG" % best_w).replace(".", ",")
		st_lbl.text = (LocalizationManager.t("dex_best_fmt", [bw_str, cnt]) if LocalizationManager != null else ("Rekor Pribadi: %s  •  %d ekor sah" % [bw_str, cnt])) if is_un else (LocalizationManager.t("dex_locked") if LocalizationManager != null else "Belum pernah dinaikkan (Sah di Mulut)")
		tv.add_child(st_lbl)

		var tip_l := Label.new()
		tip_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tip_l.add_theme_font_size_override("font_size", 10)
		tip_l.modulate = Color(0.78, 0.88, 0.94)
		var dex_key_map := {
			"lele_master": ["dex_lele_h", "dex_lele_t"],
			"ikan_mas": ["dex_mas_h", "dex_mas_t"],
			"ikan_mas_babon": ["dex_babon_h", "dex_babon_t"],
			"patin_galatama": ["dex_patin_h", "dex_patin_t"],
			"bawal_monster": ["dex_bawal_h", "dex_bawal_t"],
			"gurame": ["dex_gurame_h", "dex_gurame_t"],
			"nila_merah": ["dex_nila_h", "dex_nila_t"],
			"arapaima": ["dex_arapaima_h", "dex_arapaima_t"],
		}
		var hab_txt := String(sp["habitat"])
		var tip_txt := String(sp["tip"])
		if LocalizationManager != null and dex_key_map.has(sid):
			var dpair: Array = dex_key_map[sid]
			hab_txt = LocalizationManager.t(String(dpair[0]))
			tip_txt = LocalizationManager.t(String(dpair[1]))
		var best_rec := String(rec.get("best_recipe", ""))
		var rec_line := ("\n🏆 Resep Jitu: %s" % best_rec) if (is_un and not best_rec.is_empty()) else ""
		tip_l.text = "%s\n💡 %s%s" % [hab_txt, tip_txt, rec_line]
		cv.add_child(tip_l)


func _on_tourney_state(st: String, rem_sec: int) -> void:
	if _tourney_lbl != null and _lb_submode == "standings":
		_tourney_lbl.text = LocalizationManager.t("tourney_hdr_fmt", [st.to_upper(), rem_sec / 60, rem_sec % 60]) if LocalizationManager != null else ("TURNAMEN [%s]  •  Sisa Waktu Ronde: %02d:%02d" % [st.to_upper(), rem_sec / 60, rem_sec % 60])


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
	var ch_tag: String = (LocalizationManager.t("chat_whisper_tag") if LocalizationManager != null else "BISIKAN • ") if is_whisper else ""
	author.text = "%s%s%s" % [ch_tag, prefix, disp_name]
	msg_v.add_child(author)

	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 13)
	body.text = LocalizationManager.resolve_quick_chat(text) if (LocalizationManager != null and LocalizationManager.has_method("resolve_quick_chat")) else text
	msg_v.add_child(body)

	if not is_me and chat_ctrl != null:
		var act_box := HBoxContainer.new()
		act_box.add_theme_constant_override("separation", 4)
		row.add_child(act_box)
		var rep_btn := Button.new()
		rep_btn.text = LocalizationManager.t("chat_report_btn") if LocalizationManager != null else "Lapor"
		rep_btn.add_theme_font_size_override("font_size", 11)
		rep_btn.pressed.connect(func(): chat_ctrl.report_chat_message(sender_id, text, "chat_abuse"))
		act_box.add_child(rep_btn)

		var blk_btn := Button.new()
		blk_btn.text = LocalizationManager.t("chat_block_btn") if LocalizationManager != null else "Blokir"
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

	# 0. Interactive Character Studio (Gender Pria/Wanita, Hairstyles, Hair Color, Skin Tone, Cap Toggle)
	if _shop_filter == "character":
		_build_character_custom_panel()
		return

	# Per-Pond Loadout Preset Bar (Save / Apply / Auto-Equip on Pond Join)
	preload("res://scripts/ui/LoadoutPresetBar.gd").build_into(_shop_box)

	# 1. Top Featured Tournament Passes, 2x Ad Free Ticket & Fast Craft Banner Cards
	if _shop_filter == "all":
		for sku in InventoryController.play_products:
			var item: Dictionary = InventoryController.play_products[sku]
			var purchase_button := Button.new()
			purchase_button.text = "%s  ·  %s" % [item.title, item.price]
			purchase_button.custom_minimum_size.y = 48
			purchase_button.pressed.connect(InventoryController.purchase_google_play_sku.bind(sku))
			_shop_box.add_child(purchase_button)
		var ad_st: Dictionary = InventoryController.ad_ticket_status
		var watched: int = int(ad_st.get("ads_watched_toward_next", 0))
		var req_ads: int = maxi(1, int(ad_st.get("ads_required_per_ticket", 2)))
		var rem_tix: int = int(ad_st.get("remaining_tickets_today", 6))
		var cap_tix: int = int(ad_st.get("daily_ticket_cap", 6))

		var ad_card := PanelContainer.new()
		ad_card.visible = InventoryController.ad_ui_available()
		ad_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.11, 0.24, 0.20, 0.96), 14, Color(0.36, 0.94, 0.64, 0.78), 2))
		_shop_box.add_child(ad_card)
		var ad_row := HBoxContainer.new()
		ad_row.add_theme_constant_override("separation", 10)
		ad_card.add_child(ad_row)
		var ad_v := VBoxContainer.new()
		ad_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ad_v.add_theme_constant_override("separation", 2)
		ad_row.add_child(ad_v)
		var ad_t := Label.new()
		ad_t.add_theme_font_size_override("font_size", 13)
		ad_t.modulate = Color(1.0, 0.90, 0.42)
		ad_t.text = LocalizationManager.t("ad_ticket_title") if LocalizationManager != null else "🎬 Tiket Gratis dari Iklan (2x Iklan = 1 Tiket)"
		ad_v.add_child(ad_t)
		var ad_s := Label.new()
		ad_s.add_theme_font_size_override("font_size", 11)
		ad_s.modulate = Color(0.84, 0.95, 0.90)
		ad_s.text = LocalizationManager.t("ad_ticket_sub_fmt", [watched, req_ads, rem_tix, cap_tix]) if LocalizationManager != null else ("Progres: %d/%d iklan · Sisa jatah hari ini: %d/%d tiket gratis (Server Verified AdMob SSV)" % [watched, req_ads, rem_tix, cap_tix])
		ad_v.add_child(ad_s)
		var ad_btn := Button.new()
		ad_btn.custom_minimum_size = Vector2(205, 36)
		ad_btn.disabled = (rem_tix <= 0)
		ad_btn.text = (LocalizationManager.t("ad_ticket_cap") if rem_tix <= 0 else LocalizationManager.t("ad_ticket_btn_fmt", [watched, req_ads])) if LocalizationManager != null else ("Tonton Iklan (%d/%d → +1 Tiket)" % [watched, req_ads])
		Style.primary(ad_btn)
		ad_btn.pressed.connect(func():
			AudioManager.play_ui_tap()
			InventoryController.watch_rewarded_ad_for_ticket()
		)
		ad_row.add_child(ad_btn)

		var pass_grid := GridContainer.new()
		pass_grid.columns = 2
		pass_grid.add_theme_constant_override("h_separation", 8)
		pass_grid.add_theme_constant_override("v_separation", 8)
		_shop_box.add_child(pass_grid)

		var tix_gold_price: int = int(InventoryController.shop_catalog.get("ticket_gold_price", 1500))
		var tix_dia_price: int = int(InventoryController.shop_catalog.get("ticket_diamond_price", 15))

		_add_featured_pass_card(
			pass_grid,
			"ticket",
			Color(0.96, 0.36, 0.34),
			LocalizationManager.t("shop_pass_tix_t") if LocalizationManager != null else "1× Tiket Turnamen (Gold)",
			LocalizationManager.t("shop_pass_tix_s") if LocalizationManager != null else "Beli satuan · Akses 1 sesi turnamen resmi",
			LocalizationManager.t("shop_pass_tix_b") if LocalizationManager != null else "1.500 Gold",
			func():
				var t_nm := LocalizationManager.t("shop_pass_tix_t") if LocalizationManager != null else "1× Tiket Turnamen (Gold)"
				if _validate_shop_purchase(t_nm, "gold", tix_gold_price, 1):
					InventoryController.buy_tickets(1, "gold")
		)
		_add_featured_pass_card(
			pass_grid,
			"ticket",
			Color(0.24, 0.84, 0.98),
			LocalizationManager.t("shop_pass_tix_dia_t") if LocalizationManager != null else "1× Tiket Turnamen (Berlian)",
			LocalizationManager.t("shop_pass_tix_dia_s") if LocalizationManager != null else "Beli satuan instan dengan Berlian",
			LocalizationManager.t("shop_pass_tix_dia_b") if LocalizationManager != null else "15 Berlian",
			func():
				var td_nm := LocalizationManager.t("shop_pass_tix_dia_t") if LocalizationManager != null else "1× Tiket Turnamen (Berlian)"
				if _validate_shop_purchase(td_nm, "diamond", tix_dia_price, 1):
					InventoryController.buy_tickets(1, "diamond")
		)
		_add_featured_pass_card(
			pass_grid,
			"vip",
			Color(0.98, 0.80, 0.22),
			LocalizationManager.t("shop_pass_vip_t") if LocalizationManager != null else "VIP Galatama 7 Hari",
			LocalizationManager.t("shop_pass_vip_s") if LocalizationManager != null else "Lencana VIP & kolam Bogor VIP",
			LocalizationManager.t("shop_pass_vip_b") if LocalizationManager != null else "50 Berlian",
			func():
				var v_nm := LocalizationManager.t("shop_pass_vip_t") if LocalizationManager != null else "VIP Galatama 7 Hari"
				if _validate_shop_purchase(v_nm, "diamond", 50, 1):
					InventoryController.buy_vip(7)
		)
		_add_featured_pass_card(
			pass_grid,
			"bait",
			Color(0.32, 0.90, 0.62),
			LocalizationManager.t("shop_pass_bait_t") if LocalizationManager != null else "Paket Oplosan Babon",
			LocalizationManager.t("shop_pass_bait_s") if LocalizationManager != null else "Racik 2 Pelet + 1 Essen Pandan",
			LocalizationManager.t("shop_pass_bait_b") if LocalizationManager != null else "Racik Cepat",
			func(): InventoryController.craft_oplosan("Oplosan Pandan Subang", {"ing_pelet_halus": 2, "ing_essen_pandan": 1}, "ikan_mas_babon")
		)

	var owned_set: Dictionary = {}
	var owned_dur: Dictionary = {}
	for o in InventoryController.owned_equipment:
		if typeof(o) == TYPE_DICTIONARY:
			var oid: String = String(o.get("equipment_id", ""))
			owned_set[oid] = true
			owned_dur[oid] = int(o.get("durability_current", 100))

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
			var iid_low: String = String(item.get("id", "")).to_lower()
			# Hats taken out cleanly per user UX direction!
			if cat == "hat" or "hat_" in iid_low or "peci" in iid_low or "bucket" in iid_low or "caping" in iid_low or "kacamata" in iid_low:
				continue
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
			sec_lbl.text = LocalizationManager.t("shop_sec_gear") if LocalizationManager != null else "PERLENGKAPAN JORAN, REEL, SENAR & KOSMETIK"
			_shop_box.add_child(sec_lbl)

			var eq_grid := GridContainer.new()
			eq_grid.columns = 2
			eq_grid.add_theme_constant_override("h_separation", 10)
			eq_grid.add_theme_constant_override("v_separation", 10)
			_shop_box.add_child(eq_grid)

			for eq_item in filtered_eq:
				var eq: Dictionary = eq_item
				_add_equipment_visual_card(eq_grid, eq, owned_set, equipped_ids, owned_dur)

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
			ing_hdr.text = LocalizationManager.t("shop_sec_ing") if LocalizationManager != null else "BAHAN BAKU RACIKAN UMPAN & ESSEN GALATAMA"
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
				var raw_ing_n := String(ing.get("name", ing_id))
				iname.text = LocalizationManager.translate_ingredient_name(ing_id, raw_ing_n) if LocalizationManager != null else raw_ing_n
				iv.add_child(iname)

				var isub := Label.new()
				isub.add_theme_font_size_override("font_size", 11)
				isub.modulate = Color(0.62, 0.92, 0.74) if owned_qty > 0 else Color(0.76, 0.82, 0.88)
				isub.text = LocalizationManager.t("shop_ing_stock_fmt", [owned_qty, price_g]) if LocalizationManager != null else ("Stok Tas: %d pcs  •  %d Gold/pcs" % [owned_qty, price_g])
				iv.add_child(isub)

				var bbtn := Button.new()
				bbtn.text = "+3 (%dG)" % (price_g * 3)
				bbtn.custom_minimum_size = Vector2(82, 34)
				bbtn.add_theme_font_size_override("font_size", 12)
				Style.primary(bbtn)
				bbtn.pressed.connect(func():
					AudioManager.play_ui_tap()
					if _validate_shop_purchase(iname.text, "gold", price_g * 3, 1):
						InventoryController.buy_ingredient(ing_id, 3)
				)
				irow.add_child(bbtn)

		if not prepared_baits.is_empty():
			var pb_hdr := Label.new()
			pb_hdr.add_theme_font_size_override("font_size", 13)
			pb_hdr.modulate = Color(0.56, 0.96, 0.76)
			pb_hdr.text = LocalizationManager.t("shop_sec_prepared") if LocalizationManager != null else "STOK UMPAN OPLOSAN SIAP PAKAI DI TAS ANDA"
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
				bq.text = LocalizationManager.t("shop_bait_left_fmt", [bqty]) if LocalizationManager != null else ("Sisa Stok: %d porsi" % bqty)
				bv.add_child(bq)

				var ebtn := Button.new()
				ebtn.text = (LocalizationManager.t("shop_active_btn") if is_eq_b else LocalizationManager.t("shop_use_btn")) if LocalizationManager != null else ("Aktif ✓" if is_eq_b else "Pakai")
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
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)
	h.add_child(Widgets.GearArtIcon.new(icon_kind, accent, Vector2(46, 46)))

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


func _add_equipment_visual_card(parent: GridContainer, eq: Dictionary, owned_set: Dictionary, equipped_ids: Dictionary, owned_dur: Dictionary = {}) -> void:
	var eq_id: String = String(eq.get("id", ""))
	var cat: String = String(eq.get("category", "rod")).to_lower()
	var is_owned: bool = owned_set.has(eq_id)
	var is_equipped: bool = equipped_ids.has(eq_id)
	var dur_max: int = maxi(1, int(eq.get("durability_max", 100)))
	var dur_cur: int = int(owned_dur.get(eq_id, dur_max))
	var missing_dur: int = maxi(0, dur_max - dur_cur)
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
	top.add_child(Widgets.GearArtIcon.new(eq_id + "_" + cat, accent, Vector2(58, 58)))

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 2)
	top.add_child(title_col)

	var nm := Label.new()
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nm.add_theme_font_size_override("font_size", 13)
	var raw_eq_name := String(eq.get("name", eq_id))
	nm.text = LocalizationManager.translate_equipment_name(eq_id, raw_eq_name) if (LocalizationManager != null and LocalizationManager.has_method("translate_equipment_name")) else raw_eq_name
	title_col.add_child(nm)

	var meta := Label.new()
	meta.add_theme_font_size_override("font_size", 11)
	meta.modulate = Color(0.45, 0.98, 0.68) if is_equipped else Color(0.74, 0.84, 0.92)
	var cat_label: String = LocalizationManager.t("cat_" + cat) if LocalizationManager != null else cat.capitalize()
	var tag_eq := LocalizationManager.t("shop_equipped_tag") if LocalizationManager != null else "TERPASANG"
	var tag_ow := LocalizationManager.t("shop_owned_tag") if LocalizationManager != null else "DIMILIKI"
	meta.text = "%s  •  Min. Lv.%d%s" % [cat_label, min_lv, ("  •  " + tag_eq) if is_equipped else (("  •  " + tag_ow) if is_owned else "")]
	title_col.add_child(meta)

	# Visual Comparative Stat Bars
	var lbl_load := LocalizationManager.t("stat_max_load") if LocalizationManager != null else "Beban Maks"
	var lbl_rng := LocalizationManager.t("stat_range") if LocalizationManager != null else "Jangkauan"
	var lbl_drg := LocalizationManager.t("stat_drag") if LocalizationManager != null else "Halus Drag"
	var lbl_cnd := LocalizationManager.t("stat_cond") if LocalizationManager != null else "Kondisi"
	if strength_kg > 0.0:
		_add_stat_bar(v, lbl_load, "%.1f kg" % strength_kg, clampf(strength_kg / 24.0, 0.1, 1.0), accent)
	if cast_bonus_m > 0.0:
		_add_stat_bar(v, lbl_rng, "%.0f m" % cast_bonus_m, clampf(cast_bonus_m / 26.0, 0.1, 1.0), Color(0.36, 0.86, 1.0))
	elif drag_smooth > 0.0:
		_add_stat_bar(v, lbl_drg, "%d%%" % int(round(drag_smooth * 100.0)), clampf(drag_smooth, 0.1, 1.0), Color(0.38, 0.94, 0.68))
	if is_owned and cat in ["rod", "reel", "line", "hook"]:
		var dur_ratio: float = clampf(float(dur_cur) / float(dur_max), 0.0, 1.0)
		var dur_col: Color = Color(0.96, 0.34, 0.28) if dur_ratio < 0.35 else (Color(0.98, 0.80, 0.26) if dur_ratio < 0.70 else Color(0.34, 0.94, 0.66))
		_add_stat_bar(v, lbl_cnd, "%d/%d" % [dur_cur, dur_max], dur_ratio, dur_col)

	var cta_row := HBoxContainer.new()
	cta_row.add_theme_constant_override("separation", 6)
	v.add_child(cta_row)
	var cta := Button.new()
	cta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cta.custom_minimum_size = Vector2(0, 32)
	cta.add_theme_font_size_override("font_size", 12)
	if is_equipped:
		cta.text = LocalizationManager.t("shop_using_btn") if LocalizationManager != null else "Sedang Dipakai ✓"
		cta.disabled = true
	elif is_owned:
		cta.text = LocalizationManager.t("shop_equip_btn") if LocalizationManager != null else "Pasang Perlengkapan"
		Style.primary(cta)
		cta.pressed.connect(func():
			AudioManager.play_ui_tap()
			InventoryController.equip_gear(eq_id)
		)
	elif dia_p > 0 and gold_p <= 0:
		cta.text = LocalizationManager.t("shop_buy_dia_fmt", [dia_p]) if LocalizationManager != null else ("Beli (%d Berlian)" % dia_p)
		Style.primary(cta)
		cta.pressed.connect(func():
			AudioManager.play_ui_tap()
			if _validate_shop_purchase(nm.text, "diamond", dia_p, min_lv):
				InventoryController.buy_equipment(eq_id, "diamond")
		)
	else:
		cta.text = LocalizationManager.t("shop_buy_gold_fmt", [Widgets.format_idr_number(gold_p)]) if LocalizationManager != null else ("Beli (%s Gold)" % Widgets.format_idr_number(gold_p))
		Style.primary(cta)
		cta.pressed.connect(func():
			AudioManager.play_ui_tap()
			if _validate_shop_purchase(nm.text, "gold", gold_p, min_lv):
				InventoryController.buy_equipment(eq_id, "gold")
		)
	cta_row.add_child(cta)
	if is_owned and missing_dur > 0 and cat in ["rod", "reel", "line", "hook"]:
		var rep_cost: int = maxi(15, missing_dur * 2)
		var rep_btn := Button.new()
		rep_btn.text = LocalizationManager.t("shop_repair_fmt", [rep_cost]) if LocalizationManager != null else ("🔧 Servis (%dG)" % rep_cost)
		rep_btn.custom_minimum_size = Vector2(106, 32)
		rep_btn.add_theme_font_size_override("font_size", 11)
		rep_btn.pressed.connect(func():
			AudioManager.play_ui_tap()
			InventoryController.repair_equipment(eq_id)
		)
		cta_row.add_child(rep_btn)
		if InventoryController.get_ad_remaining("free_rod_repair") > 0:
			var ad_rep_btn := Button.new()
			ad_rep_btn.text = LocalizationManager.t("ad_shop_free_repair_btn") if LocalizationManager != null else "🎬 Gratis"
			ad_rep_btn.custom_minimum_size = Vector2(88, 32)
			ad_rep_btn.add_theme_font_size_override("font_size", 11)
			ad_rep_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.10, 0.34, 0.22, 0.96), 10, Color(0.42, 0.96, 0.64, 0.86), 1))
			ad_rep_btn.pressed.connect(func():
				AudioManager.play_ui_tap()
				InventoryController.watch_rewarded_ad("free_rod_repair", eq_id)
			)
			cta_row.add_child(ad_rep_btn)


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
	id_lbl.text = LocalizationManager.t("soc_player_id_fmt", [AuthenticationManager.player_id]) if LocalizationManager != null else ("ID Pemancing: %s" % AuthenticationManager.player_id)
	id_v.add_child(id_lbl)

	var copy_btn := Button.new()
	copy_btn.text = LocalizationManager.t("soc_copy_id") if LocalizationManager != null else "Salin ID"
	copy_btn.custom_minimum_size = Vector2(88, 34)
	copy_btn.pressed.connect(func():
		DisplayServer.clipboard_set(AuthenticationManager.player_id)
		_set_feedback(LocalizationManager.t("soc_copied_id") if LocalizationManager != null else "Player ID disalin ke clipboard!")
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
	cust_hdr.text = LocalizationManager.t("social_custom_hdr") if LocalizationManager != null else "KUSTOMISASI PEMANCING (KOLEKSI MILIK ANDA)"
	cust_v.add_child(cust_hdr)

	var owned_cos := {}
	for oe in InventoryController.owned_equipment:
		if typeof(oe) == TYPE_DICTIONARY:
			owned_cos[String(oe.get("equipment_id", ""))] = true
	owned_cos["skin_angler_jacket_blue"] = true
	owned_cos["hat_cap_galatama"] = true

	var active_skin: String = String(AuthenticationManager.profile_data.get("character_skin", "angler_jacket_blue"))
	var active_hat: String = String(AuthenticationManager.profile_data.get("hat_cosmetic", "cap_galatama"))
	var active_sl: String = String(AuthenticationManager.profile_data.get("starlight_cosmetic", "starlight_green"))

	var cos_flow := HFlowContainer.new()
	cos_flow.add_theme_constant_override("h_separation", 6)
	cos_flow.add_theme_constant_override("v_separation", 6)
	cust_v.add_child(cos_flow)

	for citem in [
		["skin_angler_jacket_blue", "angler_jacket_blue", "skin"],
		["skin_angler_batik_gold", "angler_batik_gold", "skin"],
		["skin_jersey_merah_putih", "jersey_merah_putih", "skin"],
		["skin_hoodie_malam_neon", "hoodie_malam_neon", "skin"],
		["skin_kemeja_jawara_sunda", "kemeja_jawara_sunda", "skin"],
		["hat_cap_galatama", "cap_galatama", "hat"],
		["hat_caping_sunda", "caping_sunda", "hat"],
		["hat_bucket_empang", "bucket_empang", "hat"],
		["hat_kacamata_pro", "kacamata_pro", "hat"],
		["hat_peci_jawara", "peci_jawara", "hat"],
		["cosmetic_starlight_cyan", "starlight_cyan", "starlight"],
		["cosmetic_starlight_gold", "starlight_gold", "starlight"],
	]:
		var eq_id: String = String(citem[0])
		var val_id: String = String(citem[1])
		var cslot: String = String(citem[2])
		var is_ow: bool = owned_cos.has(eq_id)
		var is_act: bool = (cslot == "skin" and active_skin == val_id) or (cslot == "hat" and active_hat == val_id) or (cslot == "starlight" and active_sl == val_id)
		var cname: String = LocalizationManager.translate_equipment_name(eq_id, val_id.replace("_", " ").capitalize()) if LocalizationManager != null else val_id
		var cb := Button.new()
		cb.add_theme_font_size_override("font_size", 11)
		cb.text = ("✓ " + cname) if is_act else (cname if is_ow else ("🔒 " + cname))
		cb.disabled = is_act
		cb.pressed.connect(func():
			AudioManager.play_ui_tap()
			if not is_ow:
				_set_feedback(LocalizationManager.t("social_locked_shop") if LocalizationManager != null else "Beli kosmetik ini dulu di Toko!")
				_shop_filter = "line_cosmetic"
				open_tab(2)
				return
			InventoryController.equip_gear(eq_id)
			_rebuild_social_tab()
		)
		cos_flow.add_child(cb)

	# 0. Edit Angler Display Name Profile Card
	var edit_prof_card := PanelContainer.new()
	edit_prof_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.14, 0.21, 0.92), 15, Color(0.42, 0.88, 1.0, 0.40), 1))
	_social_box.add_child(edit_prof_card)
	var edit_pv := VBoxContainer.new()
	edit_pv.add_theme_constant_override("separation", 6)
	edit_prof_card.add_child(edit_pv)
	var edit_phdr := Label.new()
	edit_phdr.add_theme_font_size_override("font_size", 13)
	edit_phdr.modulate = Color(0.55, 0.94, 1.0)
	edit_phdr.text = LocalizationManager.t("profile_edit_hdr") if LocalizationManager != null else "EDIT PROFIL PEMANCING"
	edit_pv.add_child(edit_phdr)
	var edit_prow := HBoxContainer.new()
	edit_prow.add_theme_constant_override("separation", 8)
	edit_pv.add_child(edit_prow)
	var name_ed := LineEdit.new()
	name_ed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_ed.max_length = 24
	name_ed.text = AuthenticationManager.display_name
	edit_prow.add_child(name_ed)
	var save_p_btn := Button.new()
	save_p_btn.custom_minimum_size = Vector2(116, 34)
	save_p_btn.text = LocalizationManager.t("profile_save_btn") if LocalizationManager != null else "Simpan Nama"
	Style.primary(save_p_btn)
	save_p_btn.pressed.connect(func():
		AudioManager.play_ui_tap()
		var nn := name_ed.text.strip_edges()
		if nn.length() >= 3:
			AuthenticationManager.update_profile_display(nn)
			_set_feedback(LocalizationManager.t("profile_saved_ok") if LocalizationManager != null else "✓ Profil diperbarui!")
	)
	edit_prow.add_child(save_p_btn)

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
	f_hdr.text = LocalizationManager.t("soc_friends_hdr") if LocalizationManager != null else "TEMAN MANCING & UNDANGAN LAPAK"
	fv.add_child(f_hdr)

	var add_f_row := HBoxContainer.new()
	add_f_row.add_theme_constant_override("separation", 8)
	fv.add_child(add_f_row)
	var f_in := LineEdit.new()
	f_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f_in.placeholder_text = LocalizationManager.t("soc_friend_ph") if LocalizationManager != null else "Tempel Player ID teman untuk mengundang..."
	add_f_row.add_child(f_in)
	var f_btn := Button.new()
	f_btn.text = LocalizationManager.t("soc_add_friend") if LocalizationManager != null else "Tambah Teman"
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
				acc_b.text = LocalizationManager.t("soc_accept") if LocalizationManager != null else "Terima"
				acc_b.pressed.connect(func(): chat_ctrl.accept_friend_request(fid))
				row.add_child(acc_b)
			elif st == "accepted" and not RoomManager.current_room_id.is_empty():
				var inv_b := Button.new()
				inv_b.text = LocalizationManager.t("soc_invite_pond") if LocalizationManager != null else "Undang ke Kolam"
				inv_b.pressed.connect(func(): chat_ctrl.invite_friend_to_current_room(fid))
				row.add_child(inv_b)

	# 2B. Live Clan War Leaderboard Card (Aggregated from PostgreSQL 16)
	var cw_card := PanelContainer.new()
	cw_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.14, 0.20, 0.93), 15, Color(0.98, 0.74, 0.24, 0.55), 2))
	_social_box.add_child(cw_card)
	var cwv := VBoxContainer.new()
	cwv.add_theme_constant_override("separation", 6)
	cw_card.add_child(cwv)
	var cw_hdr := Label.new()
	cw_hdr.add_theme_font_size_override("font_size", 14)
	cw_hdr.modulate = Color(1.0, 0.88, 0.40)
	cw_hdr.text = LocalizationManager.t("cw_title") if LocalizationManager != null else "⚔ PERANG KLAN GALATAMA (LIVE RANKING)"
	cwv.add_child(cw_hdr)
	var cw_list: Array = InventoryController.clan_war_entries
	if cw_list.is_empty():
		var cwe := Label.new()
		cwe.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cwe.add_theme_font_size_override("font_size", 12)
		cwe.modulate = Color(0.75, 0.85, 0.92)
		cwe.text = LocalizationManager.t("cw_empty") if LocalizationManager != null else "Belum ada klub terdaftar di Perang Klan — bentuk klub pertama di bawah!"
		cwv.add_child(cwe)
	else:
		for i in range(mini(5, cw_list.size())):
			var raw_cw: Variant = cw_list[i]
			if typeof(raw_cw) != TYPE_DICTIONARY:
				continue
			var cw: Dictionary = raw_cw
			var cw_row := HBoxContainer.new()
			cw_row.add_theme_constant_override("separation", 8)
			cwv.add_child(cw_row)
			var rk_l := Label.new()
			rk_l.custom_minimum_size = Vector2(30, 0)
			rk_l.add_theme_font_size_override("font_size", 13)
			rk_l.modulate = Color(1.0, 0.86, 0.34) if i < 3 else Color(0.78, 0.86, 0.92)
			rk_l.text = "#%d" % int(cw.get("rank", i + 1))
			cw_row.add_child(rk_l)
			var nm_cw := Label.new()
			nm_cw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nm_cw.add_theme_font_size_override("font_size", 12)
			nm_cw.text = "[%s] %s" % [String(cw.get("tag", "")), String(cw.get("name", ""))]
			cw_row.add_child(nm_cw)
			var st_cw := Label.new()
			st_cw.add_theme_font_size_override("font_size", 11)
			st_cw.modulate = Color(0.54, 0.96, 0.74)
			var cw_w := LocalizationManager.format_weight_kg(float(cw.get("heaviest_catch_kg", 0.0)), false) if LocalizationManager != null else ("%.2f kg" % float(cw.get("heaviest_catch_kg", 0.0))).replace(".", ",")
			st_cw.text = LocalizationManager.t("cw_stats_fmt", [int(cw.get("war_points", 0)), int(cw.get("member_count", 1)), cw_w]) if LocalizationManager != null else ("%d Poin • %d Anggota • %s" % [int(cw.get("war_points", 0)), int(cw.get("member_count", 1)), cw_w])
			cw_row.add_child(st_cw)

	# 2c. Real-Time 5v5 Clan War Arena Match Lobby (North #1-5 vs South #26-30)
	var cw5_card := PanelContainer.new()
	cw5_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.11, 0.08, 0.14, 0.94), 15, Color(1.0, 0.48, 0.24, 0.58), 2))
	_social_box.add_child(cw5_card)
	var cw5v := VBoxContainer.new()
	cw5v.add_theme_constant_override("separation", 8)
	cw5_card.add_child(cw5v)
	var cw5_top := HBoxContainer.new()
	cw5_top.add_theme_constant_override("separation", 8)
	cw5v.add_child(cw5_top)
	var cw5_hdr := Label.new()
	cw5_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cw5_hdr.add_theme_font_size_override("font_size", 13)
	cw5_hdr.modulate = Color(1.0, 0.78, 0.36)
	cw5_hdr.text = LocalizationManager.t("cw5_hdr") if LocalizationManager != null else "⚔️ CLAN WAR REAL-TIME 5v5 (LAPAK #1–5 vs #26–30)"
	cw5_top.add_child(cw5_hdr)
	var cw5_create := Button.new()
	cw5_create.text = LocalizationManager.t("cw5_create_btn") if LocalizationManager != null else "Buat Match 5v5"
	cw5_create.custom_minimum_size = Vector2(128, 34)
	Style.primary(cw5_create)
	cw5_create.pressed.connect(func():
		AudioManager.play_ui_tap()
		if chat_ctrl != null:
			chat_ctrl.create_clan_war_5v5("pond_bogor_vip", "", 300)
	)
	cw5_top.add_child(cw5_create)
	var cw_matches: Array = chat_ctrl.clan_war_matches if chat_ctrl != null else []
	if cw_matches.is_empty():
		var cw5_e := Label.new()
		cw5_e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cw5_e.add_theme_font_size_override("font_size", 11)
		cw5_e.modulate = Color(0.80, 0.86, 0.92)
		cw5_e.text = LocalizationManager.t("cw5_empty") if LocalizationManager != null else "Belum ada ruang Clan War 5v5 aktif. Buat tantangan baru untuk klanmu!"
		cw5v.add_child(cw5_e)
	else:
		for m_raw in cw_matches:
			if typeof(m_raw) != TYPE_DICTIONARY:
				continue
			var m: Dictionary = m_raw
			var mrow := HBoxContainer.new()
			mrow.add_theme_constant_override("separation", 8)
			cw5v.add_child(mrow)
			var tag_a := String(m.get("clan_a_tag", "?"))
			var tag_b := String(m.get("clan_b_tag", ""))
			if tag_b.is_empty():
				tag_b = LocalizationManager.t("cw5_open_slot") if LocalizationManager != null else "TERBUKA"
			var mlbl := Label.new()
			mlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			mlbl.add_theme_font_size_override("font_size", 12)
			mlbl.text = "⚔ [%s] vs [%s]  •  %d/10" % [tag_a, tag_b, int(m.get("current_players", 0))]
			mrow.add_child(mlbl)
			var mjoin := Button.new()
			mjoin.text = LocalizationManager.t("cw5_join_btn") if LocalizationManager != null else "Gabung 5v5"
			mjoin.custom_minimum_size = Vector2(96, 32)
			Style.primary(mjoin)
			var rid_m := String(m.get("room_id", ""))
			mjoin.pressed.connect(func():
				AudioManager.play_ui_tap()
				visible = false
				RoomManager.join_direct_room(rid_m)
			)
			mrow.add_child(mjoin)

	# 2d. Bait Gift & 2-Way Barter Exchange (Friends / Clanmates)
	var bt_card := PanelContainer.new()
	bt_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.06, 0.14, 0.16, 0.94), 15, Color(0.32, 0.92, 0.72, 0.45), 1))
	_social_box.add_child(bt_card)
	var btv := VBoxContainer.new()
	btv.add_theme_constant_override("separation", 8)
	bt_card.add_child(btv)
	var bt_hdr := Label.new()
	bt_hdr.add_theme_font_size_override("font_size", 13)
	bt_hdr.modulate = Color(0.45, 0.98, 0.78)
	bt_hdr.text = LocalizationManager.t("barter_hdr") if LocalizationManager != null else "🎁 KIRIM & BARTER UMPAN (TEMAN / KLAN)"
	btv.add_child(bt_hdr)
	var bt_form := HBoxContainer.new()
	bt_form.add_theme_constant_override("separation", 6)
	btv.add_child(bt_form)
	var friend_opt := OptionButton.new()
	friend_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var accepted_friends: Array = []
	if chat_ctrl != null:
		for f_raw in chat_ctrl.friends_list:
			if typeof(f_raw) == TYPE_DICTIONARY and String(f_raw.get("status", "")) == "accepted":
				accepted_friends.append(f_raw)
				friend_opt.add_item(String(f_raw.get("display_name", f_raw.get("friend_user_id", ""))))
	if accepted_friends.is_empty():
		friend_opt.add_item("—")
	bt_form.add_child(friend_opt)
	var trade_ings := ["ing_pelet_halus", "ing_kroto_kristal", "ing_essen_lele", "ing_jagung_manis", "ing_tuna_deho", "ing_kacang_mede", "ing_roti_santan", "ing_essen_pandan"]
	var offer_opt := OptionButton.new()
	var req_opt := OptionButton.new()
	for iid in trade_ings:
		var lbl_i: String = String(LocalizationManager.translate_ingredient_name(iid, iid.replace("ing_", "").capitalize())) if LocalizationManager != null else iid.replace("ing_", "").capitalize()
		offer_opt.add_item(lbl_i)
		req_opt.add_item(lbl_i)
	req_opt.select(1)
	bt_form.add_child(offer_opt)
	var qty_spin := SpinBox.new()
	qty_spin.min_value = 1
	qty_spin.max_value = 20
	qty_spin.value = 2
	qty_spin.custom_minimum_size = Vector2(68, 0)
	bt_form.add_child(qty_spin)
	var bt_btns := HBoxContainer.new()
	bt_btns.add_theme_constant_override("separation", 6)
	btv.add_child(bt_btns)
	var gift_b := Button.new()
	gift_b.text = LocalizationManager.t("barter_gift_btn") if LocalizationManager != null else "Kirim Hadiah"
	Style.primary(gift_b)
	gift_b.pressed.connect(func():
		AudioManager.play_ui_tap()
		if accepted_friends.is_empty() or chat_ctrl == null:
			_set_feedback(LocalizationManager.t("barter_need_friend") if LocalizationManager != null else "Pilih teman terlebih dahulu.")
			return
		var tgt: Dictionary = accepted_friends[clampi(friend_opt.selected, 0, accepted_friends.size() - 1)]
		chat_ctrl.gift_bait(String(tgt.get("friend_user_id", "")), trade_ings[clampi(offer_opt.selected, 0, trade_ings.size() - 1)], int(qty_spin.value))
	)
	bt_btns.add_child(gift_b)
	bt_btns.add_child(req_opt)
	var barter_b := Button.new()
	barter_b.text = LocalizationManager.t("barter_offer_btn") if LocalizationManager != null else "Tawar Barter"
	barter_b.pressed.connect(func():
		AudioManager.play_ui_tap()
		if accepted_friends.is_empty() or chat_ctrl == null:
			_set_feedback(LocalizationManager.t("barter_need_friend") if LocalizationManager != null else "Pilih teman terlebih dahulu.")
			return
		var tgt: Dictionary = accepted_friends[clampi(friend_opt.selected, 0, accepted_friends.size() - 1)]
		chat_ctrl.create_bait_barter(
			String(tgt.get("friend_user_id", "")),
			trade_ings[clampi(offer_opt.selected, 0, trade_ings.size() - 1)],
			int(qty_spin.value),
			trade_ings[clampi(req_opt.selected, 0, trade_ings.size() - 1)],
			int(qty_spin.value)
		)
	)
	bt_btns.add_child(barter_b)
	var trades_list: Array = chat_ctrl.bait_trades if chat_ctrl != null else []
	if trades_list.is_empty():
		var bte := Label.new()
		bte.add_theme_font_size_override("font_size", 11)
		bte.modulate = Color(0.75, 0.85, 0.90)
		bte.text = LocalizationManager.t("barter_empty") if LocalizationManager != null else "Belum ada riwayat kirim atau barter umpan."
		btv.add_child(bte)
	else:
		for ti in range(mini(5, trades_list.size())):
			var tr_raw: Variant = trades_list[ti]
			if typeof(tr_raw) != TYPE_DICTIONARY:
				continue
			var tr: Dictionary = tr_raw
			var trow := HBoxContainer.new()
			trow.add_theme_constant_override("separation", 6)
			btv.add_child(trow)
			var off_nm: String = String(LocalizationManager.translate_ingredient_name(String(tr.get("offer_item_id", "")), String(tr.get("offer_item_id", "")))) if LocalizationManager != null else String(tr.get("offer_item_id", ""))
			var req_id_s := String(tr.get("request_item_id", ""))
			var req_nm: String = String(LocalizationManager.translate_ingredient_name(req_id_s, req_id_s)) if (LocalizationManager != null and not req_id_s.is_empty()) else req_id_s
			var is_barter := String(tr.get("trade_type", "")) == "barter"
			var tdesc := Label.new()
			tdesc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tdesc.add_theme_font_size_override("font_size", 11)
			tdesc.text = ("%s: %dx %s ⇄ %dx %s [%s]" % [String(tr.get("from_display_name", "")), int(tr.get("offer_qty", 1)), off_nm, int(tr.get("request_qty", 1)), req_nm, String(tr.get("status", "")).to_upper()]) if is_barter else ("🎁 %s → %s: %dx %s" % [String(tr.get("from_display_name", "")), String(tr.get("to_display_name", "")), int(tr.get("offer_qty", 1)), off_nm])
			trow.add_child(tdesc)
			if String(tr.get("status", "")) == "pending" and chat_ctrl != null:
				var tr_id := String(tr.get("id", ""))
				if String(tr.get("to_user_id", "")) == AuthenticationManager.player_id:
					var acc_b := Button.new()
					acc_b.text = LocalizationManager.t("barter_accept_btn") if LocalizationManager != null else "Terima"
					Style.primary(acc_b)
					acc_b.pressed.connect(func(): chat_ctrl.accept_bait_barter(tr_id))
					trow.add_child(acc_b)
				var dec_b := Button.new()
				var is_mine := String(tr.get("from_user_id", "")) == AuthenticationManager.player_id
				dec_b.text = LocalizationManager.t("barter_cancel_btn" if is_mine else "barter_decline_btn") if LocalizationManager != null else ("Batal" if is_mine else "Tolak")
				dec_b.pressed.connect(func(): chat_ctrl.decline_bait_barter(tr_id))
				trow.add_child(dec_b)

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
	clan_hdr.text = LocalizationManager.t("soc_clans_hdr") if LocalizationManager != null else "KLUB & KLAN GALATAMA INDONESIA"
	cv.add_child(clan_hdr)

	var c_row := HBoxContainer.new()
	c_row.add_theme_constant_override("separation", 8)
	cv.add_child(c_row)
	var tag_in := LineEdit.new()
	tag_in.custom_minimum_size = Vector2(96, 0)
	tag_in.placeholder_text = LocalizationManager.t("soc_clan_tag_ph") if LocalizationManager != null else "TAG (JKT)"
	tag_in.max_length = 6
	c_row.add_child(tag_in)
	var cname_in := LineEdit.new()
	cname_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cname_in.placeholder_text = LocalizationManager.t("soc_clan_name_ph") if LocalizationManager != null else "Nama Klub Galatama Baru"
	c_row.add_child(cname_in)
	var c_create := Button.new()
	c_create.text = LocalizationManager.t("soc_create_clan") if LocalizationManager != null else "Bentuk Klub"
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
			var mem_txt := LocalizationManager.t("soc_members_fmt", [int(cl.get("member_count", 1))]) if LocalizationManager != null else ("%d Anggota" % int(cl.get("member_count", 1)))
			clbl.text = "[%s] %s  •  %s" % [String(cl.get("tag", "")), String(cl.get("name", "")), mem_txt]
			crow.add_child(clbl)
			var jbtn := Button.new()
			jbtn.text = LocalizationManager.t("soc_join_clan") if LocalizationManager != null else "Gabung"
			jbtn.pressed.connect(func(): chat_ctrl.join_clan(cid))
			crow.add_child(jbtn)

	# 4. Google Account Recovery Linking
	var link_card := PanelContainer.new()
	link_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.13, 0.18, 0.90), 15))
	_social_box.add_child(link_card)
	var lv := HBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	link_card.add_child(lv)
	var g_btn := Button.new()
	g_btn.text = LocalizationManager.t("soc_link_google")
	g_btn.visible = not InventoryController.google_client.is_empty()
	g_btn.pressed.connect(func(): InventoryController.google_sign_in(true))
	lv.add_child(g_btn)
	var privacy := Button.new()
	privacy.text = LocalizationManager.t("privacy_rules")
	privacy.pressed.connect(func(): OS.shell_open(NetworkManager.PRODUCTION_HTTP_URL + "/privacy"))
	lv.add_child(privacy)
	if InventoryController.privacy_options_required:
		var options := Button.new()
		options.text = LocalizationManager.t("privacy_ads")
		options.pressed.connect(InventoryController.show_ad_privacy_options)
		lv.add_child(options)

	# 5. Privacy & Permanent Account Deletion (Google Play Data Safety S07)
	var del_card := PanelContainer.new()
	del_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.16, 0.07, 0.08, 0.90), 15, Color(0.92, 0.34, 0.34, 0.45), 1))
	_social_box.add_child(del_card)
	var dv := HBoxContainer.new()
	dv.add_theme_constant_override("separation", 10)
	del_card.add_child(dv)
	var del_lbl := Label.new()
	del_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	del_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	del_lbl.add_theme_font_size_override("font_size", 12)
	del_lbl.modulate = Color(0.96, 0.80, 0.80)
	del_lbl.text = LocalizationManager.t("soc_privacy_del_desc") if LocalizationManager != null else "Privasi & Data Akun: Hapus akun dan seluruh data profil secara permanen."
	dv.add_child(del_lbl)
	var del_btn := Button.new()
	del_btn.custom_minimum_size = Vector2(168, 48)
	del_btn.text = LocalizationManager.t("soc_del_acct_btn") if LocalizationManager != null else "Hapus Akun"
	del_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.45, 0.12, 0.14, 0.95), 12, Color(0.98, 0.42, 0.42, 0.80), 1))
	del_btn.set_meta("armed", false)
	del_btn.pressed.connect(func():
		if not bool(del_btn.get_meta("armed", false)):
			del_btn.set_meta("armed", true)
			del_btn.text = LocalizationManager.t("soc_del_acct_confirm") if LocalizationManager != null else "Konfirmasi Hapus?"
			return
		del_btn.disabled = true
		AuthenticationManager.delete_my_account()
	)
	dv.add_child(del_btn)


func _rebuild_quests_tab() -> void:
	if _quests_box == null:
		return
	for ch in _quests_box.get_children():
		ch.queue_free()

	# 0. Current Season Countdown & Claimable End-of-Season Rank Rewards
	preload("res://scripts/ui/SeasonRewardsCard.gd").build_into(_quests_box)

	var ret: Dictionary = InventoryController.retention_status
	var streak_day: int = int(ret.get("login_streak_day", 1))
	var checked_in: bool = bool(ret.get("checked_in_today", false))
	var sched: Array = ret.get("seven_day_schedule", [
		{"day": 1, "label": "+150 Gold"},
		{"day": 2, "label": "+250 Gold"},
		{"day": 3, "label": "+1 Tiket"},
		{"day": 4, "label": "+400 Gold"},
		{"day": 5, "label": "+15 Berlian"},
		{"day": 6, "label": "+600 Gold"},
		{"day": 7, "label": "+2 Tiket & 500G"},
	])

	# 1. 7-Day Daily Check-In Streak Card
	var login_card := PanelContainer.new()
	login_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.14, 0.20, 0.94), 16, Color(0.98, 0.80, 0.26, 0.55), 2))
	_quests_box.add_child(login_card)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	login_card.add_child(lv)

	var lhdr := HBoxContainer.new()
	lv.add_child(lhdr)
	var lt := Label.new()
	lt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lt.add_theme_font_size_override("font_size", 15)
	lt.modulate = Color(1.0, 0.90, 0.45)
	lt.text = LocalizationManager.t("daily_checkin_title") if LocalizationManager != null else "📅 Absen Harian 7 Hari"
	lhdr.add_child(lt)

	var claim_login_btn := Button.new()
	claim_login_btn.custom_minimum_size = Vector2(180, 34)
	claim_login_btn.disabled = checked_in
	claim_login_btn.text = (LocalizationManager.t("daily_checkin_done") if checked_in else LocalizationManager.t("daily_checkin_btn")) if LocalizationManager != null else ("✓ Sudah Absen" if checked_in else "Klaim Hadiah Hari Ini")
	Style.primary(claim_login_btn)
	claim_login_btn.pressed.connect(func():
		AudioManager.play_ui_tap()
		InventoryController.claim_daily_checkin()
	)
	lhdr.add_child(claim_login_btn)

	var day_row := HBoxContainer.new()
	day_row.add_theme_constant_override("separation", 6)
	lv.add_child(day_row)
	for item in sched:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = item
		var day_n: int = int(d.get("day", 1))
		var is_cur: bool = (day_n == streak_day)
		var is_past: bool = (day_n < streak_day) or (day_n == streak_day and checked_in)
		var dc := PanelContainer.new()
		dc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dc.add_theme_stylebox_override("panel", Widgets.make_glass_pill(
			Color(0.16, 0.34, 0.24, 0.94) if is_past else (Color(0.18, 0.28, 0.36, 0.95) if is_cur else Color(0.06, 0.10, 0.14, 0.85)),
			10,
			Color(0.98, 0.82, 0.28, 0.90) if is_cur else Color(0.55, 0.72, 0.84, 0.22),
			2 if is_cur else 1
		))
		day_row.add_child(dc)
		var dv := VBoxContainer.new()
		dv.alignment = BoxContainer.ALIGNMENT_CENTER
		dc.add_child(dv)
		var dl := Label.new()
		dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dl.add_theme_font_size_override("font_size", 11)
		dl.text = LocalizationManager.t("quest_day_fmt", [day_n, " ✓" if is_past else ""]) if LocalizationManager != null else ("H%d%s" % [day_n, " ✓" if is_past else ""])
		dv.add_child(dl)
		var rl := Label.new()
		rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rl.add_theme_font_size_override("font_size", 10)
		rl.modulate = Color(1.0, 0.88, 0.45)
		var raw_rl := String(d.get("label", ""))
		rl.text = LocalizationManager.translate_checkin_label(raw_rl) if (LocalizationManager != null and LocalizationManager.has_method("translate_checkin_label")) else raw_rl
		dv.add_child(rl)

	# 1B. Rewarded 2x Daily Bonus Gold Banner (+150 Gold, up to 4x/day)
	var rem_daily_ad: int = InventoryController.get_ad_remaining("double_daily_reward")
	var cap_daily_ad: int = int(InventoryController.ad_ticket_status.get("double_daily_cap", 4))
	var daily_ad_card := PanelContainer.new()
	daily_ad_card.visible = InventoryController.ad_ui_available()
	daily_ad_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.24, 0.17, 0.04, 0.95), 14, Color(1.0, 0.84, 0.28, 0.78), 1))
	_quests_box.add_child(daily_ad_card)
	var da_row := HBoxContainer.new()
	da_row.add_theme_constant_override("separation", 10)
	daily_ad_card.add_child(da_row)
	var da_v := VBoxContainer.new()
	da_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	da_v.add_theme_constant_override("separation", 2)
	da_row.add_child(da_v)
	var da_t := Label.new()
	da_t.add_theme_font_size_override("font_size", 13)
	da_t.modulate = Color(1.0, 0.92, 0.45)
	da_t.text = LocalizationManager.t("ad_double_daily_title") if LocalizationManager != null else "🎬 Bonus 2× Hadiah Harian (+150 Gold)"
	da_v.add_child(da_t)
	var da_s := Label.new()
	da_s.add_theme_font_size_override("font_size", 11)
	da_s.modulate = Color(0.92, 0.95, 0.88)
	da_s.text = LocalizationManager.t("ad_double_daily_sub_fmt", [rem_daily_ad, cap_daily_ad]) if LocalizationManager != null else ("Tonton 1 iklan singkat untuk klaim tambahan +150 Gold hari ini · Sisa: %d/%d" % [rem_daily_ad, cap_daily_ad])
	da_v.add_child(da_s)
	var da_btn := Button.new()
	da_btn.custom_minimum_size = Vector2(170, 34)
	da_btn.disabled = (rem_daily_ad <= 0)
	da_btn.text = (LocalizationManager.t("ad_ticket_cap") if rem_daily_ad <= 0 else LocalizationManager.t("ad_double_daily_btn")) if LocalizationManager != null else ("Batas Harian" if rem_daily_ad <= 0 else "🎬 Klaim 2× (+150G)")
	Style.primary(da_btn)
	da_btn.pressed.connect(func():
		AudioManager.play_ui_tap()
		InventoryController.watch_rewarded_ad("double_daily_reward")
	)
	da_row.add_child(da_btn)

	# 2. Daily Fishing Quests
	var qh := Label.new()
	qh.add_theme_font_size_override("font_size", 15)
	qh.modulate = Color(0.42, 0.95, 0.78)
	qh.text = LocalizationManager.t("quests_title") if LocalizationManager != null else "🎯 Misi Harian Galatama"
	_quests_box.add_child(qh)

	var quests: Array = ret.get("daily_quests", [
		{"id": "q_catch_3", "title_id": "Tangkap 3 Ikan Sah (Kail di Mulut)", "title_en": "Land 3 Valid Mouth-Hooked Fish", "progress": 0, "target": 3, "reward_gold": 300, "claimed": false},
		{"id": "q_craft_1", "title_id": "Racik 1 Umpan Oplosan Sendiri", "title_en": "Mix 1 Custom Oplosan Bait Recipe", "progress": 0, "target": 1, "reward_gold": 150, "claimed": false},
		{"id": "q_heavy_4kg", "title_id": "Tangkap 1 Ikan Besar (>= 4.0 kg)", "title_en": "Land 1 Big Fish (>= 4.0 kg)", "progress": 0, "target": 1, "reward_tickets": 1, "claimed": false},
	])
	for q_item in quests:
		if typeof(q_item) != TYPE_DICTIONARY:
			continue
		var q: Dictionary = q_item
		var qid: String = String(q.get("id", ""))
		var prog: int = int(q.get("progress", 0))
		var targ: int = maxi(1, int(q.get("target", 1)))
		var claimed: bool = bool(q.get("claimed", false))
		var rew_g: int = int(q.get("reward_gold", 0))
		var rew_t: int = int(q.get("reward_tickets", 0))
		var rew_str: String = (LocalizationManager.t("quest_rew_tix_fmt", [rew_t]) if LocalizationManager != null else ("+%d Tiket" % rew_t)) if rew_t > 0 else (LocalizationManager.t("quest_rew_gold_fmt", [rew_g]) if LocalizationManager != null else ("+%d Gold" % rew_g))

		var qc := PanelContainer.new()
		qc.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.07, 0.12, 0.17, 0.92), 14, Color(0.45, 0.82, 0.96, 0.30), 1))
		_quests_box.add_child(qc)
		var qrow := HBoxContainer.new()
		qrow.add_theme_constant_override("separation", 10)
		qc.add_child(qrow)
		var qv := VBoxContainer.new()
		qv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qv.add_theme_constant_override("separation", 4)
		qrow.add_child(qv)
		var qtitle := Label.new()
		qtitle.add_theme_font_size_override("font_size", 13)
		var q_localized: String = String(q.get("title_id", qid))
		if LocalizationManager != null:
			var lkey := "quest_" + qid.trim_prefix("q_")
			var tr := LocalizationManager.t(lkey)
			if tr != lkey:
				q_localized = tr
			elif LocalizationManager.current_lang != "id":
				q_localized = String(q.get("title_en", q_localized))
		qtitle.text = "%s  (%d/%d)  •  %s" % [q_localized, prog, targ, rew_str]
		qv.add_child(qtitle)
		var pbar := ProgressBar.new()
		pbar.min_value = 0
		pbar.max_value = targ
		pbar.value = prog
		pbar.show_percentage = false
		pbar.custom_minimum_size = Vector2(0, 10)
		qv.add_child(pbar)
		var qbtn := Button.new()
		qbtn.custom_minimum_size = Vector2(106, 34)
		qbtn.disabled = claimed or prog < targ
		qbtn.text = (LocalizationManager.t("quest_claimed") if claimed else LocalizationManager.t("quest_claim")) if LocalizationManager != null else ("✓ Diklaim" if claimed else "Klaim")
		if not qbtn.disabled:
			Style.primary(qbtn)
		qbtn.pressed.connect(func():
			AudioManager.play_ui_tap()
			InventoryController.claim_daily_quest(qid)
		)
		qrow.add_child(qbtn)

	# 3. 10-Tier Galatama Season Pass (Free + VIP Milestone Track backed by PostgreSQL 16)
	var sp: Dictionary = InventoryController.season_pass_status
	var sp_tiers: Array = sp.get("tiers", [
		{"tier": 1, "required_xp": 0, "free_label": "+150 Gold", "vip_label": "+1 Tiket", "unlocked": true, "free_claimed": false, "vip_claimed": false},
		{"tier": 2, "required_xp": 250, "free_label": "+220 Gold", "vip_label": "+8 Berlian", "unlocked": false, "free_claimed": false, "vip_claimed": false},
		{"tier": 3, "required_xp": 550, "free_label": "+1 Tiket", "vip_label": "+450 Gold", "unlocked": false, "free_claimed": false, "vip_claimed": false},
		{"tier": 4, "required_xp": 900, "free_label": "+320 Gold", "vip_label": "+12 Berlian", "unlocked": false, "free_claimed": false, "vip_claimed": false},
		{"tier": 5, "required_xp": 1300, "free_label": "+1 Tiket", "vip_label": "+2 Tiket", "unlocked": false, "free_claimed": false, "vip_claimed": false},
	])
	var sp_is_vip: bool = bool(sp.get("is_vip", false))
	var sp_hdr := Label.new()
	sp_hdr.add_theme_font_size_override("font_size", 15)
	sp_hdr.modulate = Color(1.0, 0.86, 0.36)
	sp_hdr.text = LocalizationManager.t("sp_title") if LocalizationManager != null else "🏅 GALATAMA PASS — MUSIM NUSANTARA 1 (10 TIER)"
	_quests_box.add_child(sp_hdr)

	var sp_grid := GridContainer.new()
	sp_grid.columns = 2
	sp_grid.add_theme_constant_override("h_separation", 8)
	sp_grid.add_theme_constant_override("v_separation", 8)
	_quests_box.add_child(sp_grid)

	var lbl_free := LocalizationManager.t("sp_free_track") if LocalizationManager != null else "Gratis"
	var lbl_vip := LocalizationManager.t("sp_vip_track") if LocalizationManager != null else "VIP"
	var lbl_claim := LocalizationManager.t("sp_claim") if LocalizationManager != null else "Klaim"
	var lbl_claimed := LocalizationManager.t("sp_claimed") if LocalizationManager != null else "✓"
	var lbl_locked := LocalizationManager.t("sp_locked") if LocalizationManager != null else "🔒"

	for raw_t in sp_tiers:
		if typeof(raw_t) != TYPE_DICTIONARY:
			continue
		var td: Dictionary = raw_t
		var t_num: int = int(td.get("tier", 1))
		var req_xp: int = int(td.get("required_xp", 0))
		var unlocked: bool = bool(td.get("unlocked", false))
		var f_cl: bool = bool(td.get("free_claimed", false))
		var v_cl: bool = bool(td.get("vip_claimed", false))
		var f_lbl := String(td.get("free_label", "+150 Gold"))
		var v_lbl := String(td.get("vip_label", "+1 Tiket"))
		if LocalizationManager != null and LocalizationManager.has_method("translate_checkin_label"):
			f_lbl = LocalizationManager.translate_checkin_label(f_lbl)
			v_lbl = LocalizationManager.translate_checkin_label(v_lbl)

		var tcard := PanelContainer.new()
		tcard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tcard.add_theme_stylebox_override("panel", Widgets.make_glass_pill(
			Color(0.09, 0.18, 0.22, 0.94) if unlocked else Color(0.06, 0.10, 0.14, 0.88),
			12,
			Color(0.98, 0.82, 0.26, 0.70) if unlocked else Color(0.55, 0.70, 0.82, 0.22),
			2 if unlocked else 1
		))
		sp_grid.add_child(tcard)
		var tv := VBoxContainer.new()
		tv.add_theme_constant_override("separation", 4)
		tcard.add_child(tv)

		var th := Label.new()
		th.add_theme_font_size_override("font_size", 12)
		th.modulate = Color(1.0, 0.90, 0.48) if unlocked else Color(0.70, 0.78, 0.86)
		th.text = LocalizationManager.t("sp_tier_fmt", [t_num, req_xp]) if LocalizationManager != null else ("Tier %d  •  %d XP" % [t_num, req_xp])
		tv.add_child(th)

		var f_row := HBoxContainer.new()
		f_row.add_theme_constant_override("separation", 6)
		tv.add_child(f_row)
		var fl := Label.new()
		fl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fl.add_theme_font_size_override("font_size", 11)
		fl.text = "%s: %s" % [lbl_free, f_lbl]
		f_row.add_child(fl)
		var fb := Button.new()
		fb.custom_minimum_size = Vector2(68, 26)
		fb.add_theme_font_size_override("font_size", 11)
		fb.disabled = (not unlocked) or f_cl
		fb.text = lbl_claimed if f_cl else (lbl_claim if unlocked else lbl_locked)
		if not fb.disabled:
			Style.primary(fb)
		fb.pressed.connect(func():
			AudioManager.play_ui_tap()
			InventoryController.claim_season_pass_tier(t_num, "free")
		)
		f_row.add_child(fb)

		var v_row := HBoxContainer.new()
		v_row.add_theme_constant_override("separation", 6)
		tv.add_child(v_row)
		var vl := Label.new()
		vl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vl.add_theme_font_size_override("font_size", 11)
		vl.modulate = Color(0.98, 0.84, 0.42)
		vl.text = "%s: %s" % [lbl_vip, v_lbl]
		v_row.add_child(vl)
		var vb := Button.new()
		vb.custom_minimum_size = Vector2(68, 26)
		vb.add_theme_font_size_override("font_size", 11)
		vb.disabled = (not unlocked) or (not sp_is_vip) or v_cl
		vb.text = lbl_claimed if v_cl else (lbl_claim if (unlocked and sp_is_vip) else lbl_locked)
		if not vb.disabled:
			Style.primary(vb)
		vb.pressed.connect(func():
			AudioManager.play_ui_tap()
			InventoryController.claim_season_pass_tier(t_num, "vip")
		)
		v_row.add_child(vb)

	# 4. Angler Achievements Section (wired directly to backend achievements table via GET /api/v1/players/{id}!)
	var ach_hdr := Label.new()
	ach_hdr.add_theme_font_size_override("font_size", 14)
	ach_hdr.modulate = Color(0.42, 0.96, 0.76)
	ach_hdr.text = LocalizationManager.t("ach_section_hdr") if LocalizationManager != null else "🏅 PENCAPAIAN PEMANCING (ACHIEVEMENTS)"
	_quests_box.add_child(ach_hdr)

	var ach_map: Dictionary = {}
	for a_raw in _cached_achievements:
		if typeof(a_raw) == TYPE_DICTIONARY:
			ach_map[String(a_raw.get("achievement_code", ""))] = a_raw
	var ach_specs := [
		["first_catch", "ach_first_catch", 1],
		["master_10_catches", "ach_master_10_catches", 10],
		["babon_hunter_5kg", "ach_babon_hunter_5kg", 1],
	]
	for sp_a in ach_specs:
		var code_a := String(sp_a[0])
		var lkey := String(sp_a[1])
		var def_tgt := int(sp_a[2])
		var rec: Dictionary = ach_map.get(code_a, {})
		var cur_v: int = int(rec.get("progress_value", 0))
		var tgt_v: int = maxi(1, int(rec.get("target_value", def_tgt)))
		var is_unl: bool = bool(rec.get("unlocked", cur_v >= tgt_v))
		var acard := PanelContainer.new()
		acard.add_theme_stylebox_override("panel", Widgets.make_glass_pill(
			Color(0.08, 0.22, 0.18, 0.92) if is_unl else Color(0.06, 0.10, 0.14, 0.88),
			12,
			Color(0.32, 0.96, 0.62, 0.75) if is_unl else Color(0.50, 0.68, 0.80, 0.25),
			1
		))
		_quests_box.add_child(acard)
		var arow := HBoxContainer.new()
		arow.add_theme_constant_override("separation", 10)
		acard.add_child(arow)
		var albl := Label.new()
		albl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		albl.add_theme_font_size_override("font_size", 12)
		albl.text = LocalizationManager.t(lkey) if LocalizationManager != null else code_a
		arow.add_child(albl)
		var ast := Label.new()
		ast.add_theme_font_size_override("font_size", 12)
		ast.modulate = Color(0.40, 1.0, 0.68) if is_unl else Color(0.86, 0.88, 0.92)
		ast.text = (LocalizationManager.t("ach_unlocked") if LocalizationManager != null else "✓ TERBUKA") if is_unl else ("%d / %d" % [mini(cur_v, tgt_v), tgt_v])
		arow.add_child(ast)


func _rebuild_guide_tab() -> void:
	preload("res://scripts/ui/GuideTabBuilder.gd").populate(_guide_box, func():
		hide()
		open_situation_quiz_requested.emit()
	)


func _build_character_custom_panel() -> void:
	var custom: Dictionary = HumanoidAnglerVisual.load_local_customization()

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.07, 0.13, 0.18, 0.95), 16, Color(0.98, 0.80, 0.28, 0.52), 2))
	_shop_box.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	card.add_child(v)

	var hdr := Label.new()
	hdr.add_theme_font_size_override("font_size", 16)
	hdr.modulate = Color(1.0, 0.88, 0.42)
	hdr.text = LocalizationManager.t("char_studio_hdr") if LocalizationManager != null else "👤 STUDIO KARAKTER PEMANCING — PRIA / WANITA, RAMBUT & WAJAH"
	v.add_child(hdr)

	var apply_fn := func(next_cfg: Dictionary):
		HumanoidAnglerVisual.save_local_customization(next_cfg)
		if RoomManager != null and RoomManager._local_player != null and RoomManager._local_player.has_method("apply_local_character_custom"):
			RoomManager._local_player.apply_local_character_custom(next_cfg)
		var synced_online := false
		if AuthenticationManager != null and not AuthenticationManager.access_token.is_empty():
			AuthenticationManager.update_character_appearance(next_cfg)
			synced_online = true
		if RoomManager != null and RoomManager.has_signal("room_status_message"):
			var msg_key := "char_synced_online" if synced_online else "char_saved"
			RoomManager.room_status_message.emit(LocalizationManager.t(msg_key) if LocalizationManager != null else "Tampilan karakter diperbarui!")
		_rebuild_shop_tab()

	# 1. Gender selector (Pria / Wanita)
	var g_lbl := Label.new()
	g_lbl.add_theme_font_size_override("font_size", 13)
	g_lbl.modulate = Color(0.86, 0.94, 0.96)
	g_lbl.text = LocalizationManager.t("char_gender") if LocalizationManager != null else "Model Karakter"
	v.add_child(g_lbl)
	var g_row := HBoxContainer.new()
	g_row.add_theme_constant_override("separation", 8)
	v.add_child(g_row)
	for gp in [["male", "♂ " + (LocalizationManager.t("char_male") if LocalizationManager != null else "Pria")], ["female", "♀ " + (LocalizationManager.t("char_female") if LocalizationManager != null else "Wanita")]]:
		var gid: String = gp[0]
		var gb := Button.new()
		gb.text = gp[1]
		gb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gb.custom_minimum_size = Vector2(0, 38)
		if String(custom["gender"]) == gid:
			Style.primary(gb)
		gb.pressed.connect(func():
			AudioManager.play_ui_tap()
			var nxt := custom.duplicate(true)
			nxt["gender"] = gid
			if gid == "female" and String(nxt["hairstyle"]) == "short":
				nxt["hairstyle"] = "ponytail"
				nxt["wear_cap"] = false
			elif gid == "male" and String(nxt["hairstyle"]) in ["ponytail", "bob"]:
				nxt["hairstyle"] = "short"
			apply_fn.call(nxt)
		)
		g_row.add_child(gb)

	# 2. Hairstyle selector (4 sculpted 3D meshes!)
	var h_lbl := Label.new()
	h_lbl.add_theme_font_size_override("font_size", 13)
	h_lbl.modulate = Color(0.86, 0.94, 0.96)
	h_lbl.text = LocalizationManager.t("char_hairstyle") if LocalizationManager != null else "Gaya Rambut 3D"
	v.add_child(h_lbl)
	var h_row := HBoxContainer.new()
	h_row.add_theme_constant_override("separation", 8)
	v.add_child(h_row)
	for hp in [["short", "char_hair_short", "Cepak Rapi"], ["side_part", "char_hair_side_part", "Belah Samping"], ["ponytail", "char_hair_ponytail", "Kuncir Kuda"], ["bob", "char_hair_bob", "Bob Sebahu"]]:
		var hid: String = hp[0]
		var hb := Button.new()
		hb.text = LocalizationManager.t(hp[1]) if LocalizationManager != null else hp[2]
		hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.custom_minimum_size = Vector2(0, 36)
		if String(custom["hairstyle"]) == hid:
			Style.primary(hb)
		hb.pressed.connect(func():
			AudioManager.play_ui_tap()
			var nxt := custom.duplicate(true)
			nxt["hairstyle"] = hid
			if hid in ["ponytail", "bob"]:
				nxt["wear_cap"] = false
			apply_fn.call(nxt)
		)
		h_row.add_child(hb)

	# 3. Hair Color selector
	var hc_lbl := Label.new()
	hc_lbl.add_theme_font_size_override("font_size", 13)
	hc_lbl.modulate = Color(0.86, 0.94, 0.96)
	hc_lbl.text = LocalizationManager.t("char_hair_color") if LocalizationManager != null else "Warna Rambut"
	v.add_child(hc_lbl)
	var hc_row := HBoxContainer.new()
	hc_row.add_theme_constant_override("separation", 8)
	v.add_child(hc_row)
	for hcp in [["jet_black", "char_col_black", "Hitam"], ["dark_brown", "char_col_brown", "Coklat"], ["chestnut", "char_col_chestnut", "Chestnut"], ["burgundy", "char_col_burgundy", "Burgundy"], ["ash_silver", "char_col_silver", "Perak"]]:
		var cid: String = hcp[0]
		var cb := Button.new()
		cb.text = LocalizationManager.t(hcp[1]) if LocalizationManager != null else hcp[2]
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.custom_minimum_size = Vector2(0, 34)
		if String(custom["hair_color"]) == cid:
			Style.primary(cb)
		cb.pressed.connect(func():
			AudioManager.play_ui_tap()
			var nxt := custom.duplicate(true)
			nxt["hair_color"] = cid
			apply_fn.call(nxt)
		)
		hc_row.add_child(cb)

	# 4. Skin Tone selector
	var sk_lbl := Label.new()
	sk_lbl.add_theme_font_size_override("font_size", 13)
	sk_lbl.modulate = Color(0.86, 0.94, 0.96)
	sk_lbl.text = LocalizationManager.t("char_skin_tone") if LocalizationManager != null else "Warna Kulit"
	v.add_child(sk_lbl)
	var sk_row := HBoxContainer.new()
	sk_row.add_theme_constant_override("separation", 8)
	v.add_child(sk_row)
	for skp in [["sawo_matang", "char_skin_tan", "Sawo Matang"], ["cerah", "char_skin_fair", "Cerah"], ["kuning_langsat", "char_skin_olive", "Kuning Langsat"], ["eksotis", "char_skin_deep", "Eksotis"]]:
		var sid: String = skp[0]
		var sb := Button.new()
		sb.text = LocalizationManager.t(skp[1]) if LocalizationManager != null else skp[2]
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.custom_minimum_size = Vector2(0, 34)
		if String(custom["skin_tone"]) == sid:
			Style.primary(sb)
		sb.pressed.connect(func():
			AudioManager.play_ui_tap()
			var nxt := custom.duplicate(true)
			nxt["skin_tone"] = sid
			apply_fn.call(nxt)
		)
		sk_row.add_child(sb)

	# 5. Galatama Cap toggle
	var cap_row := HBoxContainer.new()
	cap_row.add_theme_constant_override("separation", 10)
	v.add_child(cap_row)
	var cap_cb := CheckButton.new()
	cap_cb.text = LocalizationManager.t("char_wear_cap") if LocalizationManager != null else "Pakai Topi Galatama"
	cap_cb.button_pressed = bool(custom.get("wear_cap", true))
	cap_cb.toggled.connect(func(on: bool):
		AudioManager.play_ui_tap()
		var nxt := custom.duplicate(true)
		nxt["wear_cap"] = on
		apply_fn.call(nxt)
	)
	cap_row.add_child(cap_cb)


func _build_trophy_album_view() -> void:
	if _lb_box == null:
		return
	for c in _lb_box.get_children():
		c.queue_free()
	_tourney_lbl.text = LocalizationManager.t("album_title") if LocalizationManager != null else "📸 ALBUM FOTO TROFI TANGKAPAN"
	var items: Variant = Album.read_entries()
	if items == null or items.is_empty():
		var empty := Label.new()
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.text = LocalizationManager.t("album_unavailable" if items == null else "album_empty")
		_lb_box.add_child(empty)
		return
	for entry in items:
		_add_trophy(entry)


func _add_trophy(entry: Dictionary) -> void:
	var path := Album.path_for(entry)
	var texture := Album.load_texture(path, true)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color("#11202b"), 14, Color("#997942"), 1))
	_lb_box.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	var preview := TextureButton.new()
	preview.custom_minimum_size = Vector2(144, 81)
	preview.ignore_texture_size = true
	preview.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	preview.texture_normal = texture
	preview.disabled = texture == null
	preview.tooltip_text = LocalizationManager.t("album_view")
	preview.pressed.connect(_preview_photo.bind(path))
	row.add_child(preview)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(info)
	var weight := LocalizationManager.format_weight_kg(float(entry.get("weight_kg", 0.0)))
	var caption := Album.species(entry) + "   ·   " + weight
	if float(entry.get("length_cm", 0)) > 0:
		caption += "   ·   " + Album.length_text(entry.length_cm)
	var date := str(entry.get("saved_at", "")).replace("T", " ").left(16)
	for line in [caption, Album.location(entry), Album.verdict(entry) + "   ·   " + date]:
		var label := Label.new()
		label.text = line
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", 15 if line == caption else 13)
		label.modulate = Style.GOLD if line == caption else Color("#c2dfe8")
		info.add_child(label)
	if texture == null:
		var missing := Label.new()
		missing.text = LocalizationManager.t("album_unavailable")
		row.add_child(missing)
		return
	var view := Button.new()
	view.text = LocalizationManager.t("album_view")
	view.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	view.pressed.connect(_preview_photo.bind(path))
	row.add_child(view)
	var share := Button.new()
	share.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	share.text = LocalizationManager.t("album_share_btn" if OS.get_name() == "Android" else "album_copy_path")
	Style.primary(share)
	share.add_theme_font_size_override("font_size", 15)
	share.pressed.connect(_share_photo.bind(path, caption))
	row.add_child(share)


func _preview_photo(path: String) -> void:
	var texture := Album.load_texture(path)
	if texture == null:
		_set_feedback(LocalizationManager.t("album_unavailable"))
		return
	close_photo_preview()
	_photo_preview = Button.new()
	_photo_preview.z_index = 130
	var background := StyleBoxFlat.new()
	background.bg_color = Color("#06141a")
	for state in ["normal", "pressed", "hover", "focus"]:
		_photo_preview.add_theme_stylebox_override(state, background)
	get_parent().add_child(_photo_preview)
	_photo_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_photo_preview.pressed.connect(close_photo_preview)
	var photo := Style.backdrop(_photo_preview, texture)
	photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var close := Button.new()
	close.text = "✕"
	close.custom_minimum_size = Vector2(44, 44)
	close.pressed.connect(close_photo_preview)
	_photo_preview.add_child(close)
	close.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE)


func close_photo_preview() -> bool:
	if not is_instance_valid(_photo_preview):
		return false
	_photo_preview.queue_free()
	_photo_preview = null
	return true


func _share_photo(path: String, caption: String) -> void:
	AudioManager.play_ui_tap()
	if not FileAccess.file_exists(path):
		_set_feedback(LocalizationManager.t("album_unavailable"))
	elif OS.get_name() == "Android":
		if Engine.has_singleton("Galatama"):
			Engine.get_singleton("Galatama").call("share_trophy", path.get_file(), caption + " · Galatama Indonesia Online")
		else:
			_set_feedback(LocalizationManager.t("album_share_failed"))
	elif DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(path)
		_set_feedback(LocalizationManager.t("album_path_copied"))
	else:
		_set_feedback(LocalizationManager.t("album_share_failed"))
