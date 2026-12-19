extends PanelContainer
const TouchScroll = preload("res://scripts/touch_scroll.gd")
## Sandbox panel for Mod mode: hitbox toggles, cheats, zombie spawning, and the
## entrances to the stat editor. Collapsed to a single button until opened.

const Config = preload("res://scripts/config.gd")

var _perf: Label
var game: Node
var _box: VBoxContainer
var _scroll: ScrollContainer
var _toggle: Button


func build(g: Node) -> void:
	game = g
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	add_child(col)
	_toggle = Button.new()
	_toggle.text = "Mod tools"
	_toggle.focus_mode = Control.FOCUS_NONE
	_toggle.pressed.connect(func(): _scroll.visible = not _scroll.visible)
	col.add_child(_toggle)
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(250, 230)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.scroll_deadzone = 10
	_scroll.visible = false
	col.add_child(_scroll)
	TouchScroll.attach(_scroll)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 2)
	_scroll.add_child(_box)

	_label("Hitboxes")
	for k in [["player", "Player"], ["zombies", "Zombies"], ["bullets", "Bullets"], ["blocks", "Blocks"], ["vision", "Zombie vision + route"]]:
		var c := CheckBox.new()
		c.text = k[1]
		c.focus_mode = Control.FOCUS_NONE
		c.toggled.connect(func(on: bool): game.debug_overlay.show[k[0]] = on)
		_box.add_child(c)
	_label("Cheats")
	var god := CheckBox.new()
	god.text = "God mode"
	god.focus_mode = Control.FOCUS_NONE
	god.toggled.connect(func(on: bool): game.player.invulnerable = on)
	_box.add_child(god)
	var fogc := CheckBox.new()
	fogc.text = "Fog of war (night)"
	fogc.button_pressed = true
	fogc.focus_mode = Control.FOCUS_NONE
	fogc.toggled.connect(func(on: bool): game.sandbox_set_fog(on))
	_box.add_child(fogc)
	var boss := CheckBox.new()
	boss.text = "Horde-night look (rain, half vision)"
	boss.focus_mode = Control.FOCUS_NONE
	boss.toggled.connect(func(on: bool): game.sandbox_set_boss(on))
	_box.add_child(boss)
	_button("Money +1000", func(): game.money += 1000; game._refresh_hud())
	_button("Scrap +100", func(): game.scrap += 100; game._refresh_hud())
	_button("Stat points +10", func(): game.stat_points += 10; game._refresh_hud())
	_button("Give every gun", game.sandbox_give_all_guns)
	_label("Zombies")
	_button("Spawn 1", func(): game.sandbox_spawn(1))
	_button("Spawn 10", func(): game.sandbox_spawn(10))
	for kind in Config.scaling("variants.kinds", {}):
		_button("Spawn %s" % kind, func(): game.sandbox_spawn(1, kind))
	_button("Kill all", func(): game.horde.kill_all())
	_label("Performance")
	_perf = Label.new()
	_perf.add_theme_font_size_override("font_size", 14)
	_box.add_child(_perf)
	_label("Mod")
	_button("Edit stats and sprites", func(): game.mod_editor.open())
	_button("Back to menu", game.go_to_menu)


func _label(t: String) -> void:
	var l := Label.new()
	l.text = t
	l.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	_box.add_child(l)


func _button(t: String, f: Callable) -> void:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(f)
	_box.add_child(b)


func _process(_d: float) -> void:
	if _perf != null and is_visible_in_tree():
		_perf.text = "%d fps | physics %.1f ms | %d zombies + %d far" % [
				Engine.get_frames_per_second(),
				Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
				game.horde.zombies().size(), game.horde.remaining() - game.horde.zombies().size()]
