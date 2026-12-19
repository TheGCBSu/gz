extends RefCounted
## One zombie's stats. Base values come from data/config.json. "Points" are the
## extra stats rolled for this zombie, handed out at random across its six stats.
## Each point is worth player_point_value * zombie_point_ratio of the base value
## (10% * 10% = 1% by default), so a point is a tenth as strong as a player point.

const Config = preload("res://scripts/config.gd")

const STATS := ["health", "damage", "attack_speed", "speed", "vision", "slow"]

var health := 30.0
var damage := 8.0
var attack_speed := 1.0     # hits per second
var speed := 55.0           # pixels per second
var vision := 5.0           # how many cells it can see for pathing
var slow := 0.10            # share of the player's speed taken away for a moment when it hits
var radius := 10.0
var points := 0
var dominant := ""          # stat that got the most points, "" when it got none
var reward := 1             # money for killing it
var variant := ""           # special kind (tank, sprinter, ...), "" for a normal zombie
var armor := 0.0            # flat damage taken off every bullet (diminishing returns, see armor.gd)
var headshot_immune := false
var adrenaline_below := 0.0   # at or under this share of its health it bursts into a sprint (0 = never)
var adrenaline_speed := 1.0   # speed multiplier during the burst
var knockback_immune := false
var blast_immune := false
var block_mult := 1.0       # damage multiplier against blocks


## Spawn-weight multipliers per special kind, set by main at the start of each night (smart horde).
static var bias := {}


static func roll(points_total: int, rng: RandomNumberGenerator, night := 0, force_variant := "") -> RefCounted:
	var s: RefCounted = new()
	var counts := {}
	for k in STATS:
		counts[k] = 0
	for i in points_total:
		counts[STATS[rng.randi() % STATS.size()]] += 1

	var step := float(Config.scaling("player_point_value", 0.10)) \
			* float(Config.scaling("zombie_point_ratio", 0.10))
	s.health = Config.get_float("zombie.health", 30.0) * (1.0 + counts["health"] * step)
	s.damage = Config.get_float("zombie.damage", 8.0) * (1.0 + counts["damage"] * step)
	s.attack_speed = Config.get_float("zombie.attack_speed", 1.0) * (1.0 + counts["attack_speed"] * step)
	s.speed = Config.get_float("zombie.speed", 55.0) * (1.0 + counts["speed"] * step)
	s.vision = Config.get_float("zombie.vision", 5.0) * (1.0 + counts["vision"] * step)
	s.slow = minf(0.9, Config.get_float("zombie.slow", 0.10) * (1.0 + counts["slow"] * step))
	s.radius = Config.get_float("zombie.radius", 10.0)
	s.points = points_total
	var a_start := Config.get_int("zombie.armor_start_night", 10)
	if night >= a_start:                       # late nights: everything gets a little armour
		s.armor = float((night - a_start) / maxi(1, Config.get_int("zombie.armor_every_nights", 8)))

	var top := 0
	for k in STATS:
		if counts[k] > top:
			top = counts[k]
			s.dominant = k

	var per_extra := maxi(1, Config.get_int("zombie.points_per_extra_reward", 30))
	s.reward = Config.get_int("zombie.base_reward", 1) + points_total / per_extra
	var kind := force_variant if force_variant != "" else pick_variant(night, rng)
	if kind != "":
		s.apply_variant(kind)
	return s


## A kind of special zombie for this night, or "" for a normal one.
static func pick_variant(night: int, rng: RandomNumberGenerator) -> String:
	var v: Dictionary = Config.scaling("variants", {})
	if v.is_empty() or night < int(v.get("start_night", 10)):
		return ""
	var chance := minf(float(v.get("max_chance", 0.6)),
			float(v.get("start_chance", 0.15)) + float(v.get("per_night", 0.02)) * (night - int(v.get("start_night", 10))))
	if rng.randf() > chance:
		return ""
	var kinds: Dictionary = {}
	for k in v.get("kinds", {}):                  # late kinds wait for their own start_night
		if night >= int(v["kinds"][k].get("start_night", 0)):
			kinds[k] = v["kinds"][k]
	if bias.has("_off") and rng.randf() > 0.15:
		return ""                                  # a struggling player mostly gets plain zombies
	var total := 0.0
	for k in kinds:
		total += float(kinds[k].get("weight", 1)) * float(bias.get(k, 1.0))
	var at := rng.randf() * total
	for k in kinds:
		at -= float(kinds[k].get("weight", 1)) * float(bias.get(k, 1.0))
		if at <= 0.0:
			return k
	return ""


func apply_variant(kind: String) -> void:
	var d: Dictionary = Config.scaling("variants.kinds.%s" % kind, {})
	if d.is_empty():
		return
	variant = kind
	health *= float(d.get("health_mult", 1.0))
	speed *= float(d.get("speed_mult", 1.0))
	radius += float(d.get("radius_add", 0.0))
	armor += float(d.get("armor", 0.0))
	if kind == "demolisher":
		block_mult = float(d.get("block_mult", 2.0))
	if d.has("siege_mult"):
		block_mult = float(d["siege_mult"])           # siege zombie wall damage
	adrenaline_below = float(d.get("adrenaline_below", 0.0))
	adrenaline_speed = float(d.get("adrenaline_speed", 1.0))
	headshot_immune = bool(d.get("headshot_immune", false))
	knockback_immune = bool(d.get("knockback_immune", false))
	blast_immune = bool(d.get("blast_immune", false))
	reward = int(round(reward * float(d.get("reward_mult", 1.0))))
