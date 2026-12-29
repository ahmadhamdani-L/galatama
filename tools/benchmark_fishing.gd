extends SceneTree
## Run with --path client --rendering-method gl_compatibility --disable-vsync
## --script ../tools/benchmark_fishing.gd -- --profile=mobileqa [--stress]

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	seed(72)
	var start := Time.get_ticks_usec()
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	var ui = main.get_node("MultiplayerHUD")
	ui._on_offline_practice_pressed()
	ui._tutorial_overlay.hide()
	var room = root.get_node("RoomManager")
	var graphics = root.get_node("GraphicsSettingsManager")
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	print("INIT_MS ", (Time.get_ticks_usec() - start) / 1000.0, " resolution ", root.size)
	var scenarios := ["solo", "crowd"]
	if "--stress" in OS.get_cmdline_user_args():
		scenarios.append("rain_fight")
	for scenario in scenarios:
		if scenario == "crowd":
			start = Time.get_ticks_usec()
			for id in range(1, 51):
				if id == 13:
					continue
				var p: Vector3 = room.get_station_world_position(id)
				room._upsert_remote_player({"player_id": str(id), "station_id": id, "x": p.x, "z": p.z,
					"yaw": room.get_station_yaw(id), "rod_equipped": true, "has_bobber": true,
					"bobber_x": p.x, "bobber_z": p.z * 0.32, "fishing_state": "fighting" if id % 4 == 0 else "waiting_bite"})
			print("SPAWN_MS ", (Time.get_ticks_usec() - start) / 1000.0)
		var fish = main.get_node("GameplayControllers/FishingController")
		if scenario == "rain_fight":
			room._arena_node.apply_pond_atmosphere({"weather": "light_rain", "time_of_day": "night"}, room.pond_surface_clues)
			for i in 120:
				await process_frame
		for preset in [0, 1, 2]:
			graphics.apply_preset(preset, false)
			if scenario == "rain_fight":
				fish.request_attach_bait()
				fish.request_cast(0.9)
				fish._offline_timer = 0.01
				while fish._offline_phase == "waiting_bite":
					await process_frame
				fish.request_hook()
				ui._fishing_panel._pumping_rod = true
			for i in 40:
				await process_frame
			var frames: Array[float] = []
			var cpu := 0.0
			var gpu := 0.0
			var elapsed := 0.0
			var rid := root.get_viewport_rid()
			for i in 100:
				var before := Time.get_ticks_usec()
				await process_frame
				var ms := (Time.get_ticks_usec() - before) / 1000.0
				elapsed += ms
				frames.append(ms)
				cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
				gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
			frames.sort()
			var meshes := {}
			var mats := {}
			for m in main.find_children("*", "MeshInstance3D", true, false):
				if m.mesh:
					meshes[m.mesh] = true
					for s in m.mesh.get_surface_count():
						mats[m.get_active_material(s)] = true
			print("BENCH ", JSON.stringify({"scenario": scenario, "remote": room._remote_players.size(), "preset": graphics.preset_name(), "fps": 100000 / elapsed,
				"p95_ms": frames[94], "render_cpu_ms": cpu / 100, "gpu_ms": gpu / 100,
				"calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				"primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
				"static_mib": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576,
				"texture_mib": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576,
				"physics_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000,
				"nodes": get_node_count(), "meshes": meshes.size(), "materials": mats.size()}))
			if scenario == "rain_fight":
				if fish._offline_phase != "fight":
					printerr("Fight ended before sampling finished")
					quit(1)
					return
				fish.request_cancel_cast()
	var audio = root.get_node("AudioManager")
	for sound in audio.find_children("*", "AudioStreamPlayer", true, false):
		sound.stop()
	main.queue_free()
	OS.delay_msec(120)
	for i in 6:
		await process_frame
	quit()
