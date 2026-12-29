extends RefCounted
class_name PremiumWidgets
## Custom vector-drawn mobile UI widgets matching the Galatama Indonesia Online visual target:
## - Angler portrait badge, Gold/Diamond/Ticket currency vector icons, Wi-Fi ping icon
## - Smooth translucent circular Virtual Joystick
## - Circular glass action buttons (Umpan, Serok, Reel, Chat, Emote, Settings) + Glowing Golden Double-Ring CAST button
## - Curved segmented arc Power / Tension gauge ("Power 78%")
## - Illustrated 2x3 bait ingredient icons (Pelet, Tepung, Essen Lele, Kroto, Jagung, Vanili)


static func format_idr_number(val: int) -> String:
	var s := str(absi(val))
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			out = "." + out
		out = s[i] + out
		count += 1
	return ("-" + out) if val < 0 else out


static func make_glass_pill(bg: Color = Color(0.06, 0.09, 0.13, 0.84), radius: int = 18, border_col: Color = Color(0.85, 0.90, 0.96, 0.18), border_w: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_width_left = border_w
	sb.border_width_top = border_w
	sb.border_width_right = border_w
	sb.border_width_bottom = border_w
	sb.border_color = border_col
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	sb.shadow_size = 6
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 7
	sb.content_margin_bottom = 7
	return sb


# ==============================================================================
# 1. STYLIZED ANGLER AVATAR EMBLEM (Clean Vector Avatar — No Cropped Photo!)
# ==============================================================================
class AvatarBadge extends Control:
	var accent_color: Color = Color(0.98, 0.80, 0.24)
	var bg_top: Color = Color(0.08, 0.22, 0.30)
	var bg_bot: Color = Color(0.04, 0.10, 0.16)

	func _init() -> void:
		custom_minimum_size = Vector2(46, 46)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.47
		# Outer soft gold glow + dark medallion base
		draw_circle(c, r + 1.5, Color(accent_color.r, accent_color.g, accent_color.b, 0.28))
		draw_circle(c, r, bg_bot)
		# Upper teal sheen arc
		draw_circle(c + Vector2(0.0, -r * 0.16), r * 0.82, Color(bg_top.r, bg_top.g, bg_top.b, 0.88))
		# Stylized Angler Shoulders (Jersey silhouette with gold collar trim)
		var shoulders := PackedVector2Array([
			c + Vector2(-r * 0.64, r * 0.72),
			c + Vector2(-r * 0.48, r * 0.32),
			c + Vector2(-r * 0.18, r * 0.22),
			c + Vector2(0.0, r * 0.34),
			c + Vector2(r * 0.18, r * 0.22),
			c + Vector2(r * 0.48, r * 0.32),
			c + Vector2(r * 0.64, r * 0.72),
		])
		draw_colored_polygon(shoulders, Color(0.14, 0.17, 0.22))
		# Red/Gold V-neck jersey stripe
		draw_line(c + Vector2(-r * 0.20, r * 0.24), c + Vector2(0.0, r * 0.44), Color(0.92, 0.26, 0.22), 2.0, true)
		draw_line(c + Vector2(r * 0.20, r * 0.24), c + Vector2(0.0, r * 0.44), Color(0.92, 0.26, 0.22), 2.0, true)
		# Stylized Head
		draw_circle(c + Vector2(0.0, -r * 0.08), r * 0.30, Color(0.86, 0.66, 0.48))
		# Stylized Fishing Cap (Crown + Brim + Gold emblem)
		var cap_pts := PackedVector2Array([
			c + Vector2(-r * 0.33, -r * 0.16),
			c + Vector2(-r * 0.28, -r * 0.42),
			c + Vector2(0.0, -r * 0.50),
			c + Vector2(r * 0.28, -r * 0.42),
			c + Vector2(r * 0.33, -r * 0.16),
		])
		draw_colored_polygon(cap_pts, Color(0.10, 0.14, 0.20))
		# Cap visor brim
		draw_line(c + Vector2(-r * 0.26, -r * 0.16), c + Vector2(r * 0.44, -r * 0.13), accent_color, 2.4, true)
		# Subtle golden crest dot on cap
		draw_circle(c + Vector2(0.0, -r * 0.30), r * 0.075, accent_color)
		# Gold metallic double-ring frame
		draw_arc(c, r - 0.5, 0.0, TAU, 36, accent_color, 2.2, true)
		draw_arc(c, r - 3.2, 0.0, TAU, 32, Color(1.0, 0.94, 0.72, 0.35), 1.0, true)
		# Mini golden fish crest badge at bottom-right
		var bc := c + Vector2(r * 0.62, r * 0.60)
		draw_circle(bc, r * 0.25, Color(0.06, 0.11, 0.16))
		draw_arc(bc, r * 0.25, 0.0, TAU, 16, accent_color, 1.4, true)
		draw_circle(bc, r * 0.10, accent_color)


# ==============================================================================
# 2. CURRENCY & TELEMETRY VECTOR ICONS (GOLD / DIAMOND / TICKET / WIFI / TROPHY / PIN)
# ==============================================================================
class VectorIcon extends Control:
	var icon_kind: String = "gold"

	func _init(p_kind: String = "gold", sz: Vector2 = Vector2(22, 22)) -> void:
		icon_kind = p_kind
		custom_minimum_size = sz
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.44
		match icon_kind:
			"gold":
				draw_circle(c, r, Color(0.96, 0.72, 0.12))
				draw_circle(c, r * 0.74, Color(1.0, 0.86, 0.28))
				draw_arc(c, r * 0.74, 0.0, TAU, 18, Color(0.82, 0.54, 0.06), 1.6, true)
				draw_circle(c, r * 0.28, Color(0.90, 0.62, 0.08))
			"diamond":
				var pts := PackedVector2Array([
					c + Vector2(0, -r),
					c + Vector2(r * 0.95, -r * 0.20),
					c + Vector2(0, r),
					c + Vector2(-r * 0.95, -r * 0.20),
				])
				draw_colored_polygon(pts, Color(0.26, 0.76, 1.0))
				var top_pts := PackedVector2Array([
					c + Vector2(0, -r),
					c + Vector2(r * 0.95, -r * 0.20),
					c + Vector2(0, -r * 0.05),
					c + Vector2(-r * 0.95, -r * 0.20),
				])
				draw_colored_polygon(top_pts, Color(0.62, 0.92, 1.0))
			"ticket":
				var rect := Rect2(c - Vector2(r * 0.95, r * 0.62), Vector2(r * 1.9, r * 1.24))
				draw_rect(rect, Color(0.90, 0.22, 0.24), true)
				draw_rect(rect.grow(-2.2), Color(1.0, 0.78, 0.78), false, 1.3)
				draw_circle(c, r * 0.22, Color(1.0, 0.86, 0.34))
			"trophy":
				draw_rect(Rect2(c.x - r * 0.55, c.y - r * 0.75, r * 1.1, r * 0.82), Color(0.98, 0.78, 0.18), true)
				draw_rect(Rect2(c.x - r * 0.16, c.y + r * 0.05, r * 0.32, r * 0.45), Color(0.92, 0.70, 0.14), true)
				draw_rect(Rect2(c.x - r * 0.48, c.y + r * 0.48, r * 0.96, r * 0.24), Color(0.98, 0.78, 0.18), true)
			"wifi":
				for i in range(3):
					var ar: float = r * (0.36 + float(i) * 0.32)
					draw_arc(c + Vector2(0, r * 0.42), ar, PI * 1.22, PI * 1.78, 12, Color(0.28, 0.96, 0.52), 2.2, true)
				draw_circle(c + Vector2(0, r * 0.48), 2.2, Color(0.28, 0.96, 0.52))
			"pin":
				draw_circle(c + Vector2(0, -r * 0.20), r * 0.56, Color(0.95, 0.97, 1.0))
				var tri := PackedVector2Array([
					c + Vector2(-r * 0.46, -r * 0.02),
					c + Vector2(r * 0.46, -r * 0.02),
					c + Vector2(0, r * 0.92),
				])
				draw_colored_polygon(tri, Color(0.95, 0.97, 1.0))
				draw_circle(c + Vector2(0, -r * 0.22), r * 0.22, Color(0.10, 0.14, 0.18))
			"fish_pill":
				draw_circle(c + Vector2(-2, 0), r * 0.55, Color(0.94, 0.97, 1.0))
				var tail := PackedVector2Array([
					c + Vector2(r * 0.25, 0),
					c + Vector2(r * 0.88, -r * 0.48),
					c + Vector2(r * 0.88, r * 0.48),
				])
				draw_colored_polygon(tail, Color(0.94, 0.97, 1.0))
			"warn":
				draw_circle(c, r, Color(0.98, 0.78, 0.14))
				draw_rect(Rect2(c.x - 1.6, c.y - r * 0.55, 3.2, r * 0.68), Color(0.10, 0.10, 0.12), true)
				draw_circle(c + Vector2(0, r * 0.42), 2.0, Color(0.10, 0.10, 0.12))
			"weather_sun":
				draw_circle(c, r * 0.52, Color(1.0, 0.82, 0.22))
				for i in range(8):
					var a := float(i) * TAU / 8.0
					draw_line(c + Vector2(cos(a), sin(a)) * (r * 0.66), c + Vector2(cos(a), sin(a)) * (r * 0.94), Color(1.0, 0.86, 0.34), 1.8, true)
			"weather_cloud":
				draw_circle(c + Vector2(-r * 0.28, r * 0.10), r * 0.42, Color(0.82, 0.88, 0.95))
				draw_circle(c + Vector2(r * 0.08, -r * 0.12), r * 0.50, Color(0.90, 0.94, 0.99))
				draw_circle(c + Vector2(r * 0.40, r * 0.12), r * 0.36, Color(0.80, 0.86, 0.94))
			"weather_rain":
				draw_circle(c + Vector2(-r * 0.22, -r * 0.12), r * 0.38, Color(0.74, 0.82, 0.92))
				draw_circle(c + Vector2(r * 0.16, -r * 0.22), r * 0.44, Color(0.82, 0.89, 0.97))
				for dx in [-0.32, 0.04, 0.38]:
					draw_line(c + Vector2(r * dx, r * 0.28), c + Vector2(r * (dx - 0.14), r * 0.82), Color(0.38, 0.82, 1.0), 1.8, true)
			"dusk":
				draw_arc(c + Vector2(0, r * 0.22), r * 0.56, PI, TAU, 16, Color(1.0, 0.62, 0.20), 4.0, true)
				draw_line(c + Vector2(-r * 0.85, r * 0.28), c + Vector2(r * 0.85, r * 0.28), Color(0.98, 0.82, 0.44), 2.0, true)
			"moon":
				draw_circle(c, r * 0.66, Color(0.96, 0.90, 0.52))
				draw_circle(c + Vector2(r * 0.26, -r * 0.18), r * 0.54, Color(0.06, 0.10, 0.16))
				draw_circle(c + Vector2(-r * 0.55, -r * 0.52), 1.6, Color(0.45, 1.0, 0.62))
			"dice":
				var dr := Rect2(c - Vector2(r * 0.78, r * 0.78), Vector2(r * 1.56, r * 1.56))
				draw_rect(dr, Color(0.96, 0.84, 0.32), true)
				for dp in [Vector2(-0.36, -0.36), Vector2(0.0, 0.0), Vector2(0.36, 0.36), Vector2(-0.36, 0.36), Vector2(0.36, -0.36)]:
					draw_circle(c + dp * r, 1.7, Color(0.10, 0.12, 0.16))
			"ribbon":
				draw_colored_polygon(PackedVector2Array([
					c + Vector2(-r * 0.22, -r * 0.15),
					c + Vector2(-r * 0.68, r * 0.78),
					c + Vector2(-r * 0.08, r * 0.52),
				]), Color(0.92, 0.16, 0.18))
				draw_colored_polygon(PackedVector2Array([
					c + Vector2(r * 0.22, -r * 0.15),
					c + Vector2(r * 0.08, r * 0.52),
					c + Vector2(r * 0.68, r * 0.78),
				]), Color(0.92, 0.16, 0.18))
				draw_circle(c + Vector2(0, -r * 0.22), r * 0.44, Color(0.98, 0.80, 0.18))


# ==============================================================================
# 3. TRANSLUCENT CIRCULAR VIRTUAL JOYSTICK (WALKING & SEATED LATERAL AIM)
# ==============================================================================
class GalatamaJoystick extends Control:
	signal vector_changed(vec: Vector2)

	var output_vector: Vector2 = Vector2.ZERO
	var _pointer := -2

	func _init() -> void:
		custom_minimum_size = Vector2(146, 146)
		visibility_changed.connect(reset)

	func reset() -> void:
		_pointer = -2
		output_vector = Vector2.ZERO
		vector_changed.emit(output_vector)
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
			var id: int = event.index if event is InputEventScreenTouch else -1
			if event.pressed and _pointer == -2:
				_pointer = id
				_update_knob(event.position)
			elif not event.pressed and _pointer == id:
				reset()
			accept_event()
		elif (event is InputEventScreenDrag and event.index == _pointer) or (event is InputEventMouseMotion and _pointer == -1):
			_update_knob(event.position)
			accept_event()

	func _update_knob(local_pos: Vector2) -> void:
		var center := size * 0.5
		var max_r := minf(size.x, size.y) * 0.36
		var delta := local_pos - center
		if delta.length() > max_r:
			delta = delta.normalized() * max_r
		output_vector = delta / maxf(1.0, max_r)
		vector_changed.emit(output_vector)
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var outer_r := minf(size.x, size.y) * 0.47
		draw_circle(c, outer_r, Color(0.12, 0.15, 0.18, 0.46))
		draw_arc(c, outer_r, 0.0, TAU, 40, Color(0.92, 0.96, 1.0, 0.32), 2.0, true)
		draw_arc(c, outer_r * 0.52, 0.0, TAU, 28, Color(0.92, 0.96, 1.0, 0.16), 1.4, true)

		# 4 crisp directional chevrons matching reference screenshot
		var chev_col := Color(0.95, 0.97, 1.0, 0.62)
		var d: float = outer_r * 0.76
		var dirs: Array[Vector2] = [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]
		for dir in dirs:
			var tip: Vector2 = c + dir * (d + 5.0)
			var perp: Vector2 = Vector2(-dir.y, dir.x) * 5.0
			var base: Vector2 = c + dir * (d - 2.0)
			draw_colored_polygon(PackedVector2Array([tip, base + perp, base - perp]), chev_col)

		var knob_pos := c + output_vector * (outer_r * 0.46)
		draw_circle(knob_pos, outer_r * 0.34, Color(0.90, 0.93, 0.96, 0.68))
		draw_arc(knob_pos, outer_r * 0.34, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.85), 1.8, true)


# ==============================================================================
# 4. CIRCULAR MOBILE ACTION BUTTONS & GLOWING GOLDEN RING "CAST" BUTTON
# ==============================================================================
class CircularActionButton extends Control:
	signal pressed()
	signal hold_started()
	signal hold_released()
	signal hold_canceled()

	var kind: String = "cast" # umpan | serok | reel | cast | chat | emote | gear
	var caption: String = "CAST"
	var is_primary_gold: bool = false
	var highlight_active: bool = false
	var badge_ratio: float = -1.0 # Optional 0..1 progress ring (e.g. bait condition or tension)
	var _is_down: bool = false
	var _hover: bool = false
	var _pulse_t: float = 0.0

	func _init(p_kind: String, p_caption: String, p_sz: Vector2, p_gold: bool = false) -> void:
		kind = p_kind
		caption = p_caption
		custom_minimum_size = p_sz
		is_primary_gold = p_gold
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(func(): _hover = true; queue_redraw())
		mouse_exited.connect(func(): _hover = false; queue_redraw())
		visibility_changed.connect(cancel_press)

	var _pointer := -2

	func cancel_press() -> void:
		if _is_down:
			_is_down = false
			_pointer = -2
			hold_canceled.emit()
			queue_redraw()

	func _notification(what: int) -> void:
		if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
			cancel_press()

	func _process(delta: float) -> void:
		if is_visible_in_tree() and (is_primary_gold or highlight_active):
			_pulse_t += delta * 3.4
			queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
			var id: int = event.index if event is InputEventScreenTouch else -1
			if event.pressed and not _is_down:
				_pointer = id
				_is_down = true
				hold_started.emit()
			elif not event.pressed and _is_down and _pointer == id:
				if event.canceled:
					cancel_press()
				else:
					_is_down = false
					_pointer = -2
					hold_released.emit()
					pressed.emit()
			queue_redraw()
			accept_event()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.44
		if _is_down:
			r *= 0.95

		if is_primary_gold:
			# Radiant double golden aura ring matching the big "CAST" button in the reference screenshot!
			var glow_a: float = 0.28 + sin(_pulse_t) * 0.10
			var ring_col := Color(1.0, 0.78, 0.22) if not highlight_active else Color(1.0, 0.46, 0.12)
			draw_circle(c, r + 7.0, Color(ring_col.r, ring_col.g, ring_col.b, glow_a * 0.55))
			draw_circle(c, r + 3.0, Color(ring_col.r, ring_col.g, ring_col.b, glow_a))
			draw_circle(c, r, Color(0.10, 0.12, 0.14, 0.88))
			draw_arc(c, r, 0.0, TAU, 48, ring_col.lightened(0.25), 3.4, true)
			draw_arc(c, r - 5.0, 0.0, TAU, 44, Color(ring_col.r, ring_col.g, ring_col.b, 0.55), 1.4, true)
		else:
			var bg := Color(0.08, 0.12, 0.16, 0.84) if not _hover else Color(0.13, 0.19, 0.25, 0.90)
			var brd := Color(0.68, 0.84, 0.94, 0.42)
			if highlight_active:
				brd = Color(0.28, 0.98, 0.58, 0.95)
				draw_circle(c, r + 4.0, Color(0.22, 0.96, 0.54, 0.26 + sin(_pulse_t) * 0.10))
			draw_circle(c, r, bg)
			draw_arc(c, r, 0.0, TAU, 36, brd, 2.0, true)

		if badge_ratio >= 0.0:
			var bcol := Color(0.28, 0.95, 0.55) if badge_ratio > 0.35 else Color(1.0, 0.55, 0.18)
			draw_arc(c, r - 2.2, -PI * 0.5, -PI * 0.5 + TAU * clampf(badge_ratio, 0.0, 1.0), 28, bcol, 2.8, true)

		# Draw custom crisp vector artwork inside button
		var ic := c + (Vector2(0, -8) if not caption.is_empty() else Vector2.ZERO)
		match kind:
			"umpan", "serok", "reel", "cast":
				var sheet := preload("res://assets/tackle.png")
				var index := ["umpan", "serok", "reel", "cast"].find(kind)
				if is_primary_gold:
					index = {"UMPAN":0, "SEROK!":1, "GULUNG":2}.get(caption, 3)
				var src := [Rect2(0,0,620,580), Rect2(620,0,634,580), Rect2(0,580,600,674), Rect2(600,580,654,674)]
				var extent := Vector2.ONE * r * 1.18
				draw_texture_rect_region(sheet, Rect2(ic - extent * 0.5, extent), src[index])
			"chat":
				draw_circle(c + Vector2(0, -1), r * 0.48, Color(0.95, 0.97, 1.0))
				draw_colored_polygon(PackedVector2Array([
					c + Vector2(-6, r * 0.32), c + Vector2(-13, r * 0.56), c + Vector2(1, r * 0.42),
				]), Color(0.95, 0.97, 1.0))
				for dx in [-5.0, 0.0, 5.0]:
					draw_circle(c + Vector2(dx, -1), 1.7, Color(0.12, 0.16, 0.22))
			"emote":
				draw_circle(c, r * 0.50, Color(0.96, 0.97, 1.0))
				draw_circle(c + Vector2(-5, -3), 2.0, Color(0.12, 0.15, 0.20))
				draw_circle(c + Vector2(5, -3), 2.0, Color(0.12, 0.15, 0.20))
				draw_arc(c + Vector2(0, 1), 6.0, 0.2, PI - 0.2, 12, Color(0.12, 0.15, 0.20), 2.0, true)
			"gear":
				draw_arc(c, r * 0.36, 0.0, TAU, 18, Color(0.94, 0.96, 1.0), 4.2, true)
				for i in range(8):
					var a := float(i) * TAU / 8.0
					draw_line(c + Vector2(cos(a), sin(a)) * (r * 0.36), c + Vector2(cos(a), sin(a)) * (r * 0.54), Color(0.94, 0.96, 1.0), 3.2, true)

		if not caption.is_empty():
			var font := ThemeDB.fallback_font
			var fsize := 20 if is_primary_gold else 15
			var text_pos := Vector2(0.0, c.y + (r * 0.58 if is_primary_gold else r * 0.66))
			draw_string(font, text_pos, caption, HORIZONTAL_ALIGNMENT_CENTER, size.x, fsize, Color(0.98, 0.98, 0.98))


# ==============================================================================
# 5. CURVED SEGMENTED POWER & FIGHT TENSION ARC GAUGE (MATCHING REFERENCE PANEL!)
# ==============================================================================
class CurvedPowerArcGauge extends Control:
	var power_ratio: float = 0.78 # 0.0 .. 1.0
	var secondary_ratio: float = -1.0 # When >= 0, renders Fish Stamina inner arc during Fight!
	var title_text: String = "Power"

	func _init() -> void:
		custom_minimum_size = Vector2(210, 260)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var arc_center := Vector2(215.0, 195.0)
		var radius := 162.0
		var start_ang := deg_to_rad(186.0)
		var end_ang := deg_to_rad(252.0)

		# Outer dark translucent curved bezel
		draw_arc(arc_center, radius, start_ang - 0.03, end_ang + 0.03, 36, Color(0.05, 0.08, 0.11, 0.76), 28.0, true)
		draw_arc(arc_center, radius + 14.0, start_ang - 0.03, end_ang + 0.03, 36, Color(0.95, 0.92, 0.80, 0.55), 2.0, true)
		draw_arc(arc_center, radius - 14.0, start_ang - 0.03, end_ang + 0.03, 36, Color(0.95, 0.92, 0.80, 0.40), 1.6, true)

		# 14 segmented color blocks (Cyan-Green -> Lime -> Yellow -> Orange -> Red)
		var seg_count := 14
		var active_segs := int(round(clampf(power_ratio, 0.0, 1.0) * float(seg_count)))
		var total_span := end_ang - start_ang
		var gap := 0.012
		var seg_span := (total_span - gap * float(seg_count - 1)) / float(seg_count)

		for i in range(seg_count):
			var u := float(i) / float(seg_count - 1)
			var a0 := start_ang + float(i) * (seg_span + gap)
			var a1 := a0 + seg_span
			var col := Color(0.14, 0.82, 0.68)
			if u < 0.35:
				col = Color(0.12, 0.78, 0.72).lerp(Color(0.32, 0.92, 0.36), u / 0.35)
			elif u < 0.70:
				col = Color(0.32, 0.92, 0.36).lerp(Color(0.98, 0.82, 0.16), (u - 0.35) / 0.35)
			else:
				col = Color(0.98, 0.82, 0.16).lerp(Color(0.96, 0.28, 0.14), (u - 0.70) / 0.30)

			if i >= active_segs:
				col = Color(col.r * 0.25, col.g * 0.25, col.b * 0.25, 0.32)
			draw_arc(arc_center, radius, a0, a1, 6, col, 20.0, true)

		if secondary_ratio >= 0.0:
			var s_end := start_ang + total_span * clampf(secondary_ratio, 0.0, 1.0)
			draw_arc(arc_center, radius - 22.0, start_ang, end_ang, 24, Color(0.1, 0.14, 0.18, 0.55), 7.0, true)
			draw_arc(arc_center, radius - 22.0, start_ang, s_end, 24, Color(0.34, 0.86, 1.0, 0.92), 7.0, true)

		var font := ThemeDB.fallback_font
		var pct_str := "%d%%" % int(round(clampf(power_ratio, 0.0, 1.0) * 100.0))
		draw_string(font, Vector2(68, 158), title_text, HORIZONTAL_ALIGNMENT_CENTER, 112, 18, Color(0.92, 0.96, 1.0))
		draw_string(font, Vector2(68, 191), pct_str, HORIZONTAL_ALIGNMENT_CENTER, 112, 29, Color(1.0, 0.95, 0.75))


# ==============================================================================
# 6. ILLUSTRATED 2x3 GALATAMA INGREDIENT VECTOR ARTWORK (PELET, TEPUNG, ESSEN, KROTO, JAGUNG, VANILI)
# ==============================================================================
class IngredientArtIcon extends Control:
	var ing_id: String = "ing_pelet_halus"

	func _init(p_id: String = "ing_pelet_halus") -> void:
		ing_id = p_id
		custom_minimum_size = Vector2(66, 66)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		const IDS := ["ing_pelet_halus", "ing_tepung_pengikat", "ing_essen_lele", "ing_kroto_kristal", "ing_jagung_manis", "ing_vanili_wangi"]
		var index := IDS.find(ing_id)
		if index >= 0:
			var src := Rect2(index % 3 * 512, floori(index / 3.0) * 512, 512, 512)
			draw_texture_rect_region(preload("res://assets/racikan.png"), Rect2(Vector2.ZERO, size), src)
			return
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.44
		draw_circle(c, r, Color(0.11, 0.16, 0.22, 0.92))
		match ing_id:
			"ing_cacing_kalung":
				# Leaf bed + sculpted red worms / chicken liver chunks
				draw_circle(c + Vector2(0, r * 0.12), r * 0.72, Color(0.16, 0.36, 0.18, 0.90))
				for wi in range(3):
					var wy := c.y - r * 0.24 + float(wi) * r * 0.26
					var pts := PackedVector2Array([
						Vector2(c.x - r * 0.48, wy),
						Vector2(c.x - r * 0.14, wy - r * 0.12),
						Vector2(c.x + r * 0.18, wy + r * 0.11),
						Vector2(c.x + r * 0.46, wy - r * 0.04),
					])
					draw_polyline(pts, Color(0.88, 0.28, 0.24), 4.2, true)
					draw_polyline(pts, Color(1.0, 0.56, 0.48), 1.6, true)
			"ing_tuna_deho":
				# Iconic Indonesian silver Deho tuna tin can with pink tuna flakes
				var tin := Rect2(c.x - r * 0.56, c.y - r * 0.34, r * 1.12, r * 0.74)
				draw_rect(tin, Color(0.76, 0.82, 0.88), true)
				draw_rect(Rect2(tin.position.x, tin.position.y + r * 0.26, tin.size.x, r * 0.28), Color(0.14, 0.36, 0.66), true)
				draw_circle(Vector2(c.x, c.y - r * 0.30), r * 0.44, Color(0.96, 0.62, 0.56))
				draw_circle(Vector2(c.x - r * 0.12, c.y - r * 0.34), r * 0.16, Color(1.0, 0.78, 0.72))
				draw_rect(tin, Color(0.95, 0.98, 1.0, 0.8), false, 1.6)
			"ing_kacang_mede":
				# Golden roasted cashews (Kacang Mede)
				for ci in range(3):
					var ang := float(ci) * 2.1 - 0.6
					var cp := c + Vector2(cos(ang), sin(ang)) * r * 0.28
					draw_arc(cp, r * 0.28, ang - 1.1, ang + 1.3, 14, Color(0.92, 0.70, 0.34), 7.5, true)
					draw_arc(cp, r * 0.28, ang - 0.9, ang + 1.0, 10, Color(1.0, 0.88, 0.58), 2.5, true)
			"ing_roti_santan":
				# White bread slice dipped in creamy coconut milk (Roti Santan)
				var bread := Rect2(c.x - r * 0.48, c.y - r * 0.46, r * 0.96, r * 0.86)
				draw_rect(bread, Color(0.78, 0.54, 0.28), true)
				draw_rect(bread.grow(-3.5), Color(0.98, 0.95, 0.86), true)
				draw_circle(Vector2(c.x + r * 0.16, c.y + r * 0.22), r * 0.32, Color(0.95, 0.98, 1.0, 0.95))
				draw_arc(Vector2(c.x + r * 0.16, c.y + r * 0.22), r * 0.32, 0.0, TAU, 16, Color(0.45, 0.82, 0.62), 2.0, true)
			_:
				var fallback_idx := 2 if ("essen" in ing_id or "pandan" in ing_id or "tenggiri" in ing_id) else 0
				var src2 := Rect2(fallback_idx % 3 * 512, floori(fallback_idx / 3.0) * 512, 512, 512)
				draw_texture_rect_region(preload("res://assets/racikan.png"), Rect2(Vector2.ZERO, size), src2)


# ==============================================================================
# 7. PROJECTED 2D FLOATING DISTANCE CAPSULE BADGE ("14.8 m" / "± 16.5 m")
# ==============================================================================
class FloatingDistanceCapsule extends Control:
	var label_text: String = "14.8 m"
	var stem_offset: Vector2 = Vector2(-18.0, 34.0) # Vector from capsule center to projected water point

	func _init() -> void:
		custom_minimum_size = Vector2(96, 32)
		size = Vector2(96, 32)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var target_pt := c + stem_offset
		# Pointer stem + glowing cyan water anchor dot matching reference screenshot!
		draw_line(c + Vector2(0, size.y * 0.36), target_pt, Color(0.72, 0.94, 1.0, 0.72), 1.6, true)
		draw_circle(target_pt, 3.2, Color(0.38, 0.95, 1.0, 0.90))

		var pill_h := 28.0
		var pill_w := maxf(84.0, float(label_text.length()) * 8.6 + 24.0)
		var rx := pill_h * 0.5
		var left_c := Vector2(c.x - pill_w * 0.5 + rx, c.y)
		var right_c := Vector2(c.x + pill_w * 0.5 - rx, c.y)
		var bg := Color(0.06, 0.11, 0.18, 0.88)
		var brd := Color(0.56, 0.86, 1.0, 0.58)

		draw_circle(left_c, rx, bg)
		draw_circle(right_c, rx, bg)
		draw_rect(Rect2(left_c.x, c.y - rx, right_c.x - left_c.x, pill_h), bg, true)
		draw_arc(left_c, rx, PI * 0.5, PI * 1.5, 14, brd, 1.5, true)
		draw_arc(right_c, rx, -PI * 0.5, PI * 0.5, 14, brd, 1.5, true)
		draw_line(Vector2(left_c.x, c.y - rx), Vector2(right_c.x, c.y - rx), brd, 1.5, true)
		draw_line(Vector2(left_c.x, c.y + rx), Vector2(right_c.x, c.y + rx), brd, 1.5, true)

		var font := ThemeDB.fallback_font
		draw_string(font, Vector2(c.x - pill_w * 0.5, c.y + 5.0), label_text, HORIZONTAL_ALIGNMENT_CENTER, pill_w, 14, Color(0.95, 0.99, 1.0))


# ==============================================================================
# 8. PHOTOREALISTIC TACKLE & COSMETIC CARD ARTWORK FOR SHOP DRAWER
# ==============================================================================
class GearArtIcon extends Panel:
	const TEX_ROD_BAMBOO := preload("res://assets/icons/shop_rod_bamboo.png")
	const TEX_ROD_CARBON := preload("res://assets/icons/shop_rod_carbon.png")
	const TEX_REEL := preload("res://assets/icons/shop_reel.png")
	const TEX_LINE := preload("res://assets/icons/shop_line.png")
	const TEX_HOOK_BOBBER := preload("res://assets/icons/shop_hook_bobber.png")
	const TEX_HAT_PECI := preload("res://assets/icons/shop_hat_peci.png")
	const TEX_HAT_BUCKET := preload("res://assets/icons/shop_hat_bucket.png")
	const TEX_SKIN_JERSEY := preload("res://assets/icons/shop_skin_jersey.png")
	const TEX_VIP_TICKET := preload("res://assets/icons/shop_vip_ticket.png")
	const TEX_TACKLE_SHEET := preload("res://assets/tackle.png")

	var gear_kind: String = "rod"
	var accent_col: Color = Color(0.96, 0.76, 0.22)

	func _init(p_kind: String = "rod", p_accent: Color = Color(0.96, 0.76, 0.22), sz: Vector2 = Vector2(58, 58)) -> void:
		gear_kind = p_kind.to_lower()
		accent_col = p_accent
		custom_minimum_size = sz
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW

		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.055, 0.098, 0.141, 0.96)
		sb.set_corner_radius_all(12)
		sb.set_border_width_all(1)
		sb.border_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.55)
		add_theme_stylebox_override("panel", sb)

		var tex: Texture2D = _resolve_texture(gear_kind)
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tr.offset_left = 2
		tr.offset_top = 2
		tr.offset_right = -2
		tr.offset_bottom = -2
		add_child(tr)

	static func _resolve_texture(k: String) -> Texture2D:
		if "bambu" in k or "bamboo" in k or "fiber" in k:
			return TEX_ROD_BAMBOO
		if "rod" in k or "joran" in k:
			return TEX_ROD_CARBON
		if "reel" in k:
			return TEX_REEL
		if "line" in k or "senar" in k or "leader" in k or "neklin" in k:
			return TEX_LINE
		if "hook" in k or "kail" in k or "starlight" in k or "bobber" in k or "float" in k:
			return TEX_HOOK_BOBBER
		if "peci" in k or "kopiah" in k:
			return TEX_HAT_PECI
		if "bucket" in k or "hat" in k or "caping" in k or "topi" in k or "cosmetic" in k:
			return TEX_HAT_BUCKET
		if "skin" in k or "jersey" in k or "batik" in k or "angler_" in k:
			return TEX_SKIN_JERSEY
		if "vip" in k or "ticket" in k or "tiket" in k or "pass" in k:
			return TEX_VIP_TICKET
		if "bait" in k or "umpan" in k:
			var at := AtlasTexture.new()
			at.atlas = TEX_TACKLE_SHEET
			at.region = Rect2(0, 0, 620, 580)
			return at
		return TEX_ROD_CARBON


# ==============================================================================
# 9. SPINNING REEL SPOOL ROTATION & LIVE FISH PULL DIRECTION WIDGET
# ==============================================================================
class SpoolAndFishDirWidget extends Control:
	var spool_angle: float = 0.0
	var line_out_speed: float = 0.0
	var reel_in_rate: float = 0.0
	var fish_pull_dir: float = 0.0 # -1..+1 lateral pull
	var fight_phase: String = "pump_and_reel"

	func _init() -> void:
		custom_minimum_size = Vector2(168, 38)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		if line_out_speed > 0.12:
			spool_angle -= delta * (5.5 + line_out_speed * 6.5)
			queue_redraw()
		elif reel_in_rate > 0.15:
			spool_angle += delta * (3.5 + reel_in_rate * 4.5)
			queue_redraw()

	func _draw() -> void:
		var sc := Vector2(20.0, size.y * 0.5)
		var sr := 15.0
		var peeling := line_out_speed > 0.12
		var rim_col := Color(1.0, 0.42, 0.18) if peeling else (Color(0.34, 0.96, 0.66) if reel_in_rate > 0.15 else Color(0.76, 0.84, 0.92))

		draw_circle(sc, sr, Color(0.08, 0.12, 0.16, 0.95))
		draw_arc(sc, sr, 0.0, TAU, 24, rim_col, 2.2, true)
		draw_arc(sc, sr * 0.66, 0.0, TAU, 20, Color(0.45, 0.84, 1.0, 0.70), 3.0, true)
		for i in range(4):
			var a := spool_angle + float(i) * PI * 0.5
			var p0 := sc + Vector2(cos(a), sin(a)) * 4.0
			var p1 := sc + Vector2(cos(a), sin(a)) * (sr - 2.2)
			draw_line(p0, p1, rim_col, 2.0, true)
		draw_circle(sc, 3.6, Color(0.96, 0.82, 0.28))

		var font := ThemeDB.fallback_font
		var loc := get_tree().root.get_node_or_null("LocalizationManager") if get_tree() != null and get_tree().root != null else null
		var dir_str: String = loc.t("duel_pump") if loc != null else "▲ POMPA TARIK"
		var dir_col := Color(0.56, 0.96, 0.74)
		if fight_phase == "mud_dive":
			dir_str = loc.t("tut_lift_t") if loc != null else "▼ NGEBOR LUMPUR"
			dir_col = Color(1.0, 0.82, 0.24)
		elif peeling:
			dir_str = (loc.t("duel_run_l") if fish_pull_dir < 0.0 else loc.t("duel_run_r")) if loc != null else ("◀ LARI KIRI" if fish_pull_dir < 0.0 else "▶ LARI KANAN")
			dir_col = Color(1.0, 0.46, 0.24)
		elif absf(fish_pull_dir) > 0.36:
			dir_str = (loc.t("duel_pull_l") if fish_pull_dir < 0.0 else loc.t("duel_pull_r")) if loc != null else ("◀ TARIK KIRI" if fish_pull_dir < 0.0 else "▶ TARIK KANAN")
			dir_col = Color(0.86, 0.94, 1.0)
		var sub_str: String = ""
		if peeling:
			sub_str = loc.t("duel_out_fmt", [line_out_speed]) if loc != null else ("Ulur %.1f m/s" % line_out_speed)
		elif reel_in_rate > 0.15:
			sub_str = loc.t("duel_reel_active") if loc != null else "Gulung Aktif"
		else:
			sub_str = loc.t("duel_ready") if loc != null else "Siaga"
		draw_string(font, Vector2(42, 15), dir_str, HORIZONTAL_ALIGNMENT_LEFT, 126, 11, dir_col)
		draw_string(font, Vector2(42, 30), sub_str, HORIZONTAL_ALIGNMENT_LEFT, 126, 10, Color(0.76, 0.86, 0.94))


# ==============================================================================
# 10. PHOTOREALISTIC SPECIES PORTRAIT ARTWORK FOR FISHDEX, REKOR & PANDUAN
# ==============================================================================
class FishSilhouetteIcon extends Panel:
	const TEX_LELE := preload("res://assets/icons/fish_lele.png")
	const TEX_IKAN_MAS := preload("res://assets/icons/fish_ikan_mas.png")
	const TEX_BAWAL := preload("res://assets/icons/fish_bawal.png")
	const TEX_PATIN := preload("res://assets/icons/fish_patin.png")
	const TEX_GURAME := preload("res://assets/icons/fish_gurame.png")
	const TEX_NILA := preload("res://assets/icons/fish_nila.png")
	const TEX_ARAPAIMA := preload("res://assets/icons/fish_arapaima.png")

	var species_key: String = "lele"
	var unlocked: bool = true
	var has_ribbon: bool = false

	func _init(p_species: String = "lele", p_unlocked: bool = true, p_ribbon: bool = false, sz: Vector2 = Vector2(92, 58)) -> void:
		species_key = p_species.to_lower()
		unlocked = p_unlocked
		has_ribbon = p_ribbon
		custom_minimum_size = sz
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW

		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.051, 0.102, 0.149, 1.0)
		sb.set_corner_radius_all(10)
		sb.set_border_width_all(1)
		sb.border_color = Color(0.98, 0.80, 0.28, 0.62) if unlocked else Color(0.45, 0.58, 0.70, 0.25)
		add_theme_stylebox_override("panel", sb)

		var tr := TextureRect.new()
		tr.texture = _resolve_fish_texture(species_key)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if not unlocked:
			tr.modulate = Color(0.14, 0.20, 0.26, 0.90)
		add_child(tr)

		if unlocked and has_ribbon:
			var rib := Label.new()
			rib.text = "🎀"
			rib.add_theme_font_size_override("font_size", 12)
			rib.set_anchors_preset(Control.PRESET_TOP_RIGHT)
			rib.offset_left = -22
			rib.offset_top = 2
			rib.offset_right = -2
			rib.offset_bottom = 20
			rib.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(rib)
		elif not unlocked:
			var ql := Label.new()
			ql.text = "?"
			ql.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			ql.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			ql.add_theme_font_size_override("font_size", 20)
			ql.modulate = Color(0.75, 0.86, 0.96, 0.85)
			ql.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			ql.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(ql)

	static func _resolve_fish_texture(k: String) -> Texture2D:
		if "arapaima" in k:
			return TEX_ARAPAIMA
		if "gurame" in k or "gourami" in k:
			return TEX_GURAME
		if "nila" in k or "tilapia" in k:
			return TEX_NILA
		if "lele" in k or "catfish" in k:
			return TEX_LELE
		if "patin" in k or "jambal" in k or "pangasius" in k:
			return TEX_PATIN
		if "bawal" in k or "pacu" in k:
			return TEX_BAWAL
		if "ikan_mas" in k or "ikan mas" in k or "carp" in k or "babon" in k:
			return TEX_IKAN_MAS
		return TEX_LELE
