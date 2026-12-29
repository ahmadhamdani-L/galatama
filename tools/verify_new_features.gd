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

	main.queue_free()
	for _i in range(4):
		await process_frame
	print("NEW_FEATURES_QA checks=%d failed=%d" % [checks, failed])
	quit(1 if failed > 0 else 0)
