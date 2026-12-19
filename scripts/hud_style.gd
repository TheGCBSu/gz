extends RefCounted
## Shared look for the heads-up display: dark translucent pills, round touch buttons.


static func pill(radius := 18, alpha := 0.55) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.09, alpha)
	sb.set_corner_radius_all(radius)
	sb.border_color = Color(1, 1, 1, 0.12)
	sb.set_border_width_all(1)
	sb.content_margin_left = 12
	sb.content_margin_right = 14
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb


static func style_label(l: Label) -> void:
	l.add_theme_stylebox_override("normal", pill())
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0))
	l.add_theme_constant_override("outline_size", 0)


## A chip with an icon and a number (money, scrap).
static func chip(icon: Texture2D, tint := Color.WHITE) -> Array:
	var box := PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_stylebox_override("panel", pill())
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	var pic := TextureRect.new()
	pic.texture = icon
	pic.custom_minimum_size = Vector2(24, 24)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(pic)
	var lab := Label.new()
	lab.add_theme_font_size_override("font_size", 22)
	lab.add_theme_color_override("font_color", tint)
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(lab)
	return [box, lab]


static func round_button(b: Button, radius := 22, left_pad := 8) -> void:
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(radius)
		sb.bg_color = Color(0.05, 0.07, 0.09, 0.62 if st != "pressed" else 0.85)
		sb.border_color = Color(1, 1, 1, 0.18)
		sb.set_border_width_all(1)
		sb.content_margin_left = left_pad
		sb.content_margin_right = 8
		b.add_theme_stylebox_override(st, sb)
