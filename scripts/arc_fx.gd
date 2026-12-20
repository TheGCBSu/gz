extends Node2D
## A short-lived jagged lightning arc between two points (tesla gun).

var _pts := PackedVector2Array()
var _t := 0.0
const LIFE := 0.22


func setup(a: Vector2, b: Vector2) -> void:
	z_index = 6
	var n := maxi(3, int(a.distance_to(b) / 14.0))
	var side := (b - a).normalized().orthogonal()
	for i in n + 1:
		var f := float(i) / float(n)
		var off := 0.0 if i == 0 or i == n else randf_range(-7.0, 7.0)
		_pts.append(a.lerp(b, f) + side * off)


func _process(delta: float) -> void:
	_t += delta
	if _t >= LIFE:
		queue_free()
	queue_redraw()


func _draw() -> void:
	var a := clampf(1.0 - _t / LIFE, 0.0, 1.0)
	draw_polyline(_pts, Color(0.4, 0.7, 1.0, 0.45 * a), 6.0)
	draw_polyline(_pts, Color(0.85, 0.95, 1.0, a), 2.0)
