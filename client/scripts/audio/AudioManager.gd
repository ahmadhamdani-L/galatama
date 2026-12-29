extends Node
## Centralized Polyphonic Galatama Audio Engine (Ambience, Dynamic Reel Drag Clicker, Spatialized Pond SFX, UI).
## Manages AudioServer buses, pooled AudioStreamPlayers (zero runtime GC churn), tension-reactive drag ratchet pitch,
## and persistent mute/volume settings in user://galatama_audio.cfg.

signal audio_settings_changed(muted: bool, volume_ratio: float)

const SAVE_PATH := "user://galatama_audio.cfg"
const SFX_POOL_SIZE: int = 8

var master_muted: bool = false
var master_volume: float = 0.88
var music_volume: float = 0.80
var sfx_volume: float = 0.92
var ambience_volume: float = 0.82

var _streams: Dictionary = {}
var _bgm_player: AudioStreamPlayer
var _fight_bgm_player: AudioStreamPlayer
var _ambience_player: AudioStreamPlayer
var _rain_ambience_player: AudioStreamPlayer
var _drag_clicker_player: AudioStreamPlayer
var _reel_crank_player: AudioStreamPlayer
var _tension_whine_player: AudioStreamPlayer
var _toa_voice_player: AudioStreamPlayer
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0

var _target_bgm_db: float = -45.0
var _bgm_active: bool = false
var _target_fight_bgm_db: float = -45.0
var _target_fight_bgm_pitch: float = 1.0
var _fight_bgm_active: bool = false
var _target_drag_db: float = -60.0
var _target_drag_pitch: float = 1.0
var _target_whine_db: float = -60.0
var _target_whine_pitch: float = 1.0
var _target_rain_db: float = -60.0
var _drag_active: bool = false
var _crank_active: bool = false
var _whine_active: bool = false
var _rain_active: bool = false
var _ambience_drift_t: float = 0.0


func _ready() -> void:
	_setup_audio_buses()
	_load_streams()
	_build_players()
	_load_saved_settings()


func _setup_audio_buses() -> void:
	for b_name in ["Music", "Ambience", "SFX", "UI"]:
		if AudioServer.get_bus_index(b_name) < 0:
			var idx := AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, b_name)
			AudioServer.set_bus_send(idx, "Master")


func _load_streams() -> void:
	var files := {
		"ambience": ["res://assets/audio/ambience_empang_loop.ogg", true],
		"ambience_night": ["res://assets/audio/ambience_night_empang_loop.ogg", true],
		"ambience_rain": ["res://assets/audio/ambience_rain_empang_loop.ogg", true],
		"lobby_bgm": ["res://assets/audio/lobby_bgm_nusantara.ogg", true],
		"fight_bgm": ["res://assets/audio/fight_bgm_babon.ogg", true],
		"cast": ["res://assets/audio/cast_whoosh.wav", false],
		"splash": ["res://assets/audio/bobber_splash.wav", false],
		"chum_splash": ["res://assets/audio/chum_splash.wav", false],
		"nibble": ["res://assets/audio/bobber_nibble.wav", false],
		"bite": ["res://assets/audio/bite_alarm_strike.wav", false],
		"glosor_bell": ["res://assets/audio/glosor_bell.wav", false],
		"hook_set": ["res://assets/audio/hook_set_whip.wav", false],
		"rod_pump": ["res://assets/audio/rod_pump_flex.wav", false],
		"rod_snap": ["res://assets/audio/rod_snap_crack.wav", false],
		"drag_loop": ["res://assets/audio/reel_drag_clicker_loop.wav", true],
		"crank_loop": ["res://assets/audio/reel_crank_loop.wav", true],
		"tension_whine": ["res://assets/audio/line_tension_whine_loop.wav", true],
		"thrash": ["res://assets/audio/fish_thrash_splash.wav", false],
		"net_land": ["res://assets/audio/net_scoop_land.wav", false],
		"weigh_valid": ["res://assets/audio/weigh_valid_fanfare.wav", false],
		"weigh_foul": ["res://assets/audio/weigh_foul_buzzer.wav", false],
		"toa_chime": ["res://assets/audio/toa_panitia_chime.wav", false],
		"toa_session_start": ["res://assets/audio/toa_session_start.ogg", false],
		"toa_babon_alert": ["res://assets/audio/toa_babon_alert.ogg", false],
		"toa_valid_catch": ["res://assets/audio/toa_valid_catch.ogg", false],
		"toa_foul_hook": ["res://assets/audio/toa_foul_hook.ogg", false],
		"toa_new_record": ["res://assets/audio/toa_new_record.ogg", false],
		"toa_final_countdown": ["res://assets/audio/toa_final_countdown.ogg", false],
		"lapak_draw": ["res://assets/audio/lapak_draw_drum.wav", false],
		"bait_mix": ["res://assets/audio/bait_knead_mix.wav", false],
		"camera_shutter": ["res://assets/audio/camera_shutter.wav", false],
		"ui_tap": ["res://assets/audio/ui_tap.wav", false],
	}
	for key in files.keys():
		var path: String = files[key][0]
		var should_loop: bool = files[key][1]
		if not ResourceLoader.exists(path) and path.ends_with(".ogg"):
			path = path.replace(".ogg", ".wav")
		if ResourceLoader.exists(path):
			var st := load(path)
			if st is AudioStreamOggVorbis:
				if should_loop:
					var ogg := (st as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
					ogg.loop = true
					_streams[key] = ogg
				else:
					_streams[key] = st
			elif st is AudioStreamWAV:
				if should_loop:
					var wav := (st as AudioStreamWAV).duplicate() as AudioStreamWAV
					wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
					wav.loop_begin = 0
					wav.loop_end = int(wav.data.size() / 2)
					_streams[key] = wav
				else:
					_streams[key] = st
			elif st is AudioStream:
				_streams[key] = st


func _build_players() -> void:
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.bus = "Music"
	_bgm_player.volume_db = -36.0
	if _streams.has("lobby_bgm"):
		_bgm_player.stream = _streams["lobby_bgm"]
	add_child(_bgm_player)

	_fight_bgm_player = AudioStreamPlayer.new()
	_fight_bgm_player.bus = "Music"
	_fight_bgm_player.volume_db = -42.0
	if _streams.has("fight_bgm"):
		_fight_bgm_player.stream = _streams["fight_bgm"]
	add_child(_fight_bgm_player)

	_ambience_player = AudioStreamPlayer.new()
	_ambience_player.bus = "Ambience"
	_ambience_player.volume_db = -9.5
	if _streams.has("ambience"):
		_ambience_player.stream = _streams["ambience"]
	add_child(_ambience_player)

	_rain_ambience_player = AudioStreamPlayer.new()
	_rain_ambience_player.bus = "Ambience"
	_rain_ambience_player.volume_db = -45.0
	if _streams.has("ambience_rain"):
		_rain_ambience_player.stream = _streams["ambience_rain"]
	add_child(_rain_ambience_player)

	_drag_clicker_player = AudioStreamPlayer.new()
	_drag_clicker_player.bus = "SFX"
	_drag_clicker_player.volume_db = -40.0
	if _streams.has("drag_loop"):
		_drag_clicker_player.stream = _streams["drag_loop"]
	add_child(_drag_clicker_player)

	_reel_crank_player = AudioStreamPlayer.new()
	_reel_crank_player.bus = "SFX"
	_reel_crank_player.volume_db = -11.0
	if _streams.has("crank_loop"):
		_reel_crank_player.stream = _streams["crank_loop"]
	add_child(_reel_crank_player)

	_tension_whine_player = AudioStreamPlayer.new()
	_tension_whine_player.bus = "SFX"
	_tension_whine_player.volume_db = -45.0
	if _streams.has("tension_whine"):
		_tension_whine_player.stream = _streams["tension_whine"]
	add_child(_tension_whine_player)

	_toa_voice_player = AudioStreamPlayer.new()
	_toa_voice_player.bus = "SFX"
	_toa_voice_player.volume_db = -1.2
	add_child(_toa_voice_player)

	for _i in range(SFX_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_sfx_pool.append(p)


func _load_saved_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		master_muted = bool(cfg.get_value("audio", "muted", false))
		master_volume = clampf(float(cfg.get_value("audio", "volume", 0.88)), 0.0, 1.0)
		music_volume = clampf(float(cfg.get_value("audio", "music_volume", 0.80)), 0.0, 1.0)
		sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", 0.92)), 0.0, 1.0)
		ambience_volume = clampf(float(cfg.get_value("audio", "ambience_volume", 0.82)), 0.0, 1.0)
	_apply_bus_settings()


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "muted", master_muted)
	cfg.set_value("audio", "volume", master_volume)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("audio", "ambience_volume", ambience_volume)
	cfg.save(SAVE_PATH)


func _apply_bus_settings() -> void:
	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_mute(master_idx, master_muted or master_volume <= 0.01)
		AudioServer.set_bus_volume_db(master_idx, linear_to_db(maxf(0.001, master_volume)))
	for pair in [["Music", music_volume], ["SFX", sfx_volume], ["UI", sfx_volume], ["Ambience", ambience_volume]]:
		var bidx := AudioServer.get_bus_index(String(pair[0]))
		var vol_r: float = float(pair[1])
		if bidx >= 0:
			AudioServer.set_bus_mute(bidx, vol_r <= 0.01)
			AudioServer.set_bus_volume_db(bidx, linear_to_db(maxf(0.001, vol_r)))
	audio_settings_changed.emit(master_muted, master_volume)


func set_music_volume(ratio: float) -> void:
	music_volume = clampf(ratio, 0.0, 1.0)
	_apply_bus_settings()
	_save_settings()


func set_sfx_volume(ratio: float) -> void:
	sfx_volume = clampf(ratio, 0.0, 1.0)
	_apply_bus_settings()
	_save_settings()


func set_ambience_volume(ratio: float) -> void:
	ambience_volume = clampf(ratio, 0.0, 1.0)
	_apply_bus_settings()
	_save_settings()


func toggle_mute() -> bool:
	master_muted = not master_muted
	_apply_bus_settings()
	_save_settings()
	return master_muted


func set_master_volume(ratio: float) -> void:
	master_volume = clampf(ratio, 0.0, 1.0)
	if master_volume > 0.02 and master_muted:
		master_muted = false
	_apply_bus_settings()
	_save_settings()


func set_lobby_bgm_active(active: bool) -> void:
	_bgm_active = active
	_target_bgm_db = -12.5 if active else -45.0
	if active and _bgm_player != null and _bgm_player.stream != null and not _bgm_player.playing:
		_bgm_player.volume_db = -36.0
		_bgm_player.play()


func set_pond_ambience_active(active: bool) -> void:
	if active:
		set_lobby_bgm_active(false)
	if _ambience_player == null or _ambience_player.stream == null:
		return
	if active and not _ambience_player.playing:
		_ambience_player.play()
	elif not active and _ambience_player.playing:
		_ambience_player.stop()
		stop_fight_loops()
	if not active and _toa_voice_player != null:
		_toa_voice_player.stop()


func play_sfx(key: String, volume_db: float = 0.0, pitch: float = 1.0, bus_name: String = "SFX") -> void:
	if not _streams.has(key) or _sfx_pool.is_empty():
		return
	var p := _sfx_pool[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_pool.size()
	p.stop()
	p.bus = bus_name
	p.stream = _streams[key]
	p.volume_db = volume_db
	p.pitch_scale = clampf(pitch, 0.55, 2.1)
	p.play()


func set_night_ambience(is_night: bool) -> void:
	if _ambience_player == null:
		return
	var target_key := "ambience_night" if (is_night and _streams.has("ambience_night")) else "ambience"
	if not _streams.has(target_key):
		return
	var next_stream: AudioStream = _streams[target_key]
	if _ambience_player.stream != next_stream:
		var was_playing := _ambience_player.playing
		_ambience_player.stream = next_stream
		if was_playing:
			_ambience_player.play()


func set_rain_ambience(rain_intensity: float) -> void:
	_rain_active = rain_intensity > 0.08
	_target_rain_db = lerpf(-22.0, -7.5, clampf(rain_intensity, 0.0, 1.0)) if _rain_active else -45.0
	if _rain_active and _rain_ambience_player != null and _rain_ambience_player.stream != null and not _rain_ambience_player.playing:
		_rain_ambience_player.volume_db = -35.0
		_rain_ambience_player.play()


func play_rod_pump() -> void:
	play_sfx("rod_pump", -2.5, randf_range(0.94, 1.08))


func play_toa_announcement(kind: String = "chime") -> void:
	var key_map := {
		"session_start": "toa_session_start",
		"babon": "toa_babon_alert",
		"valid": "toa_valid_catch",
		"foul": "toa_foul_hook",
		"new_record": "toa_new_record",
		"final_countdown": "toa_final_countdown",
	}
	var skey: String = String(key_map.get(kind, "toa_chime"))
	if skey != "toa_chime" and _toa_voice_player != null and _streams.has(skey):
		if master_muted:
			return
		_toa_voice_player.stop()
		_toa_voice_player.stream = _streams[skey]
		_toa_voice_player.volume_db = -1.2
		_toa_voice_player.play()
		return
	play_sfx("toa_chime", -1.5, 1.0)


func play_glosor_bell() -> void:
	play_sfx("glosor_bell", -1.0, randf_range(0.97, 1.05))


func play_lapak_draw() -> void:
	play_sfx("lapak_draw", -1.5, 1.0)


func play_ui_tap() -> void:
	play_sfx("ui_tap", -6.0, randf_range(0.96, 1.05), "UI")


func play_bait_mix() -> void:
	play_sfx("bait_mix", -2.5, randf_range(0.94, 1.08))


func play_cast(power_ratio: float = 0.75, is_remote: bool = false) -> void:
	var vol := -11.0 if is_remote else -1.5
	var pitch := lerpf(0.86, 1.22, clampf(power_ratio, 0.15, 1.0))
	play_sfx("cast", vol, pitch)


func play_bobber_splash(distance_m: float = 12.0, is_remote: bool = false) -> void:
	var atten := clampf((distance_m - 5.0) * 0.35, 0.0, 8.0)
	var base_db := -12.0 if is_remote else -2.0
	play_sfx("splash", base_db - atten, randf_range(0.92, 1.10))


func play_feeding_nibble(cue: String = "subtle_nibble") -> void:
	var pitch := 1.08 if cue == "subtle_nibble" else 0.92
	play_sfx("nibble", -4.0, pitch)


func play_bite_alert(intensity: String = "normal") -> void:
	var pitch := 1.14 if intensity in ["strong", "monster", "aggressive"] else 1.0
	play_sfx("bite", 0.0, pitch)


func play_hook_set() -> void:
	play_sfx("hook_set", -0.5, randf_range(0.96, 1.06))


func play_fish_thrash(is_remote: bool = false) -> void:
	play_sfx("thrash", -10.5 if is_remote else -1.5, randf_range(0.88, 1.10))


func play_net_land(is_remote: bool = false) -> void:
	stop_fight_loops()
	play_sfx("net_land", -10.0 if is_remote else -1.0, randf_range(0.95, 1.04))


func play_weigh_verdict(is_valid_mouth_hook: bool, is_babon: bool = false, is_new_record: bool = false) -> void:
	stop_fight_loops()
	if is_valid_mouth_hook:
		play_sfx("weigh_valid", 1.0 if is_babon else -1.0, 1.06 if is_babon else 1.0)
		if is_new_record:
			play_toa_announcement("new_record")
		elif is_babon:
			play_toa_announcement("babon")
		else:
			play_toa_announcement("valid")
	else:
		play_sfx("weigh_foul", -1.0, 1.0)
		play_toa_announcement("foul")


func play_rule_violation() -> void:
	play_sfx("weigh_foul", -2.0, 0.94)


func play_rod_snap() -> void:
	stop_fight_loops()
	play_sfx("rod_snap", 1.5, randf_range(0.96, 1.05))


func play_chum_splash(is_remote: bool = false) -> void:
	play_sfx("chum_splash", -11.0 if is_remote else -1.5, randf_range(0.92, 1.06))


func play_camera_shutter() -> void:
	play_sfx("camera_shutter", -1.0, randf_range(0.98, 1.03), "UI")


func update_fight_audio(is_fighting: bool, tension: float, is_reeling: bool) -> void:
	if not is_fighting:
		stop_fight_loops()
		return

	# Dynamic tension-reactive Babon fight BGM on the Music bus!
	if _fight_bgm_player != null and _fight_bgm_player.stream != null:
		_fight_bgm_active = true
		var intensity := clampf(tension, 0.0, 1.0)
		_target_fight_bgm_db = lerpf(-15.0, -7.0, intensity)
		_target_fight_bgm_pitch = lerpf(0.97, 1.10, intensity)
		if not _fight_bgm_player.playing:
			_fight_bgm_player.volume_db = -30.0
			_fight_bgm_player.pitch_scale = _target_fight_bgm_pitch
			_fight_bgm_player.play()

	# Iconic spinning-reel drag clicker screams when line tension > 0.42 or fish pulls against drag!
	var drag_scream := tension > 0.44 or (tension > 0.30 and not is_reeling)
	if drag_scream and _drag_clicker_player != null and _drag_clicker_player.stream != null:
		_drag_active = true
		var t_norm := clampf((tension - 0.32) / 0.68, 0.0, 1.0)
		_target_drag_db = lerpf(-14.0, -0.5, t_norm)
		_target_drag_pitch = lerpf(0.86, 1.68, t_norm)
		if not _drag_clicker_player.playing:
			_drag_clicker_player.volume_db = _target_drag_db
			_drag_clicker_player.pitch_scale = _target_drag_pitch
			_drag_clicker_player.play()
	else:
		_drag_active = false

	# Taut monofilament/PE fishing line singing whine under heavy load (tension > 0.56)
	if tension > 0.56 and _tension_whine_player != null and _tension_whine_player.stream != null:
		_whine_active = true
		var w_norm := clampf((tension - 0.56) / 0.44, 0.0, 1.0)
		_target_whine_db = lerpf(-22.0, -5.5, w_norm)
		_target_whine_pitch = lerpf(0.88, 1.48, w_norm)
		if not _tension_whine_player.playing:
			_tension_whine_player.volume_db = -28.0
			_tension_whine_player.pitch_scale = _target_whine_pitch
			_tension_whine_player.play()
	else:
		_whine_active = false

	if is_reeling and _reel_crank_player != null and _reel_crank_player.stream != null:
		_crank_active = true
		_reel_crank_player.pitch_scale = lerpf(1.18, 0.84, clampf(tension, 0.0, 1.0))
		if not _reel_crank_player.playing:
			_reel_crank_player.play()
	else:
		_crank_active = false
		if _reel_crank_player != null and _reel_crank_player.playing:
			_reel_crank_player.stop()


func stop_fight_loops() -> void:
	_drag_active = false
	_crank_active = false
	_whine_active = false
	_fight_bgm_active = false
	_target_fight_bgm_db = -45.0
	if _drag_clicker_player != null and _drag_clicker_player.playing:
		_drag_clicker_player.stop()
	if _reel_crank_player != null and _reel_crank_player.playing:
		_reel_crank_player.stop()
	if _tension_whine_player != null and _tension_whine_player.playing:
		_tension_whine_player.stop()


func get_loaded_sound_count() -> int:
	return _streams.size()


func _exit_tree() -> void:
	stop_fight_loops()
	if _bgm_player != null:
		_bgm_player.stop()
		_bgm_player.stream = null
	if _fight_bgm_player != null:
		_fight_bgm_player.stop()
		_fight_bgm_player.stream = null
	if _ambience_player != null:
		_ambience_player.stop()
		_ambience_player.stream = null
	if _rain_ambience_player != null:
		_rain_ambience_player.stop()
		_rain_ambience_player.stream = null
	if _drag_clicker_player != null:
		_drag_clicker_player.stop()
		_drag_clicker_player.stream = null
	if _reel_crank_player != null:
		_reel_crank_player.stop()
		_reel_crank_player.stream = null
	if _tension_whine_player != null:
		_tension_whine_player.stop()
		_tension_whine_player.stream = null
	for p in _sfx_pool:
		if p != null:
			p.stop()
			p.stream = null
	_streams.clear()


func _process(delta: float) -> void:
	# Subtle natural pitch/volume breathing on ambient empang bed so loops never sound mechanical
	_ambience_drift_t += delta
	if _bgm_player != null and _bgm_player.playing:
		_bgm_player.volume_db = lerpf(_bgm_player.volume_db, _target_bgm_db, minf(1.0, delta * 3.0))
		if not _bgm_active and _bgm_player.volume_db <= -42.0:
			_bgm_player.stop()

	if _fight_bgm_player != null and _fight_bgm_player.playing:
		_fight_bgm_player.volume_db = lerpf(_fight_bgm_player.volume_db, _target_fight_bgm_db, minf(1.0, delta * 4.0))
		_fight_bgm_player.pitch_scale = lerpf(_fight_bgm_player.pitch_scale, _target_fight_bgm_pitch, minf(1.0, delta * 4.0))
		if not _fight_bgm_active and _fight_bgm_player.volume_db <= -42.0:
			_fight_bgm_player.stop()

	if _ambience_player != null and _ambience_player.playing:
		_ambience_player.pitch_scale = 1.0 + sin(_ambience_drift_t * 0.23) * 0.018
		_ambience_player.volume_db = -9.5 + cos(_ambience_drift_t * 0.17) * 1.1

	if _rain_ambience_player != null and _rain_ambience_player.playing:
		_rain_ambience_player.volume_db = lerpf(_rain_ambience_player.volume_db, _target_rain_db, minf(1.0, delta * 3.5))
		if not _rain_active and _rain_ambience_player.volume_db <= -42.0:
			_rain_ambience_player.stop()

	if _tension_whine_player != null and _tension_whine_player.playing:
		if _whine_active:
			_tension_whine_player.volume_db = lerpf(_tension_whine_player.volume_db, _target_whine_db, minf(1.0, delta * 12.0))
			_tension_whine_player.pitch_scale = lerpf(_tension_whine_player.pitch_scale, _target_whine_pitch, minf(1.0, delta * 12.0))
		else:
			_tension_whine_player.volume_db = lerpf(_tension_whine_player.volume_db, -45.0, minf(1.0, delta * 14.0))
			if _tension_whine_player.volume_db <= -42.0:
				_tension_whine_player.stop()

	if _drag_clicker_player == null:
		return
	if _drag_active:
		_drag_clicker_player.volume_db = lerpf(_drag_clicker_player.volume_db, _target_drag_db, minf(1.0, delta * 14.0))
		_drag_clicker_player.pitch_scale = lerpf(_drag_clicker_player.pitch_scale, _target_drag_pitch, minf(1.0, delta * 14.0))
	elif _drag_clicker_player.playing:
		_drag_clicker_player.volume_db = lerpf(_drag_clicker_player.volume_db, -45.0, minf(1.0, delta * 16.0))
		if _drag_clicker_player.volume_db <= -42.0:
			_drag_clicker_player.stop()
