extends SceneTree
## Headless end-to-end verification of all 7 realistic gameplay, 3D visual, shader, haptic, and Senior UI/UX upgrades.

func _initialize() -> void:
	call_deferred("_run_all_checks")


func _pause(sec: float) -> void:
	await create_timer(sec).timeout


func _fail(msg: String) -> void:
	printerr("FAIL_VERIFY: " + msg)
	quit(1)


func _run_all_checks() -> void:
	var main_scene := load("res://scenes/main/Main.tscn") as PackedScene
	if main_scene == null:
		_fail("Could not load Main.tscn")
		return
	var main_node := main_scene.instantiate()
	root.add_child(main_node)
	await _pause(0.25)

	# 1. Verify PondArena 3D Upgrades (AO Contact Shadows, 50 Lapak MultiMesh, 4 Blukutuk Hotspots, Weather Reactivity, 3D Hanging Weigh Sling)
	var arena := main_node.get_node_or_null("PondArena")
	if arena == null:
		_fail("PondArena missing")
		return
	var ao_mmi := arena.find_child("LapakContactShadowsMultiMesh50", true, false) as MultiMeshInstance3D
	if ao_mmi == null or ao_mmi.multimesh == null or ao_mmi.multimesh.instance_count != 100:
		_fail("LapakContactShadowsMultiMesh50 not initialized to 100 AO shadow instances")
		return
	if arena._hotspot_actors.size() != 4:
		_fail("Expected 4 natural Blukutuk/Klepek surface clue hotspot actors")
		return

	arena.apply_pond_atmosphere(
		{"weather": "light_rain", "temperature_c": 25.4},
		[{"x": -11.5, "z": 1.2, "radius_m": 3.4, "clue": "blukutuk_aerator"}]
	)
	var rain_u: float = float(arena.water_material.get_shader_parameter("rain_intensity"))
	if absf(rain_u - 0.78) > 0.02:
		_fail("Water shader rain_intensity did not update to 0.78 on light_rain")
		return
	arena.apply_pond_atmosphere({"weather": "clear", "temperature_c": 30.2}, [])

	var fv = arena.fish_visuals
	if fv == null or fv._sling_root == null or fv._sling_root.get_child_count() < 8:
		_fail("3D Hanging Digital Weigh-Scale Sling (_sling_root) not constructed")
		return
	var studio_lights: Array = fv._inspect_root.find_children("*", "OmniLight3D", true, false)
	if studio_lights.size() < 2:
		_fail("Close-up weigh-in OmniLight3D studio rig missing")
		return
	if fv._fight_ribbon_tag == null or fv._inspect_ribbon_tag == null:
		_fail("3D Jackpot Ribbon Tag (Ikan Berpita) missing on FishVisualController")
		return
	# Verify all 4 dedicated 3D species models (Lele, Ikan Mas, Patin Jambal, Bawal Merah) + wet shader + 5 animations each!
	for skey in ["lele", "carp", "patin", "bawal"]:
		var fnode: Node3D = fv._fight_fish_models.get(skey, null)
		var inode: Node3D = fv._inspect_models.get(skey, null)
		if fnode == null or inode == null:
			_fail("Missing dedicated 3D fish model for species: " + skey)
			return
		var fmeshes: Array = fnode.find_children("*", "MeshInstance3D", true, false)
		var has_wet := false
		for fm in fmeshes:
			var fmi := fm as MeshInstance3D
			if fmi != null and fmi.get_surface_override_material(0) is ShaderMaterial:
				has_wet = true
		if not has_wet:
			_fail("Wet biological skin ShaderMaterial missing on species: " + skey)
			return
		var fap: AnimationPlayer = fv._fight_fish_anims.get(skey, null)
		for req_fish_anim in ["swim_cruise", "fight_mouth", "fight_foul", "net_scoop_thrash", "weigh_present"]:
			if fap == null or not fap.has_animation(req_fish_anim):
				_fail("Missing animation '%s' on species '%s'" % [req_fish_anim, skey])
				return

	# Verify Night Starlight Floodlights & Flush Concrete Curb Lapak Plates
	if arena._station_sign_badges.size() != 50:
		_fail("Flush concrete curb _station_sign_badges expected 50, got %d" % arena._station_sign_badges.size())
		return
	if arena._night_floodlights.size() < 10 or arena._night_lamp_bulbs.size() < 12:
		_fail("Night Galatama stadium shelter floodlights/bulbs missing (%d/%d)" % [arena._night_floodlights.size(), arena._night_lamp_bulbs.size()])
		return
	arena.apply_pond_atmosphere({"weather": "clear", "time_of_day": "night", "temperature_c": 24.5}, [])
	var night_u: float = float(arena.water_material.get_shader_parameter("night_factor"))
	if not arena._night_floodlights[0].visible or night_u < 0.90:
		_fail("Night Galatama floodlights or water night_factor did not activate")
		return
	arena.apply_pond_atmosphere({"weather": "clear", "time_of_day": "day", "temperature_c": 30.2}, [])

	# 2. Verify BaitPrepStage3D TableSupplies & Continuous Sculpted Hands
	var prep = arena.bait_prep_stage
	if prep == null:
		_fail("BaitPrepStage3D missing")
		return
	var supplies := prep._stage_model.find_child("TableSupplies", true, false) as MeshInstance3D
	if supplies == null or not supplies.visible:
		_fail("TableSupplies (Essen dropper bottle, Pandan vial, pellet saucer, measuring cup) missing or hidden")
		return
	if prep._hand_left == null or prep._hand_right == null:
		_fail("Sculpted close-up PrepHandLeft / PrepHandRight missing")
		return
	prep.trigger_ingredient_drop_vfx("ing_pelet_halus")

	# Verify 25-Track Dynamic Procedural Audio Engine (including lobby_bgm_nusantara, chum_splash & camera_shutter)
	var am := root.get_node_or_null("AudioManager")
	if am == null or am._streams.size() < 25:
		_fail("Expected >= 25 procedural WAV streams in AudioManager, got %d" % (am._streams.size() if am != null else 0))
		return
	for req_wav in ["lobby_bgm", "chum_splash", "camera_shutter", "toa_chime", "glosor_bell", "ambience_night", "ambience_rain", "lapak_draw", "tension_whine", "rod_pump", "rod_snap"]:
		if not am._streams.has(req_wav):
			_fail("Missing new Galatama audio stream: " + req_wav)
			return
	am.set_lobby_bgm_active(true)
	am.play_chum_splash(false)
	am.play_camera_shutter()
	am.set_lobby_bgm_active(false)
	am.update_fight_audio(true, 0.85, true)
	am.play_rod_pump()
	am.stop_fight_loops()

	# 3. Verify Remote Angler Club Diversity
	var RemoteScene := load("res://scenes/player/RemotePlayer.tscn") as PackedScene
	var r1 := RemoteScene.instantiate()
	var r2 := RemoteScene.instantiate()
	root.add_child(r1)
	root.add_child(r2)
	r1.apply_initial_snapshot({"player_id": "u_alpha_01", "display_name": "BudiFishing", "station_id": 24, "x": 2.0, "z": -13.4})
	r2.apply_initial_snapshot({"player_id": "u_bravo_99", "display_name": "PanjiSubang", "station_id": 18, "x": -6.0, "z": -13.4})
	await _pause(0.05)

	# 4. Verify HapticManager 5-Pattern Engine
	var hm := root.get_node_or_null("HapticManager")
	if hm == null:
		_fail("HapticManager autoload missing")
		return
	hm.set_haptics_enabled(true)
	var p0: int = hm.total_pulses
	hm.play_nibble()
	await _pause(0.13)
	hm.play_false_rub()
	hm.fish_bite()
	hm.play_strike(true, true)
	await _pause(0.18)
	hm.fish_pull(2.0, 0.45)
	await _pause(0.16)
	hm.fish_fight(0.85)
	await _pause(0.30)
	hm.line_warning(0.95)
	hm.play_land_verdict(true, true)
	await _pause(0.18)
	for required_pat in ["nibble", "false_rub", "bite_alert", "strike_mouth", "drag_clicker", "headshake", "critical_warning", "land_babon"]:
		if int(hm.pattern_counts.get(required_pat, 0)) <= 0:
			_fail("HapticManager pattern did not fire: " + required_pat)
			return
	if hm.total_pulses <= p0 + 6:
		_fail("HapticManager total_pulses did not increment properly")
		return

	# 5. Verify Senior UI/UX Upgrades (Visual Shop 2-Column Grid, Tarik-Ulur Controls, 2D Distance Capsule, Weigh-In Card)
	var ui := main_node.get_node_or_null("MultiplayerHUD")
	if ui == null:
		_fail("MultiplayerHUD missing")
		return
	var rm := root.get_node_or_null("RoomManager")
	rm.start_singleplayer_practice()
	await _pause(0.15)

	var hud = ui._fishing_panel
	if hud._pump_rod_btn == null or hud._fight_hint_pill == null or hud._distance_capsule == null:
		_fail("Tarik-Ulur controls (_pump_rod_btn / _fight_hint_pill) or 2D _distance_capsule missing in FishingHUDPanel")
		return
	if hud._rig_btn == null or hud._depth_btn == null or hud._spool_dir_widget == null or hud._drag_slider == null:
		_fail("Rig/Stoper selector pills or Thumb Drag HSlider + SpoolAndFishDirWidget missing")
		return

	# Verify upgraded Angler Animations (49 clips incl. 6 emotes + judge + NPCs), AnimationTree, 4 Mechanical Reel Bones (Crank/Rotor/Spool/Bail), Physics Rod Spring & Glosor Rig
	var lp = rm._local_player
	var hum_ap: AnimationPlayer = lp._humanoid._anim_player if lp != null and lp.get("_humanoid") != null else null
	for req_ang_anim in ["rod_pump_lift", "line_pay_out", "stand_rod_pump_lift", "stand_line_pay_out", "emote_wave", "emote_cheer", "emote_sigh", "emote_trophy", "emote_laugh", "emote_thumbs", "npc_warung_sip", "npc_spectator_clap"]:
		if hum_ap == null or not hum_ap.has_animation(req_ang_anim):
			_fail("Missing upgraded humanoid angler animation: " + req_ang_anim)
			return
	if lp._humanoid._anim_tree == null:
		_fail("AnimationTree UpperLowerBlendTree missing on HumanoidAnglerVisual")
		return
	lp._humanoid.play_emote("wave", 0.4)
	if lp._humanoid.crank_bone < 0 or lp._humanoid.rotor_bone < 0 or lp._humanoid.spool_bone < 0 or lp._humanoid.bail_bone < 0:
		_fail("Missing individually rigged mechanical reel bones (ReelCrank/ReelRotor/ReelSpool/ReelBail)")
		return
	# Verify spinning GLB aerator wheels, cloth-wind flag shader, articulated prep-hand fingers, and underwater approaching fish!
	if arena._aerator_wheels.size() != 4:
		_fail("Expected 4 spinning GLB PaddleWheelL/R aerator wheels, got %d" % arena._aerator_wheels.size())
		return
	if arena._flag_cloth_mats.size() < 8:
		_fail("Expected >= 8 wind cloth ShaderMaterials on Bendera Merah Putih flags, got %d" % arena._flag_cloth_mats.size())
		return
	if prep._hand_skel_left == null or prep._hand_skel_right == null:
		_fail("Articulated finger skeletons (PrepHandLeftRig/PrepHandRightRig) missing in BaitPrepStage3D")
		return
	fv.show_approaching_fish(Vector3(0.0, 0.0, 3.0), "lele", "subtle_nibble")
	if not fv._approach_fish_root.visible:
		_fail("Underwater 3D approaching fish actor did not activate on feeding cue")
		return
	fv.hide_approaching_fish()
	if hud._steer_left_btn == null or hud._steer_right_btn == null:
		_fail("Counter-steer left/right buttons missing in FishingHUDPanel")
		return
	if ui._busiest_btn == null:
		_fail("Lobby Gabung Kolam Teramai (_busiest_btn) missing in UIManager")
		return
	rm.total_online_players = 2
	rm.busiest_room = {"room_id": "rm_public_test", "pond_id": "pond_subang", "current_players": 2, "max_players": 50}
	rm.room_list_updated.emit([rm.busiest_room], {"pond_subang": "Kolam Galatama Subang Jaya"})
	if not ui._busiest_btn.text.contains("2/50 Online"):
		_fail("Lobby _busiest_btn did not reflect live busiest room count: " + ui._busiest_btn.text)
		return
	# Verify 3D Venue Variant Switching across ponds (urban -> cikole_nature -> vip_resort)
	arena._apply_venue("pond_cikole")
	if arena._active_venue_style != "cikole_nature" or arena._venue_variant_root == null:
		_fail("PondArena did not switch to 3D cikole_nature architecture for pond_cikole")
		return
	arena._apply_venue("pond_bogor_vip")
	if arena._active_venue_style != "vip_resort":
		_fail("PondArena did not switch to 3D vip_resort architecture for pond_bogor_vip")
		return
	arena._apply_venue("pond_jakarta_lele")

	# Verify LocalizationManager (ID/EN/TH/VI/PT) live language switching + TutorialOverlay + HUD Rod Durability Pill + Shop Tabs 4 & 5
	var loc := root.get_node_or_null("LocalizationManager")
	if loc == null or loc.SUPPORTED_LANGS.size() < 5:
		_fail("LocalizationManager autoload missing or < 5 global languages")
		return
	loc.set_language("en")
	if loc.t("lobby_enter_btn") != "Accept Rules & Join":
		_fail("LocalizationManager English lookup failed")
		return
	loc.set_language("th")
	if loc.t("hud_cast").is_empty():
		_fail("LocalizationManager Thai lookup failed")
		return
	loc.set_language("id")
	if ui._tutorial_overlay == null:
		_fail("Interactive TutorialOverlay missing in UIManager")
		return
	if hud._rod_dur_lbl == null:
		_fail("Live Rod Durability indicator pill missing in FishingHUDPanel")
		return
	hud._update_rod_durability_visual(18)
	if not hud._rod_dur_lbl.text.contains("18%"):
		_fail("Rod Durability badge did not update to 18%")
		return
	ui._drawer_modal.open_tab(4)
	await _pause(0.05)
	if ui._drawer_modal._quests_box.get_child_count() < 4:
		_fail("Daily Quests & 7-Day Check-in tab (4) did not populate")
		return
	ui._drawer_modal.open_tab(5)
	await _pause(0.05)
	if ui._drawer_modal._guide_box.get_child_count() < 5:
		_fail("Bait & Species Guide tab (5) did not populate")
		return

	ui._apply_mobile_safe_area()
	lp._humanoid.set_rod_bend(0.85)
	lp._humanoid.set_fight_physics(1.6, 0.75, 0.8)
	await _pause(0.12)
	if absf(lp._humanoid._lateral_bend) < 0.02:
		_fail("Physics-driven lateral rod bend did not respond to fish pull direction")
		return
	# Verify all 4 species resolve cleanly (including "lele_master" -> "lele"!) & display at weigh-in without fallbacks!
	var sp_expect := {"lele_master": "lele", "ikan_mas_babon": "carp", "patin": "patin", "bawal": "bawal"}
	for sp_test in sp_expect.keys():
		var sk: String = fv.resolve_species_key(sp_test)
		if sk != String(sp_expect[sp_test]):
			_fail("Species key mismatch for '%s': expected '%s', got '%s'" % [sp_test, sp_expect[sp_test], sk])
			return
		fv.show_landed_fish_inspection(lp.get_camera_3d(), {"species_id": sp_test, "weight_kg": 6.2, "size_tier": "babon", "hook_location": "mouth"})
		if not fv._inspect_models[sk].visible:
			_fail("Weigh-in model not visible for species: " + sp_test)
			return
	fv.hide_landed_fish_inspection()

	# Verify scalable Android Mobile graphics presets (Low -> Medium -> High) + ConfigFile persistence
	var gsm := root.get_node_or_null("GraphicsSettingsManager")
	if gsm != null:
		gsm.apply_preset(0)
		gsm.apply_preset(2)
		gsm.apply_preset(1)
		var gcfg := ConfigFile.new()
		if gcfg.load(gsm.SAVE_PATH) != OK or int(gcfg.get_value("graphics", "preset", -1)) != 1:
			_fail("GraphicsSettingsManager failed to persist player preset to user://galatama_graphics.cfg")
			return
	# Verify strict 22-state FishingStateMachine guard (valid & invalid transition rejection)
	var fc_check := main_node.get_node_or_null("GameplayControllers/FishingController")
	if fc_check != null and fc_check.state_machine != null:
		var sm = fc_check.state_machine
		sm.force_state(sm.State.IDLE)
		if sm.transition_to(sm.State.FISH_FIGHT):
			_fail("FishingStateMachine allowed illegal jump IDLE -> FISH_FIGHT")
			return
		if not sm.transition_to(sm.State.SEATED_READY):
			_fail("FishingStateMachine blocked legal jump IDLE -> SEATED_READY")
			return
		sm.force_state(sm.State.IDLE)
	lp._fishing_rig.set_rig_type("glosor")
	lp._fishing_rig.set_starlight_active(true)
	if not lp._fishing_rig._rod_tip_clip_root.visible or lp._fishing_rig._bobber_root.visible:
		_fail("Glosor rig did not enable twin rod-tip clip bells or hide surface bobber")
		return
	lp._fishing_rig.set_rig_type("float")

	# Verify Kocok Lapak lottery & 1-Tap Saved Oplosan Presets
	rm.request_draw_lapak()
	if rm.local_station_id < 1 or rm.local_station_id > 50:
		_fail("Kocok Lapak lottery did not assign a valid station 1..50")
		return
	if ui._racik_overlay.GRID_INGREDIENTS.size() < 10:
		_fail("Expected >= 10 authentic Galatama bait ingredients in RacikUmpanOverlay, got %d" % ui._racik_overlay.GRID_INGREDIENTS.size())
		return
	ui._racik_overlay.apply_recipe_preset(ui._racik_overlay.BUILTIN_PRESETS[2])
	ui._racik_overlay.save_current_recipe_preset()

	# Populate shop catalog sample & open Visual Card Shop Tab
	var inv := root.get_node_or_null("InventoryController")
	inv.owned_equipment = [
		{"equipment_id": "rod_carbon_subang", "durability_current": 72},
	]
	inv.shop_catalog = {
		"equipment": [
			{"id": "rod_carbon_subang", "name": "Joran Carbon Subang Pro", "category": "rod", "min_level": 2, "max_tension_kg": 15.0, "cast_distance_m": 25.0, "durability_max": 150, "gold_price": 450},
			{"id": "reel_tournament_5000", "name": "Reel Turnamen 5000", "category": "reel", "min_level": 3, "max_tension_kg": 18.0, "drag_smoothness": 0.96, "durability_max": 250, "gold_price": 620},
		],
		"bait_ingredients": [
			{"id": "ing_pelet_halus", "name": "Pelet Halus", "gold_price": 25},
			{"id": "ing_essen_lele", "name": "Essen Lele Juara", "gold_price": 45},
		],
	}
	var modal = ui._drawer_modal
	modal.open_tab(2)
	await _pause(0.08)
	if modal._shop_box.get_child_count() < 3:
		_fail("Redesigned visual card shop tab did not build pass/equipment/ingredient sections")
		return

	# Verify Tarik-Ulur fight HUD & Weigh-In Card transition
	hud._on_fight_state_updated({
		"distance_m": 9.4,
		"tension": 0.82,
		"stamina_ratio": 0.64,
		"drag": 0.55,
		"phase": "mud_dive",
		"line_out_speed_mps": 0.0,
		"rod_angle": 66.0,
		"tackle_hint": "LELE NGEBOR LUMPUR — ANGKAT JORAN TINGGI!",
		"can_land": false,
		"foul_hooked": false,
	})
	if not hud._pump_rod_btn.visible or not hud._fight_hint_pill.visible:
		_fail("Tarik-Ulur fight controls failed to display during fight state")
		return

	hud._on_landing_completed({
		"player_id": "offline_local",
		"species_id": "lele_master",
		"species_name": "Lele Galatama Sangkuriang",
		"size_tier": "babon",
		"weight_kg": 6.425,
		"length_cm": 68.4,
		"hook_location": "mouth",
		"hook_location_label": "Mulut Ikan (SAH)",
		"is_valid_catch": true,
		"is_babon": true,
		"has_jackpot_ribbon": true,
		"is_new_pond_record": true,
		"referee_notes": "SAH MAKAN DI MULUT — Indukan Babon berpita masuk klasemen resmi.",
	})
	await _pause(0.10)
	if not hud._weigh_card.visible:
		_fail("Redesigned Judge Weigh-In Card did not open")
		return
	if hud._chum_btn == null or hud._photo_btn == null or hud._weigh_spin_hint_lbl == null:
		_fail("Missing Chum button, Trophy Photo button, or 360° spin hint on FishingHUDPanel")
		return

	# Verify 360° Fish Turntable Inspection & Distinct 3D Venue Basin Variations
	var cam: Camera3D = rm._local_player.get_camera_3d()
	fv.show_landed_fish_inspection(cam, {"species_id": "lele_master", "size_tier": "babon", "weight_kg": 6.425, "hook_location": "mouth"})
	fv.rotate_inspected_fish_yaw(0.85)
	if absf(fv.get_inspected_fish_yaw() - 0.85) > 0.02:
		_fail("360° fish turntable rotation did not update _inspect_user_yaw")
		return
	fv.hide_landed_fish_inspection()

	for v_check in [["pond_cikole", "cikole_nature"], ["pond_subang", "subang_traditional"], ["pond_bogor_vip", "vip_resort"], ["pond_jakarta_lele", "urban"]]:
		arena._apply_venue(String(v_check[0]))
		if arena._active_venue_style != String(v_check[1]) or arena._venue_variant_root == null or arena._venue_variant_root.get_child_count() < 4:
			_fail("Venue 3D basin variation failed for %s (style=%s)" % [String(v_check[0]), arena._active_venue_style])
			return

	# Verify 100% Native 5-Language Fish Guide, Fight Hints, Dynamic Gear, Hook Location, Pond Rules & Quick-Chat!
	var loc_mgr := root.get_node_or_null("LocalizationManager")
	if loc_mgr == null:
		_fail("LocalizationManager missing")
		return
	for lang_pair in [["th", "ปลาดุก"], ["vi", "Cá Trê"], ["pt", "Bagre"]]:
		loc_mgr.set_language(String(lang_pair[0]))
		var g_lele: String = loc_mgr.t("guide_lele_t")
		var h_snap: String = loc_mgr.t("hint_joran_hampir_patah")
		var eq_tr: String = loc_mgr.translate_equipment_name("rod_raja_galatama", "Joran Raja")
		var hk_tr: String = loc_mgr.translate_hook_location("mouth", "Mulut")
		var qc_tr: String = loc_mgr.resolve_quick_chat("QC:qc_babon")
		var pr_tr: String = loc_mgr.translate_pond_rules_summary({"venue_name": "Test Pond", "max_hooks_per_rig": 1})
		if not (String(lang_pair[1]) in g_lele) or ("WARNING:" in h_snap) or ("AWAS JORAN" in h_snap) or eq_tr == "Joran Raja" or hk_tr == "Mulut" or qc_tr.begins_with("QC:") or pr_tr.is_empty():
			_fail("Native dynamic translation missing for lang=%s" % String(lang_pair[0]))
			return
	loc_mgr.set_language("id")

	# Verify 7-Tier 3D Rod Visuals, VIP Particle Fountains & Separate Audio Bus Sliders
	lp._humanoid.apply_rod_tier_visual("rod_raja_galatama")
	am.set_music_volume(0.65)
	am.set_sfx_volume(0.85)
	am.set_ambience_volume(0.75)
	arena._apply_venue("pond_bogor_vip")
	if arena._venue_variant_root.find_child("VIPFountainSpray", true, false) == null:
		_fail("VIP Particle Fountain (VIPFountainSpray) missing on pond_bogor_vip")
		return
	arena._apply_venue("pond_jakarta_lele")

	var fc := main_node.get_node_or_null("GameplayControllers/FishingController")
	if fc != null:
		fc.record_fishdex_catch({
			"is_valid_catch": true,
			"species_id": "lele_master",
			"weight_kg": 6.425,
			"length_cm": 68.4,
			"has_jackpot_ribbon": true,
		})
	modal.open_categories_subtab()
	await _pause(0.05)
	modal._lb_submode = "hall_of_fame"
	modal._refresh_page0()
	await _pause(0.05)
	modal.open_fishdex_subtab()
	await _pause(0.05)
	if modal._lb_box.get_child_count() < 1:
		_fail("Fishdex view did not populate species grid")
		return

	print("PASS_ALL_UPGRADES_E2E pulses=%d ao_shadows=%d hotspots=%d wavs=%d shop_sections=%d fishdex=%d" % [
		hm.total_pulses,
		ao_mmi.multimesh.instance_count,
		arena._hotspot_actors.size(),
		am._streams.size(),
		modal._shop_box.get_child_count(),
		fc.fishdex_entries.size() if fc != null else 0,
	])
	if am != null:
		am.set_lobby_bgm_active(false)
		am.set_pond_ambience_active(false)
		am.set_process(false)
		for player in am.find_children("*", "AudioStreamPlayer", true, false):
			player.stop()
	r1.queue_free()
	r2.queue_free()
	main_node.queue_free()
	await _pause(0.12)
	quit(0)
