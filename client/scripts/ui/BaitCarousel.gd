extends Control
## Coordinates are in fractional card widths. Child cards are display-only,
## so a swipe cannot buy an ingredient or change its recipe quantity.

signal selected(index: int)
const STRIDE := 218.0
var index := 0
var _offset := 0.0
var _speed := 0.0
var _pointer := -2
var _start := 0.0
var _last := 0.0
var _last_ms := 0


func _ready() -> void:
	clip_contents = true
	custom_minimum_size = Vector2(378, 204)
	resized.connect(_layout)
	visibility_changed.connect(func():
		_pointer = -2
		_offset = index
		_layout()
	)
	set_process(false)


func add_card(card: PanelContainer) -> void:
	add_child(card)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in card.find_children("*", "Control", true, false):
		child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layout()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT] and _pointer != -2:
		_pointer = -2
		set_process(true)


func choose(next: int) -> void:
	index = clampi(next, 0, get_child_count() - 1)
	selected.emit(index)
	set_process(true)


func _layout() -> void:
	for i in get_child_count():
		var card := get_child(i) as Control
		var x := (i - _offset) * STRIDE
		card.visible = absf(x) < (size.x + STRIDE) * 0.5
		if card.visible:
			card.size = Vector2(STRIDE - 10, size.y - 6)
			card.position = (size - card.size) * 0.5 + Vector2.RIGHT * x
			card.modulate.a = lerpf(1.0, 0.52, minf(1.0, absf(i - _offset)))


func _gui_input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		var id: int = event.index if event is InputEventScreenTouch else -1
		if event.pressed and _pointer == -2:
			_pointer = id
			_start = event.position.x
			_last = _start
			_last_ms = Time.get_ticks_msec()
			_speed = 0.0
			set_process(false)
		elif not event.pressed and _pointer == id:
			_pointer = -2
			if event is InputEventScreenTouch and event.canceled:
				choose(index)
			elif absf(event.position.x - _start) < 8.0:
				choose(roundi(_offset + (event.position.x - size.x * 0.5) / STRIDE))
			else:
				var coast := clampf(_speed * 0.13, -3.0, 3.0) if Time.get_ticks_msec() - _last_ms < 100 else 0.0
				choose(roundi(_offset + coast))
		accept_event()
	elif (event is InputEventScreenDrag and event.index == _pointer) or (event is InputEventMouseMotion and _pointer == -1):
		var now := Time.get_ticks_msec()
		var dx: float = (_last - event.position.x) / STRIDE
		_speed = lerpf(_speed, dx * 1000.0 / maxi(8, now - _last_ms), 0.48)
		_offset = clampf(_offset + dx, 0.0, get_child_count() - 1)
		_last = event.position.x
		_last_ms = now
		_layout()
		accept_event()


func _process(delta: float) -> void:
	_offset = lerpf(_offset, index, 1.0 - exp(-delta * 19.0))
	if absf(_offset - index) < 0.002:
		_offset = index
		set_process(false)
	_layout()
