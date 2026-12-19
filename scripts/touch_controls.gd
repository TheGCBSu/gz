extends Control
## Fixed twin sticks plus a router for every other touch ("world touches").
##
## Left stick  (bottom-left):  movement, always active.
## Right stick (bottom-right): aim and fire, only while aim_enabled (night).
## Any touch that starts elsewhere, and not on a registered blocker such as the
## hotbar, is reported through the world_* signals (used for building).
##
## Only InputEventScreenTouch/Drag are used. On desktop the project setting
## "emulate touch from mouse" turns mouse clicks into touches.

signal world_pressed(pos: Vector2)
signal world_dragged(pos: Vector2)
signal world_released(pos: Vector2)

const STICK_RADIUS := 80.0     # how far the knob travels
const ZONE_RADIUS := 150.0     # touches this close to a stick centre grab it
const CORNER_MARGIN := 170.0   # stick centre distance from the screen corner

var gun_icon: Texture2D        # current gun (side view), drawn in the aim wheel
var move_offset := Vector2.ZERO   # layout: where the player moved each wheel and how big they made it
var aim_offset := Vector2.ZERO
var move_scale := 1.0
var aim_scale := 1.0
var edit_mode := false          # the layout editor shows both wheels
var move_vector := Vector2.ZERO
var aim_vector := Vector2.ZERO
var blockers: Array = []       # Controls that swallow touches (hotbar, buttons)

var aim_enabled := false:
	set(value):
		aim_enabled = value
		if not value:
			_aim_finger = -1
			aim_vector = Vector2.ZERO
		queue_redraw()

var _move_finger := -1
var _aim_finger := -1
var _world_fingers := {}


## Everything here is drawn in white; this turns any picture (the gun) into a white
## silhouette so the icons match the wheels.
const WHITE_SHADER := """
shader_type canvas_item;
void fragment() {
	COLOR = vec4(1.0, 1.0, 1.0, COLOR.a * texture(TEXTURE, UV).a);
}
"""


func set_gun(tex: Texture2D) -> void:
	gun_icon = tex
	queue_redraw()


func _ready() -> void:
	var sh := Shader.new()
	sh.code = WHITE_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	material = mat
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)


func _move_center() -> Vector2:
	return Vector2(CORNER_MARGIN, size.y - CORNER_MARGIN) + move_offset


func _aim_center() -> Vector2:
	return Vector2(size.x - CORNER_MARGIN, size.y - CORNER_MARGIN) + aim_offset


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_press(event.index, event.position)
		else:
			_release(event.index, event.position)
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position)


func _press(i: int, p: Vector2) -> void:
	if i == _move_finger or i == _aim_finger or _world_fingers.has(i):
		return                  # a second "press" for a finger already in use (duplicate or ghost touch): ignore it
	if _move_finger == -1 and p.distance_to(_move_center()) <= ZONE_RADIUS * move_scale:
		_move_finger = i
		move_vector = ((p - _move_center()) / (STICK_RADIUS * move_scale)).limit_length(1.0)
		queue_redraw()
		return
	if aim_enabled and _aim_finger == -1 and p.distance_to(_aim_center()) <= ZONE_RADIUS * aim_scale:
		_aim_finger = i
		aim_vector = ((p - _aim_center()) / (STICK_RADIUS * aim_scale)).limit_length(1.0)
		queue_redraw()
		return
	for b in blockers:
		if b.is_visible_in_tree() and (b.get_global_transform() * Rect2(Vector2.ZERO, b.size)).has_point(p):
			return
	_world_fingers[i] = true
	world_pressed.emit(p)


func _drag(i: int, p: Vector2) -> void:
	if i == _move_finger:
		move_vector = ((p - _move_center()) / (STICK_RADIUS * move_scale)).limit_length(1.0)
		queue_redraw()
	elif i == _aim_finger:
		aim_vector = ((p - _aim_center()) / (STICK_RADIUS * aim_scale)).limit_length(1.0)
		queue_redraw()
	elif _world_fingers.has(i):
		world_dragged.emit(p)


func _release(i: int, p: Vector2) -> void:
	if i == _move_finger:
		_move_finger = -1
		move_vector = Vector2.ZERO
		queue_redraw()
	elif i == _aim_finger:
		_aim_finger = -1
		aim_vector = Vector2.ZERO
		queue_redraw()
	elif _world_fingers.has(i):
		_world_fingers.erase(i)
		world_released.emit(p)


func _draw() -> void:
	_draw_stick(_move_center(), move_vector, move_scale)
	_draw_arrows(_move_center(), move_scale)
	if aim_enabled or edit_mode:
		_draw_stick(_aim_center(), aim_vector, aim_scale)
		if gun_icon != null:
			var k := minf(3.0, 90.0 / maxf(1.0, float(gun_icon.get_width()))) * aim_scale
			var sz := gun_icon.get_size() * k
			draw_texture_rect(gun_icon, Rect2(_aim_center() - sz * 0.5, sz), false, Color(1, 1, 1, 0.4))


## Four arrows around the move wheel's centre.
func _draw_arrows(c: Vector2, k := 1.0) -> void:
	var col := Color(1, 1, 1, 0.4)
	for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var tip: Vector2 = c + dir * 52.0 * k
		var base: Vector2 = c + dir * 34.0 * k
		var side := Vector2(-dir.y, dir.x) * 11.0 * k
		draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]), col)


func _draw_stick(center: Vector2, v: Vector2, k := 1.0) -> void:
	draw_circle(center, STICK_RADIUS * k, Color(1, 1, 1, 0.08))
	draw_arc(center, STICK_RADIUS * k, 0.0, TAU, 48, Color(1, 1, 1, 0.35), 3.0, true)
	draw_circle(center + v * STICK_RADIUS * k, 34.0 * k, Color(1, 1, 1, 0.28))
