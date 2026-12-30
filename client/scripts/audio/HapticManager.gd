extends Node
class_name HapticFishingManager
## HapticManager remains the single autoload. Durations carry the pattern even
## when Android only supports on/off vibration. No timer runs between events.

const SETTINGS_PATH := "user://haptics_settings.cfg"
const TIER_KG := {"small": 1.4, "medium": 3.4, "large": 5.3, "babon": 7.0, "rare_trophy": 9.0}
signal haptics_toggled(enabled: bool)
signal pulse_requested(duration_ms: int, amplitude: float)

var haptics_enabled := true
var intensity := 0.9
var total_pulses := 0
var last_pattern := ""
var pattern_counts := {}
var _sequence := 0
var _free_at := 0
var _warning_at := 0
var _pull_at := 0
var _previous_force := 0.0
var _previous_shake := 0.0
var _running := false
var _mass := 0.0
var _paused := false


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		haptics_enabled = bool(cfg.get_value("haptics", "enabled", true))
		intensity = clampf(float(cfg.get_value("haptics", "intensity", 0.9)), 0.0, 1.0)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_paused = true
		reset_fight()
	elif what in [NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_APPLICATION_FOCUS_IN]:
		_paused = false


func set_haptics_enabled(enabled: bool) -> void:
	haptics_enabled = enabled
	if not enabled:
		reset_fight()
	_save_settings()
	haptics_toggled.emit(enabled)


func set_intensity(value: float) -> void:
	intensity = clampf(value, 0.0, 1.0)
	_save_settings()


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("haptics", "enabled", haptics_enabled)
	cfg.set_value("haptics", "intensity", intensity)
	cfg.save(SETTINGS_PATH)


func reset_fight() -> void:
	_sequence += 1
	_warning_at = 0
	_pull_at = 0
	_previous_force = 0.0
	_previous_shake = 0.0
	_running = false
	_mass = 0.0


func _pattern(kind: String, duration: int, strength: float, second := 0, priority := false) -> void:
	var now := Time.get_ticks_msec()
	if _paused or not haptics_enabled or intensity <= 0.0 or (not priority and now < _free_at):
		return
	_sequence += 1
	var ticket := _sequence
	last_pattern = kind
	pattern_counts[kind] = int(pattern_counts.get(kind, 0)) + 1
	var delay := duration + 44
	_free_at = now + (delay + second + 48 if second > 0 else duration + 48)
	_pulse(duration, strength)
	if second > 0:
		await get_tree().create_timer(delay * 0.001, false).timeout
		if ticket == _sequence and Time.get_ticks_msec() < _free_at:
			_pulse(second, minf(1.0, strength * 1.16))


func _pulse(duration: int, strength: float) -> void:
	if _paused or not haptics_enabled or intensity <= 0.0:
		return
	# Mid-range Android ERM/LRA motors need >=28 ms to spin up cleanly and perceptual amplitude curve.
	var ms := maxi(28, roundi(duration * lerpf(0.55, 1.15, intensity)))
	var curved := pow(clampf(strength, 0.05, 1.0), 0.65)
	var amplitude := clampf(curved * lerpf(0.45, 1.0, intensity), 0.25, 1.0)
	total_pulses += 1
	pulse_requested.emit(ms, amplitude)
	if OS.get_name() in ["Android", "iOS"]:
		Input.vibrate_handheld(ms, amplitude)


func play_test_pulse() -> void:
	_pattern("test_pulse", 85, 0.85, 65, true)


func play_nibble() -> void:
	_pattern("nibble", 34, 0.48)


func play_false_rub() -> void:
	_pattern("false_rub", 42, 0.36)


func fish_bite(strong := false) -> void:
	_pattern("bite_alert", 95 if strong else 72, 0.96 if strong else 0.82, 70 if strong else 52, true)


func play_strike(hooked: bool, is_mouth := true) -> void:
	if not hooked:
		_pattern("strike_miss", 36, 0.42, 0, true)
	elif is_mouth:
		_pattern("strike_mouth", 115, 1.0, 0, true)
	else:
		_pattern("strike_foul", 72, 0.85, 55, true)


func play_cast_release(power_ratio: float) -> void:
	reset_fight()
	_pattern("cast_release", roundi(36 + 34 * power_ratio), 0.48 + power_ratio * 0.44)


func fish_caught(babon := false) -> void:
	_pattern("land_babon" if babon else "land_valid", 110 if babon else 85, 1.0 if babon else 0.92, 165 if babon else 105, true)


func play_land_verdict(valid_catch: bool, is_babon := false) -> void:
	if valid_catch:
		fish_caught(is_babon)
	else:
		_pattern("land_foul", 80, 0.58, 0, true)


func fish_pull(weight: float, force: float) -> void:
	_mass = clampf(weight / 7.0, 0.0, 1.0)
	var load := clampf(force, 0.0, 1.0)
	_pattern("drag_clicker", roundi(36 + 80 * _mass + 32 * load),
			0.38 + 0.36 * _mass + 0.26 * load, 85 if weight >= 5.0 and load > 0.56 else 0)


func fish_fight(fight_intensity: float) -> void:
	var power := clampf(fight_intensity, 0.0, 1.0)
	_pattern("headshake", roundi(55 + power * 60 + _mass * 32), 0.58 + power * 0.28 + _mass * 0.14,
			roundi(48 + _mass * 68))


func line_warning(tension: float) -> void:
	var now := Time.get_ticks_msec()
	if tension < 0.84 or now < _warning_at or now < _free_at:
		return
	var danger := clampf((tension - 0.84) / 0.16, 0.0, 1.0)
	_warning_at = now + roundi(lerpf(520.0, 165.0, danger))
	_pattern("critical_warning", 52, 0.88 + 0.12 * danger)


func update_fight(tension: float, speed: float, shake: float, rod_load: float,
		weight: float, phase: String, reel: float, drag: float) -> void:
	# Only act on fresh samples, never replay a stalled network snapshot.
	var now := Time.get_ticks_msec()
	var run := phase in ["fish_run", "recovery_burst"] or speed > 0.4
	var force := clampf(0.48 * tension + 0.20 * rod_load + 0.18 * speed + 0.12 * reel * drag, 0.0, 1.0)
	_mass = clampf(weight / 7.0, 0.0, 1.0)
	var surge := (run and not _running) or (shake >= 0.62 and _previous_shake < 0.62)
	if tension >= 0.84 or rod_load > 0.96:
		line_warning(maxf(tension, 0.86 if rod_load > 0.96 else 0.0))
	elif now >= _free_at and now >= _pull_at:
		if surge or force - _previous_force > 0.32:
			fish_fight(maxf(force, shake) + (0.2 if run else 0.0))
			_pull_at = now + 380
		elif speed > 0.12 or (force >= 0.27 and force > _previous_force + 0.006):
			fish_pull(weight, force)
			_pull_at = now + roundi(240 + 220 * _mass)
	_previous_force = force
	_previous_shake = shake
	_running = run
