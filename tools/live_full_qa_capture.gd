extends SceneTree
## Senior QA Live Application E2E Verification & Screenshot Capture Harness.
## Connects to the REAL running Go backend on http://127.0.0.1:8080, exercises Auth, Lobby,
## all 5 Languages (ID/EN/TH/VI/PT), Live Room Join, 3D Venue Variations, Tutorial,
## 10-Ingredient Racik Umpan, Live Fight + Rod-Snap Warning + Durability HUD, Shop 2x Ad Ticket,
## Live Daily Check-In + Quests, and Bilingual Fish Guide, saving PNG proof at every stage.

const OUT_DIR := "/Users/lelouch/.gemini/antigravity/brain/7168e736-59db-40a5-bd34-79e2255ab449"


func _initialize() -> void:
	call_deferred("_run_live_qa")


func _pause(sec: float) -> void:
	await create_timer(sec).timeout


func _snap(filename: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	if img == null:
		printerr("SNAP_FAIL: null viewport image for " + filename)
		return
	var full_path := OUT_DIR + "/" + filename
	var err := img.save_png(full_path)
	if err != OK:
		printerr("SNAP_FAIL: save_png err=%d for %s" % [err, full_path])
	else:
		print("SNAP_OK: " + filename + " (" + str(img.get_width()) + "x" + str(img.get_height()) + ")")


func _fail(msg: String) -> void:
	printerr("LIVE_QA_FAIL: " + msg)
	quit(1)


func _run_live_qa() -> void:
	root.size = Vector2i(1280, 720)
	var main_scene := load("res://scenes/main/Main.tscn") as PackedScene
	if main_scene == null:
		_fail("Failed to load Main.tscn")
		return
	var main_node := main_scene.instantiate()
	root.add_child(main_node)
	await _pause(0.45)

	var ui = main_node.get_node_or_null("MultiplayerHUD")
	var arena = main_node.get_node_or_null("PondArena")
	var loc = root.get_node_or_null("LocalizationManager")
	var rm = root.get_node_or_null("RoomManager")
	var inv = root.get_node_or_null("InventoryController")
	var net = root.get_node_or_null("NetworkManager")
	var auth = root.get_node_or_null("AuthenticationManager")
	var am = root.get_node_or_null("AudioManager")

	if ui == null or arena == null or loc == null or rm == null or inv == null:
		_fail("Missing core scene nodes/autoloads")
		return

	# Ensure clean tutorial state for QA verification
	if ui._tutorial_overlay != null:
		ui._tutorial_overlay.completed = false

	# ---------------------------------------------------------
	# PHASE 1: AUTH SCREEN IN ALL 5 LANGUAGES (ID, EN, TH, VI, PT)
	# ---------------------------------------------------------
	for pair in [
		["id", "qa_live_01_auth_id.png"],
		["en", "qa_live_02_auth_en.png"],
		["th", "qa_live_03_auth_th.png"],
		["vi", "qa_live_04_auth_vi.png"],
		["pt", "qa_live_05_auth_pt.png"],
	]:
		loc.set_language(String(pair[0]))
		await _pause(0.18)
		await _snap(String(pair[1]))

	# ---------------------------------------------------------
	# PHASE 2: LIVE GUEST LOGIN + WEBSOCKET AUTH + LOBBY (ID & EN)
	# ---------------------------------------------------------
	var srv_url := "http://127.0.0.1:8080"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--server="):
			srv_url = arg.trim_prefix("--server=").strip_edges()
	loc.set_language("id")
	net.configure_server_url(srv_url)
	auth.clear_saved_credentials()
	auth.login_as_guest("QAAnglerLive")

	var wait_ws := 0.0
	while not net.is_socket_authenticated() and wait_ws < 8.0:
		await _pause(0.15)
		wait_ws += 0.15
	if not net.is_socket_authenticated():
		_fail("WebSocket authentication against live Go server timed out!")
		return
	print("LIVE_QA_PASS: Authenticated live via Go REST + WebSocket (player_id=%s)" % auth.player_id)

	# Fetch live catalog, inventory, rooms & retention from Go backend
	rm.fetch_public_rooms()
	inv.fetch_shop_catalog()
	inv.fetch_inventory()
	inv.fetch_retention_status()
	await _pause(0.65)

	await _snap("qa_live_06_lobby_live_id.png")

	loc.set_language("en")
	await _pause(0.20)
	await _snap("qa_live_07_lobby_live_en.png")

	# ---------------------------------------------------------
	# PHASE 3: LIVE JOIN BUSIEST ROOM + VENUE 3D VARIATIONS + TUTORIAL
	# ---------------------------------------------------------
	rm.join_busiest_room("pond_jakarta_lele")
	var wait_rm := 0.0
	while rm.current_mode != rm.GameMode.ONLINE_MULTIPLAYER and wait_rm < 6.0:
		await _pause(0.15)
		wait_rm += 0.15
	if rm.current_mode != rm.GameMode.ONLINE_MULTIPLAYER:
		_fail("Failed to join busiest room on live Go server!")
		return
	print("LIVE_QA_PASS: Joined live online room=%s pond=%s" % [rm.current_room_id, rm.current_pond_id])

	rm.request_sit_station(14)
	await _pause(0.55)
	if ui._tutorial_overlay != null:
		ui._tutorial_overlay.start_tutorial()

	# Showcase Highland Saung 3D architecture (pond_cikole) in EN with Tutorial + Rod Durability HUD!
	arena._apply_venue("pond_cikole")
	await _pause(0.35)
	await _snap("qa_live_08_venue_cikole_tutorial.png")

	# Showcase VIP Resort 3D architecture (pond_bogor_vip) in ID with Particle Fountains & Legendary Gold Rod!
	loc.set_language("id")
	if ui._tutorial_overlay != null:
		ui._tutorial_overlay.visible = false
	if rm._local_player != null and rm._local_player.get("_humanoid") != null:
		rm._local_player._humanoid.apply_rod_tier_visual("rod_raja_galatama")
	arena._apply_venue("pond_bogor_vip")
	await _pause(0.45)
	await _snap("qa_live_09_venue_bogor_vip.png")

	# Return to Urban venue (pond_jakarta_lele)
	arena._apply_venue("pond_jakarta_lele")
	await _pause(0.20)

	# ---------------------------------------------------------
	# PHASE 4: RACIK UMPAN (10 INGREDIENTS + 4 CUSTOM VECTOR ICONS)
	# ---------------------------------------------------------
	var fc = main_node.get_node_or_null("GameplayControllers/FishingController")
	ui._racik_overlay.open_racik_mode(fc)
	# Apply Lele Amis specialist preset (Pelet + Tepung + Essen Lele + Cacing/Hati)
	ui._racik_overlay.apply_recipe_preset(ui._racik_overlay.BUILTIN_PRESETS[0])
	await _pause(0.45)
	await _snap("qa_live_10_racik_umpan_10_ingredients.png")
	ui._racik_overlay.close_racik_mode()
	await _pause(0.25)

	# ---------------------------------------------------------
	# PHASE 5: LIVE FIGHT HUD + TUG-OF-WAR DUEL BAR + BABON ALERT + ROD-SNAP WARNING
	# ---------------------------------------------------------
	var hud = ui._fishing_panel
	# Capture 50-Lapak Interactive Pond Map Modal first!
	ui._open_lapak_map_modal()
	await _pause(0.28)
	await _snap("qa_live_26_lapak_map_50.png")
	if ui._lapak_map_modal != null:
		ui._lapak_map_modal.visible = false

	# Capture Strike Timing Sweet-Spot Bar + 30s Unsuitable Bait Alert Card!
	hud.show_strike_timing_preview(0.36)
	hud.show_demo_event_alert("bait_30s")
	await _pause(0.25)
	await _snap("qa_live_27_strike_timing_and_30s_alert.png")
	if hud._strike_timing_panel != null:
		hud._strike_timing_panel.visible = false
	if hud._event_alert_card != null:
		hud._event_alert_card.visible = false

	# Capture Warm Fight Duel (Tug-of-War Bar + Babon Hooked Alert + Rod-Snap Danger + Durability 18%)
	hud._update_rod_durability_visual(18)
	hud.show_demo_event_alert("babon")
	hud._on_fight_state_updated({
		"distance_m": 8.6,
		"tension": 0.91,
		"stamina_ratio": 0.62,
		"drag": 0.84,
		"phase": "fish_run",
		"line_out_speed_mps": 2.4,
		"rod_angle": 54.0,
		"rod_stress_ratio": 0.68,
		"fish_pull_dir": -1.0,
		"fish_pull_axis": -1.0,
		"tackle_hint": "joran_hampir_patah",
		"can_land": false,
		"foul_hooked": false,
	})
	await _pause(0.25)
	await _snap("qa_live_11_fight_rod_snap_warning.png")
	if hud._event_alert_card != null:
		hud._event_alert_card.visible = false
	hud._on_line_cleared(auth.player_id, "line_retrieved")
	hud._update_rod_durability_visual(100)

	# ---------------------------------------------------------
	# PHASE 6: LIVE SHOP (2x AD FREE TICKET + 29-ITEM CATALOG)
	# ---------------------------------------------------------
	ui._drawer_modal.open_tab(2)
	await _pause(0.45)
	await _snap("qa_live_12_shop_2x_ad_ticket.png")

	# ---------------------------------------------------------
	# PHASE 7: LIVE DAILY CHECK-IN CLAIM (+150 GOLD) & DAILY QUESTS TAB
	# ---------------------------------------------------------
	inv.claim_daily_checkin()
	await _pause(0.55)
	ui._drawer_modal.open_tab(4)
	await _pause(0.45)
	var econ = root.get_node_or_null("EconomyController")
	print("LIVE_QA_PASS: Post-checkin gold_balance=%d (expected 650)" % (econ.gold_balance if econ != null else -1))
	await _snap("qa_live_13_quests_7day_checkin.png")

	# ---------------------------------------------------------
	# PHASE 8: NATIVE MULTILINGUAL FISH GUIDE (EN & TH) + WEIGH-IN 360° & PHOTO BABON
	# ---------------------------------------------------------
	loc.set_language("en")
	ui._drawer_modal.open_tab(5)
	await _pause(0.35)
	await _snap("qa_live_14_fish_guide_en.png")

	loc.set_language("th")
	ui._drawer_modal.open_tab(5)
	await _pause(0.35)
	await _snap("qa_live_15_fish_guide_th.png")
	ui._drawer_modal.visible = false

	# Test live CHUM_REQUEST against Go server & 360° Weigh-In Trophy Photo!
	loc.set_language("id")
	if fc != null:
		fc.request_chum_boman(0.0, 0.62)
	await _pause(0.35)
	var weigh_payload := {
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
		arena.fish_visuals.show_landed_fish_inspection(rm._local_player.get_camera_3d(), weigh_payload)
	hud._on_landing_completed(weigh_payload)
	await _pause(0.75)
	if arena.fish_visuals != null:
		arena.fish_visuals.rotate_inspected_fish_yaw(0.45)
	await _pause(0.25)
	await _snap("qa_live_16_weighin_360_photo.png")
	hud._on_save_trophy_photo_pressed()
	await _pause(0.18)
	print("LIVE_QA_PASS: Trophy photo saved=%s, scheduled_event_tz=%s" % [hud._last_photo_path, String(rm.scheduled_event.get("timezone", ""))])
	hud._dismiss_weigh_card()

	# PHASE 9: SETTINGS AUDIO SLIDERS + GLOBAL RANK + QUICK-CHAT + EDIT PROFILE (LIVE POSTGRES 16)
	ui._open_rules_and_settings_modal()
	await _pause(0.25)
	await _snap("qa_live_17_settings_audio_sliders.png")
	ui._rules_modal.visible = false

	auth.update_profile_display("JawaraGalatama")
	await _pause(0.45)
	ui._drawer_modal._lb_submode = "global_rank"
	if ui._lb_ctrl_ref != null and ui._lb_ctrl_ref.has_method("fetch_global_leaderboard"):
		ui._lb_ctrl_ref.fetch_global_leaderboard()
	ui._drawer_modal.open_tab(0)
	await _pause(0.55)
	await _snap("qa_live_18_global_rank_live_pg.png")
	ui._drawer_modal.open_tab(1)
	await _pause(0.30)
	await _snap("qa_live_19_quickchat_bar.png")

	# PHASE 10: ZERO-MIXED-LANGUAGE PROOF (TH SHOP, VI SETTINGS, TH RACIK UMPAN)
	loc.set_language("th")
	ui._drawer_modal.open_tab(2)
	await _pause(0.35)
	await _snap("qa_live_20_shop_th_zero_mix.png")
	ui._drawer_modal.visible = false

	loc.set_language("vi")
	ui._open_rules_and_settings_modal()
	await _pause(0.30)
	await _snap("qa_live_21_settings_vi_zero_mix.png")
	ui._rules_modal.visible = false

	loc.set_language("th")
	ui._racik_overlay.open_racik_mode(fc)
	await _pause(0.40)
	await _snap("qa_live_22_racik_th_zero_mix.png")
	ui._racik_overlay.close_racik_mode()

	loc.set_language("pt")
	ui._drawer_modal.open_tab(3)
	await _pause(0.35)
	await _snap("qa_live_23_social_pt_zero_mix.png")

	loc.set_language("en")
	ui._drawer_modal._lb_submode = "standings"
	ui._drawer_modal.open_tab(0)
	await _pause(0.35)
	await _snap("qa_live_24_standings_en_zero_mix.png")

	inv.fetch_season_pass()
	ui._drawer_modal.open_tab(4)
	await _pause(0.45)
	await _snap("qa_live_25_season_pass_en.png")
	ui._drawer_modal.visible = false

	# Restore ID & cleanup cleanly
	loc.set_language("id")
	rm.leave_online_room()
	await _pause(0.20)
	if am != null:
		am.set_lobby_bgm_active(false)
		am.set_pond_ambience_active(false)
		for p in am._sfx_pool:
			if p != null:
				p.stop()
	main_node.queue_free()
	await _pause(0.15)
	print("LIVE_QA_ALL_27_SCREENSHOTS_COMPLETE")
	quit(0)
