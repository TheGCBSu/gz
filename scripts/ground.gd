extends Node2D
## The ground. Each floor type is a 64x64 picture (sprites/tile_<type>.png, 4 variants).
## The world is cut into chunks of 8x8 cells; a chunk is painted ONCE into one picture
## when it comes within the screen plus 2 tiles, and dropped when it leaves, so moving
## costs almost nothing. Where a floor with a higher priority touches a lower one, it
## spills over the edge with a soft, wobbly border (grass over dirt, land over water).

const Config = preload("res://scripts/config.gd")

const CELL := 32.0
const CELLS := 8                       # cells per chunk side
const TEX := 64                        # pixels per cell in the painted picture
const CHUNK := CELL * CELLS            # 256 world px
const MARGIN := 64.0                   # 2 tiles beyond the screen
const BUDGET := 2                      # chunks painted per frame while moving

# The old look, used only when there is no generated world (null world).
const BASE := Color(0.30, 0.22, 0.15)
const DIRT := [Color(0.33, 0.24, 0.16), Color(0.27, 0.20, 0.14), Color(0.35, 0.26, 0.18)]
const GRASS := [Color(0.22, 0.31, 0.16), Color(0.25, 0.34, 0.17), Color(0.20, 0.28, 0.15)]

var follow: Node2D = null              # whatever the camera follows
var world_seed := 1337
var world: RefCounted                  # scripts/world.gd
var _drawn_chunk := Vector2i(1 << 30, 1 << 30)    # old-look bookkeeping

var _chunks := {}                      # Vector2i -> Sprite2D
var _tiles := {}                       # floor id -> Array of 64x64 Images (variants)
var _masks := {}                       # "n","e","s","w","ne","se","sw","nw" -> Image
var _terrain := {}
var _flat := {}                        # floor id -> Color when there is no picture
var _ready_done := false


func _ready() -> void:
	z_index = -100
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


func reset() -> void:
	for k in _chunks.keys():
		_chunks[k].queue_free()
	_chunks.clear()
	_drawn_chunk = Vector2i(1 << 30, 1 << 30)
	_tiles.clear()
	_ready_done = false
	queue_redraw()


func _prepare() -> void:
	_ready_done = true
	var data: Dictionary = Config.data("maps.json")
	_terrain = data.get("terrain", {})
	var floors: Dictionary = data.get("floors", {})
	for id in floors:
		_flat[id] = Color.html(str(floors[id][0]))
	if _masks.is_empty():
		_build_masks()


func _tile_images(id: String) -> Array:
	if _tiles.has(id):
		return _tiles[id]
	var out: Array = []
	var tex: Texture2D = Config.load_sprite("tile_%s.png" % id)
	if tex != null:
		var strip := tex.get_image()
		strip.convert(Image.FORMAT_RGBA8)
		var n := maxi(1, strip.get_width() / TEX)
		for v in n:
			out.append(strip.get_region(Rect2i(v * TEX, 0, TEX, strip.get_height() if strip.get_height() == TEX else TEX)))
	_tiles[id] = out
	return out


func _process(_delta: float) -> void:
	if follow == null:
		return
	if world == null:
		var c := Vector2i((follow.global_position / CHUNK).floor())
		if c != _drawn_chunk:
			_drawn_chunk = c
			queue_redraw()
		return
	if not _ready_done:
		_prepare()
	_update_chunks(false)


## Loads the chunks that touch the screen (plus 2 tiles), drops the ones beyond.
func _update_chunks(force: bool) -> void:
	var half := get_viewport_rect().size * 0.5 + Vector2(MARGIN, MARGIN)
	var centre := follow.global_position
	var lo := Vector2i(((centre - half) / CHUNK).floor())
	var hi := Vector2i(((centre + half) / CHUNK).floor())
	for k in _chunks.keys():
		if k.x < lo.x - 1 or k.x > hi.x + 1 or k.y < lo.y - 1 or k.y > hi.y + 1:
			_chunks[k].queue_free()
			_chunks.erase(k)
	var missing: Array = []
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			var k := Vector2i(x, y)
			if not _chunks.has(k):
				missing.append(k)
	missing.sort_custom(func(a, b): return (Vector2(a) * CHUNK + Vector2(CHUNK, CHUNK) * 0.5).distance_squared_to(centre) < (Vector2(b) * CHUNK + Vector2(CHUNK, CHUNK) * 0.5).distance_squared_to(centre))
	var n := 0
	for k in missing:
		_bake(k)
		n += 1
		if not force and n >= BUDGET:
			break


func load_all_now() -> void:
	if world == null or follow == null:
		return
	if not _ready_done:
		_prepare()
	_update_chunks(true)


func _floor_id(c: Vector2i) -> String:
	var id: String = world.floor_at(c)
	if id == "road_line":
		return "road_line_v" if world.road_line_vertical(c) else "road_line_h"
	return id


func _blends(id: String) -> bool:
	return _terrain.get(id, {}).get("blend", false)


func _priority(id: String) -> int:
	return int(_terrain.get(id, {}).get("priority", 0))


## Paints one chunk into a single picture and shows it as a sprite.
func _bake(k: Vector2i) -> void:
	var size := CELLS * TEX
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var base := Vector2i(k.x * CELLS, k.y * CELLS)
	# floor ids for the chunk and a one-cell border (so edges blend across chunks)
	var ids := {}
	for x in range(-1, CELLS + 1):
		for y in range(-1, CELLS + 1):
			ids[Vector2i(x, y)] = _floor_id(base + Vector2i(x, y))
	var dirs := {"n": Vector2i(0, -1), "e": Vector2i(1, 0), "s": Vector2i(0, 1), "w": Vector2i(-1, 0)}
	var corners := {"ne": [Vector2i(1, -1), "n", "e"], "se": [Vector2i(1, 1), "s", "e"],
			"sw": [Vector2i(-1, 1), "s", "w"], "nw": [Vector2i(-1, -1), "n", "w"]}
	for x in CELLS:
		for y in CELLS:
			var l := Vector2i(x, y)
			var cell := base + l
			var id: String = ids[l]
			var v := int(world.hash01(cell, 201) * 4.0)
			var dst := Vector2i(x * TEX, y * TEX)
			_paint(img, id, v, dst)
			if not _blends(id):
				continue
			var mine := _priority(id)
			for d in dirs:
				var nid: String = ids[l + dirs[d]]
				if nid != id and _blends(nid) and _priority(nid) > mine:
					_overlay(img, nid, v, _masks[d], dst)
			for cname in corners:
				var info: Array = corners[cname]
				var nid2: String = ids[l + info[0]]
				if nid2 == id or not _blends(nid2) or _priority(nid2) <= mine:
					continue
				# skip if an edge overlay of the same neighbour already covers this corner
				if ids[l + dirs[info[1]]] == nid2 or ids[l + dirs[info[2]]] == nid2:
					continue
				_overlay(img, nid2, v, _masks[cname], dst)
	var sprite := Sprite2D.new()
	sprite.texture = ImageTexture.create_from_image(img)
	sprite.centered = false
	sprite.position = Vector2(k) * CHUNK
	sprite.scale = Vector2(CELL / TEX, CELL / TEX) * 1.002      # a hair larger: no seams between chunks
	add_child(sprite)
	_chunks[k] = sprite


func _paint(img: Image, id: String, v: int, dst: Vector2i) -> void:
	var tiles := _tile_images(id)
	if tiles.is_empty():
		img.fill_rect(Rect2i(dst, Vector2i(TEX, TEX)), _flat.get(id, Color(0.3, 0.3, 0.3)))
	else:
		img.blit_rect(tiles[v % tiles.size()], Rect2i(0, 0, TEX, TEX), dst)


func _overlay(img: Image, id: String, v: int, mask: Image, dst: Vector2i) -> void:
	var tiles := _tile_images(id)
	if tiles.is_empty():
		return
	img.blend_rect_mask(tiles[(v + 1) % tiles.size()], mask, Rect2i(0, 0, TEX, TEX), dst)


# ----------------------------------------------------------------- edge masks
# Soft, ragged borders. The wobble uses whole numbers of waves per tile, so the
# border runs on unbroken from one tile into the next.

func _wob(t: float, seed_: float) -> float:
	return sin(TAU * (2.0 * t / TEX) + seed_) * 5.0 + sin(TAU * (5.0 * t / TEX) + seed_ * 2.3) * 2.5 \
			+ sin(TAU * (9.0 * t / TEX) + seed_ * 0.7) * 1.2


func _build_masks() -> void:
	var depth := 15.0
	for name in ["n", "e", "s", "w"]:
		var m := Image.create(TEX, TEX, false, Image.FORMAT_RGBA8)
		for y in TEX:
			for x in TEX:
				var d: float
				var along: float
				match name:
					"n": d = y; along = x
					"s": d = TEX - 1 - y; along = x
					"w": d = x; along = y
					_: d = TEX - 1 - x; along = y
				var edge := depth + _wob(along, 1.0) + _grain(x, y) * 3.0
				m.set_pixel(x, y, Color(1, 1, 1, clampf((edge - d) / 5.0, 0.0, 1.0)))
		_masks[name] = m
	for name in ["ne", "se", "sw", "nw"]:
		var m2 := Image.create(TEX, TEX, false, Image.FORMAT_RGBA8)
		var cx := float(TEX - 1) if name.contains("e") else 0.0
		var cy := float(TEX - 1) if name.contains("s") else 0.0
		for y in TEX:
			for x in TEX:
				var d := Vector2(x, y).distance_to(Vector2(cx, cy))
				var ang := atan2(y - cy, x - cx)
				var edge := depth * 0.95 + sin(ang * 6.0 + 1.0) * 2.2 + _grain(x, y) * 3.0
				m2.set_pixel(x, y, Color(1, 1, 1, clampf((edge - d) / 5.0, 0.0, 1.0)))
		_masks[name] = m2


func _grain(x: int, y: int) -> float:
	return sin(x * 1.7 + y * 0.9) * 0.5 + sin(x * 0.6 - y * 2.1) * 0.5


# ------------------------------------------------------------ old look (no world)

func _draw() -> void:
	if follow == null or world != null:
		return
	var half := get_viewport_rect().size * 0.5 + Vector2(CHUNK, CHUNK) * 1.5
	var from := Vector2i(((follow.global_position - half) / CHUNK).floor())
	var to := Vector2i(((follow.global_position + half) / CHUNK).floor())
	draw_rect(Rect2(Vector2(from) * CHUNK, Vector2(to - from + Vector2i.ONE) * CHUNK), BASE)
	for cy in range(from.y, to.y + 1):
		for cx in range(from.x, to.x + 1):
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(Vector3i(cx, cy, world_seed))
			for i in 14:
				var p := Vector2(cx, cy) * CHUNK + Vector2(rng.randf(), rng.randf()) * CHUNK
				var col: Color = DIRT[rng.randi() % 3] if rng.randf() < 0.5 else GRASS[rng.randi() % 3]
				draw_circle(p, rng.randf_range(24.0, 70.0), col)
