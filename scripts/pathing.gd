extends RefCounted
## Short-sighted pathfinding for ONE zombie. It only knows the cells within
## `radius` of itself (its vision stat), so it cannot see a gap further away.
##
## Inside that window it runs Dijkstra over the four-way grid:
##   walking into an empty cell costs 1
##   walking into a block costs 1 + the time it takes to break it, converted to
##   "cells it could have walked in that time"
## Then it picks, among the cells that bring it closer to the player, the one
## with the lowest (cost to get there + distance still left).
##
## Result: it takes a gap it can see when that is cheaper than breaking a wall,
## and breaks the weakest wall in front of it when it cannot see a way round.

const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const MIN_PROGRESS := 0.75     # a goal cell must be this many cells closer than now


## Returns the cells to walk, first step first. Empty when there is nowhere
## sensible to go (for example when already next to the player).
## dps = damage * attacks per second, speed_cells = cells walked per second.
static func plan(grid: Node2D, start: Vector2i, player_pos: Vector2, radius: int,
		dps: float, speed_cells: float) -> Array[Vector2i]:
	var tile := float(grid.TILE)
	var player_cell := player_pos / tile
	var start_dist := (Vector2(start) + Vector2(0.5, 0.5)).distance_to(player_cell)
	var break_factor := speed_cells / maxf(dps, 0.001)

	var dist := {start: 0.0}
	var parent := {}
	var heap_cost: Array[float] = [0.0]
	var heap_cell: Array[Vector2i] = [start]

	while not heap_cost.is_empty():
		var cost: float = heap_cost[0]
		var cell: Vector2i = heap_cell[0]
		_pop(heap_cost, heap_cell)
		if cost > dist[cell]:
			continue
		for d in DIRS:
			var next: Vector2i = cell + d
			if absi(next.x - start.x) > radius or absi(next.y - start.y) > radius:
				continue
			var step := 1.0
			if grid.is_permanent(next):
				continue                   # a hole: no way through, no chewing
			if grid.has_block(next):
				step += grid.block_hp(next) * break_factor
			var next_cost := cost + step
			if not dist.has(next) or next_cost < dist[next]:
				dist[next] = next_cost
				parent[next] = cell
				_push(heap_cost, heap_cell, next_cost, next)

	var best := start
	var best_score := INF
	for cell in dist:
		if cell == start:
			continue
		var remaining := (Vector2(cell) + Vector2(0.5, 0.5)).distance_to(player_cell)
		var progress := start_dist - remaining
		if progress < MIN_PROGRESS:
			continue
		# Cheapest way there plus what is left to walk. The tiny progress bonus
		# makes it prefer the furthest of equally cheap cells.
		var score: float = dist[cell] + remaining - 0.01 * progress
		if score < best_score:
			best_score = score
			best = cell

	var path: Array[Vector2i] = []
	if best == start:
		return path
	var at := best
	while at != start:
		path.push_front(at)
		at = parent[at]
	return path


static func _push(hc: Array[float], hn: Array[Vector2i], c: float, n: Vector2i) -> void:
	hc.append(c)
	hn.append(n)
	var i := hc.size() - 1
	while i > 0:
		var p := (i - 1) >> 1
		if hc[p] <= hc[i]:
			break
		var tc := hc[p]
		hc[p] = hc[i]
		hc[i] = tc
		var tn := hn[p]
		hn[p] = hn[i]
		hn[i] = tn
		i = p


## Removes the root (the caller reads it first).
static func _pop(hc: Array[float], hn: Array[Vector2i]) -> void:
	var last := hc.size() - 1
	hc[0] = hc[last]
	hn[0] = hn[last]
	hc.remove_at(last)
	hn.remove_at(last)
	var n := hc.size()
	var i := 0
	while true:
		var l := 2 * i + 1
		var r := l + 1
		var m := i
		if l < n and hc[l] < hc[m]:
			m = l
		if r < n and hc[r] < hc[m]:
			m = r
		if m == i:
			break
		var tc := hc[m]
		hc[m] = hc[i]
		hc[i] = tc
		var tn := hn[m]
		hn[m] = hn[i]
		hn[i] = tn
		i = m
