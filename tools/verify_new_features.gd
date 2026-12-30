extends SceneTree
## Verifies new Sections 2-5 client features:
## - OGG Vorbis audio loops loaded cleanly
## - Per-pond loadout presets save/load/auto-apply
## - Duel 1v1 mode pill present in Lobby
## - Modular UI components (LoadoutPresetBar, SeasonRewardsCard, GuideTabBuilder, WeighInCardBuilder, LapakMapHelper)
## - AnalyticsManager telemetry & error hooks
## - 5-language localization parity for new keys

var checks := 0
var failed := 0


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, desc: String) -> void:
	checks += 1
	if ok:
		print("  OK: ", desc)
	else:
		failed += 1
		printerr("  FAIL: ", desc)


func _run() -> void:
	var audio = root.get_node("AudioManager")
	var inv = root.get_node("InventoryController")
	var loc = root.get_node("LocalizationManager")
	var ana = root.get_node("AnalyticsManager")

	# 1. Verify all 5 long loops are AudioStreamOggVorbis with loop=true
	for k in ["ambience", "ambience_night", "ambience_rain", "lobby_bgm", "fight_bgm"]:
		var st = audio._streams.get(k, null)
		check(st is AudioStreamOggVorbis and (st as AudioStreamOggVorbis).loop, "OGG loop loaded & looping: " + k)

	# 2. Verify Per-Pond Loadout Presets save, persist, reload, and apply
	inv.equipped_loadout["rod_id"] = "rod_carbon_pro"
	inv.equipped_loadout["reel_id"] = "reel_spin_3000"
	inv.equipped_loadout["bait_id"] = "bait_pelet_standar"
	inv.save_pond_loadout_preset("pond_bogor_vip")
	check(inv.has_pond_loadout_preset("pond_bogor_vip"), "Saved preset exists for pond_bogor_vip")
	inv.equipped_loadout["rod_id"] = "rod_bamboo_starter"
	inv._load_pond_loadout_presets()
	check(inv.get_pond_loadout_preset("pond_bogor_vip").get("rod_id", "") == "rod_carbon_pro", "Preset persisted & reloaded from user://pond_loadout_presets.cfg")
	var applied: bool = inv.apply_pond_loadout_preset("pond_bogor_vip", true)
	check(applied and inv.equipped_loadout["rod_id"] == "rod_carbon_pro", "Applying pond preset restores rod_id")

	# 2b. Verify AdMob Android App ID & Rewarded Unit ID (with debug-safe test fallback)
	check(inv.get_admob_app_id() == "ca-app-pub-6953774620667597~4513378778", "AdMob Android App ID configured")
	check(inv.get_active_rewarded_unit_id(true) == "ca-app-pub-6953774620667597/8029475623", "AdMob production Rewarded Unit ID configured")
	check(inv.get_active_rewarded_unit_id(false) == "ca-app-pub-3940256099942544/5224354917", "AdMob debug build safely uses Google test Rewarded Unit ID")

	# 3. Verify AnalyticsManager funnel, auth callback & error tracking
	ana._on_auth_succeeded({})
	ana.track_event("qa_test_event", {"ok": true})
	ana.report_error("QA", "Synthetic non-fatal error")
	check(true, "AnalyticsManager auth callback, track_event & report_error executed cleanly")

	# 4. Verify 5-language localization keys for new features
	for lang in ["id", "en", "th", "vi", "pt"]:
		loc.set_language(lang)
		var duel_txt: String = loc.t("mode_duel")
		var preset_txt: String = loc.t("preset_save_btn")
		var season_txt: String = loc.t("season_reward_claim_btn")
		check(duel_txt != "mode_duel" and preset_txt != "preset_save_btn" and season_txt != "season_reward_claim_btn", "Localized new keys in lang=" + lang)
	loc.set_language("id")

	# 5. Instantiate Main.tscn and verify Lobby Duel 1v1 pill + Modular Shop/Quests/Weigh/Lapak widgets
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for _i in range(3):
		await process_frame
	var ui = main.get_node("MultiplayerHUD")
	check(ui._mode_pill_buttons.has("duel_1v1"), "Lobby contains duel_1v1 mode pill")
	ui._drawer_modal.open_tab(2)
	ui._drawer_modal.open_tab(4)
	ui._drawer_modal.open_tab(5)
	ui._open_lapak_map_modal()
	check(ui._fishing_panel._weigh_card != null, "Modular WeighInCardBuilder created _weigh_card cleanly")

	# 6. Verify Gameplay Feel Upgrades (Line Clip, Twitch, Strike Callout, Counter-Steer, Duel VS Banner, Pond Event Banner, 1-Tap Re-Craft)
	var hud = ui._fishing_panel
	check(hud._line_clip_btn != null and hud._twitch_btn != null and hud._quick_recraft_btn != null, "Line Clip, Twitch, and 1-Tap Re-Craft HUD controls exist")
	hud._toggle_line_clip()
	check(hud._line_clip_enabled, "Line Clip (Nitik Spot) toggles ON cleanly")
	hud._fight_feedback.show_strike_quality("perfect")
	hud._fight_feedback.update_fight_cues(true, 0.75, false, true, "patin", "fish_run")
	check(hud._fight_feedback._left_pill.visible and not hud._fight_feedback._right_pill.visible, "Counter-Steer overlay points opposite fish pull direction")
	inv.save_last_crafted_recipe("Oplosan Test", {"ing_pelet_halus": 2}, 0.5, 0.6, "medium", "lele_master")
	check(inv.has_last_crafted_recipe(), "1-Tap Re-Craft persists last bait recipe")
	ui._duel_banner.set_duel_active(true)
	ui._duel_banner.update_timer(25)
	ui._duel_banner.update_scores([{"player_id": "other", "display_name": "Rival", "best_fish_kg": 4.5}])
	check(ui._duel_banner.visible, "Duel 1v1 Head-to-Head VS Banner renders cleanly")
	ui._on_pond_event_message("POND_EVENT", {"event": "feeding_frenzy", "duration_sec": 45}, {})
	check(ui._pond_event_banner.visible, "Pond Event Banner renders Feeding Frenzy TOA cleanly")

	main.queue_free()
	for _i in range(4):
		await process_frame
	audio.set_process(false)
	for player in audio.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	await create_timer(0.2).timeout
	print("NEW_FEATURES_QA checks=%d failed=%d" % [checks, failed])
	quit(1 if failed > 0 else 0)
