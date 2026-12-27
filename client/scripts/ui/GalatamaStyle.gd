extends RefCounted

const Widgets = preload("res://scripts/ui/PremiumWidgets.gd")
const GOLD = Color("#ffca58")

static func skin() -> Theme:
	var t := Theme.new()
	t.default_font_size = 15
	for kind in ["Button", "OptionButton", "LineEdit"]:
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			var active: bool = state in ["hover", "pressed", "focus"]
			var box := Widgets.make_glass_pill(Color("#195055") if active else Color("#103238"), 10, GOLD if active else Color("#386064"))
			box.shadow_size = 0
			box.content_margin_top = 10
			box.content_margin_bottom = 10
			t.set_stylebox(state, kind, box)
		t.set_color("font_color", kind, Color("#fff7e5"))
	return t

static func primary(button: Button) -> void:
	for state in ["normal", "hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(state, Widgets.make_glass_pill(GOLD if state == "normal" else Color("#ffdf88"), 12, Color("#ffe097")))
		button.add_theme_color_override("font_color" if state == "normal" else "font_" + state + "_color", Color("#142522"))
	button.custom_minimum_size.y = 50
	button.add_theme_font_size_override("font_size", 18)

static func heading(parent: Control, caption: String, px: int, tone := GOLD) -> Label:
	var label := Label.new()
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", tone)
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.75
	label.add_theme_font_override("font", font)
	parent.add_child(label)
	return label

static func venue(index: int) -> AtlasTexture:
	var tile := AtlasTexture.new()
	tile.atlas = preload("res://assets/venues.png")
	tile.region = Rect2(index % 3 * 512 + 4, floori(index / 3.0) * 512 + 4, 504, 504)
	tile.filter_clip = true
	return tile

static func backdrop(parent: Control, tex: Texture2D) -> TextureRect:
	var photo := TextureRect.new()
	photo.texture = tex
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(photo)
	photo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return photo

static func shade(parent: Control, vertical: bool) -> void:
	var fade := GradientTexture2D.new()
	fade.gradient = Gradient.new()
	fade.gradient.offsets = PackedFloat32Array([0.0, 0.42, 0.69, 1.0])
	fade.gradient.colors = PackedColorArray([Color("#03141c00"), Color("#03141c22"), Color("#03141cee"), Color("#03141c")])
	fade.fill_to = Vector2.DOWN if vertical else Vector2.RIGHT
	backdrop(parent, fade)
