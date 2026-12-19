extends Node2D
## The block grid. Blocks are stored in dictionaries keyed by cell (Vector2i).
## Each block gets a StaticBody2D for collision; all blocks are drawn here.
##
## Two kinds of block, both defined in data/blocks.json:
##   solid     - stops everyone (physics layer 1, "walls")
##   passable  - the player walks through, zombies still have to break it
##               (physics layer 5, "gates"; only zombies collide with it)
## Bullets ignore passable blocks, so you can shoot out of your own gate.

signal blocks_changed

const Config = preload("res://scripts/config.gd")

const TILE := 32
const LAYER_WALL := 1
const LAYER_GATE := 16


## Faint grid lines shown while building.
class GridLines extends Node2D:
	var tile := 32
	var x0 := 0
	var x1 := 0
	var y0 := 0
	var y1 := 0

	func _draw() -> void:
		var col := Color(1, 1, 1, 0.07)
		for x in range(x0, x1 + 1):
			draw_line(Vector2(x * tile, y0 * tile), Vector2(x * tile, y1 * tile), col, 1.0)
		for y in range(y0, y1 + 1):
			draw_line(Vector2(x0 * tile, y * tile), Vector2(x1 * tile, y * tile), col, 1.0)


## One 8x8-cell piece of the generated world. It draws its own obstacles, so damage to
## one rock only redraws that piece.
class NaturalChunk extends Node2D:
	var grid: Node2D
	var cells: Array = []
	var canopy: Node2D

	func _draw() -> void:
		for c in cells:
			if not grid._ntypes.has(c):
				continue
			var def: Dictionary = grid.natural_defs[grid._ntypes[c]]
			var frac: float = grid._nhp[c] / grid._nmax[c]
			var r := Rect2(Vector2(c) * grid.TILE, Vector2(grid.TILE, grid.TILE))
			grid.draw_natural_shape(self, c, r, def, 1.0 - frac)
			if frac < 0.999:
				grid.draw_cracks(self, c, r, 1.0 - frac)


## The leaves of trees: faded green, drawn over the player and zombies (they hide nothing).
class Canopy extends Node2D:
	var chunk: Node2D
	var grid: Node2D

	func _draw() -> void:
		for c in chunk.cells:
			if grid._ntypes.get(c, "") != "tree":
				continue
			var ctr: Vector2 = grid.cell_center(c)
			var h := absi(hash(c))
			# about four tiles of leaves for each trunk tile: radius ~36 px
			draw_circle(ctr, 36.0, Color(0.14, 0.36, 0.14, 0.34))
			draw_circle(ctr + Vector2(-6, -7), 28.0, Color(0.20, 0.50, 0.18, 0.30))
			draw_circle(ctr + Vector2(9, 6 + float(h & 3)), 20.0, Color(0.30, 0.62, 0.22, 0.26))
			draw_circle(ctr + Vector2(-10, -12), 9.0, Color(0.55, 0.80, 0.35, 0.22))


const CHUNK_CELLS := 8
const LOAD_RADIUS := 1250.0       # obstacles exist this far around the player (px)

var defs: Dictionary = Config.blocks()   # id -> {name, cost, hp, passable, color}
var natural_defs: Dictionary = _natural_defs()
var world: RefCounted                    # the generated world (scripts/world.gd), null = empty ground
var _ntypes := {}        # generated obstacles: cell -> id (they count for movement and shots, not for the base)
var _nhp := {}
var _nmax := {}          # full health of each generated obstacle
var _nside := {}         # trunk width of trees (px): how much of the cell actually blocks
var _nbodies := {}
var _broken := {}        # generated cells that were cleared: they stay cleared
var _chunks := {}        # Vector2i -> NaturalChunk
var _chunk_key_loaded := Vector2i(1 << 30, 1 << 30)

var reserved := {}              # cells kept free of blocks (the core stands on them)
var _types := {}     # Vector2i -> block id
var _hp := {}        # Vector2i -> current hp
var _bodies := {}    # Vector2i -> StaticBody2D
var _lines: GridLines


static func _natural_defs() -> Dictionary:
	var out := {}
	var raw: Dictionary = Config.data("maps.json").get("natural_blocks", {})
	for id in raw:
		if str(id).begins_with("_"):
			continue
		var d: Dictionary = raw[id].duplicate()
		d["color"] = Color.html(str(d.get("color", "#888888")))
		d["passable"] = false
		out[id] = d
	return out


func _ready() -> void:
	add_to_group("grid")
	_lines = GridLines.new()
	_lines.tile = TILE
	_lines.visible = false
	add_child(_lines)


func world_to_cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / TILE), floori(p.y / TILE))


func cell_center(c: Vector2i) -> Vector2:
	return (Vector2(c) + Vector2(0.5, 0.5)) * TILE


func has_block(c: Vector2i) -> bool:
	return _types.has(c) or _ntypes.has(c)


func block_id(c: Vector2i) -> String:
	return _types.get(c, _ntypes.get(c, ""))


## wood / stone / metal: what a block sounds like when it is hit.
func sound_material(c: Vector2i) -> String:
	if _types.has(c):
		return str(defs[_types[c]].get("material", "stone"))
	if _ntypes.has(c):
		return str(natural_defs[_ntypes[c]].get("sound_material", "stone"))
	return "stone"


func block_hp(c: Vector2i) -> float:
	return _hp.get(c, _nhp.get(c, 0.0))


func is_passable(c: Vector2i) -> bool:
	return _types.has(c) and defs[_types[c]]["passable"]


func is_natural(c: Vector2i) -> bool:
	return _ntypes.has(c)


## Holes in the ground: nothing can walk through, nothing can break or sell them.
func is_permanent(c: Vector2i) -> bool:
	return _ntypes.has(c) and bool(natural_defs[_ntypes[c]].get("permanent", false))


## Natural obstacles stop bullets; blocks the player built do not.
func blocks_shots(c: Vector2i) -> bool:
	return _ntypes.has(c)


## A shot at a world point hits a rock/scrap/wall anywhere in its cell, a tree only on its trunk.
func blocks_shots_at(p: Vector2) -> bool:
	var c := world_to_cell(p)
	if _types.has(c):
		return bool(defs[_types[c]].get("solid", false))      # walls stop shots, barricades and gates do not
	if not _ntypes.has(c):
		return false
	if not natural_defs[_ntypes[c]].get("blocks_shots", true):
		return false                 # shots fly over pits
	if _nside.has(c):
		var d := (p - cell_center(c)).abs()
		var half: float = _nside[c] * 0.5 + 2.0
		return d.x <= half and d.y <= half
	return true


## How far a shot from `from` travels along `dir` before hitting an obstacle (max_len if none).
func shot_distance(from: Vector2, dir: Vector2, max_len: float) -> float:
	if _ntypes.is_empty() and _types.is_empty():
		return max_len
	var t := 0.0
	while t < max_len:
		if blocks_shots_at(from + dir * t):
			return t
		t += 4.0
	return max_len


## Does this cell stop sight? Natural obstacles do (not holes), and so do your solid walls.
func blocks_sight_cell(c: Vector2i) -> bool:
	if _types.has(c):
		return bool(defs[_types[c]].get("solid", false))
	if not _ntypes.has(c):
		return false
	var nd: Dictionary = natural_defs[_ntypes[c]]
	return nd.get("blocks_sight", nd.get("blocks_shots", true))      # small things (scrap piles, stalagmites) stop shots but not sight


## How far a ray from `from` along `dir` sees before a sight-blocking cell (max_len if none).
## Walks the grid cell by cell. A tree only blocks where its thin trunk is.
func sight_cast(from: Vector2, dir: Vector2, max_len: float) -> float:
	var cell := world_to_cell(from)
	var step := Vector2i(1 if dir.x > 0.0 else -1, 1 if dir.y > 0.0 else -1)
	var inv := Vector2(1.0 / maxf(absf(dir.x), 0.00001), 1.0 / maxf(absf(dir.y), 0.00001))
	var next_edge := Vector2(
		(float(cell.x + (1 if dir.x > 0.0 else 0)) * TILE - from.x) * (1.0 if dir.x > 0.0 else -1.0),
		(float(cell.y + (1 if dir.y > 0.0 else 0)) * TILE - from.y) * (1.0 if dir.y > 0.0 else -1.0))
	var t_max := Vector2(next_edge.x * inv.x, next_edge.y * inv.y)
	var t_delta := inv * float(TILE)
	var t := 0.0
	while t < max_len:
		if t_max.x < t_max.y:
			t = t_max.x
			t_max.x += t_delta.x
			cell.x += step.x
		else:
			t = t_max.y
			t_max.y += t_delta.y
			cell.y += step.y
		if t >= max_len:
			break
		if blocks_sight_cell(cell):
			if _nside.has(cell):
				var off := cell_center(cell) - from
				var along := off.dot(dir)
				var dist := absf(off.x * dir.y - off.y * dir.x)
				if dist > _nside[cell] * 0.5 + 1.0:
					continue            # passes beside the trunk
				return maxf(0.0, along - _nside[cell] * 0.5)
			return t
	return max_len


## Ground speed under a point: 1.0, or less in water.
func speed_mult_at(p: Vector2) -> float:
	return world.speed_mult(world_to_cell(p)) if world != null else 1.0


func block_count() -> int:
	return _types.size()


func place_block(c: Vector2i, id: String) -> bool:
	if reserved.has(c) or _types.has(c) or _ntypes.has(c) or not defs.has(id):
		return false
	var body := StaticBody2D.new()
	body.collision_layer = LAYER_GATE if defs[id]["passable"] else LAYER_WALL
	body.collision_mask = 0
	body.position = cell_center(c)
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(TILE, TILE)
	shape.shape = rect
	body.add_child(shape)
	add_child(body)
	_bodies[c] = body
	_types[c] = id
	_hp[c] = defs[id]["hp"]
	queue_redraw()
	blocks_changed.emit()
	return true


## Removes the block and returns its id ("" if the cell was empty).
func remove_block(c: Vector2i) -> String:
	if not _types.has(c):
		return ""
	var id: String = _types[c]
	_bodies[c].queue_free()
	_bodies.erase(c)
	_types.erase(c)
	_hp.erase(c)
	queue_redraw()
	blocks_changed.emit()
	return id


## Removes every block (used when a new run starts).
func clear() -> void:
	for c in _bodies:
		_bodies[c].queue_free()
	_bodies.clear()
	_types.clear()
	_hp.clear()
	queue_redraw()
	blocks_changed.emit()


## Zombies call this. Destroys the block when its hp runs out.
func damage_block(c: Vector2i, amount: float) -> void:
	if is_permanent(c):
		return
	if _nhp.has(c):
		_nhp[c] -= amount
		if _nhp[c] <= 0.0:
			remove_natural(c)
		else:
			_redraw_chunk(c)
		return
	if not _hp.has(c):
		return
	_hp[c] -= amount
	if _hp[c] <= 0.0:
		remove_block(c)
	else:
		queue_redraw()


## Called at dawn: every surviving block is back to full hp.
## Clears a generated obstacle for good (zombies break them, or you pay to demolish).
func remove_natural(c: Vector2i, broken := true) -> void:
	if not _ntypes.has(c) or (broken and is_permanent(c)):
		return
	_nbodies[c].queue_free()
	_nbodies.erase(c)
	_ntypes.erase(c)
	_nhp.erase(c)
	_nmax.erase(c)
	_nside.erase(c)
	if broken:
		_broken[c] = true
	_redraw_chunk(c)
	blocks_changed.emit()


func _chunk_of(c: Vector2i) -> Vector2i:
	return Vector2i(floori(float(c.x) / CHUNK_CELLS), floori(float(c.y) / CHUNK_CELLS))


func _redraw_chunk(c: Vector2i) -> void:
	var k := _chunk_of(c)
	if _chunks.has(k):
		_chunks[k].queue_redraw()
		_chunks[k].canopy.queue_redraw()


## Keeps the generated obstacles loaded around `pos` and drops the far ones.
## `budget` is how many pieces may be built per call (all of them with force).
func update_chunks(pos: Vector2, force := false) -> void:
	if world == null:
		return
	var here := Vector2i((pos / (CHUNK_CELLS * TILE)).floor())
	if here == _chunk_key_loaded and not force:
		return
	var span := int(ceil(LOAD_RADIUS / (CHUNK_CELLS * TILE)))
	var want := {}
	for dx in range(-span, span + 1):
		for dy in range(-span, span + 1):
			if Vector2(dx, dy).length() <= span + 0.5:
				want[here + Vector2i(dx, dy)] = true
	for k in _chunks.keys():
		if not want.has(k):
			_unload_chunk(k)
	# Build at most a few pieces per frame while walking (all at once when forced),
	# nearest first, so crossing into a new area never causes one big hitch.
	var missing: Array = []
	for k in want:
		if not _chunks.has(k):
			missing.append(k)
	missing.sort_custom(func(a, b): return Vector2(a - here).length_squared() < Vector2(b - here).length_squared())
	var built := 0
	for k in missing:
		_load_chunk(k)
		built += 1
		if not force and built >= 3:
			break
	if built >= missing.size():
		_chunk_key_loaded = here


func _load_chunk(k: Vector2i) -> void:
	var node := NaturalChunk.new()
	node.grid = self
	node.z_index = 1
	add_child(node)
	node.canopy = Canopy.new()
	node.canopy.chunk = node
	node.canopy.grid = self
	node.canopy.z_index = 20          # over the player and zombies
	add_child(node.canopy)
	_chunks[k] = node
	for x in CHUNK_CELLS:
		for y in CHUNK_CELLS:
			var c := Vector2i(k.x * CHUNK_CELLS + x, k.y * CHUNK_CELLS + y)
			if _broken.has(c) or _types.has(c):
				continue
			var id: String = world.natural_at(c)
			if id == "" or not natural_defs.has(id):
				continue
			var body := StaticBody2D.new()
			body.collision_layer = LAYER_WALL
			body.collision_mask = 0
			body.position = cell_center(c)
			var side := TILE
			var hp_scale := 1.0
			if id == "tree":
				var tree: Dictionary = world.tree_at(c)
				var n: int = tree.get("size", 1)
				side = 12.0 if n == 1 else 26.0          # only the trunk blocks
				hp_scale = float(n)
				_nside[c] = side
			var shape := CollisionShape2D.new()
			var rect := RectangleShape2D.new()
			rect.size = Vector2(side, side)
			shape.shape = rect
			body.add_child(shape)
			add_child(body)
			_nbodies[c] = body
			_ntypes[c] = id
			_nhp[c] = natural_defs[id]["hp"] * hp_scale
			_nmax[c] = _nhp[c]
			node.cells.append(c)
	node.queue_redraw()


func _unload_chunk(k: Vector2i) -> void:
	var node: NaturalChunk = _chunks[k]
	for c in node.cells:
		if _nbodies.has(c):
			_nbodies[c].queue_free()
			_nbodies.erase(c)
			_ntypes.erase(c)
			_nhp.erase(c)
			_nmax.erase(c)
			_nside.erase(c)
	node.canopy.queue_free()
	node.queue_free()
	_chunks.erase(k)


## New run: forget the old world.
func clear_natural() -> void:
	for k in _chunks.keys():
		_unload_chunk(k)
	_broken.clear()
	_chunk_key_loaded = Vector2i(1 << 30, 1 << 30)


## Money to bring a damaged block back to full: half its build price scaled by the missing hp
## share, rounded up to a multiple of 5 (0 when it is undamaged or not a block of yours).
func repair_cost(c: Vector2i) -> int:
	if not _hp.has(c):
		return 0
	var def: Dictionary = defs[_types[c]]
	var missing: float = 1.0 - float(_hp[c]) / float(def["hp"])
	if missing <= 0.001:
		return 0
	var raw: float = float(def["cost"]) * Config.get_float("repair_cost_share", 0.5) * missing
	return maxi(5, int(ceil(raw / 5.0 - 0.0001)) * 5)


func repair(c: Vector2i) -> void:
	if _hp.has(c):
		_hp[c] = defs[_types[c]]["hp"]
		queue_redraw()


func reset_hp() -> void:
	for c in _hp:
		_hp[c] = defs[_types[c]]["hp"]
	queue_redraw()


## What the base looks like right now: cell -> block id.
func snapshot() -> Dictionary:
	return _types.duplicate()


## Brings back every block from a snapshot that is missing, at full hp,
## and heals the ones that survived.
func restore(snap: Dictionary) -> void:
	for c in snap:
		if not _types.has(c):
			place_block(c, snap[c])
	reset_hp()


## Pixel rectangle that contains every block (zero-size if there are none).
func block_bounds() -> Rect2:
	if _types.is_empty():
		return Rect2()
	var lo := Vector2i(1 << 30, 1 << 30)
	var hi := Vector2i(-(1 << 30), -(1 << 30))
	for c in _types:
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
	return Rect2(Vector2(lo) * TILE, Vector2(hi - lo + Vector2i.ONE) * TILE)


## True when a circle overlaps a block the player cannot walk through.
func circle_overlaps_solid(pos: Vector2, radius: float) -> bool:
	var c0 := world_to_cell(pos)
	for x in range(-1, 2):
		for y in range(-1, 2):
			var c := c0 + Vector2i(x, y)
			if _ntypes.has(c):
				pass
			elif not _types.has(c) or defs[_types[c]]["passable"]:
				continue
			var rect := Rect2(Vector2(c) * TILE, Vector2(TILE, TILE))
			var nearest := Vector2(
					clampf(pos.x, rect.position.x, rect.end.x),
					clampf(pos.y, rect.position.y, rect.end.y))
			if nearest.distance_to(pos) < radius:
				return true
	return false


## Nearest cell the player can stand in: empty, or a passable block.
func nearest_free_cell(from: Vector2i) -> Vector2i:
	if _is_free(from):
		return from
	for r in range(1, 40):
		var best := from
		var best_d := INF
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				if maxi(absi(x), absi(y)) != r:
					continue
				var c := from + Vector2i(x, y)
				if not _is_free(c):
					continue
				var d := Vector2(x, y).length()
				if d < best_d:
					best_d = d
					best = c
		if best_d < INF:
			return best
	return from


func _is_free(c: Vector2i) -> bool:
	if _ntypes.has(c):
		return false
	return not _types.has(c) or defs[_types[c]]["passable"]


func set_lines_visible(value: bool) -> void:
	_lines.visible = value


## Tells the grid lines which part of the world is on screen.
func set_view_rect(r: Rect2) -> void:
	var nx0 := floori(r.position.x / TILE)
	var nx1 := ceili(r.end.x / TILE)
	var ny0 := floori(r.position.y / TILE)
	var ny1 := ceili(r.end.y / TILE)
	if nx0 == _lines.x0 and nx1 == _lines.x1 and ny0 == _lines.y0 and ny1 == _lines.y1:
		return
	_lines.x0 = nx0
	_lines.x1 = nx1
	_lines.y0 = ny0
	_lines.y1 = ny1
	_lines.queue_redraw()


func _draw() -> void:
	for c in _types:
		var def: Dictionary = defs[_types[c]]
		var frac: float = _hp[c] / def["hp"]
		var r := Rect2(Vector2(c) * TILE, Vector2(TILE, TILE))
		var col: Color = def["color"].darkened((1.0 - frac) * 0.15)
		var bt := tex("block_" + str(_types[c]))
		if bt != null:
			draw_texture_rect(bt, r, false, Color.WHITE.darkened((1.0 - frac) * 0.15))
		elif def["passable"]:
			# Gates: see-through with diagonal stripes, so you can tell them apart.
			draw_rect(r, Color(col, 0.55))
			for i in range(1, 4):
				var o := i * 8.0
				draw_line(r.position + Vector2(o, 0), r.position + Vector2(0, o), col.lightened(0.25), 2.0)
			draw_rect(r.grow(-1.0), col.lightened(0.2), false, 2.0)
		else:
			draw_rect(r, col)
			draw_rect(r.grow(-1.0), Color(0, 0, 0, 0.65), false, 2.0)
		if frac < 0.999:
			draw_cracks(self, c, r, 1.0 - frac)


## Cracks start at the edges of the block and creep toward its middle as it takes
## damage. When they meet in the middle the block breaks, so they are its health bar.
func draw_cracks(item: CanvasItem, c: Vector2i, r: Rect2, damage: float) -> void:
	var center := r.get_center()
	var h := absi(hash(c))
	var count := 5
	for i in count:
		var ang := (float(i) / count) * TAU + float((h >> (i * 3)) & 7) * 0.12
		var start := center + Vector2.from_angle(ang) * TILE * 0.62
		start = Vector2(clampf(start.x, r.position.x, r.end.x), clampf(start.y, r.position.y, r.end.y))
		var pts := PackedVector2Array([start])
		var steps := 4
		var shown := clampf(damage * 1.05, 0.0, 1.0) * steps
		for k in range(1, steps + 1):
			var t := minf(float(k), shown) / steps
			var jitter := Vector2.from_angle(ang + PI * 0.5) * (float((h >> (k + i)) & 3) - 1.5) * 2.2 * (1.0 - t)
			pts.append(start.lerp(center, t) + jitter)
			if float(k) >= shown:
				break
		if pts.size() > 1:
			item.draw_polyline(pts, Color(0, 0, 0, 0.85), 2.6)
			item.draw_polyline(pts, Color(1, 1, 1, 0.18), 0.6)


var _tex_cache := {}


## A sprite from sprites/ (or a mod), cached; null when there is none so the vector look is used.
func tex(name: String) -> Texture2D:
	if not _tex_cache.has(name):
		_tex_cache[name] = Config.load_sprite(name + ".png", true)
	return _tex_cache[name]


## How each kind of obstacle looks.
func draw_natural_shape(item: CanvasItem, c: Vector2i, r: Rect2, def: Dictionary, _damage: float) -> void:
	var col: Color = def["color"]
	var h := absi(hash(c))
	var ctr := r.get_center()
	var shape := str(def.get("shape", "wall"))
	if shape != "tree":
		var t := tex("nat_%s_%d" % [shape, h % 3])
		if t != null:
			var tint := Color.WHITE
			var rect := r
			if shape == "wall":
				var cols: Array = def.get("colors", [])
				if not cols.is_empty():
					tint = Color.html(str(cols[h % cols.size()]))
			elif shape == "stalagmite":
				rect = Rect2(r.position + Vector2(-4, -10), r.size + Vector2(8, 10))
			elif shape == "rock":
				rect = r.grow(2.0)
			item.draw_texture_rect(t, rect, false, tint)
			return
	match str(def.get("shape", "wall")):
		"tree":
			var side: float = _nside.get(c, 12.0)
			var tr := side * 0.5 + 1.0
			item.draw_circle(ctr + Vector2(1.5, 2.0), tr + 1.0, Color(0, 0, 0, 0.3))
			item.draw_circle(ctr, tr, Color(0.13, 0.09, 0.05))
			item.draw_circle(ctr, tr - 1.8, Color(0.38, 0.25, 0.14))
			item.draw_circle(ctr + Vector2(-tr * 0.25, -tr * 0.25), tr * 0.45, Color(0.5, 0.35, 0.2))
			item.draw_arc(ctr, tr * 0.55, 0.3, 4.5, 10, Color(0.24, 0.15, 0.08), 1.0)
		"rock":
			var pts := PackedVector2Array()
			for i in 7:
				var a := TAU * float(i) / 7.0 + float((h >> i) & 3) * 0.1
				pts.append(ctr + Vector2.from_angle(a) * (13.0 + float((h >> (i + 3)) & 3)))
			item.draw_colored_polygon(pts, col)
			item.draw_polyline(pts + PackedVector2Array([pts[0]]), col.darkened(0.45), 2.0)
			item.draw_circle(ctr + Vector2(-4, -4), 4.0, col.lightened(0.2))
		"stalagmite":
			item.draw_circle(ctr + Vector2(2, 4), 15.0, Color(0, 0, 0, 0.28))
			var n := 2 + (h & 1)
			for i in n:
				var bx := ctr.x + (float(i) - float(n - 1) * 0.5) * 11.0 + float((h >> (i + 2)) & 3) - 1.5
				var base_y := ctr.y + 12.0 - float((h >> (i + 5)) & 3)
				var tall := 16.0 + float((h >> (i + 8)) & 7) * 1.6 + (6.0 if i == n / 2 else 0.0)
				var wd := 7.0 + float((h >> (i + 11)) & 3)
				var tri := PackedVector2Array([Vector2(bx - wd, base_y), Vector2(bx + wd, base_y), Vector2(bx + 1.0, base_y - tall)])
				item.draw_colored_polygon(tri, col.darkened(0.15))
				item.draw_colored_polygon(PackedVector2Array([Vector2(bx - wd * 0.3, base_y), Vector2(bx + wd, base_y), Vector2(bx + 1.0, base_y - tall)]), col.lightened(0.12))
				item.draw_polyline(tri + PackedVector2Array([tri[0]]), col.darkened(0.5), 1.5)
		"pit":
			var pit := PackedVector2Array()
			for i in 9:
				var a := TAU * float(i) / 9.0
				pit.append(ctr + Vector2.from_angle(a) * (14.5 + float((h >> i) & 3) * 1.4))
			item.draw_colored_polygon(pit, Color(0.02, 0.02, 0.03))
			var inner := PackedVector2Array()
			for p in pit:
				inner.append(ctr + (p - ctr) * 0.62 + Vector2(1.5, 2.0))
			item.draw_colored_polygon(inner, Color(0, 0, 0))
			item.draw_polyline(pit + PackedVector2Array([pit[0]]), Color(0.30, 0.28, 0.27), 2.0)
		"scrap":
			for i in 4:
				var o := Vector2(float((h >> (i * 4)) & 7) - 3.5, float((h >> (i * 4 + 2)) & 7) - 3.5) * 2.4
				var sz := Vector2(10.0 + float((h >> i) & 3) * 2.0, 6.0 + float((h >> (i + 2)) & 3))
				item.draw_rect(Rect2(ctr + o - sz * 0.5, sz), col.lightened(0.08 * float(i)).darkened(0.12))
			item.draw_line(ctr + Vector2(-12, 8), ctr + Vector2(9, -10), Color(0.2, 0.2, 0.22), 2.0)
		_:
			var cols: Array = def.get("colors", [])
			var wc: Color = col
			if not cols.is_empty():
				wc = Color.html(str(cols[h % cols.size()]))
			item.draw_rect(Rect2(r.position + Vector2(3, 4), r.size), Color(0, 0, 0, 0.35))      # shadow
			item.draw_rect(r, wc)
			item.draw_rect(r, Color(0.04, 0.04, 0.05), false, 2.0)
			item.draw_line(r.position + Vector2(2, 2), r.position + Vector2(r.size.x - 2, 2), wc.lightened(0.25), 2.0)
			item.draw_line(r.position + Vector2(0, r.size.y * 0.5), r.position + Vector2(r.size.x, r.size.y * 0.5), wc.darkened(0.3), 1.0)
			for i in 2:
				item.draw_rect(Rect2(r.position + Vector2(float((h >> (i * 3)) & 15) + 4.0, float((h >> (i * 3 + 1)) & 15) + 4.0), Vector2(4, 3)), wc.darkened(0.35))
