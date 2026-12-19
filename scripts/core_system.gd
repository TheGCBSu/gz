extends Node
const TapScript = preload("res://scripts/tap.gd")
## Everything about the core except drawing it (core.gd): placing and carrying it, picking it up
## with the pickaxe, the teleport cooldown, respawning on it, its health tile under your portrait
## and the "Place core" button. main.gd only forwards a few events here.

signal run_over(text: String)

const CoreScript = preload("res://scripts/core.gd")
const Config = preload("res://scripts/config.gd")

var main: Node                  # the game scene (needs .grid .player .horde .world .day .phase)
var node: Node2D = null         # the crystal while it stands on the map; null while carried
var cd := 0.0                   # teleport cooldown, seconds (night only)
var respawn_t := 0.0            # >0 while waiting to come back on the core
var tile: PanelContainer        # the core icon + health bar under the portrait
var place_button: Button
var _bar: ProgressBar
var _label: Label
var _cd_label: Label
var _icon: TextureRect


func is_placed() -> bool:
	return node != null


func cell() -> Vector2i:
	return node.cell if node != null else Vector2i.ZERO


func pos() -> Vector2:
	return node.position if node != null else Vector2.ZERO


func occupies(c: Vector2i) -> bool:
	return node != null and node.occupies(c)


# ------------------------------------------------------------------ ui

func build_ui(root: Control) -> void:
	tile = PanelContainer.new()
	tile.mouse_filter = Control.MOUSE_FILTER_STOP
	tile.tooltip_text = "Tap: teleport to the core"
	tile.gui_input.connect(func(e: InputEvent):
		if TapScript.pressed(e):
			teleport())
	root.add_child(tile)
	main._place(tile, 1.0, 0.5, 1.0, 0.5, -132, -44, -16, 60)
	var row := VBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	tile.add_child(row)
	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2(0, 40)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.texture = _crystal_icon()
	row.add_child(_icon)
	_cd_label = Label.new()
	_cd_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cd_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cd_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cd_label.add_theme_font_size_override("font_size", 26)
	_cd_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_cd_label.add_theme_constant_override("outline_size", 8)
	_cd_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.add_child(_cd_label)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 2)
	row.add_child(col)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 14)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_label)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(0, 14)
	_bar.show_percentage = false
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.3, 0.8, 1.0)
	_bar.add_theme_stylebox_override("fill", fill)
	col.add_child(_bar)

	place_button = Button.new()                     # only while you carry the core
	place_button.focus_mode = Control.FOCUS_NONE
	place_button.text = "Place core"
	place_button.add_theme_font_size_override("font_size", 20)
	place_button.pressed.connect(func(): place_near(main.player.global_position, main.player.facing()))
	root.add_child(place_button)
	main._place(place_button, 0.5, 1.0, 0.5, 1.0, -80, -236, 80, -178)
	place_button.hide()


func refresh_ui() -> void:
	if tile == null:
		return
	place_button.visible = node == null and main.phase != main.Phase.DEAD
	if node != null:
		_bar.max_value = node.max_hp
		_bar.value = node.hp
		_label.text = "%d / %d" % [ceili(node.hp), ceili(node.max_hp)]
	else:
		_bar.max_value = 1.0
		_bar.value = 0.0
		_label.text = "Carried"
	_cd_label.text = str(ceili(cd)) if cd > 0.0 else ""
	tile.modulate.a = 1.0 if node != null and cd <= 0.0 else 0.6


# --------------------------------------------------------------- placing

## Top-left cells (2x2) where the core fits: no block, no water, nothing reserved.
func fits(top_left: Vector2i) -> bool:
	for dy in 2:
		for dx in 2:
			var c := top_left + Vector2i(dx, dy)
			if main.grid.has_block(c) or main.grid.reserved.has(c) or main.world.is_water(c):
				return false
	return true


## Puts the core on the map (full health unless `hp` is given). False when it does not fit.
func place_at(top_left: Vector2i, hp := -1.0) -> bool:
	if node != null or not fits(top_left):
		return false
	node = CoreScript.new()
	main.grid.get_parent().add_child(node)
	main.grid.get_parent().move_child(node, main.grid.get_index() + 1)     # above the ground, under zombies and player
	node.setup(top_left, Config.get_float("core.hp", 600.0), hp)
	node.destroyed.connect(_on_destroyed)
	node.hit_changed.connect(refresh_ui)
	for c in node.cells():
		main.grid.reserved[c] = true
	_sync_horde()
	refresh_ui()
	return true


## The nearest spot to `from` (a bit ahead of you when `facing` is given) where the core fits.
func place_near(from: Vector2, facing := Vector2.ZERO) -> bool:
	if node != null or main.phase == main.Phase.DEAD or main.player.is_dead():
		return false
	var target: Vector2 = from + facing * 56.0
	var origin: Vector2i = main.grid.world_to_cell(target)
	var best := Vector2i.ZERO
	var best_d := INF
	for dy in range(-8, 9):
		for dx in range(-8, 9):
			var tl := origin + Vector2i(dx, dy) - Vector2i(1, 1)
			if not fits(tl):
				continue
			var d := (Vector2(tl) * 32.0 + Vector2(32, 32)).distance_to(target)
			if d < best_d:
				best_d = d
				best = tl
	if best_d == INF:
		main._show_toast("No room to place the core here")
		return false
	if place_at(best):
		main._show_toast("Core placed")
		return true
	return false


## Pickaxe on the core: you carry it.
func pickup() -> bool:
	if node == null:
		return false
	_release(false)
	main._show_toast("Core picked up: use Place core")
	return true


func _release(_destroyed: bool) -> void:
	for c in node.cells():
		main.grid.reserved.erase(c)
	node.queue_free()
	node = null
	_sync_horde()
	refresh_ui()


func _sync_horde() -> void:
	var h = main.horde
	h.core_node = node
	h.core_placed = node != null
	h.core_pos = node.position if node != null else Vector2.ZERO


func _on_destroyed() -> void:
	run_over.emit("The core fell on night %d" % main.day)


# -------------------------------------------------------- teleport / respawn

func teleport() -> void:
	if node == null or cd > 0.0 or main.phase == main.Phase.DEAD or main.player.is_dead():
		return
	main.player.global_position = node.position
	if main.phase == main.Phase.NIGHT:
		cd = Config.get_float("core.teleport_cooldown", 20.0)
	refresh_ui()


## True when the core catches the fall (you come back after a few seconds).
func on_player_died() -> bool:
	if node == null:
		return false
	respawn_t = Config.get_float("core.respawn_seconds", 3.0)
	main._show_toast("Down! Respawning at the core...")
	return true


func tick(delta: float) -> void:
	if cd > 0.0:
		cd = maxf(0.0, cd - delta)
		refresh_ui()
	if respawn_t > 0.0 and main.phase == main.Phase.NIGHT:
		respawn_t -= delta
		if respawn_t <= 0.0 and node != null:
			main.player.revive(node.position)
			refresh_ui()


func on_day_start() -> void:
	cd = 0.0
	respawn_t = 0.0
	if node != null:
		node.heal_full()        # the core always heals at dawn, even in hardcore
	refresh_ui()


# ---------------------------------------------------------- snapshot / retry

func snapshot() -> Dictionary:
	if node == null:
		return {"placed": false}
	return {"placed": true, "cell": node.cell, "hp": node.hp}


func restore(snap: Dictionary) -> void:
	if node != null:
		_release(false)
	if snap.get("placed", false):
		place_at(snap["cell"], snap["hp"])
	refresh_ui()


## The run starts with the core standing a few tiles from the player.
func place_start() -> void:
	for r in range(2, 14):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) == r and place_at(Vector2i(dx, dy)):
					return


func _crystal_icon() -> Texture2D:
	var img := Image.create(48, 48, false, Image.FORMAT_RGBA8)
	for y in 48:
		for x in 48:
			var d := Vector2(absf(x + 0.5 - 24.0) / 12.0, absf(y + 0.5 - 24.0) / 18.0)
			var e := d.x + d.y
			if e < 1.0:
				var k := 1.0 - e * 0.5
				img.set_pixel(x, y, Color(0.4 * k + 0.2, 0.85 * k + 0.1, 1.0 * k, 1.0))
			elif e < 1.25:
				img.set_pixel(x, y, Color(0.9, 1.0, 1.0, 1.0))
	return ImageTexture.create_from_image(img)
