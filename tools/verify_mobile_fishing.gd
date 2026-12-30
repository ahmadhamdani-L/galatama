extends SceneTree
## Run via tools/run_fishing_qa.sh to isolate the game's user data.
## Use --fixed-fps 60 for deterministic motion and timing.
var failed := 0
var checks := 0
var jerks := 0
var excessive := false
var pulses := []


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL ", description)


func touch(index: int, pos: Vector2, down: bool, canceled := false) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = pos
	ev.pressed = down
	ev.canceled = canceled
	root.push_input(ev, true)


func drag(index: int, pos: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = pos
	root.push_input(ev, true)


func frames(n: int) -> void:
	for i in n:
		await process_frame


func screenshot(file: String) -> void:
	if DisplayServer.get_name() != "headless" and "--capture" in OS.get_cmdline_user_args():
		var folder := ProjectSettings.globalize_path("res://../captures/")
		DirAccess.make_dir_recursive_absolute(folder)
		if root.get_texture().get_image().save_png(folder + file + ".png") != OK:
			printerr("Could not save ", file)
			failed += 1


func _run() -> void:
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await frames(3)
	var room = root.get_node("RoomManager")
	var ui = main.get_node("MultiplayerHUD")
	var hud = ui._fishing_panel
	var fish = main.get_node("GameplayControllers/FishingController")
	var fight = main.get_node("GameplayControllers/FightController")
	var motion = root.get_node("MotionFishingController")
	var haptic = root.get_node("HapticManager")
	motion.enabled = true
	motion.sensitivity = 1.0
	motion.jerk_detected.connect(func(_strength, too_strong): jerks += 1; excessive = too_strong)
	var rest := Vector3(0, 5.886, 7.848)
	motion.sample(Vector3.ZERO, Vector3.ZERO, 0.016, true)
	check(not motion.calibrated, "missing sensor")
	for i in 50:
		motion.sample(rest * (1.0 + 0.02 * sin(i)), Vector3.ZERO, 1.0/60, true)
	check(motion.calibrated and jerks == 0, "calibration and noise rejection")
	for i in 12:
		motion.sample(rest * 1.32, Vector3.ZERO, 1.0/60, true)
	check(jerks == 1 and not excessive and motion.lift > 0.2, "gentle strike and cooldown")
	for i in 60:
		motion.sample(rest, Vector3.ZERO, 1.0/60, true)
	for i in 12:
		motion.sample(rest * 0.68, Vector3.ZERO, 1.0/60, true)
	check(jerks == 1 and motion.lift < 0, "lowering")
	motion.calibrate()
	haptic.haptics_enabled = true
	haptic.intensity = 0.8
	haptic.pulse_requested.connect(func(ms, power): pulses.append([ms, power]))
	haptic.fish_pull(1.0, 0.4)
	haptic.fish_pull(1.0, 0.4)
	check(pulses.size() == 1, "haptic rate limit")
	haptic._free_at = 0
	haptic.fish_pull(7.2, 0.8)
	check(pulses.size() == 2 and pulses[1][0] > pulses[0][0] and pulses[1][1] > pulses[0][1], "size-dependent haptics")
	haptic.haptics_enabled = false
	haptic.fish_bite()
	check(pulses.size() == 2, "haptic switch")
	haptic.haptics_enabled = true
	haptic.reset_fight()
	haptic._free_at = 0
	haptic.line_warning(0.85)
	var interval: int = haptic._warning_at - Time.get_ticks_msec()
	haptic._warning_at = 0
	haptic._free_at = 0
	haptic.line_warning(0.99)
	check(interval > haptic._warning_at - Time.get_ticks_msec(), "faster warning near limit")
	haptic.reset_fight()
	haptic._free_at = 0
	haptic.update_fight(0.65, 1.4, 0.8, 0.5, 5.8, "fish_run", 0.5, 0.4)
	check(haptic.last_pattern == "headshake", "sprint triggers fight pulse")
	haptic.reset_fight()
	var replay = fight.get_script().new()
	haptic._free_at = 0
	replay._on_ws_message("FIGHT_STATE", {"encounter_id":"sample", "size_tier":"babon",
		"fish_pull_dir":"left", "fish_pull_axis":-0.82, "tension":0.96, "rod_load_ratio":0.87}, {})
	check(replay.current_fish_pull_dir == -0.82 and haptic._mass == 1.0, "server pull axis and size tier")
	check(haptic.last_pattern == "critical_warning", "server tension triggers warning")
	replay.free()
	haptic.reset_fight()

	ui._on_offline_practice_pressed()
	ui._tutorial_overlay.hide()
	await frames(36)
	screenshot("idle")
	var player = room._local_player
	var orbit = player._camera_pivot
	var camera: Camera3D = player.get_camera_3d()
	var stick: Vector2 = ui._joystick.get_global_rect().get_center()
	room.request_stand_station()
	await frames(8)
	var origin: Vector3 = player.global_position
	touch(0, stick, true)
	drag(0, stick + Vector2(46, 0))
	await frames(8)
	check((player.global_position - origin).dot(camera.global_basis.x) > 0.08, "walk to screen right")
	ui.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(player.mobile_input_vector == Vector2.ZERO, "focus loss stops walking")
	touch(0, stick, false)
	for id in [13, 38]:
		room.request_sit_station(id)
		await frames(15)
		check(player.camera_relative(Vector2.RIGHT).dot(camera.global_basis.x) > 0.98, "camera-relative right")
		hud._aim_Angle_rad = 0.0
		hud.apply_joystick_aim(1.0, 0.2)
		check(hud._aim_Angle_rad * camera.global_basis.x.x > 0, "aim on bank %s" % id)
	var yaw0: float = orbit.yaw
	touch(0, stick, true)
	drag(0, stick + Vector2(46, 0))
	check(hud.stick.x > 0.5 and orbit._fingers.is_empty(), "joystick owns pointer")
	touch(1, Vector2(590, 340), true)
	drag(1, Vector2(680, 385))
	check(orbit.yaw != yaw0 and orbit.pitch > 0 and hud.stick.x > 0.5, "orbit and stick simultaneous")
	touch(2, Vector2(760, 385), true)
	var yaw1: float = orbit.yaw
	drag(2, Vector2(910, 385))
	check(orbit.zoom < 1.0 and orbit.yaw == yaw1, "pinch without yaw")
	touch(1, Vector2(680, 385), false)
	touch(0, stick, false)
	touch(2, Vector2(910, 385), false)
	check(hud.stick == Vector2.ZERO and orbit._fingers.is_empty(), "pointer release")
	orbit.rotate_view(Vector2(8000, 4000))
	check(orbit.pitch <= 0.86, "pitch limit")
	orbit.yaw = 0.0 # looking back toward the water with the camera under the south roof
	orbit.zoom = 3.2
	await frames(30)
	check(camera.global_position.y > 0.3 and camera.global_position.y < 3.85, "ground and roof clearance")
	orbit.zoom = 1.0
	room.request_sit_station(13)
	await frames(15)
	var far: Vector3 = room.get_station_world_position(38)
	room._upsert_remote_player({"player_id": "qa", "station_id": 38, "x": far.x, "z": far.z,
		"has_bobber": true, "bobber_z": far.z * 0.4, "fishing_state": "fighting"})
	var remote = room._remote_players.qa
	check(remote._distant.visible and remote._distant.mesh != null and remote._humanoid == null, "distant mesh")
	remote.apply_station_update(14, room.get_station_world_position(14), room.get_station_yaw(14))
	check(not remote._distant.visible and remote._fishing_rig.is_fighting and remote._fishing_rig.has_bobber, "near rig restores fight")
	remote.apply_station_update(38, far, room.get_station_yaw(38))
	remote.on_remote_fight_event("fish_escaped")
	remote.apply_station_update(14, room.get_station_world_position(14), room.get_station_yaw(14))
	check(not remote._fishing_rig.has_bobber and not remote.is_fighting_remote, "distant loss clears rig")
	room._remote_players.erase("qa")
	remote.queue_free()
	ui._open_rules_and_settings_modal()
	await frames(8)
	screenshot("settings")
	check(player.controls_blocked, "settings block gameplay")
	ui._close_rules_modal()
	ui._open_racik_umpan_scene()
	await frames(30)
	var bait = ui._racik_overlay
	var carousel = bait._carousel
	screenshot("bait")
	var center: Vector2 = carousel.get_global_rect().get_center()
	touch(0, center + Vector2.RIGHT * 100, true)
	drag(0, center - Vector2.RIGHT * 130)
	touch(0, center - Vector2.RIGHT * 130, false)
	await frames(28)
	check(carousel.index > 0 and absf(carousel.get_child(carousel.index).get_global_rect().get_center().x - center.x) < 2.0, "carousel snap")
	carousel.choose(0)
	await frames(25)
	var initial: int = bait._selected_qty.ing_pelet_halus
	bait._add.pressed.emit()
	check(bait._selected_qty.ing_pelet_halus == initial + 1, "carousel controls recipe")
	bait.close_racik_mode()
	await frames(2)
	fish.request_attach_bait("bait_pelet_standar")
	var gold: Vector2 = hud._btn_cast.get_global_rect().get_center()
	touch(0, gold, true)
	check(hud._charging_cast, "touch starts charge")
	touch(0, gold, false, true)
	check(not hud._charging_cast and fish.hook_baited and fish._offline_phase.is_empty(), "canceled touch keeps bait")
	fish.request_cast(0.4)
	fish.request_hook()
	check(fish._offline_phase.is_empty(), "early strike misses")
	fish.request_attach_bait()
	fish.request_cast(0.4)
	fish._offline_timer = 0.01
	await frames(2)
	check(fish._offline_phase == "biting", "late strike fixture")
	fish._offline_timer = 0.01
	await frames(2)
	fish.request_hook()
	check(fish._offline_phase.is_empty(), "late strike misses")
	await frames(115) # Allow time to bait the next hook after the miss notification.
	fish.request_attach_bait()
	fish.request_cast(0.55)
	Input.set_accelerometer(rest)
	await frames(171)
	check(hud._phase_mode == "biting" and motion.calibrated, "practice bite")
	check(hud._wait_top_lbl.size.x > 100 and hud._wait_bottom_lbl.size.x > 100, "bite prompts fit")
	screenshot("bite")
	Input.set_accelerometer(rest * 1.32)
	await frames(8)
	Input.set_accelerometer(rest)
	check(fish._offline_phase == "fight" and hud._phase_mode == "fighting", "sensor hook in gameplay")
	await frames(50)
	screenshot("fight")
	var viewport := root.get_visible_rect()
	for control in [hud._btn_cast, hud._fight_telemetry_pill, hud._pump_rod_btn, hud._steer_left_btn]:
		check(viewport.encloses(control.get_global_rect()), "fight control in viewport " + control.name)
	Input.set_accelerometer(rest * 0.70)
	await frames(10)
	check(fight.current_rod_angle < 40, "lower rod with motion")
	var reel_allowed: bool = fight.current_phase != "fish_run" and fight.current_tension < 0.76 and not fight.can_land
	check((fight.current_reel_rate > 0.4) == reel_allowed, "reel only when safe during " + fight.current_phase)
	fish.request_cancel_cast()
	Input.set_accelerometer(rest)
	fish.request_attach_bait()
	fish.request_cast(0.4)
	await frames(170)
	Input.set_accelerometer(rest * 2.1)
	await frames(10)
	check(excessive and fish._offline_phase.is_empty(), "excessive strike misses")
	Input.set_accelerometer(Vector3.ZERO)
	fish.request_attach_bait()
	fish.request_cast(0.4)
	await frames(170)
	touch(0, gold, true)
	touch(0, gold, false)
	await frames(4)
	check(fish._offline_phase == "fight", "manual fallback")
	fish._practice_distance = 1.7
	await frames(6)
	fish.request_landing()
	await frames(30)
	check(hud._weigh_card.visible and haptic.last_pattern.begins_with("land_"), "landing verdict")
	screenshot("landing")
	var audio = root.get_node("AudioManager")
	audio.set_lobby_bgm_active(false)
	audio.set_pond_ambience_active(false)
	audio.stop_fight_loops()
	for sound in audio.find_children("*", "AudioStreamPlayer", true, false):
		sound.stop()
	main.queue_free()
	OS.delay_msec(120) # Allow the dummy audio thread to release queued playback handles.
	await frames(6)
	print("FISHING_QA checks=", checks, " failures=", failed)
	quit(1 if failed else 0)
