extends Area2D
## A single projectile. It only collides with zombies, so it flies over player-built
## walls. A zombie hit deals damage and shoves the zombie back. After the first
## hit it keeps flying until it has hit `hits` zombies (the gun's penetration).
## A headshot does double damage and ignores armour.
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
var _hits_left := 1            # zombies this bullet can still hit (the gun's penetration)
var _knockback := 0.0
var _headshot := 0.0           # chance per bullet per zombie
var _veer := 0.0               # radians the heading turns by over the whole range (0 = flies straight)
var effect := ""               # "", "explosive" or "tesla" (see weapon_data.gd)
var blast_radius := 70.0
var chain_range := 130.0
var _hit: Array = []
var _grid: Node = null


func setup(pos: Vector2, dir: Vector2, speed: float, range_px: float, damage: float, color: Color,
		hits := 1, radius := 3.0, knockback := 0.0, headshot := 0.0) -> void:
	_radius = radius
	_hits_left = maxi(1, hits)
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
		if effect == "explosive":
			_explode()
		queue_free()          # rocks, trees, scrap and ruined walls stop shots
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
	if effect == "explosive":
		_explode()
		queue_free()
		return
	if effect == "tesla":
		body.hit(_damage, _dir, 0.0, false, TESLA_ARMOR_IGNORE, shot_id)
		_chain(body)
		queue_free()
		return
	if _headshot > 0.0 and not (body.has_method("headshot_immune") and body.headshot_immune()) and randf() < _headshot:
		body.hit(_damage * 2.0, _dir, _knockback, true)     # double damage, ignores armour
	else:
		body.hit(_damage, _dir, _knockback, false, armor_pierce, shot_id)
	_hits_left -= 1
	if _hits_left <= 0:
		queue_free()


const TESLA_ARMOR_IGNORE := 0.5      # electricity skips half of a zombie's armour
const ArcFx = preload("res://scripts/arc_fx.gd")
const BlastScript = preload("res://scripts/blast.gd")


## Explosive round: goes off on the first thing it touches. The blast hits the closest zombies in its
## radius, but only as many as the gun's penetration allows (the explosion eats the penetration).
func _explode() -> void:
	var host := get_parent()
	if host == null:
		return
	var vis: Node2D = BlastScript.new()
	vis.position = position
	vis.radius = blast_radius
	host.add_child(vis)
	var near: Array = []
	for z in get_tree().get_nodes_in_group("zombie"):
		if is_instance_valid(z) and not z.is_queued_for_deletion() and not z.stats.blast_immune:
			var d: float = z.global_position.distance_to(position)
			if d <= blast_radius + z.stats.radius:
				near.append([d, z])
	near.sort_custom(func(a, b): return a[0] < b[0])
	for i in mini(near.size(), _hits_left):
		var z = near[i][1]
		var away: Vector2 = (z.global_position - position).normalized() if near[i][0] > 1.0 else _dir
		z.hit(_damage, away, _knockback, false, armor_pierce, shot_id)


## Tesla round: hits one zombie, then arcs on to the nearest zombie not yet hit, again and again, up to
## the gun's penetration in zombies in all.
func _chain(first: Node) -> void:
	var host := get_parent()
	var cur: Node2D = first
	var zs: Array = get_tree().get_nodes_in_group("zombie")
	for i in _hits_left - 1:
		var best: Node2D = null
		var best_d := chain_range
		for z in zs:
			if not is_instance_valid(z) or z.is_queued_for_deletion() or _hit.has(z):
				continue
			var d: float = z.global_position.distance_to(cur.global_position)
			if d < best_d:
				best_d = d
				best = z
		if best == null:
			break
		_hit.append(best)
		var arc: Node2D = ArcFx.new()
		arc.setup(cur.global_position, best.global_position)
		host.add_child(arc)
		best.hit(_damage, (best.global_position - cur.global_position).normalized(), 0.0, false, TESLA_ARMOR_IGNORE, shot_id)
		cur = best


func _draw() -> void:
	draw_line(-_dir * (6.0 + _radius * 1.5), Vector2.ZERO, Color(_color, 0.5), _radius)
	draw_circle(Vector2.ZERO, _radius + 0.5, _color)
