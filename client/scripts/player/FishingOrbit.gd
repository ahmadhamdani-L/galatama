extends Node3D
## A top-level pivot so walking and server reconciliation are damped separately
## from orbit input. Only touches starting outside GUI controls are admitted.

const MIN_ZOOM := 0.78
const MAX_ZOOM := 3.2
var yaw := 0.0
var pitch := 0.0
var zoom := 1.0
var _fingers := {}
var _mouse := false
var _pitch := 0.0
var _zoom := 1.0
var _arm := 1.0
var _probe := PhysicsShapeQueryParameters3D.new()
var _camera: Camera3D


func _ready() -> void:
	top_level = true
	var sphere := SphereShape3D.new()
	sphere.radius = 0.13
	_probe.shape = sphere
	_probe.collision_mask = 1 | 8 # scenery and camera-only obstacles, excluding the walking barrier


func center_on(actor: Vector3, heading: float) -> void:
	global_position = actor + Vector3.UP * 1.48
	yaw = heading
	rotation.y = heading
	pitch = 0.0
	_pitch = 0.0
	cancel_drag()


func cancel_drag() -> void:
	_fingers.clear()
	_mouse = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		cancel_drag()


func _unhandled_input(event: InputEvent) -> void:
	if _camera == null or not _camera.current or get_parent().controls_blocked:
		return
	if event is InputEventScreenTouch and event.pressed and _fingers.size() < 2:
		_fingers[event.index] = event.position
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_RIGHT: _mouse = true
			MOUSE_BUTTON_WHEEL_UP: zoom = maxf(MIN_ZOOM, zoom * 0.88)
			MOUSE_BUTTON_WHEEL_DOWN: zoom = minf(MAX_ZOOM, zoom / 0.88)


func _input(event: InputEvent) -> void:
	if _fingers.is_empty() and not _mouse:
		return
	if not _camera.current or get_parent().controls_blocked:
		cancel_drag()
		return
	if event is InputEventScreenTouch and not event.pressed:
		_fingers.erase(event.index)
	elif event is InputEventScreenDrag and _fingers.has(event.index):
		var previous: Vector2 = _fingers[event.index]
		if _fingers.size() == 2:
			for id in _fingers:
				if id != event.index:
					var other: Vector2 = _fingers[id]
					var scale_ratio := maxf(24.0, previous.distance_to(other)) / maxf(24.0, event.position.distance_to(other))
					zoom = clampf(zoom * scale_ratio, MIN_ZOOM, MAX_ZOOM)
		else:
			rotate_view(event.position - previous)
		_fingers[event.index] = event.position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
		_mouse = false
	elif event is InputEventMouseMotion and _mouse:
		rotate_view(event.relative)


func rotate_view(motion: Vector2) -> void:
	var gain := GraphicsSettingsManager.camera_sensitivity * PI / get_viewport().get_visible_rect().size.y
	yaw = wrapf(yaw - motion.x * gain, -PI, PI)
	pitch = clampf(pitch + motion.y * gain, -0.28, 0.86)


func follow(camera: Camera3D, actor: Vector3, offset: Vector3, look: Vector3, dt: float) -> void:
	_camera = camera
	# Physical Gamepad Right Stick 360° camera orbit & D-Pad Up/Down zoom
	var parent_node := get_parent()
	if parent_node == null or not bool(parent_node.get("controls_blocked")):
		var rx := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
		var ry := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
		if absf(rx) > 0.16 or absf(ry) > 0.16:
			var g := GraphicsSettingsManager.camera_sensitivity * 2.1 * dt
			yaw = wrapf(yaw - (rx if absf(rx) > 0.16 else 0.0) * g, -PI, PI)
			pitch = clampf(pitch + (ry if absf(ry) > 0.16 else 0.0) * g * 0.75, -0.28, 0.86)
		if Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_UP):
			zoom = maxf(MIN_ZOOM, zoom - dt * 1.35)
		elif Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_DOWN):
			zoom = minf(MAX_ZOOM, zoom + dt * 1.35)
	var smooth := 1.0 - exp(-dt * 16.0)
	var focus := actor + Vector3.UP * 1.48
	global_position = global_position.lerp(focus, smooth)
	# Keep the center outside the angler's head during server corrections.
	if global_position.distance_squared_to(focus) > 0.09:
		global_position = focus
	rotation.y = lerp_angle(rotation.y, yaw, smooth)
	_pitch = lerpf(_pitch, pitch, smooth)
	_zoom = lerpf(_zoom, zoom, smooth)
	offset.y -= 0.23
	look.y -= 0.23
	var desired := offset.rotated(Vector3.RIGHT, -_pitch) * _zoom
	desired.y = maxf(desired.y, 0.35 - global_position.y)
	var distance := desired.length()
	_probe.transform = Transform3D(Basis.IDENTITY, global_position)
	_probe.motion = global_basis * desired
	var hit := get_world_3d().direct_space_state.cast_motion(_probe)
	var clear := distance * hit[0]
	# Where a wall prevents a normal orbit, move above the angler's head.
	# A second sweep checks the same roof and canopy geometry.
	if clear < 0.84:
		desired = Vector3.UP * 0.94
		distance = desired.length()
		_probe.motion = desired
		clear = distance * get_world_3d().direct_space_state.cast_motion(_probe)[0]
	# Retract immediately, extend smoothly.
	_arm = minf(clear, lerpf(_arm, distance, smooth))
	camera.position = desired.normalized() * _arm
	var center := look.rotated(Vector3.RIGHT, -_pitch)
	camera.look_at(to_global(center), Vector3.UP)
