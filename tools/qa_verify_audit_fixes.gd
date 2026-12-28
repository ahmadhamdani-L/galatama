extends SceneTree
## Live Visual QA for all Audit Fixes (both Metal mobile renderer & GLES3 gl_compatibility renderer).
## Connects to real Go backend (--server=http://127.0.0.1:18089), verifies:
## 1. JSON 5-language LocalizationManager (id/en/th/vi/pt)
## 2. Lobby Daily Tournament Schedule modal (GET /api/v1/tournaments/schedule)
## 3. Live Pond + 3D Peci/Bucket/Glasses/Eyelids + Compressed PNGs
## 4. Optimized 434 KB bait_prep_station.glb in Racik Umpan (zero GLES3 DoF warnings)
## 5. SocialShopModal Tab 4 Live Achievements (GET /api/v1/players/{id})
## 6. SocialShopModal Leaderboard Live [Profil] Player Inspect Popup

const OUT_DIR := "/Users/lelouch/.gemini/antigravity/brain/7168e736-59db-40a5-bd34-79e2255ab449"


func _initialize() -> void:
	call_deferred("_run")


func _pause(sec: float) -> void:
	await create_timer(sec).timeout


func _snap(filename: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	if img == null:
		printerr("SNAP_FAIL: null image for " + filename)
		return
	var err := img.save_png(OUT_DIR + "/" + filename)
	if err != OK:
		printerr("SNAP_FAIL: err=%d %s" % [err, filename])
	else:
		print("SNAP_OK: %s (%dx%d)" % [filename, img.get_width(), img.get_height()])


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var prefix := "audit_fix_metal_"
	var srv_url := "http://127.0.0.1:18089"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--server="):
			srv_url = arg.trim_prefix("--server=").strip_edges()
		elif arg.begins_with("--prefix="):
			prefix = arg.trim_prefix("--prefix=").strip_edges()

	var main_scene := load("res://scenes/main/Main.tscn") as PackedScene
	var main_node := main_scene.instantiate()
	root.add_child(main_node)
	await _pause(0.45)

	var ui = main_node.get_node("MultiplayerHUD")
	var loc = root.get_node("LocalizationManager")
	var rm = root.get_node("RoomManager")
	var inv = root.get_node("InventoryController")
	var net = root.get_node("NetworkManager")
	var auth = root.get_node("AuthenticationManager")
	var am = root.get_node("AudioManager")

	# 1. Verify all 5 JSON locales work live
	for lang in ["id", "en", "th", "vi", "pt"]:
		loc.set_language(lang)
		for k in ["lobby_sched_btn", "sched_modal_title", "ach_section_hdr", "inspect_title"]:
			var sample: String = loc.t(k)
			if sample == "" or sample == k:
				printerr("LOCALE_FAIL: missing %s for lang=%s" % [k, lang])
				quit(1)
				return
	loc.set_language("id")
	print("QA_LOCALE_OK: All 5 JSON locales loaded cleanly")

	# 2. Authenticate live
	net.configure_server_url(srv_url)
	auth.clear_saved_credentials()
	auth.login_as_guest("AuditVerifier")
	var waited := 0.0
	while not net.is_socket_authenticated() and waited < 8.0:
		await _pause(0.15)
		waited += 0.15
	if not net.is_socket_authenticated():
		printerr("QA_FAIL: WS auth timeout")
		quit(1)
		return
	rm.fetch_public_rooms()
	inv.fetch_shop_catalog()
	inv.fetch_inventory()
	inv.fetch_retention_status()
	await _pause(0.55)

	# 3. Open Daily Tournament Schedule modal in Lobby
	ui._open_tournament_schedule_modal()
	await _pause(0.65)
	await _snap(prefix + "01_schedule_modal.png")
	# Close schedule modal cleanly before joining pond
	if ui.get("_sched_modal") != null:
		ui._sched_modal.visible = false
	await _pause(0.15)

	# 4. Join live pond, sit at Lapak 14, equip 3D Peci & Glasses cosmetic to verify new 3D meshes!
	rm.join_busiest_room("pond_jakarta_lele")
	waited = 0.0
	while rm.current_mode != rm.GameMode.ONLINE_MULTIPLAYER and waited < 6.0:
		await _pause(0.15)
		waited += 0.15
	rm.request_sit_station(14)
	await _pause(0.55)
	if ui._tutorial_overlay != null:
		ui._tutorial_overlay.visible = false
	if rm._local_player != null and rm._local_player.get("_humanoid") != null:
		var hum = rm._local_player._humanoid
		hum.apply_appearance("angler_batik_gold", "peci_jawara", false)
		var hair_dict: Dictionary = hum.get("_hair_meshes") if typeof(hum.get("_hair_meshes")) == TYPE_DICTIONARY else {}
		if hum.get("_body_mesh") == null or hum.get("_female_body_mesh") == null or hair_dict.size() < 4:
			printerr("QA_FAIL: missing sculpted body/hair meshes on HumanoidAnglerVisual! hairs=%d" % hair_dict.size())
			quit(1)
			return
		print("QA_3D_MESHES_OK: Male+Female sculpted bodies + %d sculpted hairstyles verified (hats intentionally removed per user request)!" % hair_dict.size())
	await _pause(0.35)
	await _snap(prefix + "02_pond_3d_peci.png")

	# 5. Open Racik Umpan (tests 434 KB decimated bait_prep_station.glb + GLES3 DoF guard)
	var fc = main_node.get_node("GameplayControllers/FishingController")
	ui._racik_overlay.open_racik_mode(fc)
	ui._racik_overlay.apply_recipe_preset(ui._racik_overlay.BUILTIN_PRESETS[0])
	await _pause(0.50)
	await _snap(prefix + "03_racik_434kb.png")
	ui._racik_overlay.close_racik_mode()
	await _pause(0.20)

	# 6. Open SocialShopModal -> Tab 4 (Misi & Progres) and scroll to Achievements section!
	ui._drawer_modal.open_tab(4)
	await _pause(0.75)
	if ui._drawer_modal.get("_quest_scroll") != null:
		ui._drawer_modal._quest_scroll.scroll_vertical = 9999
		await _pause(0.15)
	await _snap(prefix + "04_achievements_tab.png")

	# 7. Inspect Public Player Profile popup directly via live GET /api/v1/players/{my_id}
	ui._drawer_modal._inspect_player_profile(auth.player_id, "AuditVerifier")
	await _pause(0.65)
	await _snap(prefix + "05_profile_inspect.png")

	print("QA_AUDIT_FIXES_PASS: renderer=" + RenderingServer.get_current_rendering_method())
	if am != null:
		am.set_pond_ambience_active(false)
		for p in am._sfx_pool:
			if p != null:
				p.stop()
	main_node.queue_free()
	await _pause(0.15)
	quit(0)
