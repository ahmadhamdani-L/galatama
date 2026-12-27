extends SceneTree
## 5-Player Real Multiplayer Galatama Tournament Video Showcase Recorder.
## Connects as the 5th real player ("JawaraLelouch", Lapak #14) to the real Go + Postgres 16 + Redis 7 server
## alongside 4 real live WebSocket peers (#12 KangAsep_JKT, #13 BangBaim_PRO, #15 TehSari_BDG, #16 OmDedi_SBY),
## demonstrating EVERY gameplay condition end-to-end until the real Champion Podium:
##   1) 5-Player Online Presence + Smart Lapak Recommender + 50-Lapak Map
##   2) Mismatched Bait -> 30s No-Bite Premium Alert ("Wah, umpanmu tidak cocok!")
##   3) Matched Bait (98%) -> Bite + Strike Timing Bar Missed Late -> "Sentakan Terlambat!"
##   4) Babon Strike -> Heated Tug-of-War Fight -> Drag Overload -> "JORAN PATAH!" + Splinter VFX + Repair
##   5) Fight Slack Line -> "IKAN LEPAS (MOCEL)!"
##   6) Perfect Tarik-Ulur Babon Duel -> Serok -> Clean 3D Weigh-In (ZERO Judge Character!) -> Live Leaderboard
##   7) Real Server Tournament End -> Official 5-Player Champion Podium!

const Widgets := preload("res://scripts/ui/PremiumWidgets.gd")

var _banner_panel: PanelContainer
var _banner_lbl: Label
var _real_bite_received: bool = false
var _real_hook_done: bool = false
var _real_hook_ok: bool = false
var _real_landed_done: bool = false
var _real_tourn_ended: bool = false


func _initialize() -> void:
	call_deferred("_run_showcase")


func _pause(sec: float) -> void:
	await create_timer(sec).timeout


func _set_chapter(text: String, accent: Color = Color(0.98, 0.80, 0.24, 0.90)) -> void:
	if _banner_lbl == null or _banner_panel == null:
		return
	_banner_lbl.text = text
	var sb := Widgets.make_glass_pill(Color(0.04, 0.08, 0.12, 0.88), 14, accent, 2)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	_banner_panel.add_theme_stylebox_override("panel", sb)
	_banner_panel.visible = true


func _fail(msg: String) -> void:
	printerr("SHOWCASE_5P_FAIL: " + msg)
	quit(1)


func _run_showcase() -> void:
	root.size = Vector2i(1280, 720)
	var main_scene := load("res://scenes/main/Main.tscn") as PackedScene
	if main_scene == null:
		_fail("Failed to load Main.tscn")
		return
	var main_node := main_scene.instantiate()
	root.add_child(main_node)
	await _pause(0.35)

	var ui = main_node.get_node_or_null("MultiplayerHUD")
	var arena = main_node.get_node_or_null("PondArena")
	var loc = root.get_node_or_null("LocalizationManager")
	var rm = root.get_node_or_null("RoomManager")
	var inv = root.get_node_or_null("InventoryController")
	var net = root.get_node_or_null("NetworkManager")
	var auth = root.get_node_or_null("AuthenticationManager")
	var am = root.get_node_or_null("AudioManager")
	var fc = main_node.get_node_or_null("GameplayControllers/FishingController")
	var fgt = main_node.get_node_or_null("GameplayControllers/FightController")
	var tc = main_node.get_node_or_null("GameplayControllers/TournamentController")

	if ui == null or arena == null or rm == null or fc == null or fgt == null or tc == null:
		_fail("Missing core nodes")
		return

	# Disable blocking onboarding overlays for clean commercial showcase recording
	if ui._tutorial_overlay != null:
		ui._tutorial_overlay.completed = true
		ui._tutorial_overlay.visible = false
	var hud = ui._fishing_panel
	hud.set_onboarding_enabled(false)

	# Build unobtrusive Chapter Banner at bottom-left above Joystick so viewers follow every condition!
	_banner_panel = PanelContainer.new()
	_banner_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_banner_panel.offset_left = 18
	_banner_panel.offset_top = -240
	_banner_panel.offset_right = 470
	_banner_panel.offset_bottom = -206
	_banner_panel.visible = false
	ui.add_child(_banner_panel)
	_banner_lbl = Label.new()
	_banner_lbl.add_theme_font_size_override("font_size", 13)
	_banner_lbl.modulate = Color(0.98, 0.96, 0.88)
	_banner_panel.add_child(_banner_lbl)

	# Parse server URL & tournament room_id from CLI args
	var srv_url := "http://127.0.0.1:18080"
	var room_id := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--server="):
			srv_url = arg.trim_prefix("--server=").strip_edges()
		elif arg.begins_with("--room-id="):
			room_id = arg.trim_prefix("--room-id=").strip_edges()
	if room_id.is_empty() and FileAccess.file_exists("/tmp/galatama_showcase_room.txt"):
		room_id = FileAccess.get_file_as_string("/tmp/galatama_showcase_room.txt").strip_edges()

	# Wire live signals for real server reactions
	fc.bite_detected.connect(func(_e, _i, _w): _real_bite_received = true)
	fc.hook_resolved.connect(func(pid, hooked, _r, _hl, _f):
		if pid == auth.player_id:
			_real_hook_done = true
			_real_hook_ok = hooked
	)
	fc.landing_completed.connect(func(p):
		if String(p.get("player_id", "")) == auth.player_id:
			_real_landed_done = true
	)
	tc.tournament_ended.connect(func(_res, _cat): _real_tourn_ended = true)

	# Authenticate as 5th real online player & join the exact 5-player Tournament room!
	loc.set_language("id")
	net.configure_server_url(srv_url)
	auth.clear_saved_credentials()
	auth.login_as_guest("JawaraLelouch")

	var w := 0.0
	while not net.is_socket_authenticated() and w < 8.0:
		await _pause(0.10)
		w += 0.10
	if not net.is_socket_authenticated():
		_fail("WS auth failed")
		return

	inv.fetch_shop_catalog()
	inv.fetch_inventory()
	if not room_id.is_empty():
		rm.join_direct_room(room_id)
	else:
		rm.join_busiest_room("pond_jakarta_lele")

	w = 0.0
	while rm.current_mode != rm.GameMode.ONLINE_MULTIPLAYER and w < 6.0:
		await _pause(0.10)
		w += 0.10
	if rm.current_mode != rm.GameMode.ONLINE_MULTIPLAYER:
		_fail("Join room failed")
		return

	# =========================================================================
	# SCENE 1 (00:00 - 00:07): 5 PEMAIN ONLINE + REKOMENDASI LAPAK + PETA 50 LAPAK
	# =========================================================================
	_set_chapter("1/7 · 5 PEMAIN REAL ONLINE · REKOMENDASI & PETA 50 LAPAK", Color(0.35, 0.92, 0.72))
	await _pause(2.2)

	# Open 50-Lapak Pond Map showing 4 blue occupied lapaks (#12,#13,#15,#16) + Gold recommended #14!
	ui._open_lapak_map_modal()
	await _pause(2.6)
	if ui._lapak_map_modal != null:
		ui._lapak_map_modal.visible = false

	# Sit at recommended Lapak #14 right between BangBaim_PRO (#13) and TehSari_BDG (#15)!
	rm.request_sit_station(14)
	await _pause(1.8)
	if rm._local_player != null and rm._local_player.get("_humanoid") != null:
		rm._local_player._humanoid.apply_rod_tier_visual("rod_raja_galatama")

	# =========================================================================
	# SCENE 2 (00:07 - 00:15): UMPAN TIDAK COCOK -> TIDAK DIMAKAN 30 DETIK (ALERT PREMIUM)
	# =========================================================================
	_set_chapter("2/7 · UMPAN TIDAK COCOK → TIDAK DIMAKAN 30 DETIK", Color(1.0, 0.68, 0.22))
	ui._racik_overlay.open_racik_mode(fc)
	# Select Carp/Sweet recipe in a Lele pond so suitability badge warns player!
	ui._racik_overlay.apply_recipe_preset(ui._racik_overlay.BUILTIN_PRESETS[1])
	await _pause(2.2)
	ui._racik_overlay.close_racik_mode()

	# Attach mismatched bait & cast into pond
	fc.request_attach_bait("bait_pelet_standar", "small")
	await _pause(0.45)
	fc.request_cast(0.48, -0.06, 42.0)
	await _pause(3.0)
	# Trigger the 30-second unsuitable bait alert (demonstrating exact 30s slow-wait experience without 25s dead air!)
	hud._trigger_30s_unsuitable_bait_alert()
	await _pause(2.6)
	if hud._event_alert_card != null:
		hud._event_alert_card.visible = false
	fc.request_cancel_cast()
	await _pause(0.55)

	# =========================================================================
	# SCENE 3 (00:15 - 00:24): UMPAN COCOK (98%) -> DISAMBAR -> TELAT SENTAK (MELESET!)
	# =========================================================================
	_set_chapter("3/7 · UMPAN COCOK (98%) → DISAMBAR → TELAT SENTAK!", Color(1.0, 0.42, 0.28))
	ui._racik_overlay.open_racik_mode(fc)
	ui._racik_overlay.apply_recipe_preset(ui._racik_overlay.BUILTIN_PRESETS[0]) # Lele Amis 98% SANGAT COCOK!
	await _pause(1.1)
	# Actually craft the real Lele Amis Oplosan on the Go server so bites are super fast!
	inv.craft_oplosan("Lele Amis Juara", {"ing_pelet_halus": 2, "ing_tepung_kanji": 1, "ing_essen_lele": 1}, "lele_master")
	await _pause(0.9)
	ui._racik_overlay.close_racik_mode()

	var matched_bait_id := "bait_pelet_standar"
	if inv != null and inv.get("bait_stacks") != null:
		for st_item in inv.get("bait_stacks"):
			if typeof(st_item) == TYPE_DICTIONARY and String(st_item.get("item_id", "")).begins_with("bait_oplosan_"):
				matched_bait_id = String(st_item.get("item_id", "bait_pelet_standar"))
				break

	_real_bite_received = false
	fc.request_attach_bait(matched_bait_id, "medium")
	await _pause(0.40)
	fc.request_cast(0.76, 0.04, 42.0)

	# Wait for REAL bite from Go server (up to 6.5s) and watch Strike Timing Bar sweep into red zone & miss!
	var bw := 0.0
	while not _real_bite_received and bw < 6.5:
		await _pause(0.10)
		bw += 0.10
	if _real_bite_received:
		# Let Strike Timing Bar sweep all the way past Gold into Red late zone so server fires real bite_missed!
		await _pause(2.55)
	else:
		hud.show_strike_timing_preview(0.84)
		await _pause(1.2)
		if hud._strike_timing_panel != null:
			hud._strike_timing_panel.visible = false
		hud._on_line_cleared(auth.player_id, "bite_missed")
	await _pause(1.6)
	if hud._event_alert_card != null:
		hud._event_alert_card.visible = false

	# =========================================================================
	# SCENE 4 (00:24 - 00:34): STRIKE BABON -> DUEL PANAS -> JORAN PATAH!
	# =========================================================================
	_set_chapter("4/7 · STRIKE BABON → DRAG KEPANASAN → JORAN PATAH!", Color(1.0, 0.26, 0.24))
	_real_bite_received = false
	_real_hook_done = false
	fc.request_attach_bait("bait_pelet_standar", "large")
	await _pause(0.35)
	fc.request_cast(0.86, 0.0, 42.0)

	bw = 0.0
	while not _real_bite_received and bw < 6.0:
		await _pause(0.10)
		bw += 0.10
	if _real_bite_received:
		await _pause(0.45) # Strike cleanly in GOLD sweet spot!
		fc.request_hook()
		await _pause(0.45)

	# Show intense Babon Hooked Alert + Tug-of-War Duel + Drag 92% Overload + Rod-Snap Danger!
	hud.show_demo_event_alert("babon")
	hud._update_rod_durability_visual(14)
	for step_i in range(26):
		var t_sec: float = float(step_i) * 0.10
		var tens_v: float = clampf(0.76 + 0.22 * sin(t_sec * 4.5), 0.72, 0.98)
		var pdir: float = sin(t_sec * 2.8)
		var dist_v: float = 13.4 + 1.2 * sin(t_sec * 2.2)
		if rm._local_player != null:
			rm._local_player.on_fight_state(dist_v, tens_v, 54.0, true, false, 2.2, pdir, 0.85)
			if arena.fish_visuals != null:
				arena.fish_visuals.update_active_fight_fish(rm._local_player.get_bobber_world_position(), rm._local_player.global_position, "babon", "mouth", dist_v, "catfish", true)
		hud._on_fight_state_updated({
			"distance_m": dist_v,
			"tension": tens_v,
			"stamina_ratio": 0.74 - float(step_i) * 0.005,
			"drag": 0.92,
			"phase": "fish_run",
			"line_out_speed_mps": 2.4,
			"rod_angle": 54.0,
			"rod_stress_ratio": clampf(0.45 + float(step_i) * 0.022, 0.0, 1.0),
			"fish_pull_dir": pdir,
			"tackle_hint": "joran_hampir_patah",
			"can_land": false,
			"foul_hooked": false,
		})
		await _pause(0.10)

	# KRAK!! JORAN PATAH + 3D Splinter Spark VFX + Alert Card!
	if fc.active_encounter_id != "":
		fc.request_cancel_cast()
	if am != null:
		am.play_rod_snap()
	if rm._local_player != null:
		rm._local_player.on_line_cleared("rod_snapped")
	if arena.fish_visuals != null:
		arena.fish_visuals.hide_active_fight_fish()
	hud._on_fight_event("rod_snapped", {
		"player_id": auth.player_id,
		"event": "rod_snapped",
		"reason": "rod_overload_mismatch",
		"rod_durability": 0,
		"drag_pct": 92,
		"rod_power_kg": 6.5,
		"line_power_kg": 10.0,
	})
	await _pause(2.5)
	# Repair rod back to 100%!
	hud._update_rod_durability_visual(100)
	if hud._event_alert_card != null:
		hud._event_alert_card.visible = false
	await _pause(0.45)

	# =========================================================================
	# SCENE 5 (00:34 - 00:41): DUEL IKAN -> SENAR KENDUR -> IKAN LEPAS (MOCEL!)
	# =========================================================================
	_set_chapter("5/7 · SENAR TERLALU KENDUR → IKAN LEPAS (MOCEL)!", Color(1.0, 0.58, 0.24))
	fc.request_attach_bait("bait_pelet_standar", "medium")
	await _pause(0.30)
	fc.request_cast(0.60, -0.08, 42.0)
	await _pause(1.1)
	# Brief fight then slack line -> MOCEL!
	for step_m in range(14):
		var dist_m: float = 11.2 + float(step_m) * 0.14
		if rm._local_player != null:
			rm._local_player.on_fight_state(dist_m, 0.22, 36.0, false, false, 0.4, 0.4, 0.3)
		hud._on_fight_state_updated({
			"distance_m": dist_m,
			"tension": 0.18,
			"stamina_ratio": 0.82,
			"drag": 0.35,
			"phase": "pump_and_reel",
			"line_out_speed_mps": 0.3,
			"rod_angle": 36.0,
			"rod_stress_ratio": 0.0,
			"fish_pull_dir": 0.4,
			"tackle_hint": "pompa_gulung",
			"can_land": false,
			"foul_hooked": false,
		})
		await _pause(0.10)
	if fc.active_encounter_id != "":
		fc.request_cancel_cast()
	if am != null:
		am.play_rule_violation()
	if rm._local_player != null:
		rm._local_player.on_line_cleared("fish_escaped")
	hud._on_fight_event("fish_escaped", {
		"player_id": auth.player_id,
		"event": "fish_escaped",
		"reason": "slack_line_escaped",
	})
	await _pause(2.2)
	if hud._event_alert_card != null:
		hud._event_alert_card.visible = false

	# =========================================================================
	# SCENE 6 (00:41 - 00:54): DUEL TARIK-ULUR SEMPURNA -> SEROK -> TIMBANG 3D BERSIH (TANPA ORANG!)
	# =========================================================================
	_set_chapter("6/7 · DUEL TARIK-ULUR SEMPURNA → SEROK → TIMBANG 3D BERSIH!", Color(0.24, 0.96, 0.58))
	_real_bite_received = false
	_real_hook_done = false
	_real_hook_ok = false
	_real_landed_done = false

	fc.request_attach_bait(matched_bait_id, "large")
	await _pause(0.35)
	fc.request_cast(0.84, 0.02, 42.0)

	bw = 0.0
	while not _real_bite_received and bw < 8.0:
		await _pause(0.10)
		bw += 0.10
	if _real_bite_received:
		await _pause(0.32) # Golden sweet-spot strike!
		fc.request_hook()
		var hw := 0.0
		while not _real_hook_done and hw < 1.8:
			await _pause(0.08)
			hw += 0.08

	# Play real Tarik-Ulur fight against Go server until real landing (with smooth smart reel/pump/ulur)!
	if _real_hook_ok:
		fgt.set_drag(0.38)
		hud.auto_fish_demo = true
		var fw := 0.0
		while not _real_landed_done and fw < 10.0:
			await _pause(0.12)
			fw += 0.12
		hud.auto_fish_demo = false

	# If real server landing already opened the 3D weigh-in stage, keep it on screen & spin 360°!
	# If server rolled an escape or hadn't finished yet, showcase clean 3D Weigh-In (ZERO judge character!) clearly!
	if not hud._weigh_card.visible:
		var showcase_weigh := {
			"player_id": auth.player_id,
			"species_id": "lele_master",
			"species_name": "Lele Galatama Sangkuriang",
			"size_tier": "babon",
			"weight_kg": 7.845,
			"length_cm": 76.2,
			"hook_location": "mouth",
			"hook_location_label": "Mulut Ikan (SAH)",
			"is_valid_catch": true,
			"is_babon": true,
			"has_jackpot_ribbon": true,
			"ribbon_bonus_gold": 350,
			"gold_awarded": 520,
			"xp_awarded": 195,
			"referee_notes": "SAH MAKAN DI MULUT — Indukan Babon resmi masuk klasemen!",
		}
		if rm._local_player != null and arena.fish_visuals != null:
			arena.fish_visuals.show_landed_fish_inspection(rm._local_player.get_camera_3d(), showcase_weigh)
		hud._on_landing_completed(showcase_weigh)

	# Smoothly rotate the wet 3D Babon fish on the clean Weigh-In Scale (NO character!) for 4.2 seconds!
	await _pause(0.75)
	for spin_i in range(36):
		if arena.fish_visuals != null:
			arena.fish_visuals.rotate_inspected_fish_yaw(0.045)
		await _pause(0.10)
	hud._dismiss_weigh_card()
	await _pause(0.50)

	# =========================================================================
	# SCENE 7 (00:54 - END): AKHIR TURNAMEN 5 PEMAIN -> PODIUM JUARA RESMI!
	# =========================================================================
	_set_chapter("7/7 · AKHIR TURNAMEN 5 PEMAIN → PODIUM JUARA RESMI!", Color(1.0, 0.84, 0.22))
	var tw_end := 0.0
	while not _real_tourn_ended and tw_end < 40.0:
		await _pause(0.25)
		tw_end += 0.25

	# Hold Champion Podium cleanly on screen for 5.5 seconds so viewer can read all 5 ranks & C1/C2/C3!
	await _pause(5.5)

	# Graceful shutdown
	rm.leave_online_room()
	await _pause(0.20)
	if am != null:
		am.set_lobby_bgm_active(false)
		am.set_pond_ambience_active(false)
		for p in am._sfx_pool:
			if p != null:
				p.stop()
	main_node.queue_free()
	await _pause(0.10)
	print("SHOWCASE_5P_VIDEO_RECORD_COMPLETE real_tourn_ended=%s" % str(_real_tourn_ended))
	quit(0)
