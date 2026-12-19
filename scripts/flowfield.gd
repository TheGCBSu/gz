extends RefCounted
## One map of "how long until a zombie reaches the player from here", shared by every zombie.
##
## Dijkstra outward from the player over the grid. Entering an open cell costs 1; entering a
## block costs 1 + the time to break it (in cells it could have walked meanwhile); holes cannot
## be entered. Every zombie then just steps to its cheapest neighbour: it walks around a
## maze when that is quicker and chews straight through when that is quicker. No guessing.
##
## It is rebuilt a little at a time (a few ms per frame, never a hitch) whenever the player
## changes cell or a block changes, and zombies keep using the last finished map meanwhile.
## Zombies break blocks at different speeds, so there is one map per "break speed" bucket
## (a power of two), made only when some zombie asks for it.

const Config = preload("res://scripts/config.gd")

const R := 40                       # the map covers 81 x 81 cells around the player
const W := R * 2 + 1
const MIN_REBUILD := 0.15           # seconds between rebuilds of one map
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

var grid: Node2D
var _maps := {}                     # bucket -> Map
var _version := 0                   # bumped whenever a block appears or breaks
var natural_mult := 2.5
var break_cap := 20.0
var break_mult := 2.0                # impatience: chewing feels this many times longer than it is
var _pc := Vector2i.ZERO            # the player's cell as of the last update
var water_share := 0.5
var _speed_cache := {}
var _cache_world: Object = null


class Map extends RefCounted:
	var bucket := 0
	var bf := 1.0                   # break factor this map uses
	var origin := Vector2i.ZERO     # cell at index 0 of the finished map
	var dist := PackedFloat32Array()
	var ready := false
	# build state
	var building := false
	var b_origin := Vector2i.ZERO
	var b_dist := PackedFloat32Array()
	var b_done := PackedByteArray()
	var heap_c := PackedFloat32Array()
	var heap_i := PackedInt32Array()
	var last_build := -10.0
	var last_used := 0.0
	var built_for := Vector2i(1 << 20, 1 << 20)
	var built_version := -1


func _init(g: Node2D) -> void:
	grid = g
	natural_mult = Config.get_float("zombie.natural_damage_mult", 2.5)
	break_mult = Config.get_float("zombie.break_cost_mult", 0.3)
	break_cap = Config.get_float("zombie.break_cost_cap", 20.0)
	water_share = Config.get_float("zombie.water_slow_share", 0.5)
	g.blocks_changed.connect(func(): _version += 1)


static func bucket_for(break_factor: float) -> int:
	return clampi(roundi(log(maxf(break_factor, 0.001)) / log(2.0)), -6, 6)


func _map(bucket: int) -> Map:
	if not _maps.has(bucket):
		var m := Map.new()
		m.bucket = bucket
		m.bf = pow(2.0, float(bucket))
		_maps[bucket] = m
	return _maps[bucket]


## Call every frame with the player's position and how many microseconds may be spent.
func update(player_pos: Vector2, budget_us: int) -> void:
	var pc: Vector2i = grid.world_to_cell(player_pos)
	_pc = pc
	var now := Time.get_ticks_msec() / 1000.0
	var t0 := Time.get_ticks_usec()
	for m in _maps.values():
		if now - m.last_used > 5.0:
			continue                              # nobody asked for this one lately
		if not m.building and (m.built_for != pc or m.built_version != _version) and now - m.last_build >= MIN_REBUILD:
			_start(m, pc, now)
		if m.building:
			var left := budget_us - (Time.get_ticks_usec() - t0)
			if left <= 0:
				return
			_run(m, left)


func _start(m: Map, pc: Vector2i, now: float) -> void:
	m.building = true
	m.built_for = pc
	m.built_version = _version
	m.last_build = now
	m.b_origin = pc - Vector2i(R, R)
	m.b_dist.resize(W * W)
	m.b_dist.fill(INF)
	m.b_done.resize(W * W)
	m.b_done.fill(0)
	m.heap_c.resize(0)
	m.heap_i.resize(0)
	var idx := R * W + R
	m.b_dist[idx] = 0.0
	_push(m, 0.0, idx)


func _run(m: Map, budget_us: int) -> void:
	var t0 := Time.get_ticks_usec()
	var steps := 0
	while m.heap_c.size() > 0:
		steps += 1
		if steps % 24 == 0 and Time.get_ticks_usec() - t0 > budget_us:
			return
		var cost: float = m.heap_c[0]
		var idx: int = m.heap_i[0]
		_pop(m)
		if m.b_done[idx] == 1 or cost > m.b_dist[idx]:
			continue
		m.b_done[idx] = 1
		var x := idx % W
		var y := idx / W
		var cell := m.b_origin + Vector2i(x, y)
		var step := _enter_cost(cell, m.bf)
		if step < 0.0:
			continue                              # a hole: nothing is reached through it
		for d in DIRS:
			var nx := x + d.x
			var ny := y + d.y
			if nx < 0 or ny < 0 or nx >= W or ny >= W:
				continue
			var ni := ny * W + nx
			var nc := cost + step
			if nc < m.b_dist[ni]:
				m.b_dist[ni] = nc
				_push(m, nc, ni)
	# finished: swap in
	m.dist = m.b_dist.duplicate()
	m.origin = m.b_origin
	m.ready = true
	m.building = false


## What it costs a zombie to step INTO this cell. -1 = never.
func _enter_cost(c: Vector2i, bf: float) -> float:
	if grid.is_permanent(c):
		return -1.0
	var cost := 1.0
	if grid.has_block(c):
		var hp: float = grid.block_hp(c)
		if grid.is_natural(c):
			hp /= natural_mult
		cost += minf(hp * bf * break_mult, break_cap)     # zombies are impatient: a block never feels worth more than this many steps
	var sp := _speed(c)
	if sp < 1.0:
		cost /= 1.0 - (1.0 - sp) * water_share
	return cost


## Ground speed of a cell (water is slow). The ground never changes, so it is remembered.
func _speed(c: Vector2i) -> float:
	if grid.world != _cache_world:
		_cache_world = grid.world
		_speed_cache.clear()
	if _speed_cache.has(c):
		return _speed_cache[c]
	var v: float = grid.speed_mult_at(grid.cell_center(c))
	_speed_cache[c] = v
	return v


## The cells a zombie standing on `from` should walk, first step first (up to max_len).
## Empty when the map does not cover it (the caller falls back to its own planning).
func path(from: Vector2i, break_factor: float, max_len: int) -> Array[Vector2i]:
	var m := _map(bucket_for(break_factor))
	m.last_used = Time.get_ticks_msec() / 1000.0
	var out: Array[Vector2i] = []
	if not m.ready:
		return out
	var built := m.origin + Vector2i(R, R)
	if absi(built.x - _pc.x) > 6 or absi(built.y - _pc.y) > 6:
		return out                  # the player jumped (or ran far) since this map was made: it would point to the old spot
	var cur := from
	for i in max_len:
		var x := cur.x - m.origin.x
		var y := cur.y - m.origin.y
		if x < 0 or y < 0 or x >= W or y >= W:
			break
		var here: float = m.dist[y * W + x]
		if here == INF:
			break
		if here < 1.0:
			break
		var best := cur
		var best_d := INF
		for d in DIRS:
			var nx := x + d.x
			var ny := y + d.y
			if nx < 0 or ny < 0 or nx >= W or ny >= W:
				continue
			var nd: float = m.dist[ny * W + nx]
			if nd == INF:
				continue
			var ec := _enter_cost(cur + d, m.bf)     # the map holds the way on from that cell; stepping into it costs extra
			if ec < 0.0:
				continue
			if nd >= here:
				continue                         # must lead downhill on the map
			nd += ec
			if nd < best_d:
				best_d = nd
				best = cur + d
		if best == cur:
			break
		out.append(best)
		cur = best
	return out


## Walking cost from `cell` to the player on the standard map (INF if unknown / unreachable).
func cost_at(cell: Vector2i) -> float:
	var m := _map(0)
	m.last_used = Time.get_ticks_msec() / 1000.0
	if not m.ready:
		return INF
	var x := cell.x - m.origin.x
	var y := cell.y - m.origin.y
	if x < 0 or y < 0 or x >= W or y >= W:
		return INF
	return m.dist[y * W + x]


func _push(m: Map, c: float, i: int) -> void:
	m.heap_c.append(c)
	m.heap_i.append(i)
	var k := m.heap_c.size() - 1
	while k > 0:
		var p := (k - 1) >> 1
		if m.heap_c[p] <= m.heap_c[k]:
			break
		var tc := m.heap_c[p]
		m.heap_c[p] = m.heap_c[k]
		m.heap_c[k] = tc
		var ti := m.heap_i[p]
		m.heap_i[p] = m.heap_i[k]
		m.heap_i[k] = ti
		k = p


func _pop(m: Map) -> void:
	var last := m.heap_c.size() - 1
	m.heap_c[0] = m.heap_c[last]
	m.heap_i[0] = m.heap_i[last]
	m.heap_c.resize(last)
	m.heap_i.resize(last)
	var n := last
	var i := 0
	while true:
		var l := 2 * i + 1
		var r := l + 1
		var s := i
		if l < n and m.heap_c[l] < m.heap_c[s]:
			s = l
		if r < n and m.heap_c[r] < m.heap_c[s]:
			s = r
		if s == i:
			break
		var tc := m.heap_c[s]
		m.heap_c[s] = m.heap_c[i]
		m.heap_c[i] = tc
		var ti := m.heap_i[s]
		m.heap_i[s] = m.heap_i[i]
		m.heap_i[i] = ti
		i = s
