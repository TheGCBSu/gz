extends ColorRect
const TouchScroll = preload("res://scripts/touch_scroll.gd")
## Two separate day screens, both full-screen overlays that forward presses to `game`:
##   open("stats")  tap the portrait: spend stat points (health, vision, trigger, headshot)
##   open("guns")   hold a gun on the hotbar: upgrade and evolve THAT gun (game.shop_gun)
## All rules live in main.gd and upgrades.gd; this only draws.

const Config = preload("res://scripts/config.gd")
const Upgrades = preload("res://scripts/upgrades.gd")
const Session = preload("res://scripts/session.gd")

const Armor = preload("res://scripts/armor.gd")
const ACCENTS := {
	"health": Color(0.90, 0.35, 0.35), "vision": Color(0.35, 0.75, 0.95),
	"trigger": Color(0.95, 0.75, 0.30), "headshot": Color(0.80, 0.45, 0.95),
	"armor": Color(0.70, 0.78, 0.88),
}
const GUN_ACCENT := Color(0.40, 0.80, 0.55)

const Progression = preload("res://scripts/progression.gd")

var game: Node                        # main.gd
var _tab := "stats"                   # "stats" or "guns" (what is open)
var _body: VBoxContainer
var _scroll: ScrollContainer
var _title: Label
var _sub: Label
var _money: Label
var _points: Label
var _face: TextureRect
var _icon: TextureRect


func build(g: Node) -> void:
	game = g
	color = Color(0.02, 0.03, 0.05, 0.78)
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var centre := CenterContainer.new()
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(860, 0)
	card.add_theme_stylebox_override("panel", _box(Color(0.10, 0.11, 0.14, 0.98), Color(1, 1, 1, 0.14), 10, 2))
	centre.add_child(card)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	card.add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	margin.add_child(col)

	# header: picture, title, what you have, close
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	col.add_child(head)
	var pic := PanelContainer.new()
	pic.custom_minimum_size = Vector2(84, 84)
	pic.add_theme_stylebox_override("panel", _box(Color(0.06, 0.07, 0.09), Color(1, 1, 1, 0.2), 8, 2))
	head.add_child(pic)
	_face = TextureRect.new()
	_face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.add_child(_face)
	_icon = TextureRect.new()
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.add_child(_icon)
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(names)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 32)
	names.add_child(_title)
	_sub = Label.new()
	_sub.add_theme_font_size_override("font_size", 17)
	_sub.modulate = Color(1, 1, 1, 0.7)
	names.add_child(_sub)
	var have := VBoxContainer.new()
	have.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(have)
	_money = Label.new()
	_money.add_theme_font_size_override("font_size", 26)
	_money.add_theme_color_override("font_color", Color(0.55, 0.95, 0.55))
	_money.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	have.add_child(_money)
	_points = Label.new()
	_points.add_theme_font_size_override("font_size", 20)
	_points.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	_points.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	have.add_child(_points)
	var close := Button.new()
	close.text = "Close"
	close.custom_minimum_size = Vector2(110, 56)
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(hide)
	head.add_child(close)

	var line := ColorRect.new()
	line.color = Color(1, 1, 1, 0.12)
	line.custom_minimum_size = Vector2(0, 2)
	col.add_child(line)

	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(0, 410)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.scroll_deadzone = 10
	col.add_child(_scroll)
	TouchScroll.attach(_scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 10)
	_scroll.add_child(_body)
	hide()


func open(tab := "") -> void:
	if tab != "":
		_tab = tab
	show()
	refresh()


## Kept for the tests and mods: same as open().
func _set_tab(t: String) -> void:
	_tab = t
	_scroll.scroll_vertical = 0
	refresh()


func refresh() -> void:
	if _body == null:
		return
	var keep := _scroll.scroll_vertical
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	_money.text = "$%d    Scrap %d" % [game.money, game.scrap]
	_points.text = "%d stat point%s" % [game.stat_points, "" if game.stat_points == 1 else "s"]
	_points.visible = _tab == "stats"
	_face.visible = _tab == "stats"
	_icon.visible = _tab != "stats"
	if _tab == "stats":
		_face.texture = Session.face_texture()
		_title.text = "Your stats"
		_sub.text = "Tap + to spend points. Each point you spend gives the zombies one too (headshot is free of that)."
		_build_stats()
	else:
		_build_guns()
	_scroll.set_deferred("scroll_vertical", keep)


# ------------------------------------------------------------------- building blocks

func _box(bg: Color, border: Color, radius: int, width: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


func _button_style(b: Button, accent: Color) -> void:
	b.add_theme_stylebox_override("normal", _box(accent.darkened(0.45), accent, 6, 2))
	b.add_theme_stylebox_override("hover", _box(accent.darkened(0.30), accent.lightened(0.2), 6, 2))
	b.add_theme_stylebox_override("pressed", _box(accent.darkened(0.15), Color.WHITE, 6, 2))
	b.add_theme_stylebox_override("disabled", _box(Color(0.16, 0.17, 0.20), Color(1, 1, 1, 0.10), 6, 2))


## One upgrade card: coloured title, big current value, level pips, a button on the right.
func _card(parent: Control, accent: Color, title: String, value: String, detail: String, level: int, max_level: int,
		button_text: String, enabled: bool, on_press: Callable) -> void:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	p.add_theme_stylebox_override("panel", _box(Color(0.14, 0.15, 0.19), accent.darkened(0.35), 8, 2))
	parent.add_child(p)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	p.add_child(row)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 2)
	left.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(left)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 18)
	t.add_theme_color_override("font_color", accent.lightened(0.25))
	t.mouse_filter = Control.MOUSE_FILTER_PASS
	left.add_child(t)
	var v := Label.new()
	v.text = value
	v.add_theme_font_size_override("font_size", 30)
	v.mouse_filter = Control.MOUSE_FILTER_PASS
	left.add_child(v)
	if detail != "":
		var d := Label.new()
		d.text = detail
		d.add_theme_font_size_override("font_size", 14)
		d.modulate = Color(1, 1, 1, 0.65)
		d.mouse_filter = Control.MOUSE_FILTER_PASS
		left.add_child(d)
	var bar := ProgressBar.new()
	bar.max_value = maxf(1.0, float(max_level))
	bar.value = level
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 8)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = accent
	fill.set_corner_radius_all(4)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.45)
	back.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", back)
	left.add_child(bar)
	var lv := Label.new()
	lv.text = "Lv %d / %d" % [level, max_level] if max_level < 1000 else "Lv %d" % level
	lv.add_theme_font_size_override("font_size", 13)
	lv.modulate = Color(1, 1, 1, 0.55)
	lv.mouse_filter = Control.MOUSE_FILTER_PASS
	left.add_child(lv)
	var b := Button.new()
	b.text = button_text
	b.custom_minimum_size = Vector2(130, 0)
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = not enabled
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.add_theme_font_size_override("font_size", 20)
	_button_style(b, accent)
	b.pressed.connect(on_press)
	row.add_child(b)


# ------------------------------------------------------------------------------ stats

func _build_stats() -> void:
	var step := float(Config.progression("stat_step", 0.10))
	var defs: Dictionary = Config.progression("stats", {})
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(grid)
	for id in ["health", "vision", "trigger", "headshot", "armor"]:
		var pts: int = game.stat_levels.get(id, 0)
		var label: String = defs.get(id, {}).get("label", id)
		var value := ""
		var detail := ""
		match id:
			"health":
				value = "%d HP" % roundi(Config.get_float("player.health", 100.0) * (1.0 + step * pts))
				detail = "+%d%% per point" % roundi(step * 100.0)
			"vision":
				var vv: Array = Config.progression("stats.vision.values", [])
				var tiles: float = float(Config.progression("vision_base_tiles", 5.0)) if pts == 0 or vv.is_empty() else float(vv[mini(pts, vv.size()) - 1])
				value = "%.1f tiles" % tiles
				detail = "how far you see at night"
			"trigger":
				var f := minf(1.0, float(Config.progression("trigger_base", 0.6)) + step * pts)
				value = "%d%%" % roundi(f * 100.0)
				detail = "of each gun's fire rate"
			"armor":
				var av: Array = Config.progression("stats.armor.values", [])
				var pts_a: float = 0.0 if pts == 0 or av.is_empty() else float(av[mini(pts, av.size()) - 1])
				value = "%d" % roundi(pts_a)
				detail = "takes %.1f off every hit (min 1)" % Armor.effective(pts_a)
			"headshot":
				value = "%d%%" % roundi(minf(0.25, pts * float(Config.progression("headshot_per_level", 0.01))) * 100.0)
				detail = "instant kill per bullet"
		var mx: int = game.stat_max(id)
		if id == "trigger":
			mx = ceili((1.0 - float(Config.progression("trigger_base", 0.6))) / step)
		var maxed: bool = game.stat_maxed(id) or (id == "trigger" and float(Config.progression("trigger_base", 0.6)) + step * pts >= 1.0)
		var cost: int = game.stat_cost(id)
		var btn := "MAX" if maxed else "+1\n%d pt%s" % [cost, "" if cost == 1 else "s"]
		_card(grid, ACCENTS[id], label, value, detail, pts, mx, btn,
				game.stat_points >= cost and not maxed, game.buy_stat.bind(id))


# ------------------------------------------------------------------------------- guns

func _build_guns() -> void:
	var base_gun: String = Config.progression("base_gun", "pistol")
	var weapons: Array = game.player.weapons
	if game.shop_gun >= weapons.size() or weapons[game.shop_gun] == null:
		game.shop_gun = 0
		for i in weapons.size():
			if weapons[i] != null:
				game.shop_gun = i
				break
	var w = weapons[game.shop_gun]
	_points.hide()
	if w == null:
		_title.text = "No gun"
		_sub.text = ""
		return
	_icon.texture = Config.load_sprite(w.sprite)
	_title.text = w.display_name
	_sub.text = "Upgrades for this gun only. Hold another gun on the bar to open it."
	if w.id == base_gun:
		var evo: Dictionary = Config.progression("evolutions", {})
		var evo_title := Label.new()
		evo_title.text = "Evolve this pistol into:"
		evo_title.add_theme_font_size_override("font_size", 20)
		_body.add_child(evo_title)
		var row := GridContainer.new()
		row.columns = 2
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("h_separation", 10)
		row.add_theme_constant_override("v_separation", 10)
		for to in evo:
			var raw: Dictionary = Config.data("weapons.json").get(to, {})
			var b := Button.new()
			b.text = "%s   $%d" % [raw.get("name", to), int(evo[to])]
			b.icon = Config.load_sprite(str(raw.get("sprite", "")))
			b.expand_icon = true
			b.add_theme_constant_override("icon_max_width", 64)
			b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.custom_minimum_size = Vector2(0, 58)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.focus_mode = Control.FOCUS_NONE
			b.mouse_filter = Control.MOUSE_FILTER_PASS
			b.disabled = game.money < int(evo[to])
			b.add_theme_font_size_override("font_size", 20)
			_button_style(b, Color(0.95, 0.65, 0.25))
			b.pressed.connect(game.evolve_gun.bind(game.shop_gun, to))
			row.add_child(b)
		_body.add_child(row)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(grid)
	var defs := Upgrades.defs_for(w)
	if defs.is_empty():
		var note := Label.new()
		note.text = "This gun cannot be upgraded. Evolve it instead."
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_body.add_child(note)
	for id in defs:
		var lvl := Upgrades.level(w, id)
		var mx := Upgrades.max_level(w, id)
		var maxed := lvl >= mx
		var c := 0 if maxed else Upgrades.cost(w, id)
		var sc := Progression.upgrade_scrap(c)
		_card(grid, GUN_ACCENT, str(defs[id].get("label", id)), Upgrades.current_text(w, id),
				"fully upgraded" if maxed else "", lvl, mx,
				"MAX" if maxed else "$%d" % c + (" + %d scrap" % sc if sc > 0 else ""), not maxed and game.money >= c and game.scrap >= sc, game.buy_upgrade.bind(game.shop_gun, id))
