extends Node2D
## The core: a 2x2-tile crystal. Bullets and the player pass over it; zombies walk up to it
## and hit it. Not a grid block, so it has no collision; the grid just keeps blocks off its cells.

signal hit_changed
signal destroyed

const TILE := 32.0

var cell := Vector2i.ZERO          # top-left cell of the 2x2
var max_hp := 600.0
var hp := 600.0
var _flash := 0.0


func _ready() -> void:
	add_to_group("core")


func setup(top_left: Vector2i, hp_max: float, hp_now := -1.0) -> void:
	cell = top_left
	max_hp = hp_max
	hp = hp_max if hp_now < 0.0 else minf(hp_now, hp_max)
	position = Vector2(top_left) * TILE + Vector2(TILE, TILE)     # centre of the 2x2
	queue_redraw()


func cells() -> Array[Vector2i]:
	return [cell, cell + Vector2i(1, 0), cell + Vector2i(0, 1), cell + Vector2i(1, 1)]


func occupies(c: Vector2i) -> bool:
	return c.x >= cell.x and c.x <= cell.x + 1 and c.y >= cell.y and c.y <= cell.y + 1


func rect() -> Rect2:
	return Rect2(Vector2(cell) * TILE, Vector2(TILE * 2.0, TILE * 2.0))


## How far a point is from the crystal's footprint (0 when on it).
func distance_to(p: Vector2) -> float:
	var r := rect()
	var dx := maxf(maxf(r.position.x - p.x, 0.0), p.x - (r.position.x + r.size.x))
	var dy := maxf(maxf(r.position.y - p.y, 0.0), p.y - (r.position.y + r.size.y))
	return sqrt(dx * dx + dy * dy)


func hit(amount: float) -> void:
	if hp <= 0.0:
		return
	hp = maxf(0.0, hp - amount)
	_flash = 0.15
	hit_changed.emit()
	if hp <= 0.0:
		destroyed.emit()


func heal_full() -> void:
	hp = max_hp
	hit_changed.emit()
	queue_redraw()


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta)
	queue_redraw()


func _draw() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var frac := clampf(hp / max_hp, 0.0, 1.0)
	var r := Rect2(-TILE, -TILE, TILE * 2.0, TILE * 2.0)
	draw_rect(r, Color(0.07, 0.10, 0.14, 0.9))
	draw_line(Vector2(0, -TILE), Vector2(0, TILE), Color(0.31, 0.82, 1.0, 0.18), 1.0)
	draw_line(Vector2(-TILE, 0), Vector2(TILE, 0), Color(0.31, 0.82, 1.0, 0.18), 1.0)
	draw_rect(r.grow(-1.5), Color(0.31, 0.82, 1.0, 0.85), false, 2.5)
	var glow := 0.55 + 0.25 * sin(t * 3.0)
	draw_circle(Vector2.ZERO, 34.0, Color(0.31, 0.82, 1.0, 0.16 * glow))
	var h := 24.0 * (0.6 + 0.4 * frac)
	var pts := PackedVector2Array([Vector2(0, -h * 1.3), Vector2(h * 0.8, 0), Vector2(0, h * 1.3), Vector2(-h * 0.8, 0)])
	var col := Color(0.45, 0.9, 1.0).lerp(Color(1.0, 0.4, 0.3), 1.0 - frac)
	if _flash > 0.0:
		col = Color(1, 1, 1)
	draw_colored_polygon(pts, col)
	draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(1, 1, 1, 0.8), 1.8)
	if frac < 1.0:                                # a health bar once it has been hurt
		draw_rect(Rect2(-TILE, -TILE - 10.0, TILE * 2.0, 5.0), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(-TILE, -TILE - 10.0, TILE * 2.0 * frac, 5.0), Color(0.35, 0.85, 1.0).lerp(Color(1, 0.3, 0.25), 1.0 - frac))
