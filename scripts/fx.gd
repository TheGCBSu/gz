extends Node2D
## Short-lived effects: a falling zombie, blood spray and a stain that fades. Everything here is
## pure drawing; nothing in it touches gameplay.

const MAX_STAINS := 60

var mode := "corpse"           # "corpse" or "stain"
var tex: Texture2D
var tint := Color.WHITE
var size := 36.0
var angle := 0.0
var slide := Vector2.ZERO      # where the knockback carries it
var color := Color(0.55, 0.08, 0.06)
var headshot := false
var radius := 10.0
var life := 0.6
var _t := 0.0
var _spin := 0.0
var _drops: Array = []
var _blobs: Array = []


## A zombie that has just died: it is shoved along, tips over, shrinks into the ground and fades,
## spraying blood. `host` is the node it lived in.
static func corpse(host: Node, at: Vector2, picture: Texture2D, modulate_color: Color, pic_size: float,
		face: float, kb_dir: Vector2, blood: Color, was_headshot: bool, r: float) -> void:
	var f: Node2D = load("res://scripts/fx.gd").new()
	f.mode = "corpse"
	f.position = at
	f.tex = picture
	f.tint = modulate_color
	f.size = pic_size
	f.angle = face
	f.radius = r
	f.color = blood
	f.headshot = was_headshot
	f.slide = kb_dir * (46.0 if not was_headshot else 70.0)
	f.z_index = -1
	f._setup()
	host.add_child(f)


func _setup() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_spin = rng.randf_range(-1.6, 1.6)
	var dir := slide.normalized() if slide.length() > 1.0 else Vector2.from_angle(angle + PI)
	var n := 9 if headshot else 6
	for i in n:
		var a := dir.angle() + rng.randf_range(-0.9, 0.9)
		_drops.append({"v": Vector2.from_angle(a) * rng.randf_range(60.0, 190.0), "r": rng.randf_range(1.4, 3.2)})
	for i in 4:
		_blobs.append({"p": Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, radius * 0.9), "r": rng.randf_range(radius * 0.3, radius * 0.7)})


func _ready() -> void:
	if mode == "stain":
		life = 7.0
		add_to_group("stain")
		var stains := get_tree().get_nodes_in_group("stain")
		if stains.size() > MAX_STAINS:
			stains[0].queue_free()           # the oldest goes first


func _process(delta: float) -> void:
	_t += delta
	if _t >= life:
		if mode == "corpse":
			_leave_stain()
		queue_free()
		return
	queue_redraw()


func _leave_stain() -> void:
	var s: Node2D = load("res://scripts/fx.gd").new()
	s.mode = "stain"
	s.position = position + slide
	s.color = color.darkened(0.15)
	s.radius = radius
	s.z_index = -2
	s._setup()
	get_parent().add_child(s)


func _draw() -> void:
	var k := clampf(_t / life, 0.0, 1.0)
	if mode == "stain":
		var a := clampf((life - _t) / 2.5, 0.0, 1.0) * 0.55
		for b in _blobs:
			draw_circle(b["p"], b["r"], Color(color.r, color.g, color.b, a))
		return
	var e := 1.0 - pow(1.0 - k, 3.0)                  # fast start, slow stop
	var shown := slide * e
	var fall := clampf(k * 1.6, 0.0, 1.0)
	var a2 := 1.0 - clampf((k - 0.45) / 0.55, 0.0, 1.0)
	draw_set_transform(shown, angle + _spin * e, Vector2(1.0 - 0.25 * fall, 1.0 - 0.45 * fall))
	if tex != null:
		draw_texture_rect(tex, Rect2(Vector2(-size, -size) * 0.5, Vector2(size, size)), false, Color(tint.r * (1.0 - 0.45 * k), tint.g * (1.0 - 0.45 * k), tint.b * (1.0 - 0.45 * k), a2))
	else:
		draw_circle(Vector2.ZERO, radius, Color(tint.r, tint.g, tint.b, a2))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for d in _drops:                                   # blood spray: flies out and slows down
		var p: Vector2 = d["v"] * (1.0 - exp(-_t * 6.0)) / 6.0
		draw_circle(p, d["r"] * (1.0 - k * 0.5), Color(color.r, color.g, color.b, 1.0 - k))
	if headshot and _t < 0.14:
		draw_circle(Vector2.ZERO, radius * (1.0 + _t * 10.0), Color(1.0, 0.95, 0.7, 0.55 * (1.0 - _t / 0.14)))
