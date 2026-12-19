extends RefCounted
## The generated world. Everything is a pure function of (seed, cell), so the world
## is endless and the same seed always gives the same map. Settings come from
## data/maps.json. Nothing here touches the scene: the grid asks `natural_at` for the
## obstacle in a cell and the ground asks `floor_at` for what the floor looks like.

const Config = preload("res://scripts/config.gd")

var seed_value := 1
var map_id := "wilds"
var map: Dictionary = {}
var kind := "scatter"
var clear_radius := 8
var vision_mult := 1.0
var water_slow := 0.5

var _a := FastNoiseLite.new()      # large shapes (forest density, cave rock)
var _b := FastNoiseLite.new()      # a second field (paths, water)
var _c := FastNoiseLite.new()      # tunnels


func _init(id := "wilds", seed_in := 1) -> void:
	var maps: Dictionary = Config.data("maps.json").get("maps", {})
	if not maps.has(id):
		id = str(Config.data("maps.json").get("default", "wilds"))
	map_id = id
	map = maps.get(id, {})
	kind = str(map.get("kind", "scatter"))
	seed_value = seed_in
	clear_radius = int(map.get("clear_radius", 8))
	vision_mult = float(map.get("vision_mult", 1.0))
	water_slow = float(map.get("water_slow", 0.5))
	for n in [_a, _b, _c]:
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.fractal_octaves = 3
	_a.seed = seed_in
	_b.seed = seed_in * 31 + 7
	_c.seed = seed_in * 17 + 3
	_a.frequency = 0.07
	_b.frequency = 0.045
	_c.frequency = 0.05


static func map_ids(include_hidden := false) -> Array:
	var out := []
	var maps: Dictionary = Config.data("maps.json").get("maps", {})
	for id in maps:
		if include_hidden or not maps[id].get("hidden", false):
			out.append(id)
	return out


## 0..1, the same every time for a cell and a salt.
func hash01(c: Vector2i, salt := 0) -> float:
	var h := hash(Vector3i(c.x, c.y, seed_value * 7919 + salt))
	return float(absi(h) % 100000) / 100000.0


func is_clear(c: Vector2i) -> bool:
	return Vector2(c).length() <= float(clear_radius)


## The obstacle that stands in this cell: a natural block id, or "".
func natural_at(c: Vector2i) -> String:
	if is_clear(c):
		return ""
	match kind:
		"scatter": return _scatter(c)
		"city": return _city(c)
		"forest": return _forest(c)
		"caves": return _caves(c)
	return ""


## What the floor looks like and does: a key of "floors" in maps.json.
func floor_at(c: Vector2i) -> String:
	match kind:
		"city": return _city_floor(c)
		"forest": return _forest_floor(c)
		"caves": return _cave_floor(c)
	return "dirt" if _a.get_noise_2d(c.x * 0.5, c.y * 0.5) < -0.12 else "grass"


func is_water(c: Vector2i) -> bool:
	return kind == "caves" and not is_clear(c) and _cave_floor(c) == "water"


## Speed multiplier of the ground under a point (water slows).
func speed_mult(c: Vector2i) -> float:
	return 1.0 - water_slow if is_water(c) else 1.0


# ----------------------------------------------------------------- scatter

func _scatter(c: Vector2i) -> String:
	if map.has("tree_region_cells") and not tree_at(c).is_empty():
		return "tree"
	var r := hash01(c, 1)
	var acc := 0.0
	var blocks: Dictionary = map.get("blocks", {})
	for id in blocks:
		if id == "tree" and map.has("tree_region_cells"):
			continue            # trees are placed by region, not by chance per cell
		acc += float(blocks[id])
		if r < acc:
			return id
	return ""


# -------------------------------------------------------------------- city
# Streets on a regular grid (road with a pavement on each side), and in every city
# block maybe a ruined building: a rectangle of wall with gaps, scrap inside.

func _city_cell(c: Vector2i) -> Dictionary:
	var block := int(map.get("block_cells", 14))
	var road := int(map.get("road_cells", 4))
	var period := block + road
	return {"lx": posmod(c.x, period), "ly": posmod(c.y, period),
			"bx": floori(float(c.x) / period), "by": floori(float(c.y) / period),
			"road": road, "period": period}


func _building(bx: int, by: int, road: int, period: int) -> Dictionary:
	var cc := Vector2i(bx, by)
	if hash01(cc, 11) > float(map.get("building_chance", 0.85)):
		return {}
	var lot := period - road
	var w := 6 + int(hash01(cc, 12) * float(lot - 8))
	var h := 6 + int(hash01(cc, 13) * float(lot - 8))
	var x0 := road + 1 + int(hash01(cc, 14) * float(lot - 2 - w + 1))
	var y0 := road + 1 + int(hash01(cc, 15) * float(lot - 2 - h + 1))
	return {"x0": x0, "y0": y0, "x1": x0 + w - 1, "y1": y0 + h - 1}


func _city(c: Vector2i) -> String:
	var d := _city_cell(c)
	var road: int = d["road"]
	if d["lx"] < road or d["ly"] < road:
		return "scrap" if hash01(c, 3) < float(map.get("street_scrap", 0.012)) and d["lx"] != 0 and d["ly"] != 0 else ""
	var b := _building(d["bx"], d["by"], road, d["period"])
	if b.is_empty():
		return "scrap" if hash01(c, 4) < float(map.get("interior_scrap", 0.05)) * 0.4 else ""
	var lx: int = d["lx"]
	var ly: int = d["ly"]
	var inside: bool = lx >= b["x0"] and lx <= b["x1"] and ly >= b["y0"] and ly <= b["y1"]
	if not inside:
		return ""
	var edge: bool = lx == b["x0"] or lx == b["x1"] or ly == b["y0"] or ly == b["y1"]
	if edge:
		# One door per building (on a side picked from the building), the rest of the wall has gaps.
		var door := Vector2i(int(b["x0"] + (b["x1"] - b["x0"]) * 0.5), int(b["y1"]))
		if absi(lx - door.x) <= 0 and ly == door.y:
			return ""
		if hash01(c, 5) < float(map.get("wall_gap_chance", 0.1)):
			return ""
		return "ruin_wall"
	return "scrap" if hash01(c, 6) < float(map.get("interior_scrap", 0.05)) else ""


## True for a lane-line cell on a street that runs up and down (so the dash is vertical).
func road_line_vertical(c: Vector2i) -> bool:
	var d := _city_cell(c)
	return d["lx"] < d["road"] and d["ly"] >= d["road"]


func _city_floor(c: Vector2i) -> String:
	var d := _city_cell(c)
	if d["lx"] >= d["road"] and d["ly"] >= d["road"]:
		var b := _building(d["bx"], d["by"], d["road"], d["period"])
		if not b.is_empty() and d["lx"] >= b["x0"] and d["lx"] <= b["x1"] and d["ly"] >= b["y0"] and d["ly"] <= b["y1"]:
			return "ruin_floor"
	var road: int = d["road"]
	var lx: int = d["lx"]
	var ly: int = d["ly"]
	if lx < road or ly < road:
		# pavement on the outer cell of each street side, a dashed line down the middle
		var along_x := ly >= road        # a vertical street (runs along y) when only lx is in the road
		if lx < road and ly >= road:
			if lx == 0 or lx == road - 1:
				return "sidewalk"
			return "road_line" if (lx == road / 2 and ly % 4 < 2) else "road"
		if ly < road and lx >= road:
			if ly == 0 or ly == road - 1:
				return "sidewalk"
			return "road_line" if (ly == road / 2 and lx % 4 < 2) else "road"
		return "road"      # crossing
	return "lot"


# ------------------------------------------------------------------ forest

func _forest_path(c: Vector2i) -> bool:
	return absf(_b.get_noise_2d(c.x, c.y)) < float(map.get("path_width", 0.07))


## Trees are placed per region (a square of tree_region_cells): at most one tree in each,
## with 1-4 trunk tiles near the region's top-left, so two trees never touch and the
## gaps look natural. Denser areas of the noise fill more regions.
func _tree_in_region(r: Vector2i, rc: int) -> Dictionary:
	var centre := Vector2i(r.x * rc + rc / 2, r.y * rc + rc / 2)
	var n := (_a.get_noise_2d(centre.x, centre.y) + 1.0) * 0.5
	var p := lerpf(float(map.get("tree_min", 0.2)), float(map.get("tree_max", 0.95)), smoothstep(0.25, 0.65, n))
	if hash01(r, 21) > p:
		return {}
	var size := 1 + int(hash01(r, 22) * 4.0)          # 1..4 trunk tiles
	var ax := r.x * rc + int(hash01(r, 23) * float(maxi(1, rc - 2)))
	var ay := r.y * rc + int(hash01(r, 24) * float(maxi(1, rc - 2)))
	var cells: Array = [Vector2i(ax, ay)]
	if size >= 2:
		cells.append(Vector2i(ax + 1, ay))
	if size >= 3:
		cells.append(Vector2i(ax, ay + 1))
	if size >= 4:
		cells.append(Vector2i(ax + 1, ay + 1))
	for cc in cells:                                   # no trunk on a path
		if kind == "forest" and _forest_path(cc):
			return {}
	return {"size": size, "cells": cells}


## The tree that has a trunk tile in this cell: {size, cells}, or {} if none.
func tree_at(c: Vector2i) -> Dictionary:
	var rc := int(map.get("tree_region_cells", 6))
	var r := Vector2i(floori(float(c.x) / rc), floori(float(c.y) / rc))
	var t := _tree_in_region(r, rc)
	if not t.is_empty() and c in t["cells"]:
		return t
	return {}


func _forest(c: Vector2i) -> String:
	if _forest_path(c):
		return ""
	if not tree_at(c).is_empty():
		return "tree"
	if hash01(c, 7) > 1.0 - float(map.get("rock_chance", 0.004)):
		return "rock"
	return ""


func _forest_floor(c: Vector2i) -> String:
	if _forest_path(c):
		return "forest_path"
	return "forest_grass"


# ------------------------------------------------------------------- caves

func _cave_open(c: Vector2i) -> bool:
	var rock := _a.get_noise_2d(c.x, c.y)
	if rock < float(map.get("stone_threshold", 0.08)):
		return true
	return absf(_c.get_noise_2d(c.x, c.y)) < float(map.get("tunnel_width", 0.07))


func _caves(c: Vector2i) -> String:
	if _cave_open(c):
		if _cave_floor(c) == "water":
			return ""
		if _pit_at(c):
			return "pit"
		var r := hash01(c, 8)
		if r < float(map.get("scrap_chance", 0.012)):
			return "scrap"
		if hash01(c, 9) < float(map.get("loose_rock_chance", 0.0)):
			return _rock_kind(c)
		return ""
	return _rock_kind(c)


## Rock or stalagmite: the same seed always puts the same one in the same place.
func _rock_kind(c: Vector2i) -> String:
	return "stalagmite" if hash01(c, 10) < float(map.get("stalagmite_share", 0.0)) else "rock"


## Natural holes: blobs where a slow noise is high, ragged at the edges by a per-cell hash.
func _pit_at(c: Vector2i) -> bool:
	var t := float(map.get("pit_threshold", 2.0))
	var n := _b.get_noise_2d(c.x * 2.3 + 900.0, c.y * 2.3 - 400.0)
	return n > t and hash01(c, 15) < 0.8


func _cave_floor(c: Vector2i) -> String:
	if is_clear(c) or not _cave_open(c):
		return "cave"
	if _b.get_noise_2d(c.x, c.y) > float(map.get("water_threshold", 0.38)):
		return "water"
	return "cave"
