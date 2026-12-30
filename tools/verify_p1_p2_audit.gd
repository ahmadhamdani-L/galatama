extends SceneTree
## Empirical verification of P1 (#1-#6) and P2 (#7-#12) gameplay audit checklist.

var _checks := 0
var _failed := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if ok:
		print("  OK: ", msg)
	else:
		_failed += 1
		printerr("  FAIL: ", msg)

func _run() -> void:
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	var rm = root.get_node("RoomManager")
	var ui = main.get_node("MultiplayerHUD")
	var hud = ui._fishing_panel
	var racik = ui._racik_overlay
	var solo = ui._solo_cup_widget
	var npc = ui._npc_interactor
	var fc = main.get_node("GameplayControllers/FishingController")
	var ft = main.get_node("GameplayControllers/FightController")

	rm.start_singleplayer_practice()
	rm.request_sit_station(13)
	ui._tutorial_overlay.dismiss_and_mark_done()
	await process_frame

	# #2: Strike quality unified at 0.9s
	fc._offline_phase = "biting"
	fc.active_encounter_id = "offline_enc"
	fc._practice_bite_elapsed = 0.90
	fc.last_cast_distance_m = 13.0
	fc.state_machine.force_state(fc.FishingStateMachineScript.State.BITING)
	fc.request_hook()
	_check(fc.last_strike_quality == "perfect" and is_equal_approx(fc._practice_fish_stamina, 0.88),
		"#2 Strike at 0.9s unifies label=perfect & stamina=0.88")

	# #3: Offline chum quota 3 -> 2 -> 1 -> 0 & disabled on 4th
	fc._reset_local_state()
	fc._practice_chum_used = 0
	hud._chum_used_local = 0
	hud._refresh_chum_button()
	var counts: Array[int] = []
	for i in 4:
		fc.request_chum_boman(0.0, 0.55)
		counts.append(fc._practice_chum_used)
	_check(counts == [1, 2, 3, 3] and hud._chum_btn.disabled and hud._chum_btn.text.find("0") != -1,
		"#3 Chum quota decrements 3->2->1->0 and disables button at 0 (%s, '%s')" % [str(counts), hud._chum_btn.text])

	# #4: Twitch accelerates offline bite by 0.70s (even on fresh startup!)
	fc._offline_phase = "waiting_bite"
	fc._offline_timer = 4.0
	var tw_ok: bool = fc.perform_twitch()
	_check(tw_ok and is_equal_approx(fc._offline_timer, 3.3),
		"#4 Offline twitch reduces bite timer by 0.70s (%.2f)" % fc._offline_timer)

	# #5: Two recipes on same pond & zone produce observable wait, rejection, and species differences
	rm.current_pond_id = "pond_jakarta_lele"
	var fit_wait_sum := 0.0
	var fit_rej := 0
	var fit_catfish := 0
	fc.apply_offline_crafted_profile({
		"aroma_label": "Amis Gurih", "texture_label": "Lembut", "pond_fit": 86,
		"rejection_chance": 0.0, "ingredient_ids": ["ing_pelet_halus", "ing_cacing_kalung", "ing_essen_lele"],
	}, {"ing_pelet_halus": 2, "ing_cacing_kalung": 2, "ing_essen_lele": 1}, 0.48, 0.62, "medium")
	for i in 40:
		fc.hook_baited = true
		fc.current_bait_id = "bait_oplosan_offline"
		fc.request_cast(0.55, 0.0, 42.0)
		fit_wait_sum += fc._practice_wait_total
		if fc._practice_pending_reject: fit_rej += 1
		if fc.active_fish_family == "catfish": fit_catfish += 1
	var bad_wait_sum := 0.0
	var bad_rej := 0
	var bad_carp_patin := 0
	fc.apply_offline_crafted_profile({
		"aroma_label": "Manis Santan", "texture_label": "Rapuh", "pond_fit": 36,
		"rejection_chance": 0.25, "ingredient_ids": ["ing_roti_santan", "ing_jagung_manis", "ing_vanili_wangi"],
	}, {"ing_roti_santan": 2, "ing_jagung_manis": 2, "ing_vanili_wangi": 1}, 0.72, 0.28, "large")
	for i in 40:
		fc.hook_baited = true
		fc.current_bait_id = "bait_oplosan_offline"
		fc.request_cast(0.55, 0.0, 42.0)
		bad_wait_sum += fc._practice_wait_total
		if fc._practice_pending_reject: bad_rej += 1
		if fc.active_fish_family in ["carp", "patin"]: bad_carp_patin += 1
	print("  RECIPE_CMP high_fit(wait=%.2fs rej=%d/40 catfish=%d/40) vs low_fit(wait=%.2fs rej=%d/40 carp+patin=%d/40)" % [
		fit_wait_sum / 40.0, fit_rej, fit_catfish, bad_wait_sum / 40.0, bad_rej, bad_carp_patin])
	_check((fit_wait_sum / 40.0) < (bad_wait_sum / 40.0) - 2.0 and fit_rej < bad_rej and fit_catfish > 22 and bad_carp_patin > 18,
		"#5 Two recipes on same pond/zone produce measurably different wait, rejections & species")

	# #6: Proven recipe saves & restores ingredients, liquid, knead, and bait_size
	fc.apply_offline_crafted_profile({
		"aroma_label": "Amis Gurih", "texture_label": "Kalis", "pond_fit": 88,
		"ingredient_ids": ["ing_pelet_halus", "ing_cacing_kalung"],
	}, {"ing_pelet_halus": 3, "ing_cacing_kalung": 2}, 0.42, 0.76, "large")
	fc.hook_baited = true
	fc.current_bait_id = "bait_oplosan_offline"
	fc.current_bait_size = "large"
	fc.current_bait_label = "Amis Gurih (Kalis)"
	fc.request_cast(0.55, 0.0, 42.0)
	fc.record_fishdex_catch({"is_valid_catch": true, "species_id": "lele_master", "species_name": "Lele Galatama", "weight_kg": 9.95, "length_cm": 80.0})
	racik.fishing_ctrl = fc
	racik._apply_proven_pond_recipe()
	_check(int(racik._selected_qty.get("ing_pelet_halus", 0)) == 3 and int(racik._selected_qty.get("ing_cacing_kalung", 0)) == 2
		and absf(racik._liquid_ratio - 0.42) <= 0.04 and absf(racik._knead_level - 0.76) <= 0.04 and racik._bait_size == "large",
		"#6 Proven recipe restores full ingredients, liquid=%.2f, knead=%.2f, size=%s" % [racik._liquid_ratio, racik._knead_level, racik._bait_size])

	# #7: Fight HUD hides Solo Cup and duplicate tension readout
	hud._phase_mode = "idle"
	hud._on_fight_state_updated({"tension": 0.56, "stamina_ratio": 0.80, "distance_m": 12.0, "drag": 0.5, "phase": "fish_run", "line_out_speed_mps": 1.4, "rod_angle": 45.0, "can_land": false})
	await process_frame
	_check(not solo.visible and not hud._load_label.visible and hud._arc_gauge.visible and hud._fight_hint_pill.visible,
		"#7 Fight HUD hides Solo Cup & duplicate tension label while keeping single arc gauge & action hint")

	# #10 & #11: Solo Cup final results card persists with exact margin, recipe & AI pond event
	hud._phase_mode = "idle"
	solo.start_cup()
	solo._standings["ai_asep"]["best_kg"] = 5.84
	solo._standings["ai_asep"]["count"] = 2
	solo._standings["player"]["best_kg"] = 5.60
	solo._standings["player"]["count"] = 1
	solo._standings["player"]["best_species"] = "Lele Galatama"
	solo._standings["player"]["best_recipe"] = "Amis Gurih (Kalis)"
	solo._trigger_ai_pond_event()
	_check(solo._live_event_line.find("Lapak #") != -1, "#11 AI pond event announces opponent lapak strike: " + solo._live_event_line)
	solo._finish_cup()
	_check(solo.is_results_open() and solo._res_margin_lbl.text.find("0,24 kg") != -1 and solo._res_player_lbl.text.find("Amis Gurih (Kalis)") != -1,
		"#10 Solo Cup results card stays open with exact margin ('0,24 kg') & recipe used")
	solo.close_results()

	# #12: Pak Ujang coffee dialog is honest social interaction
	npc._near_npc = "pak_ujang"
	npc._open_dialog_for_current()
	_check(npc._btn_primary.text.find("5 Menit") == -1 and npc._dialog_body.text.find("refleks") == -1,
		"#12 Pak Ujang coffee dialog matches honest social interaction")
	npc.close_dialog()

	main.queue_free()
	await process_frame
	var audio = root.get_node("AudioManager")
	audio.set_process(false)
	for player in audio.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	await create_timer(0.15).timeout
	print("P1_P2_AUDIT_SUMMARY: checks=%d failed=%d" % [_checks, _failed])
	quit(0 if _failed == 0 else 1)
