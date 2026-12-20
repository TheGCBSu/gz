extends CharacterBody2D
## The player: moves, aims, shoots, reloads. Infinite ammo, finite magazine.
## Input comes in from outside through move_input and aim_input.

const BulletScript = preload("res://scripts/bullet.gd")
const WeaponData = preload("res://scripts/weapon_data.gd")
const Armor = preload("res://scripts/armor.gd")
const Config = preload("res://scripts/config.gd")
const SessionScript = preload("res://scripts/session.gd")

signal ammo_changed
signal health_changed
signal weapon_changed(index: int)
signal died

const RADIUS := 12.0
const SLOTS := 10          # gun inventory; the hotbar shows four of them

var move_input := Vector2.ZERO   # -1..1 on each axis
var aim_input := Vector2.ZERO    # direction; longer than 0.3 means "fire"
var move_speed := 220.0
var max_health := 100.0
var health := 100.0
var bullet_parent: Node = null

var weapons: Array = []          # WeaponData or null, SLOTS entries
var ammo: Array[int] = []
var current := 0

var _cooldown := 0.0
var cast_left := 0.0               # a medkit being used: no shooting until it finishes
var _cast_heal := 0.0
var _reload_left := 0.0
var _facing := Vector2.RIGHT
var _toxic_left := 0.0
var _toxic_dmg := 0.0
var _toxic_slow := 0.0
var _toxic_tick := 0.0
var armor := 0.0                  # flat damage off every zombie hit (armor.gd)
var _shot_counter := 0
var _dead := false
var _prot := 0.0                 # brief invulnerability after respawning
var trigger_factor := 1.0         # share of the gun's firing speed the player can use (stat points)
var vision_tiles := 5.0          # how far the player sees at night, in tiles (stat points add to it)
var headshot_chance := 0.0       # 0..0.25, from headshot levels
var body_texture_name := "marine:male:Forest"
var _slow := 0.0                 # current movement slow (0..1), the strongest hit wins
var _slow_left := 0.0
var _hurt := 0.0                 # red flash timer
var _kb := Vector2.ZERO          # knockback velocity
var invulnerable := false        # mod sandbox god mode
var show_aim := false            # aim line, set by main at night
var _aim_len := 0.0              # distance from the muzzle to the first wall
var _swap_t := 1.0               # 0..1, gun raise animation after switching
var _textures := {}              # sprite file name -> Texture2D (or null if missing)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING   # top-down, no gravity
	collision_layer = 2          # layer 2: player
	collision_mask = 1 | 4       # walls + zombies (gates are not in the mask: walk through)
	max_health = Config.get_float("player.health", 100.0)
	health = max_health
	move_speed = Config.get_float("player.speed", 220.0)
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = RADIUS
	shape.shape = circle
	add_child(shape)


func set_weapons(list: Array) -> void:
	weapons = list.duplicate()
	while weapons.size() < SLOTS:
		weapons.append(null)
	ammo.clear()
	for w in weapons:
		ammo.append(w.magazine_size if w != null else 0)
	current = 0
	_reload_left = 0.0
	ammo_changed.emit()
	weapon_changed.emit(current)


## Puts a gun in the first free slot. Returns false when the hotbar is full.
func give_weapon(w: WeaponData) -> bool:
	for i in weapons.size():
		if weapons[i] == null:
			weapons[i] = w
			ammo[i] = w.magazine_size
			weapon_changed.emit(current)
			ammo_changed.emit()
			return true
	return false


## Swaps the gun in a slot (an evolved gun) and refills its magazine.
func replace_weapon(index: int, w: WeaponData) -> void:
	weapons[index] = w
	ammo[index] = w.magazine_size
	weapon_changed.emit(current)
	ammo_changed.emit()


## Applies stat points: health, vision and trigger speed.
func apply_stat_points(health_pts: int, vision_pts: int, trigger_pts: int, headshot_lvls := 0, armor_pts := 0) -> void:
	var step := float(Config.progression("stat_step", 0.10))
	var base_hp := Config.get_float("player.health", 100.0)
	max_health = base_hp * (1.0 + step * health_pts)
	health = max_health
	var vision_values: Array = Config.progression("stats.vision.values", [])
	var base_tiles := float(Config.progression("vision_base_tiles", 5.0))
	if vision_pts <= 0:
		vision_tiles = base_tiles
	elif not vision_values.is_empty():
		vision_tiles = float(vision_values[mini(vision_pts, vision_values.size()) - 1])
	else:
		vision_tiles = base_tiles + float(Config.progression("vision_per_point_tiles", 0.5)) * vision_pts
	headshot_chance = minf(0.25, float(headshot_lvls) * float(Config.progression("headshot_per_level", 0.01)))
	trigger_factor = minf(1.0, float(Config.progression("trigger_base", 0.6)) + step * trigger_pts)
	var armor_values: Array = Config.progression("stats.armor.values", [])
	armor = 0.0 if armor_pts <= 0 or armor_values.is_empty() else float(armor_values[mini(armor_pts, armor_values.size()) - 1])
	health_changed.emit()


func current_weapon() -> WeaponData:
	if current < 0 or current >= weapons.size():
		return null
	return weapons[current]


func is_reloading() -> bool:
	return _reload_left > 0.0


func is_dead() -> bool:
	return _dead


func switch_weapon(index: int) -> void:
	if index == current or index < 0 or index >= weapons.size():
		return
	if weapons[index] == null:
		return
	current = index
	_reload_left = 0.0
	_cooldown = 0.2
	_swap_t = 0.0
	weapon_changed.emit(current)
	ammo_changed.emit()


func start_reload() -> void:
	var w: WeaponData = current_weapon()
	if _dead or w == null or is_reloading() or ammo[current] >= w.magazine_size:
		return
	_reload_left = w.reload_time
	ammo_changed.emit()


## Full health and full magazines, and alive again. Called at the start of each day.
func reset_for_day() -> void:
	_dead = false
	_toxic_left = 0.0
	health = max_health
	_reload_left = 0.0
	for i in weapons.size():
		if weapons[i] != null:
			ammo[i] = weapons[i].magazine_size
	health_changed.emit()
	ammo_changed.emit()


## A slow lasts a moment and does not stack: while one is active only a stronger
## one replaces it (a weaker one is ignored), and an equal one refreshes the timer.
## Water halves your speed (caves).
func _ground_mult() -> float:
	var g := get_tree().get_first_node_in_group("grid")
	return g.speed_mult_at(global_position) if g != null else 1.0


func facing() -> Vector2:
	return _facing


## Poison from a toxic pool: `dmg` every half second and a slow, for `seconds` after
## the last time you touched the pool. It refreshes (does not stack) and the stronger one wins.
func apply_toxic(dmg: float, slow_pct: float, seconds: float) -> void:
	if _toxic_left <= 0.0 or dmg >= _toxic_dmg:
		_toxic_dmg = dmg
		_toxic_slow = slow_pct
	_toxic_left = seconds
	apply_slow(slow_pct, 0.6)


## Starts a medkit: after `seconds` of casting (no shooting meanwhile) you heal `share` of your max health.
## False when it cannot be used now (dead, already casting, or at full health).
func use_medkit(share: float, seconds: float) -> bool:
	if is_dead() or cast_left > 0.0 or health >= max_health:
		return false
	cast_left = seconds
	_cast_heal = max_health * share
	return true


func is_poisoned() -> bool:
	return _toxic_left > 0.0


func apply_slow(pct: float, seconds: float) -> void:
	if _slow_left <= 0.0 or pct >= _slow:
		_slow = pct
		_slow_left = seconds


func slow_amount() -> float:
	return _slow if _slow_left > 0.0 else 0.0


## Back on your feet at a position (respawn at the core): full health, two seconds of protection.
func revive(pos: Vector2) -> void:
	_dead = false
	position = pos
	velocity = Vector2.ZERO
	_toxic_left = 0.0
	_kb = Vector2.ZERO
	health = max_health
	_prot = 2.0
	health_changed.emit()


func apply_damage(amount: float, from_pos := Vector2.INF, armored := false) -> void:
	if _dead or invulnerable or _prot > 0.0:
		return
	if armored:
		amount = Armor.reduce(amount, armor)
	_hurt = 0.18
	var au := _audio()
	if au != null:
		au.player_hurt()
	if from_pos != Vector2.INF:
		_kb = (global_position - from_pos).normalized() * 260.0     # shove away from whatever hit us
	health = maxf(0.0, health - amount)
	health_changed.emit()
	if health <= 0.0:
		_dead = true
		velocity = Vector2.ZERO
		died.emit()


func _physics_process(delta: float) -> void:
	if _dead:
		queue_redraw()
		return
	_hurt = maxf(0.0, _hurt - delta)
	_prot = maxf(0.0, _prot - delta)
	if _toxic_left > 0.0:
		_toxic_left -= delta
		_toxic_tick += delta
		apply_slow(_toxic_slow, 0.3)
		if _toxic_tick >= 0.5:
			_toxic_tick = 0.0
			apply_damage(_toxic_dmg)
	_slow_left = maxf(0.0, _slow_left - delta)
	_kb = _kb.move_toward(Vector2.ZERO, 1500.0 * delta)
	velocity = move_input * move_speed * (1.0 - slow_amount()) * _ground_mult() + _kb
	move_and_slide()

	if aim_input.length() > 0.2:
		_facing = aim_input.normalized()
	elif move_input.length() > 0.2:
		_facing = move_input.normalized()

	_cooldown = maxf(0.0, _cooldown - delta)
	if cast_left > 0.0:
		cast_left -= delta
		if cast_left <= 0.0:
			cast_left = 0.0
			health = minf(max_health, health + _cast_heal)
			_cast_heal = 0.0
			health_changed.emit()
	_swap_t = minf(1.0, _swap_t + delta / 0.22)
	var w: WeaponData = current_weapon()
	if w != null:
		if _reload_left > 0.0:
			_reload_left -= delta
			if _reload_left <= 0.0:
				_reload_left = 0.0
				ammo[current] = w.magazine_size
				ammo_changed.emit()
		elif ammo[current] <= 0:
			start_reload()                       # auto reload on empty
		elif aim_input.length() > 0.3 and _cooldown <= 0.0 and cast_left <= 0.0:
			_shoot(w)
	if show_aim and w != null:
		_aim_len = w.bullet_range * 0.2 * clampf(w.laser_level, 1, w.laser_max_level)
		var g := get_tree().get_first_node_in_group("grid")
		if g != null:
			_aim_len = g.shot_distance(global_position + muzzle_offset(w), _facing, _aim_len)
	queue_redraw()


## Where bullets leave: the tip of the held gun, as an offset from the player. If a wall is between the
## body and that tip (the gun poking into a wall), it falls back to just in front of the body so a
## shot can never start on the far side of a thin wall.
func muzzle_offset(w: WeaponData) -> Vector2:
	var fallback := _facing * (RADIUS + 6.0)
	var tex: Texture2D = _texture_for(w.sprite) if w != null else null
	if tex == null:
		return fallback
	var poses: Dictionary = Config.data("poses.json")
	var pose: Dictionary = poses.get(w.pose, poses.get("handgun", {}))
	var gun_at: Array = pose.get("gun", [8, 0])
	var side := Vector2(-_facing.y, _facing.x)
	var tip := _facing * (float(gun_at[0]) + float(tex.get_width())) + side * float(gun_at[1])
	var g := get_tree().get_first_node_in_group("grid")
	if g != null and g.shot_distance(global_position, tip.normalized(), tip.length()) < tip.length() - 1.0:
		return fallback
	return tip


func _audio() -> Node:
	return get_tree().get_first_node_in_group("audio")


func _shoot(w: WeaponData) -> void:
	var au := _audio()
	if au != null:
		au.gun(w)
	_cooldown = 1.0 / (w.fire_rate * clampf(trigger_factor, 0.05, 1.0))
	ammo[current] -= 1
	_shot_counter += 1
	var hs_chance := minf(1.0, headshot_chance + w.headshot_bonus + w.laser_level * float(Config.progression("laser_headshot_per_level", 0.05)))
	for i in w.projectile_count:
		var angle := _facing.angle()
		if w.fan_degrees > 0.0 and i > 0:       # fan: shot 0 is the middle, the rest alternate right/left outward
			var rank := (i + 1) / 2
			var steps := (w.projectile_count) / 2           # = ceil((count - 1) / 2)
			var side := 1.0 if i % 2 == 1 else -1.0
			angle += deg_to_rad(side * w.fan_degrees * float(rank) / float(maxi(1, steps)))
		var b := BulletScript.new()
		b.setup(global_position + muzzle_offset(w), Vector2.from_angle(angle),
				w.bullet_speed, w.bullet_range, w.damage, w.color, int(round(w.pierce_bodies)),
				w.bullet_radius, w.knockback, hs_chance * (1.0 if i == 0 else 0.5))     # only the middle pellet gets the full chance
		b.armor_pierce = w.armor_pierce
		b.effect = w.effect
		b.blast_radius = w.blast_radius
		b.chain_range = w.chain_range
		if randf() < w.veer_chance:                  # a stray bullet drifts off the line the gun was aimed along
			b.set_veer(deg_to_rad(w.veer_degrees) * randf_range(-1.0, 1.0))
		b.shot_id = _shot_counter
		bullet_parent.add_child(b)
	ammo_changed.emit()


## Gun picture from the mods or res://sprites/ (null when missing).
func _texture_for(file: String) -> Texture2D:
	return Config.load_sprite(file)


func _draw() -> void:
	var w: WeaponData = current_weapon()
	if show_aim and not _dead and w != null:
		_draw_aim(w)
	# The soldier is a picture (so players can swap it); it turns to face the aim.
	var tint := Color.WHITE
	if _dead:
		tint = Color(0.5, 0.5, 0.55)
	elif _hurt > 0.0:
		tint = Color(1.0, 0.35, 0.35)
	var body: Texture2D = SessionScript.texture_for(body_texture_name)
	if body != null:
		# Pictures of any resolution are drawn at the same size in the world.
		var k := Config.get_float("player.sprite_size", 40.0) / maxf(1.0, maxf(body.get_width(), body.get_height()))
		var sz := body.get_size() * k
		draw_set_transform(Vector2.ZERO, _facing.angle(), Vector2.ONE)
		draw_texture_rect(body, Rect2(-sz * 0.5, sz), false, tint)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		draw_circle(Vector2.ZERO, RADIUS, Color(0.25, 0.65, 0.95) * tint)
	var tex: Texture2D = _texture_for(w.sprite) if w != null else null
	if tex != null:
		_draw_held_gun(w, tex, tint)
	if w != null and _reload_left > 0.0:
		var progress := 1.0 - _reload_left / w.reload_time
		draw_arc(Vector2.ZERO, RADIUS + 8.0, -PI / 2.0, -PI / 2.0 + TAU * progress, 24,
				Color(1.0, 0.85, 0.2), 3.0)
	if _toxic_left > 0.0:
		draw_arc(Vector2.ZERO, RADIUS + 6.0, 0.0, TAU, 20, Color(0.55, 1.0, 0.25, 0.8), 3.0)
	if slow_amount() > 0.0:
		draw_arc(Vector2.ZERO, RADIUS + 3.0, 0.0, TAU, 20, Color(0.4, 0.7, 1.0, 0.7), 2.0)


## The gun, and the soldier's arms holding it, placed by the gun's pose
## (data/poses.json, picked with "pose" in weapons.json).
## After a switch the gun slides out and swings up for a moment.
func _draw_held_gun(w: WeaponData, tex: Texture2D, tint: Color) -> void:
	var poses: Dictionary = Config.data("poses.json")
	var pose: Dictionary = poses.get(w.pose, poses.get("handgun", {}))
	var gun_at: Array = pose.get("gun", [8, 0])
	var fwd := _facing
	var side := Vector2(-fwd.y, fwd.x)             # the soldier's right-hand side
	var flip := -1.0 if _facing.x < 0.0 else 1.0     # the picture faces right; flip it when aiming left
	var raise := 1.0 - _swap_t
	var origin: Vector2 = fwd * (float(gun_at[0]) - raise * 8.0) + side * float(gun_at[1])
	var swing := raise * 0.9 * flip
	var glen := float(tex.get_width())
	var sleeve := Color(0.30, 0.36, 0.26) * tint
	var skin := Color(0.92, 0.76, 0.62) * tint
	var hand_pos: Array[Vector2] = []
	for h in pose.get("hands", []):
		var sgn := 1.0 if h.get("arm", "right") == "right" else -1.0
		var shoulder: Vector2 = side * 8.0 * sgn + fwd * 2.0
		var hp: Vector2 = origin + (fwd * float(h.get("at", 0.2)) * glen + side * float(h.get("side", 0.0))).rotated(swing)
		# the elbow bends outward, so a long reach reads as a bent arm and not one stretched line
		var reach := shoulder.distance_to(hp)
		var elbow := (shoulder + hp) * 0.5 + side * sgn * clampf(2.0 + reach * 0.16, 2.0, 7.0)
		var arm_line := PackedVector2Array([shoulder, elbow, hp])
		draw_polyline(arm_line, Color(0.1, 0.12, 0.08) * tint, 5.8, true)      # sleeve with a dark edge
		draw_polyline(arm_line, sleeve, 4.4, true)
		draw_circle(elbow, 2.2, sleeve)
		hand_pos.append(hp)
	for hp in hand_pos:                                   # a gloved-looking hand wrapped round the gun
		draw_circle(hp, 3.9, Color(0.12, 0.1, 0.08) * tint)
		draw_circle(hp, 3.0, skin)
		draw_circle(hp + fwd * 1.6, 1.5, skin.darkened(0.12))
	draw_set_transform(origin, _facing.angle() + swing, Vector2(1.0, flip))
	draw_texture(tex, Vector2(0.0, -tex.get_height() * 0.5), tint)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## One straight laser for every gun (no cone: the laser is the aim, and each level of
## it also adds headshot chance). Drawn over walls: bullets fly over them.
func _draw_aim(w: WeaponData) -> void:
	var start := muzzle_offset(w)
	var length := _aim_len
	var k := 1.0 if aim_input.length() > 0.3 else 0.7
	draw_polyline_colors(PackedVector2Array([start, start + _facing * length]),
			PackedColorArray([Color(1.0, 0.25, 0.25, 1.0 * k), Color(1.0, 0.25, 0.25, 0.0)]), 3.0)
