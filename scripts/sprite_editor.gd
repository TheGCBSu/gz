extends Control
const TouchScroll = preload("res://scripts/touch_scroll.gd")
const TapScript = preload("res://scripts/tap.gd")
## "Player Sprite": pick the marine (male / female / your own), the uniform colour and the
## portrait, upload pictures, or draw your own 32x32 pixel sprite with touch or mouse.
## Drawn pictures are saved into your mod (sprites/player_custom.png and
## player_custom_portrait.png) like uploaded ones.

signal closed

const Session = preload("res://scripts/session.gd")
const Config = preload("res://scripts/config.gd")

const N := 32
const PALETTE := ["#000000", "#ffffff", "#7f7f7f", "#4a4a4a", "#c0392b", "#e67e22", "#f1c40f", "#27ae60",
		"#1e6b3a", "#2980b9", "#1a3a6b", "#8e44ad", "#d98880", "#a0673a", "#5d3a1a", "#ffd9b3"]

var _home: Control
var _draw_view: Control
var _body_prev: TextureRect
var _face_prev: TextureRect
var _base_buttons := {}
var _color_buttons := {}
var _face_buttons := {}
var _status: Label
var _path_edit: LineEdit
var _upload_face := false

# drawing
var _canvas: Control
var _img: Image
var _draw_face := false
var _tool := "pencil"
var _color := Color.BLACK
var _undo: Array = []
var _draw_title: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.1, 0.08, 0.06)
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_home()
	_build_draw_view()
	_draw_view.hide()
	_refresh()


# ----------------------------------------------------------------------- home

func _build_home() -> void:
	_home = Control.new()
	add_child(_home)
	_home.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 10
	_home.add_child(scroll)
	TouchScroll.attach(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var centre := CenterContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centre.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(centre)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	col.custom_minimum_size = Vector2(460, 0)
	centre.add_child(col)

	col.add_child(_label("Player Sprite", 34))
	var prev := HBoxContainer.new()
	prev.alignment = BoxContainer.ALIGNMENT_CENTER
	prev.add_theme_constant_override("separation", 24)
	col.add_child(prev)
	_body_prev = _preview(96)
	_face_prev = _preview(96)
	prev.add_child(_body_prev)
	prev.add_child(_face_prev)

	col.add_child(_label("Base sprite", 18))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)
	for e in [["male", "Male"], ["female", "Female"], ["custom", "My own"]]:
		var b := _toggle(e[1], Vector2(130, 100))
		b.add_theme_constant_override("icon_max_width", 56)
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.expand_icon = true
		b.pressed.connect(_pick_base.bind(e[0]))
		row.add_child(b)
		_base_buttons[e[0]] = b

	col.add_child(_label("Uniform colour", 18))
	var flow := HFlowContainer.new()
	flow.alignment = FlowContainer.ALIGNMENT_CENTER
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	col.add_child(flow)
	var cols := Session.marine_colors()
	for name in cols:
		var cb := Button.new()
		cb.toggle_mode = true
		cb.custom_minimum_size = Vector2(52, 52)
		cb.focus_mode = Control.FOCUS_NONE
		cb.tooltip_text = name
		for st in ["normal", "hover", "pressed", "disabled"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color.html(str(cols[name]))
			sb.set_corner_radius_all(26)
			sb.border_color = Color(1, 1, 1, 0.95) if st == "pressed" else Color(0, 0, 0, 0.5)
			sb.set_border_width_all(5 if st == "pressed" else 2)
			if st == "disabled":
				sb.bg_color = sb.bg_color.darkened(0.5)
			cb.add_theme_stylebox_override(st, sb)
		cb.pressed.connect(_pick_color.bind(name))
		flow.add_child(cb)
		_color_buttons[name] = cb

	col.add_child(_label("Portrait (beside your health bar)", 18))
	var prow := HBoxContainer.new()
	prow.alignment = BoxContainer.ALIGNMENT_CENTER
	prow.add_theme_constant_override("separation", 10)
	col.add_child(prow)
	for e in [["marine", "Marine"], ["custom", "My own"]]:
		var b := _toggle(e[1], Vector2(160, 56))
		b.pressed.connect(_pick_face.bind(e[0]))
		prow.add_child(b)
		_face_buttons[e[0]] = b

	col.add_child(_label("Make your own", 18))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	col.add_child(g)
	_btn(g, "Draw body", func(): _open_draw(false))
	_btn(g, "Draw portrait", func(): _open_draw(true))
	_btn(g, "Upload body...", func(): _upload_face = false; _choose_image())
	_btn(g, "Upload portrait...", func(): _upload_face = true; _choose_image())
	_path_edit = LineEdit.new()
	_path_edit.placeholder_text = "or type an image path, then press Enter"
	_path_edit.text_submitted.connect(_on_image_chosen)
	col.add_child(_path_edit)
	var tip := _label("Body: top-down, facing right. Portrait: facing left.", 14)
	tip.modulate = Color(1, 1, 1, 0.6)
	col.add_child(tip)
	_status = _label("", 16)
	col.add_child(_status)
	var done := Button.new()
	done.text = "Done"
	done.custom_minimum_size = Vector2(0, 60)
	done.focus_mode = Control.FOCUS_NONE
	done.pressed.connect(func(): closed.emit())
	col.add_child(done)


func _label(t: String, size: int) -> Label:
	var l := Label.new()
	l.text = t
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	return l


func _preview(px: int) -> TextureRect:
	var t := TextureRect.new()
	t.custom_minimum_size = Vector2(px, px)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return t


func _toggle(text: String, size: Vector2) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = size
	return b


func _btn(parent: Control, text: String, f: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 56)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(f)
	parent.add_child(b)
	return b


func _refresh() -> void:
	var cur := Session.player_sprite()
	var parts := cur.split(":")
	var custom := parts.size() != 3
	var ms: Array = Session.marine_settings()
	for g in ["male", "female"]:
		_base_buttons[g].icon = Session.texture_for("marine:%s:%s" % [g, ms[1]])
		_base_buttons[g].set_pressed_no_signal(not custom and g == ms[0])
	var own := Config.load_sprite("player_custom.png", true)
	_base_buttons["custom"].icon = own
	_base_buttons["custom"].disabled = own == null
	_base_buttons["custom"].set_pressed_no_signal(custom)
	for k in _color_buttons:
		_color_buttons[k].set_pressed_no_signal(k == ms[1])
	var face_custom := Session.portrait_is_custom()
	_face_buttons["marine"].set_pressed_no_signal(not face_custom)
	_face_buttons["custom"].set_pressed_no_signal(face_custom)
	_face_buttons["custom"].disabled = Config.load_sprite("player_custom_portrait.png", true) == null
	_body_prev.texture = Session.texture_for(cur)
	_face_prev.texture = Session.face_texture()


func _pick_base(which: String) -> void:
	if which == "custom":
		Session.set_player_sprite("player_custom.png")
	else:
		Session.set_marine(which, str(Session.marine_settings()[1]))
	_refresh()


func _pick_color(name: String) -> void:
	var custom := Session.player_sprite().split(":").size() != 3
	if custom:
		Session.set_player_sprite("player_custom.png")
		var cf := ConfigFile.new()
		cf.load(Session.SETTINGS)
		cf.set_value("player", "color", name)
		cf.save(Session.SETTINGS)
	else:
		Session.set_marine(Session.marine_gender(), name)
	_refresh()


func _pick_face(which: String) -> void:
	Session.set_portrait_custom(which == "custom")
	_refresh()


func _choose_image() -> void:
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		DisplayServer.file_dialog_show("Choose an image", "", "", false,
				DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp;Images"]),
				func(ok: bool, paths: PackedStringArray, _f: int): if ok and paths.size() > 0: _on_image_chosen(paths[0]))
	else:
		_status.text = "No file picker here: type the path below."


func _on_image_chosen(path: String) -> void:
	var name := "player_custom_portrait" if _upload_face else "player_custom"
	var f := Config.import_sprite(path.strip_edges(), name)
	if f == "":
		_status.text = "Could not read that image."
		return
	if _upload_face:
		Session.set_portrait_custom(true)
		_status.text = "Portrait set."
	else:
		Session.set_player_sprite(f)
		_status.text = "Body picture set."
	_refresh()


# --------------------------------------------------------------------- drawing

func _build_draw_view() -> void:
	_draw_view = Control.new()
	add_child(_draw_view)
	_draw_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scroll := ScrollContainer.new()
	scroll.scroll_deadzone = 10
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_draw_view.add_child(scroll)
	TouchScroll.attach(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var centre := CenterContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centre.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(centre)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	centre.add_child(row)

	_canvas = PixelCanvas.new()
	_canvas.set_meta("no_scroll", true)
	_canvas.editor = self
	_canvas.custom_minimum_size = Vector2(N * 16, N * 16)
	row.add_child(_canvas)

	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 8)
	side.custom_minimum_size = Vector2(300, 0)
	row.add_child(side)
	_draw_title = _label("Draw", 26)
	side.add_child(_draw_title)
	var pal := GridContainer.new()
	pal.columns = 8
	pal.add_theme_constant_override("h_separation", 4)
	pal.add_theme_constant_override("v_separation", 4)
	side.add_child(pal)
	for hex in PALETTE:
		var b := Button.new()
		b.custom_minimum_size = Vector2(32, 32)
		b.focus_mode = Control.FOCUS_NONE
		for st in ["normal", "hover", "pressed"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color.html(hex)
			sb.set_border_width_all(2)
			sb.border_color = Color(1, 1, 1, 0.3)
			b.add_theme_stylebox_override(st, sb)
		b.pressed.connect(func(): _color = Color.html(hex); _tool = "pencil" if _tool == "eraser" else _tool)
		pal.add_child(b)
	var picker := ColorPickerButton.new()
	picker.custom_minimum_size = Vector2(0, 44)
	picker.color = _color
	picker.edit_alpha = false
	picker.color_changed.connect(func(c): _color = c)
	side.add_child(picker)
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 6)
	side.add_child(tools)
	for t in [["pencil", "Pencil"], ["eraser", "Eraser"], ["fill", "Fill"]]:
		var b := Button.new()
		b.text = t[1]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 48)
		b.pressed.connect(func(): _tool = t[0])
		tools.add_child(b)
	var acts := HBoxContainer.new()
	acts.add_theme_constant_override("separation", 6)
	side.add_child(acts)
	_btn(acts, "Undo", _undo_step)
	_btn(acts, "Clear", func(): _push_undo(); _img.fill(Color(0, 0, 0, 0)); _canvas.queue_redraw())
	_btn(side, "Start from the marine", _from_marine)
	_btn(side, "Save", _save_drawing)
	_btn(side, "Back", func(): _draw_view.hide(); _home.show())


func _open_draw(face: bool) -> void:
	_draw_face = face
	_draw_title.text = "Draw your portrait (faces left)" if face else "Draw your body (top-down, faces right)"
	var file := "player_custom_portrait.png" if face else "player_custom.png"
	var existing := Config.load_sprite(file, true)
	_img = Image.create(N, N, false, Image.FORMAT_RGBA8)
	_img.fill(Color(0, 0, 0, 0))
	if existing != null:
		var im := existing.get_image()
		im.convert(Image.FORMAT_RGBA8)
		im.resize(N, N, Image.INTERPOLATE_NEAREST)
		_img = im
	_undo.clear()
	_home.hide()
	_draw_view.show()
	_canvas.queue_redraw()


func _from_marine() -> void:
	_push_undo()
	var ms: Array = Session.marine_settings()
	var t := Session.texture_for("marine:%s:%s" % [ms[0], ms[1]], _draw_face)
	if t == null:
		return
	var im := t.get_image()
	im.convert(Image.FORMAT_RGBA8)
	im.resize(N, N, Image.INTERPOLATE_BILINEAR)
	_img = im
	_canvas.queue_redraw()


func _push_undo() -> void:
	_undo.append(_img.duplicate())
	if _undo.size() > 30:
		_undo.pop_front()


func _undo_step() -> void:
	if not _undo.is_empty():
		_img = _undo.pop_back()
		_canvas.queue_redraw()


func _save_drawing() -> void:
	var out := _img.duplicate()
	out.resize(N * 4, N * 4, Image.INTERPOLATE_NEAREST)       # crisp 128x128; the game scales it
	if _draw_face:
		Config.save_sprite_image(out, "player_custom_portrait.png")
		Session.set_portrait_custom(true)
		_status.text = "Portrait saved."
	else:
		Config.save_sprite_image(out, "player_custom.png")
		Session.set_player_sprite("player_custom.png")
		_status.text = "Body saved."
	_draw_view.hide()
	_home.show()
	_refresh()


## Called by the canvas for a touch or mouse at pixel (x, y).
func paint(x: int, y: int, first: bool) -> void:
	if x < 0 or y < 0 or x >= N or y >= N:
		return
	if first:
		_push_undo()
	match _tool:
		"pencil":
			_img.set_pixel(x, y, _color)
		"eraser":
			_img.set_pixel(x, y, Color(0, 0, 0, 0))
		"fill":
			if first:
				_flood(x, y)
	_canvas.queue_redraw()


func _flood(x: int, y: int) -> void:
	var target := _img.get_pixel(x, y)
	if _similar(target, _color):
		return
	var stack := [Vector2i(x, y)]
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		if p.x < 0 or p.y < 0 or p.x >= N or p.y >= N:
			continue
		if not _similar(_img.get_pixel(p.x, p.y), target):
			continue
		_img.set_pixel(p.x, p.y, _color)
		stack.append_array([p + Vector2i(1, 0), p + Vector2i(-1, 0), p + Vector2i(0, 1), p + Vector2i(0, -1)])


## Nearly the same colour (and all the see-through pixels count as one), so a fill
## covers a smoothed edge instead of leaving single dots.
func _similar(a: Color, b: Color) -> bool:
	if a.a < 0.12 and b.a < 0.12:
		return true
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) + absf(a.a - b.a) < 0.16


class PixelCanvas extends Control:
	var editor: Control
	var _down := false

	func _draw() -> void:
		var cell := size.x / float(N)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.2, 0.2, 0.22))
		for y in N:
			for x in N:
				var r := Rect2(Vector2(x, y) * cell, Vector2(cell, cell))
				if (x + y) % 2 == 0:
					draw_rect(r, Color(0.26, 0.26, 0.29))
				if editor._img != null:
					var c: Color = editor._img.get_pixel(x, y)
					if c.a > 0.01:
						draw_rect(r, c)
		for i in N + 1:
			draw_line(Vector2(i * cell, 0), Vector2(i * cell, size.y), Color(1, 1, 1, 0.06))
			draw_line(Vector2(0, i * cell), Vector2(size.x, i * cell), Color(1, 1, 1, 0.06))

	func _gui_input(e: InputEvent) -> void:
		var cell := size.x / float(N)
		if TapScript.pressed(e) or TapScript.released(e):
			_down = TapScript.pressed(e)
			if _down:
				editor.paint(int(e.position.x / cell), int(e.position.y / cell), true)
		elif TapScript.moved(e) and _down:
			editor.paint(int(e.position.x / cell), int(e.position.y / cell), false)
