extends RefCounted
## The numbers behind stat points, zombie points and nightly pay. No state: main.gd keeps the
## levels and calls these, so the rules can be read (and tested) in one place.
const Config = preload("res://scripts/config.gd")


## Points the next level of a stat costs: from the stat's cost table when it has one
## (vision gets dearer as it grows), 5 per headshot level, otherwise 1.
static func stat_cost(id: String, level: int) -> int:
	var costs: Array = Config.progression("stats.%s.costs" % id, [])
	if level < costs.size():
		return int(costs[level])
	return int(Config.progression("headshot_cost", 5)) if id == "headshot" else 1


static func stat_max(id: String) -> int:
	var vals: Array = Config.progression("stats.%s.values" % id, [])
	if not vals.is_empty():
		return vals.size()
	return int(Config.progression("headshot_max", 25)) if id == "headshot" else 100000


## Zombie points: one per stat point spent, plus a tenth for every gun upgrade level bought.
static func zombie_points(stat_points_spent: int, gun_levels: int) -> int:
	return stat_points_spent + floori(gun_levels * Config.get_float("zombie.points_per_gun_upgrade", 0.1) + 0.0001)


## Money for surviving night `day` (horde nights pay a multiple).
static func night_reward(day: int, boss_night: bool) -> int:
	var reward := Config.get_int("reward_base", 10) + day * Config.get_int("reward_per_day", 10)
	if boss_night:
		reward = int(reward * float(Config.scaling("boss.reward_multiplier", 1.5)))
	return reward


static func night_stat_points(boss_night: bool) -> int:
	return int(Config.progression("stat_points_per_boss_night", 5)) if boss_night else int(Config.progression("stat_points_per_night", 3))


## Refund for pulling down a block: 70% rounded down to a multiple of 5.
static func block_refund(cost: int) -> int:
	return floori(cost * Config.get_float("sell_refund", 0.7) / 5.0 + 0.0001) * 5


## Scrap price of an upgrade: a fifth of its money price, rounded down to a multiple of 5.
static func upgrade_scrap(money_cost: int) -> int:
	return floori(money_cost * Config.get_float("upgrade_scrap_share", 0.2) / 5.0 + 0.0001) * 5


## Scrap back when you pull a block down: 70%, whole numbers.
static func scrap_refund(scrap_cost: int) -> int:
	return floori(scrap_cost * Config.get_float("sell_refund", 0.7) + 0.0001)


## Scrap a zombie drops: a flat random amount, the same on every night. Horde nights halve it
## (each scrap is kept with that chance) so the big hordes do not flood the economy.
static func zombie_scrap(rng: RandomNumberGenerator, horde_night: bool) -> int:
	var n := rng.randi_range(Config.get_int("zombie_scrap_min", 0), Config.get_int("zombie_scrap_max", 3))
	if horde_night:
		var keep := float(Config.scaling("boss.scrap_multiplier", 0.5))
		var kept := 0
		for i in n:
			if rng.randf() < keep:
				kept += 1
		n = kept
	return n
