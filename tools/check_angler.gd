extends SceneTree

func _initialize():
	call_deferred("run")

func pause(seconds):
	await create_timer(seconds).timeout

func run():
	change_scene_to_file("res://scenes/main/Main.tscn")
	await scene_changed
	await process_frame
	var ui = current_scene.get_node("MultiplayerHUD")
	ui._on_offline_practice_pressed()
	var hud = ui._fishing_panel
	var fishing = hud.fishing_ctrl
	var player = root.get_node("RoomManager")._local_player
	var anim = player._humanoid._anim_player
	await pause(0.9)
	assert(anim.has_animation("stand_hook_setting"))
	fishing.request_attach_bait()
	await pause(1.6)
	hud._on_primary_gold_down()
	await pause(0.45)
	hud._on_primary_gold_up()
	await pause(1.25)
	hud._on_reel_secondary_pressed()
	await pause(0.52)
	assert(anim.assigned_animation == "retrieve_line")
	await pause(0.88)
	assert(not player._fishing_rig.has_bobber)
	for standing in [false, true]:
		if standing:
			hud._stance_button.pressed.emit()
			await pause(0.65)
		assert(player.is_standing_cast() == standing and player.seated_station_id == 13)
		var prefix = "stand_" if standing else ""
		fishing.request_attach_bait()
		await pause(0.55)
		assert(anim.assigned_animation == prefix + "bait_change")
		await pause(1.05)
		hud._on_primary_gold_down()
		await pause(0.75)
		assert(anim.assigned_animation == prefix + "casting_prepare")
		hud._on_primary_gold_up()
		await pause(0.22)
		assert(anim.assigned_animation == prefix + "casting_release")
		await pause(2.9)
		assert(hud._phase_mode == "biting")
		hud._on_primary_gold_down()
		hud._on_primary_gold_up()
		await pause(0.25)
		assert(anim.assigned_animation == prefix + "hook_setting")
		await pause(0.52)
		hud._on_primary_gold_down()
		await pause(1.1)
		if not standing:
			hud._on_primary_gold_up()
			fishing._practice_idle = 7.9
			await pause(0.32)
			assert(anim.assigned_animation == "lost_fish")
			await pause(1.25)
		else:
			var waited := 0.0
			while waited < 9.5 and not hud.fight_ctrl.can_land:
				await pause(0.05)
				waited += 0.05
			assert(hud.fight_ctrl.can_land)
			hud._on_primary_gold_up()
			await pause(0.6)
			hud._on_primary_gold_down()
			await pause(0.4)
			assert(anim.assigned_animation == "stand_fish_landing")
			await pause(1.1)
	print("PASS angler motion")
	var am = root.get_node_or_null("AudioManager")
	if am != null:
		am.set_pond_ambience_active(false)
		for p in am._sfx_pool:
			if p != null:
				p.stop()
	if current_scene != null:
		current_scene.queue_free()
	await pause(0.12)
	quit()
