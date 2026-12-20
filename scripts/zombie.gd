extends CharacterBody2D
## A melee zombie. It plans a short route with Pathing, walks it, attacks the
## player when in reach, and attacks the block in its way when the route goes
## through one.

const Pathing = preload("res://scripts/pathing.gd")
const Armor = preload("res://scripts/armor.gd")
const Config = preload("res://scripts/config.gd")
const Blast = preload("res://scripts/blast.gd")
const Slime = preload("res://scripts/slime.gd")

signal died(zombie: Node, reward: int)

const TILE := 32
const PLAYER_RADIUS := 12.0

const TINTS := {
	"health": Color(0.28, 0.50, 0.30),
	"damage": Color(0.78, 0.25, 0.25),
	"attack_speed": Color(0.88, 0.55, 0.20),
	"speed": Color(0.88, 0.82, 0.25),
	"vision": Color(0.30, 0.52, 0.90),
	"slow": Color(0.55, 0.35, 0.85),
}

var stats: RefCounted
var grid: Node2D
var player: Node2D
var push := Vector2.ZERO          # separation from other zombies, set by the horde

var _natural_mult := Config.get_float("zombie.natural_damage_mult", 2.5)
var _water_share := Config.get_float("zombie.water_slow_share", 0.5)
var _armor_shot := -1                 # the shot that already paid this zombie's armour
var _goal_core := false               # heading for the core instead of the player
var field: RefCounted                 # the shared route map (flowfield.gd); null = plan alone
var _recheck := 0.0
var _path: Array[Vector2i] = []
var _replan := 0.0
var _plan_cell := Vector2i(1 << 20, 1 << 20)   # the cell the goal was in when the route was planned
var _since_plan := 0.0
var _direct := false                  # a clear straight line to the goal: walk at it, not at the old route
var _direct_t := 0.0
var _plan_player_pos := Vector2.ZERO   # where the player was when the route was planned
var _stuck_pos := Vector2.ZERO
var _stuck_time := 0.0
var _attack_cd := 0.0
var _attacking := false
var _hp := 1.0
var _dead := false
var _face := Vector2.RIGHT
var _face_angle := 0.0         # smoothed heading, what is actually drawn
var _walk := 0.0               # walk-cycle phase
var _lunge := 0.0              # 1 right after a hit, fades to 0
var _hurt := 0.0               # red flash timer
var _kb := Vector2.ZERO        # knockback velocity (real movement)
var _squash := 0.0             # recoil animation, 1 right after being hit
var _kb_dir := Vector2.RIGHT
var _kb_immune := 0.0          # after a shove it cannot be shoved again for a moment (no infinite stalling)
var _headshot_fx := 0.0
var fallback_plans := 0           # how often it had to plan without the route map (debug)
var near := true                  # on or near the screen; the horde updates it. Off-screen zombies are not redrawn
var rush_left := 0.0              # just spawned far away: runs fast for a moment to reach the action
var buff := 1.0                   # horde-leader aura: x stats while inside it (set by the horde)
var _hp_max := 1.0
var _buffed_hp := false
var _last_headshot := false


func setup(s: RefCounted, g: Node2D, p: Node2D) -> void:
	stats = s
	grid = g
	player = p


func _ready() -> void:
	add_to_group("zombie")
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	collision_layer = 4              # layer 3: zombies
	collision_mask = 1 | 16          # walls and gates only: the player still blocks nothing for them, they stop on their own when in reach (and the player collides with them)
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = stats.radius
	shape.shape = circle
	add_child(shape)
	_hp = stats.health
	_hp_max = stats.health
	_replan = randf() * 0.3          # so zombies do not all plan on the same frame


## Called by the horde each time a leader's aura covers this zombie.
func set_buff(m: float) -> void:
	buff = m
	if m > 1.0 and not _buffed_hp:
		_buffed_hp = true            # the extra health stays once earned
		_hp *= m
		_hp_max *= m


func apply_damage(amount: float) -> void:
	hit(amount, Vector2.ZERO, 0.0, false)


## Damage plus a shove away from the shot. A headshot is just a kill with a flash.
func headshot_immune() -> bool:
	return stats.headshot_immune


func hit(amount: float, dir: Vector2, knockback: float, headshot: bool, armor_ignore := 0.0, shot := 0) -> void:
	if _dead:
		return
	if stats.knockback_immune or _kb_immune > 0.0:
		knockback = 0.0
	if stats.armor > 0.0 and not headshot and not (shot > 0 and shot == _armor_shot):
		amount = Armor.reduce(amount, stats.armor, armor_ignore)     # armour is paid once per zombie per shot
		_armor_shot = shot
	_hp -= amount
	_hurt = 0.18
	var au := get_tree().get_first_node_in_group("audio")
	if au != null and amount > 0.0 and visible:
		au.zombie_hurt(global_position, headshot)
	_squash = 1.0
	if headshot:
		_headshot_fx = 0.35
	if knockback > 0.0 and dir != Vector2.ZERO:
		_kb_dir = dir.normalized()
		var tiles := float(Config.get_float("knockback_max_tiles", 2.0))
		knockback = minf(knockback, tiles * float(TILE))       # a shove never carries further than this
		_kb = _kb_dir * knockback * 14.0       # decays at 14/s, so it travels about `knockback` px
		_kb_immune = float(Config.get_float("knockback_immunity", 1.2))
	if _hp <= 0.0:
		_dead = true
		_last_headshot = headshot
		_spawn_corpse()
		_death_effect()
		died.emit(self, stats.reward)
		queue_free()
	else:
		queue_redraw()


## The falling-over animation. Zombies the player cannot see (hidden by the fog or the crowd cap) skip it.
func _spawn_corpse() -> void:
	var host := get_parent()
	if host == null or not visible or stats.variant == "exploder":
		return
	var base := Color(0.46, 0.64, 0.40)
	if stats.dominant != "":
		base = base.lerp(TINTS[stats.dominant], 0.45)
	var kind_pic := _picture_is_kind()
	var mod := Color.WHITE
	if not kind_pic:
		mod = Color(base.lightened(0.15).r * 1.25, base.lightened(0.15).g * 1.25, base.lightened(0.15).b * 1.25, 1.0)
	var blood := Color(0.55, 0.08, 0.06)
	if stats.variant == "toxic" or stats.variant == "gas":
		blood = Color(0.45, 0.8, 0.15)
	var pic_size: float = stats.radius * Config.get_float("zombie.sprite_scale", 3.6)
	var Fx = load("res://scripts/fx.gd")
	Fx.corpse(host, global_position, _picture(), mod, pic_size, _face_angle, _kb_dir, blood, _last_headshot, stats.radius)


func _death_effect() -> void:
	var host := get_parent()
	if host == null:
		return
	var d: Dictionary = Config.scaling("variants.kinds.%s" % stats.variant, {})
	match stats.variant:
		"exploder":
			var zs: Array = host.zombies() if host.has_method("zombies") else []
			Blast.explode(host, global_position, float(d.get("explosion_radius", 70.0)),
					stats.damage * float(d.get("damage_mult", 2.0)), float(d.get("block_mult", 4.0)),
					grid, player, zs, self)
		"toxic":
			var pool := Slime.new()
			pool.position = global_position
			pool.player = player
			pool.life = float(d.get("seconds", 5.0))
			pool.dps = stats.damage * float(d.get("dot_share", 0.25))
			pool.slow = stats.slow * float(d.get("slow_share", 0.5))
			pool.grid = grid
			pool.block_dps = _corrode_dps()
			host.add_child(pool)
		"gas":
			var cloud := Slime.new()
			cloud.position = global_position
			cloud.player = player
			cloud.life = float(d.get("cloud_seconds", 6.0))
			cloud.radius = float(d.get("cloud_radius", 80.0))
			cloud.hp_share = float(d.get("hp_share_per_second", 0.04))
			cloud.dps = 0.0
			cloud.slow = 0.0
			cloud.gas = true
			cloud.grid = grid
			cloud.block_dps = _corrode_dps()
			host.add_child(cloud)


func _physics_process(delta: float) -> void:
	if _dead:
		return
	_attack_cd = maxf(0.0, _attack_cd - delta)
	rush_left = maxf(0.0, rush_left - delta)
	_hurt = maxf(0.0, _hurt - delta)
	_squash = maxf(0.0, _squash - delta * 7.0)
	_headshot_fx = maxf(0.0, _headshot_fx - delta)
	_kb_immune = maxf(0.0, _kb_immune - delta)
	if _kb.length() > 8.0:
		# Being shoved: no thinking, just the knockback sliding it away.
		_kb *= exp(-14.0 * delta)
		velocity = _kb
		move_and_slide()
		if visible and near:
			queue_redraw()
		return
	_kb = Vector2.ZERO
	# Turn smoothly toward where it is going; the legs-and-arms cycle runs with its speed.
	_face_angle = lerp_angle(_face_angle, _face.angle(), minf(1.0, delta * 12.0))
	_walk += delta * velocity.length() * 0.09
	_lunge = maxf(0.0, _lunge - delta * 5.0)
	if visible and near:
		queue_redraw()            # zombies lost in the fog or off-screen are not drawn at all

	# 1. Player in reach: stop and hit them.
	var to_player := player.global_position - global_position
	if to_player.length() <= stats.radius + PLAYER_RADIUS + 6.0 and not player.is_dead():
		velocity = Vector2.ZERO
		_face = to_player.normalized()
		if _attack_cd <= 0.0:
			_attack_cd = 1.0 / (stats.attack_speed * buff)
			_lunge = 1.0
			var au := get_tree().get_first_node_in_group("audio")
			if au != null and visible:
				au.zombie_attack(global_position)
			player.apply_damage(stats.damage * buff, global_position, true)
			player.apply_slow(stats.slow, Config.get_float("zombie.slow_seconds", 1.5))
		return

	# 1b. Heading for the core and it is in reach: stop and hit it.
	if _goal_core:
		var core: Node2D = get_parent().core_node
		if core != null and core.distance_to(global_position) <= stats.radius + 8.0:
			velocity = Vector2.ZERO
			_face = (core.position - global_position).normalized()
			_attacking = true
			if _attack_cd <= 0.0:
				_attack_cd = 1.0 / (stats.attack_speed * buff)
				_lunge = 1.0
				var au3 := get_tree().get_first_node_in_group("audio")
				if au3 != null and visible:
					au3.block_hit(global_position, "metal")
				core.hit(stats.damage * buff * stats.block_mult * Config.get_float("zombie.core_damage_mult", 1.0))
			return

	# 2. Plan a short route. It sticks with that route until the route runs out,
	# the player moves far away, it gets stuck, or a long fallback timer fires,
	# and never replans while it is busy breaking a block. Sticking to the route
	# is what lets it walk along a wall to a gap instead of turning back midway.
	_stuck_time += delta
	if _stuck_time >= 1.0:
		if not _attacking and not _path.is_empty() and global_position.distance_to(_stuck_pos) < 6.0:
			_path.clear()
		_stuck_pos = global_position
		_stuck_time = 0.0
	_replan -= delta
	_since_plan += delta
	var moved_far := _goal_pos().distance_to(_plan_player_pos) > TILE * 4.0
	# The goal changing cell is enough to look again (at most 5 times a second), so a zombie that can
	# see the player follows them instead of running to where they stood.
	var moved_cell: bool = _since_plan >= 0.2 and grid.world_to_cell(_goal_pos()) != _plan_cell
	if _path.is_empty() or (not _attacking and (_replan <= 0.0 or moved_far or moved_cell)):
		_plan()
	_attacking = false
	if _path.is_empty():
		velocity = push * stats.speed * 0.6
		move_and_slide()
		return

	# 3. Drop the cells it has already reached.
	while not _path.is_empty() and not grid.has_block(_path[0]) \
			and global_position.distance_to(_center(_path[0])) < 8.0:
		_path.remove_at(0)
	if _path.is_empty():
		return

	# 4. Next cell is a block: break it. Otherwise walk.
	var next := _path[0]
	var aim: Vector2
	if grid.has_block(next):
		if _near_block(next):
			# Chewing is not a commitment: twice a second ask again whether a better way exists
			# (you moved, a gap opened). If the best route no longer starts with this block, drop it.
			_recheck -= delta
			if _recheck <= 0.0 and _goal_field() != null:
				_recheck = 0.5
				var bf2: float = (stats.speed / TILE) / maxf(stats.damage * stats.attack_speed, 0.001)
				var gf := _goal_field()
				var better: Array[Vector2i] = gf.path(grid.world_to_cell(global_position), bf2, 10) if gf != null else []
				if not better.is_empty() and better[0] != next:
					_path = better
					_attacking = false
					return
			_attacking = true
			velocity = Vector2.ZERO
			_face = (_center(next) - global_position).normalized()
			if _attack_cd <= 0.0:
				_attack_cd = 1.0 / (stats.attack_speed * buff)
				_lunge = 1.0
				var dmg: float = stats.damage * buff * stats.block_mult * Config.get_float("zombie.block_damage_mult", 1.6)
				if grid.is_natural(next):
					dmg *= _natural_mult
				var mat: String = grid.sound_material(next)
				grid.damage_block(next, dmg)
				_area_hit(next, dmg)
				var au2 := get_tree().get_first_node_in_group("audio")
				if au2 != null:
					if grid.has_block(next):
						au2.block_hit(_center(next), mat)
					else:
						au2.block_break(_center(next), mat)
			return
		aim = _center(next)
	else:
		aim = _waypoint()
		_direct_t -= delta
		if _direct_t <= 0.0:                                  # checked ten times a second, not every frame
			_direct_t = 0.1
			var gp := _goal_pos()
			_direct = global_position.distance_to(gp) < 520.0 and _clear_line(global_position, gp)
		if _direct:
			aim = _goal_pos()

	var dir := (aim - global_position).normalized()
	_face = dir
	velocity = dir * stats.speed * buff * _adrenaline() * (1.0 - (1.0 - grid.speed_mult_at(global_position)) * _water_share) * (Config.get_float("zombie.rush_mult", 5.0) if rush_left > 0.0 else 1.0) + push * stats.speed * 0.6
	move_and_slide()


## Player first. It heads for the core when the core is nearer than the player and the player
## is far away (or down), so a kiting player cannot drag the whole horde around forever.
## Speed multiplier from adrenaline: kinds that have it sprint once they are hurt badly enough.
func _adrenaline() -> float:
	if stats.adrenaline_below > 0.0 and _hp <= _hp_max * stats.adrenaline_below:
		return stats.adrenaline_speed
	return 1.0


func _pick_goal() -> void:
	var h := get_parent()
	_goal_core = false
	if h == null or not h.get("core_placed") or h.get("core_field") == null:
		return
	if player.is_dead():
		_goal_core = true
		return
	var dp := global_position.distance_to(player.global_position)
	var dc := global_position.distance_to(h.core_pos)
	if stats.block_mult > 1.0 and Config.get_bool("zombie.siege_core_first", true):
		_goal_core = true                       # siege zombies go for the core before the player
		return
	_goal_core = dc < dp and dp > Config.get_float("zombie.core_player_far", 640.0)


func _goal_pos() -> Vector2:
	return get_parent().core_pos if _goal_core else player.global_position


func _goal_field() -> RefCounted:
	return get_parent().core_field if _goal_core else field


## The swing reaches past the block it aims at: a strip 2 tiles long in front, 1 tile wide plus half a tile
## either side. Blocks in it (other than the aimed one) take a share of the damage.
func _area_hit(aimed: Vector2i, dmg: float) -> void:
	var dir := (_center(aimed) - global_position).normalized()
	if dir == Vector2.ZERO:
		return
	var length := Config.get_float("zombie.area_attack_length_tiles", 2.0) * TILE
	var half := Config.get_float("zombie.area_attack_half_width_tiles", 1.0) * TILE
	var share := Config.get_float("zombie.area_attack_share", 0.5)
	var side := Vector2(-dir.y, dir.x)
	var c0: Vector2i = grid.world_to_cell(global_position)
	var n := int(ceil((length + half) / TILE)) + 1
	for x in range(-n, n + 1):
		for y in range(-n, n + 1):
			var c: Vector2i = c0 + Vector2i(x, y)
			if c == aimed or not grid.has_block(c) or grid.is_permanent(c):
				continue
			var rel := _center(c) - global_position
			var fwd := rel.dot(dir)
			if fwd < 0.0 or fwd > length + TILE * 0.5 or absf(rel.dot(side)) > half:
				continue
			grid.damage_block(c, dmg * share)


func _corrode_dps() -> float:
	return stats.damage * stats.attack_speed * Config.get_float("zombie.block_damage_mult", 1.6) * Config.get_float("zombie.corrode_share", 0.1)


func _plan() -> void:
	_since_plan = 0.0
	_pick_goal()
	_plan_cell = grid.world_to_cell(_goal_pos())
	var gfield := _goal_field()
	if gfield != null:
		var bf: float = (stats.speed / TILE) / maxf(stats.damage * stats.attack_speed, 0.001)
		var route: Array[Vector2i] = gfield.path(grid.world_to_cell(global_position), bf, 10)
		if not route.is_empty():
			_path = route
			_plan_player_pos = _goal_pos()
			_replan = 3.0 + randf()
			return
	fallback_plans += 1
	var radius := maxi(1, roundi(stats.vision))
	_path = Pathing.plan(grid, grid.world_to_cell(global_position), _goal_pos(),
			radius, stats.damage * stats.attack_speed / Config.get_float("zombie.break_cost_mult", 2.0), stats.speed / TILE)
	_plan_player_pos = _goal_pos()
	_replan = (0.5 if field != null else 10.0) + randf() * 2.0     # with a route map, look again soon


func _center(c: Vector2i) -> Vector2:
	return (Vector2(c) + Vector2(0.5, 0.5)) * TILE


## Is the zombie close enough to hit the block?
func _near_block(c: Vector2i) -> bool:
	var center := _center(c)
	var dx := maxf(absf(global_position.x - center.x) - TILE * 0.5, 0.0)
	var dy := maxf(absf(global_position.y - center.y) - TILE * 0.5, 0.0)
	return Vector2(dx, dy).length() <= stats.radius + 4.0


## Walks to the furthest cell on its route it can see in a straight line, so it
## moves in straight lines across open ground instead of in stair steps.
func _waypoint() -> Vector2:
	var furthest := 0
	for i in range(1, mini(_path.size(), 8)):
		if grid.has_block(_path[i]):
			break
		if not _clear_line(global_position, _center(_path[i])):
			break
		furthest = i
	for i in furthest:
		_path.remove_at(0)          # cells it is cutting across are done
	return _center(_path[0])


func _clear_line(a: Vector2, b: Vector2) -> bool:
	var dir := (b - a)
	var length := dir.length()
	if length < 1.0:
		return true
	dir /= length
	var side: Vector2 = Vector2(-dir.y, dir.x) * (stats.radius * 0.8)
	var t := 0.0
	while t <= length:
		var p := a + dir * t
		if grid.has_block(grid.world_to_cell(p)) \
				or grid.has_block(grid.world_to_cell(p + side)) \
				or grid.has_block(grid.world_to_cell(p - side)):
			return false
		t += 10.0
	return true


func _draw() -> void:
	if stats == null:
		return
	var base := Color(0.46, 0.64, 0.40)
	if stats.dominant != "":
		base = base.lerp(TINTS[stats.dominant], 0.45)
	if stats.variant != "":
		var vc: Array = Config.scaling("variants.kinds.%s.color" % stats.variant, [0.5, 0.5, 0.5])
		base = Color(vc[0], vc[1], vc[2])
	if _hurt > 0.0:
		base = base.lerp(Color(1.0, 0.15, 0.15), 0.75)
	var recoil := -_kb_dir * _squash * 4.0
	draw_set_transform(recoil, 0.0, Vector2.ONE)
	var r: float = stats.radius
	var fwd := Vector2.from_angle(_face_angle)
	var side := Vector2(-fwd.y, fwd.x)
	var pic: Texture2D = _picture()
	if pic != null:
		_kind_art = _picture_is_kind()
		_draw_picture(pic, base, r, recoil, fwd)
		return
	var skin := base.lightened(0.12)
	var cloth := base.darkened(0.25)
	# Arms: reach forward, swing while walking, thrust on a hit.
	for s2 in [-1.0, 1.0]:
		var swing := sin(_walk + (0.0 if s2 > 0.0 else PI)) * 3.0
		var reach := r * 0.75 + 5.0 + _lunge * 6.0 + swing
		var shoulder: Vector2 = side * s2 * r * 0.78
		var hand: Vector2 = shoulder + fwd * reach + side * s2 * (1.0 - _lunge) * 1.5
		draw_line(shoulder, hand, cloth, 4.0)
		draw_circle(hand, 2.6, skin)
	# Torso (squashed slightly across the shoulders), then the head on top.
	draw_set_transform(recoil, _face_angle, Vector2(0.85, 1.0))
	draw_circle(Vector2.ZERO, r, cloth)
	draw_set_transform(recoil, 0.0, Vector2.ONE)
	var bob := sin(_walk * 2.0) * 0.8
	var head: Vector2 = fwd * (r * 0.28 + bob)
	draw_circle(head, r * 0.68, base)
	draw_arc(head, r * 0.68, 0.0, TAU, 16, base.darkened(0.55), 1.5)
	for s2 in [-1.0, 1.0]:
		draw_circle(head + fwd * r * 0.28 + side * s2 * r * 0.28, 1.7, Color(0.95, 0.15, 0.15))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_variant_mark(r, fwd, head)
	if _headshot_fx > 0.0:
		draw_arc(Vector2.ZERO, r + 6.0 + (0.35 - _headshot_fx) * 30.0, 0.0, TAU, 16, Color(1.0, 0.9, 0.2, _headshot_fx * 2.5), 2.0)
	if _hp < _hp_max:
		var w: float = stats.radius * 2.0
		var y: float = -stats.radius - 7.0
		draw_rect(Rect2(-w * 0.5, y, w, 3.0), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(-w * 0.5, y, w * clampf(_hp / _hp_max, 0.0, 1.0), 3.0), Color(0.85, 0.25, 0.25))


## The zombie picture (sprites/zombie.png, replaceable by mods); null draws the shapes below instead.
## It faces right and its skin is near-white: the zombie's colour multiplies it.
static var _pics := {}


## Kind-specific picture (sprites/zombie_<kind>.png) when there is one, else the base zombie picture.
func _picture() -> Texture2D:
	var kind: String = stats.variant if stats != null else ""
	if not _pics.has(kind):
		var tex: Texture2D = null
		if kind != "":
			tex = Config.load_sprite("zombie_%s.png" % kind)
		_pics[kind] = tex if tex != null else Config.load_sprite("zombie.png")
	return _pics[kind]


func _picture_is_kind() -> bool:
	return stats != null and stats.variant != "" and Config.load_sprite("zombie_%s.png" % stats.variant) != null


var _kind_art := false


func _draw_picture(pic: Texture2D, base: Color, r: float, recoil: Vector2, fwd: Vector2) -> void:
	var size := r * Config.get_float("zombie.sprite_scale", 3.6)       # same world size at any resolution
	var sway := sin(_walk) * 0.09
	var lunge := 1.0 + _lunge * 0.12
	draw_set_transform(recoil, _face_angle + sway, Vector2(lunge, 1.0))
	var tint := base.lightened(0.15)
	var mod := Color(tint.r * 1.25, tint.g * 1.25, tint.b * 1.25, 1.0)
	if _kind_art:                                  # kind pictures are painted in their own colours
		mod = Color.WHITE if _hurt <= 0.0 else Color(1.0, 0.55, 0.55)
	draw_texture_rect(pic, Rect2(Vector2(-size, -size) * 0.5, Vector2(size, size)), false, mod)
	draw_set_transform(recoil, 0.0, Vector2.ONE)
	var side := Vector2(-fwd.y, fwd.x)
	if not _kind_art:
		for s2 in [-1.0, 1.0]:                   # eyes glow red (the base picture's eyes are plain white)
			draw_circle(fwd * r * 0.62 + side * s2 * r * 0.28, 1.6, Color(0.95, 0.15, 0.15))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _kind_art:
		_draw_variant_aura(r, fwd)
	else:
		_draw_variant_mark(r, fwd, fwd * (r * 0.3))
	if _headshot_fx > 0.0:
		draw_arc(Vector2.ZERO, r + 6.0 + (0.35 - _headshot_fx) * 30.0, 0.0, TAU, 16, Color(1.0, 0.9, 0.2, _headshot_fx * 2.5), 2.0)
	if _hp < _hp_max:
		var w: float = stats.radius * 2.0
		var y: float = -stats.radius - 7.0
		draw_rect(Rect2(-w * 0.5, y, w, 3.0), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(-w * 0.5, y, w * clampf(_hp / _hp_max, 0.0, 1.0), 3.0), Color(0.85, 0.25, 0.25))


## With kind pictures only the moving effects are drawn on top (auras, speed lines, the blinking glow).
func _draw_variant_aura(r: float, fwd: Vector2) -> void:
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.005)
	match stats.variant:
		"juggernaut":
			if _adrenaline() > 1.0:                  # adrenaline: a red glow that throbs
				var th := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.02)
				draw_circle(Vector2.ZERO, r + 4.0, Color(1.0, 0.1, 0.05, 0.22 + 0.18 * th))
				draw_arc(Vector2.ZERO, r + 7.0, 0.0, TAU, 28, Color(1.0, 0.25, 0.15, 0.6 + 0.3 * th), 3.0)
			else:
				draw_arc(Vector2.ZERO, r + 9.0, 0.0, TAU, 24, Color(0.6, 0.7, 1.0, 0.15 + 0.2 * pulse), 1.5)
		"leader":
			draw_arc(Vector2.ZERO, r + 8.0, 0.0, TAU, 24, Color(0.8, 0.5, 1.0, 0.2 + 0.25 * pulse), 1.5)
		"sprinter":
			for i in 3:
				draw_line(-fwd * (r + 3.0 + i * 4.0) + Vector2(-fwd.y, fwd.x) * (i - 1) * 4.0,
						-fwd * (r + 9.0 + i * 4.0) + Vector2(-fwd.y, fwd.x) * (i - 1) * 4.0, Color(1, 1, 0.6, 0.6), 2.0)
		"exploder":
			var f := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.016)
			draw_arc(Vector2.ZERO, r + 2.0, 0.0, TAU, 20, Color(1.0, 0.4, 0.1, 0.25 + 0.4 * f), 2.0)
		"toxic":
			draw_circle(Vector2.ZERO, r + 5.0, Color(0.5, 1.0, 0.2, 0.12 + 0.08 * pulse))
		"gas":
			draw_circle(Vector2.ZERO, r + 8.0, Color(0.75, 0.95, 0.2, 0.10 + 0.08 * pulse))


## A small marker so each special kind can be told apart at a glance.
func _draw_variant_mark(r: float, fwd: Vector2, head: Vector2) -> void:
	match stats.variant:
		"tank":
			draw_arc(Vector2.ZERO, r + 1.5, 0.0, TAU, 20, Color(0.1, 0.12, 0.1), 3.0)
		"juggernaut":
			draw_arc(Vector2.ZERO, r + 1.5, 0.0, TAU, 24, Color(0.78, 0.82, 0.9), 3.5)
			draw_arc(Vector2.ZERO, r + 5.0, 0.0, TAU, 24, Color(0.35, 0.38, 0.45), 2.5)
			draw_arc(head, r * 0.8, fwd.angle() - 1.2, fwd.angle() + 1.2, 8, Color(0.95, 0.95, 1.0), 3.0)
			var pulse2 := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.005)
			draw_arc(Vector2.ZERO, r + 9.0, 0.0, TAU, 24, Color(0.6, 0.7, 1.0, 0.15 + 0.2 * pulse2), 1.5)
		"armored":
			draw_arc(Vector2.ZERO, r + 1.5, fwd.angle() - 1.1, fwd.angle() + 1.1, 10, Color(0.85, 0.9, 1.0), 3.0)
			draw_arc(Vector2.ZERO, r + 1.5, fwd.angle() + PI - 1.1, fwd.angle() + PI + 1.1, 10, Color(0.85, 0.9, 1.0), 3.0)
		"sprinter":
			for i in 3:
				draw_line(-fwd * (r + 3.0 + i * 4.0) + Vector2(-fwd.y, fwd.x) * (i - 1) * 4.0,
						-fwd * (r + 9.0 + i * 4.0) + Vector2(-fwd.y, fwd.x) * (i - 1) * 4.0, Color(1, 1, 0.6, 0.6), 2.0)
		"leader":
			var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.005)
			draw_arc(head, r * 0.85, 0.0, TAU, 12, Color(1.0, 0.85, 0.2), 2.0)
			draw_arc(Vector2.ZERO, r + 8.0, 0.0, TAU, 24, Color(0.8, 0.5, 1.0, 0.2 + 0.25 * pulse), 1.5)
		"demolisher":
			draw_arc(head, r * 0.72, fwd.angle() + PI * 0.55, fwd.angle() + PI * 1.45, 10, Color(0.85, 0.85, 0.2), 4.0)
		"exploder":
			var f := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.016)
			draw_circle(head - fwd * r * 0.5, 2.5 + f * 2.0, Color(1.0, 0.8, 0.2, 0.7 + 0.3 * f))
			draw_arc(Vector2.ZERO, r + 2.0, 0.0, TAU, 20, Color(1.0, 0.4, 0.1, 0.6), 2.0)
		"gas":
			draw_arc(Vector2.ZERO, r + 4.0, 0.0, TAU, 20, Color(0.8, 1.0, 0.3, 0.5), 2.0)
		"toxic":
			draw_circle(Vector2.ZERO, r + 5.0, Color(0.5, 1.0, 0.2, 0.18))
			draw_circle(Vector2(r * 0.4, -r * 0.5), 2.2, Color(0.8, 1.0, 0.3))
			draw_circle(Vector2(-r * 0.5, r * 0.3), 1.8, Color(0.8, 1.0, 0.3))
