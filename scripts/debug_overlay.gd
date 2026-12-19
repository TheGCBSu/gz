extends Node2D
## Mod-mode hitbox display. Each layer can be switched on and off:
## player, zombies, bullets, blocks, and the zombie vision window and route.

var game: Node
var show := {"player": false, "zombies": false, "bullets": false, "blocks": false, "vision": false}


func _ready() -> void:
	z_index = 4000


func any_on() -> bool:
	for k in show:
		if show[k]:
			return true
	return false


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if game == null or not any_on():
		return
	var T := 32.0
	if show["player"]:
		draw_arc(game.player.global_position, game.player.RADIUS, 0.0, TAU, 24, Color(0.2, 1, 1), 2.0)
	if show["zombies"] or show["vision"]:
		for z in game.horde.zombies():
			if not is_instance_valid(z) or z.stats == null:
				continue
			if show["zombies"]:
				draw_arc(z.global_position, z.stats.radius, 0.0, TAU, 20, Color(1, 0.25, 0.25), 2.0)
			if show["vision"]:
				var n := int(round(z.stats.vision))
				var c: Vector2i = game.grid.world_to_cell(z.global_position)
				draw_rect(Rect2(Vector2(c - Vector2i(n, n)) * T, Vector2(n * 2 + 1, n * 2 + 1) * T), Color(0.4, 0.6, 1, 0.8), false, 1.5)
				var prev: Vector2 = z.global_position
				for cell in z._path:
					var p: Vector2 = game.grid.cell_center(cell)
					draw_line(prev, p, Color(1, 0.9, 0.2, 0.9), 2.0)
					prev = p
	if show["bullets"]:
		for b in game.projectiles.get_children():
			draw_arc(b.global_position, b._radius, 0.0, TAU, 12, Color(1, 1, 0.2), 1.5)
	if show["blocks"]:
		for c in game.grid._types:
			var col := Color(0.3, 1, 0.4) if game.grid.is_passable(c) else Color(1, 1, 1)
			draw_rect(Rect2(Vector2(c) * T, Vector2(T, T)), col, false, 1.5)
