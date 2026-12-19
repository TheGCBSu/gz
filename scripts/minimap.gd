extends Control
## Round corner map. It fills in only where the player has actually seen (same vision lobe as the
## fog), it never shows zombies, and it ignores touches. Cells are remembered as colours, so the
## cost per refresh is one lookup per visible cell.

const Config = preload("res://scripts/config.gd")

const CELLS := 72                  # cells across the window
const PX := 2                      # screen pixels per cell
const REFRESH := 0.25

var main: Node
var _seen := {}                    # Vector2i -> Color (what that cell looked like when seen)
var _floor_colors := {}            # floor id -> Color (average of its tile picture)
var _img: Image
var _tex: ImageTexture
var _t := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(CELLS * PX, CELLS * PX)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_img = Image.create(CELLS, CELLS, false, Image.FORMAT_RGBA8)
	_tex = ImageTexture.create_from_image(_img)


func reset() -> void:
	_seen.clear()


func _process(delta: float) -> void:
	_t += delta
	if _t < REFRESH or main == null or main.player == null or main.grid == null or main.world == null:
		return
	_t = 0.0
	_mark_seen()
	_render()
	queue_redraw()


func _floor_color(id: String) -> Color:
	if not _floor_colors.has(id):
		var col := Color(0.3, 0.4, 0.3)
		var tex: Texture2D = Config.load_sprite("tile_%s.png" % id)
		if tex != null:
			var im := tex.get_image()
			if im != null and not im.is_empty():
				im.convert(Image.FORMAT_RGBA8)
				im.resize(1, 1, Image.INTERPOLATE_LANCZOS)
				col = im.get_pixel(0, 0)
				col.a = 1.0
		_floor_colors[id] = col
	return _floor_colors[id]


func _cell_color(c: Vector2i) -> Color:
	var g: Node = main.grid
	if g.has_block(c):
		var bid: String = g.block_id(c)
		if g.natural_defs.has(bid):
			return (g.natural_defs[bid]["color"] as Color).darkened(0.1)
		return (g.defs[bid]["color"] as Color).lightened(0.15)
	if main.world.is_water(c):
		return Color(0.2, 0.35, 0.6)
	return _floor_color(main.world.floor_at(c)).darkened(0.15)


## Remembers every cell inside the player's current vision.
func _mark_seen() -> void:
	var tile: float = main.grid.TILE
	var pc: Vector2i = main.grid.world_to_cell(main.player.global_position)
	var reach := 400.0                              # daylight: no fog, so look as far as a night torch would
	var fog: Node = main.fog
	var use_fog: bool = fog != null and fog.radius_px != INF
	if use_fog:
		reach = clampf(maxf(fog.radius_px, fog.target_radius), 96.0, 600.0)
	var n := int(ceil(reach / tile))
	for dy in range(-n, n + 1):
		for dx in range(-n, n + 1):
			var off := Vector2(dx, dy) * tile
			var lim := reach
			if use_fog:
				lim = fog.effective_radius(off) if (dx != 0 or dy != 0) else reach
			if off.length() > lim:
				continue
			var c := pc + Vector2i(dx, dy)
			_seen[c] = _cell_color(c)               # re-read each time: walls built or broken show up while in view


func _render() -> void:
	var pc: Vector2i = main.grid.world_to_cell(main.player.global_position)
	var half := CELLS / 2
	var r2 := float(half * half)
	for y in CELLS:
		for x in CELLS:
			var dx := x - half
			var dy := y - half
			var c := pc + Vector2i(dx, dy)
			if float(dx * dx + dy * dy) > r2:
				_img.set_pixel(x, y, Color(0, 0, 0, 0))
			elif _seen.has(c):
				_img.set_pixel(x, y, _seen[c])
			else:
				_img.set_pixel(x, y, Color(0.04, 0.05, 0.06, 0.55))
	var core = main.core_sys.node if main.core_sys != null else null
	if core != null:
		var cc: Vector2i = core.cell - pc + Vector2i(half, half)
		for ox in 2:
			for oy in 2:
				var p := cc + Vector2i(ox, oy)
				if p.x >= 0 and p.y >= 0 and p.x < CELLS and p.y < CELLS and _seen.has(core.cell + Vector2i(ox, oy)):
					_img.set_pixel(p.x, p.y, Color(0.35, 0.9, 1.0))
	_tex.update(_img)


func _draw() -> void:
	if _tex == null:
		return
	draw_texture_rect(_tex, Rect2(Vector2.ZERO, size), false)
	var ctr := size * 0.5
	draw_circle(ctr, 3.0, Color(1, 1, 1))                  # you
	draw_circle(ctr, 3.0, Color(0.1, 0.4, 0.9), false, 1.0)
	var f: Vector2 = main.player.facing()
	draw_line(ctr, ctr + f * 9.0, Color(1, 1, 1, 0.9), 1.5)
	draw_arc(ctr, size.x * 0.5 - 1.0, 0.0, TAU, 48, Color(1, 1, 1, 0.55), 2.0)
