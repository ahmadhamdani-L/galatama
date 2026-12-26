extends Node
## Mobile Tactile Haptic Engine (Android & iOS) for GALATAMA INDONESIA ONLINE.
## Translates live server-authoritative fishing physics into 5 distinct physical hand sensations:
## 1) Subtle Bait Nibble (ketukan halus ikan mencicipi umpan)
## 2) False Line-Rub / Gesrek Senar (gesekan kumis/ekor lele lewat di senar)
## 3) True Bite & Hook-Set Thud (sentakan joran saat strike menancap)
## 4) Spinning Reel Drag Clicker (getaran ritmis krek-krek-krek mengikuti kecepatan ulur senar!)
## 5) Babon Headshake & Critical Line-Snap Warning (jedug kepala babon & peringatan senar kritis)

const SETTINGS_PATH: String = "user://haptics_settings.cfg"

signal haptics_toggled(enabled: bool)

var haptics_enabled: bool = true
var total_pulses: int = 0
var last_pattern: String = ""
var pattern_counts: Dictionary = {}

var _drag_click_accum: float = 0.0
var _headshake_cd: float = 0.0
var _critical_cd: float = 0.0


func _ready() -> void:
	_load_settings()


func set_haptics_enabled(enabled: bool) -> void:
	haptics_enabled = enabled
	_save_settings()
	haptics_toggled.emit(haptics_enabled)


func play_nibble() -> void:
	_record_pattern("nibble")
	_pulse(14, 0.26)
	get_tree().create_timer(0.09).timeout.connect(func():
		_pulse(16, 0.32)
	)


func play_false_rub() -> void:
	_record_pattern("false_rub")
	_pulse(26, 0.20)


func play_bite_alert() -> void:
	_record_pattern("bite_alert")
	_pulse(34, 0.66)
	get_tree().create_timer(0.11).timeout.connect(func():
		_pulse(24, 0.54)
	)


func play_strike(hooked: bool, is_mouth: bool = true) -> void:
	if not hooked:
		_record_pattern("strike_miss")
		_pulse(18, 0.28)
		return
	if is_mouth:
		_record_pattern("strike_mouth")
		_pulse(68, 0.96)
	else:
		_record_pattern("strike_foul")
		_pulse(42, 0.74)
		get_tree().create_timer(0.08).timeout.connect(func():
			_pulse(36, 0.62)
		)


func play_cast_release(power_ratio: float) -> void:
	_record_pattern("cast_release")
	var dur: int = int(lerpf(14.0, 30.0, clampf(power_ratio, 0.0, 1.0)))
	_pulse(dur, clampf(0.28 + power_ratio * 0.45, 0.25, 0.78))


func play_land_verdict(valid_catch: bool, is_babon: bool = false) -> void:
	if valid_catch:
		_record_pattern("land_babon" if is_babon else "land_valid")
		_pulse(55, 0.88)
		get_tree().create_timer(0.12).timeout.connect(func():
			_pulse(75 if is_babon else 45, 1.0 if is_babon else 0.80)
		)
	else:
		_record_pattern("land_foul")
		_pulse(48, 0.42)


func update_fight_haptics(
	delta: float,
	is_fighting: bool,
	tension: float,
	line_out_speed_mps: float,
	headshake_pulse: float,
	rod_load_ratio: float = 0.5
) -> void:
	if not is_fighting:
		_drag_click_accum = 0.0
		_headshake_cd = 0.0
		_critical_cd = 0.0
		return

	_headshake_cd = maxf(0.0, _headshake_cd - delta)
	_critical_cd = maxf(0.0, _critical_cd - delta)

	# 1. Spinning Reel Drag Clicker ("Krek-krek-krek") proportional to line peeling speed!
	if line_out_speed_mps > 0.12:
		var speed_norm: float = clampf((line_out_speed_mps - 0.12) / 3.2, 0.0, 1.0)
		var click_interval: float = lerpf(0.155, 0.046, speed_norm)
		_drag_click_accum += delta
		if _drag_click_accum >= click_interval:
			_drag_click_accum = 0.0
			_record_pattern("drag_clicker")
			_pulse(11, lerpf(0.36, 0.82, speed_norm))
	else:
		_drag_click_accum = 0.0

	# 2. Heavy Catfish Headshake Thump ("Jedug kepala babon")
	if headshake_pulse > 0.64 and _headshake_cd <= 0.0:
		_headshake_cd = 0.42
		_record_pattern("headshake")
		_pulse(40, clampf(0.55 + tension * 0.40, 0.55, 0.95))

	# 3. Critical Line Tension or Rod Bottom-Out Warning Buzz!
	if (tension > 0.86 or rod_load_ratio > 0.96) and _critical_cd <= 0.0:
		_critical_cd = 0.15
		_record_pattern("critical_warning")
		_pulse(24, 0.94)


func _record_pattern(pat: String) -> void:
	last_pattern = pat
	pattern_counts[pat] = int(pattern_counts.get(pat, 0)) + 1


func _pulse(duration_ms: int, amplitude: float) -> void:
	if not haptics_enabled:
		return
	total_pulses += 1
	if DisplayServer.get_name() != "headless":
		Input.vibrate_handheld(maxi(8, duration_ms), clampf(amplitude, 0.05, 1.0))


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		haptics_enabled = bool(cfg.get_value("haptics", "enabled", true))


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("haptics", "enabled", haptics_enabled)
	cfg.save(SETTINGS_PATH)
