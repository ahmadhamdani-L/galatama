extends SceneTree
## Verifies all 6 AdMob placements (5 Rewarded + VIP-exempt Polite Interstitial),
## daily quota enforcement, Zero-Ticket popup, Weigh-In 2x Gold, Rod-Snap Free Repair,
## and Emergency Bait Pack on the live Main.tscn scene.

const AdMobCfg := preload("res://scripts/monetization/AdMobConfig.gd")

var _passed: int = 0
var _failed: int = 0


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS: ", label)
	else:
		_failed += 1
		printerr("  FAIL: ", label)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var inv: Node = root.get_node("/root/InventoryController")
	var auth: Node = root.get_node("/root/AuthenticationManager")
	var econ: Node = root.get_node("/root/EconomyController")
	var rm: Node = root.get_node("/root/RoomManager")

	var main_scene: Node = load("res://scenes/main/Main.tscn").instantiate()
	root.add_child(main_scene)
	for _i in range(6):
		await process_frame

	var ui := main_scene.get_node_or_null("MultiplayerHUD")
	_check(ui != null, "Main.tscn loaded with MultiplayerHUD (UIManager)")

	# 1. AdMobConfig safety & all 6 live production IDs verified
	_check(AdMobCfg.get_app_id() == "ca-app-pub-6953774620667597~4513378778", "Preserves user AdMob App ID")
	_check(AdMobCfg.get_active_rewarded_unit_id(true, "ticket_progress") == "ca-app-pub-6953774620667597/8029475623", "Production Rewarded ID for ticket_progress verified")
	_check(AdMobCfg.get_active_rewarded_unit_id(true, "double_catch_gold") == "ca-app-pub-6953774620667597/1063083340", "Production Rewarded ID for double_catch_gold verified")
	_check(AdMobCfg.get_active_rewarded_unit_id(true, "free_rod_repair") == "ca-app-pub-6953774620667597/8404039826", "Production Rewarded ID for free_rod_repair verified")
	_check(AdMobCfg.get_active_rewarded_unit_id(true, "double_daily_reward") == "ca-app-pub-6953774620667597/2522614023", "Production Rewarded ID for double_daily_reward verified")
	_check(AdMobCfg.get_active_rewarded_unit_id(true, "emergency_bait_pack") == "ca-app-pub-6953774620667597/6270287343", "Production Rewarded ID for emergency_bait_pack verified")
	_check(AdMobCfg.get_active_interstitial_unit_id(true) == "ca-app-pub-6953774620667597/2376165015", "Production Interstitial ID for post-podium verified")
	_check(AdMobCfg.get_active_rewarded_unit_id(false, "ticket_progress") == AdMobCfg.ANDROID_TEST_REWARDED_UNIT_ID, "Debug build uses Google official TEST Rewarded ID")
	_check(AdMobCfg.get_active_interstitial_unit_id(false) == AdMobCfg.ANDROID_TEST_INTERSTITIAL_UNIT_ID, "Debug build uses Google official TEST Interstitial ID")

	# 2. InventoryController signal & daily quota checks across all 5 rewarded placements
	var captured: Array = []
	inv.ad_reward_requested.connect(func(p: String, cd: String):
		captured.append({"p": p, "cd": cd})
	)
	inv.ad_ticket_status = {
		"ads_watched_toward_next": 1,
		"ads_required_per_ticket": 2,
		"tickets_earned_today": 0,
		"daily_ticket_cap": 6,
		"remaining_tickets_today": 6,
		"double_catch_used_today": 0,
		"double_catch_cap": 6,
		"free_repair_used_today": 0,
		"free_repair_cap": 5,
		"double_daily_used_today": 0,
		"double_daily_cap": 4,
		"emergency_bait_used_today": 0,
		"emergency_bait_cap": 3,
		"vip_ad_free": false,
	}
	inv.watch_rewarded_ad("double_catch_gold", "catch_99")
	inv.watch_rewarded_ad("free_rod_repair", "rod_carbon_pro")
	inv.watch_rewarded_ad("double_daily_reward")
	inv.watch_rewarded_ad("emergency_bait_pack")
	inv.watch_rewarded_ad_for_ticket()
	_check(captured.size() == 5, "All 5 Rewarded placements emitted request signal")
	_check(captured[0]["cd"] == "double_catch_gold:catch_99", "double_catch_gold encodes catch_id in SSV custom_data")
	_check(captured[1]["cd"] == "free_rod_repair:rod_carbon_pro", "free_rod_repair encodes equipment_id in SSV custom_data")
	_check(captured[4]["cd"] == "ticket_progress", "ticket_progress preserves existing SSV custom_data")

	# Cap enforcement
	inv.ad_ticket_status["emergency_bait_used_today"] = 3
	var before_cap_n := captured.size()
	var blocked_ok: bool = not inv.watch_rewarded_ad("emergency_bait_pack")
	_check(blocked_ok and captured.size() == before_cap_n, "Daily cap blocks emergency_bait_pack when quota=0")
	inv.ad_ticket_status["emergency_bait_used_today"] = 0

	# 3. Polite Interstitial rules (VIP-exempt + first-2-sessions shield + 6-min cooldown)
	var inter_box: Array = [0]
	inv.interstitial_shown.connect(func(_r: String): inter_box[0] = int(inter_box[0]) + 1)
	inv._last_interstitial_unix = 0.0
	auth.profile_data = {"vip_tier": 0}
	inv.ad_session_count = 1
	_check(not inv.maybe_show_polite_interstitial("test_s1", 10000.0), "Interstitial blocked on session #1")
	inv.ad_session_count = 2
	_check(not inv.maybe_show_polite_interstitial("test_s2", 10000.0), "Interstitial blocked on session #2")
	inv.ad_session_count = 3
	inv.ad_ticket_status["vip_ad_free"] = true
	_check(not inv.maybe_show_polite_interstitial("test_vip", 10000.0), "Interstitial 100% blocked for VIP players")
	inv.ad_ticket_status["vip_ad_free"] = false
	_check(inv.maybe_show_polite_interstitial("test_ok", 10000.0) and int(inter_box[0]) == 1, "Interstitial allowed on session >=3 for non-VIP")
	_check(not inv.maybe_show_polite_interstitial("test_cd", 10120.0), "Interstitial blocked within 6-min cooldown (+120s)")
	_check(inv.maybe_show_polite_interstitial("test_after_cd", 10361.0) and int(inter_box[0]) == 2, "Interstitial allowed after 6-min cooldown (+361s)")

	# 4. Weigh-In 2x Gold button visibility & click behavior
	var hud = ui._fishing_panel
	auth.player_id = "player_ad_test"
	rm.current_mode = rm.GameMode.ONLINE_MULTIPLAYER
	hud._on_landing_completed({
		"player_id": "player_ad_test",
		"catch_id": "catch_valid_777",
		"is_valid_catch": true,
		"species_name": "Lele Dumbo",
		"weight_kg": 5.42,
		"length_cm": 72.0,
		"gold_awarded": 180,
		"xp_awarded": 90,
	})
	_check(hud._double_gold_btn != null and hud._double_gold_btn.visible and "+180G" in hud._double_gold_btn.text, "Weigh-in card shows 2x Gold (+180G) button on valid online catch")
	var pre_click := captured.size()
	hud._double_gold_btn.pressed.emit()
	_check(captured.size() == pre_click + 1 and captured[-1]["cd"] == "double_catch_gold:catch_valid_777" and hud._double_gold_btn.disabled, "Clicking 2x Gold emits SSV request and disables button to prevent double tap")

	inv._on_mobile_event("reward_closed", "player_ad_test", "double_catch_gold:catch_valid_777", "")
	_check(not hud._double_gold_btn.disabled, "Canceled ad allows retry on the same catch")
	hud._double_gold_btn.pressed.emit()
	inv._on_mobile_event("reward_closed", "player_ad_test", "double_catch_gold:catch_valid_777", "earned")
	_check(hud._double_gold_btn.disabled, "Completed ad cannot be submitted again")
	# Foul hook must hide 2x Gold button
	hud._on_landing_completed({
		"player_id": "player_ad_test",
		"catch_id": "catch_foul_888",
		"is_valid_catch": false,
		"species_name": "Lele Dumbo",
		"weight_kg": 4.10,
		"gold_awarded": 0,
	})
	_check(not hud._double_gold_btn.visible, "Weigh-in card hides 2x Gold button on foul-hook catch")

	# 5. Rod-Snapped alert shows BOTH Repair & Free Ad Repair buttons
	hud._on_fight_event("rod_snapped", {
		"player_id": "player_ad_test",
		"drag_pct": 92,
		"rod_power_kg": 6.5,
		"rod_durability": 0,
	})
	_check(hud._event_alert_btn.visible and hud._event_alert_btn2 != null and hud._event_alert_btn2.visible, "Rod-snapped alert shows both Gold Repair and Free Ad Repair buttons")
	var pre_rep := captured.size()
	hud._event_alert_btn2.pressed.emit()
	_check(captured.size() == pre_rep + 1 and captured[-1]["p"] == "free_rod_repair", "Clicking Free Ad Repair emits free_rod_repair SSV request")

	# 6. Zero-Ticket Tournament Popup & Android Back close
	econ.ticket_balance = 0
	var joined: bool = ui._ensure_ticket_or_show_popup("tournament")
	_check(not joined and ui._zero_ticket_modal != null and ui._zero_ticket_modal.visible, "Zero-ticket tournament tap opens Quick Ad/Shop modal instead of failing silently")
	ui._handle_android_back_button()
	_check(not ui._zero_ticket_modal.visible, "Android Back button cleanly closes Zero-Ticket modal")
	ui._ensure_ticket_or_show_popup("tournament")
	ui._zero_ticket_shop_btn.pressed.emit()
	_check(ui._drawer_modal.visible and ui._drawer_modal._active_tab == 2, "Empty ticket popup opens the shop tab")
	ui._handle_android_back_button()
	econ.ticket_balance = 2
	_check(ui._ensure_ticket_or_show_popup("tournament"), "Tournament join proceeds normally when ticket_balance > 0")

	# 7. RacikUmpan Emergency Bait button online vs offline
	var racik = ui._racik_overlay
	rm.current_mode = rm.GameMode.ONLINE_MULTIPLAYER
	racik._refresh_emergency_bait_btn()
	_check(racik._emerg_bait_btn != null and racik._emerg_bait_btn.visible and "(3/3)" in racik._emerg_bait_btn.text, "RacikUmpan shows Emergency Bait Pack button (3/3) in online mode")
	rm.current_mode = rm.GameMode.SINGLEPLAYER_PRACTICE
	racik._refresh_emergency_bait_btn()
	_check(not racik._emerg_bait_btn.visible, "RacikUmpan hides Emergency Bait Pack button in offline practice")

	main_scene.queue_free()
	await process_frame
	var audio = root.get_node("AudioManager")
	audio.set_process(false)
	for player in audio.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	await create_timer(0.2).timeout
	print("ADMOB_VERIFY_SUMMARY: passed=%d failed=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
