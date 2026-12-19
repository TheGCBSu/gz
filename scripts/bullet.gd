extends Area2D
## A single projectile. It only collides with zombies, so it flies over player-built
## walls. A zombie hit deals damage and shoves the zombie back. After the first
## hit it keeps flying for `pierce` pixels (the gun's penetration, in zombie
## bodies) and hits everything in that stretch. A headshot kills outright and does
## not use up any penetration.
## The node it is added to must sit at the world origin.

var _dir := Vector2.RIGHT
var _speed := 600.0
var _range := 400.0
var _damage := 10.0
var armor_pierce := 0.0      # share of a zombie's armour this bullet ignores
var shot_id := 0             # bullets of one trigger pull share it
var _color := Color.WHITE
var _radius := 3.0
var _travelled := 0.0
var _pierce_px := 0.0          # extra flight allowed after the first normal hit
var _pierce_left := -1.0       # < 0: no normal hit yet
var _knockback := 0.0
var _headshot := 0.0           # chance per bullet per zombie
var _veer := 0.0               # radians the heading turns by over the whole range (0 = flies straight)
var _hit: Array = []
var _grid: Node = null


func setup(pos: Vector2, dir: Vector2, speed: float, range_px: float, damage: float, color: Color,
		pierce_px := 0.0, radius := 3.0, knockback := 0.0, headshot := 0.0) -> void:
	_radius = radius
	_pierce_px = pierce_px
	_knockback = knockback
	_headshot = headshot
	position = pos
	_dir = dir
	_speed = speed
	_range = range_px
	_damage = damage
	_color = color


## Makes this bullet stray: it turns steadily so that it ends up `radians` off its line at the end of its range.
func set_veer(radians: float) -> void:
	_veer = radians


func _ready() -> void:
	collision_layer = 8          # layer 4: bullets
	collision_mask = 4           # zombies only: bullets fly over player-built walls
	monitorable = false
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = _radius
	shape.shape = circle
	add_child(shape)
	body_entered.connect(_on_body_entered)
	_grid = get_tree().get_first_node_in_group("grid")


func _physics_process(delta: float) -> void:
	var step := _speed * delta
	if _veer != 0.0:
		_dir = _dir.rotated(_veer * step / maxf(1.0, _range))     # strays more the further it flies
	position += _dir * step
	_travelled += step
	if _grid != null and _grid.blocks_shots_at(position):
		queue_free()          # rocks, trees, scrap and ruined walls stop shots
		return
	if _pierce_left >= 0.0:
		_pierce_left -= step
		if _pierce_left <= 0.0:
			queue_free()
			return
	if _travelled >= _range:
		queue_free()


func _on_body_entered(body: Node) -> void:
	if not body.has_method("hit"):
		queue_free()
		return
	if _hit.has(body):
		return
	_hit.append(body)
	if _headshot > 0.0 and not (body.has_method("headshot_immune") and body.headshot_immune()) and randf() < _headshot:
		body.hit(1.0e9, _dir, _knockback, true)
		return                     # a headshot costs the bullet nothing
	body.hit(_damage, _dir, _knockback, false, armor_pierce, shot_id)
	if _pierce_px > 0.0:
		if _pierce_left < 0.0:
			_pierce_left = _pierce_px
		return
	queue_free()


func _draw() -> void:
	draw_line(-_dir * (6.0 + _radius * 1.5), Vector2.ZERO, Color(_color, 0.5), _radius)
	draw_circle(Vector2.ZERO, _radius + 0.5, _color)
