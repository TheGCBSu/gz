extends CanvasLayer
## Rain for horde nights: slanted streaks falling across the screen.

const DROPS := 260

var _rect: Control
var _pos := PackedVector2Array()
var _speed := PackedFloat32Array()
var raining := false


func _ready() -> void:
	layer = 1
	_rect = Control.new()
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.draw.connect(_draw_rain)
	add_child(_rect)
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var size := Vector2(1280, 720)
	for i in DROPS:
		_pos.append(Vector2(randf() * size.x * 1.2, randf() * size.y))
		_speed.append(randf_range(700.0, 1100.0))
	set_raining(false)


func set_raining(on: bool) -> void:
	raining = on
	_rect.visible = on


func _process(delta: float) -> void:
	if not raining:
		return
	var size := get_viewport().get_visible_rect().size
	for i in DROPS:
		var p := _pos[i]
		p += Vector2(-0.25, 1.0) * _speed[i] * delta
		if p.y > size.y or p.x < -20.0:
			p = Vector2(randf() * size.x * 1.25, -20.0)
		_pos[i] = p
	_rect.queue_redraw()


func _draw_rain() -> void:
	for i in DROPS:
		var p := _pos[i]
		_rect.draw_line(p, p + Vector2(-5.0, 20.0), Color(0.7, 0.8, 1.0, 0.45), 1.5)
