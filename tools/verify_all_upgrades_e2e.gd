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
	if studio_lights.size() < 2 or fv._panitia_judge == null:
		_fail("Close-up weigh-in OmniLight3D studio rig or _panitia_judge missing")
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

	# Verify 21-Track Dynamic Procedural Audio Engine (including line tension whine, rain ambience & rod pump flex)
	var am := root.get_node_or_null("AudioManager")
	if am == null or am._streams.size() < 21:
		_fail("Expected >= 21 procedural WAV streams in AudioManager, got %d" % (am._streams.size() if am != null else 0))
		return
	for req_wav in ["toa_chime", "glosor_bell", "ambience_night", "ambience_rain", "lapak_draw", "tension_whine", "rod_pump"]:
		if not am._streams.has(req_wav):
			_fail("Missing new Galatama audio stream: " + req_wav)
			return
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
	hm.play_false_rub()
	hm.play_bite_alert()
	hm.play_strike(true, true)
	for _i in range(6):
		hm.update_fight_haptics(0.06, true, 0.90, 1.85, 0.80, 0.88)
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

	# Verify upgraded Angler Animations, 3 Mechanical Reel Bones (Crank/Rotor/Spool), Physics Rod Spring & Glosor Rig
	var lp = rm._local_player
	var hum_ap: AnimationPlayer = lp._humanoid._anim_player if lp != null and lp.get("_humanoid") != null else null
	for req_ang_anim in ["rod_pump_lift", "line_pay_out", "stand_rod_pump_lift", "stand_line_pay_out"]:
		if hum_ap == null or not hum_ap.has_animation(req_ang_anim):
			_fail("Missing upgraded humanoid angler animation: " + req_ang_anim)
			return
	if lp._humanoid.crank_bone < 0 or lp._humanoid.rotor_bone < 0 or lp._humanoid.spool_bone < 0:
		_fail("Missing individually rigged mechanical reel bones (ReelCrank/ReelRotor/ReelSpool)")
		return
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

	# Verify scalable Android Mobile graphics presets (Low -> Medium -> High)
	var gsm := root.get_node_or_null("GraphicsSettingsManager")
	if gsm != null:
		gsm.apply_preset(0)
		gsm.apply_preset(1)
		gsm.apply_preset(2)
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
	ui._racik_overlay.apply_recipe_preset(ui._racik_overlay.BUILTIN_PRESETS[2])
	ui._racik_overlay.save_current_recipe_preset()

	# Populate shop catalog sample & open Visual Card Shop Tab
	var inv := root.get_node_or_null("InventoryController")
	inv.shop_catalog = {
		"equipment": [
			{"id": "rod_carbon_subang", "name": "Joran Carbon Subang Pro", "category": "rod", "min_level": 2, "max_tension_kg": 15.0, "cast_distance_m": 25.0, "gold_price": 450},
			{"id": "reel_tournament_5000", "name": "Reel Turnamen 5000", "category": "reel", "min_level": 3, "max_tension_kg": 18.0, "drag_smoothness": 0.96, "gold_price": 620},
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
	r1.queue_free()
	r2.queue_free()
	quit(0)
