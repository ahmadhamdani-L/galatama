extends SceneTree
## End-to-end verification of first-launch device detection, automatic ID issuance,
## full practice tutorial (valid catch + all failure/foul-hook recoveries + 12-case quiz),
## and returning-device persistence across restarts.
## Pass --phase=first (fresh HOME) then --phase=second (same HOME) and optional --server=URL, --capture-dir=DIR.

var _failed := 0
var _checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, msg: String) -> void:
	_checks += 1
	if ok:
		print("  OK: ", msg)
	else:
		_failed += 1
		printerr("  FAIL: ", msg)


func _snap(dir_path: String, filename: String) -> void:
	if dir_path.is_empty() or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	if img != null:
		img.save_png(dir_path + "/" + filename)
		print("  SNAP_OK: ", filename)


func _run() -> void:
	var phase := "first"
	var srv_url := ""
	var cap_dir := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--phase="):
			phase = arg.trim_prefix("--phase=").strip_edges()
		elif arg.begins_with("--server="):
			srv_url = arg.trim_prefix("--server=").strip_edges()
		elif arg.begins_with("--capture-dir="):
			cap_dir = arg.trim_prefix("--capture-dir=").strip_edges()

	if DisplayServer.get_name() != "headless":
		root.size = Vector2i(1280, 720)

	var net = root.get_node("NetworkManager")
	if not srv_url.is_empty():
		net.configure_server_url(srv_url)

	# Boot through the real main scene (BootSplash.tscn -> Main.tscn)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	var t0 := Time.get_ticks_msec()
	while (current_scene == null or current_scene.name != "Main") and Time.get_ticks_msec() - t0 < 8000:
		await process_frame
	_check(current_scene != null and current_scene.name == "Main", "BootSplash transitioned cleanly to Main.tscn")
	if current_scene == null or current_scene.name != "Main":
		quit(1)
		return

	await create_timer(0.45).timeout
	var onboarding = root.get_node("PlayerOnboarding")
	var auth = root.get_node("AuthenticationManager")
	var room = root.get_node("RoomManager")
	var ui = current_scene.get_node("MultiplayerHUD")
	var tut = ui._tutorial_overlay
	var hud = ui._fishing_panel
	var racik = ui._racik_overlay
	var fish = current_scene.get_node("GameplayControllers/FishingController")
	var fight = current_scene.get_node("GameplayControllers/FightController")

	if phase == "second":
		print("=== PHASE 2: RETURNING DEVICE CHECK ===")
		_check(onboarding.local_id.begins_with("GT-") and onboarding.local_id.length() == 17, "Persisted local_id retained: " + onboarding.local_id)
		_check(onboarding.status == "done", "Tutorial status persisted as done: " + onboarding.status)
		_check(room.current_mode == room.GameMode.NONE, "Returning player lands on Auth/Lobby instead of repeating tutorial")
		_check(ui._auth_panel.visible, "Auth panel visible for returning player")
		_check(ui._auth_id_lbl != null and ui._auth_id_lbl.text.find(onboarding.local_id) != -1, "Auth screen displays player ID: " + (ui._auth_id_lbl.text if ui._auth_id_lbl != null else ""))
		if not srv_url.is_empty():
			_check(not onboarding.online_id.is_empty(), "Online guest ID persisted across restart: " + onboarding.online_id)
		_cleanup_and_quit()
		return

	print("=== PHASE 1: FIRST LAUNCH & FULL TUTORIAL E2E ===")
	_check(onboarding.local_id.begins_with("GT-") and onboarding.local_id.length() == 17, "Instant local ID generated on first launch: " + onboarding.local_id)
	if not srv_url.is_empty():
		var w := 0.0
		while onboarding.online_id.is_empty() and w < 4.0:
			await create_timer(0.1).timeout
			w += 0.1
		_check(not onboarding.online_id.is_empty(), "Background online guest account prepared automatically: " + onboarding.online_id)
		_check(auth.has_saved_guest_credentials(), "Encrypted guest credentials saved without replacing returning logins")

	_check(room.current_mode == room.GameMode.SINGLEPLAYER_PRACTICE, "New device auto-entered practice pond")
	_check(room.local_station_id == 13, "New player auto-seated at Lapak 13")
	_check(tut.visible and tut.current_step == tut.Step.BAIT, "Tutorial auto-started at Step.BAIT")
	_check(tut._title.text.find(onboarding.local_id) != -1, "Tutorial welcome banner displays instant local ID: " + tut._title.text)
	await _snap(cap_dir, "onboard_01_first_launch_welcome.png")

	# Step: Open Racik Umpan -> tutorial must stay visible ON TOP of Racik overlay!
	ui._open_racik_umpan_scene()
	await create_timer(0.25).timeout
	_check(racik.visible and tut.visible and tut.current_step == tut.Step.MIX, "Tutorial remains visible over Racik Umpan at Step.MIX")
	_check(tut._target == racik._campur_btn, "Gold pointer targets Campur button before mixing")
	await _snap(cap_dir, "onboard_02_racik_overlay_step.png")

	# Mix bait -> mix_changed advances pointer to Pasang ke Kail
	racik._on_campur_pressed()
	await create_timer(0.15).timeout
	_check(racik._has_mixed_current and tut._target == racik._pasang_btn, "mix_changed advanced tutorial target to Pasang ke Kail")

	# Close Racik and simulate real bait attachment + cast + wait + cues + bite
	racik.close_racik_mode()
	await create_timer(0.15).timeout
	fish.bait_attached.emit({"player_id": "offline_local", "bait_id": "bait_oplosan_offline"})
	_check(tut.current_step == tut.Step.CAST, "bait_attached advanced tutorial to Step.CAST")

	fish.cast_accepted.emit("offline_local", Vector3(0, 0, -4), "enc_1", 12.0, "mid_zone")
	_check(tut.current_step == tut.Step.WAIT, "cast_accepted advanced tutorial to Step.WAIT")

	fish.feeding_cue_received.emit("false_line_rub", "investigating", 0.9)
	_check(tut._title.text.find("tersenggol") != -1, "false_line_rub cue explained cleanly")

	fish.feeding_cue_received.emit("fish_rejected_bait", "rejected", 0.8)
	_check(tut._title.text.find("Belum dimakan") != -1, "fish_rejected_bait cue explained cleanly")

	fish.bite_detected.emit("enc_1", "strong", 1800)
	_check(tut.current_step == tut.Step.STRIKE, "bite_detected advanced tutorial to Step.STRIKE")

	# Test ALL failure recovery events (snapped line, broken rod, bawal teeth, slack escape, missed bite, illegal bait)
	for ev_pair in [
		["line_snapped", "line_overtension", "Senar putus"],
		["rod_snapped", "rod_overload_mismatch", "Joran patah"],
		["line_snapped", "bawal_teeth_cut", "bawal"],
		["fish_escaped", "hook_pulled_slack", "kendur"],
		["bite_missed", "late_strike", "Terlambat"],
	]:
		fight.fight_event_triggered.emit(ev_pair[0], {"player_id": "offline_local", "reason": ev_pair[1]})
		_check(tut.current_step == tut.Step.BAIT and tut._title.text.to_lower().find(String(ev_pair[2]).to_lower()) != -1,
			"Failure guidance shown for %s/%s -> %s" % [ev_pair[0], ev_pair[1], tut._title.text])

	fish.rule_violation_received.emit({"violation": "illegal_bait"})
	_check(tut._title.text.find("tidak diizinkan") != -1, "illegal_bait violation recovery shown")

	# Hooked -> Fight cues -> Net ready
	fish.hook_resolved.emit("offline_local", true, "", "mouth", false)
	_check(tut.current_step == tut.Step.FIGHT, "hook_resolved advanced to Step.FIGHT")
	fight.fight_state_updated.emit({"tension": 0.90, "rod_stress_ratio": 0.5, "phase": "fish_run", "can_land": false})
	_check(tut._title.text.find("berbahaya") != -1, "High tension danger warning shown during fight")
	fight.fight_state_updated.emit({"tension": 0.45, "rod_stress_ratio": 0.1, "phase": "exhausted", "can_land": true})
	_check(tut.current_step == tut.Step.NET, "can_land advanced tutorial to Step.NET")

	# Foul hook MUST NOT graduate tutorial!
	hud._on_landing_completed({"player_id": "offline_local", "species_name": "Lele Galatama", "weight_kg": 4.2, "hook_location": "dorsal_fin", "is_valid_catch": false, "referee_notes": "Kail di sirip"})
	fish.landing_completed.emit({"player_id": "offline_local", "species_name": "Lele Galatama", "weight_kg": 4.2, "hook_location": "dorsal_fin", "is_valid_catch": false})
	_check(tut.current_step == tut.Step.WEIGH and onboarding.status == "learning", "Foul-hooked catch stays in learning (does NOT graduate)")
	hud._dismiss_weigh_card()
	_check(tut.current_step == tut.Step.BAIT and tut._title.text.find("tidak sah") != -1, "Closing foul-hook weigh card explains foul_hook & prompts retry")

	# Valid mouth-hooked catch -> graduates basic tutorial cleanly without blocking free play!
	hud._on_landing_completed({"player_id": "offline_local", "species_name": "Lele Galatama", "weight_kg": 5.4, "hook_location": "mouth", "is_valid_catch": true, "gold_awarded": 120, "xp_awarded": 45})
	fish.landing_completed.emit({"player_id": "offline_local", "species_name": "Lele Galatama", "weight_kg": 5.4, "hook_location": "mouth", "is_valid_catch": true})
	_check(tut.current_step == tut.Step.WEIGH and onboarding.status == "done", "Valid mouth-hooked catch checkpoints status=done")
	hud._dismiss_weigh_card()
	await create_timer(0.15).timeout
	_check(onboarding.status == "done" and tut.completed and not tut.visible, "First valid catch graduates tutorial cleanly to free play")

	# Incident-based first-time lessons fire ONCE after graduation (never nag twice!)
	fight.fight_event_triggered.emit("line_snapped", {"player_id": "offline_local", "reason": "line_overtension"})
	_check(tut.visible and tut._incident_mode and tut._title.text.find("Senar putus") != -1, "First post-tutorial line_snapped triggers contextual incident lesson")
	tut.dismiss_and_mark_done()
	_check(not tut.visible, "Incident lesson dismisses cleanly")
	fight.fight_event_triggered.emit("line_snapped", {"player_id": "offline_local", "reason": "line_overtension"})
	_check(not tut.visible, "Second line_snapped does NOT repeat seen incident lesson")

	# Open full 12-case Situation Quiz anytime from Panduan / Guide menu!
	tut.open_situation_quiz()
	await create_timer(0.15).timeout
	_check(tut.current_step == tut.Step.REVIEW and tut.blocks_gameplay(), "open_situation_quiz() opens 12-case Situation Quiz from Guide menu")
	await _snap(cap_dir, "onboard_03_situation_quiz.png")

	# Complete all 12 situation quiz cases (verify wrong answer blocked, right answer unlocks Next)
	var lessons = load("res://scripts/ui/FishingLessons.gd")
	for idx in lessons.CASES.size():
		var c: Dictionary = lessons.get_case(idx)
		var correct_idx: int = int(c["correct"])
		var wrong_idx: int = 1 - correct_idx
		tut._answers[wrong_idx].pressed.emit()
		_check(tut._next.disabled, "Quiz %02d/12 blocks Next on wrong answer" % (idx + 1))
		tut._answers[correct_idx].pressed.emit()
		_check(not tut._next.disabled, "Quiz %02d/12 unlocks Next on right answer (%s)" % [idx + 1, String(c["title"])])
		tut._next.pressed.emit()

	_check(onboarding.status == "done" and tut.completed and not tut.visible, "All 12 situations completed from Guide -> overlay closed cleanly")
	_cleanup_and_quit()


func _cleanup_and_quit() -> void:
	var am = root.get_node_or_null("AudioManager")
	if am != null:
		am.set_pond_ambience_active(false)
		am.set_lobby_bgm_active(false)
		am.set_process(false)
		for player in am.find_children("*", "AudioStreamPlayer", true, false):
			player.stop()
	var net = root.get_node_or_null("NetworkManager")
	if net != null:
		net.disconnect_cleanly()
	if current_scene != null:
		current_scene.queue_free()
	await create_timer(0.25).timeout
	print("ONBOARDING_TUTORIAL_SUMMARY: checks=%d failed=%d" % [_checks, _failed])
	quit(0 if _failed == 0 else 1)
