extends Node
## All of the game's sound. Other scripts call the small functions below (through the
## "audio" group); this node decides what is actually heard so it never turns to noise:
## every sound has a cooldown, far zombie groans are limited per direction, and only some
## zombies are vocal at all. Files: sounds/<name>.wav (see tools/make_sounds.py).

const Config = preload("res://scripts/config.gd")
const SessionScript = preload("res://scripts/session.gd")

var horde: Node
var player: Node2D

var _next := {}                # cooldown name -> time it may play again
var _sector_next := PackedFloat64Array()
var _pool: Array = []          # AudioStreamPlayer2D for one-shots
var _pool_i := 0
var _ambient: AudioStreamPlayer
var _crowd: AudioStreamPlayer
var _crowd_vol := -60.0
var _tick := 0.0
var _step_t := 0.0
var _rng := RandomNumberGenerator.new()
var enabled := true


func _ready() -> void:
	add_to_group("audio")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_sector_next.resize(8)
	for i in 16:
		var p := AudioStreamPlayer2D.new()
		p.max_distance = 1500.0
		p.attenuation = 1.0
		add_child(p)
		_pool.append(p)
	_ambient = AudioStreamPlayer.new()
	_ambient.volume_db = -16.0
	add_child(_ambient)
	_crowd = AudioStreamPlayer.new()
	_crowd.volume_db = -60.0
	add_child(_crowd)
	enabled = SessionScript.sound_on()
	apply_enabled()


func apply_enabled() -> void:
	AudioServer.set_bus_mute(0, not enabled)


func set_enabled(on: bool) -> void:
	enabled = on
	SessionScript.set_sound_on(on)
	apply_enabled()


## The map's ambient loop: ambient_<kind>.wav.
func set_map(kind: String) -> void:
	var st := Config.load_sound("ambient_" + kind)
	if st is AudioStreamWAV:
		st = st.duplicate()
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_end = st.data.size() / 2 / (2 if st.stereo else 1)
	_ambient.stream = st
	if st != null:
		_ambient.volume_db = -50.0            # fades in, never starts with a bang
		_ambient.play()
		create_tween().tween_property(_ambient, "volume_db", -16.0, 3.0)
	var cr := Config.load_sound("zombie_horde")
	if cr is AudioStreamWAV:
		cr = cr.duplicate()
		cr.loop_mode = AudioStreamWAV.LOOP_FORWARD
		cr.loop_end = cr.data.size() / 2
	_crowd.stream = cr


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _ready_gate(key: String, gap: float) -> bool:
	var t := _now()
	if _next.get(key, 0.0) > t:
		return false
	_next[key] = t + gap
	return true


## Plays `name` once; at `pos` in the world (pans with direction) or flat when pos is INF.
func play(name: String, pos := Vector2.INF, db := 0.0, pitch := 1.0) -> void:
	var st := Config.load_sound(name)
	if st == null:
		return
	var p: AudioStreamPlayer2D = _pool[_pool_i]
	_pool_i = (_pool_i + 1) % _pool.size()
	p.stream = st
	p.volume_db = db
	p.pitch_scale = pitch
	if pos == Vector2.INF:
		p.global_position = player.global_position if player != null else Vector2.ZERO
	else:
		p.global_position = pos
	p.play()


# ------------------------------------------------------------- called by the game

## One sample per gun, a different pitch every shot. weight < 1 makes it lighter.
## The morning sound (sounds/dawn.wav, .ogg or .mp3): flat, not tied to a place.
func dawn() -> void:
	play("dawn", Vector2.INF, -2.0)


func gun(w: Resource) -> void:
	var name: String = w.sound if w.sound != "" else "gun_" + w.id
	play(name, Vector2.INF, w.sound_db, _rng.randf_range(0.9, 1.1))


func zombie_hurt(pos: Vector2, headshot: bool) -> void:
	if headshot:
		if _ready_gate("headshot", 0.25):
			play("zombie_headshot", pos, 0.0, _rng.randf_range(0.95, 1.05))
	elif _ready_gate("hurt", 0.18):
		play("zombie_hurt", pos, -4.0, _rng.randf_range(0.85, 1.15))


func zombie_attack(pos: Vector2) -> void:
	if _ready_gate("attack", 0.25):
		play("zombie_attack", pos, -3.0, _rng.randf_range(0.9, 1.1))


## A zombie hitting a block. material: wood / stone / metal. Heard from where it happens,
## even in the dark, so you know which wall is going. Quiet again for a moment per direction.
func block_hit(pos: Vector2, material: String) -> void:
	if not _near(pos) or not _ready_gate("block_hit", 0.1) or not _sector_gate("hit", pos, 0.45):
		return
	play("block_hit_" + material, pos, -4.0, _rng.randf_range(0.9, 1.1))


func block_break(pos: Vector2, material: String) -> void:
	if _near(pos) and _ready_gate("block_break", 0.12):
		play("block_break_" + material, pos, 0.0, _rng.randf_range(0.92, 1.08))


func _near(pos: Vector2) -> bool:
	return player != null and pos.distance_to(player.global_position) < 1300.0


## One sound per direction (8 sectors) per `gap` seconds for this kind of sound.
func _sector_gate(kind: String, pos: Vector2, gap: float) -> bool:
	var rel := pos - player.global_position
	var sector := int(floor((rel.angle() + PI) / TAU * 8.0)) % 8
	return _ready_gate("%s_%d" % [kind, sector], gap)


func player_hurt() -> void:
	if _ready_gate("player_hurt", 0.3):
		play("player_hurt", Vector2.INF, 0.0, _rng.randf_range(0.95, 1.05))


# ------------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	if player == null or horde == null or not is_instance_valid(player):
		return
	# footsteps while moving
	if player.velocity.length() > 40.0 and not player.is_dead():
		_step_t -= delta
		if _step_t <= 0.0:
			_step_t = 0.36 if player.velocity.length() < 140.0 else 0.28
			play("player_step", Vector2.INF, -8.0, _rng.randf_range(0.85, 1.15))
	# the crowd loop swells with how many are in view
	_crowd_vol = move_toward(_crowd_vol, -9.0 if _in_view >= 5 else -60.0, delta * 40.0)
	_crowd.volume_db = _crowd_vol
	if _crowd.stream != null:
		if _crowd_vol > -55.0 and not _crowd.playing:
			_crowd.play()
		elif _crowd_vol <= -55.0 and _crowd.playing:
			_crowd.stop()
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.4
	_scan()


var _in_view := 0


## Every 0.4 s: count zombies in view (crowd loop), let a visible one shuffle,
## and let one far zombie groan from its direction (at most one per direction per 1.5-2 s).
func _scan() -> void:
	var half := get_viewport().get_visible_rect().size * 0.5 / get_viewport().get_canvas_transform().get_scale().x
	var origin := player.global_position
	var near_n := 0
	var walker: Node2D = null
	for z in horde.zombies():
		if not is_instance_valid(z):
			continue
		var rel: Vector2 = z.global_position - origin
		if z.visible and absf(rel.x) < half.x and absf(rel.y) < half.y:
			near_n += 1
			if _rng.randf() < 0.15:
				walker = z
	_in_view = near_n
	if walker != null and _in_view < 5 and _ready_gate("walk", 0.5):
		play("zombie_walk", walker.global_position, -6.0, _rng.randf_range(0.85, 1.15))
	if _rng.randf() < 0.6:
		_try_groan(origin, half)


func _try_groan(origin: Vector2, half: Vector2) -> void:
	var cands: Array = []
	for z in horde.zombies():
		if is_instance_valid(z):
			cands.append([z.global_position, z.stats])
	for r in horde.records():
		cands.append([r["pos"], r["stats"]])
	if cands.is_empty():
		return
	for k in 6:                              # a few tries: most zombies stay silent
		var c: Array = cands[_rng.randi() % cands.size()]
		var rel: Vector2 = c[0] - origin
		if absf(rel.x) < half.x + 40.0 and absf(rel.y) < half.y + 40.0:
			continue                          # you can see that one: no need for a call
		if rel.length() > 1700.0:
			continue
		if not c[1].has_meta("vocal"):
			c[1].set_meta("vocal", _rng.randf() < 0.35)
		if not c[1].get_meta("vocal"):
			continue
		var sector := int(floor((rel.angle() + PI) / TAU * 8.0)) % 8
		var t := _now()
		if _sector_next[sector] > t:
			return
		_sector_next[sector] = t + _rng.randf_range(1.5, 2.0)
		# played a little way out in that direction, so left/right panning shows where from
		var at := origin + rel.normalized() * minf(rel.length(), 420.0)
		play("zombie_groan_%d" % (_rng.randi() % 2), at, -2.0, _rng.randf_range(0.85, 1.1))
		return
