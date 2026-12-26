extends PanelContainer
## Tabbed Drawer Modal for:
## 1) Realtime Leaderboard & Tournament Timer
## 2) Room/Whisper Chat & Moderation Report/Block
## 3) Equipment/Cosmetic Shop & Galatama Oplosan Bait Crafting
## 4) Friends, Live Room Invitations, Clan & Google Account Linking

var chat_ctrl: Node = null
var lb_ctrl: Node = null
var tourney_ctrl: Node = null

var _tabs: TabContainer
var _lb_box: VBoxContainer
var _tourney_lbl: Label
var _chat_log: VBoxContainer
var _chat_input: LineEdit
var _shop_box: VBoxContainer
var _social_box: VBoxContainer
var _feedback_lbl: Label


func setup(p_chat: Node, p_lb: Node, p_tourney: Node, card_style: StyleBoxFlat) -> void:
	chat_ctrl = p_chat
	lb_ctrl = p_lb
	tourney_ctrl = p_tourney
	add_theme_stylebox_override("panel", card_style)
	_build_tabs()

	if lb_ctrl != null:
		lb_ctrl.leaderboard_updated.connect(_on_leaderboard_updated)
	if tourney_ctrl != null:
		tourney_ctrl.tournament_state_changed.connect(_on_tourney_state)
	if chat_ctrl != null:
		chat_ctrl.chat_message_received.connect(_on_chat_received)
		chat_ctrl.friends_updated.connect(func(_f): _rebuild_social_tab())
		chat_ctrl.clans_updated.connect(func(_c): _rebuild_social_tab())
		chat_ctrl.social_feedback.connect(func(msg): _feedback_lbl.text = msg)

	InventoryController.shop_catalog_loaded.connect(func(_c): _rebuild_shop_tab())
	InventoryController.inventory_loaded.connect(func(_i, _p): _rebuild_shop_tab())
	InventoryController.action_feedback.connect(func(msg): _feedback_lbl.text = msg)
	AuthenticationManager.account_linked.connect(func(_p): _feedback_lbl.text = "Akun Guest berhasil ditautkan ke Google!")


func open_tab(tab_idx: int) -> void:
	visible = true
	_tabs.current_tab = clampi(tab_idx, 0, _tabs.get_tab_count() - 1)
	if tab_idx == 2:
		InventoryController.fetch_shop_catalog()
		InventoryController.fetch_inventory()
	elif tab_idx == 3 and chat_ctrl != null:
		chat_ctrl.fetch_friends()
		chat_ctrl.fetch_clans()


func _build_tabs() -> void:
	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 6)
	add_child(root_v)

	var header := HBoxContainer.new()
	root_v.add_child(header)

	_feedback_lbl = Label.new()
	_feedback_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feedback_lbl.text = "Menu Galatama Online"
	header.add_child(_feedback_lbl)

	var close_btn := Button.new()
	close_btn.text = "Tutup [X]"
	close_btn.pressed.connect(func(): visible = false)
	header.add_child(close_btn)

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_v.add_child(_tabs)

	# TAB 0: Leaderboard
	var lb_tab := VBoxContainer.new()
	lb_tab.name = "Leaderboard"
	_tabs.add_child(lb_tab)
	_tourney_lbl = Label.new()
	_tourney_lbl.text = "Klasemen Realtime Ruangan (Server-Authoritative)"
	lb_tab.add_child(_tourney_lbl)
	var lb_scroll := ScrollContainer.new()
	lb_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lb_tab.add_child(lb_scroll)
	_lb_box = VBoxContainer.new()
	_lb_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lb_scroll.add_child(_lb_box)

	# TAB 1: Chat
	var chat_tab := VBoxContainer.new()
	chat_tab.name = "Chat Kolam"
	_tabs.add_child(chat_tab)
	var chat_scroll := ScrollContainer.new()
	chat_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chat_tab.add_child(chat_scroll)
	_chat_log = VBoxContainer.new()
	_chat_log.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat_scroll.add_child(_chat_log)

	var chat_row := HBoxContainer.new()
	chat_tab.add_child(chat_row)
	_chat_input = LineEdit.new()
	_chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_input.max_length = 160
	_chat_input.placeholder_text = "Tulis pesan ke pemancing sekamar..."
	_chat_input.text_submitted.connect(func(_t): _send_chat())
	chat_row.add_child(_chat_input)
	var send_btn := Button.new()
	send_btn.text = "Kirim"
	send_btn.pressed.connect(_send_chat)
	chat_row.add_child(send_btn)

	# TAB 2: Shop, Gear & Bait Oplosan
	var shop_scroll := ScrollContainer.new()
	shop_scroll.name = "Toko & Umpan Oplosan"
	_tabs.add_child(shop_scroll)
	_shop_box = VBoxContainer.new()
	_shop_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shop_box.add_theme_constant_override("separation", 6)
	shop_scroll.add_child(_shop_box)

	# TAB 3: Friends, Clan & Account
	var soc_scroll := ScrollContainer.new()
	soc_scroll.name = "Teman, Klan & Akun"
	_tabs.add_child(soc_scroll)
	_social_box = VBoxContainer.new()
	_social_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_social_box.add_theme_constant_override("separation", 6)
	soc_scroll.add_child(_social_box)


func _send_chat() -> void:
	if chat_ctrl == null or _chat_input.text.strip_edges().is_empty():
		return
	chat_ctrl.send_room_chat(_chat_input.text)
	_chat_input.text = ""


func _on_leaderboard_updated(mode: String, entries: Array) -> void:
	for c in _lb_box.get_children():
		c.queue_free()
	_tourney_lbl.text = "Mode Klasemen: %s | Total Peserta Tercatat: %d" % [mode.to_upper(), entries.size()]
	for item in entries:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = item
		var lbl := Label.new()
		lbl.text = "#%d  %s — Ikan Terberat: %.3f kg | Total: %.3f kg (%d ekor) | %d pts" % [
			int(e.get("rank", 0)),
			String(e.get("display_name", "")),
			float(e.get("best_fish_kg", 0.0)),
			float(e.get("total_weight_kg", 0.0)),
			int(e.get("total_catch_count", 0)),
			int(e.get("tournament_points", 0)),
		]
		_lb_box.add_child(lbl)


func _on_tourney_state(st: String, rem_sec: int) -> void:
	_tourney_lbl.text = "TURNAMEN [%s] — Sisa Waktu: %02d:%02d" % [st, rem_sec / 60, rem_sec % 60]


func _on_chat_received(sender_id: String, disp_name: String, clan_tag: String, channel: String, text: String) -> void:
	var row := HBoxContainer.new()
	var prefix := ("[%s] " % clan_tag) if not clan_tag.is_empty() else ""
	var ch_tag := "[WHISPER] " if channel == "whisper" else ""
	var lbl := Label.new()
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.text = "%s%s%s: %s" % [ch_tag, prefix, disp_name, text]
	row.add_child(lbl)

	if sender_id != AuthenticationManager.player_id and chat_ctrl != null:
		var rep_btn := Button.new()
		rep_btn.text = "Report"
		rep_btn.pressed.connect(func(): chat_ctrl.report_chat_message(sender_id, text, "chat_abuse"))
		row.add_child(rep_btn)

		var blk_btn := Button.new()
		blk_btn.text = "Block"
		blk_btn.pressed.connect(func(): chat_ctrl.block_player(sender_id))
		row.add_child(blk_btn)

	_chat_log.add_child(row)
	while _chat_log.get_child_count() > 40:
		_chat_log.get_child(0).queue_free()


func _rebuild_shop_tab() -> void:
	for c in _shop_box.get_children():
		c.queue_free()

	var top_actions := HBoxContainer.new()
	_shop_box.add_child(top_actions)

	var buy_tix_btn := Button.new()
	buy_tix_btn.text = "Beli 1 Tiket (150 Gold)"
	buy_tix_btn.pressed.connect(func(): InventoryController.buy_tickets(1, "gold"))
	top_actions.add_child(buy_tix_btn)

	var vip_btn := Button.new()
	vip_btn.text = "Aktifkan VIP 7 Hari (50 Berlian)"
	vip_btn.pressed.connect(func(): InventoryController.buy_vip(7))
	top_actions.add_child(vip_btn)

	var craft_btn := Button.new()
	craft_btn.text = "Racik Oplosan Babon (2 Pelet + 1 Pandan)"
	craft_btn.pressed.connect(func():
		InventoryController.craft_oplosan("Oplosan Pandan Subang", {"ing_pelet_halus": 2, "ing_essen_pandan": 1}, "ikan_mas_babon")
	)
	top_actions.add_child(craft_btn)

	var owned_set: Dictionary = {}
	for o in InventoryController.owned_equipment:
		if typeof(o) == TYPE_DICTIONARY:
			owned_set[String(o.get("equipment_id", ""))] = true

	var eq_header := Label.new()
	eq_header.text = "--- ALAT PANCING & KOSMETIK ---"
	_shop_box.add_child(eq_header)

	var eq_list: Array = InventoryController.shop_catalog.get("equipment", [])
	for item in eq_list:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var eq: Dictionary = item
		var eq_id := String(eq.get("id", ""))
		var row := HBoxContainer.new()
		var desc := Label.new()
		desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		desc.text = "[%s] %s (Lv.%d | Max %.1fkg | %d Gold)" % [
			String(eq.get("category", "")).to_upper(),
			String(eq.get("name", "")),
			int(eq.get("min_level", 1)),
			float(eq.get("max_tension_kg", 0.0)),
			int(eq.get("gold_price", 0)),
		]
		row.add_child(desc)

		var btn := Button.new()
		if owned_set.has(eq_id):
			btn.text = "Pasang (Equip)"
			btn.pressed.connect(func(): InventoryController.equip_gear(eq_id))
		else:
			btn.text = "Beli (%d Gold)" % int(eq.get("gold_price", 0))
			btn.pressed.connect(func(): InventoryController.buy_equipment(eq_id, "gold"))
		row.add_child(btn)
		_shop_box.add_child(row)

	var ing_header := Label.new()
	ing_header.text = "--- BAHAN UMPAN & STOK OPLOSAN ---"
	_shop_box.add_child(ing_header)

	for item in InventoryController.shop_catalog.get("bait_ingredients", []):
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var ing: Dictionary = item
		var ing_id := String(ing.get("id", ""))
		var row := HBoxContainer.new()
		var desc := Label.new()
		desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		desc.text = "%s (%d Gold / pcs)" % [String(ing.get("name", "")), int(ing.get("gold_price", 0))]
		row.add_child(desc)
		var bbtn := Button.new()
		bbtn.text = "Beli 3x"
		bbtn.pressed.connect(func(): InventoryController.buy_ingredient(ing_id, 3))
		row.add_child(bbtn)
		_shop_box.add_child(row)

	for st_item in InventoryController.inventory_items:
		if typeof(st_item) != TYPE_DICTIONARY:
			continue
		var st: Dictionary = st_item
		if String(st.get("item_type", "")) == "prepared_bait":
			var bid := String(st.get("item_id", ""))
			var row := HBoxContainer.new()
			var lbl := Label.new()
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.text = "Umpan Siap Pakai: %s (Stok: %d)" % [bid, int(st.get("quantity", 0))]
			row.add_child(lbl)
			var ebtn := Button.new()
			ebtn.text = "Pakai Umpan"
			ebtn.pressed.connect(func(): InventoryController.equip_bait(bid))
			row.add_child(ebtn)
			_shop_box.add_child(row)


func _rebuild_social_tab() -> void:
	for c in _social_box.get_children():
		c.queue_free()

	var my_id_row := HBoxContainer.new()
	_social_box.add_child(my_id_row)
	var id_lbl := Label.new()
	id_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	id_lbl.text = "Player ID Anda: %s" % AuthenticationManager.player_id
	my_id_row.add_child(id_lbl)
	var copy_btn := Button.new()
	copy_btn.text = "Salin ID"
	copy_btn.pressed.connect(func(): DisplayServer.clipboard_set(AuthenticationManager.player_id))
	my_id_row.add_child(copy_btn)

	# Add Friend Row
	var add_f_row := HBoxContainer.new()
	_social_box.add_child(add_f_row)
	var f_in := LineEdit.new()
	f_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f_in.placeholder_text = "Masukkan Player ID Teman..."
	add_f_row.add_child(f_in)
	var f_btn := Button.new()
	f_btn.text = "Tambah Teman"
	f_btn.pressed.connect(func(): if chat_ctrl != null: chat_ctrl.send_friend_request(f_in.text))
	add_f_row.add_child(f_btn)

	if chat_ctrl != null:
		for f_item in chat_ctrl.friends_list:
			if typeof(f_item) != TYPE_DICTIONARY:
				continue
			var f: Dictionary = f_item
			var fid := String(f.get("friend_user_id", ""))
			var st := String(f.get("status", ""))
			var row := HBoxContainer.new()
			var lbl := Label.new()
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.text = "%s [%s] %s" % [
				String(f.get("display_name", "")),
				st.to_upper(),
				"(ONLINE)" if bool(f.get("online", false)) else ""
			]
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
			_social_box.add_child(row)

	# Create Clan Row
	var clan_hdr := Label.new()
	clan_hdr.text = "--- KOMUNITAS / KLAN GALATAMA ---"
	_social_box.add_child(clan_hdr)

	var c_row := HBoxContainer.new()
	_social_box.add_child(c_row)
	var tag_in := LineEdit.new()
	tag_in.placeholder_text = "TAG (mis: SBG)"
	tag_in.max_length = 6
	c_row.add_child(tag_in)
	var cname_in := LineEdit.new()
	cname_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cname_in.placeholder_text = "Nama Klan Komunitas"
	c_row.add_child(cname_in)
	var c_create := Button.new()
	c_create.text = "Buat Klan"
	c_create.pressed.connect(func(): if chat_ctrl != null: chat_ctrl.create_clan(tag_in.text, cname_in.text))
	c_row.add_child(c_create)

	if chat_ctrl != null:
		for cl_item in chat_ctrl.clans_list:
			if typeof(cl_item) != TYPE_DICTIONARY:
				continue
			var cl: Dictionary = cl_item
			var cid := String(cl.get("id", ""))
			var row := HBoxContainer.new()
			var lbl := Label.new()
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.text = "[%s] %s — Anggota: %d/50" % [
				String(cl.get("tag", "")),
				String(cl.get("name", "")),
				int(cl.get("member_count", 1)),
			]
			row.add_child(lbl)
			var j_btn := Button.new()
			j_btn.text = "Gabung"
			j_btn.pressed.connect(func(): chat_ctrl.join_clan(cid))
			row.add_child(j_btn)
			_social_box.add_child(row)

	# Google Account Linking Row
	var link_hdr := Label.new()
	link_hdr.text = "--- KEAMANAN AKUN (LINK GOOGLE SIGN-IN) ---"
	_social_box.add_child(link_hdr)
	var g_row := HBoxContainer.new()
	_social_box.add_child(g_row)
	var g_tok := LineEdit.new()
	g_tok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g_tok.placeholder_text = "Tempel Google ID Token untuk menautkan akun Guest..."
	g_row.add_child(g_tok)
	var g_btn := Button.new()
	g_btn.text = "Tautkan Google"
	g_btn.pressed.connect(func():
		if not g_tok.text.strip_edges().is_empty():
			AuthenticationManager.link_guest_to_google(g_tok.text.strip_edges())
	)
	g_row.add_child(g_btn)
