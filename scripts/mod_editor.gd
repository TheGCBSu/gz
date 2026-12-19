extends ColorRect
const TouchScroll = preload("res://scripts/touch_scroll.gd")
## Mod editor (Mod mode only). Edits any data file; changes are saved as a mod
## in user://mods/editor/, which the game merges over the original JSON field by
## field. Three tabs: Form (numbers, switches, text), Raw JSON (the mod file
## itself, so new guns and blocks can be added), Sprites (replace a gun picture).

const Config = preload("res://scripts/config.gd")

const FILES := ["weapons.json", "blocks.json", "config.json", "scaling.json", "progression.json", "poses.json"]

var game: Node
var _file := "weapons.json"
var _tab := "form"
var _edit: Dictionary = {}
var _orig: Dictionary = {}       # the original game file, to show what is modded
var _body: VBoxContainer
var _scroll: ScrollContainer
var _status: Label
var _raw: TextEdit
var _picker: FileDialog
var _sprite_weapon := ""
var _tab_buttons := {}
var _preview: TextureRect
var _path_edit: LineEdit


func build(g: Node) -> void:
	game = g
	color = Color(0, 0, 0, 0.7)
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := PanelContainer.new()
	margin.add_child(card)
	var inner := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		inner.add_theme_constant_override("margin_" + side, 12)
	card.add_child(inner)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	inner.add_child(col)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	col.add_child(head)
	var title := Label.new()
	title.text = "Mod editor"
	title.add_theme_font_size_override("font_size", 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var files := OptionButton.new()
	for f in FILES:
		files.add_item(f)
	files.custom_minimum_size = Vector2(0, 52)
	files.item_selected.connect(func(i: int): _file = FILES[i]; _load_file())
	head.add_child(files)
	var close := Button.new()
	close.text = "  Close  "
	close.custom_minimum_size = Vector2(0, 52)
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(hide)
	head.add_child(close)

	var tabs := HFlowContainer.new()
	col.add_child(tabs)
	for t in [["form", "Form"], ["raw", "Raw JSON"], ["sprites", "Sprites"]]:
		var b := Button.new()
		b.text = t[1]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(110, 52)
		b.pressed.connect(func(): _tab = t[0]; _render())
		tabs.add_child(b)
		_tab_buttons[t[0]] = b

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.custom_minimum_size = Vector2(0, 360)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.scroll_deadzone = 10
	col.add_child(_scroll)
	TouchScroll.attach(_scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_body)

	var foot := HFlowContainer.new()
	foot.add_theme_constant_override("separation", 10)
	col.add_child(foot)
	_status = Label.new()
	_status.custom_minimum_size = Vector2(200, 0)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	foot.add_child(_status)
	var reset := Button.new()
	reset.text = "Reset this file"
	reset.custom_minimum_size = Vector2(0, 52)
	reset.focus_mode = Control.FOCUS_NONE
	reset.pressed.connect(reset_file)
	foot.add_child(reset)
	var save := Button.new()
	save.text = "Save and restart sandbox"
	save.custom_minimum_size = Vector2(0, 52)
	save.focus_mode = Control.FOCUS_NONE
	save.pressed.connect(save_current)
	foot.add_child(save)

	_picker = FileDialog.new()
	_picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_picker.access = FileDialog.ACCESS_FILESYSTEM
	_picker.use_native_dialog = true
	_picker.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Images"])
	_picker.file_selected.connect(_on_image_chosen)
	add_child(_picker)
	hide()


func open() -> void:
	show()
	_load_file()


func _load_file() -> void:
	_edit = Config.data(_file).duplicate(true)
	_orig = Config.read_base(_file)
	_render()


func _render() -> void:
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	for k in _tab_buttons:
		_tab_buttons[k].set_pressed_no_signal(k == _tab)
	match _tab:
		"form": _render_form(_edit, _body, 0)
		"raw": _render_raw()
		"sprites": _render_sprites()


# ---------------------------------------------------------------- form
# Big touch targets: every value is a card with the name, a reset-to-default button
# and a [-] value [+] row. Changed values get an orange card and show their default.

func _render_form(dict: Dictionary, parent: Control, depth: int, path: Array = []) -> void:
	for k in dict:
		if str(k).begins_with("_"):
			continue
		var v: Variant = dict[k]
		var here := path + [k]
		if v is Dictionary:
			var l := Label.new()
			l.text = str(k)
			l.add_theme_font_size_override("font_size", 24 - depth * 2)
			l.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4) if depth == 0 else Color(0.8, 0.9, 1.0))
			var m := MarginContainer.new()
			m.mouse_filter = Control.MOUSE_FILTER_PASS
			m.add_theme_constant_override("margin_left", depth * 10)
			m.add_theme_constant_override("margin_top", 10)
			m.add_child(l)
			parent.add_child(m)
			_render_form(v, parent, depth + 1, here)
		else:
			parent.add_child(_field(dict, k, v, depth, here))


## The value this field has in the original game files (null if it is a new field).
func _original(path: Array) -> Variant:
	var node: Variant = _orig
	for key in path:
		if node is Dictionary and node.has(key):
			node = node[key]
		else:
			return null
	return node


func _same(a: Variant, b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		return absf(float(a) - float(b)) < 0.0000001
	return a == b


func _field(dict: Dictionary, key: String, v: Variant, depth: int, path: Array) -> Control:
	var orig: Variant = _original(path)
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_PASS
	pad.add_theme_constant_override("margin_left", 8)
	pad.add_theme_constant_override("margin_right", 8)
	pad.add_theme_constant_override("margin_top", 6)
	pad.add_theme_constant_override("margin_bottom", 6)
	card.add_child(pad)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_PASS
	col.add_theme_constant_override("separation", 4)
	pad.add_child(col)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_PASS
	col.add_child(top)
	var l := Label.new()
	l.text = key
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	top.add_child(l)
	var reset := Button.new()
	reset.text = "Reset"
	reset.focus_mode = Control.FOCUS_NONE
	reset.custom_minimum_size = Vector2(88, 44)
	top.add_child(reset)
	var note := Label.new()
	note.add_theme_font_size_override("font_size", 14)
	note.add_theme_color_override("font_color", Color(1.0, 0.8, 0.45))
	note.mouse_filter = Control.MOUSE_FILTER_PASS
	col.add_child(note)

	var set_value: Callable            # writes a value into the widget, without firing its signal
	var refresh := func() -> void:
		var changed: bool = orig != null and not _same(dict[key], orig)
		var is_new: bool = orig == null
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(6)
		sb.bg_color = Color(0.45, 0.28, 0.06, 0.55) if (changed or is_new) else Color(1, 1, 1, 0.05)
		sb.border_color = Color(1.0, 0.7, 0.2)
		sb.set_border_width_all(2 if (changed or is_new) else 0)
		card.add_theme_stylebox_override("panel", sb)
		l.add_theme_color_override("font_color", Color(1.0, 0.8, 0.4) if (changed or is_new) else Color(1, 1, 1))
		reset.disabled = not changed
		reset.visible = changed
		note.visible = changed or is_new
		note.text = "modded (default: %s)" % str(orig) if changed else "added by your mod"

	if v is bool:
		var c := CheckBox.new()
		c.button_pressed = v
		c.text = "on"
		c.focus_mode = Control.FOCUS_NONE
		c.custom_minimum_size = Vector2(0, 48)
		c.toggled.connect(func(on: bool): dict[key] = on; c.text = "on" if on else "off"; refresh.call())
		col.add_child(c)
		c.text = "on" if v else "off"
		set_value = func(x: Variant): c.set_pressed_no_signal(bool(x)); c.text = "on" if x else "off"
	elif v is int or v is float:
		var was_int: bool = v is int
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		col.add_child(row)
		var minus := Button.new()
		minus.text = "-"
		var plus := Button.new()
		plus.text = "+"
		var e := LineEdit.new()
		e.text = _num_text(v)
		e.alignment = HORIZONTAL_ALIGNMENT_CENTER
		e.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL
		e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		e.custom_minimum_size = Vector2(80, 48)
		for b in [minus, plus]:
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(56, 48)
		var apply := func(x: float) -> void:
			dict[key] = int(round(x)) if was_int else snappedf(x, 0.0001)
			e.text = _num_text(dict[key])
			refresh.call()
		minus.pressed.connect(func(): apply.call(float(dict[key]) - _step_for(float(dict[key]), was_int)))
		plus.pressed.connect(func(): apply.call(float(dict[key]) + _step_for(float(dict[key]), was_int)))
		e.text_submitted.connect(func(t: String): apply.call(t.to_float()); e.release_focus())
		e.focus_exited.connect(func(): if e.text.is_valid_float(): apply.call(e.text.to_float()))
		row.add_child(minus)
		row.add_child(e)
		row.add_child(plus)
		set_value = func(x: Variant): e.text = _num_text(x)
	else:
		var e := LineEdit.new()
		e.text = str(v)
		e.custom_minimum_size = Vector2(0, 48)
		e.text_changed.connect(func(t: String): dict[key] = t; refresh.call())
		col.add_child(e)
		set_value = func(x: Variant): e.text = str(x)
	reset.pressed.connect(func():
		dict[key] = orig
		set_value.call(orig)
		refresh.call())
	refresh.call()
	return card


static func _num_text(v: Variant) -> String:
	if v is int:
		return str(v)
	var f := float(v)
	return str(snappedf(f, 0.0001))


## How much one tap on [+] / [-] changes a number: about a tenth of its size.
static func _step_for(v: float, is_int: bool) -> float:
	var a := absf(v)
	if is_int:
		return 1.0 if a < 50.0 else float(maxi(1, int(pow(10.0, floor(log(a) / log(10.0)) - 1.0))))
	if a < 0.5:
		return 0.01
	if a < 2.0:
		return 0.05
	if a < 20.0:
		return 0.1
	return 1.0 if a < 200.0 else 10.0


# ----------------------------------------------------------------- raw

func _render_raw() -> void:
	var hint := Label.new()
	hint.text = "This is the mod file itself (only your changes). Add a new gun or block here by writing a whole entry with a new id."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(hint)
	_raw = TextEdit.new()
	_raw.custom_minimum_size = Vector2(0, 300)
	_raw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_raw.scroll_fit_content_height = false
	var mod := Config.read_mod(Config.EDITOR_MOD, _file)
	_raw.text = JSON.stringify(mod, "\t") if not mod.is_empty() else "{\n}"
	_body.add_child(_raw)


# ------------------------------------------------------------- sprites

func _render_sprites() -> void:
	var weapons := Config.data("weapons.json")
	var ids: Array = []
	for k in weapons:
		if not str(k).begins_with("_"):
			ids.append(k)
	if _sprite_weapon == "" or not ids.has(_sprite_weapon):
		_sprite_weapon = ids[0] if not ids.is_empty() else ""
	var hint := Label.new()
	hint.text = "Pick a gun, then choose an image (PNG, facing right, about 20 to 64 px wide). It is copied into your mod and used from then on."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(hint)
	var pick := OptionButton.new()
	for i in ids.size():
		pick.add_item(ids[i])
		if ids[i] == _sprite_weapon:
			pick.select(i)
	pick.item_selected.connect(func(i: int): _sprite_weapon = ids[i]; _render())
	_body.add_child(pick)
	_preview = TextureRect.new()
	_preview.custom_minimum_size = Vector2(160, 64)
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_preview.texture = Config.load_sprite(str(weapons.get(_sprite_weapon, {}).get("sprite", "")))
	_body.add_child(_preview)
	var up := Button.new()
	up.text = "Choose image..."
	up.focus_mode = Control.FOCUS_NONE
	up.pressed.connect(_choose_image)
	_body.add_child(up)
	var row := HBoxContainer.new()
	_path_edit = LineEdit.new()
	_path_edit.placeholder_text = "or type a file path"
	_path_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_path_edit)
	var go := Button.new()
	go.text = "Use this path"
	go.focus_mode = Control.FOCUS_NONE
	go.pressed.connect(func(): _on_image_chosen(_path_edit.text))
	row.add_child(go)
	_body.add_child(row)


func _choose_image() -> void:
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		DisplayServer.file_dialog_show("Choose an image", "", "", false,
				DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp;Images"]),
				func(ok: bool, paths: PackedStringArray, _f: int): if ok and paths.size() > 0: _on_image_chosen(paths[0]))
	else:
		_picker.use_native_dialog = false
		_picker.popup_centered(Vector2i(700, 460))


## Copies the image into the editor mod and points the gun's `sprite` at it.
func _on_image_chosen(path: String) -> void:
	if _sprite_weapon == "":
		return
	var file := Config.import_sprite(path.strip_edges(), _sprite_weapon + "_custom")
	if file == "":
		_status.text = "Could not read that image."
		return
	var mod := Config.read_mod(Config.EDITOR_MOD, "weapons.json")
	var entry: Dictionary = mod.get(_sprite_weapon, {})
	entry["sprite"] = file
	mod[_sprite_weapon] = entry
	Config.save_mod_file(Config.EDITOR_MOD, "weapons.json", mod)
	_status.text = "Sprite saved for %s." % _sprite_weapon
	_load_file()


# ---------------------------------------------------------------- save

func save_current() -> void:
	var out: Dictionary
	if _tab == "raw" and _raw != null:
		var parsed: Variant = JSON.parse_string(_raw.text)
		if not (parsed is Dictionary):
			_status.text = "That is not valid JSON. Nothing saved."
			return
		out = parsed
	else:
		out = Config.diff(Config.read_base(_file, Config.EDITOR_MOD), _edit)
	Config.save_mod_file(Config.EDITOR_MOD, _file, out)
	_status.text = "Saved to your mod."
	game.restart_sandbox()


func reset_file() -> void:
	Config.save_mod_file(Config.EDITOR_MOD, _file, {})
	_status.text = "%s reset to the original." % _file
	_load_file()
