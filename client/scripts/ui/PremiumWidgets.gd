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
# 1. ANGLER AVATAR PORTRAIT BADGE
# ==============================================================================
class AvatarBadge extends Panel:
	func _init() -> void:
		custom_minimum_size = Vector2(48, 48)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_children = CanvasItem.CLIP_CHILDREN_ONLY
		var frame := StyleBoxFlat.new()
		frame.set_corner_radius_all(14)
		add_theme_stylebox_override("panel", frame)
		var photo := TextureRect.new()
		var tile := AtlasTexture.new()
		tile.atlas = preload("res://assets/venues.png")
		tile.region = Rect2(1028, 516, 504, 504)
		photo.texture = tile
		photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(photo)
		photo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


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


# ==============================================================================
# 3. TRANSLUCENT CIRCULAR VIRTUAL JOYSTICK (WALKING & SEATED LATERAL AIM)
# ==============================================================================
class GalatamaJoystick extends Control:
	signal vector_changed(vec: Vector2)

	var output_vector: Vector2 = Vector2.ZERO
	var _dragging: bool = false

	func _init() -> void:
		custom_minimum_size = Vector2(126, 126)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_dragging = true
				_update_knob(event.position)
			else:
				_dragging = false
				output_vector = Vector2.ZERO
				vector_changed.emit(output_vector)
				queue_redraw()
		elif event is InputEventMouseMotion and _dragging:
			_update_knob(event.position)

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

	func _process(delta: float) -> void:
		if is_primary_gold or highlight_active:
			_pulse_t += delta * 3.4
			queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_is_down = true
				hold_started.emit()
				queue_redraw()
			else:
				if _is_down:
					_is_down = false
					hold_released.emit()
					pressed.emit()
					queue_redraw()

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
			var fsize := 17 if is_primary_gold else 13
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
		draw_string(font, Vector2(68, 165), title_text, HORIZONTAL_ALIGNMENT_CENTER, 92, 15, Color(0.92, 0.96, 1.0))
		draw_string(font, Vector2(68, 188), pct_str, HORIZONTAL_ALIGNMENT_CENTER, 92, 22, Color(1.0, 0.95, 0.75))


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
		if index < 0:
			return
		var src := Rect2(index % 3 * 512, floori(index / 3.0) * 512, 512, 512)
		draw_texture_rect_region(preload("res://assets/racikan.png"), Rect2(Vector2.ZERO, size), src)
