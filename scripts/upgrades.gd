extends RefCounted
## Per-gun upgrades. The list, steps and prices live in data/progression.json.
## An upgrade changes one WeaponData stat from the gun's base value. Three ways to
## say how: a single step (mul/add), a table of steps per level, or targets
## (the stat must reach a value at a level, e.g. reload 1.0 s at level 5).
const Config = preload("res://scripts/config.gd")

const STATS := ["damage", "fire_rate", "bullet_range", "bullet_speed", "projectile_count",
		"reload_time", "magazine_size", "veer_chance", "laser_level", "pierce_bodies", "knockback", "armor_pierce"]


static func ids() -> Array:
	return Config_defs().keys()


## The upgrade list for one gun: the shared list with that gun's "upgrade_overrides" laid over it
## (weapons.json), so e.g. the sniper can have a longer firing-speed ladder than the rapid.
static func defs_for(w: Resource) -> Dictionary:
	if w != null and w.fixed:
		return {}                    # fixed guns (the pistol) have no upgrades
	var out: Dictionary = Config_defs().duplicate(true)
	var ov: Dictionary = w.upgrade_overrides if w != null else {}
	for id in ov:
		if not out.has(id):
			out[id] = {}
		for k in ov[id]:
			out[id][k] = ov[id][k]
	return out


static func Config_defs() -> Dictionary:
	return Config.progression("upgrades", {})


static func snapshot(w: Resource) -> Dictionary:
	var out := {}
	for k in STATS:
		out[k] = w.get(k)
	return out


static func level(w: Resource, id: String) -> int:
	return int(w.levels.get(id, 0))


static func max_level(w: Resource, id: String) -> int:
	return int(defs_for(w).get(id, {}).get("max", 0))


## The stat this upgrade would give at `lvl`, from the gun's base value.
static func value_at(w: Resource, id: String, lvl: int) -> float:
	var d: Dictionary = defs_for(w).get(id, {})
	var stat: String = d.get("stat", "")
	var b := float(w.base.get(stat, 0.0))
	var mode: String = d.get("mode", "mul")
	if mode == "target":
		# Piecewise linear through (0, base) and the target levels.
		var pts: Array = [[0, b]]
		var keys: Array = d.get("targets", {}).keys()
		keys.sort_custom(func(a, c): return int(a) < int(c))
		for k in keys:
			pts.append([int(k), float(d["targets"][k])])
		for i in range(1, pts.size()):
			if lvl <= pts[i][0]:
				var span: float = pts[i][0] - pts[i - 1][0]
				var t: float = float(lvl - pts[i - 1][0]) / maxf(1.0, span)
				return lerpf(pts[i - 1][1], pts[i][1], t)
		return pts[pts.size() - 1][1]
	var total := 0.0
	var steps: Array = d.get("steps", [])
	for i in lvl:
		total += float(steps[i]) if i < steps.size() else float(d.get("step", 0.0))
	return b * (1.0 + total) if mode == "mul" else b + total


## Every price is a multiple of 5 (never below 5).
static func round5(c: float) -> int:
	return maxi(5, int(round(c / 5.0)) * 5)


static func cost(w: Resource, id: String) -> int:
	var d: Dictionary = defs_for(w).get(id, {})
	var lvl := level(w, id)
	var costs: Array = d.get("costs", [])
	if lvl < costs.size():
		return round5(float(costs[lvl]))
	var c := float(d.get("cost", 25)) * pow(float(d.get("growth", 1.5)), lvl)
	if d.has("per_unit"):
		c += float(d["per_unit"]) * absf(value_at(w, id, lvl) - value_at(w, id, lvl + 1))
	return round5(c)


static func can_buy(w: Resource, id: String) -> bool:
	return level(w, id) < max_level(w, id)


## Buys the next level (money is the caller's business) and refreshes the gun.
static func buy(w: Resource, id: String) -> void:
	w.levels[id] = level(w, id) + 1
	apply(w)


## Recomputes the gun's stats from its base values and its upgrade levels.
static func apply(w: Resource) -> void:
	var defs := defs_for(w)
	for id in defs:
		var d: Dictionary = defs[id]
		var stat: String = d.get("stat", "")
		if not w.base.has(stat):
			continue
		var v := value_at(w, id, level(w, id))
		var b = w.base[stat]
		if stat == "veer_chance":
			v = maxf(v, float(b) * 0.1)
		if typeof(b) == TYPE_INT:
			w.set(stat, maxi(1, int(round(v))))
		else:
			w.set(stat, maxf(float(d.get("min", 0.05)), v))
	w.laser_level = clampi(w.laser_level, 1, w.laser_max_level)


## What a level of this upgrade does right now, e.g. "12 -> 13.4".
static func preview(w: Resource, id: String) -> String:
	var stat: String = defs_for(w).get(id, {}).get("stat", "")
	var cur = w.get(stat)
	var tmp: Resource = w.duplicate()
	tmp.levels = w.levels.duplicate()
	tmp.levels[id] = level(w, id) + 1
	apply(tmp)
	return "%s -> %s" % [_fmt(cur, stat), _fmt(tmp.get(stat), stat)]


## The gun's real value for this upgrade right now (never "8 -> 8").
static func current_text(w: Resource, id: String) -> String:
	var stat: String = defs_for(w).get(id, {}).get("stat", "")
	if stat == "":
		return ""
	return _fmt(w.get(stat), stat)


static func _fmt(v: Variant, stat := "") -> String:
	if stat == "veer_chance":
		return "%d%%" % roundi((1.0 - float(v)) * 100.0)      # shown as accuracy, not as the chance to stray
	if stat == "armor_pierce":
		return "%d%%" % roundi(float(v) * 100.0)
	if stat == "pierce_bodies":
		var n := maxi(1, roundi(float(v)))
		return "%d zombie%s" % [n, "" if n == 1 else "s"]
	if typeof(v) == TYPE_INT:
		return str(v)
	return "%.2f" % float(v) if absf(float(v)) < 10.0 else "%.1f" % float(v)
