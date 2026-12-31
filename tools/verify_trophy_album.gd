extends SceneTree
## Run in the disposable profile created by check_release_client.sh.
## With a display, also exercise the real photo button, including an immediate tap.

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func frames(count: int) -> void:
	for i in count:
		await process_frame


func _run() -> void:
	var album = load("res://scripts/ui/TrophyAlbum.gd")
	var fish_visuals = load("res://scripts/fishing/FishVisualController.gd")
	if not ProjectSettings.get_setting("application/config/name").ends_with("QA") or FileAccess.file_exists(album.INDEX):
		printerr("Use a fresh QA profile for the album tests")
		quit(1)
		return
	var main := (load("res://scenes/main/Main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await frames(3)
	var room = root.get_node("RoomManager")
	var loc = root.get_node("LocalizationManager")
	loc.set_language("id")
	var ui = main.get_node("MultiplayerHUD")
	var hud = ui._fishing_panel
	var drawer = ui._drawer_modal
	var fish = main.get_node("GameplayControllers/FishingController")
	var fight = main.get_node("GameplayControllers/FightController")
	var species := {"lele_master":"lele", "ikan_mas":"carp", "ikan_mas_babon":"carp", "bawal":"bawal",
		"patin":"patin", "nila_merah":"nila", "gurame":"gurame", "arapaima":"arapaima"}
	for id in species:
		check(fish_visuals.resolve_species_key(id, "") == species[id], "species " + id)
	check(fish_visuals.resolve_species_key("unknown", "") == "", "unknown species does not become catfish")
	for pond in ["pond_bogor_vip", "pond_cikole", "pond_bekasi", "pond_subang", "pond_jakarta_lele"]:
		check(room.get_offline_pond_rules(pond).venue_name == loc.translate_pond_name(pond), "pond " + pond)
	room.current_pond_id = "pond_bogor_vip"
	var enabled := DisplayServer.get_name() != "headless"
	if enabled:
		ui._on_offline_practice_pressed()
		ui._tutorial_overlay.hide()
		await frames(32)
	else:
		room.active_pond_rules = room.get_offline_pond_rules(room.current_pond_id)
		room.local_station_id = 13
	var visuals = room._arena_node.fish_visuals
	var image := Image.create(32, 18, false, Image.FORMAT_RGB8)
	image.fill(Color.ORANGE)
	for id in species:
		var valid: bool = id != "bawal"
		var kg: float = {"lele_master":7.85, "ikan_mas":2.15, "ikan_mas_babon":6.5, "bawal":4.2,
			"patin":8.46, "nila_merah":1.9, "gurame":4.125, "arapaima":22.1}[id]
		var rolled := {"species_id":id, "species_name":loc.translate_species_name(id),
			"size_tier":"babon" if kg > 5.5 else "medium", "weight_kg":kg, "length_cm":snappedf(34.2+kg*4.8,0.1)}
		if enabled:
			fish._practice_rolled_fish = rolled
			fish._offline_phase = "fight"
			fish.active_hook_location = "mouth" if valid else "body"
			fight.can_land = true
			fish.request_landing()
			check(visuals._inspect_models[species[id]].visible, "inspection " + id)
		else:
			rolled.merge({"player_id":"offline_local", "is_valid_catch":valid, "hook_location":"mouth" if valid else "body"})
			hud._on_landing_completed(rolled)
		check(hud._weigh_card.visible, "weigh card " + id)
		if not valid:
			check("%s" not in hud._rule_warning_msg.text and not hud._rule_warning_banner.visible, "localized foul verdict")
		if enabled and id == "patin":
			await frames(50)
			visuals.rotate_inspected_fish_yaw(-0.24)
		if enabled:
			var before: int = album.read_entries().size()
			hud._photo_btn.pressed.emit()
			hud._photo_btn.pressed.emit()
			await frames(3)
			check(not hud._last_photo_path.is_empty() and hud._photo_btn.disabled, "photo feedback " + id)
			check(album.read_entries().size() == before + 1, "one saved image per double tap")
			if not hud._last_photo_path.is_empty():
				var photo := Image.load_from_file(hud._last_photo_path)
				check(photo.get_size() == Vector2i(1280, 720), "photo size")
				check(photo.get_pixel(640, 325) != photo.get_pixel(60, 565), "rendered content")
				if "--capture" in OS.get_cmdline_user_args():
					photo.save_png(ProjectSettings.globalize_path("res://../" + id + ".png"))
					if id == "patin":
						root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../weigh.png"))
		else:
			check(not album.save(image, hud._last_weigh_meta).is_empty(), "store " + id)
		var items: Array = album.read_entries()
		if items.is_empty():
			check(false, "missing album entry")
			break
		var entry: Dictionary = items[0]
		check(entry.species_id == id and is_equal_approx(entry.weight_kg, kg) and entry.length_cm > 0, "accurate catch")
		check(entry.valid == valid and entry.practice and entry.pond_id == room.current_pond_id and entry.station_id == 13, "context")
		check(album.load_texture(album.path_for(entry), true).get_width() == 288, "small preview")
		hud._dismiss_weigh_card()
		await frames(3)
	drawer._lb_submode = "trophy_album"
	drawer.open_tab(0)
	await frames(25)
	drawer._on_tourney_state("running", 60)
	check(drawer._tourney_lbl.text == loc.t("album_title"), "title survives tournament ticks")
	check(drawer._lb_box.get_child_count() == species.size(), "album rows")
	if enabled and "--capture" in OS.get_cmdline_user_args():
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../album.png"))
	if drawer._lb_box.get_child_count() == species.size():
		var thumb = drawer._lb_box.find_children("*", "TextureButton", true, false)[0]
		thumb.pressed.emit()
		await frames(2)
		check(is_instance_valid(drawer._photo_preview), "full-size preview")
		ui._handle_android_back_button()
		check(drawer._photo_preview == null and drawer.visible, "back returns to album")
	drawer._lb_submode = "hall_of_fame"
	drawer._refresh_page0()
	await frames(2)
	check(drawer._lb_box.get_child_count() == 1 and drawer._lb_box.get_child(0) is Label, "no invented records")
	check(album.path_for({"file":"../galatama_babon_1.png"}).is_empty(), "reject outside album")
	check(album.save(null, {}).is_empty(), "missing image rejected")
	var first: String = album.save(image, {"species":"Lele", "valid":true})
	for i in 30:
		album.save(image, {"species":"Lele", "valid":true})
	check(album.read_entries().size() == 30 and not FileAccess.file_exists(first) and not FileAccess.file_exists(first + ".thumb.jpg"), "30 photo limit")
	var index := FileAccess.open(album.INDEX, FileAccess.WRITE)
	index.store_string("broken")
	index.close()
	check(album.save(image, {}).is_empty() and FileAccess.get_file_as_string(album.INDEX) == "broken", "protect damaged index")
	main.queue_free()
	var audio = root.get_node("AudioManager")
	audio.set_process(false)
	for stream in audio.find_children("*", "AudioStreamPlayer", true, false):
		stream.stop()
	await create_timer(0.2).timeout
	print("TROPHY_ALBUM_QA checks=", checks, " failures=", failures)
	quit(1 if failures else 0)
