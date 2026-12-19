extends Node2D
## A toxic pool left by a toxic zombie. While the player stands in it they take
## damage over time and are slowed. It dries up after `life` seconds.

var radius := 52.0
var dps := 2.0          # 25% of the zombie's damage per second; two ticks a second
var slow := 0.05        # half of the zombie's slow-on-hit
var life := 5.0
var player: Node2D
var grid: Node2D = null
var gas := false            # toxic gas: hurts by a share of max health per second instead of fixed damage
var hp_share := 0.04
var block_dps := 0.0        # damage per second to blocks (a tenth of a zombie's own)
var _corrode := 0.0
var _t := 0.0
var _tick := 0.0
var _lobes := PackedFloat32Array()     # radius factor at each of 20 angles: a ragged splat
var _drops: Array = []                 # {pos, r}: little splashes around it
var _poly := PackedVector2Array()
var _flying: Array = []                # droplets thrown out by the burst: {dir, dist, h, r}
const BURST := 0.4                      # seconds the splat takes to spread


func _ready() -> void:
	add_to_group("hazard")
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var n := 20
	for i in n:
		_lobes.append(rng.randf_range(0.62, 1.0))
	for i in 3:                                   # a few long splashes
		_lobes[rng.randi() % n] = rng.randf_range(1.1, 1.35)
	for i in n:                                   # a little smoothing keeps it blobby, not spiky
		_lobes[i] = (_lobes[i] * 2.0 + _lobes[(i + 1) % n] + _lobes[(i + n - 1) % n]) * 0.25
	for i in n:
		_poly.append(Vector2.from_angle(TAU * float(i) / n) * radius * _lobes[i])
	for i in 12:
		_flying.append({"dir": Vector2.from_angle(rng.randf() * TAU), "dist": rng.randf_range(0.7, 1.7), "h": rng.randf_range(10.0, 26.0), "r": rng.randf_range(2.0, 5.0)})
	for i in 6:
		var a := rng.randf() * TAU
		_drops.append({"pos": Vector2.from_angle(a) * radius * rng.randf_range(1.05, 1.4), "r": rng.randf_range(3.0, 7.0)})


func _grow() -> float:
	var x := clampf(_t / BURST, 0.0, 1.0)
	return 1.0 - pow(1.0 - x, 3.0) * (1.0 + 0.9 * x)       # overshoots a little, then settles


func _covers(p: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon((p - global_position) / maxf(_grow(), 0.2), _poly)


func _process(delta: float) -> void:
	_t += delta
	if _t >= life:
		queue_free()
		return
	if player != null and not player.is_dead() and _covers(player.global_position):
		# Stepping in poisons you for 5 s: the same tick damage and slow as standing in it.
		if gas:
			var tick: float = load("res://scripts/armor.gd").reduce(player.max_health * hp_share * 0.5, player.armor)     # armour softens it
			player.apply_toxic(tick, 0.0, 1.0)
		else:
			player.apply_toxic(dps * 0.5, slow, 5.0)
	_corrode += delta
	if grid != null and _corrode >= 1.0:
		_corrode = 0.0
		_corrode_blocks()
	queue_redraw()


## Pools and clouds eat blocks slowly: a tenth of a zombie's usual damage per second.
func _corrode_blocks() -> void:
	var base := block_dps
	if base <= 0.0:
		return
	var n := int(ceil(radius / 32.0)) + 1
	var c0: Vector2i = grid.world_to_cell(global_position)
	for x in range(-n, n + 1):
		for y in range(-n, n + 1):
			var c: Vector2i = c0 + Vector2i(x, y)
			if grid.has_block(c) and not grid.is_permanent(c) and _covers((Vector2(c) + Vector2(0.5, 0.5)) * 32.0):
				grid.damage_block(c, base)


func _draw() -> void:
	var a := clampf((life - _t) / 1.0, 0.0, 1.0) * 0.5
	var g := maxf(_grow(), 0.05)
	var wobble := 1.0 + 0.03 * sin(_t * 5.0)               # the pool keeps shivering
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(g, g) * wobble)
	draw_colored_polygon(_poly, Color(0.45, 0.85, 0.2, a))
	draw_polyline(_poly + PackedVector2Array([_poly[0]]), Color(0.7, 1.0, 0.3, a + 0.2), 2.0 / g)
	for d in _drops:
		draw_circle(d["pos"], d["r"], Color(0.5, 0.9, 0.25, a + 0.1))
	for i in 5:                                             # bubbles that swell and pop
		var ph := fmod(_t * 0.8 + float(i) * 0.37, 1.0)
		var ang := float(i) * 1.7 + _t * 0.4
		draw_circle(Vector2.from_angle(ang) * radius * (0.25 + 0.08 * i), (2.0 + 4.0 * ph) * (1.0 - ph * 0.3), Color(0.8, 1.0, 0.4, a * (1.0 - ph * ph)))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _t < BURST * 1.4:                                    # droplets thrown up and out in an arc
		var x := _t / (BURST * 1.4)
		for f in _flying:
			var out: Vector2 = (f["dir"] as Vector2) * radius * float(f["dist"]) * x
			var up := -4.0 * float(f["h"]) * x * (1.0 - x) * 4.0
			draw_circle(out + Vector2(0, up), float(f["r"]) * (1.0 - 0.3 * x), Color(0.6, 1.0, 0.3, 0.9 * (1.0 - x * 0.5)))
