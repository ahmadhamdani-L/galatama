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
const TutorialOverlayScript := preload("res://scripts/ui/TutorialOverlay.gd")
const SocialShopModalScript := preload("res://scripts/ui/SocialShopModal.gd")
const SoloCupWidgetScript := preload("res://scripts/ui/SoloCupWidget.gd")
const VenueNpcInteractorScript := preload("res://scripts/ui/VenueNpcInteractor.gd")

var _auth_panel: PanelContainer
var _lobby_panel: Control
var _ingame_hud_root: Control
var _racik_overlay: Control
var _fishing_panel: Control
var _drawer_modal: PanelContainer
var _tutorial_overlay: Control
var _solo_cup_widget: PanelContainer
var _npc_interactor: Control
var _auth_id_lbl: Label
var _lang_btn_auth: Button
var _lang_btn_lobby: Button
var _auth_guest_btn: Button
var _auth_practice_btn: Button
var _auth_subtitle_lbl: Label

var _lobby_heading_lbl: Label
var _lobby_venue_title_lbl: Label
var _lobby_bag_btn: Button
var _lobby_rec_btn: Button
var _lobby_quest_btn: Button
var _lobby_guide_btn: Button
var _lobby_sched_btn: Button
var _sched_backdrop: ColorRect
var _sched_modal: PanelContainer
var _sched_title_lbl: Label
var _sched_clock_lbl: Label
var _sched_list_box: VBoxContainer
var _sched_body_lbl: Label
var _hud_chat_badge_pill: PanelContainer
var _hud_chat_badge_lbl: Label
var _unread_chat_count: int = 0
var _settings_gfx_btn: Button
var _settings_sfx_btn: Button
var _settings_vib_btn: Button
var _settings_shop_btn: Button
var _settings_guide_btn: Button
var _settings_soc_btn: Button
var _settings_rec_btn: Button
var _settings_fishguide_btn: Button
var _settings_mode_badge: Label
var _settings_sec_labels: Dictionary = {}
var _vol_labels: Dictionary = {}
var _lobby_enter_btn: Button
var _lobby_draw_btn: Button
var _lobby_create_btn: Button
var _lobby_browse_btn: Button
var _lobby_refresh_btn: Button
var _lobby_join_code_btn: Button
var _lobby_mode_desc_lbl: Label
var _lobby_active_mode_key: String = "public"
var _settings_title_lbl: Label
var _settings_lang_btn: Button
var _settings_leave_btn: Button
var _settings_close_btn: Button
var _rules_backdrop: ColorRect
var _rules_modal: PanelContainer
var _rules_modal_lbl: Label
var _lapak_map_north_lbl: Label
var _lapak_map_south_lbl: Label
var _ctrl_slider_rows: Array = []
var _motion_strike_btn: CheckButton
var _colorblind_btn: CheckButton
var _gamepad_status_lbl: Label
var _base_hud_scale: float = 1.0
var _motion_cal_btn: Button
var _motion_hint_lbl: Label

var _trophy_banner: PanelContainer
var _trophy_lbl: Label
var _trophy_timer: float = 0.0
var _clan_war_hud_pill: PanelContainer
var _clan_war_hud_lbl: Label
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

# Top-Right Round Timer, Live Weather Pill & Ping
var _round_title_lbl: Label
var _round_clock_lbl: Label
var _round_players_lbl: Label
var _ping_lbl: Label
var _weather_icon: Control
var _weather_lbl: Label
var _time_icon: Control
var _time_btn: Button
var _kocok_btn: Button
var _session_clock_sec: float = 6332.0 # 01:45:32 authentic Galatama round clock when in open session

# Left Floating Live Leaderboard
var _live_lb_card: PanelContainer
var _live_lb_hdr_btn: Button
var _live_lb_rows: VBoxContainer

# Bottom-Left Virtual Joystick & Location Pill
var _joystick: Control
var _input_station := 0
var _location_pill: PanelContainer
var _loc_pond_lbl: Label
var _sit_tap: Button
var _loc_lapak_lbl: Label

# Emote quick popup & Reconnect status banner
var _emote_popup: PanelContainer
var _emote_buttons: Dictionary = {}
var _acc_inv_btn: Button
var _dis_inv_btn: Button
var _reconnect_banner: PanelContainer
var _reconnect_lbl: Label
var _was_disconnected_in_room: bool = false
var _spectate_banner: PanelContainer
var _spectate_lbl: Label
var _spectate_back_btn: Button
var _spectate_cam: Camera3D
var _spectate_target_pid: String = ""
var _spectate_angle: float = 0.0
var _event_reminded_key: String = ""
var _event_id: String = ""
var _lapak_rec_card: PanelContainer
var _lapak_rec_title_lbl: Label
var _lapak_rec_desc_lbl: Label
var _lapak_rec_sit_btn: Button
var _lapak_rec_map_btn: Button
var _lapak_rec_target_id: int = 14
var _lapak_map_modal: PanelContainer
var _lapak_map_title_lbl: Label
var _lapak_map_grid_a: GridContainer
var _lapak_map_grid_b: GridContainer
var _lapak_pick_btn: Button
var _duel_banner: PanelContainer # DuelScoreBanner
var _pond_event_banner: PanelContainer # PondEventBanner

# Auth & Lobby inputs
var _server_input: LineEdit
var _name_input: LineEdit

var _auth_status_lbl: Label
var _venue_index := 0
var _lobby_venue_cards: Array[Button] = []
var _lobby_venue_photo: TextureRect
var _last_back_press_ms: int = 0
var _selected_mode_id: String = "public"
var _prefer_night_session: bool = false
var _auto_draw_on_join: bool = false
var _zero_ticket_modal: Control = null
var _zero_ticket_title_lbl: Label = null
var _zero_ticket_body_lbl: Label = null
var _zero_ticket_ad_btn: Button = null
var _zero_ticket_shop_btn: Button = null
var _mode_pill_buttons: Dictionary = {}
var _lobby_gold_lbl: Label
var _lobby_tix_lbl: Label
var _invite_code_input: LineEdit
var _password_input: LineEdit
var _room_list_box: VBoxContainer
var _lobby_rules_lbl: Label
var _lobby_info_lbl: Label
var _busiest_btn: Button
var _event_banner: PanelContainer
var _event_banner_lbl: Label
var _event_join_btn: Button
var _event_countdown_sec: float = 0.0
var _event_is_live: bool = false
var _event_pond_id: String = "pond_jakarta_lele"
var _event_title_str: String = ""

# CLI Automated Multi-Client Playtest Flags
var _auto_online: bool = false
var _auto_fish: bool = false
var _auto_cast_power: float = 0.78
var _auto_pond: String = "pond_jakarta_lele"
var _auto_name: String = ""
var _auto_sit_station: int = 0
var _auto_time_of_day: String = ""
var _auto_rig_type: String = ""
var _auto_kocok_lapak: bool = false
var _auto_scene_preview: String = "" # "" | "bait" | "hook" | "cast_arc" | "shop" | "categories" | "fishdex" | "hall_of_fame" | "lobby" | "weighin"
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
	["duel_1v1", "Duel 1v1 · Head-to-Head"],
	["casual", "Santai · Gratis"],
	["private", "Kolam privat · Undangan"],
]


func _ready() -> void:
	get_tree().set_quit_on_go_back(false)
	_build_ui()
	_apply_mobile_safe_area()
	if get_viewport() != null:
		get_viewport().size_changed.connect(_apply_mobile_safe_area)
	call_deferred("_wire_scene_controllers")
	_connect_signals()
	_parse_demo_cli_args()
	AudioManager.set_pond_ambience_active(false)
	AudioManager.set_lobby_bgm_active(true)


func _apply_mobile_safe_area() -> void:
	# Protect HUD from camera punch-holes / notches on 19.5:9 & 20:9 Android screens and tablets (#20)
	var win_sz: Vector2i = DisplayServer.window_get_size()
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var pad_l: float = 0.0
	var pad_r: float = 0.0
	var pad_t: float = 0.0
	var pad_b: float = 0.0
	if OS.get_name() in ["Android", "iOS"] and win_sz.x > 0 and win_sz.y > 0 and safe.size.x > 0 and safe.size.y > 0 and get_viewport() != null:
		var vp_sz: Vector2 = get_viewport().get_visible_rect().size
		var sx: float = vp_sz.x / float(win_sz.x)
		var sy: float = vp_sz.y / float(win_sz.y)
		pad_l = clampf(float(safe.position.x) * sx, 0.0, vp_sz.x * 0.15)
		pad_t = clampf(float(safe.position.y) * sy, 0.0, vp_sz.y * 0.15)
		pad_r = clampf(float(win_sz.x - (safe.position.x + safe.size.x)) * sx, 0.0, vp_sz.x * 0.15)
		pad_b = clampf(float(win_sz.y - (safe.position.y + safe.size.y)) * sy, 0.0, vp_sz.y * 0.15)
	for ctrl in [_ingame_hud_root, _fishing_panel, _racik_overlay]:
		if ctrl != null:
			ctrl.offset_left = pad_l
			ctrl.offset_top = pad_t
			ctrl.offset_right = -pad_r
			ctrl.offset_bottom = -pad_b
	var area := get_viewport().get_visible_rect().size - Vector2(pad_l + pad_r, pad_t + pad_b)
	var density := float(DisplayServer.screen_get_dpi()) / 160.0
	var units_per_dp := density * area.y / maxf(1, win_sz.y)
	var scale_factor := clampf(maxf(area.y / 800.0, units_per_dp * 0.62), 1.0, 1.15)
	_base_hud_scale = scale_factor
	_apply_ui_text_scale(GraphicsSettingsManager.ui_text_scale if GraphicsSettingsManager != null else 1.0)
	_rules_modal.offset_left = (pad_l - pad_r) * 0.5 - minf(585, area.x * 0.48)
	_rules_modal.offset_right = (pad_l - pad_r) * 0.5 + minf(585, area.x * 0.48)
	_rules_modal.offset_top = (pad_t - pad_b) * 0.5 - minf(298, area.y * 0.48)
	_rules_modal.offset_bottom = (pad_t - pad_b) * 0.5 + minf(298, area.y * 0.48)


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
	_apply_mobile_safe_area()
	_fishing_panel.auto_fish_demo = _auto_fish
	_fishing_panel.demo_cast_power = _auto_cast_power
	_fishing_panel.open_racik_umpan_requested.connect(_open_racik_umpan_scene)
	_fishing_panel.open_gear_rules_requested.connect(func(): _drawer_modal.open_tab(2))

	_racik_overlay.closed_bait_mode.connect(func():
		_ingame_hud_root.visible = true
		_fishing_panel.visible = (RoomManager.local_station_id > 0)
		if RoomManager.local_station_id > 0 and _fishing_panel != null:
			_fishing_panel._update_live_cast_preview(true)
	)

	PlayerOnboarding.load_profile()
	_refresh_identity_labels()

	_drawer_modal.setup(chat_ctrl, _lb_ctrl_ref, _tourney_ctrl_ref, style, _fishing_ctrl_ref)
	if not _drawer_modal.open_situation_quiz_requested.is_connected(_on_open_guide_quiz):
		_drawer_modal.open_situation_quiz_requested.connect(_on_open_guide_quiz)
	if _tutorial_overlay != null:
		_tutorial_overlay.bind_controllers(_fishing_ctrl_ref, fight_ctrl, _fishing_panel, _racik_overlay, _sit_tap)
		_tutorial_overlay.visibility_changed.connect(func():
			_fishing_panel.tutorial_active = _tutorial_overlay.visible
			_fishing_panel._apply_phase_ui()
			if _tutorial_overlay.visible and _trophy_banner != null:
				_trophy_banner.visible = false
			if _solo_cup_widget != null and RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
				_solo_cup_widget.visible = not _tutorial_overlay.visible
		)
	if _solo_cup_widget != null:
		_solo_cup_widget.bind_fishing_controller(_fishing_ctrl_ref)
	if PlayerOnboarding.auto_start and not _auto_online:
		PlayerOnboarding.auto_start = false
		call_deferred("_on_offline_practice_pressed")

	if _fishing_ctrl_ref != null:
		if not _auto_rig_type.is_empty():
			_fishing_ctrl_ref.set_rig_type(_auto_rig_type)
		_fishing_ctrl_ref.catch_announced.connect(_on_catch_announced)
		_fishing_ctrl_ref.landing_completed.connect(func(p: Dictionary):
			_refresh_telemetry_bar()
			if _auto_scene_preview == "weighin" and not _auto_saved_shot and String(p.get("player_id", "")) == AuthenticationManager.player_id:
				_auto_saved_shot = true
				get_tree().create_timer(1.08).timeout.connect(func():
					var img := get_viewport().get_texture().get_image()
					if img != null and not _auto_screenshot_path.is_empty():
						img.save_png(_auto_screenshot_path)
						print("PLAYTEST_SCREENSHOT_SAVED=", _auto_screenshot_path)
					get_tree().create_timer(0.25).timeout.connect(func(): get_tree().quit(0))
				)
		)
	if _lb_ctrl_ref != null:
		_lb_ctrl_ref.leaderboard_updated.connect(_on_live_leaderboard_updated)
	if _tourney_ctrl_ref != null:
		_tourney_ctrl_ref.tournament_state_changed.connect(_on_tourney_timer_updated)
		if _tourney_ctrl_ref.has_signal("bracket_stage_changed"):
			_tourney_ctrl_ref.bracket_stage_changed.connect(_on_bracket_stage_changed)
		if _tourney_ctrl_ref.has_signal("clan_war_state_updated"):
			_tourney_ctrl_ref.clan_war_state_updated.connect(_on_clan_war_state_updated)
	if chat_ctrl != null:
		chat_ctrl.room_invitation_received.connect(_on_room_invitation)
		chat_ctrl.chat_message_received.connect(_on_hud_chat_received)
	InventoryController.retention_updated.connect(func(_r, _a): _refresh_quest_badge())


func _on_open_guide_quiz() -> void:
	if _tutorial_overlay != null and _tutorial_overlay.has_method("open_situation_quiz"):
		_tutorial_overlay.open_situation_quiz()


func _open_racik_umpan_scene() -> void:
	if RoomManager.local_station_id <= 0:
		_show_trophy_toast(LocalizationManager.t("ui_sit_before_bait") if LocalizationManager != null else "Duduk di salah satu Lapak terlebih dahulu sebelum meracik umpan!")
		return
	if RoomManager._local_player != null:
		RoomManager._local_player.cancel_cast_windup()
	_ingame_hud_root.visible = false
	_fishing_panel.visible = false
	_trophy_banner.hide()
	if _lapak_rec_card != null:
		_lapak_rec_card.visible = false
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
		elif arg.begins_with("--time="):
			_auto_time_of_day = arg.trim_prefix("--time=").strip_edges()
		elif arg.begins_with("--rig="):
			_auto_rig_type = arg.trim_prefix("--rig=").strip_edges()
		elif arg == "--kocok-lapak":
			_auto_kocok_lapak = true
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


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_cancel_mobile_input()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_android_back_button()


func _cancel_mobile_input() -> void:
	if is_instance_valid(_joystick):
		_joystick.reset()
	if is_instance_valid(_fishing_panel):
		_fishing_panel.cancel_controls()
		if is_instance_valid(_fishing_panel._btn_cast):
			_fishing_panel._btn_cast.cancel_press()
	if is_instance_valid(RoomManager._local_player):
		RoomManager._local_player._camera_pivot.cancel_drag()
	MotionFishingController.calibrate()


func _process(delta: float) -> void:
	if RoomManager._local_player != null:
		var blocked: bool = (
			not _ingame_hud_root.visible or _rules_modal.visible or _drawer_modal.visible
			or _lapak_map_modal.visible or not _spectate_target_pid.is_empty()
			or (_fishing_panel._weigh_card != null and _fishing_panel._weigh_card.visible)
			or (_tutorial_overlay != null and _tutorial_overlay.blocks_gameplay())
			or (_npc_interactor != null and _npc_interactor.is_dialog_open())
			or (_solo_cup_widget != null and _solo_cup_widget.has_method("is_results_open") and _solo_cup_widget.is_results_open())
		)
		if (blocked and not RoomManager._local_player.controls_blocked) or _input_station != RoomManager.local_station_id:
			_input_station = RoomManager.local_station_id
			_cancel_mobile_input()
		RoomManager._local_player.controls_blocked = blocked
		var show_location: bool = (_fishing_panel._phase_mode == "idle" and not blocked) or RoomManager.local_station_id == 0
		_joystick.visible = not blocked
		if _location_pill.visible != show_location:
			_location_pill.visible = show_location
		if _solo_cup_widget != null and RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
			var hide_solo: bool = _fishing_panel._weigh_card.visible or (_tutorial_overlay != null and _tutorial_overlay.visible) or (_fishing_panel._phase_mode in ["biting", "fighting"])
			var target_vis: bool = (not hide_solo) and _ingame_hud_root.visible
			if _solo_cup_widget.visible != target_vis:
				_solo_cup_widget.visible = target_vis
	if _trophy_timer > 0.0:
		_trophy_timer -= delta
		if _trophy_timer <= 0.0 and _trophy_banner != null:
			_trophy_banner.visible = false

	var tourney_clock_owned: bool = (
		RoomManager.current_room_type == "tournament"
		and _tourney_ctrl_ref != null
		and (_tourney_ctrl_ref.remaining_seconds > 0 or _tourney_ctrl_ref.state == "ENDING")
	)
	if _ingame_hud_root.visible and not tourney_clock_owned:
		var previous := int(_session_clock_sec)
		_session_clock_sec = maxf(0.0, _session_clock_sec - delta)
		if previous != int(_session_clock_sec):
			_round_clock_lbl.text = _format_hms(int(_session_clock_sec))

	if _lobby_panel != null and _lobby_panel.visible and _event_countdown_sec > 0.0:
		var prev_sec := int(_event_countdown_sec)
		_event_countdown_sec = maxf(0.0, _event_countdown_sec - delta)
		if int(_event_countdown_sec) != prev_sec:
			_render_event_banner_text()
			if not _event_is_live and int(_event_countdown_sec) <= 300 and _event_reminded_key != ("soon:" + _event_title_str):
				_event_reminded_key = "soon:" + _event_title_str
				AudioManager.play_toa_announcement()
				_show_trophy_toast(LocalizationManager.t("event_reminder_soon", [_event_title_str]) if LocalizationManager != null else ("⏰ PENGINGAT TURNAMEN: %s dimulai < 5 menit!" % _event_title_str))

	if not _spectate_target_pid.is_empty():
		_update_spectator_camera(delta)

	if not _auto_online:
		return
	_auto_elapsed += delta
	if RoomManager.current_mode == RoomManager.GameMode.ONLINE_MULTIPLAYER and RoomManager._local_player != null:
		if not _auto_did_room_actions and _auto_elapsed > 1.0:
			_auto_did_room_actions = true
			if not _auto_time_of_day.is_empty():
				RoomManager.request_set_time_of_day(_auto_time_of_day)
			if _auto_kocok_lapak:
				RoomManager.request_draw_lapak()
			elif _auto_sit_station > 0:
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
				"shop":
					_drawer_modal.open_tab(2)
				"categories":
					_drawer_modal.open_categories_subtab()
				"fishdex":
					_drawer_modal.open_fishdex_subtab()
				"hall_of_fame":
					_drawer_modal._lb_submode = "hall_of_fame"
					_drawer_modal.open_tab(0)
				"patin_weighin", "bawal_weighin":
					var is_patin := (_auto_scene_preview == "patin_weighin")
					var demo_payload := {
						"player_id": AuthenticationManager.player_id,
						"display_name": AuthenticationManager.display_name,
						"species_id": "patin" if is_patin else "bawal",
						"species_name": "Patin Jambal Galatama" if is_patin else "Bawal Merah Monster",
						"size_tier": "babon",
						"weight_kg": 8.450 if is_patin else 6.820,
						"length_cm": 74.5 if is_patin else 53.2,
						"hook_location": "mouth",
						"hook_location_label": "Mulut Ikan (SAH)",
						"is_valid_catch": true,
						"is_babon": true,
						"has_jackpot_ribbon": not is_patin,
						"ribbon_bonus_gold": 0 if is_patin else 250,
						"gold_awarded": 460,
						"xp_awarded": 185,
						"referee_notes": "SAH MAKAN DI MULUT — Masuk klasemen resmi & dilepas kembali (Catch & Release)!",
					}
					if RoomManager._arena_node != null and RoomManager._arena_node.get("fish_visuals") != null:
						RoomManager._arena_node.fish_visuals.show_landed_fish_inspection(RoomManager._local_player.get_camera_3d(), demo_payload)
					if _fishing_panel != null:
						_fishing_panel._on_landing_completed(demo_payload)

		if _auto_sit_station == 0 and absf(_auto_walk_dir) > 0.01:
			var lp := RoomManager._local_player
			if _auto_walk_dir < 0.0 and lp.global_position.x <= -27.5:
				if lp.global_position.z < -13.6:
					lp.mobile_input_vector = Vector2(0.18, 1.0)
				else:
					lp.mobile_input_vector = Vector2.ZERO
			else:
				lp.mobile_input_vector = Vector2(_auto_walk_dir, 0.0)

	if not _auto_screenshot_path.is_empty() and _auto_scene_preview != "weighin" and not _auto_saved_shot and _auto_elapsed >= maxf(2.5, _auto_quit_after_sec - 0.5):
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
	AuthenticationManager.profile_updated.connect(func(_p: Dictionary):
		_refresh_telemetry_bar()
	)
	AuthenticationManager.account_deleted.connect(func():
		if RoomManager.current_mode == RoomManager.GameMode.ONLINE_MULTIPLAYER:
			RoomManager.leave_online_room()
		_drawer_modal.visible = false
		_ingame_hud_root.visible = false
		_fishing_panel.visible = false
		_lobby_panel.visible = false
		_auth_panel.visible = true
		_auth_status_lbl.text = LocalizationManager.t("auth_account_deleted") if LocalizationManager != null else "Akun berhasil dihapus permanen."
	)
	PlayerOnboarding.identity_changed.connect(_refresh_identity_labels)
	NetworkManager.socket_authenticated.connect(_on_ws_authenticated)
	NetworkManager.socket_disconnected.connect(_on_ws_disconnected)
	NetworkManager.protocol_error.connect(_on_protocol_error)
	NetworkManager.latency_updated.connect(_on_latency_updated)
	RoomManager.room_list_updated.connect(_on_room_list_updated)
	RoomManager.pond_rules_updated.connect(_on_pond_rules_updated)
	RoomManager.room_created.connect(_on_room_created)
	RoomManager.room_joined.connect(_on_room_joined)
	RoomManager.room_left.connect(_on_room_left)
	RoomManager.room_snapshot_applied.connect(_on_room_snapshot)
	RoomManager.station_occupancy_changed.connect(_on_stations_changed)
	RoomManager.lapak_lottery_drawn.connect(_on_lapak_lottery_drawn)
	RoomManager.pond_atmosphere_updated.connect(_on_pond_atmosphere_updated)
	RoomManager.room_status_message.connect(_set_status_banner)
	EconomyController.balances_updated.connect(_on_balances_updated)


func _build_ui() -> void:
	NetworkManager.message_received.connect(_show_final_scores)
	NetworkManager.message_received.connect(_on_pond_event_message)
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

	_duel_banner = preload("res://scripts/ui/DuelScoreBanner.gd").new()
	_ingame_hud_root.add_child(_duel_banner)
	_pond_event_banner = preload("res://scripts/ui/PondEventBanner.gd").new()
	_ingame_hud_root.add_child(_pond_event_banner)

	# Contextual Fishing & Fight Overlay + Scene A Racik Umpan Overlay
	_fishing_panel = FishingHUDPanelScript.new()
	_fishing_panel.visible = false
	add_child(_fishing_panel)

	_racik_overlay = RacikUmpanOverlayScript.new()
	_racik_overlay.visibility_changed.connect(func():
		if _racik_overlay.visible:
			_ingame_hud_root.visible = false
			_fishing_panel.visible = false
			if _trophy_banner != null:
				_trophy_banner.visible = false
		elif RoomManager.current_mode != RoomManager.GameMode.NONE:
			_ingame_hud_root.visible = true
			_fishing_panel.visible = (RoomManager.local_station_id > 0)
	)
	add_child(_racik_overlay)

	# Trophy / Babon Catch Toast Banner (strictly below top profile/currency bar Y=76..114 so it NEVER covers Gold/Tickets!)
	_trophy_banner = PanelContainer.new()
	_trophy_banner.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.16, 0.12, 0.04, 0.94), 18, Color(1.0, 0.82, 0.25, 0.9), 2))
	_trophy_banner.visible = false
	add_child(_trophy_banner)
	_trophy_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_trophy_banner.offset_left = -340
	_trophy_banner.offset_top = 76
	_trophy_banner.offset_right = 340
	_trophy_banner.offset_bottom = 114
	_trophy_lbl = Label.new()
	_trophy_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_trophy_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_trophy_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_trophy_lbl.add_theme_font_size_override("font_size", 16)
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
	acc_inv.text = LocalizationManager.t("ui_accept_inv") if LocalizationManager != null else "Masuk Undangan"
	acc_inv.pressed.connect(_accept_room_invite)
	inv_btns.add_child(acc_inv)
	_acc_inv_btn = acc_inv
	var dis_inv := Button.new()
	dis_inv.text = LocalizationManager.t("ui_dismiss_inv") if LocalizationManager != null else "Abaikan"
	dis_inv.pressed.connect(func(): _invite_banner.visible = false)
	inv_btns.add_child(dis_inv)
	_dis_inv_btn = dis_inv

	# Persistent Auto-Reconnect Status Banner (stays visible until socket recovers!)
	_reconnect_banner = PanelContainer.new()
	_reconnect_banner.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.32, 0.11, 0.09, 0.96), 16, Color(1.0, 0.45, 0.25, 0.92), 2))
	_reconnect_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_reconnect_banner.offset_left = -310
	_reconnect_banner.offset_top = 12
	_reconnect_banner.offset_right = 310
	_reconnect_banner.offset_bottom = 52
	_reconnect_banner.visible = false
	add_child(_reconnect_banner)
	_reconnect_lbl = Label.new()
	_reconnect_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reconnect_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_reconnect_lbl.add_theme_font_size_override("font_size", 13)
	_reconnect_lbl.modulate = Color(1.0, 0.92, 0.72)
	_reconnect_lbl.text = LocalizationManager.t("ui_reconnecting_banner") if LocalizationManager != null else "⚠ Koneksi terputus — menyambung ulang otomatis..."
	_reconnect_banner.add_child(_reconnect_lbl)

	# Spectator Camera Banner (Watch another real angler fight a Babon live!)
	_spectate_banner = PanelContainer.new()
	_spectate_banner.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.07, 0.15, 0.22, 0.94), 16, Color(0.42, 0.88, 1.0, 0.78), 2))
	_spectate_banner.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_spectate_banner.offset_left = -250
	_spectate_banner.offset_top = -126
	_spectate_banner.offset_right = 250
	_spectate_banner.offset_bottom = -80
	_spectate_banner.visible = false
	add_child(_spectate_banner)
	var sp_row := HBoxContainer.new()
	sp_row.add_theme_constant_override("separation", 10)
	_spectate_banner.add_child(sp_row)
	_spectate_lbl = Label.new()
	_spectate_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_spectate_lbl.add_theme_font_size_override("font_size", 13)
	_spectate_lbl.modulate = Color(0.84, 0.96, 1.0)
	sp_row.add_child(_spectate_lbl)
	_spectate_back_btn = Button.new()
	_spectate_back_btn.text = LocalizationManager.t("spec_back_btn") if LocalizationManager != null else "← Kembali ke Lapakku"
	_spectate_back_btn.pressed.connect(_stop_spectating)
	sp_row.add_child(_spectate_back_btn)

	# Smart Lapak Recommendation Banner (Shows who is sitting where + 1-Tap Sit at Recommended Lapak!)
	_lapak_rec_card = PanelContainer.new()
	_lapak_rec_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.06, 0.13, 0.19, 0.94), 16, Color(0.98, 0.80, 0.24, 0.82), 2))
	_lapak_rec_card.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_lapak_rec_card.offset_left = -335
	_lapak_rec_card.offset_top = 66
	_lapak_rec_card.offset_right = 335
	_lapak_rec_card.offset_bottom = 146
	_lapak_rec_card.visible = false
	add_child(_lapak_rec_card)
	var lr_row := HBoxContainer.new()
	lr_row.add_theme_constant_override("separation", 10)
	_lapak_rec_card.add_child(lr_row)
	var lr_v := VBoxContainer.new()
	lr_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lr_v.add_theme_constant_override("separation", 2)
	lr_row.add_child(lr_v)
	_lapak_rec_title_lbl = Label.new()
	_lapak_rec_title_lbl.add_theme_font_size_override("font_size", 13)
	_lapak_rec_title_lbl.modulate = Color(1.0, 0.88, 0.36)
	lr_v.add_child(_lapak_rec_title_lbl)
	_lapak_rec_desc_lbl = Label.new()
	_lapak_rec_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lapak_rec_desc_lbl.add_theme_font_size_override("font_size", 12)
	_lapak_rec_desc_lbl.modulate = Color(0.90, 0.96, 1.0)
	lr_v.add_child(_lapak_rec_desc_lbl)
	var lr_btns := VBoxContainer.new()
	lr_btns.add_theme_constant_override("separation", 4)
	lr_row.add_child(lr_btns)
	_lapak_rec_sit_btn = Button.new()
	_lapak_rec_sit_btn.custom_minimum_size = Vector2(154, 30)
	_lapak_rec_sit_btn.add_theme_font_size_override("font_size", 12)
	Art.primary(_lapak_rec_sit_btn)
	_lapak_rec_sit_btn.pressed.connect(func():
		AudioManager.play_ui_tap()
		_lapak_rec_card.visible = false
		RoomManager.request_sit_station(_lapak_rec_target_id)
	)
	lr_btns.add_child(_lapak_rec_sit_btn)
	_lapak_rec_map_btn = Button.new()
	_lapak_rec_map_btn.custom_minimum_size = Vector2(154, 26)
	_lapak_rec_map_btn.add_theme_font_size_override("font_size", 11)
	_lapak_rec_map_btn.pressed.connect(_open_lapak_map_modal)
	lr_btns.add_child(_lapak_rec_map_btn)

	# Interactive 50-Lapak Pond Map Modal (#1-#25 North Bank, #26-#50 South Bank)
	_lapak_map_modal = PanelContainer.new()
	_lapak_map_modal.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.05, 0.09, 0.14, 0.96), 18, Color(0.98, 0.80, 0.26, 0.78), 2))
	_lapak_map_modal.set_anchors_preset(Control.PRESET_CENTER)
	_lapak_map_modal.offset_left = -430
	_lapak_map_modal.offset_top = -235
	_lapak_map_modal.offset_right = 430
	_lapak_map_modal.offset_bottom = 235
	_lapak_map_modal.visible = false
	add_child(_lapak_map_modal)
	var lm_v := VBoxContainer.new()
	lm_v.add_theme_constant_override("separation", 8)
	_lapak_map_modal.add_child(lm_v)
	var lm_hdr := HBoxContainer.new()
	lm_v.add_child(lm_hdr)
	_lapak_map_title_lbl = Label.new()
	_lapak_map_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lapak_map_title_lbl.add_theme_font_size_override("font_size", 14)
	_lapak_map_title_lbl.modulate = Color(1.0, 0.90, 0.44)
	lm_hdr.add_child(_lapak_map_title_lbl)
	var lm_cls := Button.new()
	lm_cls.text = "✕"
	lm_cls.custom_minimum_size = Vector2(36, 30)
	lm_cls.pressed.connect(func(): _lapak_map_modal.visible = false)
	lm_hdr.add_child(lm_cls)
	var lm_scroll := ScrollContainer.new()
	lm_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lm_v.add_child(lm_scroll)
	var lm_inner := VBoxContainer.new()
	lm_inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lm_inner.add_theme_constant_override("separation", 8)
	lm_scroll.add_child(lm_inner)
	_lapak_map_north_lbl = Label.new()
	_lapak_map_north_lbl.add_theme_font_size_override("font_size", 12)
	_lapak_map_north_lbl.modulate = Color(0.54, 0.96, 0.76)
	_lapak_map_north_lbl.text = LocalizationManager.t("lapak_map_north") if LocalizationManager != null else "DERET UTARA — WILAYAH A (#1–#25)"
	lm_inner.add_child(_lapak_map_north_lbl)
	_lapak_map_grid_a = GridContainer.new()
	_lapak_map_grid_a.columns = 5
	_lapak_map_grid_a.add_theme_constant_override("h_separation", 6)
	_lapak_map_grid_a.add_theme_constant_override("v_separation", 6)
	lm_inner.add_child(_lapak_map_grid_a)
	_lapak_map_south_lbl = Label.new()
	_lapak_map_south_lbl.add_theme_font_size_override("font_size", 12)
	_lapak_map_south_lbl.modulate = Color(0.54, 0.84, 1.0)
	_lapak_map_south_lbl.text = LocalizationManager.t("lapak_map_south") if LocalizationManager != null else "DERET SELATAN — WILAYAH B (#26–#50)"
	lm_inner.add_child(_lapak_map_south_lbl)
	_lapak_map_grid_b = GridContainer.new()
	_lapak_map_grid_b.columns = 5
	_lapak_map_grid_b.add_theme_constant_override("h_separation", 6)
	_lapak_map_grid_b.add_theme_constant_override("v_separation", 6)
	lm_inner.add_child(_lapak_map_grid_b)

	# Drawer Modal & Pond Rules Modal (high z_index so it ALWAYS renders above Lobby, Auth & In-Game HUD!)
	_drawer_modal = SocialShopModalScript.new()
	_drawer_modal.z_index = 120
	_drawer_modal.set_anchors_preset(Control.PRESET_CENTER)
	_drawer_modal.offset_left = -450
	_drawer_modal.offset_top = -265
	_drawer_modal.offset_right = 450
	_drawer_modal.offset_bottom = 265
	_drawer_modal.visible = false
	_drawer_modal.visibility_changed.connect(func():
		if _drawer_modal.visible and _fishing_panel != null and _fishing_panel.has_method("_dismiss_weigh_card"):
			_fishing_panel._dismiss_weigh_card()
	)
	add_child(_drawer_modal)

	_tutorial_overlay = TutorialOverlayScript.new()
	add_child(_tutorial_overlay)

	_solo_cup_widget = SoloCupWidgetScript.new()
	_ingame_hud_root.add_child(_solo_cup_widget)

	_npc_interactor = VenueNpcInteractorScript.new()
	_npc_interactor.open_shop_requested.connect(func(): _drawer_modal.open_tab(2))
	_npc_interactor.open_fishdex_requested.connect(func(): _drawer_modal.open_fishdex_subtab())
	_npc_interactor.open_leaderboard_requested.connect(func(): _drawer_modal.open_tab(0))
	_npc_interactor.start_solo_cup_requested.connect(func():
		if _solo_cup_widget != null:
			_solo_cup_widget.start_cup()
	)
	_ingame_hud_root.add_child(_npc_interactor)

	_build_pond_rules_settings_modal()
	_build_auth_and_lobby_panels()
	if LocalizationManager != null:
		LocalizationManager.language_changed.connect(func(_l): _apply_localized_ui_texts())
		_apply_localized_ui_texts()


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

	# 2. Three Currency Pills (Gold, Diamond, Ticket) with "+" tap action + Live Pond Weather Pill
	_gold_lbl = _create_currency_pill(bar, "gold", "500", func(): _drawer_modal.open_tab(2))
	_diamond_lbl = _create_currency_pill(bar, "diamond", "0", func(): _drawer_modal.open_tab(2))
	_ticket_lbl = _create_currency_pill(bar, "ticket", "3", func(): _drawer_modal.open_tab(2))

	var weather_pill := PanelContainer.new()
	var wsb := Widgets.make_glass_pill(Color(0.06, 0.10, 0.15, 0.84), 20)
	wsb.content_margin_top = 5
	wsb.content_margin_bottom = 5
	weather_pill.add_theme_stylebox_override("panel", wsb)
	weather_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(weather_pill)
	var wrow := HBoxContainer.new()
	wrow.add_theme_constant_override("separation", 6)
	weather_pill.add_child(wrow)
	_weather_icon = Widgets.VectorIcon.new("weather_sun", Vector2(18, 18))
	wrow.add_child(_weather_icon)
	_weather_lbl = Label.new()
	_weather_lbl.add_theme_font_size_override("font_size", 12)
	_weather_lbl.modulate = Color(0.92, 0.96, 1.0)
	_weather_lbl.text = "Cerah 30°C"
	wrow.add_child(_weather_lbl)

	var time_pill := PanelContainer.new()
	var tsb := Widgets.make_glass_pill(Color(0.06, 0.11, 0.17, 0.86), 20, Color(0.96, 0.82, 0.30, 0.36), 1)
	tsb.content_margin_top = 4
	tsb.content_margin_bottom = 4
	tsb.content_margin_left = 10
	tsb.content_margin_right = 10
	time_pill.add_theme_stylebox_override("panel", tsb)
	time_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(time_pill)
	var trow := HBoxContainer.new()
	trow.add_theme_constant_override("separation", 6)
	time_pill.add_child(trow)
	_time_icon = Widgets.VectorIcon.new("weather_sun", Vector2(16, 16))
	trow.add_child(_time_icon)
	_time_btn = Button.new()
	_time_btn.flat = true
	_time_btn.add_theme_font_size_override("font_size", 12)
	_time_btn.text = "Siang"
	_time_btn.tooltip_text = "Ganti Sesi Waktu Kolam: Siang ☀ / Senja 🌅 / Malam Starlight 🌙"
	_time_btn.pressed.connect(func():
		AudioManager.play_ui_tap()
		RoomManager.request_set_time_of_day()
	)
	trow.add_child(_time_btn)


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
	h_btn.text = LocalizationManager.t("hud_standings_hdr") if LocalizationManager != null else "Klasemen sementara"
	_live_lb_hdr_btn = h_btn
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
		empty_l.text = LocalizationManager.t("hud_no_catches") if LocalizationManager != null else "Belum ada tangkapan sah"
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
		kg.text = LocalizationManager.format_weight_kg(w_val, false) if LocalizationManager != null else ("%.2f kg" % w_val).replace(".", ",")
		r.add_child(kg)


func _build_bottom_left_joystick_and_location() -> void:
	# Ergonomic Mobile Left-Thumb Safe-Zone (shifted comfortably inward & higher away from phone bezels!)
	_joystick = Widgets.GalatamaJoystick.new()
	_joystick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_joystick.offset_left = 76
	_joystick.offset_top = -250
	_joystick.offset_right = 222
	_joystick.offset_bottom = -108
	_joystick.vector_changed.connect(_on_virtual_joystick_changed)
	_ingame_hud_root.add_child(_joystick)

	# Sleek Location & Lapak Action Pill ("Kolam Utama / Lapak 23")
	var loc_pill := PanelContainer.new()
	_location_pill = loc_pill
	var sb := Widgets.make_glass_pill(Color(0.06, 0.09, 0.13, 0.86), 20)
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	loc_pill.add_theme_stylebox_override("panel", sb)
	loc_pill.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	loc_pill.offset_left = 42
	loc_pill.offset_top = -84
	loc_pill.offset_right = 502
	loc_pill.offset_bottom = -34
	_ingame_hud_root.add_child(loc_pill)

	var l_row := HBoxContainer.new()
	l_row.add_theme_constant_override("separation", 6)
	loc_pill.add_child(l_row)
	var pin_ic := Widgets.VectorIcon.new("pin", Vector2(20, 22))
	pin_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l_row.add_child(pin_ic)

	var lv := VBoxContainer.new()
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.add_theme_constant_override("separation", 0)
	l_row.add_child(lv)

	_loc_pond_lbl = Label.new()
	_loc_pond_lbl.add_theme_font_size_override("font_size", 16)
	_loc_pond_lbl.modulate = Color(0.78, 0.86, 0.94)
	_loc_pond_lbl.text = "Kolam Utama"
	lv.add_child(_loc_pond_lbl)

	_loc_lapak_lbl = Label.new()
	_loc_lapak_lbl.add_theme_font_size_override("font_size", 16)
	_loc_lapak_lbl.text = "Selasar [Duduk]"
	lv.add_child(_loc_lapak_lbl)

	_kocok_btn = Button.new()
	_kocok_btn.text = "🎲 Kocok"
	_kocok_btn.tooltip_text = "Undian Nomor Lapak Resmi Panitia Galatama (#1–#50)"
	_kocok_btn.custom_minimum_size = Vector2(86, 46)
	_kocok_btn.add_theme_font_size_override("font_size", 16)
	_kocok_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.16, 0.24, 0.14, 0.90), 14, Color(0.98, 0.82, 0.28, 0.65), 1))
	_kocok_btn.pressed.connect(func(): RoomManager.request_draw_lapak())
	l_row.add_child(_kocok_btn)

	_lapak_pick_btn = Button.new()
	_lapak_pick_btn.text = "Peta"
	_lapak_pick_btn.tooltip_text = "Peta Lapak (#1–#50) & Rekomendasi Pemain"
	_lapak_pick_btn.custom_minimum_size = Vector2(60, 46)
	_lapak_pick_btn.add_theme_font_size_override("font_size", 15)
	_lapak_pick_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.10, 0.22, 0.30, 0.90), 14, Color(0.45, 0.86, 1.0, 0.65), 1))
	_lapak_pick_btn.pressed.connect(_open_lapak_map_modal)
	l_row.add_child(_lapak_pick_btn)

	_sit_tap = Button.new()
	_sit_tap.text = "Duduk"
	_sit_tap.tooltip_text = "Duduk / Berdiri dari Lapak [E]"
	_sit_tap.custom_minimum_size = Vector2(104, 46)
	_sit_tap.add_theme_font_size_override("font_size", 16)
	_sit_tap.pressed.connect(_on_station_btn_pressed)
	l_row.add_child(_sit_tap)


func _on_virtual_joystick_changed(vec: Vector2) -> void:
	if _fishing_panel != null:
		_fishing_panel.stick = vec if RoomManager.local_station_id > 0 else Vector2.ZERO
	if RoomManager._local_player != null:
		RoomManager._local_player.mobile_input_vector = vec if RoomManager.local_station_id == 0 else Vector2.ZERO


func _build_right_edge_social_buttons() -> void:
	var chat_b := Widgets.CircularActionButton.new("chat", "", Vector2(52, 52), false)
	chat_b.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	chat_b.offset_left = -68
	chat_b.offset_top = -62
	chat_b.offset_right = -16
	chat_b.offset_bottom = -10
	chat_b.pressed.connect(func():
		_unread_chat_count = 0
		_refresh_chat_badge()
		_drawer_modal.open_tab(1)
	)
	_ingame_hud_root.add_child(chat_b)

	_hud_chat_badge_pill = PanelContainer.new()
	_hud_chat_badge_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_chat_badge_pill.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.92, 0.18, 0.18, 0.96), 10, Color(1.0, 0.82, 0.82, 0.8), 1))
	_hud_chat_badge_pill.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_hud_chat_badge_pill.offset_left = -30
	_hud_chat_badge_pill.offset_top = -66
	_hud_chat_badge_pill.offset_right = -10
	_hud_chat_badge_pill.offset_bottom = -46
	_hud_chat_badge_pill.visible = false
	_ingame_hud_root.add_child(_hud_chat_badge_pill)
	_hud_chat_badge_lbl = Label.new()
	_hud_chat_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_chat_badge_lbl.add_theme_font_size_override("font_size", 10)
	_hud_chat_badge_lbl.text = "1"
	_hud_chat_badge_pill.add_child(_hud_chat_badge_lbl)

	var emo_b := Widgets.CircularActionButton.new("emote", "", Vector2(52, 52), false)
	emo_b.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	emo_b.offset_left = -68
	emo_b.offset_top = 4
	emo_b.offset_right = -16
	emo_b.offset_bottom = 56
	emo_b.pressed.connect(func(): _emote_popup.visible = not _emote_popup.visible)
	_ingame_hud_root.add_child(emo_b)

	var spec_b := Button.new()
	spec_b.text = "◎"
	spec_b.add_theme_font_size_override("font_size", 20)
	spec_b.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.08, 0.14, 0.20, 0.90), 26, Color(0.45, 0.88, 1.0, 0.65), 2))
	spec_b.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	spec_b.offset_left = -68
	spec_b.offset_top = 66
	spec_b.offset_right = -16
	spec_b.offset_bottom = 118
	spec_b.pressed.connect(_cycle_spectator_target)
	_ingame_hud_root.add_child(spec_b)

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
	for pair in [["emo_wave", "wave"], ["emo_cheer", "cheer"], ["emo_trophy", "trophy"], ["emo_laugh", "laugh"]]:
		var eb := Button.new()
		var ekey: String = pair[0]
		eb.text = LocalizationManager.t(ekey) if LocalizationManager != null else ekey
		eb.add_theme_font_size_override("font_size", 12)
		var eid: String = pair[1]
		eb.pressed.connect(func():
			_emote_popup.visible = false
			if RoomManager._local_player != null:
				RoomManager._local_player.trigger_emote(eid)
		)
		eg.add_child(eb)
		_emote_buttons[ekey] = eb


func _add_control_slider(box: VBoxContainer, title_key: String, fallback: String, low: float, high: float, value: float, change: Callable) -> void:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 17)
	var title := LocalizationManager.t(title_key) if LocalizationManager != null else fallback
	label.text = "%s   %d%%" % [title, roundi(value * 100)]
	box.add_child(label)
	var slider := HSlider.new()
	slider.custom_minimum_size = Vector2(140, 44)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.min_value = low
	slider.max_value = high
	slider.step = 0.05
	slider.value = value
	slider.drag_started.connect(func(): slider.set_meta("dragging", true))
	slider.value_changed.connect(func(v: float):
		var cur_t := LocalizationManager.t(title_key) if LocalizationManager != null else fallback
		label.text = "%s   %d%%" % [cur_t, roundi(v * 100)]
		if not slider.get_meta("dragging", false):
			change.call(v)
	)
	slider.drag_ended.connect(func(changed: bool):
		slider.set_meta("dragging", false)
		if changed:
			change.call(slider.value)
	)
	box.add_child(slider)
	_ctrl_slider_rows.append({"label": label, "slider": slider, "key": title_key, "fallback": fallback})


func _build_mobile_controls(cols: HBoxContainer) -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color("#112933"), 16, Color("#37655e"), 1))
	cols.add_child(card)
	var m_scroll := ScrollContainer.new()
	m_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	m_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	m_scroll.scroll_deadzone = 12
	card.add_child(m_scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_theme_constant_override("separation", 8)
	m_scroll.add_child(box)
	var motion := MotionFishingController
	_add_control_slider(box, "set_cam_sens", "Sensitivitas kamera", 0.35, 2.0, GraphicsSettingsManager.camera_sensitivity, GraphicsSettingsManager.set_camera_sensitivity)
	_add_control_slider(box, "set_haptic_str", "Kekuatan getar", 0.0, 1.0, HapticManager.intensity, func(v):
		HapticManager.set_intensity(v)
		HapticManager.play_test_pulse()
	)
	_motion_strike_btn = CheckButton.new()
	_motion_strike_btn.text = LocalizationManager.t("set_motion_strike") if LocalizationManager != null else "Sentak dengan HP"
	_motion_strike_btn.custom_minimum_size.y = 52
	_motion_strike_btn.add_theme_font_size_override("font_size", 18)
	_motion_strike_btn.button_pressed = motion.enabled
	_motion_strike_btn.toggled.connect(func(active): motion.configure(active, motion.sensitivity))
	box.add_child(_motion_strike_btn)
	_colorblind_btn = CheckButton.new()
	_colorblind_btn.text = LocalizationManager.t("set_colorblind") if LocalizationManager != null else "Mode Ramah Buta Warna"
	_colorblind_btn.custom_minimum_size.y = 48
	_colorblind_btn.add_theme_font_size_override("font_size", 16)
	_colorblind_btn.button_pressed = GraphicsSettingsManager.colorblind_mode
	_colorblind_btn.toggled.connect(func(active): GraphicsSettingsManager.set_colorblind_mode(active))
	box.add_child(_colorblind_btn)
	_add_control_slider(box, "set_ui_text_scale", "Skala ukuran teks UI", 0.85, 1.30, GraphicsSettingsManager.ui_text_scale, func(v):
		GraphicsSettingsManager.set_ui_text_scale(v)
	)
	_gamepad_status_lbl = Label.new()
	_gamepad_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gamepad_status_lbl.add_theme_font_size_override("font_size", 13)
	_gamepad_status_lbl.modulate = Color("#ffe599")
	box.add_child(_gamepad_status_lbl)
	_refresh_gamepad_status_label()
	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)
	if not GraphicsSettingsManager.ui_text_scale_changed.is_connected(_apply_ui_text_scale):
		GraphicsSettingsManager.ui_text_scale_changed.connect(_apply_ui_text_scale)
	_add_control_slider(box, "set_motion_sens", "Sensitivitas gerak", 0.55, 1.8, motion.sensitivity, func(v): motion.configure(motion.enabled, v))
	_motion_cal_btn = Button.new()
	_motion_cal_btn.text = LocalizationManager.t("set_motion_cal") if LocalizationManager != null else "Kalibrasi ulang"
	_motion_cal_btn.custom_minimum_size.y = 50
	_motion_cal_btn.pressed.connect(func():
		motion.calibrate()
		_close_rules_modal()
		_show_trophy_toast(LocalizationManager.t("set_motion_toast") if LocalizationManager != null else "Tahan HP stabil sebentar setelah melempar.")
	)
	box.add_child(_motion_cal_btn)
	_motion_hint_lbl = Label.new()
	_motion_hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_motion_hint_lbl.add_theme_font_size_override("font_size", 16)
	_motion_hint_lbl.modulate = Color("#abedda")
	var no_sensor := Input.get_accelerometer().is_zero_approx()
	_motion_hint_lbl.text = (LocalizationManager.t("set_motion_hint_nosensor") if no_sensor else LocalizationManager.t("set_motion_hint_ok")) if LocalizationManager != null else ("Sensor belum terbaca. Gunakan tombol Sentak, Angkat Joran dan Gulung." if no_sensor else "Tahan HP stabil setelah melempar. Saat disambar, angkat sedikit. Turunkan untuk menggulung saat tali aman. Tombol tetap aktif.")
	box.add_child(_motion_hint_lbl)


func _build_pond_rules_settings_modal() -> void:
	_rules_backdrop = ColorRect.new()
	_rules_backdrop.z_index = 130
	_rules_backdrop.color = Color(0.02, 0.04, 0.07, 0.66)
	_rules_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rules_backdrop.visible = false
	_rules_backdrop.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_close_rules_modal()
	)
	add_child(_rules_backdrop)

	_rules_modal = PanelContainer.new()
	_rules_modal.z_index = 131
	_rules_modal.clip_contents = true
	var modal_sb := Widgets.make_glass_pill(Color(0.05, 0.09, 0.14, 0.97), 22, Color(0.98, 0.80, 0.25, 0.82), 2)
	modal_sb.content_margin_left = 20
	modal_sb.content_margin_right = 20
	modal_sb.content_margin_top = 16
	modal_sb.content_margin_bottom = 16
	_rules_modal.add_theme_stylebox_override("panel", modal_sb)
	_rules_modal.set_anchors_preset(Control.PRESET_CENTER)
	_rules_modal.visible = false
	add_child(_rules_modal)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 12)
	_rules_modal.add_child(rv)

	# Premium Modal Header Bar
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	rv.add_child(hdr)
	hdr.add_child(Widgets.VectorIcon.new("gear", Vector2(22, 22)))

	var title := Label.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	title.add_theme_font_size_override("font_size", 17)
	title.modulate = Color(1.0, 0.90, 0.48)
	title.text = "PENGATURAN & ATURAN KOLAM"
	hdr.add_child(title)
	_settings_title_lbl = title

	var badge_pill := PanelContainer.new()
	var bsb := Widgets.make_glass_pill(Color(0.10, 0.24, 0.28, 0.92), 12, Color(0.36, 0.90, 0.72, 0.65), 1)
	bsb.content_margin_left = 10
	bsb.content_margin_right = 10
	bsb.content_margin_top = 4
	bsb.content_margin_bottom = 4
	badge_pill.add_theme_stylebox_override("panel", bsb)
	hdr.add_child(badge_pill)
	_settings_mode_badge = Label.new()
	_settings_mode_badge.add_theme_font_size_override("font_size", 11)
	_settings_mode_badge.modulate = Color(0.68, 0.98, 0.84)
	_settings_mode_badge.text = "ONLINE"
	badge_pill.add_child(_settings_mode_badge)

	var cls_x := Button.new()
	cls_x.text = "✕"
	cls_x.custom_minimum_size = Vector2(54, 50)
	cls_x.add_theme_font_size_override("font_size", 15)
	cls_x.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.18, 0.12, 0.14, 0.92), 18, Color(0.95, 0.45, 0.45, 0.55), 1))
	cls_x.pressed.connect(func():
		AudioManager.play_ui_tap()
		_close_rules_modal()
	)
	hdr.add_child(cls_x)
	_settings_close_btn = cls_x

	# 2-Column Structured Premium Layout
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 14)
	rv.add_child(cols)

	# LEFT COLUMN: Audio Mixer + Graphics/Haptic/Language Cards
	var left_col := VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.size_flags_stretch_ratio = 1.02
	left_col.add_theme_constant_override("separation", 10)
	cols.add_child(left_col)

	var audio_card := PanelContainer.new()
	audio_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.13, 0.19, 0.92), 16, Color(0.65, 0.82, 0.96, 0.22), 1))
	left_col.add_child(audio_card)
	var av := VBoxContainer.new()
	av.add_theme_constant_override("separation", 8)
	audio_card.add_child(av)
	var ah := HBoxContainer.new()
	av.add_child(ah)
	var a_sec := Label.new()
	a_sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	a_sec.add_theme_font_size_override("font_size", 15)
	a_sec.modulate = Color(0.98, 0.84, 0.36)
	a_sec.text = "🔊 MIXER AUDIO"
	ah.add_child(a_sec)
	_settings_sec_labels["settings_sec_audio"] = a_sec

	var sfx_b := Button.new()
	sfx_b.custom_minimum_size = Vector2(108, 28)
	sfx_b.add_theme_font_size_override("font_size", 11)
	sfx_b.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.12, 0.22, 0.28, 0.94), 12, Color(0.98, 0.82, 0.28, 0.45), 1))
	sfx_b.pressed.connect(func():
		var muted := AudioManager.toggle_mute()
		_refresh_settings_button_texts()
		if not muted:
			AudioManager.play_ui_tap()
	)
	ah.add_child(sfx_b)
	_settings_sfx_btn = sfx_b

	for vspec in [
		["audio_music", AudioManager.music_volume, func(v: float): AudioManager.set_music_volume(v)],
		["audio_sfx", AudioManager.sfx_volume, func(v: float): AudioManager.set_sfx_volume(v)],
		["audio_ambience", AudioManager.ambience_volume, func(v: float): AudioManager.set_ambience_volume(v)],
	]:
		var vr := HBoxContainer.new()
		vr.add_theme_constant_override("separation", 8)
		av.add_child(vr)
		var vl := Label.new()
		vl.custom_minimum_size = Vector2(110, 0)
		vl.add_theme_font_size_override("font_size", 15)
		vl.modulate = Color(0.88, 0.94, 0.99)
		vl.text = LocalizationManager.t(String(vspec[0])) if LocalizationManager != null else String(vspec[0])
		vr.add_child(vl)
		_vol_labels[String(vspec[0])] = vl
		var sl := HSlider.new()
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.min_value = 0.0
		sl.max_value = 1.0
		sl.step = 0.05
		sl.value = float(vspec[1])
		vr.add_child(sl)
		var vp := Label.new()
		vp.custom_minimum_size = Vector2(40, 0)
		vp.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		vp.add_theme_font_size_override("font_size", 11)
		vp.modulate = Color(1.0, 0.88, 0.44)
		vp.text = "%d%%" % int(round(sl.value * 100.0))
		vr.add_child(vp)
		var cb: Callable = vspec[2]
		sl.value_changed.connect(func(nv: float):
			vp.text = "%d%%" % int(round(nv * 100.0))
			cb.call(nv)
		)

	var disp_card := PanelContainer.new()
	disp_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	disp_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.13, 0.19, 0.92), 16, Color(0.65, 0.82, 0.96, 0.22), 1))
	left_col.add_child(disp_card)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 8)
	disp_card.add_child(dv)
	var d_sec := Label.new()
	d_sec.add_theme_font_size_override("font_size", 15)
	d_sec.modulate = Color(0.98, 0.84, 0.36)
	d_sec.text = "🎨 GRAFIS, GETAR & BAHASA"
	dv.add_child(d_sec)
	_settings_sec_labels["settings_sec_display"] = d_sec

	var pref_grid := GridContainer.new()
	pref_grid.columns = 2
	pref_grid.add_theme_constant_override("h_separation", 8)
	pref_grid.add_theme_constant_override("v_separation", 8)
	dv.add_child(pref_grid)

	var gfx_b := Button.new()
	gfx_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gfx_b.custom_minimum_size = Vector2(0, 48)
	gfx_b.add_theme_font_size_override("font_size", 15)
	gfx_b.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.11, 0.18, 0.25, 0.94), 12, Color(0.55, 0.80, 0.95, 0.35), 1))
	gfx_b.pressed.connect(func():
		AudioManager.play_ui_tap()
		var next_p := (GraphicsSettingsManager.current_preset + 1) % 3
		GraphicsSettingsManager.apply_preset(next_p)
		_refresh_settings_button_texts()
	)
	pref_grid.add_child(gfx_b)
	_settings_gfx_btn = gfx_b

	var vib_b := Button.new()
	vib_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vib_b.custom_minimum_size = Vector2(0, 48)
	vib_b.add_theme_font_size_override("font_size", 15)
	vib_b.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.11, 0.18, 0.25, 0.94), 12, Color(0.55, 0.80, 0.95, 0.35), 1))
	vib_b.pressed.connect(func():
		var next_h := not HapticManager.haptics_enabled
		HapticManager.set_haptics_enabled(next_h)
		_refresh_settings_button_texts()
		if next_h:
			HapticManager.play_nibble()
	)
	pref_grid.add_child(vib_b)
	_settings_vib_btn = vib_b

	_settings_lang_btn = Button.new()
	_settings_lang_btn.custom_minimum_size = Vector2(0, 48)
	_settings_lang_btn.add_theme_font_size_override("font_size", 15)
	_settings_lang_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.12, 0.22, 0.28, 0.95), 12, Color(0.98, 0.80, 0.26, 0.55), 1))
	_settings_lang_btn.text = LocalizationManager.get_current_badge() if LocalizationManager != null else "ID"
	_settings_lang_btn.pressed.connect(func():
		AudioManager.play_ui_tap()
		if LocalizationManager != null:
			LocalizationManager.cycle_language()
	)
	dv.add_child(_settings_lang_btn)
	_build_mobile_controls(cols)

	# RIGHT COLUMN: Active Pond Rules Card + Quick Action Shortcuts
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_stretch_ratio = 1.0
	right_col.add_theme_constant_override("separation", 10)
	cols.add_child(right_col)

	var rules_card := PanelContainer.new()
	rules_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rules_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.13, 0.19, 0.92), 16, Color(0.98, 0.80, 0.26, 0.36), 1))
	right_col.add_child(rules_card)
	var rcv := VBoxContainer.new()
	rcv.add_theme_constant_override("separation", 6)
	rules_card.add_child(rcv)
	var r_sec := Label.new()
	r_sec.add_theme_font_size_override("font_size", 15)
	r_sec.modulate = Color(0.98, 0.84, 0.36)
	r_sec.text = "📜 ATURAN RESMI KOLAM AKTIF"
	rcv.add_child(r_sec)
	_settings_sec_labels["settings_sec_rules"] = r_sec

	var r_scroll := ScrollContainer.new()
	r_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	r_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rcv.add_child(r_scroll)
	_rules_modal_lbl = Label.new()
	_rules_modal_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rules_modal_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rules_modal_lbl.add_theme_font_size_override("font_size", 15)
	_rules_modal_lbl.modulate = Color(0.90, 0.95, 1.0)
	r_scroll.add_child(_rules_modal_lbl)

	var act_card := PanelContainer.new()
	act_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.13, 0.19, 0.92), 16, Color(0.65, 0.82, 0.96, 0.22), 1))
	right_col.add_child(act_card)
	var acv := VBoxContainer.new()
	acv.add_theme_constant_override("separation", 8)
	act_card.add_child(acv)
	var ac_sec := Label.new()
	ac_sec.add_theme_font_size_override("font_size", 15)
	ac_sec.modulate = Color(0.98, 0.84, 0.36)
	ac_sec.text = "⚡ PINTASAN CEPAT"
	acv.add_child(ac_sec)
	_settings_sec_labels["settings_sec_actions"] = ac_sec

	var act_grid := GridContainer.new()
	act_grid.columns = 2
	act_grid.add_theme_constant_override("h_separation", 8)
	act_grid.add_theme_constant_override("v_separation", 8)
	acv.add_child(act_grid)

	var shop_b := Button.new()
	shop_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_b.custom_minimum_size = Vector2(0, 48)
	shop_b.add_theme_font_size_override("font_size", 15)
	shop_b.text = "Toko Peralatan"
	Art.primary(shop_b)
	shop_b.pressed.connect(func(): AudioManager.play_ui_tap(); _close_rules_modal(); _drawer_modal.open_tab(2))
	act_grid.add_child(shop_b)
	_settings_shop_btn = shop_b

	var rec_b := Button.new()
	rec_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rec_b.custom_minimum_size = Vector2(0, 48)
	rec_b.add_theme_font_size_override("font_size", 15)
	rec_b.text = "🏆 Rekor & Misi"
	rec_b.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.11, 0.22, 0.28, 0.94), 12, Color(0.50, 0.85, 0.95, 0.42), 1))
	rec_b.pressed.connect(func(): AudioManager.play_ui_tap(); _close_rules_modal(); _drawer_modal.open_tab(4))
	act_grid.add_child(rec_b)
	_settings_rec_btn = rec_b

	var fg_b := Button.new()
	fg_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fg_b.custom_minimum_size = Vector2(0, 48)
	fg_b.add_theme_font_size_override("font_size", 15)
	fg_b.text = "📖 Panduan Ikan"
	fg_b.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.11, 0.22, 0.28, 0.94), 12, Color(0.50, 0.85, 0.95, 0.42), 1))
	fg_b.pressed.connect(func(): AudioManager.play_ui_tap(); _close_rules_modal(); _drawer_modal.open_tab(5))
	act_grid.add_child(fg_b)
	_settings_fishguide_btn = fg_b

	var soc_b := Button.new()
	soc_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	soc_b.custom_minimum_size = Vector2(0, 48)
	soc_b.add_theme_font_size_override("font_size", 15)
	soc_b.text = "Teman & Klan"
	soc_b.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.11, 0.18, 0.25, 0.94), 12, Color(0.55, 0.78, 0.92, 0.35), 1))
	soc_b.pressed.connect(func(): AudioManager.play_ui_tap(); _close_rules_modal(); _drawer_modal.open_tab(3))
	act_grid.add_child(soc_b)
	_settings_soc_btn = soc_b

	var guide_b := Button.new()
	guide_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	guide_b.custom_minimum_size = Vector2(0, 48)
	guide_b.add_theme_font_size_override("font_size", 15)
	guide_b.text = "Ulangi Tutorial"
	guide_b.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.11, 0.18, 0.25, 0.94), 12, Color(0.55, 0.78, 0.92, 0.35), 1))
	guide_b.pressed.connect(func():
		AudioManager.play_ui_tap()
		_close_rules_modal()
		if _tutorial_overlay != null:
			_tutorial_overlay.start_tutorial()
		if _fishing_panel != null and _fishing_panel.has_method("set_onboarding_enabled"):
			_fishing_panel.set_onboarding_enabled(true)
	)
	act_grid.add_child(guide_b)
	_settings_guide_btn = guide_b

	var leave_b := Button.new()
	leave_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	leave_b.custom_minimum_size = Vector2(0, 48)
	leave_b.add_theme_font_size_override("font_size", 15)
	leave_b.text = "Keluar Kolam"
	leave_b.modulate = Color(1.0, 0.72, 0.72)
	leave_b.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.26, 0.09, 0.11, 0.94), 12, Color(0.95, 0.35, 0.38, 0.65), 1))
	leave_b.pressed.connect(func(): AudioManager.play_ui_tap(); _close_rules_modal(); _on_leave_pressed())
	act_grid.add_child(leave_b)
	_settings_leave_btn = leave_b
	_refresh_settings_button_texts()


func _close_rules_modal() -> void:
	if _rules_modal != null:
		_rules_modal.visible = false
	if _rules_backdrop != null:
		_rules_backdrop.visible = false


func _open_rules_and_settings_modal() -> void:
	if _rules_modal != null and _rules_modal.visible:
		_close_rules_modal()
		return
	_rules_modal_lbl.text = _format_pond_rules_text(RoomManager.active_pond_rules)
	if _settings_mode_badge != null:
		var is_off: bool = (RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE)
		_settings_mode_badge.text = (LocalizationManager.t("badge_offline") if is_off else LocalizationManager.t("badge_online")) if LocalizationManager != null else ("LATIHAN OFFLINE" if is_off else "ONLINE REALTIME")
		_settings_mode_badge.modulate = Color(1.0, 0.86, 0.42) if is_off else Color(0.56, 0.98, 0.78)
	if _rules_backdrop != null:
		_rules_backdrop.visible = true
		move_child(_rules_backdrop, get_child_count() - 1)
	_rules_modal.visible = true
	move_child(_rules_modal, get_child_count() - 1)


func _on_pond_atmosphere_updated(conds: Dictionary, _clues: Array, aroma_sat: float) -> void:
	if _weather_lbl == null or _weather_icon == null:
		return
	var w: String = String(conds.get("weather", "clear"))
	var temp_c: int = int(round(float(conds.get("temperature_c", 30.0))))
	var sat_tag: String = (LocalizationManager.t("weather_sat") if LocalizationManager != null else " · Essen Jenuh") if aroma_sat > 0.58 else ""
	match w:
		"light_rain":
			_weather_icon.icon_kind = "weather_rain"
			var w_r := LocalizationManager.t("weather_rain") if LocalizationManager != null else "Hujan"
			_weather_lbl.text = "%s %d°C%s" % [w_r, temp_c, sat_tag]
		"overcast":
			_weather_icon.icon_kind = "weather_cloud"
			var w_c := LocalizationManager.t("weather_cloud") if LocalizationManager != null else "Mendung"
			_weather_lbl.text = "%s %d°C%s" % [w_c, temp_c, sat_tag]
		_:
			_weather_icon.icon_kind = "weather_sun"
			var w_s := LocalizationManager.t("weather_clear") if LocalizationManager != null else "Cerah"
			_weather_lbl.text = "%s %d°C%s" % [w_s, temp_c, sat_tag]
	_weather_icon.queue_redraw()
	var tod: String = String(conds.get("time_of_day", "day"))
	if _time_btn != null and _time_icon != null:
		if tod == "night":
			_time_icon.icon_kind = "moon"
			_time_btn.text = LocalizationManager.t("tod_night") if LocalizationManager != null else "Malam Starlight"
		elif tod == "dusk":
			_time_icon.icon_kind = "dusk"
			_time_btn.text = LocalizationManager.t("tod_dusk") if LocalizationManager != null else "Sore Senja"
		else:
			_time_icon.icon_kind = "weather_sun"
			_time_btn.text = LocalizationManager.t("tod_day") if LocalizationManager != null else "Siang"
		_time_icon.queue_redraw()


static func _format_pond_rules_text(r: Dictionary) -> String:
	var non_id: bool = (LocalizationManager != null and LocalizationManager.current_lang != "id")
	if non_id and LocalizationManager.has_method("translate_pond_rules_summary"):
		var tr_sum: String = LocalizationManager.translate_pond_rules_summary(r)
		if not tr_sum.is_empty():
			return tr_sum
	if r.is_empty():
		if non_id:
			return "OFFICIAL GALATAMA POND RULES\n\n• 1 active rod & barbless single hook required.\n• ONLY valid mouth-hooked fish count (foul-hook = 0 pts).\n• Mandatory Catch & Release after official digital weigh-in."
		return "ATURAN KOLAM\n\n• Gunakan satu joran dan kail tanpa kait balik.\n• Hanya kail di mulut ikan yang dihitung.\n• Lepaskan ikan setelah ditimbang."
	var lines: PackedStringArray = []
	var vname := String(r.get("venue_name", "Kolam Galatama"))
	var tech_raw: String = String(r.get("rig_technique", "Pelampung / Glosor"))
	var max_h: int = int(r.get("max_hooks_per_rig", 1))
	var max_t: float = float(r.get("max_line_tension_kg", 16.0))
	var babon_kg: float = float(r.get("babon_threshold_kg", 5.5))
	var jp_kg: float = float(r.get("jackpot_threshold_kg", 8.2))
	var jp_gold: int = int(r.get("jackpot_bonus_gold", 350))
	if non_id:
		var tech_en: String = String({"float_and_glosor": "Float / Bottom", "glosor_bottom_only": "Bottom Ledger Only", "float_pelampung_only": "Float Rig Only"}.get(tech_raw, "Float / Bottom"))
		lines.append("Venue: %s" % vname)
		lines.append("Rig: %s | Max Hooks: %d | Max Line: %.1f kg" % [tech_en, max_h, max_t])
		lines.append("Trophy Babon: >= %.1f kg | Jackpot: >= %.1f kg (+%d Gold)" % [babon_kg, jp_kg, jp_gold])
		lines.append("Weigh-In: Official Judge Digital Scale & Hook Location Check")
		lines.append("")
		lines.append("• 1 active rod & barbless hook only (no treble/barbed hooks).")
		var banned: Array = r.get("prohibited_ingredients", [])
		if not banned.is_empty():
			lines.append("• Prohibited bait ingredients at this venue: %s." % ", ".join(banned).replace("ing_", ""))
		lines.append("• MANDATORY MOUTH-HOOKED VALIDATION — Body/tail/fin foul-hooks score 0 pts.")
		lines.append("• Mandatory Catch & Release alive after weighing.")
		return "\n".join(lines)
	lines.append("Lokasi: %s" % vname)
	var tech_map := {
		"float_and_glosor": "Pelampung / Glosor",
		"glosor_bottom_only": "Khusus Glosor (Dasaran)",
		"float_pelampung_only": "Khusus Pelampung",
	}
	var tech_lbl: String = String(tech_map.get(tech_raw, tech_raw))
	lines.append("Teknik: %s | Maks Kail: %d | Batas Senar: %.1f kg" % [tech_lbl, max_h, max_t])
	lines.append("Syarat Indukan Babon: >= %.1f kg | Jackpot: >= %.1f kg (+%d Gold)" % [babon_kg, jp_kg, jp_gold])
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
	brand.add_theme_constant_override("separation", 4)
	auth_vbox.add_child(brand)
	var logo_tr := TextureRect.new()
	logo_tr.texture = preload("res://assets/branding/galatama_logo_emblem.png")
	logo_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo_tr.custom_minimum_size = Vector2(360, 148)
	logo_tr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	brand.add_child(logo_tr)
	_auth_subtitle_lbl = Art.heading(auth_vbox, "Pilih lapakmu. Buru babon!", 17, Color("#cde3d9"))

	_auth_id_lbl = Label.new()
	_auth_id_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_auth_id_lbl.add_theme_font_size_override("font_size", 13)
	_auth_id_lbl.modulate = Color("#ffd165")
	auth_vbox.add_child(_auth_id_lbl)

	_server_input = LineEdit.new()
	_server_input.text = NetworkManager.http_base_url
	_server_input.placeholder_text = "Server URL (https://31-56-43-121.sslip.io)"
	_server_input.visible = false

	_name_input = LineEdit.new()
	var saved_nm := AuthenticationManager.get_saved_display_name()
	PlayerOnboarding.load_profile()
	_name_input.text = saved_nm if not saved_nm.is_empty() else PlayerOnboarding.default_name()
	_name_input.placeholder_text = "Nama Pemancing (3-24 karakter)"
	auth_vbox.add_child(_name_input)

	var guest_btn := Button.new()
	guest_btn.custom_minimum_size = Vector2(0, 40)
	guest_btn.text = "Masuk sebagai tamu"
	guest_btn.pressed.connect(_on_guest_login_pressed)
	Art.primary(guest_btn)
	auth_vbox.add_child(guest_btn)
	_auth_guest_btn = guest_btn

	var g_btn := Button.new()
	g_btn.text = LocalizationManager.t("auth_google_btn")
	g_btn.pressed.connect(_on_google_login_pressed)
	g_btn.visible = not InventoryController.google_client.is_empty()
	InventoryController.mobile_changed.connect(func(): g_btn.visible = not InventoryController.google_client.is_empty())
	auth_vbox.add_child(g_btn)

	var practice_btn := Button.new()
	practice_btn.text = "Latihan tanpa internet"
	practice_btn.pressed.connect(_on_offline_practice_pressed)
	auth_vbox.add_child(practice_btn)
	_auth_practice_btn = practice_btn

	_lang_btn_auth = Button.new()
	_lang_btn_auth.text = "🌐 " + (LocalizationManager.get_current_badge() if LocalizationManager != null else "🇮🇩 ID")
	_lang_btn_auth.pressed.connect(func():
		AudioManager.play_ui_tap()
		if LocalizationManager != null:
			LocalizationManager.cycle_language()
	)
	auth_vbox.add_child(_lang_btn_auth)
	var links := HBoxContainer.new()
	links.alignment = BoxContainer.ALIGNMENT_CENTER
	auth_vbox.add_child(links)
	var policy := Button.new()
	policy.flat = true
	policy.text = LocalizationManager.t("privacy_delete")
	policy.pressed.connect(func(): OS.shell_open(NetworkManager.PRODUCTION_HTTP_URL + "/privacy"))
	links.add_child(policy)
	if OS.is_debug_build() and OS.get_name() != "Android":
		var more := Button.new()
		more.text = "Server QA"
		more.flat = true
		more.pressed.connect(func(): _server_input.visible = not _server_input.visible)
		links.add_child(more)
	auth_vbox.add_child(_server_input)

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
	_lobby_venue_photo = photo
	Art.shade(_lobby_panel, false)
	Art.shade(_lobby_panel, true)
	var title := Art.heading(_lobby_panel, PONDS[0][1], 33, Color.WHITE)
	_lobby_venue_title_lbl = title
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
	_lobby_venue_cards.clear()
	for i in PONDS.size():
		var card := Button.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.toggle_mode = true
		card.button_group = group
		card.button_pressed = i == 0
		strip.add_child(card)
		_lobby_venue_cards.append(card)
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
		var idx_v := i
		card.pressed.connect(func(): _select_lobby_venue(idx_v))

	var lob_top := PanelContainer.new()
	var ltop_sb := Widgets.make_glass_pill(Color(0.05, 0.09, 0.14, 0.90), 22, Color(0.95, 0.80, 0.25, 0.45), 1)
	ltop_sb.content_margin_left = 10
	ltop_sb.content_margin_right = 12
	lob_top.add_theme_stylebox_override("panel", ltop_sb)
	lob_top.position = Vector2(32, 20)
	_lobby_panel.add_child(lob_top)
	var lt_row := HBoxContainer.new()
	lt_row.add_theme_constant_override("separation", 8)
	lob_top.add_child(lt_row)
	lt_row.add_child(Widgets.AvatarBadge.new())
	lt_row.add_child(Widgets.VectorIcon.new("gold", Vector2(18, 18)))
	_lobby_gold_lbl = Label.new()
	_lobby_gold_lbl.add_theme_font_size_override("font_size", 14)
	_lobby_gold_lbl.text = "500"
	lt_row.add_child(_lobby_gold_lbl)
	lt_row.add_child(Widgets.VectorIcon.new("ticket", Vector2(18, 18)))
	_lobby_tix_lbl = Label.new()
	_lobby_tix_lbl.add_theme_font_size_override("font_size", 14)
	_lobby_tix_lbl.text = "3"
	lt_row.add_child(_lobby_tix_lbl)

	var lob_bag_btn := Button.new()
	lob_bag_btn.text = "Tas & Toko"
	lob_bag_btn.custom_minimum_size = Vector2(90, 34)
	lob_bag_btn.add_theme_font_size_override("font_size", 11)
	Art.primary(lob_bag_btn)
	lob_bag_btn.pressed.connect(func():
		AudioManager.play_ui_tap()
		_drawer_modal.open_tab(2)
	)
	lt_row.add_child(lob_bag_btn)
	_lobby_bag_btn = lob_bag_btn

	var lob_rec_btn := Button.new()
	lob_rec_btn.text = "Rekor"
	lob_rec_btn.custom_minimum_size = Vector2(68, 34)
	lob_rec_btn.add_theme_font_size_override("font_size", 11)
	lob_rec_btn.pressed.connect(func():
		AudioManager.play_ui_tap()
		_drawer_modal._lb_submode = "hall_of_fame"
		_drawer_modal.open_tab(0)
	)
	lt_row.add_child(lob_rec_btn)
	_lobby_rec_btn = lob_rec_btn

	var lob_quest_btn := Button.new()
	lob_quest_btn.text = "Misi"
	lob_quest_btn.custom_minimum_size = Vector2(58, 34)
	lob_quest_btn.add_theme_font_size_override("font_size", 11)
	lob_quest_btn.pressed.connect(func():
		AudioManager.play_ui_tap()
		_drawer_modal.open_tab(4)
	)
	lt_row.add_child(lob_quest_btn)
	_lobby_quest_btn = lob_quest_btn

	var lob_guide_btn := Button.new()
	lob_guide_btn.text = "Panduan"
	lob_guide_btn.custom_minimum_size = Vector2(68, 34)
	lob_guide_btn.add_theme_font_size_override("font_size", 11)
	lob_guide_btn.pressed.connect(func():
		AudioManager.play_ui_tap()
		_drawer_modal.open_tab(5)
	)
	lt_row.add_child(lob_guide_btn)
	_lobby_guide_btn = lob_guide_btn

	var lob_sched_btn := Button.new()
	lob_sched_btn.text = LocalizationManager.t("lobby_sched_btn") if LocalizationManager != null else "📅 Jadwal"
	lob_sched_btn.custom_minimum_size = Vector2(76, 34)
	lob_sched_btn.add_theme_font_size_override("font_size", 11)
	lob_sched_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.16, 0.14, 0.06, 0.92), 14, Color(0.98, 0.80, 0.25, 0.65), 1))
	lob_sched_btn.pressed.connect(func():
		AudioManager.play_ui_tap()
		_open_tournament_schedule_modal()
	)
	lt_row.add_child(lob_sched_btn)
	_lobby_sched_btn = lob_sched_btn

	# Sleek Luxury Glass Card on Right Side (Zero overlap with top-left bar!)
	var lob_card := PanelContainer.new()
	var lob_card_sb := Widgets.make_glass_pill(Color(0.04, 0.08, 0.13, 0.86), 20, Color(0.98, 0.80, 0.25, 0.42), 1)
	lob_card_sb.content_margin_left = 16
	lob_card_sb.content_margin_right = 16
	lob_card_sb.content_margin_top = 14
	lob_card_sb.content_margin_bottom = 14
	lob_card.add_theme_stylebox_override("panel", lob_card_sb)
	lob_card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	lob_card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	lob_card.offset_left = -504
	lob_card.offset_right = -32
	lob_card.offset_top = 18
	lob_card.offset_bottom = 508
	_lobby_panel.add_child(lob_card)

	var lob_v := VBoxContainer.new()
	lob_v.add_theme_constant_override("separation", 8)
	lob_card.add_child(lob_v)

	# Right Card Header: Heading (left) + Language Selector Pill (top-right, ZERO collision with Umum 50P!)
	var lob_hdr_row := HBoxContainer.new()
	lob_hdr_row.add_theme_constant_override("separation", 8)
	lob_v.add_child(lob_hdr_row)
	_lobby_heading_lbl = Art.heading(lob_hdr_row, "Pilih Sesi & Kolam", 26, Color.WHITE)
	_lobby_heading_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_lang_btn_lobby = Button.new()
	_lang_btn_lobby.custom_minimum_size = Vector2(64, 32)
	_lang_btn_lobby.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_lang_btn_lobby.add_theme_font_size_override("font_size", 11)
	_lang_btn_lobby.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.09, 0.16, 0.23, 0.94), 14, Color(0.65, 0.84, 0.98, 0.45), 1))
	_lang_btn_lobby.text = "🌐 " + (LocalizationManager.current_lang.to_upper() if LocalizationManager != null else "ID")
	_lang_btn_lobby.pressed.connect(func():
		AudioManager.play_ui_tap()
		if LocalizationManager != null:
			LocalizationManager.cycle_language()
	)
	lob_hdr_row.add_child(_lang_btn_lobby)

	# Sleek Segmented Mode Track + Mode Explanation Banner
	var mode_track := PanelContainer.new()
	var mt_sb := Widgets.make_glass_pill(Color(0.03, 0.06, 0.10, 0.92), 14, Color(0.55, 0.72, 0.88, 0.20), 1)
	mt_sb.content_margin_left = 4
	mt_sb.content_margin_right = 4
	mt_sb.content_margin_top = 4
	mt_sb.content_margin_bottom = 4
	mode_track.add_theme_stylebox_override("panel", mt_sb)
	lob_v.add_child(mode_track)
	var mode_pills_row := HFlowContainer.new()
	mode_pills_row.add_theme_constant_override("h_separation", 4)
	mode_pills_row.add_theme_constant_override("v_separation", 4)
	mode_track.add_child(mode_pills_row)
	var mode_defs := [
		["public", "Umum 50P", false],
		["tournament", "Turnamen", false],
		["bracket_tournament", "Kejuaraan", false],
		["duel_1v1", "Duel 1v1", false],
		["night_public", "Malam 🌙", true],
		["casual", "Santai", false],
		["private", "Privat", false],
	]

	var mode_desc_panel := PanelContainer.new()
	var md_sb := Widgets.make_glass_pill(Color(0.08, 0.16, 0.22, 0.90), 12, Color(0.98, 0.80, 0.28, 0.34), 1)
	md_sb.content_margin_left = 10
	md_sb.content_margin_right = 10
	md_sb.content_margin_top = 6
	md_sb.content_margin_bottom = 6
	mode_desc_panel.add_theme_stylebox_override("panel", md_sb)
	lob_v.add_child(mode_desc_panel)
	_lobby_mode_desc_lbl = Label.new()
	_lobby_mode_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lobby_mode_desc_lbl.add_theme_font_size_override("font_size", 11)
	_lobby_mode_desc_lbl.modulate = Color(0.92, 0.96, 1.0)
	mode_desc_panel.add_child(_lobby_mode_desc_lbl)

	# Pre-Join Active Pond Rules Box (Section 1 Mandatory Requirement!)
	var rules_preview_card := PanelContainer.new()
	rules_preview_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.07, 0.12, 0.17, 0.92), 14, Color(0.95, 0.80, 0.25, 0.38), 1))
	var details := ScrollContainer.new()
	details.custom_minimum_size.y = 108
	details.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lob_v.add_child(details)
	rules_preview_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_child(rules_preview_card)
	_lobby_rules_lbl = Label.new()
	_lobby_rules_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lobby_rules_lbl.add_theme_font_size_override("font_size", 13)
	_lobby_rules_lbl.modulate = Color(0.92, 0.96, 1.0)
	_lobby_rules_lbl.text = "Memuat peraturan resmi kolam..."
	rules_preview_card.add_child(_lobby_rules_lbl)

	_event_banner = PanelContainer.new()
	_event_banner.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.20, 0.14, 0.05, 0.94), 14, Color(0.98, 0.80, 0.28, 0.85), 2))
	_event_banner.visible = false
	lob_v.add_child(_event_banner)
	var ev_row := HBoxContainer.new()
	ev_row.add_theme_constant_override("separation", 8)
	_event_banner.add_child(ev_row)
	_event_banner_lbl = Label.new()
	_event_banner_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_event_banner_lbl.add_theme_font_size_override("font_size", 11)
	_event_banner_lbl.modulate = Color(1.0, 0.92, 0.56)
	_event_banner_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ev_row.add_child(_event_banner_lbl)
	_event_join_btn = Button.new()
	_event_join_btn.custom_minimum_size = Vector2(112, 34)
	_event_join_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_event_join_btn.add_theme_font_size_override("font_size", 12)
	_event_join_btn.text = LocalizationManager.t("event_join_btn") if LocalizationManager != null else "Gabung Event"
	Art.primary(_event_join_btn)
	_event_join_btn.pressed.connect(func():
		AudioManager.play_ui_tap()
		if not _event_is_live:
			var wait_hms := _format_hms(int(_event_countdown_sec))
			var msg_wait := LocalizationManager.t("event_not_started_fmt", [_event_title_str, wait_hms]) if LocalizationManager != null else ("⏰ %s belum dimulai — tunggu %s lagi (tiket aman)." % [_event_title_str, wait_hms])
			_show_trophy_toast(msg_wait)
			return
		if not _ensure_ticket_or_show_popup("tournament"):
			return
		_auto_draw_on_join = true
		RoomManager.join_quickplay(_event_pond_id, "tournament", _event_id)
	)
	ev_row.add_child(_event_join_btn)

	_busiest_btn = Button.new()
	_busiest_btn.clip_text = true
	_busiest_btn.custom_minimum_size = Vector2(0, 38)
	_busiest_btn.add_theme_font_size_override("font_size", 13)
	_busiest_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.11, 0.30, 0.24, 0.96), 14, Color(0.32, 0.92, 0.62, 0.85), 2))
	_busiest_btn.text = "🔥 Gabung Kolam Teramai · Cek Pemain Online..."
	_busiest_btn.pressed.connect(_on_join_busiest_pressed)
	lob_v.add_child(_busiest_btn)

	var cta_row := HBoxContainer.new()
	cta_row.add_theme_constant_override("separation", 8)
	lob_v.add_child(cta_row)

	var qp_btn := Button.new()
	qp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qp_btn.custom_minimum_size = Vector2(0, 40)
	qp_btn.text = "Setuju Aturan & Masuk"
	qp_btn.pressed.connect(func():
		_auto_draw_on_join = false
		_on_quickplay_pressed()
	)
	Art.primary(qp_btn)
	cta_row.add_child(qp_btn)
	_lobby_enter_btn = qp_btn

	var qp_kocok_btn := Button.new()
	qp_kocok_btn.custom_minimum_size = Vector2(158, 40)
	qp_kocok_btn.add_theme_font_size_override("font_size", 16)
	qp_kocok_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.14, 0.28, 0.20, 0.94), 14, Color(0.98, 0.82, 0.28, 0.78), 1))
	qp_kocok_btn.text = "🎲 Masuk + Kocok Lapak"
	qp_kocok_btn.pressed.connect(func():
		_auto_draw_on_join = true
		_on_quickplay_pressed()
	)
	cta_row.add_child(qp_kocok_btn)
	_lobby_draw_btn = qp_kocok_btn

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 8)
	lob_v.add_child(action_row)

	var create_btn := Button.new()
	create_btn.text = "Buat Ruangan Baru"
	create_btn.pressed.connect(_on_create_room_pressed)
	action_row.add_child(create_btn)
	_lobby_create_btn = create_btn

	var refresh_btn := Button.new()
	refresh_btn.text = "Segarkan Daftar"
	refresh_btn.pressed.connect(func(): RoomManager.fetch_public_rooms())
	_lobby_refresh_btn = refresh_btn
	var browse := Button.new()
	browse.text = "Daftar Ruangan Aktif"
	browse.toggle_mode = true
	browse.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	create_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_row.add_child(browse)
	_lobby_browse_btn = browse
	var extra := VBoxContainer.new()
	extra.add_theme_constant_override("separation", 8)
	lob_v.add_child(extra)
	extra.hide()

	for mdef in mode_defs:
		var mid: String = String(mdef[0])
		var mlbl: String = String(mdef[1])
		var is_night_m: bool = bool(mdef[2])
		var mb := Button.new()
		mb.text = mlbl
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mb.custom_minimum_size = Vector2(0, 34)
		mb.add_theme_font_size_override("font_size", 12)
		mb.pressed.connect(func():
			AudioManager.play_ui_tap()
			_selected_mode_id = "public" if mid == "night_public" else mid
			_prefer_night_session = is_night_m
			_style_lobby_mode_pills(mid)
			browse.button_pressed = (_selected_mode_id == "private")
		)
		mode_pills_row.add_child(mb)
		_mode_pill_buttons[mid] = mb
	_style_lobby_mode_pills("public")

	browse.toggled.connect(func(open):
		browse.text = (LocalizationManager.t("ui_browse_back") if open else LocalizationManager.t("lobby_browse_btn")) if LocalizationManager != null else ("← Kembali ke Aturan" if open else "Daftar Ruangan Aktif")
		extra.visible = open
		details.visible = not open
		cta_row.visible = not open
		if _busiest_btn != null:
			_busiest_btn.visible = not open
		if _event_banner != null and not _event_title_str.is_empty():
			_event_banner.visible = not open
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
	join_code_btn.text = "Gabung Kode"
	join_code_btn.pressed.connect(_on_join_code_pressed)
	priv_row.add_child(join_code_btn)
	_lobby_join_code_btn = join_code_btn

	extra.add_child(refresh_btn)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	extra.add_child(scroll)
	scroll.custom_minimum_size.y = 148
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

	_room_list_box = VBoxContainer.new()
	_room_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_list_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_room_list_box)

	_lobby_info_lbl = Label.new()
	_lobby_info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lobby_info_lbl.modulate = Color(0.75, 0.92, 0.85)
	lob_v.add_child(_lobby_info_lbl)


func _style_lobby_mode_pills(active_key: String) -> void:
	_lobby_active_mode_key = active_key
	for k in _mode_pill_buttons.keys():
		var b: Button = _mode_pill_buttons[k]
		var act: bool = (String(k) == active_key)
		if act:
			b.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.96, 0.76, 0.20, 0.98), 10, Color(1.0, 0.92, 0.56, 0.95), 1))
			b.add_theme_stylebox_override("hover", Widgets.make_glass_pill(Color(0.99, 0.82, 0.28, 1.0), 10, Color(1.0, 0.95, 0.65, 1.0), 1))
			b.add_theme_color_override("font_color", Color(0.06, 0.09, 0.12))
			b.add_theme_color_override("font_hover_color", Color(0.04, 0.06, 0.09))
		else:
			b.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.07, 0.11, 0.16, 0.88), 10, Color(0.60, 0.76, 0.88, 0.14), 1))
			b.add_theme_stylebox_override("hover", Widgets.make_glass_pill(Color(0.11, 0.18, 0.25, 0.92), 10, Color(0.85, 0.90, 0.98, 0.30), 1))
			b.add_theme_color_override("font_color", Color(0.84, 0.91, 0.98))
			b.add_theme_color_override("font_hover_color", Color.WHITE)
	_refresh_lobby_mode_desc()


func _refresh_lobby_mode_desc() -> void:
	if _lobby_mode_desc_lbl == null:
		return
	var kmap := {
		"public": "mode_desc_public",
		"tournament": "mode_desc_tournament",
		"bracket_tournament": "mode_bracket_desc",
		"duel_1v1": "mode_desc_duel",
		"night_public": "mode_desc_night",
		"casual": "mode_desc_casual",
		"private": "mode_desc_private",
	}
	var lkey: String = String(kmap.get(_lobby_active_mode_key, "mode_desc_public"))
	_lobby_mode_desc_lbl.text = LocalizationManager.t(lkey) if LocalizationManager != null else lkey


func _select_lobby_venue(idx: int) -> void:
	var clamped := clampi(idx, 0, PONDS.size() - 1)
	_venue_index = clamped
	for ci in range(_lobby_venue_cards.size()):
		if is_instance_valid(_lobby_venue_cards[ci]):
			_lobby_venue_cards[ci].set_pressed_no_signal(ci == clamped)
	if _lobby_venue_title_lbl != null:
		_lobby_venue_title_lbl.text = LocalizationManager.translate_pond_name(PONDS[clamped][0], PONDS[clamped][1]) if (LocalizationManager != null and LocalizationManager.has_method("translate_pond_name")) else PONDS[clamped][1]
		_lobby_venue_title_lbl.reset_size()
	if _lobby_venue_photo != null:
		_lobby_venue_photo.texture = Art.venue(clamped)
		_lobby_venue_photo.modulate = Color("#999999")
		_lobby_venue_photo.create_tween().tween_property(_lobby_venue_photo, "modulate", Color.WHITE, 0.24)
	_refresh_lobby_pond_rules_preview()


func _selected_pond_id() -> String:
	return PONDS[_venue_index][0]


func _selected_room_type() -> String:
	return _selected_mode_id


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
	_auth_status_lbl.text = LocalizationManager.t("ui_connecting") if LocalizationManager != null else "Menghubungkan ke kolam…"
	AuthenticationManager.login_as_guest(_name_input.text)


func _on_google_login_pressed() -> void:
	InventoryController.google_sign_in(false, _name_input.text)


func _on_offline_practice_pressed() -> void:
	_auth_panel.visible = false
	_lobby_panel.visible = false
	_ingame_hud_root.visible = true
	AudioManager.set_lobby_bgm_active(false)
	AudioManager.play_toa_announcement("session_start")
	AudioManager.set_pond_ambience_active(true)
	RoomManager.start_singleplayer_practice()
	_refresh_telemetry_bar()
	if _tutorial_overlay != null:
		_tutorial_overlay.maybe_start_for_new_player()


func _apply_localized_ui_texts() -> void:
	if LocalizationManager == null:
		return
	var badge := LocalizationManager.get_current_badge()
	if _lang_btn_auth != null:
		_lang_btn_auth.text = badge
	if _lang_btn_lobby != null:
		_lang_btn_lobby.text = "🌐 " + LocalizationManager.current_lang.to_upper()
	if _settings_lang_btn != null:
		_settings_lang_btn.text = LocalizationManager.t("settings_lang") + ": " + badge
	if _auth_subtitle_lbl != null:
		_auth_subtitle_lbl.text = LocalizationManager.t("auth_subtitle")
	if _name_input != null:
		_name_input.placeholder_text = LocalizationManager.t("auth_name_ph")
	if _auth_guest_btn != null:
		_auth_guest_btn.text = LocalizationManager.t("auth_guest_btn")
	if _auth_practice_btn != null:
		_auth_practice_btn.text = LocalizationManager.t("auth_offline_btn")
	if _lobby_heading_lbl != null:
		_lobby_heading_lbl.text = LocalizationManager.t("lobby_heading")
	if _lobby_venue_title_lbl != null and _venue_index >= 0 and _venue_index < PONDS.size():
		_lobby_venue_title_lbl.text = LocalizationManager.translate_pond_name(PONDS[_venue_index][0], PONDS[_venue_index][1])
		_lobby_venue_title_lbl.reset_size()
	if _lobby_bag_btn != null:
		_lobby_bag_btn.text = LocalizationManager.t("lobby_bag_btn")
	if _lobby_rec_btn != null:
		_lobby_rec_btn.text = LocalizationManager.t("lobby_rec_btn")
	if _lobby_quest_btn != null:
		_lobby_quest_btn.text = LocalizationManager.t("lobby_quest_btn")
	if _lobby_guide_btn != null:
		_lobby_guide_btn.text = LocalizationManager.t("lobby_guide_btn")
	if _lobby_sched_btn != null:
		_lobby_sched_btn.text = LocalizationManager.t("lobby_sched_btn")
	if _lobby_enter_btn != null:
		_lobby_enter_btn.text = LocalizationManager.t("lobby_enter_btn")
	if _lobby_draw_btn != null:
		_lobby_draw_btn.text = LocalizationManager.t("lobby_draw_btn")
	if _lobby_create_btn != null:
		_lobby_create_btn.text = LocalizationManager.t("lobby_create_btn")
	if _lobby_browse_btn != null:
		_lobby_browse_btn.text = LocalizationManager.t("lobby_back_rules") if _lobby_browse_btn.button_pressed else LocalizationManager.t("lobby_browse_btn")
	if _lobby_refresh_btn != null:
		_lobby_refresh_btn.text = LocalizationManager.t("lobby_refresh_btn")
	if _lobby_join_code_btn != null:
		_lobby_join_code_btn.text = LocalizationManager.t("lobby_join_code_btn")
	if _invite_code_input != null:
		_invite_code_input.placeholder_text = LocalizationManager.t("lobby_code_ph")
	if _password_input != null:
		_password_input.placeholder_text = LocalizationManager.t("lobby_pw_ph")
	if _settings_title_lbl != null:
		_settings_title_lbl.text = LocalizationManager.t("settings_title")
	if _settings_leave_btn != null:
		_settings_leave_btn.text = LocalizationManager.t("settings_leave")
	if _settings_close_btn != null:
		_settings_close_btn.text = "✕"
		_settings_close_btn.tooltip_text = LocalizationManager.t("settings_close")
	_refresh_settings_button_texts()
	_refresh_quest_badge()
	var mkeys := {"public": "mode_public", "tournament": "mode_tournament", "bracket_tournament": "mode_bracket", "duel_1v1": "mode_duel", "night_public": "mode_night", "casual": "mode_casual", "private": "mode_private"}
	for mk in mkeys.keys():
		if _mode_pill_buttons.has(mk):
			(_mode_pill_buttons[mk] as Button).text = LocalizationManager.t(mkeys[mk])
	if _live_lb_hdr_btn != null:
		_live_lb_hdr_btn.text = LocalizationManager.t("hud_standings_hdr")
	if _kocok_btn != null:
		_kocok_btn.text = LocalizationManager.t("hud_draw_short")
		_kocok_btn.tooltip_text = LocalizationManager.t("hud_tip_draw")
	if _lapak_pick_btn != null:
		_lapak_pick_btn.text = LocalizationManager.t("hud_map_btn")
		_lapak_pick_btn.tooltip_text = LocalizationManager.t("hud_tip_map")
	if _sit_tap != null:
		_sit_tap.tooltip_text = LocalizationManager.t("hud_tip_sit")
	if _time_btn != null:
		_time_btn.tooltip_text = LocalizationManager.t("hud_tip_time")
	if _event_join_btn != null:
		_event_join_btn.text = LocalizationManager.t("event_join_btn")
	if _acc_inv_btn != null:
		_acc_inv_btn.text = LocalizationManager.t("ui_accept_inv")
	if _dis_inv_btn != null:
		_dis_inv_btn.text = LocalizationManager.t("ui_dismiss_inv")
	if _reconnect_lbl != null:
		_reconnect_lbl.text = LocalizationManager.t("ui_reconnecting_banner")
	if _spectate_back_btn != null:
		_spectate_back_btn.text = LocalizationManager.t("spec_back_btn")
	if _lapak_map_north_lbl != null:
		_lapak_map_north_lbl.text = LocalizationManager.t("lapak_map_north")
	if _lapak_map_south_lbl != null:
		_lapak_map_south_lbl.text = LocalizationManager.t("lapak_map_south")
	for row in _ctrl_slider_rows:
		var lbl: Label = row["label"]
		var sl: HSlider = row["slider"]
		if is_instance_valid(lbl) and is_instance_valid(sl):
			lbl.text = "%s   %d%%" % [LocalizationManager.t(String(row["key"])), roundi(sl.value * 100)]
	if _motion_strike_btn != null:
		_motion_strike_btn.text = LocalizationManager.t("set_motion_strike")
	if _colorblind_btn != null:
		_colorblind_btn.text = LocalizationManager.t("set_colorblind")
	_refresh_gamepad_status_label()
	if _motion_cal_btn != null:
		_motion_cal_btn.text = LocalizationManager.t("set_motion_cal")
	if _motion_hint_lbl != null:
		_motion_hint_lbl.text = LocalizationManager.t("set_motion_hint_nosensor") if Input.get_accelerometer().is_zero_approx() else LocalizationManager.t("set_motion_hint_ok")
	for ek in _emote_buttons.keys():
		var ebtn: Button = _emote_buttons[ek]
		if is_instance_valid(ebtn):
			ebtn.text = LocalizationManager.t(String(ek))
	_render_event_banner_text()
	_refresh_lobby_pond_rules_preview()
	_refresh_identity_labels()
	_on_pond_atmosphere_updated(RoomManager.pond_conditions, RoomManager.pond_surface_clues, RoomManager.room_aroma_saturation)
	if _lb_ctrl_ref != null:
		_populate_live_lb_rows(_lb_ctrl_ref.entries)
	else:
		_populate_live_lb_rows([])
	_refresh_busiest_cta({})
	_refresh_zero_ticket_modal()


func _on_auth_succeeded(profile: Dictionary) -> void:
	InventoryController.apply_profile_loadout(profile)
	InventoryController.fetch_shop_catalog()
	InventoryController.fetch_inventory()
	InventoryController.fetch_season_pass()
	InventoryController.fetch_clan_war()
	_auth_status_lbl.text = LocalizationManager.t("ui_login_ok_fmt", [String(profile.get("display_name", ""))]) if LocalizationManager != null else ("Login berhasil (%s). Menyiapkan daftar kolam…" % String(profile.get("display_name", "")))
	NetworkManager.connect_with_token(AuthenticationManager.access_token, NetworkManager.get_resume_token())


func _on_auth_failed(err: String) -> void:
	_auth_status_lbl.text = LocalizationManager.t("ui_auth_fail_fmt", [err]) if LocalizationManager != null else ("Gagal autentikasi: " + err)


func _on_ws_disconnected(_reason: String) -> void:
	if RoomManager.current_mode == RoomManager.GameMode.ONLINE_MULTIPLAYER and _ingame_hud_root.visible:
		_was_disconnected_in_room = true
		if _reconnect_banner != null:
			_reconnect_lbl.text = LocalizationManager.t("ui_reconnecting_banner") if LocalizationManager != null else "⚠ Koneksi terputus — menyambung ulang otomatis..."
			_reconnect_banner.visible = true


func _on_ws_authenticated(payload: Dictionary) -> void:
	if _reconnect_banner != null:
		_reconnect_banner.visible = false
	if _was_disconnected_in_room:
		_was_disconnected_in_room = false
		var resumable := String(payload.get("resumable_room_id", ""))
		if resumable.is_empty():
			if RoomManager.current_mode == RoomManager.GameMode.ONLINE_MULTIPLAYER:
				RoomManager.leave_online_room()
			_ingame_hud_root.visible = false
			_fishing_panel.visible = false
			_auth_panel.visible = false
			_lobby_panel.visible = true
			_refresh_telemetry_bar()
			RoomManager.fetch_public_rooms()
			RoomManager.fetch_pond_records()
			_show_trophy_toast(LocalizationManager.t("ui_room_expired_lobby") if (LocalizationManager != null and LocalizationManager.t("ui_room_expired_lobby") != "ui_room_expired_lobby") else "Sesi kolam sebelumnya telah berakhir — kembali ke Lobi.")
			return
		_show_trophy_toast(LocalizationManager.t("ui_reconnected_ok") if LocalizationManager != null else "✓ Tersambung kembali ke server kolam!")
		return
	_auth_panel.visible = false
	_lobby_panel.visible = true
	_refresh_telemetry_bar()
	RoomManager.fetch_public_rooms()
	RoomManager.fetch_pond_records()
	if _auto_online and _auto_scene_preview != "lobby":
		RoomManager.join_quickplay(_auto_pond, "public")


func _on_quickplay_pressed() -> void:
	var rtype := _selected_room_type()
	if not _ensure_ticket_or_show_popup(rtype):
		return
	_lobby_info_lbl.text = LocalizationManager.t("ui_searching_room") if LocalizationManager != null else "Mencari kolam aktif dengan slot tersedia..."
	RoomManager.join_quickplay(_selected_pond_id(), rtype)


func _ensure_ticket_or_show_popup(room_type: String) -> bool:
	if room_type != "tournament":
		return true
	if EconomyController != null and EconomyController.ticket_balance > 0:
		return true
	_open_zero_ticket_modal()
	return false


func _open_zero_ticket_modal() -> void:
	if _zero_ticket_modal == null:
		_zero_ticket_modal = ColorRect.new()
		_zero_ticket_modal.color = Color(0.01, 0.06, 0.09, 0.80)
		_zero_ticket_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
		_zero_ticket_modal.theme = _auth_panel.theme
		add_child(_zero_ticket_modal)

		var card := PanelContainer.new()
		card.set_anchors_preset(Control.PRESET_CENTER)
		card.offset_left = -255
		card.offset_right = 255
		card.offset_top = -150
		card.offset_bottom = 150
		card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.05, 0.13, 0.17, 0.98), 20, Art.GOLD, 2))
		_zero_ticket_modal.add_child(card)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 12)
		card.add_child(vb)

		var top_r := HBoxContainer.new()
		vb.add_child(top_r)
		_zero_ticket_title_lbl = Art.heading(top_r, "🎫 Tiket Turnamen Habis!", 20, Art.GOLD)
		_zero_ticket_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_zero_ticket_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var close_x := Button.new()
		close_x.text = "✕"
		close_x.custom_minimum_size = Vector2(36, 36)
		close_x.pressed.connect(func(): _zero_ticket_modal.visible = false)
		top_r.add_child(close_x)

		_zero_ticket_body_lbl = Label.new()
		_zero_ticket_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_zero_ticket_body_lbl.add_theme_font_size_override("font_size", 14)
		_zero_ticket_body_lbl.modulate = Color(0.88, 0.96, 0.94)
		vb.add_child(_zero_ticket_body_lbl)

		_zero_ticket_ad_btn = Button.new()
		_zero_ticket_ad_btn.custom_minimum_size = Vector2(0, 44)
		Art.primary(_zero_ticket_ad_btn)
		_zero_ticket_ad_btn.pressed.connect(func():
			AudioManager.play_ui_tap()
			InventoryController.watch_rewarded_ad_for_ticket()
			_refresh_zero_ticket_modal()
		)
		vb.add_child(_zero_ticket_ad_btn)

		_zero_ticket_shop_btn = Button.new()
		_zero_ticket_shop_btn.custom_minimum_size = Vector2(0, 40)
		_zero_ticket_shop_btn.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.11, 0.22, 0.30, 0.95), 14, Color(0.45, 0.85, 0.98, 0.72), 1))
		_zero_ticket_shop_btn.pressed.connect(func():
			AudioManager.play_ui_tap()
			_zero_ticket_modal.visible = false
			if _drawer_modal != null and _drawer_modal.has_method("open_tab"):
				_drawer_modal.open_tab(2)
		)
		vb.add_child(_zero_ticket_shop_btn)

		InventoryController.retention_updated.connect(func(_r, _a): _refresh_zero_ticket_modal())

	_refresh_zero_ticket_modal()
	_zero_ticket_modal.visible = true


func _refresh_zero_ticket_modal() -> void:
	if _zero_ticket_modal == null:
		return
	var ad_st: Dictionary = InventoryController.ad_ticket_status
	var watched: int = int(ad_st.get("ads_watched_toward_next", 0))
	var req_ads: int = maxi(1, int(ad_st.get("ads_required_per_ticket", 2)))
	var rem_tix: int = int(ad_st.get("remaining_tickets_today", 6))
	var cap_tix: int = int(ad_st.get("daily_ticket_cap", 6))
	if _zero_ticket_title_lbl != null:
		_zero_ticket_title_lbl.text = LocalizationManager.t("ad_zero_tix_title") if LocalizationManager != null else "🎫 Tiket Turnamen Habis!"
	if _zero_ticket_body_lbl != null:
		_zero_ticket_body_lbl.text = LocalizationManager.t("ad_zero_tix_body_fmt", [watched, req_ads, rem_tix, cap_tix]) if LocalizationManager != null else ("Kamu butuh 1 Tiket untuk masuk Turnamen Resmi. Tonton 2 iklan singkat untuk dapat 1 Tiket GRATIS (Progres: %d/%d · Sisa jatah: %d/%d hari ini), atau beli satuan di Toko!" % [watched, req_ads, rem_tix, cap_tix])
	if _zero_ticket_ad_btn != null:
		_zero_ticket_ad_btn.visible = InventoryController.ad_ui_available()
		if not _zero_ticket_ad_btn.visible:
			_zero_ticket_body_lbl.text = LocalizationManager.t("ad_zero_tix_shop_btn")
		_zero_ticket_ad_btn.disabled = (rem_tix <= 0)
		_zero_ticket_ad_btn.text = (LocalizationManager.t("ad_ticket_cap") if rem_tix <= 0 else LocalizationManager.t("ad_ticket_btn_fmt", [watched, req_ads])) if LocalizationManager != null else ("Tonton Iklan (%d/%d → +1 Tiket)" % [watched, req_ads])
	if _zero_ticket_shop_btn != null:
		_zero_ticket_shop_btn.text = LocalizationManager.t("ad_zero_tix_shop_btn") if LocalizationManager != null else "🛒 Beli Tiket di Toko (Gold / Berlian)"


func _on_join_busiest_pressed() -> void:
	AudioManager.play_ui_tap()
	_auto_draw_on_join = false
	_lobby_info_lbl.text = LocalizationManager.t("ui_searching_busiest") if LocalizationManager != null else "Mencari kolam dengan pemancing asli terbanyak..."
	RoomManager.join_busiest_room(_selected_pond_id())


func _refresh_busiest_cta(ponds: Dictionary) -> void:
	if _busiest_btn == null:
		return
	var br: Dictionary = RoomManager.busiest_room
	var cur_p: int = int(br.get("current_players", 0))
	var max_p: int = maxi(1, int(br.get("max_players", 50)))
	if not br.is_empty() and cur_p > 0:
		var pid: String = String(br.get("pond_id", ""))
		var pname: String = String(ponds.get(pid, pid))
		for pd in PONDS:
			if String(pd[0]) == pid:
				pname = String(pd[1])
				break
		_busiest_btn.text = LocalizationManager.t("lobby_busiest_fmt", [cur_p, max_p, pname]) if LocalizationManager != null else ("🔥 Gabung Kolam Teramai · %d/%d Online (%s)" % [cur_p, max_p, pname])
	else:
		_busiest_btn.text = LocalizationManager.t("lobby_busiest_empty_fmt", [RoomManager.total_online_players]) if LocalizationManager != null else ("🔥 Gabung Kolam Utama · Jadi Pemancing Pertama (%d Online)" % RoomManager.total_online_players)


func _on_create_room_pressed() -> void:
	_lobby_info_lbl.text = LocalizationManager.t("ui_creating_room") if LocalizationManager != null else "Membuat ruangan kolam baru di server..."
	RoomManager.create_room_rest(_selected_pond_id(), _selected_room_type(), _password_input.text, 50)


func _on_join_code_pressed() -> void:
	if _invite_code_input.text.strip_edges().is_empty():
		_lobby_info_lbl.text = LocalizationManager.t("ui_enter_code_6") if LocalizationManager != null else "Masukkan 6 karakter kode undangan ruangan private."
		return
	RoomManager.join_by_invite_code(_invite_code_input.text, _password_input.text)


func _on_room_created(summary: Dictionary) -> void:
	var rid := String(summary.get("room_id", ""))
	if not rid.is_empty():
		RoomManager.join_direct_room(rid, _password_input.text)


func _refresh_scheduled_event_banner() -> void:
	if _event_banner == null:
		return
	var se: Dictionary = RoomManager.scheduled_event
	if se.is_empty():
		_event_banner.visible = false
		return
	var act: Variant = se.get("active_event", null)
	var nxt: Variant = se.get("next_event", null)
	if typeof(act) == TYPE_DICTIONARY and not (act as Dictionary).is_empty():
		var ad: Dictionary = act
		_event_is_live = true
		_event_id = String(ad.get("event_id", ""))
		_event_title_str = String(ad.get("title", "Galatama Akbar"))
		_event_pond_id = String(ad.get("pond_id", "pond_jakarta_lele"))
		_event_countdown_sec = float(maxi(0, int(se.get("ends_in_sec", 0))))
	elif typeof(nxt) == TYPE_DICTIONARY and not (nxt as Dictionary).is_empty():
		var nd: Dictionary = nxt
		_event_is_live = false
		_event_id = String(nd.get("event_id", ""))
		_event_title_str = String(nd.get("title", "Galatama Akbar"))
		_event_pond_id = String(nd.get("pond_id", "pond_jakarta_lele"))
		_event_countdown_sec = float(maxi(0, int(se.get("starts_in_sec", 0))))
	else:
		_event_banner.visible = false
		return
	_event_banner.visible = not (_lobby_browse_btn != null and _lobby_browse_btn.button_pressed)
	_render_event_banner_text()
	if _event_is_live and _event_reminded_key != ("live:" + _event_title_str):
		_event_reminded_key = "live:" + _event_title_str
		_show_trophy_toast(LocalizationManager.t("event_reminder_live", [_event_title_str]) if LocalizationManager != null else ("🏆 TURNAMEN AKBAR DIMULAI: %s LIVE!" % _event_title_str))


func _render_event_banner_text() -> void:
	if _event_banner_lbl == null or _event_title_str.is_empty():
		return
	var clock_str := _format_hms(int(_event_countdown_sec))
	if _event_is_live:
		_event_banner_lbl.text = LocalizationManager.t("event_live_fmt", [_event_title_str, clock_str]) if LocalizationManager != null else ("🏆 LIVE: %s · Sisa %s" % [_event_title_str, clock_str])
		if _event_join_btn != null:
			_event_join_btn.disabled = false
			_event_join_btn.text = LocalizationManager.t("event_join_btn") if LocalizationManager != null else "Gabung Event"
	else:
		_event_banner_lbl.text = LocalizationManager.t("event_next_fmt", [_event_title_str, clock_str]) if LocalizationManager != null else ("⏰ Event Akbar: %s · Mulai %s" % [_event_title_str, clock_str])
		if _event_join_btn != null:
			_event_join_btn.disabled = true
			_event_join_btn.text = "⏳ " + clock_str


func _on_room_list_updated(rooms: Array, ponds: Dictionary) -> void:
	_refresh_lobby_pond_rules_preview()
	_refresh_busiest_cta(ponds)
	_refresh_scheduled_event_banner()
	for child in _room_list_box.get_children():
		child.queue_free()
	if rooms.is_empty():
		var empty_card := PanelContainer.new()
		empty_card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.13, 0.18, 0.84), 12))
		_room_list_box.add_child(empty_card)
		var empty_lbl := Label.new()
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.modulate = Color(0.80, 0.88, 0.94)
		empty_lbl.text = LocalizationManager.t("ui_no_rooms") if LocalizationManager != null else "Belum ada ruangan publik aktif. Klik [Setuju Aturan & Masuk] atau [Buat Ruangan Baru]."
		empty_card.add_child(empty_lbl)
		return
	for item in rooms:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var r: Dictionary = item
		var cur_p: int = int(r.get("current_players", 0))
		var max_p: int = maxi(1, int(r.get("max_players", 50)))
		var r_type: String = String(r.get("room_type", "public")).to_upper()
		var p_id: String = String(r.get("pond_id", ""))
		var p_title: String = String(ponds.get(p_id, p_id))

		var rcard := PanelContainer.new()
		rcard.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.07, 0.13, 0.18, 0.92), 14, Color(0.62, 0.82, 0.96, 0.25), 1))
		_room_list_box.add_child(rcard)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		rcard.add_child(row)

		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_v.add_theme_constant_override("separation", 3)
		row.add_child(info_v)

		var title_l := Label.new()
		title_l.add_theme_font_size_override("font_size", 13)
		title_l.text = "%s  •  [%s]" % [p_title, r_type]
		info_v.add_child(title_l)

		var occ_row := HBoxContainer.new()
		occ_row.add_theme_constant_override("separation", 8)
		info_v.add_child(occ_row)
		var pb := ProgressBar.new()
		pb.custom_minimum_size = Vector2(120, 7)
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pb.show_percentage = false
		pb.max_value = float(max_p)
		pb.value = float(cur_p)
		var pbg := StyleBoxFlat.new()
		pbg.bg_color = Color(0.04, 0.07, 0.10, 0.9)
		pbg.set_corner_radius_all(4)
		var pfg := StyleBoxFlat.new()
		pfg.bg_color = Color(0.32, 0.92, 0.64) if cur_p < max_p - 5 else Color(0.98, 0.72, 0.22)
		pfg.set_corner_radius_all(4)
		pb.add_theme_stylebox_override("background", pbg)
		pb.add_theme_stylebox_override("fill", pfg)
		occ_row.add_child(pb)

		var occ_l := Label.new()
		occ_l.add_theme_font_size_override("font_size", 11)
		occ_l.modulate = Color(0.76, 0.88, 0.94)
		occ_l.text = LocalizationManager.t("ui_occ_fmt", [cur_p, max_p]) if LocalizationManager != null else ("%d / %d Lapak Terisi" % [cur_p, max_p])
		occ_row.add_child(occ_l)

		var jbtn := Button.new()
		jbtn.text = LocalizationManager.t("ui_enter_btn") if LocalizationManager != null else "Masuk"
		jbtn.custom_minimum_size = Vector2(74, 34)
		Art.primary(jbtn)
		var target_id: String = String(r.get("room_id", ""))
		jbtn.pressed.connect(func(): RoomManager.join_direct_room(target_id, _password_input.text))
		row.add_child(jbtn)


func _on_room_joined(_info: Dictionary) -> void:
	_was_disconnected_in_room = false
	if _tourney_ctrl_ref != null:
		if _tourney_ctrl_ref.has_method("reset_session"):
			_tourney_ctrl_ref.reset_session()
		else:
			_tourney_ctrl_ref.state = "WAITING"
			_tourney_ctrl_ref.remaining_seconds = 0
	if _clan_war_hud_pill != null:
		_clan_war_hud_pill.visible = false
	if _reconnect_banner != null:
		_reconnect_banner.visible = false
	_auth_panel.visible = false
	_lobby_panel.visible = false
	_drawer_modal.visible = false
	if _sched_modal != null:
		_sched_modal.visible = false
	if _sched_backdrop != null:
		_sched_backdrop.visible = false
	_ingame_hud_root.visible = true
	AudioManager.set_lobby_bgm_active(false)
	AudioManager.play_toa_announcement("session_start")
	AudioManager.set_pond_ambience_active(true)
	if _duel_banner != null:
		var is_duel := (RoomManager.current_room_type == "duel_1v1")
		_duel_banner.set_duel_active(is_duel)
		if is_duel:
			_duel_banner.update_timer(int(RoomManager.room_summary.get("remaining_sec", 180)))
			_duel_banner.update_scores(_lb_ctrl_ref.entries if _lb_ctrl_ref != null else [])
	_refresh_telemetry_bar()
	if _prefer_night_session:
		_prefer_night_session = false
		get_tree().create_timer(0.25).timeout.connect(func(): RoomManager.request_set_time_of_day("night"))
	if _auto_draw_on_join:
		_auto_draw_on_join = false
		get_tree().create_timer(0.35).timeout.connect(func(): RoomManager.request_draw_lapak())


func _on_room_left(_reason: String) -> void:
	_stop_spectating()
	if _clan_war_hud_pill != null:
		_clan_war_hud_pill.visible = false
	if _tourney_ctrl_ref != null and _tourney_ctrl_ref.has_method("reset_session"):
		_tourney_ctrl_ref.reset_session()
	if _lb_ctrl_ref != null and _lb_ctrl_ref.has_method("reset_session"):
		_lb_ctrl_ref.reset_session()
	if _lapak_rec_card != null:
		_lapak_rec_card.visible = false
	if _lapak_map_modal != null:
		_lapak_map_modal.visible = false
	if _duel_banner != null:
		_duel_banner.set_duel_active(false)
	if _pond_event_banner != null:
		_pond_event_banner.visible = false
	_was_disconnected_in_room = false
	if _reconnect_banner != null:
		_reconnect_banner.visible = false
	if is_instance_valid(_results):
		_results.queue_free()
	_racik_overlay.close_racik_mode()
	_ingame_hud_root.visible = false
	_fishing_panel.visible = false
	_drawer_modal.visible = false
	_close_rules_modal()
	_lobby_panel.visible = NetworkManager.is_socket_authenticated()
	_auth_panel.visible = not _lobby_panel.visible
	AudioManager.set_pond_ambience_active(false)
	AudioManager.set_lobby_bgm_active(true)
	if _lobby_panel.visible:
		RoomManager.fetch_public_rooms()


func _on_room_snapshot(summary: Dictionary, _count: int) -> void:
	var rem := int(summary.get("remaining_sec", 0))
	if rem > 0:
		_round_clock_lbl.text = _format_hms(rem)
	if _duel_banner != null:
		var is_duel := (RoomManager.current_room_type == "duel_1v1")
		_duel_banner.set_duel_active(is_duel)
		if is_duel:
			if rem > 0:
				_duel_banner.update_timer(rem)
			_duel_banner.update_scores(_lb_ctrl_ref.entries if _lb_ctrl_ref != null else [])
	_refresh_telemetry_bar()
	_refresh_lapak_recommendation()


func _on_stations_changed(_st: Dictionary) -> void:
	_refresh_telemetry_bar()
	_refresh_lapak_recommendation()
	if _lapak_map_modal != null and _lapak_map_modal.visible:
		_rebuild_lapak_map_grids()


func _on_live_leaderboard_updated(_mode: String, entries: Array) -> void:
	_populate_live_lb_rows(entries)
	if _duel_banner != null and _duel_banner.visible:
		_duel_banner.update_scores(entries)


func _on_tourney_timer_updated(st: String, rem_sec: int) -> void:
	if _tourney_ctrl_ref != null and bool(_tourney_ctrl_ref.get("bracket_mode")):
		var bstage := String(_tourney_ctrl_ref.get("bracket_stage"))
		var bkey := "bracket_stage_final" if bstage == "FINAL" else ("bracket_stage_completed" if bstage == "COMPLETED" else "bracket_stage_qualifier")
		_round_title_lbl.text = LocalizationManager.t(bkey) if LocalizationManager != null else bstage
	else:
		var st_keys := {"ENDING": "tourney_st_ending", "ACTIVE": "tourney_st_active", "WAITING": "tourney_st_waiting"}
		var st_key: String = String(st_keys.get(st, "tourney_st_active"))
		_round_title_lbl.text = LocalizationManager.t(st_key) if LocalizationManager != null else {"ENDING": "Selesai", "ACTIVE": "Turnamen", "WAITING": "Menunggu"}.get(st, "Turnamen")
	_round_clock_lbl.text = _format_hms(maxi(0, rem_sec))
	if _duel_banner != null and _duel_banner.visible:
		_duel_banner.update_timer(rem_sec)


func _on_pond_event_message(kind: String, payload: Dictionary, _env: Dictionary) -> void:
	if kind != "POND_EVENT" or _pond_event_banner == null:
		return
	var ev := String(payload.get("event", ""))
	var dur := float(payload.get("duration_sec", 12.0))
	var title := String(payload.get("title", ""))
	var sub := String(payload.get("subtitle", ""))
	if LocalizationManager != null:
		if ev == "feeding_frenzy":
			title = LocalizationManager.t("pond_ev_frenzy_t")
			sub = LocalizationManager.t("pond_ev_frenzy_s")
		elif ev == "last_two_minutes":
			title = LocalizationManager.t("pond_ev_last2_t")
			sub = LocalizationManager.t("pond_ev_last2_s")
		elif ev == "duel_final_sprint":
			title = LocalizationManager.t("pond_ev_duel30_t")
			sub = LocalizationManager.t("pond_ev_duel30_s")
	AudioManager.play_toa_announcement()
	_pond_event_banner.show_pond_event(ev, title, sub, dur)
	if ev == "feeding_frenzy" and RoomManager._arena_node != null and RoomManager._arena_node.has_method("trigger_feeding_frenzy"):
		RoomManager._arena_node.trigger_feeding_frenzy(dur)


func _on_bracket_stage_changed(stage: String, finalist_ids: Array, eliminated_ids: Array) -> void:
	AudioManager.play_toa_announcement("session_start")
	if stage == "FINAL":
		if AuthenticationManager.player_id in eliminated_ids:
			_show_trophy_toast(LocalizationManager.t("bracket_eliminated_toast") if LocalizationManager != null else "👀 Anda belum lolos ke Babak Final. Saksikan duel para finalis!")
		else:
			_show_trophy_toast(LocalizationManager.t("bracket_advance_toast", [finalist_ids.size()]) if LocalizationManager != null else ("🏆 BABAK FINAL DIMULAI! %d finalis terbaik beradu di kolam!" % finalist_ids.size()))


func _on_clan_war_state_updated(cw: Dictionary) -> void:
	if cw.is_empty():
		if _clan_war_hud_pill != null:
			_clan_war_hud_pill.visible = false
		return
	if _clan_war_hud_pill == null:
		_clan_war_hud_pill = PanelContainer.new()
		_clan_war_hud_pill.z_index = 40
		var cwsb := Widgets.make_glass_pill(Color(0.14, 0.06, 0.10, 0.94), 16, Color(1.0, 0.56, 0.22, 0.90), 2)
		cwsb.content_margin_left = 14
		cwsb.content_margin_right = 14
		cwsb.content_margin_top = 5
		cwsb.content_margin_bottom = 5
		_clan_war_hud_pill.add_theme_stylebox_override("panel", cwsb)
		_clan_war_hud_pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_clan_war_hud_pill.offset_left = -250
		_clan_war_hud_pill.offset_right = 250
		_clan_war_hud_pill.offset_top = 66
		_clan_war_hud_pill.offset_bottom = 98
		_ingame_hud_root.add_child(_clan_war_hud_pill)
		_clan_war_hud_lbl = Label.new()
		_clan_war_hud_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_clan_war_hud_lbl.add_theme_font_size_override("font_size", 13)
		_clan_war_hud_lbl.modulate = Color(1.0, 0.92, 0.56)
		_clan_war_hud_pill.add_child(_clan_war_hud_lbl)
	var tag_a := String(cw.get("clan_a_tag", "A"))
	var tag_b := String(cw.get("clan_b_tag", ""))
	if tag_b.is_empty():
		tag_b = LocalizationManager.t("cw5_open_slot") if LocalizationManager != null else "TERBUKA"
	var wa := LocalizationManager.format_weight_kg(float(cw.get("clan_a_weight_kg", 0.0)), false) if LocalizationManager != null else ("%.2f kg" % float(cw.get("clan_a_weight_kg", 0.0)))
	var wb := LocalizationManager.format_weight_kg(float(cw.get("clan_b_weight_kg", 0.0)), false) if LocalizationManager != null else ("%.2f kg" % float(cw.get("clan_b_weight_kg", 0.0)))
	var t_hms := _format_hms(maxi(0, int(cw.get("remaining_sec", 0))))
	_clan_war_hud_lbl.text = LocalizationManager.t("cw5_hud_fmt", [tag_a, wa, tag_b, wb, t_hms]) if LocalizationManager != null else ("⚔️ [%s] %s  vs  [%s] %s  ·  %s" % [tag_a, wa, tag_b, wb, t_hms])
	_clan_war_hud_pill.visible = true
	if String(cw.get("state", "")) == "ENDING":
		var winner := String(cw.get("winner_tag", ""))
		AudioManager.play_toa_announcement("final_countdown")
		if winner == "DRAW" or winner.is_empty():
			_show_trophy_toast(LocalizationManager.t("cw5_draw_toast") if LocalizationManager != null else "🤝 CLAN WAR 5v5 SERI!")
		else:
			_show_trophy_toast(LocalizationManager.t("cw5_winner_toast", [winner]) if LocalizationManager != null else ("🏆 CLAN WAR 5v5 SELESAI! Pemenang: [%s]!" % winner))


func _show_trophy_toast(msg: String) -> void:
	_trophy_lbl.text = msg
	_trophy_banner.visible = true
	_trophy_timer = 4.5


func _refresh_settings_button_texts() -> void:
	var gfx_keys := ["gfx_low", "gfx_medium", "gfx_high"]
	var gidx := clampi(GraphicsSettingsManager.current_preset, 0, 2)
	var gfx_nm := LocalizationManager.t(gfx_keys[gidx]) if LocalizationManager != null else GraphicsSettingsManager.preset_name()
	if _settings_gfx_btn != null:
		_settings_gfx_btn.text = LocalizationManager.t("settings_gfx_fmt", [gfx_nm]) if LocalizationManager != null else ("Grafis: %s" % gfx_nm)
	if _settings_sfx_btn != null:
		_settings_sfx_btn.text = (LocalizationManager.t("settings_sfx_off") if AudioManager.master_muted else LocalizationManager.t("settings_sfx_on")) if LocalizationManager != null else ("Suara: Bisu" if AudioManager.master_muted else "Suara: Aktif")
	if _settings_vib_btn != null:
		_settings_vib_btn.text = (LocalizationManager.t("settings_vib_on") if HapticManager.haptics_enabled else LocalizationManager.t("settings_vib_off")) if LocalizationManager != null else ("Getar: Aktif" if HapticManager.haptics_enabled else "Getar: Mati")
	if _settings_shop_btn != null and LocalizationManager != null:
		_settings_shop_btn.text = LocalizationManager.t("settings_shop")
	if _settings_guide_btn != null and LocalizationManager != null:
		_settings_guide_btn.text = LocalizationManager.t("settings_tutorial")
	if _settings_soc_btn != null and LocalizationManager != null:
		_settings_soc_btn.text = LocalizationManager.t("settings_social")
	if _settings_rec_btn != null and LocalizationManager != null:
		_settings_rec_btn.text = LocalizationManager.t("settings_records_btn")
	if _settings_fishguide_btn != null and LocalizationManager != null:
		_settings_fishguide_btn.text = LocalizationManager.t("settings_fishguide_btn")
	for sk in _settings_sec_labels.keys():
		var slbl: Label = _settings_sec_labels[sk]
		if is_instance_valid(slbl) and LocalizationManager != null:
			slbl.text = LocalizationManager.t(String(sk))
	_refresh_lobby_mode_desc()
	for vk in _vol_labels.keys():
		var lbl: Label = _vol_labels[vk]
		if is_instance_valid(lbl) and LocalizationManager != null:
			lbl.text = LocalizationManager.t(String(vk))


func _on_hud_chat_received(sender_id: String, disp_name: String, _clan_tag: String, _channel: String, text: String) -> void:
	var resolved := LocalizationManager.resolve_quick_chat(text) if (LocalizationManager != null and LocalizationManager.has_method("resolve_quick_chat")) else text
	var drawer_chat_open: bool = (_drawer_modal != null and _drawer_modal.visible and int(_drawer_modal.get("_active_tab")) == 1)
	if not drawer_chat_open and _ingame_hud_root.visible:
		if sender_id != AuthenticationManager.player_id:
			_unread_chat_count += 1
			_refresh_chat_badge()
		_show_trophy_toast("💬 %s: %s" % [disp_name, resolved])


func _refresh_chat_badge() -> void:
	if _hud_chat_badge_pill == null or _hud_chat_badge_lbl == null:
		return
	_hud_chat_badge_pill.visible = _unread_chat_count > 0
	_hud_chat_badge_lbl.text = str(mini(99, _unread_chat_count))


func _refresh_quest_badge() -> void:
	if _lobby_quest_btn == null:
		return
	var base := LocalizationManager.t("lobby_quest_btn") if LocalizationManager != null else "Misi"
	var ret: Dictionary = InventoryController.retention_status
	var pending := 0
	if not ret.is_empty():
		if not bool(ret.get("checked_in_today", false)):
			pending += 1
		for q in ret.get("daily_quests", []):
			if typeof(q) == TYPE_DICTIONARY and not bool(q.get("claimed", false)) and int(q.get("progress", 0)) >= maxi(1, int(q.get("target", 1))):
				pending += 1
	_lobby_quest_btn.text = ("%s (%d)" % [base, pending]) if pending > 0 else base


func _on_lapak_lottery_drawn(st_id: int) -> void:
	var zkey := "zone_b_label" if st_id > 25 else "zone_a_label"
	var wil: String = LocalizationManager.t(zkey) if LocalizationManager != null else ("WILAYAH B" if st_id > 25 else "WILAYAH A")
	_show_trophy_toast(LocalizationManager.t("ui_lottery_toast_fmt", [st_id, wil]) if LocalizationManager != null else ("🎲 UNDIAN PANITIA GALATAMA: ANDA MENDAPAT LAPAK #%02d (%s)!" % [st_id, wil]))


func _on_catch_announced(payload: Dictionary) -> void:
	var tag := String(payload.get("clan_tag", ""))
	var prefix := ("[" + tag + "] ") if not tag.is_empty() else ""
	var ribbon_tag := (LocalizationManager.t("ui_ribbon_tag") if LocalizationManager != null else " 🎀 IKAN PITA!") if bool(payload.get("has_jackpot_ribbon", false)) else ""
	var rec_tag := (LocalizationManager.t("ui_new_rec_tag") if LocalizationManager != null else " 🏅 REKOR BARU KOLAM!") if bool(payload.get("is_new_pond_record", false)) else ""
	var d_name := String(payload.get("display_name", ""))
	var sp_name := String(payload.get("species_name", "Ikan"))
	var wt_kg := float(payload.get("weight_kg", 0.0))
	var wt_str := LocalizationManager.format_weight_kg(wt_kg, false) if LocalizationManager != null else ("%.2f kg" % wt_kg).replace(".", ",")
	var st_no := int(payload.get("station_id", 0))
	if bool(payload.get("is_new_pond_record", false)):
		AudioManager.play_toa_announcement("new_record")
	elif bool(payload.get("is_babon", false)) or wt_kg >= 5.5:
		AudioManager.play_toa_announcement("babon")
	else:
		AudioManager.play_toa_announcement("chime")
	if LocalizationManager != null and LocalizationManager.current_lang == "en":
		_show_trophy_toast(LocalizationManager.t("ui_toa_catch_fmt", [prefix, d_name, wt_str, sp_name, st_no, ribbon_tag, rec_tag]))
	elif LocalizationManager != null:
		_show_trophy_toast(LocalizationManager.t("ui_toa_catch_fmt", [prefix, d_name, sp_name, wt_str, st_no, ribbon_tag, rec_tag]))
	else:
		_show_trophy_toast("📢 [TOA PANITIA] %s%s menaikkan %s %s SAH DI MULUT di Lapak #%d!%s%s" % [prefix, d_name, sp_name, wt_str, st_no, ribbon_tag, rec_tag])


func _on_room_invitation(payload: Dictionary) -> void:
	_pending_invite = payload
	var code := String(payload.get("invite_code", ""))
	var code_part := (" (%s)" % code) if not code.is_empty() else ""
	_invite_lbl.text = LocalizationManager.t("ui_invite_from_fmt", [
		String(payload.get("from_name", "Friend")),
		String(payload.get("pond_id", "")),
		String(payload.get("room_type", "")),
		code_part,
	]) if LocalizationManager != null else ("Undangan dari %s ke %s (%s)%s" % [
		String(payload.get("from_name", "Teman")),
		String(payload.get("pond_id", "")),
		String(payload.get("room_type", "")),
		code_part,
	])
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
	if _ingame_hud_root.visible and _fishing_panel != null and _fishing_panel.has_method("show_rule_warning"):
		if "RULE" in code or "ILLEGAL" in code or "BAIT" in code or "HOOK" in code or "LINE" in code or "ROD" in code or "FOUL" in code or "STATION" in code:
			_fishing_panel.show_rule_warning(message)
			return
	_set_status_banner("[%s] %s" % [code, message])


func _set_status_banner(text: String) -> void:
	if _ingame_hud_root.visible:
		_show_trophy_toast(text)
	elif _lobby_panel.visible:
		_lobby_info_lbl.text = text
	else:
		_auth_status_lbl.text = text


func _cycle_spectator_target() -> void:
	AudioManager.play_ui_tap()
	var pids: Array = RoomManager._remote_players.keys()
	if pids.is_empty():
		_show_trophy_toast(LocalizationManager.t("spec_none") if LocalizationManager != null else "Belum ada pemancing lain di kolam untuk ditonton.")
		return
	var next_idx := 0
	if not _spectate_target_pid.is_empty():
		var cur_i := pids.find(_spectate_target_pid)
		next_idx = (cur_i + 1) % pids.size()
	_spectate_target_pid = String(pids[next_idx])
	var target: Node3D = RoomManager._remote_players[_spectate_target_pid]
	if _spectate_cam == null:
		_spectate_cam = Camera3D.new()
		_spectate_cam.fov = 52.0
		if RoomManager._arena_node != null:
			RoomManager._arena_node.add_child(_spectate_cam)
		else:
			get_tree().root.add_child(_spectate_cam)
	_spectate_cam.current = true
	var d_nm := String(target.get("display_name")) if target != null else "Angler"
	var st_id := int(target.get("station_id")) if target != null else 0
	if _spectate_lbl != null:
		_spectate_lbl.text = LocalizationManager.t("spec_watching_fmt", [d_nm, st_id]) if LocalizationManager != null else ("👁 Menonton: %s (Lapak #%d)" % [d_nm, st_id])
	if _spectate_banner != null:
		_spectate_banner.visible = true


func _update_spectator_camera(delta: float) -> void:
	if not RoomManager._remote_players.has(_spectate_target_pid):
		_stop_spectating()
		return
	var target: Node3D = RoomManager._remote_players[_spectate_target_pid]
	if not is_instance_valid(target) or not is_instance_valid(_spectate_cam):
		_stop_spectating()
		return
	_spectate_angle += delta * 0.22
	var focus := target.global_position + Vector3(0.0, 1.35, 0.0)
	var offset := Vector3(sin(_spectate_angle) * 3.6, 1.9, cos(_spectate_angle) * 3.6)
	_spectate_cam.global_position = _spectate_cam.global_position.lerp(focus + offset, minf(1.0, delta * 6.0))
	_spectate_cam.look_at(focus, Vector3.UP)


func _stop_spectating() -> void:
	_spectate_target_pid = ""
	if _spectate_banner != null:
		_spectate_banner.visible = false
	if is_instance_valid(_spectate_cam):
		_spectate_cam.current = false
	if RoomManager._local_player != null and RoomManager._local_player.has_method("get_camera_3d"):
		var cam: Camera3D = RoomManager._local_player.get_camera_3d()
		if cam != null:
			cam.current = true


func _compute_recommended_lapak_info() -> Dictionary:
	var occ_names: Dictionary = {}
	var occ_stations: Array[int] = []
	for st_k in RoomManager.station_owners.keys():
		var st_i: int = int(st_k)
		var owner_pid: String = String(RoomManager.station_owners[st_k])
		var nm := "Angler"
		if owner_pid == AuthenticationManager.player_id:
			nm = AuthenticationManager.display_name
		elif RoomManager._remote_players.has(owner_pid):
			nm = String(RoomManager._remote_players[owner_pid].get("display_name"))
		occ_names[st_i] = nm
		if owner_pid != AuthenticationManager.player_id:
			occ_stations.append(st_i)
	occ_stations.sort()

	var rec_id := 14
	var nearby_desc := ""
	if not occ_stations.is_empty():
		# Pick an open lapak right next to active real anglers so players can immediately fish side-by-side!
		var best_st := -1
		var best_dist := 999
		for cand in range(1, 51):
			if occ_names.has(cand):
				continue
			var min_d := 999
			for os in occ_stations:
				var d := absi(cand - os)
				if d < min_d:
					min_d = d
			if min_d >= 1 and min_d < best_dist:
				best_dist = min_d
				best_st = cand
		if best_st > 0:
			rec_id = best_st
		var peer_tags: PackedStringArray = []
		for os in occ_stations:
			if peer_tags.size() < 2:
				peer_tags.append("%s (#%d)" % [String(occ_names.get(os, "Angler")), os])
		nearby_desc = " & ".join(peer_tags)
	return {
		"recommended_id": rec_id,
		"occupied_names": occ_names,
		"remote_count": occ_stations.size(),
		"nearby_desc": nearby_desc,
	}


func _refresh_lapak_recommendation() -> void:
	if _lapak_rec_card == null:
		return
	var cli_auto := _auto_online or ("--autostart-online" in OS.get_cmdline_user_args())
	if not _ingame_hud_root.visible or RoomManager.local_station_id > 0 or cli_auto:
		_lapak_rec_card.visible = false
		return
	var info := _compute_recommended_lapak_info()
	_lapak_rec_target_id = int(info["recommended_id"])
	_lapak_rec_title_lbl.text = LocalizationManager.t("lapak_rec_hdr") if LocalizationManager != null else "⭐ REKOMENDASI LAPAK UNTUKMU"
	var rcnt: int = int(info["remote_count"])
	if rcnt > 0:
		_lapak_rec_desc_lbl.text = LocalizationManager.t("lapak_rec_near_fmt", [_lapak_rec_target_id, String(info["nearby_desc"]), rcnt]) if LocalizationManager != null else ("Lapak #%d kosong & bersebelahan dengan %s (%d pemancing aktif!)" % [_lapak_rec_target_id, String(info["nearby_desc"]), rcnt])
	else:
		var pt := "Lele Sangkuriang"
		if RoomManager.current_pond_id in ["pond_subang", "pond_cikole"]:
			pt = "Ikan Mas"
		elif RoomManager.current_pond_id == "pond_bogor_vip":
			pt = "Patin & Mas Babon"
		elif RoomManager.current_pond_id == "pond_bekasi":
			pt = "Bawal & Lele Monster"
		_lapak_rec_desc_lbl.text = LocalizationManager.t("lapak_rec_empty_fmt", [_lapak_rec_target_id, pt]) if LocalizationManager != null else ("Lapak #%d kosong menghadap titik blukutuk · Target: %s" % [_lapak_rec_target_id, pt])
	_lapak_rec_sit_btn.text = LocalizationManager.t("lapak_sit_rec_btn", [_lapak_rec_target_id]) if LocalizationManager != null else ("⭐ Duduk Lapak #%d" % _lapak_rec_target_id)
	_lapak_rec_map_btn.text = LocalizationManager.t("lapak_map_btn") if LocalizationManager != null else "🗺 Pilih Lapak"
	_lapak_rec_card.visible = true


func _close_tournament_schedule_modal() -> void:
	if _sched_modal != null:
		_sched_modal.visible = false
	if _sched_backdrop != null:
		_sched_backdrop.visible = false


func _open_tournament_schedule_modal() -> void:
	if _sched_modal != null and _sched_modal.visible:
		_close_tournament_schedule_modal()
		return
	if _sched_modal == null:
		_sched_backdrop = ColorRect.new()
		_sched_backdrop.z_index = 140
		_sched_backdrop.color = Color(0.02, 0.04, 0.08, 0.68)
		_sched_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_sched_backdrop.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				_close_tournament_schedule_modal()
		)
		add_child(_sched_backdrop)

		_sched_modal = PanelContainer.new()
		_sched_modal.z_index = 141
		var msb := Widgets.make_glass_pill(Color(0.05, 0.09, 0.14, 0.98), 22, Color(0.98, 0.80, 0.25, 0.88), 2)
		msb.content_margin_left = 20
		msb.content_margin_right = 20
		msb.content_margin_top = 16
		msb.content_margin_bottom = 16
		_sched_modal.add_theme_stylebox_override("panel", msb)
		_sched_modal.set_anchors_preset(Control.PRESET_CENTER)
		_sched_modal.offset_left = -355
		_sched_modal.offset_top = -255
		_sched_modal.offset_right = 355
		_sched_modal.offset_bottom = 255
		add_child(_sched_modal)

		var sv := VBoxContainer.new()
		sv.add_theme_constant_override("separation", 12)
		_sched_modal.add_child(sv)

		var sh := HBoxContainer.new()
		sh.add_theme_constant_override("separation", 10)
		sv.add_child(sh)
		sh.add_child(Widgets.VectorIcon.new("trophy", Vector2(22, 22)))
		_sched_title_lbl = Label.new()
		_sched_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_sched_title_lbl.add_theme_font_size_override("font_size", 16)
		_sched_title_lbl.modulate = Color(1.0, 0.90, 0.45)
		sh.add_child(_sched_title_lbl)

		var clk_pill := PanelContainer.new()
		var csb := Widgets.make_glass_pill(Color(0.10, 0.18, 0.26, 0.94), 12, Color(0.45, 0.82, 0.98, 0.55), 1)
		csb.content_margin_left = 10
		csb.content_margin_right = 10
		csb.content_margin_top = 4
		csb.content_margin_bottom = 4
		clk_pill.add_theme_stylebox_override("panel", csb)
		sh.add_child(clk_pill)
		_sched_clock_lbl = Label.new()
		_sched_clock_lbl.add_theme_font_size_override("font_size", 11)
		_sched_clock_lbl.modulate = Color(0.76, 0.94, 1.0)
		_sched_clock_lbl.text = "🕒 WIB (UTC+7)"
		clk_pill.add_child(_sched_clock_lbl)

		var sc := Button.new()
		sc.text = "✕"
		sc.custom_minimum_size = Vector2(36, 36)
		sc.add_theme_font_size_override("font_size", 15)
		sc.add_theme_stylebox_override("normal", Widgets.make_glass_pill(Color(0.18, 0.12, 0.14, 0.92), 18, Color(0.95, 0.45, 0.45, 0.55), 1))
		sc.pressed.connect(func():
			AudioManager.play_ui_tap()
			_close_tournament_schedule_modal()
		)
		sh.add_child(sc)

		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sv.add_child(scroll)
		_sched_list_box = VBoxContainer.new()
		_sched_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_sched_list_box.add_theme_constant_override("separation", 10)
		scroll.add_child(_sched_list_box)

		_sched_body_lbl = Label.new()
		_sched_body_lbl.add_theme_font_size_override("font_size", 12)
		_sched_body_lbl.modulate = Color(0.76, 0.86, 0.94)
		_sched_list_box.add_child(_sched_body_lbl)

	_sched_title_lbl.text = LocalizationManager.t("sched_modal_title") if LocalizationManager != null else "📅 JADWAL TURNAMEN AKBAR HARIAN (WIB)"
	_sched_backdrop.visible = true
	move_child(_sched_backdrop, get_child_count() - 1)
	_sched_modal.visible = true
	move_child(_sched_modal, get_child_count() - 1)

	for ch in _sched_list_box.get_children():
		ch.queue_free()
	var load_l := Label.new()
	load_l.add_theme_font_size_override("font_size", 12)
	load_l.modulate = Color(0.76, 0.88, 0.96)
	load_l.text = LocalizationManager.t("inspect_loading") if LocalizationManager != null else "Memuat jadwal dari server..."
	_sched_list_box.add_child(load_l)

	var req := HTTPRequest.new()
	add_child(req)
	req.request_completed.connect(func(_r: int, code: int, _h: PackedStringArray, body: PackedByteArray):
		req.queue_free()
		if not is_instance_valid(_sched_list_box):
			return
		var slots: Array = []
		if code == 200:
			var parsed = JSON.parse_string(body.get_string_from_utf8())
			if typeof(parsed) == TYPE_DICTIONARY:
				var d: Dictionary = parsed
				var srv_time := String(d.get("server_time_wib", ""))
				_sched_clock_lbl.text = "🕒 %s" % (srv_time if not srv_time.is_empty() else "WIB (UTC+7)")
				var raw_s = d.get("schedule", d.get("slots", []))
				if typeof(raw_s) == TYPE_ARRAY:
					slots = raw_s
		if slots.is_empty():
			slots = [
				{"start_hour_wib": 9, "start_minute_wib": 0, "duration_minutes": 120, "title": "Galatama Pagi Subang Jaya", "pond_id": "pond_subang", "bonus_gold_pot": 400, "entry_ticket_cost": 1, "is_active": false},
				{"start_hour_wib": 16, "start_minute_wib": 0, "duration_minutes": 120, "title": "Galatama Sore Piala Jakarta", "pond_id": "pond_jakarta_lele", "bonus_gold_pot": 500, "entry_ticket_cost": 1, "is_active": false},
				{"start_hour_wib": 19, "start_minute_wib": 30, "duration_minutes": 90, "title": "Galatama Akbar Indukan Bogor VIP", "pond_id": "pond_bogor_vip", "bonus_gold_pot": 800, "entry_ticket_cost": 1, "is_active": false},
				{"start_hour_wib": 21, "start_minute_wib": 30, "duration_minutes": 120, "title": "Galatama Monster Malam Bekasi", "pond_id": "pond_bekasi", "bonus_gold_pot": 650, "entry_ticket_cost": 1, "is_active": false},
			]
		preload("res://scripts/ui/LapakMapHelper.gd").populate_schedule_list(_sched_list_box, slots, func(target_idx: int, slot_info: Dictionary = {}):
			AudioManager.play_ui_tap()
			_close_tournament_schedule_modal()
			_select_lobby_venue(target_idx)
			var is_slot_live: bool = bool(slot_info.get("is_active", false))
			if is_slot_live:
				_selected_mode_id = "tournament"
				_style_lobby_mode_pills("tournament")
				_show_trophy_toast(LocalizationManager.t("event_reminder_live", [String(slot_info.get("title", "Galatama Akbar"))]) if LocalizationManager != null else ("🏆 Event LIVE: %s!" % String(slot_info.get("title", "Galatama Akbar"))))
			else:
				# Future scheduled event: keep player on FREE Public mode so they do NOT accidentally spend a ticket!
				_selected_mode_id = "public"
				_style_lobby_mode_pills("public")
				var hh := int(slot_info.get("start_hour_wib", 0))
				var mm := int(slot_info.get("start_minute_wib", 0))
				var ev_nm := String(slot_info.get("title", "Event Galatama"))
				var safe_msg := LocalizationManager.t("sched_future_safe_fmt", [ev_nm, hh, mm]) if LocalizationManager != null else ("⏰ %s dimulai pukul %02d:%02d WIB — kolam dialihkan ke Umum (gratis) agar tiketmu aman." % [ev_nm, hh, mm])
				if _lobby_info_lbl != null:
					_lobby_info_lbl.text = safe_msg
				_show_trophy_toast(safe_msg)
		)
	)
	req.request(NetworkManager.http_base_url + "/api/v1/tournaments/schedule")


func _open_lapak_map_modal() -> void:
	AudioManager.play_ui_tap()
	if _lapak_map_modal == null:
		return
	if _lapak_rec_card != null:
		_lapak_rec_card.visible = false
	_lapak_map_title_lbl.text = LocalizationManager.t("lapak_map_title") if LocalizationManager != null else "PETA LAPAK KOLAM (#1–#50) · HIJAU=KOSONG · BIRU=TERISI · EMAS=REKOMENDASI"
	_rebuild_lapak_map_grids()
	_lapak_map_modal.visible = true


func _rebuild_lapak_map_grids() -> void:
	var info := _compute_recommended_lapak_info()
	preload("res://scripts/ui/LapakMapHelper.gd").populate_lapak_grids(_lapak_map_grid_a, _lapak_map_grid_b, info, func(target_st: int):
		AudioManager.play_ui_tap()
		_lapak_map_modal.visible = false
		if _lapak_rec_card != null:
			_lapak_rec_card.visible = false
		RoomManager.request_sit_station(target_st)
	)


func _on_station_btn_pressed() -> void:
	if RoomManager.local_station_id > 0:
		RoomManager.request_stand_station()
	elif RoomManager._local_player != null:
		var near_id := RoomManager.find_nearest_free_station(RoomManager._local_player.global_position, 6.0)
		if near_id > 0:
			RoomManager.request_sit_station(near_id)
		else:
			_show_trophy_toast(LocalizationManager.t("ui_approach_peg") if LocalizationManager != null else "Dekati salah satu kursi Lapak (#1–#50) lalu tekan [E] untuk duduk.")


func _on_leave_pressed() -> void:
	var leaving_from_podium := is_instance_valid(_results) and _results.visible
	_stop_spectating()
	if _clan_war_hud_pill != null:
		_clan_war_hud_pill.visible = false
	if _tourney_ctrl_ref != null and _tourney_ctrl_ref.has_method("reset_session"):
		_tourney_ctrl_ref.reset_session()
	if _lb_ctrl_ref != null and _lb_ctrl_ref.has_method("reset_session"):
		_lb_ctrl_ref.reset_session()
	if RoomManager.current_mode == RoomManager.GameMode.SINGLEPLAYER_PRACTICE:
		RoomManager.leave_online_room()
		_ingame_hud_root.visible = false
		_auth_panel.visible = true
	else:
		RoomManager.leave_online_room()
	if leaving_from_podium and InventoryController != null:
		InventoryController.maybe_show_polite_interstitial("post_podium_lobby")


func _refresh_identity_labels() -> void:
	PlayerOnboarding.load_profile()
	if _auth_id_lbl != null:
		var id_txt := LocalizationManager.t("auth_id_fmt", [PlayerOnboarding.local_id]) if LocalizationManager != null else ("ID Pemain: %s" % PlayerOnboarding.local_id)
		if not PlayerOnboarding.online_id.is_empty():
			id_txt += LocalizationManager.t("auth_id_online_fmt", [PlayerOnboarding.online_id.left(8)]) if LocalizationManager != null else ("  •  Akun Online Siap (%s)" % PlayerOnboarding.online_id.left(8))
		elif not PlayerOnboarding.saved:
			id_txt += LocalizationManager.t("auth_id_storage_warn") if LocalizationManager != null else "  (Penyimpanan lokal terbatas)"
		_auth_id_lbl.text = id_txt
	if _name_input != null and _name_input.text.strip_edges().is_empty():
		var saved_nm := AuthenticationManager.get_saved_display_name()
		_name_input.text = saved_nm if not saved_nm.is_empty() else PlayerOnboarding.default_name()
	_refresh_telemetry_bar()


func _refresh_telemetry_bar() -> void:
	PlayerOnboarding.load_profile()
	var disp_name := AuthenticationManager.display_name
	if disp_name.is_empty():
		disp_name = PlayerOnboarding.default_name() if not PlayerOnboarding.local_id.is_empty() else "Pemancing"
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
	if _lobby_gold_lbl != null:
		_lobby_gold_lbl.text = Widgets.format_idr_number(EconomyController.gold_balance)
		_lobby_tix_lbl.text = str(EconomyController.ticket_balance)

	if _round_players_lbl != null:
		var total_in_room := RoomManager._remote_players.size() + 1
		_round_players_lbl.text = LocalizationManager.t("hud_players_fmt", [total_in_room]) if LocalizationManager != null else ("Total Peserta: %d" % total_in_room)
		_round_title_lbl.text = (LocalizationManager.t("hud_tourney_fmt") if RoomManager.current_room_type == "tournament" else LocalizationManager.t("hud_round_fmt")) if LocalizationManager != null else ("Turnamen 1/1" if RoomManager.current_room_type == "tournament" else "Ronde 1/1")

	if _loc_pond_lbl != null:
		var v_name := String(RoomManager.active_pond_rules.get("venue_name", ""))
		if v_name.is_empty() or v_name.length() > 18:
			v_name = LocalizationManager.t("hud_main_pond") if LocalizationManager != null else "Kolam Utama"
		_loc_pond_lbl.text = v_name
		if _kocok_btn != null and LocalizationManager != null:
			_kocok_btn.text = LocalizationManager.t("hud_kocok_btn")
		_sit_tap.text = (LocalizationManager.t("hud_leave_peg") if RoomManager.local_station_id > 0 else LocalizationManager.t("hud_sit_peg")) if LocalizationManager != null else ("Keluar lapak" if RoomManager.local_station_id > 0 else "Duduk")
		if LocalizationManager != null:
			_loc_lapak_lbl.text = LocalizationManager.t("hud_peg_fmt", [RoomManager.local_station_id]) if RoomManager.local_station_id > 0 else LocalizationManager.t("hud_walkway")
		else:
			_loc_lapak_lbl.text = ("Lapak %d" % RoomManager.local_station_id) if RoomManager.local_station_id > 0 else "Selasar"


func _show_final_scores(kind: String, data: Dictionary, _env: Dictionary) -> void:
	if kind != "TOURNAMENT_STATE" or data.get("state") != "ENDING" or not data.has("results"):
		return
	# Immediately pull authoritative post-payout Gold & Tickets from server so HUD reflects podium prizes right away!
	if InventoryController != null and not AuthenticationManager.access_token.is_empty():
		InventoryController.fetch_inventory()
	if is_instance_valid(_results):
		_results.queue_free()
	AudioManager.play_toa_announcement("final_countdown")
	_trophy_banner.hide()
	_fishing_panel.hide()
	_results = ColorRect.new()
	_results.color = Color("#021416dc")
	_results.set_anchors_preset(Control.PRESET_FULL_RECT)
	_results.theme = _auth_panel.theme
	add_child(_results)
	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.offset_left = -410
	card.offset_right = 410
	card.offset_top = -245
	card.offset_bottom = 245
	card.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color("#072227"), 20, Art.GOLD, 2))
	_results.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	card.add_child(column)
	Art.heading(column, LocalizationManager.t("ui_podium_title") if LocalizationManager != null else "🏆 PODIUM KEJUARAAN GALATAMA RESMI", 26)
	var prize := Art.heading(column, LocalizationManager.t("ui_podium_none") if LocalizationManager != null else "Belum ada tangkapan sah untukmu pada ronde ini", 16, Color("#ffe89c"))

	# Dual Official Galatama Champions banner for 2-Stage Bracket Championships!
	if typeof(data.get("dual_awards")) == TYPE_DICTIONARY and not (data["dual_awards"] as Dictionary).is_empty():
		var dual: Dictionary = data["dual_awards"]
		var dual_row := HBoxContainer.new()
		dual_row.add_theme_constant_override("separation", 10)
		column.add_child(dual_row)
		for dpair in [
			["total_weight_champion", "bracket_dual_total_fmt", true],
			["heaviest_babon_champion", "bracket_dual_babon_fmt", false],
		]:
			var champ: Variant = dual.get(String(dpair[0]), null)
			if typeof(champ) != TYPE_DICTIONARY or (champ as Dictionary).is_empty():
				continue
			var cd: Dictionary = champ
			var dc := PanelContainer.new()
			dc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			dc.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.14, 0.12, 0.04, 0.95), 12, Art.GOLD, 2))
			dual_row.add_child(dc)
			var dl := Label.new()
			dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			dl.add_theme_font_size_override("font_size", 12)
			dl.modulate = Color(1.0, 0.92, 0.45)
			var wkg := float(cd.get("total_weight_kg", 0.0)) if bool(dpair[2]) else float(cd.get("best_fish_kg", 0.0))
			var wfmt := LocalizationManager.format_weight_kg(wkg, false) if LocalizationManager != null else ("%.2f kg" % wkg)
			dl.text = LocalizationManager.t(String(dpair[1]), [String(cd.get("display_name", "—")), wfmt]) if LocalizationManager != null else ("%s (%s)" % [String(cd.get("display_name", "—")), wfmt])
			dc.add_child(dl)

	var cats: Dictionary = data.get("categories", {}) if typeof(data.get("categories")) == TYPE_DICTIONARY else (_lb_ctrl_ref.categories if _lb_ctrl_ref != null else {})
	if not cats.is_empty():
		var pod_row := GridContainer.new()
		pod_row.columns = 3
		pod_row.add_theme_constant_override("h_separation", 8)
		pod_row.add_theme_constant_override("v_separation", 6)
		column.add_child(pod_row)
		for cpair in [
			[LocalizationManager.t("lb_c1") if LocalizationManager != null else "🥇 INDUK C1", cats.get("induk_c1", {}), false],
			[LocalizationManager.t("lb_c2") if LocalizationManager != null else "🥈 INDUK C2", cats.get("induk_c2", {}), false],
			[LocalizationManager.t("lb_c3") if LocalizationManager != null else "🥉 INDUK C3", cats.get("induk_c3", {}), false],
			[LocalizationManager.t("lb_wa") if LocalizationManager != null else "🚩 WILAYAH A (1–25)", cats.get("total_wilayah_a", {}), true],
			[LocalizationManager.t("lb_wb") if LocalizationManager != null else "🚩 WILAYAH B (26–50)", cats.get("total_wilayah_b", {}), true],
		]:
			var w_dict: Dictionary = cpair[1] if typeof(cpair[1]) == TYPE_DICTIONARY else {}
			var is_tot: bool = bool(cpair[2])
			var pchip := PanelContainer.new()
			pchip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pchip.add_theme_stylebox_override("panel", Widgets.make_glass_pill(Color(0.08, 0.16, 0.20, 0.92), 10, Color(0.96, 0.80, 0.24, 0.42), 1))
			pod_row.add_child(pchip)
			var pl := Label.new()
			pl.add_theme_font_size_override("font_size", 11)
			var nm_s: String = String(w_dict.get("display_name", "—"))
			var kg_f: float = float(w_dict.get("total_weight_kg", 0.0)) if is_tot else float(w_dict.get("best_fish_kg", w_dict.get("weight_kg", 0.0)))
			var kg_s := LocalizationManager.format_weight_kg(kg_f, false) if LocalizationManager != null else ("%.2f kg" % kg_f).replace(".", ",")
			pl.text = "%s\n%s (%s)" % [String(cpair[0]), nm_s, kg_s] if not w_dict.is_empty() and not nm_s.is_empty() else "%s\n—" % String(cpair[0])
			pchip.add_child(pl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	for entry in data.results:
		var rank := int(entry.final_rank)
		if entry.user_id == AuthenticationManager.player_id:
			prize.text = LocalizationManager.t("ui_podium_rank_fmt", [rank, int(entry.reward_gold), int(entry.reward_tickets)]) if LocalizationManager != null else ("Peringkat #%d    •    +%d Gold    •    +%d Tiket Turnamen" % [rank, int(entry.reward_gold), int(entry.reward_tickets)])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		row.custom_minimum_size.y = 38
		rows.add_child(row)
		Art.heading(row, "#%02d" % rank, 17, Art.GOLD if rank <= 3 else Color.WHITE)
		var player := Art.heading(row, String(entry.get("display_name", "Angler")), 16, Color.WHITE)
		player.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		player.clip_text = true
		player.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var best_s := LocalizationManager.format_weight_kg(float(entry.best_fish_kg), false) if LocalizationManager != null else ("%.2f kg" % float(entry.best_fish_kg)).replace(".", ",")
		Art.heading(row, LocalizationManager.t("ui_podium_row_fmt", [best_s, int(entry.tournament_points)]) if LocalizationManager != null else ("Induk %s   •   %d poin" % [best_s, int(entry.tournament_points)]), 15, Color("#b3d9cf"))
	var leave := Button.new()
	leave.text = LocalizationManager.t("ui_back_lobby") if LocalizationManager != null else "Kembali ke Lobi Kolam"
	Art.primary(leave)
	leave.pressed.connect(_on_leave_pressed)
	column.add_child(leave)


func _apply_ui_text_scale(scale_val: float) -> void:
	var s := clampf(scale_val, 0.85, 1.30)
	if _fishing_panel != null and _fishing_panel.has_method("adapt_layout"):
		_fishing_panel.adapt_layout(_base_hud_scale * s)
	var base_fs := roundi(14.0 * s)
	for panel in [_auth_panel, _lobby_panel, _rules_modal, _drawer_modal, _racik_overlay, _tutorial_overlay, _ingame_hud_root]:
		if panel == null:
			continue
		# Cap 3-column Settings modal font scale to 1.12x so the top-right Close (X) button NEVER clips off-screen at 130%!
		var panel_scale := minf(s, 1.12) if panel == _rules_modal else s
		if panel.theme != null:
			panel.theme.default_font_size = base_fs
		_scale_subtree_fonts(panel, panel_scale)


func _handle_android_back_button() -> void:
	if _zero_ticket_modal != null and _zero_ticket_modal.visible:
		_zero_ticket_modal.visible = false
		return
	if _sched_modal != null and _sched_modal.visible:
		_close_tournament_schedule_modal()
		return
	if _lapak_map_modal != null and _lapak_map_modal.visible:
		_lapak_map_modal.visible = false
		return
	if _rules_modal != null and _rules_modal.visible:
		_close_rules_modal()
		return
	if _drawer_modal != null and _drawer_modal.visible:
		if not _drawer_modal.close_photo_preview():
			_drawer_modal.visible = false
		return
	if _racik_overlay != null and _racik_overlay.visible:
		_racik_overlay.visible = false
		return
	if is_instance_valid(_results) and _results.visible:
		_on_leave_pressed()
		return
	if _ingame_hud_root != null and _ingame_hud_root.visible:
		_open_rules_and_settings_modal()
		return
	if _lobby_panel != null and _lobby_panel.visible:
		_lobby_panel.visible = false
		_auth_panel.visible = true
		return
	var now_ms := Time.get_ticks_msec()
	if now_ms - _last_back_press_ms <= 2500:
		get_tree().quit()
	else:
		_last_back_press_ms = now_ms
		_show_trophy_toast(LocalizationManager.t("android_back_exit_hint") if LocalizationManager != null else "Tekan Kembali sekali lagi untuk keluar dari game.")


func _scale_subtree_fonts(node: Node, scale_val: float) -> void:
	if node == _fishing_panel:
		return
	if node is Control:
		var ctrl := node as Control
		if ctrl.has_theme_font_size_override("font_size"):
			var base_sz: int = int(ctrl.get_meta("_base_fs")) if ctrl.has_meta("_base_fs") else ctrl.get_theme_font_size("font_size")
			if not ctrl.has_meta("_base_fs"):
				ctrl.set_meta("_base_fs", base_sz)
			ctrl.add_theme_font_size_override("font_size", clampi(roundi(float(base_sz) * scale_val), 10, 44))
	for child in node.get_children():
		_scale_subtree_fonts(child, scale_val)


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	_refresh_gamepad_status_label()


func _refresh_gamepad_status_label() -> void:
	if _gamepad_status_lbl == null:
		return
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		var nm := Input.get_joy_name(pads[0])
		if nm.is_empty():
			nm = "Controller #%d" % pads[0]
		_gamepad_status_lbl.text = LocalizationManager.t("set_gamepad_connected", [nm]) if LocalizationManager != null else ("🎮 Gamepad terhubung: %s" % nm)
	else:
		_gamepad_status_lbl.text = LocalizationManager.t("set_gamepad_none") if LocalizationManager != null else "🎮 Gamepad belum terhubung — sambungkan stik Bluetooth/USB kapan saja."


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_START and _ingame_hud_root != null and _ingame_hud_root.visible:
			_open_rules_and_settings_modal()
			get_viewport().set_input_as_handled()
		elif event.button_index == JOY_BUTTON_B:
			if _rules_modal != null and _rules_modal.visible:
				_close_rules_modal()
				get_viewport().set_input_as_handled()
			elif _drawer_modal != null and _drawer_modal.visible:
				if not _drawer_modal.close_photo_preview():
					_drawer_modal.visible = false
				get_viewport().set_input_as_handled()
			elif _racik_overlay != null and _racik_overlay.visible:
				_racik_overlay.visible = false
				get_viewport().set_input_as_handled()
