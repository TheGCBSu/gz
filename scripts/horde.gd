extends Node2D
const SessionScript = preload("res://scripts/session.gd")
## Spawns and tracks the zombies of one night.
## Count comes from data/scaling.json (start_count, per_night, growth_exponent, max_count).
## Zombies appear on a ring around the base, spread over horde.spawn_seconds.

const ZombieScript = preload("res://scripts/zombie.gd")
const ZombieStats = preload("res://scripts/zombie_stats.gd")
const Config = preload("res://scripts/config.gd")
const FlowField = preload("res://scripts/flowfield.gd")

signal zombie_killed(reward: int)
signal zombie_sighted(kind: String)       # the first time this kind was seen (almanac)
signal cleared

var grid: Node2D
var player: Node2D

var _zombies: Array = []
var night := 0
var _leader_tick := 0
var _queue: Array = []        # zombies that have not entered the world yet: stats only, no sprite
var _records: Array = []      # released but off-screen: {stats, pos}. Walk toward the player as data, no node
var _rec_tick := 0
var money_mult := 1.0          # boss nights double what zombies drop
var boss := false
var field: RefCounted         # shared route map toward the player (flowfield.gd)
var fog: Node                 # the fog layer: gives each zombie its own sight radius (the lobe)
var core_placed := false         # set by main: is there a core on the map?
var core_node: Node2D            # the 2x2 crystal (core.gd), null while carried
var core_pos := Vector2.ZERO
var core_field: RefCounted       # second route map, centred on the core
var fog_radius := INF         # zombies farther than this from the player are hidden
var _spawn_timer := 0.0
var _spawn_interval := 0.5
var endless := false          # sandbox: the night never ends by itself
var _points := 0
var _sep_tick := 0
var _fog_tick := 0
var _active := false
var _rng := RandomNumberGenerator.new()


## Zombies on a night. Normal growth, except after a horde night: the next night starts
## from half of that horde's size (without its money bonuses) and grows from there.
static func count_for_night(night: int) -> int:
	var cap := int(Config.scaling("horde.max_count", 150))
	var per := float(Config.scaling("horde.per_night", 2))
	var grow := float(Config.scaling("horde.growth_exponent", 1.0))
	var mult := int(Config.scaling("boss.zombie_multiplier", 5))
	var carry := 0.0           # floor handed down by the last horde night
	var carry_night := 0
	var normal := 0
	var total := 0
	for n in range(1, night + 1):
		var base := int(Config.scaling("horde.start_count", 5)) + int(round(per * pow(float(n - 1), grow)))
		normal = base
		if carry_night > 0:
			normal = maxi(base, int(round(carry + per * pow(float(n - carry_night - 1), grow))))
		normal = mini(normal, cap)
		total = normal
		if is_boss_night(n):
			total = normal * mult
			carry = total * 0.5
			carry_night = n
	return total


func _ready() -> void:
	_rng.randomize()


static func is_boss_night(night: int) -> bool:
	var every := int(Config.scaling("boss.every", 10))
	return every > 0 and night % every == 0


## points = player stat points spent so far; every zombie gets that many points.
## The whole night's horde is rolled up front as hidden data; only `max_alive` of
## them exist on screen at a time, the rest join as others die.
func start(night_no: int, points: int) -> void:
	clear()
	night = night_no
	_points = points + int(Config.scaling("zombie.free_points_per_night", 0)) * (night - 1)
	boss = is_boss_night(night)
	var count := count_for_night(night)
	money_mult = 1.0
	if boss:
		money_mult = float(Config.scaling("boss.money_multiplier", 2))
	for i in count:
		_queue.append(ZombieStats.roll(_points, _rng, night))
	_spawn_interval = Config.get_float("horde.spawn_seconds", 10.0) / maxf(1.0, float(count))
	_spawn_timer = 0.0
	_active = true
	if field == null and grid != null:
		field = FlowField.new(grid)
	if field != null:
		field.cost_at(Vector2i.ZERO)       # asks for the standard route map now, so spawning can use it


func clear() -> void:
	for z in _zombies:
		z.queue_free()
	_zombies.clear()
	_queue.clear()
	_records.clear()
	money_mult = 1.0
	boss = false
	_active = false


func remaining() -> int:
	return _queue.size() + _records.size() + _zombies.size()


func records() -> Array:
	return _records


func zombies() -> Array:
	return _zombies


## Debug: kills everything, including zombies that have not spawned yet.
func kill_all() -> void:
	_queue.clear()
	_records.clear()
	for z in _zombies.duplicate():
		z.apply_damage(1.0e9)


func _physics_process(delta: float) -> void:
	if field == null and grid != null:
		field = FlowField.new(grid)
	if field != null and player != null:
		field.update(player.global_position, 2500)
	if core_placed and grid != null:
		if core_field == null:
			core_field = FlowField.new(grid)
		core_field.update(core_pos, 1500)
	_apply_fog()
	if not _active:
		return
	_spawn_timer -= delta
	var cap := int(Config.scaling("horde.max_alive", 200))
	while not _queue.is_empty() and _spawn_timer <= 0.0:
		var stats: RefCounted = _queue.pop_back()
		var pos := _spawn_position()
		if _zombies.size() < cap:
			spawn_stats(stats, pos)
		else:
			_records.append({"stats": stats, "pos": pos})
		_spawn_timer += _spawn_interval
	_update_records(delta, cap)
	_update_leaders()
	_separate()
	if _queue.is_empty() and _records.is_empty() and _zombies.is_empty() and not endless:
		_active = false
		cleared.emit()


## Zombies past the cap are only a position and some stats. They walk straight at the
## player (ignoring blocks) every third frame and become real zombies when they get
## close and a slot is free, so a huge horde costs almost nothing until it arrives.
## Horde leaders: every zombie inside a leader's sight (its vision in tiles) fights at
## 1.2x. Recomputed a few times a second; the strongest aura wins, they do not stack.
func _update_leaders() -> void:
	_leader_tick += 1
	if _leader_tick % 10 != 0:
		return
	var leaders: Array = []
	for z in _zombies:
		if is_instance_valid(z) and z.stats.variant != "" and Config.scaling("variants.kinds.%s.stat_mult" % z.stats.variant, 0.0) > 0.0:
			leaders.append(z)                                    # leaders and juggernauts both buff
	for z in _zombies:
		if not is_instance_valid(z):
			continue
		var m := 1.0
		for l in leaders:
			if l != z and z.global_position.distance_to(l.global_position) <= l.stats.vision * 32.0:
				m = maxf(m, float(Config.scaling("variants.kinds.%s.stat_mult" % l.stats.variant, 1.2)))
		if m != z.buff:
			z.set_buff(m)


func _update_records(delta: float, cap: int) -> void:
	if _records.is_empty() or player == null:
		return
	_rec_tick += 1
	if _rec_tick % 3 != 0:
		return
	var step := delta * 3.0
	var target := player.global_position
	var room := cap - _zombies.size()
	var i := _records.size() - 1
	while i >= 0:
		var r: Dictionary = _records[i]
		var to: Vector2 = target - r["pos"]
		var d := to.length()
		if d < 920.0 and room > 0:
			spawn_stats(r["stats"], r["pos"])
			room -= 1
			_records.remove_at(i)
		elif d > 900.0:
			r["pos"] += to / d * minf(d - 900.0, r["stats"].speed * step)
		i -= 1


## Zombies beyond the player's sight fade out and are not drawn at all.
func _apply_fog() -> void:
	if player == null:
		return
	_fog_tick += 1
	if _fog_tick % 2 != 0:
		return                      # a couple of updates per frame pair is plenty for a fade
	var per_tile := Config.get_int("horde.max_per_tile", 10)
	var crowd := {}                 # cell -> how many are drawn there already
	for z in _zombies:
		if not is_instance_valid(z):
			continue
		var d: float = z.global_position.distance_to(player.global_position)
		z.near = d < 780.0
		var alpha := 1.0
		if fog_radius != INF:
			var reach := fog_radius
			if fog != null and fog.enabled:
				reach = fog.effective_radius(z.global_position - player.global_position)
			alpha = clampf((reach - d) / maxf(reach * 0.25, 1.0), 0.0, 1.0)
		var show := alpha > 0.02
		if show and z.near:
			# A pile on the player looks the same with ten drawn per tile, and costs far less.
			var cell := Vector2i((z.global_position / 32.0).floor())
			var n: int = crowd.get(cell, 0)
			if n >= per_tile:
				show = false
			else:
				crowd[cell] = n + 1
		if z.rush_left > 0.0:
			# The spawn burst ends one tile before the zombie could come into view.
			var rel: Vector2 = z.global_position - player.global_position
			var seen := false
			if fog_radius != INF:
				var reach2 := fog_radius
				if fog != null and fog.enabled:
					reach2 = fog.effective_radius(rel)
				seen = rel.length() < reach2 + 32.0
			else:
				var half := get_viewport().get_visible_rect().size * 0.5 / get_viewport().get_canvas_transform().get_scale().x + Vector2(32, 32)
				seen = absf(rel.x) < half.x and absf(rel.y) < half.y
			if seen:
				z.rush_left = 0.0
		z.modulate.a = alpha
		z.visible = show
		if show and alpha > 0.5 and z.stats != null and SessionScript.almanac_see(z.stats.variant):
			zombie_sighted.emit(z.stats.variant)


## Puts one zombie at a world position. points < 0 means "the night's points".
func spawn_at(pos: Vector2, points := -1, variant := "") -> Node:
	return spawn_stats(ZombieStats.roll(_points if points < 0 else points, _rng, night, variant), pos)


func spawn_stats(stats: RefCounted, pos: Vector2) -> Node:
	var z := ZombieScript.new()
	z.setup(stats, grid, player)
	z.field = field
	z.position = free_spot(pos)
	if player != null:
		z.rush_left = Config.get_float("zombie.rush_seconds", 2.0)     # ends the moment it could be seen
	z.died.connect(_on_died)
	add_child(z)
	_zombies.append(z)
	return z


## A night with nothing queued: zombies are added by hand with spawn_at().
func start_empty(points: int) -> void:
	clear()
	_points = points
	_active = true


func _on_died(z: Node, reward: int) -> void:
	_zombies.erase(z)
	if z.stats != null:
		SessionScript.almanac_kill(z.stats.variant)
	zombie_killed.emit(int(round(reward * money_mult)))


## The nearest open cell centre to `pos` (pos itself if it is already open): nothing spawns inside a block.
func free_spot(pos: Vector2) -> Vector2:
	var c: Vector2i = grid.world_to_cell(pos)
	if not grid.has_block(c):
		return pos
	for r in range(1, 12):
		var best := Vector2i.ZERO
		var best_d := INF
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var n := c + Vector2i(dx, dy)
				if grid.has_block(n):
					continue
				var d := float(dx * dx + dy * dy)
				if d < best_d:
					best_d = d
					best = n
		if best_d < INF:
			return grid.cell_center(best)
	return pos


## Where a new zombie appears. Always out of sight: farther from the player than the
## screen and the vision reach (horde.min_player_distance), and never inside a block.
## Normally on a ring around the base; if that spot is too close to the player (who is
## running around out there) it is placed on a ring around the player instead.
func _spawn_position() -> Vector2:
	if core_placed and core_node != null:
		# The core is out: the horde forms around it, wherever the player is, so leaving it behind buys no safety.
		var r0 := Config.get_float("horde.core_spawn_radius", 620.0)
		for attempt in 16:
			var q := core_pos + Vector2.from_angle(_rng.randf() * TAU) * (r0 + _rng.randf() * 160.0)
			if not grid.has_block(grid.world_to_cell(q)) and q.distance_to(player.global_position) >= Config.get_float("horde.core_spawn_min_player", 360.0) and not grid.is_permanent(grid.world_to_cell(q)):
				return q
	if grid.world != null and grid.world.kind == "caves":
		var near := _walk_spawn()
		if near != Vector2.INF:
			return near
	var rect: Rect2 = grid.block_bounds()
	var center := player.global_position
	var radius := Config.get_float("horde.min_spawn_radius", 520.0)
	if rect.size != Vector2.ZERO:
		center = rect.get_center()
		radius = maxf(radius, rect.size.length() * 0.5 + Config.get_float("horde.spawn_margin", 260.0))
	var min_d := Config.get_float("horde.min_player_distance", 820.0)
	var p := center
	for attempt in 12:
		p = center + Vector2.from_angle(_rng.randf() * TAU) * radius
		if not grid.has_block(grid.world_to_cell(p)) and p.distance_to(player.global_position) >= min_d:
			return p
	for attempt in 12:
		p = player.global_position + Vector2.from_angle(_rng.randf() * TAU) * (min_d + _rng.randf() * 120.0)
		if not grid.has_block(grid.world_to_cell(p)):
			return p
	return free_spot(p)


## Caves: tunnels make a straight-line distance meaningless, so pick an open cell the player
## cannot see whose WALKING distance is short (the route map says how long). The zombie then
## arrives soon, and always from somewhere it can actually walk from.
func _walk_spawn() -> Vector2:
	if field == null or player == null:
		return Vector2.INF
	var pc: Vector2i = grid.world_to_cell(player.global_position)
	var best: Array = []
	for i in 60:
		var c := pc + Vector2i(_rng.randi_range(-38, 38), _rng.randi_range(-38, 38))
		if grid.has_block(c):
			continue
		var cost: float = field.cost_at(c)
		if cost == INF or cost < 16.0 or cost > 70.0:
			continue
		var p: Vector2 = grid.cell_center(c)
		var off := p - player.global_position
		var reach := 520.0
		if fog != null and fog.enabled:
			reach = fog.effective_radius(off)
		if off.length() < reach + 64.0 or off.length() < 420.0:
			continue                       # could be seen, or simply too close
		best.append([cost, p])
	if best.is_empty():
		return Vector2.INF
	best.sort_custom(func(a, b): return a[0] < b[0])
	return best[_rng.randi() % mini(best.size(), 5)][1]


## Light separation so zombies spread out instead of stacking on one spot.
## Done every third frame and with a cap on neighbours looked at, because in a
## big crowd around the player this was the most expensive thing in the game.
func _separate() -> void:
	_sep_tick += 1
	if _sep_tick % 3 != 0:
		return
	var buckets := {}
	for z in _zombies:
		var key := Vector2i((z.position / 24.0).floor())
		if not buckets.has(key):
			buckets[key] = []
		buckets[key].append(z)
	for z in _zombies:
		var push := Vector2.ZERO
		var key := Vector2i((z.position / 24.0).floor())
		var seen := 0
		for x in range(-1, 2):
			for y in range(-1, 2):
				var k := key + Vector2i(x, y)
				if not buckets.has(k):
					continue
				for o in buckets[k]:
					if o == z:
						continue
					var d: Vector2 = z.position - o.position
					var l := d.length()
					if l > 0.01 and l < 22.0:
						push += d / l * (22.0 - l) / 22.0
					elif l <= 0.01:
						push += Vector2.from_angle(_rng.randf() * TAU) * 0.5
					seen += 1
					if seen >= 12:
						break
				if seen >= 12:
					break
			if seen >= 12:
				break
		z.push = push.limit_length(1.0)
