extends Control
## The zombie almanac: every kind you have met, with what it does and how many you have killed.
## Kinds you have not met yet show as "???" so there is something left to find.

signal closed

const Config = preload("res://scripts/config.gd")
const SessionScript = preload("res://scripts/session.gd")
const TouchScroll = preload("res://scripts/touch_scroll.gd")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.07, 0.08, 0.07, 0.97)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	margin.add_child(col)

	var head := HBoxContainer.new()
	col.add_child(head)
	var back := Button.new()
	back.text = "Back"
	back.custom_minimum_size = Vector2(140, 56)
	back.focus_mode = Control.FOCUS_NONE
	back.pressed.connect(func(): closed.emit())
	head.add_child(back)
	var title := Label.new()
	title.text = "Zombie almanac"
	title.add_theme_font_size_override("font_size", 34)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(title)
	var seen := SessionScript.almanac()
	var kinds: Dictionary = Config.data("almanac.json").get("kinds", {})
	var count := Label.new()
	count.text = "%d / %d found" % [seen.size(), kinds.size()]
	count.custom_minimum_size = Vector2(140, 0)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count.modulate = Color(1, 1, 1, 0.7)
	head.add_child(count)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(scroll)
	TouchScroll.attach(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	scroll.add_child(list)

	var ids: Array = kinds.keys()
	ids.sort_custom(func(a, b): return int(kinds[a].get("order", 99)) < int(kinds[b].get("order", 99)))
	for id in ids:
		list.add_child(_entry(str(id), kinds[id], seen.has(id), int(seen.get(id, 0))))


func _entry(id: String, info: Dictionary, found: bool, kills: int) -> Control:
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.15, 0.13) if found else Color(0.10, 0.11, 0.10)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	panel.add_child(row)

	var pic := TextureRect.new()
	var tex: Texture2D = Config.load_sprite("zombie_%s.png" % id) if id != "" else null
	var tinted := false
	if tex == null:
		tex = Config.load_sprite("zombie.png")
		tinted = true
	pic.texture = tex
	pic.custom_minimum_size = Vector2(96, 96)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if not found:
		pic.modulate = Color(0, 0, 0, 0.85)
	elif tinted:
		var c: Array = Config.scaling("variants.kinds.%s.color" % id, [0.46, 0.64, 0.40]) if id != "" else [0.46, 0.64, 0.40]
		pic.modulate = Color(float(c[0]), float(c[1]), float(c[2])).lightened(0.2)
	row.add_child(pic)

	var info_col := VBoxContainer.new()
	info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_col.add_theme_constant_override("separation", 4)
	row.add_child(info_col)
	var name_l := Label.new()
	name_l.text = str(info.get("name", id)) if found else "???"
	name_l.add_theme_font_size_override("font_size", 26)
	info_col.add_child(name_l)
	var hint := Label.new()
	hint.text = str(info.get("hint", "")) if found else "Not seen yet. Survive the nights to find it."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 19)
	hint.modulate = Color(1, 1, 1, 0.85)
	info_col.add_child(hint)
	if found:
		var stats := Label.new()
		stats.text = _stats_line(id)
		stats.add_theme_font_size_override("font_size", 16)
		stats.modulate = Color(0.7, 0.85, 1.0, 0.9)
		info_col.add_child(stats)
		var k := Label.new()
		k.text = "Killed: %d" % kills
		k.add_theme_font_size_override("font_size", 16)
		k.modulate = Color(1.0, 0.85, 0.5, 0.9)
		info_col.add_child(k)
	return panel


## "Health x4  Armor 3  Reward x3" from the same numbers the game plays with.
func _stats_line(id: String) -> String:
	if id == "":
		return "Health x1  Speed x1"
	var d: Dictionary = Config.scaling("variants.kinds.%s" % id, {})
	var parts: Array = []
	if d.has("health_mult"):
		parts.append("Health x%s" % _n(d["health_mult"]))
	if d.has("speed_mult"):
		parts.append("Speed x%s" % _n(d["speed_mult"]))
	if d.has("armor"):
		parts.append("Armor %s" % _n(d["armor"]))
	if d.has("siege_mult") or d.has("block_mult"):
		parts.append("Blocks x%s" % _n(d.get("siege_mult", d.get("block_mult"))))
	if d.has("explosion_radius"):
		parts.append("Blast %s px" % _n(d["explosion_radius"]))
	if d.has("reward_mult"):
		parts.append("Reward x%s" % _n(d["reward_mult"]))
	return "  ".join(parts)


static func _n(v: Variant) -> String:
	var f := float(v)
	return str(int(f)) if is_equal_approx(f, round(f)) else str(snappedf(f, 0.01))
