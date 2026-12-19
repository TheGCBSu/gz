extends Node2D
## An explosion: the ring you see, and the damage it does at the moment it is made.
## Hurts zombies and the player, and hurts blocks harder.

var radius := 70.0
var _t := 0.0


## hurt_zombies: false for zombie explosions (zombies shrug off each other's blasts); a player explosion passes true.
## damage: dealt to zombies and the player. block_mult: extra for blocks.
static func explode(parent: Node, pos: Vector2, radius: float, damage: float, block_mult: float,
		grid: Node2D, player: Node2D, zombies: Array, from: Node, hurt_zombies := false) -> void:
	var b: Node2D = load("res://scripts/blast.gd").new()
	b.position = pos
	b.radius = radius
	parent.add_child(b)
	for z in zombies.duplicate():
		if not hurt_zombies or z == from or not is_instance_valid(z) or z.stats.blast_immune:
			continue
		var d: float = z.global_position.distance_to(pos)
		if d <= radius + z.stats.radius:
			z.hit(damage, (z.global_position - pos).normalized(), 260.0 * (1.0 - d / (radius * 1.5)), false)
	if player != null and not player.is_dead() and player.global_position.distance_to(pos) <= radius + 12.0:
		player.apply_damage(damage, pos, true)
	for core in parent.get_tree().get_nodes_in_group("core"):
		if core.distance_to(pos) <= radius:
			core.hit(damage * block_mult)
	var cells := int(ceil(radius / 32.0)) + 1
	var c0: Vector2i = grid.world_to_cell(pos)
	for x in range(-cells, cells + 1):
		for y in range(-cells, cells + 1):
			var c := c0 + Vector2i(x, y)
			if grid.has_block(c):
				var center := (Vector2(c) + Vector2(0.5, 0.5)) * 32.0
				if center.distance_to(pos) <= radius + 16.0:
					grid.damage_block(c, damage * block_mult)


const LIFE := 0.8

var _puffs: Array = []         # fireball: {dir, dist, r, h}
var _sparks: Array = []        # flying debris: {dir, speed, len}


func _ready() -> void:
	add_to_group("hazard")
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in 14:
		_puffs.append({"dir": Vector2.from_angle(rng.randf() * TAU), "dist": rng.randf_range(0.1, 0.75), "r": rng.randf_range(0.25, 0.5), "h": rng.randf()})
	for i in 18:
		_sparks.append({"dir": Vector2.from_angle(rng.randf() * TAU), "speed": rng.randf_range(0.9, 1.7), "len": rng.randf_range(6.0, 16.0)})
	z_index = 5
	var au := get_tree().get_first_node_in_group("audio")
	if au != null and au.has_method("blast"):
		au.blast(global_position)


func _process(delta: float) -> void:
	_t += delta
	if _t > LIFE:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var k := _t / LIFE
	var burst := clampf(_t / 0.12, 0.0, 1.0)                       # the flash and shockwave are fast
	var ease_out := 1.0 - pow(1.0 - clampf(_t / 0.45, 0.0, 1.0), 3.0)
	if _t < 0.14:                                                    # white-hot flash
		draw_circle(Vector2.ZERO, radius * (0.5 + 0.6 * burst), Color(1.0, 0.96, 0.8, 0.9 * (1.0 - _t / 0.14)))
	# fireball: blobs that billow out, redden, then turn to smoke
	for p in _puffs:
		var d: float = radius * float(p["dist"]) * (0.3 + 0.9 * ease_out)
		var r: float = radius * float(p["r"]) * (0.5 + 0.9 * ease_out) * (1.0 - 0.3 * k)
		var heat := clampf(1.0 - k * 1.7, 0.0, 1.0)
		var col := Color(0.2, 0.18, 0.17, 0.5 * (1.0 - k)).lerp(Color(1.0, 0.5 + 0.3 * float(p["h"]), 0.1, 0.75 * (1.0 - k * 0.6)), heat)
		draw_circle((p["dir"] as Vector2) * d - Vector2(0, 14.0 * k), r, col)
	# shockwave ring
	draw_arc(Vector2.ZERO, radius * (0.2 + 0.85 * ease_out), 0.0, TAU, 40, Color(1.0, 0.92, 0.6, 0.9 * (1.0 - k)), 4.0 * (1.0 - k) + 1.0)
	# debris sparks fly out and fall behind
	for sp in _sparks:
		var dist: float = radius * float(sp["speed"]) * ease_out
		var dir: Vector2 = sp["dir"]
		var tail := dir * maxf(0.0, dist - float(sp["len"]) * (1.0 - k))
		draw_line(tail, dir * dist, Color(1.0, 0.8, 0.3, 1.0 - k), 2.0)
	# scorch mark that outlasts the fire
	draw_circle(Vector2.ZERO, radius * 0.55, Color(0.05, 0.04, 0.03, 0.28 * (1.0 - k)))
