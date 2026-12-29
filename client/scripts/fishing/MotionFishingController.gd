extends Node
## Samples are in device coordinates. Projecting onto the resting acceleration
## makes a vertical lift independent of the phone's initial landscape angle.

signal jerk_detected(strength: float, excessive: bool)

const SAVE_PATH := "user://motion_fishing.cfg"
var enabled := false
var sensitivity := 1.0
var calibrated := false
var lift := 0.0 # signed, normalized rod input
var _rest := Vector3.ZERO
var _gravity := Vector3.ZERO
var _settle := 0.0
var _cooldown := 0.0
var _impulse := 0.0
var _filtered := 0.0
var _armed := true
var _peak := 0.0
var _window := 0.0
var _can_hook := false


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		enabled = bool(cfg.get_value("motion", "enabled", false))
		sensitivity = clampf(float(cfg.get_value("motion", "sensitivity", 1.0)), 0.55, 1.8)


func configure(active: bool, gain: float) -> void:
	enabled = active
	sensitivity = clampf(gain, 0.55, 1.8)
	calibrate()
	var cfg := ConfigFile.new()
	cfg.set_value("motion", "enabled", enabled)
	cfg.set_value("motion", "sensitivity", sensitivity)
	cfg.save(SAVE_PATH)


func calibrate() -> void:
	_rest = Vector3.ZERO
	_gravity = Vector3.ZERO
	_settle = 0.0
	calibrated = false
	_armed = true
	_impulse = 0.0
	_filtered = 0.0
	_window = 0.0
	_cooldown = 0.0
	lift = 0.0


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		calibrate()


func sample(accel: Vector3, gyro: Vector3, delta: float, biting: bool) -> void:
	if not enabled or accel.is_zero_approx() or delta > 0.25:
		calibrate()
		return
	var dt := minf(delta, 0.08)
	if not calibrated:
		if absf(accel.length() - 9.81) > 1.2 or gyro.length() > 0.5:
			_settle = 0.0
			return
		_rest = _rest.lerp(accel, dt / maxf(dt, _settle + dt))
		_settle += dt
		if _settle >= 0.32:
			_gravity = _rest
			calibrated = true
		return

	var vertical := (accel - _gravity).dot(_gravity.normalized())
	_gravity = _gravity.lerp(accel, 1.0 - exp(-dt * 3.8))
	_filtered = lerpf(_filtered, vertical, 1.0 - exp(-dt * 34.0))
	_cooldown = maxf(0.0, _cooldown - dt)
	# A downward start must not trigger a hook on the braking rebound.
	if absf(_filtered) < 0.35 and _cooldown <= 0.0:
		_armed = true
	_impulse = move_toward(_impulse, 0.0, dt * 1.8)
	if absf(_filtered) > 0.48 and _cooldown < 0.28:
		_impulse = clampf(_filtered * 0.45 * sensitivity, -1.0, 1.0)
	if _armed and _filtered < -0.85:
		_armed = false
		_cooldown = 0.40
	if _armed and _filtered * sensitivity > 1.35:
		_armed = false
		_can_hook = biting
		_cooldown = 0.62
		_peak = 0.0
		_window = 0.065
	if _window > 0.0:
		_peak = maxf(_peak, vertical)
		_window -= dt
		if _window <= 0.0:
			_impulse = clampf(_peak * sensitivity / 3.5, 0.35, 1.0)
			if _can_hook and biting:
				jerk_detected.emit(_impulse, _peak > 8.0)
	# Accelerometer pitch holds the rod up. Gyro pitch provides a small lead
	# when available. Neither tilt nor gyro alone can strike.
	var pitch := _rest.signed_angle_to(_gravity, Vector3.RIGHT)
	var tilt := clampf((-pitch + gyro.x * 0.055) * 2.9 * sensitivity, -1.0, 1.0)
	var target := clampf(tilt + _impulse, -1.0, 1.0)
	lift = lerpf(lift, target, 1.0 - exp(-dt * 13.0))
