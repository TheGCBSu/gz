extends Control
const RunSave = preload("res://scripts/run_save.gd")
const TouchScroll = preload("res://scripts/touch_scroll.gd")
## Main menu: Play, Mod mode, Quit.

const Session = preload("res://scripts/session.gd")
const Config = preload("res://scripts/config.gd")


func _ready() -> void:
	Input.emulate_touch_from_mouse = not OS.has_feature("mobile")      # desktop: mouse acts as one finger. On a phone it must not (ghost fingers fight the real ones)
	RenderingServer.set_default_clear_color(Color(0.09, 0.11, 0.10))
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var theme_ := Theme.new()
	theme_.default_font_size = 24
	theme = theme_
	var dim := ColorRect.new()
	dim.color = Color(0.12, 0.09, 0.06)
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# The menu is taller than a phone screen, so it scrolls (drag it).
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 10
	add_child(scroll)
	TouchScroll.attach(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var centre := CenterContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centre.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(centre)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.custom_minimum_size = Vector2(420, 0)
	centre.add_child(col)

	var title := Label.new()
	title.text = "GZ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 84)
	title.add_theme_color_override("font_color", Color(0.55, 0.78, 0.4))
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	title.add_theme_constant_override("outline_size", 14)
	col.add_child(title)
	var sub := Label.new()
	sub.text = "Build by day. Survive the night."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)

	var save_text: String = RunSave.summary()
	if save_text != "":
		_button(col, "Continue  (%s)" % save_text, func():
			Session.resume = RunSave.read()
			_start(false))
	var play := Button.new()
	play.text = "Play" if save_text == "" else "New run"
	play.custom_minimum_size = Vector2(0, 56)
	play.focus_mode = Control.FOCUS_NONE
	play.pressed.connect(func():
		if save_text != "" and play.text == "New run":
			play.text = "Tap again: this erases your saved run"
			return
		RunSave.clear()
		Session.resume = {}
		_start(false))
	col.add_child(play)
	var hc := CheckButton.new()
	hc.text = "Hardcore  (blocks never come back)"
	hc.button_pressed = Session.hardcore()
	hc.focus_mode = Control.FOCUS_NONE
	hc.add_theme_font_size_override("font_size", 20)
	hc.toggled.connect(func(on: bool): Session.set_hardcore(on))
	col.add_child(hc)
	var tut := CheckButton.new()
	tut.text = "Tutorial hints"
	tut.button_pressed = Session.tutorial_on()
	tut.focus_mode = Control.FOCUS_NONE
	tut.add_theme_font_size_override("font_size", 20)
	tut.toggled.connect(func(on: bool): Session.set_tutorial(on))
	col.add_child(tut)
	_button(col, "Zombie almanac", _open_almanac)
	_button(col, "Mod mode", func(): _start(true))
	if not OS.has_feature("mobile") and not OS.has_feature("web"):
		_button(col, "Quit", func(): get_tree().quit())

	_build_map_picker(col)
	_build_soldier_picker(col)

	var mods := Config.mod_names()
	var info := Label.new()
	info.text = "Mods loaded: %s" % (", ".join(mods) if not mods.is_empty() else "none")
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_theme_font_size_override("font_size", 16)
	info.modulate = Color(1, 1, 1, 0.6)
	col.add_child(info)


const AlmanacScript = preload("res://scripts/almanac.gd")
var _almanac: Control


func _open_almanac() -> void:
	_almanac = AlmanacScript.new()
	_almanac.closed.connect(func():
		_almanac.queue_free()
		_almanac = null)
	add_child(_almanac)


func _button(parent: Control, text: String, f: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 56)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(f)
	parent.add_child(b)


func _start(sandbox: bool) -> void:
	Session.sandbox = sandbox
	get_tree().change_scene_to_file("res://scenes/main.tscn")


# ----------------------------------------------------------- player sprite

const SpriteEditor = preload("res://scripts/sprite_editor.gd")
var _sprite_button: Button
var _editor: Control


func _build_soldier_picker(col: VBoxContainer) -> void:
	_sprite_button = Button.new()
	_sprite_button.text = "Player Sprite"
	_sprite_button.custom_minimum_size = Vector2(0, 96)
	_sprite_button.focus_mode = Control.FOCUS_NONE
	_sprite_button.expand_icon = true
	_sprite_button.add_theme_constant_override("icon_max_width", 72)
	_sprite_button.pressed.connect(_open_editor)
	col.add_child(_sprite_button)
	_refresh_sprite_button()


func _refresh_sprite_button() -> void:
	_sprite_button.icon = Session.texture_for(Session.player_sprite())


func _open_editor() -> void:
	_editor = SpriteEditor.new()
	_editor.closed.connect(func():
		_editor.queue_free()
		_refresh_sprite_button())
	add_child(_editor)


# ------------------------------------------------------------------ map picker

var _map_id := ""
var _map_buttons := {}
var _seed_edit: LineEdit


## The maps as a row of toggle buttons (no popup list: popups are unreliable on phones).
func _build_map_picker(col: VBoxContainer) -> void:
	var l := Label.new()
	l.text = "Map"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(l)
	var WorldScript = load("res://scripts/world.gd")
	var maps: Dictionary = Config.data("maps.json").get("maps", {})
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	col.add_child(grid)
	var group := ButtonGroup.new()
	var cur := Session.map_mode()
	var ids: Array = WorldScript.map_ids()
	_map_id = cur if cur in ids else (str(ids[0]) if not ids.is_empty() else "")
	for id in ids:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.text = str(maps[id].get("name", id))
		b.custom_minimum_size = Vector2(0, 52)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		b.set_pressed_no_signal(id == _map_id)
		b.pressed.connect(func():
			_map_id = id
			_save_map())
		grid.add_child(b)
		_map_buttons[id] = b
	_seed_edit = LineEdit.new()
	_seed_edit.placeholder_text = "Seed (empty = random every run)"
	_seed_edit.custom_minimum_size = Vector2(0, 48)
	_seed_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sd := Session.map_seed()
	_seed_edit.text = str(sd) if sd != 0 else ""
	_seed_edit.text_changed.connect(func(_t): _save_map())
	col.add_child(_seed_edit)


func _save_map() -> void:
	var id: String = _map_id
	var t := _seed_edit.text.strip_edges()
	var sd := 0
	if t != "":
		sd = int(t) if t.is_valid_int() else absi(hash(t)) % 2000000000 + 1     # words work as seeds too
	Session.set_map(id, sd)
