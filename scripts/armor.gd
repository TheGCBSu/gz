extends RefCounted
## Flat armour with diminishing returns. Armour points 1-10 count in full, 11-20 at half,
## 21-30 at a quarter, and so on. Every hit still does at least 1 damage.
## `ignore` is the share of the armour a bullet skips (armour penetration upgrade).

const FLOOR := 1.0


static func effective(points: float) -> float:
	var total := 0.0
	var tier := 1.0
	var left := maxf(0.0, points)
	while left > 0.0 and tier > 0.001:
		var take := minf(left, 10.0)
		total += take * tier
		left -= take
		tier *= 0.5
	return total


## Damage left after armour. Never below 1 (or below the damage itself when that is under 1).
static func reduce(damage: float, points: float, ignore := 0.0) -> float:
	if points <= 0.0:
		return damage
	var eff := effective(points) * (1.0 - clampf(ignore, 0.0, 1.0))
	return maxf(minf(damage, FLOOR), damage - eff)
