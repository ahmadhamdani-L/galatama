extends CanvasLayer

const Art = preload("res://scripts/ui/GalatamaStyle.gd")
var _results: Control

## Premium Modern Mobile HUD & Lobby Coordinator matching the Galatama Indonesia Online reference target:
## - Top-Left Profile Pill (Avatar Portrait, Name, Level, Blue XP Bar) + Gold / Diamond / Ticket Currency Pills
## - Top-Right Round Timer Pill ("Ronde 1/1 | 01:45:32 | Total Peserta: X") + Green Wi-Fi Ping + Gear Settings Button
## - Left Floating Live Leaderboard Card ("Klasemen sementara" Top 5 kg standings)
## - Bottom-Left Translucent Circular Virtual Joystick + Location/Lapak Pill ("Kolam Utama / Lapak 23")
## - Right-Edge Circular Chat & Emote Buttons
## - Dedicated Scene A (RacikUmpanOverlay), Pre-Join Pond Rules Inspector, and Social/Shop/Rules Drawer.

const Widgets := preload("res://scripts/ui/PremiumWidgets.gd")
const FishingHUDPanelScript := preload("res://scripts/ui/FishingHUDPanel.gd")
const RacikUmpanOverlayScript := preload("res://scripts/ui/RacikUmpanOverlay.gd")
const SocialShopModalScript := preload("res://scripts/ui/SocialShopModal.gd")

var _auth_panel: PanelContainer
var _lobby_panel: Control
var _ingame_hud_root: Control
var _racik_overlay: Control
var _fishing_panel: Control
var _drawer_modal: PanelContainer
var _rules_modal: PanelContainer
var _rules_modal_lbl: Label

var _trophy_banner: PanelContainer
var _trophy_lbl: Label
var _trophy_timer: float = 0.0
var _invite_banner: PanelContainer
var _invite_lbl: Label
var _pending_invite: Dictionary = {}

# Top-Left Profile & Currencies
var _prof_name_lbl: Label
var _prof_lvl_lbl: Label
var _xp_bar: ProgressBar
var _xp_lbl: Label
var _gold_lbl: Label
var _diamond_lbl: Label
var _ticket_lbl: Label

# Top-Right Round Timer & Ping
var _round_title_lbl: Label
var _round_clock_lbl: Label
var _round_players_lbl: Label
var _ping_lbl: Label
var _session_clock_sec: float = 6332.0 # 01:45:32 authentic Galatama round clock when in open session

# Left Floating Live Leaderboard
var _live_lb_card: PanelContainer
var _live_lb_rows: VBoxContainer

# Bottom-Left Virtual Joystick & Location Pill
var _joystick: Control
var _loc_pond_lbl: Label
var _sit_tap: Button
var _loc_lapak_lbl: Label

# Emote quick popup
var _emote_popup: PanelContainer

# Auth & Lobby inputs
var _server_input: LineEdit
var _name_input: LineEdit
var _google_token_input: LineEdit
var _auth_status_lbl: Label
var _venue_index := 0
var _room_type_select: OptionButton
var _invite_code_input: LineEdit
var _password_input: LineEdit
var _room_list_box: VBoxContainer
var _lobby_rules_lbl: Label
var _lobby_info_lbl: Label

# CLI Automated Multi-Client Playtest Flags
var _auto_online: bool = false
var _auto_fish: bool = false
var _auto_cast_power: float = 0.78
var _auto_pond: String = "pond_jakarta_lele"
var _auto_name: String = ""
var _auto_sit_station: int = 0
var _auto_scene_preview: String = "" # "" | "bait" | "hook" | "cast_arc"
var _auto_screenshot_path: String = ""
var _auto_quit_after_sec: float = 0.0
var _auto_walk_dir: float = 0.0
var _auto_elapsed: float = 0.0
var _auto_did_room_actions: bool = false
var _auto_did_scene_trigger: bool = false
var _auto_saved_shot: bool = false

var _fishing_ctrl_ref: Node = null
var _lb_ctrl_ref: Node = null
var _tourney_ctrl_ref: Node = null

const PONDS := [
	["pond_jakarta_lele", "Kolam Utama Galatama Lele Jakarta"],
	["pond_subang", "Kolam Galatama Subang Jaya"],
	["pond_bogor_vip", "Telaga Babon Bogor VIP"],
	["pond_cikole", "Pemancingan Cikole Asri"],
	["pond_bekasi", "Arena Master Monster Bekasi"],
]

const ROOM_TYPES := [
	["public", "Kolam umum · 50 pemain"],
	["tournament", "Turnamen resmi"],
	["casual", "Santai · Gratis"],
	["private", "Kolam privat · Undangan"],
]


func _ready() -> void:
	_build_ui()
	call_deferred("_wire_scene_controllers")
	_connect_signals()
	_parse_demo_cli_args()


func _wire_scene_controllers() -> void:
	var root := get_parent()
	if root == null:
		return
	_fishing_ctrl_ref = root.get_node_or_null("GameplayControllers/FishingController")
	var fight_ctrl := root.get_node_or_null("GameplayControllers/FightController")
	_tourney_ctrl_ref = root.get_node_or_null("GameplayControllers/TournamentController")
	_lb_ctrl_ref = root.get_node_or_null("GameplayControllers/LeaderboardController")
	var chat_ctrl := root.get_node_or_null("GameplayControllers/ChatController")

	var style := Widgets.make_glass_pill(Color(0.06, 0.10, 0.14, 0.94), 16, Color(0.75, 0.85, 0.95, 0.25), 1)
	_fishing_panel.setup(_fishing_ctrl_ref, fight_ctrl)
	_fishing_panel.auto_fish_demo = _auto_fish
	_fishing_panel.demo_cast_power = _auto_cast_power
	_fishing_panel.open_racik_umpan_requested.connect(_open_racik_umpan_scene)
	_fishing_panel.open_gear_rules_requested.connect(func(): _drawer_modal.open_tab(2))

	_racik_overlay.closed_bait_mode.connect(func():
		_ingame_hud_root.visible = true
		_fishing_panel.visible = (RoomManager.local_station_id > 0)
	)

	_drawer_modal.setup(chat_ctrl, _lb_ctrl_ref, _tourney_ctrl_ref, style)

	if _fishing_ctrl_ref != null:
		_fishing_ctrl_ref.catch_announced.connect(_on_catch_announced)
		_fishing_ctrl_ref.landing_completed.connect(func(_p): _refresh_telemetry_bar())
	if _lb_ctrl_ref != null:
		_lb_ctrl_ref.leaderboard_updated.connect(_on_live_leaderboard_updated)
	if _tourney_ctrl_ref != null:
		_tourney_ctrl_ref.tournament_state_changed.connect(_on_tourney_timer_updated)
	if chat_ctrl != null:
		chat_ctrl.room_invitation_received.connect(_on_room_invitation)


func _open_racik_umpan_scene() -> void:
	if RoomManager.local_station_id <= 0:
		_show_trophy_toast("Duduk di salah satu Lapak terlebih dahulu sebelum meracik umpan!")
		return
	_ingame_hud_root.visible = false
	_fishing_panel.visible = false
	_trophy_banner.hide()
	_racik_overlay.open_racik_mode(_fishing_ctrl_ref)


func _parse_demo_cli_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--autostart-online":
			_auto_online = true
		elif arg == "--auto-fish":
			_auto_fish = true
		elif arg.begins_with("--pond="):
			_auto_pond = arg.trim_prefix("--pond=").strip_edges()
			RoomManager.current_pond_id = _auto_pond
		elif arg.begins_with("--cast-power="):
			_auto_cast_power = clampf(float(arg.trim_prefix("--cast-power=")), 0.18, 0.98)
		elif arg.begins_with("--scene-preview="):
			_auto_scene_preview = arg.trim_prefix("--scene-preview=").strip_edges()
		elif arg.begins_with("--gfx="):
			GraphicsSettingsManager.apply_preset(int(arg.trim_prefix("--gfx=")))
		elif arg.begins_with("--name="):
			_auto_name = arg.trim_prefix("--name=").strip_edges()
		elif arg.begins_with("--sit="):
			_auto_sit_station = int(arg.trim_prefix("--sit="))
		elif arg.begins_with("--walk-x="):
			_auto_walk_dir = float(arg.trim_prefix("--walk-x="))
		elif arg.begins_with("--screenshot="):
			_auto_screenshot_path = arg.trim_prefix("--screenshot=").strip_edges()
		elif arg.begins_with("--quit-after="):
			_auto_quit_after_sec = float(arg.trim_prefix("--quit-after="))

	if _server_input != null:
		_server_input.text = NetworkManager.http_base_url
	if not _auto_name.is_empty():
		_name_input.text = _auto_name
	if _auto_online:
		call_deferred("_on_guest_login_pressed")


func _process(delta: float) -> void:
	if _trophy_timer > 0.0:
		_trophy_timer -= delta
		if _trophy_timer <= 0.0 and _trophy_banner != null:
			_trophy_banner.visible = false

	if _ingame_hud_root.visible and (_tourney_ctrl_ref == null or _tourney_ctrl_ref.remaining_seconds <= 0):
		_session_clock_sec = maxf(0.0, _session_clock_sec - delta)
		_round_clock_lbl.text = _format_hms(int(_session_clock_sec))

	if not _auto_online:
		return
	_auto_elapsed += delta
	if RoomManager.current_mode == RoomManager.GameMode.ONLINE_MULTIPLAYER and RoomManager._local_player != null:
		if not _auto_did_room_actions and _auto_elapsed > 1.0:
			_auto_did_room_actions = true
			if _auto_sit_station > 0:
				RoomManager.request_sit_station(_auto_sit_station)
			else:
				RoomManager._local_player.toggle_equip_rod()
				RoomManager._local_player.trigger_emote("cheer")

		if _auto_did_room_actions and not _auto_did_scene_trigger and _auto_elapsed > 2.2 and RoomManager.local_station_id > 0:
			_auto_did_scene_trigger = true
			match _auto_scene_preview:
				"bait":
					_open_racik_umpan_scene()
				"hook":
					_open_racik_umpan_scene()
					get_tree().create_timer(0.35).timeout.connect(func(): _racik_overlay.trigger_hook_closeup_preview())
				"cast_arc":
					if _fishing_ctrl_ref != null:
						_fishing_ctrl_ref.request_attach_bait("bait_pelet_standar", "medium")
					_fishing_panel.set_cast_gauge_preview_mode(true, _auto_cast_power)

		if _auto_sit_station == 0 and absf(_auto_walk_dir) > 0.01:
			var lp := RoomManager._local_player
			if _auto_walk_dir < 0.0 and lp.global_position.x <= -27.5:
				if lp.global_position.z < -13.6:
					lp.mobile_input_vector = Vector2(0.18, 1.0)
				else:
					lp.mobile_input_vector = Vector2.ZERO
			else:
				lp.mobile_input_vector = Vector2(_auto_walk_dir, 0.0)

	if not _auto_screenshot_path.is_empty() and not _auto_saved_shot and _auto_elapsed >= maxf(2.5, _auto_quit_after_sec - 0.5):
		_auto_saved_shot = true
		var img := get_viewport().get_texture().get_image()
		if img != null:
			img.save_png(_auto_screenshot_path)
			print("PLAYTEST_SCREENSHOT_SAVED=", _auto_screenshot_path)

	if _auto_quit_after_sec > 0.0 and _auto_elapsed >= _auto_quit_after_sec:
		get_tree().quit(0)


static func _format_hms(total_sec: int) -> String:
	var h: int = total_sec / 3600
	var m: int = (total_sec % 3600) / 60
	var s: int = total_sec % 60
	return "%02d:%02d:%02d" % [h, m, s]


func _connect_signals() -> void:
	AuthenticationManager.auth_succeeded.connect(_on_auth_succeeded)
	AuthenticationManager.auth_failed.connect(_on_auth_failed)
	NetworkManager.socket_authenticated.connect(_on_ws_authenticated)
	NetworkManager.protocol_error.connect(_on_protocol_error)
	NetworkManager.latency_updated.connect(_on_latency_updated)
	RoomManager.room_list_updated.connect(_on_room_list_updated)
	RoomManager.pond_rules_updated.connect(_on_pond_rules_updated)
	RoomManager.room_created.connect(_on_room_created)
	RoomManager.room_joined.connect(_on_room_joined)
	RoomManager.room_left.connect(_on_room_left)
	RoomManager.room_snapshot_applied.connect(_on_room_snapshot)
	RoomManager.station_occupancy_changed.connect(_on_stations_changed)
	RoomManager.room_status_message.connect(_set_status_banner)
	EconomyController.balances_updated.connect(_on_balances_updated)


func _build_ui() -> void:
	NetworkManager.message_received.connect(_show_final_scores)
	# ==========================================================================
	# IN-GAME PREMIUM MOBILE HUD ROOT (EXACT MATCH TO REFERENCE SCREENSHOT!)
	# ==========================================================================
	_ingame_hud_root = Control.new()
	_ingame_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ingame_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ingame_hud_root.visible = false
	add_child(_ingame_hud_root)

	_build_top_left_profile_and_currencies()
	_build_top_right_round_and_ping()
	_build_left_floating_live_leaderboard()
	_build_bottom_left_joystick_and_location()
	_build_right_edge_social_buttons()

	# Contextual Fishing & Fight Overlay + Scene A Racik Umpan Overlay
	_fishing_panel = FishingHUDPanelScript.new()
	_fishing_panel.visible = false
	add_child(_fishing_panel)

	_racik_overlay = RacikUmpanOverlayScript.new()
	add_child(_racik_overlay)

	# Trophy / Babon Catch Toast Banner
	_trophy_banner = PanelContainer.new()
	_trophy_banner.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.18, 0.13, 0.04, 0.94), 18, Color(1.0, 0.82, 0.25, 0.9), 2))
	_trophy_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_trophy_banner.offset_left = -290
	_trophy_banner.offset_top = 78
	_trophy_banner.offset_right = 290
	_trophy_banner.offset_bottom = 118
	_trophy_banner.visible = false
	add_child(_trophy_banner)
	_trophy_lbl = Label.new()
	_trophy_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_trophy_lbl.modulate = Color(1.0, 0.92, 0.42)
	_trophy_banner.add_child(_trophy_lbl)

	# Friend Invitation Toast
	_invite_banner = PanelContainer.new()
	_invite_banner.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.20, 0.26, 0.95), 16))
	_invite_banner.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_invite_banner.offset_left = -380
	_invite_banner.offset_top = 148
	_invite_banner.offset_right = -18
	_invite_banner.offset_bottom = 220
	_invite_banner.visible = false
	add_child(_invite_banner)
	var inv_v := VBoxContainer.new()
	_invite_banner.add_child(inv_v)
	_invite_lbl = Label.new()
	_invite_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inv_v.add_child(_invite_lbl)
	var inv_btns := HBoxContainer.new()
	inv_v.add_child(inv_btns)
	var acc_inv := Button.new()
	acc_inv.text = "Masuk Undangan"
	acc_inv.pressed.connect(_accept_room_invite)
	inv_btns.add_child(acc_inv)
	var dis_inv := Button.new()
	dis_inv.text = "Abaikan"
	dis_inv.pressed.connect(func(): _invite_banner.visible = false)
	inv_btns.add_child(dis_inv)

	# Drawer Modal & Pond Rules Modal
	_drawer_modal = SocialShopModalScript.new()
	_drawer_modal.set_anchors_preset(Control.PRESET_CENTER)
	_drawer_modal.offset_left = -410
	_drawer_modal.offset_top = -240
	_drawer_modal.offset_right = 410
	_drawer_modal.offset_bottom = 240
	_drawer_modal.visible = false
	add_child(_drawer_modal)

	_build_pond_rules_settings_modal()
	_build_auth_and_lobby_panels()


func _build_top_left_profile_and_currencies() -> void:
	var bar := HBoxContainer.new()
	bar.position = Vector2(16, 14)
	bar.add_theme_constant_override("separation", 10)
	_ingame_hud_root.add_child(bar)

	# 1. Profile Pill (Avatar + Name + Lv + Blue XP Bar)
	var prof_pill := PanelContainer.new()
	prof_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.06, 0.09, 0.13, 0.86), 24))
	bar.add_child(prof_pill)

	var p_row := HBoxContainer.new()
	p_row.add_theme_constant_override("separation", 10)
	prof_pill.add_child(p_row)
	p_row.add_child(Widgets.AvatarBadge.new())

	var pv := VBoxContainer.new()
	pv.alignment = BoxContainer.ALIGNMENT_CENTER
	pv.add_theme_constant_override("separation", 3)
	p_row.add_child(pv)

	var top_line := HBoxContainer.new()
	top_line.add_theme_constant_override("separation", 12)
	pv.add_child(top_line)

	_prof_name_lbl = Label.new()
	_prof_name_lbl.add_theme_font_size_override("font_size", 15)
	_prof_name_lbl.text = "Lelouch"
	top_line.add_child(_prof_name_lbl)

	_prof_lvl_lbl = Label.new()
	_prof_lvl_lbl.add_theme_font_size_override("font_size", 13)
	_prof_lvl_lbl.modulate = Color(0.84, 0.90, 0.98)
	_prof_lvl_lbl.text = "Lv. 1"
	top_line.add_child(_prof_lvl_lbl)

	var xp_row := HBoxContainer.new()
	xp_row.add_theme_constant_override("separation", 6)
	pv.add_child(xp_row)

	_xp_bar = ProgressBar.new()
	_xp_bar.show_percentage = false
	_xp_bar.custom_minimum_size = Vector2(78, 8)
	_xp_bar.max_value = 350.0
	_xp_bar.value = 120.0
	var xp_bg := StyleBoxFlat.new()
	xp_bg.bg_color = Color(0.14, 0.20, 0.28, 0.9)
	xp_bg.set_corner_radius_all(4)
	var xp_fill := StyleBoxFlat.new()
	xp_fill.bg_color = Color(0.22, 0.68, 1.0, 1.0)
	xp_fill.set_corner_radius_all(4)
	_xp_bar.add_theme_stylebox_override("background", xp_bg)
	_xp_bar.add_theme_stylebox_override("fill", xp_fill)
	xp_row.add_child(_xp_bar)

	_xp_lbl = Label.new()
	_xp_lbl.add_theme_font_size_override("font_size", 10)
	_xp_lbl.modulate = Color(0.78, 0.86, 0.94)
	_xp_lbl.text = "0 / 350"
	xp_row.add_child(_xp_lbl)

	# 2. Three Currency Pills (Gold, Diamond, Ticket) with "+" tap action
	_gold_lbl = _create_currency_pill(bar, "gold", "500", func(): _drawer_modal.open_tab(2))
	_diamond_lbl = _create_currency_pill(bar, "diamond", "0", func(): _drawer_modal.open_tab(2))
	_ticket_lbl = _create_currency_pill(bar, "ticket", "3", func(): _drawer_modal.open_tab(2))


func _create_currency_pill(parent: HBoxContainer, icon_kind: String, init_val: String, on_tap: Callable) -> Label:
	var pill := PanelContainer.new()
	var sb := Widgets.make_glass_pill(Color(0.06, 0.09, 0.13, 0.84), 20)
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	pill.add_theme_stylebox_override("panel", sb)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(pill)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	pill.add_child(row)
	row.add_child(Widgets.VectorIcon.new(icon_kind, Vector2(20, 20)))

	var val_l := Label.new()
	val_l.add_theme_font_size_override("font_size", 14)
	val_l.text = init_val
	row.add_child(val_l)

	var plus_b := Button.new()
	plus_b.flat = true
	plus_b.text = "+"
	plus_b.add_theme_font_size_override("font_size", 15)
	plus_b.pressed.connect(on_tap)
	row.add_child(plus_b)
	return val_l


func _build_top_right_round_and_ping() -> void:
	var tr := HBoxContainer.new()
	tr.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr.offset_left = -335
	tr.offset_top = 14
	tr.offset_right = -16
	tr.offset_bottom = 86
	tr.alignment = BoxContainer.ALIGNMENT_END
	tr.add_theme_constant_override("separation", 10)
	_ingame_hud_root.add_child(tr)

	# Round & Timer Card ("Ronde 1/1 | 01:45:32 | Total Peserta: 48")
	var round_card := PanelContainer.new()
	round_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.06, 0.09, 0.13, 0.86), 18))
	tr.add_child(round_card)

	var rv := VBoxContainer.new()
	rv.alignment = BoxContainer.ALIGNMENT_CENTER
	rv.add_theme_constant_override("separation", 1)
	round_card.add_child(rv)

	_round_title_lbl = Label.new()
	_round_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_round_title_lbl.add_theme_font_size_override("font_size", 13)
	_round_title_lbl.text = "Ronde 1/1"
	rv.add_child(_round_title_lbl)

	_round_clock_lbl = Label.new()
	_round_clock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_round_clock_lbl.add_theme_font_size_override("font_size", 16)
	_round_clock_lbl.text = "01:45:32"
	rv.add_child(_round_clock_lbl)

	_round_players_lbl = Label.new()
	_round_players_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_round_players_lbl.add_theme_font_size_override("font_size", 10)
	_round_players_lbl.modulate = Color(0.78, 0.86, 0.94)
	_round_players_lbl.text = "Total Peserta: 1"
	rv.add_child(_round_players_lbl)

	# Green Wi-Fi + ms Ping stack
	var wifi_box := VBoxContainer.new()
	wifi_box.alignment = BoxContainer.ALIGNMENT_CENTER
	wifi_box.add_theme_constant_override("separation", 1)
	tr.add_child(wifi_box)
	var wf_ic := Widgets.VectorIcon.new("wifi", Vector2(26, 22))
	wf_ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	wifi_box.add_child(wf_ic)
	_ping_lbl = Label.new()
	_ping_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ping_lbl.add_theme_font_size_override("font_size", 11)
	_ping_lbl.modulate = Color(0.32, 0.96, 0.56)
	_ping_lbl.text = "—"
	wifi_box.add_child(_ping_lbl)

	# Circular Gear Button (Rules, Graphics Low/Med/High, Friends/Shop/Leave)
	var gear_btn := Widgets.CircularActionButton.new("gear", "", Vector2(46, 46), false)
	gear_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gear_btn.pressed.connect(_open_rules_and_settings_modal)
	tr.add_child(gear_btn)


func _build_left_floating_live_leaderboard() -> void:
	_live_lb_card = PanelContainer.new()
	_live_lb_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.06, 0.09, 0.13, 0.80), 16))
	_live_lb_card.position = Vector2(16, 84)
	_live_lb_card.custom_minimum_size = Vector2(228, 0)
	_ingame_hud_root.add_child(_live_lb_card)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 5)
	_live_lb_card.add_child(lv)

	var h_row := HBoxContainer.new()
	h_row.add_theme_constant_override("separation", 8)
	lv.add_child(h_row)
	h_row.add_child(Widgets.VectorIcon.new("trophy", Vector2(18, 18)))

	var h_btn := Button.new()
	h_btn.flat = true
	h_btn.add_theme_font_size_override("font_size", 13)
	h_btn.text = "Klasemen sementara"
	h_btn.pressed.connect(func(): _drawer_modal.open_tab(0))
	h_row.add_child(h_btn)

	lv.add_child(HSeparator.new())

	_live_lb_rows = VBoxContainer.new()
	_live_lb_rows.add_theme_constant_override("separation", 4)
	lv.add_child(_live_lb_rows)
	_populate_live_lb_rows([])


func _populate_live_lb_rows(entries: Array) -> void:
	_live_lb_card.reset_size()
	if _live_lb_rows == null:
		return
	for c in _live_lb_rows.get_children():
		c.queue_free()

	if entries.is_empty():
		var empty_l := Label.new()
		empty_l.add_theme_font_size_override("font_size", 11)
		empty_l.modulate = Color(0.74, 0.82, 0.90)
		empty_l.text = "Belum ada tangkapan sah"
		_live_lb_rows.add_child(empty_l)
		return

	var count := mini(5, entries.size())
	for i in range(count):
		if typeof(entries[i]) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = entries[i]
		var r := HBoxContainer.new()
		_live_lb_rows.add_child(r)

		var rk := Label.new()
		rk.custom_minimum_size = Vector2(18, 0)
		rk.add_theme_font_size_override("font_size", 12)
		rk.modulate = Color(1.0, 0.84, 0.26) if i == 0 else Color(0.86, 0.90, 0.96)
		rk.text = str(int(e.get("rank", i + 1)))
		r.add_child(rk)

		var nm := Label.new()
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.clip_text = true
		nm.add_theme_font_size_override("font_size", 12)
		nm.text = String(e.get("display_name", "Angler"))
		r.add_child(nm)

		var kg := Label.new()
		kg.add_theme_font_size_override("font_size", 12)
		kg.modulate = Color(0.95, 0.92, 0.78)
		var w_val: float = float(e.get("best_fish_kg", 0.0))
		if _lb_ctrl_ref != null and _lb_ctrl_ref.ranking_mode == "total_weight":
			w_val = float(e.get("total_weight_kg", w_val))
		kg.text = "%.1f kg" % w_val
		r.add_child(kg)


func _build_bottom_left_joystick_and_location() -> void:
	_joystick = Widgets.GalatamaJoystick.new()
	_joystick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_joystick.offset_left = 34
	_joystick.offset_top = -204
	_joystick.offset_right = 160
	_joystick.offset_bottom = -78
	_joystick.vector_changed.connect(_on_virtual_joystick_changed)
	_ingame_hud_root.add_child(_joystick)

	# Sleek Location & Lapak Action Pill ("Kolam Utama / Lapak 23")
	var loc_pill := PanelContainer.new()
	var sb := Widgets.make_glass_pill(Color(0.06, 0.09, 0.13, 0.86), 20)
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	loc_pill.add_theme_stylebox_override("panel", sb)
	loc_pill.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	loc_pill.offset_left = 16
	loc_pill.offset_top = -66
	loc_pill.offset_right = 255
	loc_pill.offset_bottom = -16
	_ingame_hud_root.add_child(loc_pill)

	var l_row := HBoxContainer.new()
	l_row.add_theme_constant_override("separation", 8)
	loc_pill.add_child(l_row)
	var pin_ic := Widgets.VectorIcon.new("pin", Vector2(22, 24))
	pin_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l_row.add_child(pin_ic)

	var lv := VBoxContainer.new()
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.add_theme_constant_override("separation", 0)
	l_row.add_child(lv)

	_loc_pond_lbl = Label.new()
	_loc_pond_lbl.add_theme_font_size_override("font_size", 11)
	_loc_pond_lbl.modulate = Color(0.78, 0.86, 0.94)
	_loc_pond_lbl.text = "Kolam Utama"
	lv.add_child(_loc_pond_lbl)

	_loc_lapak_lbl = Label.new()
	_loc_lapak_lbl.add_theme_font_size_override("font_size", 13)
	_loc_lapak_lbl.text = "Selasar [Duduk]"
	lv.add_child(_loc_lapak_lbl)

	_sit_tap = Button.new()
	_sit_tap.text = "Duduk"
	_sit_tap.tooltip_text = "Duduk / Berdiri dari Lapak [E]"
	_sit_tap.custom_minimum_size = Vector2(106, 42)
	_sit_tap.pressed.connect(_on_station_btn_pressed)
	l_row.add_child(_sit_tap)


func _on_virtual_joystick_changed(vec: Vector2) -> void:
	if RoomManager.local_station_id > 0:
		if _fishing_panel != null:
			_fishing_panel.apply_joystick_aim(vec.x, 0.035)
	elif RoomManager._local_player != null:
		RoomManager._local_player.mobile_input_vector = vec


func _build_right_edge_social_buttons() -> void:
	var chat_b := Widgets.CircularActionButton.new("chat", "", Vector2(52, 52), false)
	chat_b.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	chat_b.offset_left = -68
	chat_b.offset_top = -62
	chat_b.offset_right = -16
	chat_b.offset_bottom = -10
	chat_b.pressed.connect(func(): _drawer_modal.open_tab(1))
	_ingame_hud_root.add_child(chat_b)

	var emo_b := Widgets.CircularActionButton.new("emote", "", Vector2(52, 52), false)
	emo_b.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	emo_b.offset_left = -68
	emo_b.offset_top = 4
	emo_b.offset_right = -16
	emo_b.offset_bottom = 56
	emo_b.pressed.connect(func(): _emote_popup.visible = not _emote_popup.visible)
	_ingame_hud_root.add_child(emo_b)

	_emote_popup = PanelContainer.new()
	_emote_popup.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.07, 0.11, 0.15, 0.94), 14))
	_emote_popup.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_emote_popup.offset_left = -265
	_emote_popup.offset_top = -12
	_emote_popup.offset_right = -76
	_emote_popup.offset_bottom = 64
	_emote_popup.visible = false
	_ingame_hud_root.add_child(_emote_popup)

	var eg := GridContainer.new()
	eg.columns = 2
	eg.add_theme_constant_override("h_separation", 6)
	eg.add_theme_constant_override("v_separation", 6)
	_emote_popup.add_child(eg)
	for pair in [["Sapa 👋", "wave"], ["Sorak 🙌", "cheer"], ["Juara 🏆", "trophy"], ["Tawa 😄", "laugh"]]:
		var eb := Button.new()
		eb.text = pair[0]
		eb.add_theme_font_size_override("font_size", 12)
		var eid: String = pair[1]
		eb.pressed.connect(func():
			_emote_popup.visible = false
			if RoomManager._local_player != null:
				RoomManager._local_player.trigger_emote(eid)
		)
		eg.add_child(eb)


func _build_pond_rules_settings_modal() -> void:
	_rules_modal = PanelContainer.new()
	_rules_modal.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.06, 0.10, 0.14, 0.96), 18, Color(0.95, 0.80, 0.25, 0.65), 2))
	_rules_modal.set_anchors_preset(Control.PRESET_CENTER)
	_rules_modal.offset_left = -320
	_rules_modal.offset_top = -205
	_rules_modal.offset_right = 320
	_rules_modal.offset_bottom = 205
	_rules_modal.visible = false
	add_child(_rules_modal)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	_rules_modal.add_child(rv)

	var title := Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 17)
	title.text = "ATURAN RESMI KOLAM & PENGATURAN"
	rv.add_child(title)
	rv.add_child(HSeparator.new())

	_rules_modal_lbl = Label.new()
	_rules_modal_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rules_modal_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rules_modal_lbl.add_theme_font_size_override("font_size", 13)
	rv.add_child(_rules_modal_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 8)
	rv.add_child(btn_row)

	var gfx_b := Button.new()
	gfx_b.text = "Grafis: %s" % GraphicsSettingsManager.preset_name()
	gfx_b.pressed.connect(func():
		var next_p := (GraphicsSettingsManager.current_preset + 1) % 3
		GraphicsSettingsManager.apply_preset(next_p)
		gfx_b.text = "Grafis: %s" % GraphicsSettingsManager.preset_name()
	)
	btn_row.add_child(gfx_b)

	var shop_b := Button.new()
	shop_b.text = "Toko Peralatan"
	shop_b.pressed.connect(func(): _rules_modal.visible = false; _drawer_modal.open_tab(2))
	btn_row.add_child(shop_b)

	var soc_b := Button.new()
	soc_b.text = "Teman & Klan"
	soc_b.pressed.connect(func(): _rules_modal.visible = false; _drawer_modal.open_tab(3))
	btn_row.add_child(soc_b)

	var leave_b := Button.new()
	leave_b.text = "Keluar Kolam"
	leave_b.modulate = Color(1.0, 0.55, 0.55)
	leave_b.pressed.connect(func(): _rules_modal.visible = false; _on_leave_pressed())
	btn_row.add_child(leave_b)

	var cls_b := Button.new()
	cls_b.text = "Tutup"
	cls_b.pressed.connect(func(): _rules_modal.visible = false)
	btn_row.add_child(cls_b)


func _open_rules_and_settings_modal() -> void:
	_rules_modal_lbl.text = _format_pond_rules_text(RoomManager.active_pond_rules)
	_rules_modal.visible = true


static func _format_pond_rules_text(r: Dictionary) -> String:
	if r.is_empty():
		return "ATURAN KOLAM\n\n• Gunakan satu joran dan kail tanpa kait balik.\n• Hanya kail di mulut ikan yang dihitung.\n• Lepaskan ikan setelah ditimbang."
	var lines: PackedStringArray = []
	lines.append("Lokasi: %s" % String(r.get("venue_name", "Kolam Galatama")))
	lines.append("Teknik: %s | Maks Kail: %d | Batas Senar: %.1f kg" % [
		String(r.get("rig_technique", "Pelampung / Glosor")),
		int(r.get("max_hooks_per_rig", 1)),
		float(r.get("max_line_tension_kg", 16.0)),
	])
	lines.append("Syarat Indukan Babon: >= %.1f kg | Jackpot: >= %.1f kg (+%d Gold)" % [
		float(r.get("babon_threshold_kg", 5.5)),
		float(r.get("jackpot_threshold_kg", 8.2)),
		int(r.get("jackpot_bonus_gold", 350)),
	])
	lines.append("Prosedur Timbang: %s" % String(r.get("weighing_procedure", "Timbangan Digital Panitia")))
	lines.append("")
	var bullets: Array = r.get("summary_bullets", [])
	for b in bullets:
		lines.append("• " + String(b))
	return "\n".join(lines)


func _build_auth_and_lobby_panels() -> void:
	var cover := TextureRect.new()
	cover.texture = preload("res://assets/lele.png")
	cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cover)
	move_child(cover, 0)


	_auth_panel = PanelContainer.new()
	_auth_panel.theme = Art.skin()
	_auth_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_auth_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_auth_panel.offset_left = -450
	_auth_panel.offset_top = -320
	_auth_panel.offset_right = -74
	_auth_panel.offset_bottom = 320
	add_child(_auth_panel)
	var auth_vbox := VBoxContainer.new()
	auth_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	auth_vbox.add_theme_constant_override("separation", 12)
	_auth_panel.add_child(auth_vbox)
	var brand := VBoxContainer.new()
	brand.add_theme_constant_override("separation", -10)
	auth_vbox.add_child(brand)
	Art.heading(brand, "GALATAMA", 58, Color("#fff7e5"))
	Art.heading(brand, "I N D O N E S I A", 28)
	var stripe := VBoxContainer.new()
	stripe.add_theme_constant_override("separation", 0)
	stripe.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	auth_vbox.add_child(stripe)
	for tone in [Color("#ef4136"), Color.WHITE]:
		var bar := ColorRect.new()
		bar.color = tone
		bar.custom_minimum_size = Vector2(66, 4)
		stripe.add_child(bar)
	Art.heading(auth_vbox, "Pilih lapakmu. Buru babon!", 17, Color("#cde3d9"))

	_server_input = LineEdit.new()
	_server_input.text = NetworkManager.http_base_url
	_server_input.placeholder_text = "Server URL (http://127.0.0.1:8080)"
	_server_input.visible = false

	_name_input = LineEdit.new()
	_name_input.text = AuthenticationManager.get_saved_display_name()
	_name_input.placeholder_text = "Nama Pemancing (3-24 karakter)"
	auth_vbox.add_child(_name_input)

	var guest_btn := Button.new()
	guest_btn.custom_minimum_size = Vector2(0, 40)
	guest_btn.text = "Masuk sebagai tamu"
	guest_btn.pressed.connect(_on_guest_login_pressed)
	Art.primary(guest_btn)
	auth_vbox.add_child(guest_btn)

	var g_hbox := HBoxContainer.new()
	g_hbox.visible = false
	_google_token_input = LineEdit.new()
	_google_token_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_google_token_input.placeholder_text = "Google ID Token (OAuth2)"
	g_hbox.add_child(_google_token_input)
	var g_btn := Button.new()
	g_btn.text = "Google Sign-In"
	g_btn.pressed.connect(_on_google_login_pressed)
	g_hbox.add_child(g_btn)

	var practice_btn := Button.new()
	practice_btn.text = "Latihan tanpa internet"
	practice_btn.pressed.connect(_on_offline_practice_pressed)
	auth_vbox.add_child(practice_btn)
	var more := Button.new()
	more.text = "Google dan pengaturan server"
	more.flat = true
	more.toggle_mode = true
	more.toggled.connect(func(open):
		g_hbox.visible = open
		_server_input.visible = open
	)
	auth_vbox.add_child(more)
	auth_vbox.add_child(_server_input)
	auth_vbox.add_child(g_hbox)
	_google_token_input.secret = true

	_auth_status_lbl = Label.new()
	_auth_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_auth_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_auth_status_lbl.modulate = Color(0.75, 0.92, 0.85)
	auth_vbox.add_child(_auth_status_lbl)

	_auth_panel.visibility_changed.connect(func(): cover.visible = _auth_panel.visible)
	_build_venue_browser()


func _build_venue_browser() -> void:
	_lobby_panel = Control.new()
	_lobby_panel.theme = _auth_panel.theme
	_lobby_panel.hide()
	add_child(_lobby_panel)
	_lobby_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var photo := Art.backdrop(_lobby_panel, Art.venue(0))
	Art.shade(_lobby_panel, false)
	Art.shade(_lobby_panel, true)
	var title := Art.heading(_lobby_panel, PONDS[0][1], 33, Color.WHITE)
	title.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	title.offset_left = 42
	title.offset_top = -250
	title.offset_bottom = -198
	title.add_theme_constant_override("outline_size", 5)
	title.add_theme_color_override("font_outline_color", Color("#00111a90"))
	var strip := HBoxContainer.new()
	_lobby_panel.add_child(strip)
	strip.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	strip.offset_left = 42
	strip.offset_right = -42
	strip.offset_top = -178
	strip.offset_bottom = -32
	strip.add_theme_constant_override("separation", 16)
	var group := ButtonGroup.new()
	var cities := ["Jakarta", "Subang", "Bogor", "Cikole", "Bekasi"]
	for i in PONDS.size():
		var card := Button.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.toggle_mode = true
		card.button_group = group
		card.button_pressed = i == 0
		strip.add_child(card)
		for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			var tone := Art.GOLD if "pressed" in state else Color("#ffffff88") if state != "normal" else Color("#ffffff30")
			card.add_theme_stylebox_override(state, Widgets.make_glass_pill(tone, 14, tone))
		var crop := Panel.new()
		card.add_child(crop)
		crop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		crop.offset_left = 3
		crop.offset_top = 3
		crop.offset_right = -3
		crop.offset_bottom = -3
		crop.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
		crop.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mask := Widgets.make_glass_pill(Color.WHITE, 12)
		mask.shadow_size = 0
		crop.add_theme_stylebox_override("panel", mask)
		Art.backdrop(crop, Art.venue(i))
		Art.shade(crop, true)
		var city := Art.heading(crop, cities[i], 20, Color.WHITE)
		city.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		city.offset_top = -52
		city.offset_bottom = -10
		card.pressed.connect(func():
			_venue_index = i
			title.text = PONDS[i][1]
			title.reset_size()
			photo.texture = Art.venue(i)
			photo.modulate = Color("#999999")
			photo.create_tween().tween_property(photo, "modulate", Color.WHITE, 0.24)
			_refresh_lobby_pond_rules_preview()
		)

	var lob_v := VBoxContainer.new()
	_lobby_panel.add_child(lob_v)
	lob_v.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	lob_v.offset_left = -462
	lob_v.offset_right = -42
	lob_v.offset_top = 30
	lob_v.offset_bottom = 515
	lob_v.add_theme_constant_override("separation", 12)
	Art.heading(lob_v, "Pilih kolam", 32, Color.WHITE)
	var sel_row := HBoxContainer.new()
	lob_v.add_child(sel_row)
	_room_type_select = OptionButton.new()
	_room_type_select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for rt in ROOM_TYPES:
		_room_type_select.add_item(rt[1])
	sel_row.add_child(_room_type_select)

	# Pre-Join Active Pond Rules Box (Section 1 Mandatory Requirement!)
	var rules_preview_card := PanelContainer.new()
	rules_preview_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.09, 0.14, 0.19, 0.90), 12, Color(0.95, 0.80, 0.25, 0.35), 1))
	var details := ScrollContainer.new()
	details.custom_minimum_size.y = 152
	details.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lob_v.add_child(details)
	rules_preview_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_child(rules_preview_card)
	_lobby_rules_lbl = Label.new()
	_lobby_rules_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lobby_rules_lbl.add_theme_font_size_override("font_size", 15)
	_lobby_rules_lbl.modulate = Color(0.92, 0.96, 1.0)
	_lobby_rules_lbl.text = "Memuat peraturan resmi kolam..."
	rules_preview_card.add_child(_lobby_rules_lbl)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 8)
	lob_v.add_child(action_row)

	var qp_btn := Button.new()
	qp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qp_btn.custom_minimum_size = Vector2(0, 38)
	qp_btn.text = "Setuju aturan dan masuk"
	qp_btn.pressed.connect(_on_quickplay_pressed)
	Art.primary(qp_btn)
	lob_v.add_child(qp_btn)
	lob_v.move_child(action_row, -1)

	var create_btn := Button.new()
	create_btn.text = "Buat ruangan"
	create_btn.pressed.connect(_on_create_room_pressed)
	action_row.add_child(create_btn)

	var refresh_btn := Button.new()
	refresh_btn.text = "Segarkan"
	refresh_btn.pressed.connect(func(): RoomManager.fetch_public_rooms())
	var browse := Button.new()
	browse.text = "Cari ruangan"
	browse.toggle_mode = true
	browse.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	create_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_row.add_child(browse)
	var extra := VBoxContainer.new()
	lob_v.add_child(extra)
	extra.hide()
	_room_type_select.item_selected.connect(func(idx):
		browse.button_pressed = ROOM_TYPES[idx][0] == "private"
	)
	browse.toggled.connect(func(open):
		browse.text = "Kembali" if open else "Cari ruangan"
		extra.visible = open
		details.visible = not open
		qp_btn.visible = not open
		if open:
			RoomManager.fetch_public_rooms()
	)

	var priv_row := HBoxContainer.new()
	priv_row.add_theme_constant_override("separation", 8)
	extra.add_child(priv_row)

	_invite_code_input = LineEdit.new()
	_invite_code_input.placeholder_text = "Kode undangan"
	_invite_code_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	priv_row.add_child(_invite_code_input)

	_password_input = LineEdit.new()
	_password_input.placeholder_text = "Kata sandi"
	_password_input.secret = true
	_password_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	priv_row.add_child(_password_input)

	var join_code_btn := Button.new()
	join_code_btn.text = "Gabung"
	join_code_btn.pressed.connect(_on_join_code_pressed)
	priv_row.add_child(join_code_btn)

	extra.add_child(refresh_btn)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	extra.add_child(scroll)
	scroll.custom_minimum_size.y = 128
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

	_room_list_box = VBoxContainer.new()
	_room_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_room_list_box)

	_lobby_info_lbl = Label.new()
	_lobby_info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lobby_info_lbl.modulate = Color(0.75, 0.92, 0.85)
	lob_v.add_child(_lobby_info_lbl)


func _selected_pond_id() -> String:
	return PONDS[_venue_index][0]


func _selected_room_type() -> String:
	return ROOM_TYPES[_room_type_select.selected][0]


func _refresh_lobby_pond_rules_preview() -> void:
	if _lobby_rules_lbl == null:
		return
	var pid := _selected_pond_id()
	if RoomManager.all_pond_rules.has(pid):
		_lobby_rules_lbl.text = _format_pond_rules_text(RoomManager.all_pond_rules[pid])
	else:
		_lobby_rules_lbl.text = _format_pond_rules_text({})


func _on_pond_rules_updated(_active: Dictionary, _all: Dictionary) -> void:
	_refresh_lobby_pond_rules_preview()
	_refresh_telemetry_bar()


func _on_guest_login_pressed() -> void:
	NetworkManager.configure_server_url(_server_input.text)
	_auth_status_lbl.text = "Menghubungkan ke kolam…"
	AuthenticationManager.login_as_guest(_name_input.text)


func _on_google_login_pressed() -> void:
	NetworkManager.configure_server_url(_server_input.text)
	if _google_token_input.text.strip_edges().is_empty():
		_auth_status_lbl.text = "Masukkan Google ID Token dari SDK Google Sign-In."
		return
	AuthenticationManager.login_with_google(_google_token_input.text.strip_edges(), _name_input.text)


func _on_offline_practice_pressed() -> void:
	_auth_panel.visible = false
	_lobby_panel.visible = false
	_ingame_hud_root.visible = true
	RoomManager.start_singleplayer_practice()
	_refresh_telemetry_bar()


func _on_auth_succeeded(profile: Dictionary) -> void:
	InventoryController.apply_profile_loadout(profile)
	InventoryController.fetch_shop_catalog()
	InventoryController.fetch_inventory()
	_auth_status_lbl.text = "Login berhasil (%s). Menyiapkan daftar kolam…" % String(profile.get("display_name", ""))
	NetworkManager.connect_with_token(AuthenticationManager.access_token, NetworkManager.get_resume_token())


func _on_auth_failed(err: String) -> void:
	_auth_status_lbl.text = "Gagal autentikasi: " + err


func _on_ws_authenticated(_payload: Dictionary) -> void:
	_auth_panel.visible = false
	_lobby_panel.visible = true
	RoomManager.fetch_public_rooms()
	if _auto_online:
		RoomManager.join_quickplay(_auto_pond, "public")


func _on_quickplay_pressed() -> void:
	_lobby_info_lbl.text = "Mencari kolam aktif dengan slot tersedia..."
	RoomManager.join_quickplay(_selected_pond_id(), _selected_room_type())


func _on_create_room_pressed() -> void:
	_lobby_info_lbl.text = "Membuat ruangan kolam baru di server..."
	RoomManager.create_room_rest(_selected_pond_id(), _selected_room_type(), _password_input.text, 50)


func _on_join_code_pressed() -> void:
	if _invite_code_input.text.strip_edges().is_empty():
		_lobby_info_lbl.text = "Masukkan 6 karakter kode undangan ruangan private."
		return
	RoomManager.join_by_invite_code(_invite_code_input.text, _password_input.text)


func _on_room_created(summary: Dictionary) -> void:
	var rid := String(summary.get("room_id", ""))
	if not rid.is_empty():
		RoomManager.join_direct_room(rid, _password_input.text)


func _on_room_list_updated(rooms: Array, ponds: Dictionary) -> void:
	_refresh_lobby_pond_rules_preview()
	for child in _room_list_box.get_children():
		child.queue_free()
	if rooms.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.text = "Belum ada kolam aktif. Masuk langsung atau buat ruangan baru."
		_room_list_box.add_child(empty_lbl)
		return
	for item in rooms:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var r: Dictionary = item
		var row := HBoxContainer.new()
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var p_id := String(r.get("pond_id", ""))
		var p_title := String(ponds.get(p_id, p_id))
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.text = "%s · %s · %d/%d" % [
			p_title,
			String(r.get("room_type", "public")).to_upper(),
			int(r.get("current_players", 0)),
			int(r.get("max_players", 50)),
		]
		row.add_child(lbl)
		var jbtn := Button.new()
		jbtn.text = "Gabung"
		var target_id := String(r.get("room_id", ""))
		jbtn.pressed.connect(func(): RoomManager.join_direct_room(target_id, _password_input.text))
		row.add_child(jbtn)
		_room_list_box.add_child(row)


func _on_room_joined(_info: Dictionary) -> void:
	_auth_panel.visible = false
	_lobby_panel.visible = false
	_ingame_hud_root.visible = true
	_refresh_telemetry_bar()


func _on_room_left(_reason: String) -> void:
	if is_instance_valid(_results):
		_results.queue_free()
	_racik_overlay.close_racik_mode()
	_ingame_hud_root.visible = false
	_fishing_panel.visible = false
	_drawer_modal.visible = false
	_rules_modal.visible = false
	_lobby_panel.visible = NetworkManager.is_socket_authenticated()
	_auth_panel.visible = not _lobby_panel.visible
	if _lobby_panel.visible:
		RoomManager.fetch_public_rooms()


func _on_room_snapshot(summary: Dictionary, _count: int) -> void:
	var rem := int(summary.get("remaining_sec", 0))
	if rem > 0:
		_round_clock_lbl.text = _format_hms(rem)
	_refresh_telemetry_bar()


func _on_stations_changed(_st: Dictionary) -> void:
	_refresh_telemetry_bar()


func _on_live_leaderboard_updated(_mode: String, entries: Array) -> void:
	_populate_live_lb_rows(entries)


func _on_tourney_timer_updated(st: String, rem_sec: int) -> void:
	_round_title_lbl.text = {"ENDING":"Selesai", "ACTIVE":"Turnamen", "WAITING":"Menunggu"}.get(st, "Turnamen")
	_round_clock_lbl.text = _format_hms(maxi(0, rem_sec))


func _show_trophy_toast(msg: String) -> void:
	_trophy_lbl.text = msg
	_trophy_banner.visible = true
	_trophy_timer = 4.5


func _on_catch_announced(payload: Dictionary) -> void:
	var tag := String(payload.get("clan_tag", ""))
	var prefix := ("[" + tag + "] ") if not tag.is_empty() else ""
	_show_trophy_toast("BABON SAH DI MULUT! %s%s menaikkan %s %.3f kg di Lapak #%d!" % [
		prefix,
		String(payload.get("display_name", "")),
		String(payload.get("species_name", "Ikan")),
		float(payload.get("weight_kg", 0.0)),
		int(payload.get("station_id", 0)),
	])


func _on_room_invitation(payload: Dictionary) -> void:
	_pending_invite = payload
	var code := String(payload.get("invite_code", ""))
	_invite_lbl.text = "Undangan dari %s ke %s (%s)%s" % [
		String(payload.get("from_name", "Teman")),
		String(payload.get("pond_id", "")),
		String(payload.get("room_type", "")),
		(" Kode: " + code) if not code.is_empty() else ""
	]
	_invite_banner.visible = true


func _accept_room_invite() -> void:
	_invite_banner.visible = false
	var code := String(_pending_invite.get("invite_code", ""))
	var rid := String(_pending_invite.get("room_id", ""))
	if not code.is_empty():
		RoomManager.join_by_invite_code(code, "")
	elif not rid.is_empty():
		RoomManager.join_direct_room(rid, "")


func _on_latency_updated(rtt: int) -> void:
	if _ping_lbl != null:
		_ping_lbl.text = "%dms" % maxi(1, rtt)


func _on_balances_updated(_g: int, _d: int, _t: int) -> void:
	_refresh_telemetry_bar()


func _on_protocol_error(code: String, message: String, _req_id: String) -> void:
	_set_status_banner("[%s] %s" % [code, message])


func _set_status_banner(text: String) -> void:
	if _ingame_hud_root.visible:
		_show_trophy_toast(text)
	elif _lobby_panel.visible:
		_lobby_info_lbl.text = text
	else:
		_auth_status_lbl.text = text


func _on_station_btn_pressed() -> void:
	if RoomManager.local_station_id > 0:
		RoomManager.request_stand_station()
	elif RoomManager._local_player != null:
		var near_id := RoomManager.find_nearest_free_station(RoomManager._local_player.global_position, 6.0)
		if near_id > 0:
			RoomManager.request_sit_station(near_id)
		else:
			_show_trophy_toast("Dekati salah satu kursi Lapak (#1–#50) lalu tekan [E] untuk duduk.")


func _on_leave_pressed() -> void:
	if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
		RoomManager.leave_online_room()
		_ingame_hud_root.visible = false
		_auth_panel.visible = true
	else:
		RoomManager.leave_online_room()


func _refresh_telemetry_bar() -> void:
	var disp_name := AuthenticationManager.display_name if not AuthenticationManager.display_name.is_empty() else "Pemancing"
	var lvl: int = maxi(1, int(AuthenticationManager.profile_data.get("level", 1)))
	var xp: int = maxi(0, int(AuthenticationManager.profile_data.get("xp", 0)))
	var xp_in_lvl: int = xp % 350

	if _prof_name_lbl != null:
		_prof_name_lbl.text = disp_name
		_prof_lvl_lbl.text = "Lv. %d" % lvl
		_xp_bar.value = float(xp_in_lvl)
		_xp_lbl.text = "%d / 350" % xp_in_lvl

	if _gold_lbl != null:
		_gold_lbl.text = Widgets.format_idr_number(EconomyController.gold_balance)
		_diamond_lbl.text = Widgets.format_idr_number(EconomyController.diamond_balance)
		_ticket_lbl.text = str(EconomyController.ticket_balance)

	if _round_players_lbl != null:
		var total_in_room := RoomManager._remote_players.size() + 1
		_round_players_lbl.text = "Total Peserta: %d" % total_in_room
		_round_title_lbl.text = "Turnamen 1/1" if RoomManager.current_room_type == "tournament" else "Ronde 1/1"

	if _loc_pond_lbl != null:
		var v_name := String(RoomManager.active_pond_rules.get("venue_name", "Kolam Utama"))
		if v_name.length() > 18:
			v_name = "Kolam Utama"
		_loc_pond_lbl.text = v_name
		_sit_tap.text = "Keluar lapak" if RoomManager.local_station_id > 0 else "Duduk"
		_loc_lapak_lbl.text = ("Lapak %d" % RoomManager.local_station_id) if RoomManager.local_station_id > 0 else "Selasar"


func _show_final_scores(kind: String, data: Dictionary, _env: Dictionary) -> void:
	if kind != "TOURNAMENT_STATE" or data.get("state") != "ENDING" or not data.has("results"):
		return
	if is_instance_valid(_results):
		_results.queue_free()
	_trophy_banner.hide()
	_fishing_panel.hide()
	_results = ColorRect.new()
	_results.color = Color("#021416ce")
	_results.set_anchors_preset(Control.PRESET_FULL_RECT)
	_results.theme = _auth_panel.theme
	add_child(_results)
	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.offset_left = -336
	card.offset_right = 336
	card.offset_top = -200
	card.offset_bottom = 200
	card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color("#08282c"), 20, Art.GOLD))
	_results.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	card.add_child(column)
	Art.heading(column, "HASIL TURNAMEN", 30)
	var prize := Art.heading(column, "Belum ada tangkapan sah untukmu", 17, Color.WHITE)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	for entry in data.results:
		var rank := int(entry.final_rank)
		if entry.user_id == AuthenticationManager.player_id:
			prize.text = "Peringkat %d    •    +%d koin    •    +%d tiket" % [rank, entry.reward_gold, entry.reward_tickets]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		row.custom_minimum_size.y = 44
		rows.add_child(row)
		Art.heading(row, "#%02d" % rank, 18, Art.GOLD if rank <= 3 else Color.WHITE)
		var player := Art.heading(row, entry.get("display_name", "Pemancing"), 17, Color.WHITE)
		player.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		player.clip_text = true
		player.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		Art.heading(row, "Terberat %.3f kg   •   %d poin" % [entry.best_fish_kg, entry.tournament_points], 16, Color("#b3d9cf"))
	var leave := Button.new()
	leave.text = "Kembali ke lobi"
	Art.primary(leave)
	leave.pressed.connect(_on_leave_pressed)
	column.add_child(leave)
