extends Node2D
## Loot crates lying about in the open, to pay for going out and looking: gold crates (money) and scrap crates.
## Where they are is fixed by the map seed (like the trees); a crate that is taken stays taken for the whole run.
## They show up as you get close and are bigger and more common far from the start. At night they stay
## where they are, dimmed and locked: they cannot be picked up until the next day.

const Config = preload("res://scripts/config.gd")
const Icons = preload("res://scripts/icons.gd")

const REGION := 12                # cells per side: at most one pile in each square of the map
const TILE := 32.0
const REVEAL := 300.0             # px: how close before a pile fades into view
const PICK := 30.0                # px: walk this close to take it

var main: Node
var _cache := {}                  # region -> {"cell": Vector2i, "value": int} or null
var _taken := {}                  # regions emptied this run
var _coin: Texture2D
var _t := 0.0


func _ready() -> void:
	z_index = 3
	_coin = Icons.coin()


func new_map() -> void:
	_cache.clear()
	_taken.clear()


## Crates do not come back; kept so old callers still work.
func refill() -> void:
	pass


func _pile(r: Vector2i) -> Variant:
	if _cache.has(r):
		return _cache[r]
	var out: Variant = null
	var w = main.world
	var cfg: Dictionary = Config.scaling("piles", {})
	var centre := Vector2(r * REGION) + Vector2(REGION, REGION) * 0.5
	var far := centre.length() / float(REGION)            # distance from the start in regions
	var chance := clampf(float(cfg.get("chance_near", 0.45)) + far * float(cfg.get("chance_per_region", 0.06)), 0.0, float(cfg.get("chance_max", 0.8)))
	if w != null and w.hash01(r, 91) < chance:
		var c := Vector2i(r.x * REGION + 1 + int(w.hash01(r, 92) * (REGION - 2)), r.y * REGION + 1 + int(w.hash01(r, 93) * (REGION - 2)))
		if Vector2(c).length() > float(w.clear_radius) + 2.0 and w.natural_at(c) == "" and not w.is_water(c):
			var tiles := Vector2(c).length()
			var v: float = (float(cfg.get("base", 10)) + tiles * float(cfg.get("per_tile", 1.2))) * (0.7 + 0.6 * w.hash01(r, 94))
			var roll: float = w.hash01(r, 95)
			var medkit_share := float(cfg.get("medkit_share", 0.18))
			var scrap_crate: bool = roll >= medkit_share and roll < medkit_share + float(cfg.get("scrap_share", 0.3))
			if roll < medkit_share:
				out = {"cell": c, "kind": "medkit", "value": 1}
			elif scrap_crate:
				v = (float(cfg.get("scrap_base", 4)) + tiles * float(cfg.get("scrap_per_tile", 0.25))) * (0.7 + 0.6 * w.hash01(r, 94))
				out = {"cell": c, "kind": "scrap", "value": clampi(int(round(v)), 3, int(cfg.get("scrap_max", 40)))}
			else:
				out = {"cell": c, "kind": "gold", "value": clampi(int(round(v / 5.0)) * 5, 10, int(cfg.get("max", 150)))}
	_cache[r] = out
	return out


func _active() -> bool:
	return main != null and main.player != null


func _open() -> bool:
	return _active() and main.phase == main.Phase.DAY


## Can this crate be taken right now? Gold and scrap only by day; medkits any time, unless you hold the maximum.
func _can_take(pile: Dictionary) -> bool:
	if pile.get("kind", "gold") == "medkit":
		return _active() and main.medkits < main.MEDKIT_MAX
	return _open()


func _process(delta: float) -> void:
	_t += delta
	if not _active():
		if visible:
			hide()
		return
	show()
	var p: Vector2 = main.player.global_position
	for r in _near_regions(p):
		var pile = _pile(r)
		if pile == null or _taken.has(r):
			continue
		var at := (Vector2(pile.cell) + Vector2(0.5, 0.5)) * TILE
		if _can_take(pile) and at.distance_to(p) <= PICK and not main.player.is_dead():
			_take(r, pile, at)
	queue_redraw()


## Is a pile close enough to be showing right now?
func pile_in_view() -> bool:
	if not _open():
		return false
	var p: Vector2 = main.player.global_position
	for r in _near_regions(p):
		var pile = _pile(r)
		if pile != null and not _taken.has(r):
			var at := (Vector2(pile.cell) + Vector2(0.5, 0.5)) * TILE
			if at.distance_to(p) < REVEAL * 0.7:
				return true
	return false


func _near_regions(p: Vector2) -> Array:
	var rc := Vector2i((p / (REGION * TILE)).floor())
	var out: Array = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			out.append(rc + Vector2i(dx, dy))
	return out


func _take(r: Vector2i, pile: Dictionary, at: Vector2) -> void:
	var kind: String = pile.get("kind", "gold")
	if kind == "medkit" and not main.add_medkit():
		return
	_taken[r] = true
	var scrap_crate: bool = kind == "scrap"
	if kind == "medkit":
		pass
	elif scrap_crate:
		main.scrap += int(pile.value)
	else:
		main.money += int(pile.value)
	main._refresh_hud()
	var au = get_tree().get_first_node_in_group("audio")
	if au != null:
		au.play("coin_pickup", at)
	var l := Label.new()
	l.text = "+1 medkit" if kind == "medkit" else (("+%d scrap" % int(pile.value)) if scrap_crate else "+$%d" % int(pile.value))
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", Color(0.8, 0.9, 1.0) if scrap_crate else Color(1.0, 0.85, 0.3))
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	l.position = at + Vector2(-20, -30)
	l.z_index = 10
	add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "position:y", l.position.y - 36.0, 0.8)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.8)
	tw.tween_callback(l.queue_free)


func _draw() -> void:
	if not _active():
		return
	var p: Vector2 = main.player.global_position
	for r in _near_regions(p):
		var pile = _pile(r)
		if pile == null or _taken.has(r):
			continue
		var at := (Vector2(pile.cell) + Vector2(0.5, 0.5)) * TILE
		var d := at.distance_to(p)
		var a := clampf((REVEAL - d) / (REVEAL * 0.45), 0.0, 1.0)
		if a <= 0.0:
			continue
		var big := float(pile.value) >= 60.0
		var pulse := 0.5 + 0.5 * sin(_t * 3.0 + float(r.x * 7 + r.y * 3))
		var kind: String = pile.get("kind", "gold")
		var scrap_crate: bool = kind == "scrap"
		var locked := not _can_take(pile)
		if locked:
			pulse = 0.0
			a *= 0.55
		var glow := Color(1.0, 0.4, 0.4, 0.16 * a) if kind == "medkit" else (Color(0.7, 0.8, 1.0, 0.16 * a) if scrap_crate else Color(1.0, 0.85, 0.3, 0.16 * a))
		if not locked:
			draw_circle(at, 20.0 + 4.0 * pulse, glow)
		var wood := Color(0.78, 0.16, 0.16) if kind == "medkit" else (Color(0.36, 0.40, 0.46) if scrap_crate else Color(0.55, 0.36, 0.18))
		if locked:
			wood = wood.darkened(0.35)
		_draw_crate(at, 13.0 if big else 10.5, a, pulse, wood, Icons.scrap() if scrap_crate else null, kind == "medkit")
		if locked:
			draw_arc(at, 17.0, 0.0, TAU, 20, Color(1, 1, 1, 0.25 * a), 1.5)


## A wooden crate with a gold coin on its lid. Other loot kinds can get their own crate colour and icon here.
func _draw_crate(at: Vector2, h: float, a: float, pulse: float, wood := Color(0.55, 0.36, 0.18), icon: Texture2D = null, cross := false) -> void:
	var box := Rect2(at - Vector2(h, h * 0.85), Vector2(h * 2.0, h * 1.7))
	draw_rect(Rect2(box.position + Vector2(2, 3), box.size), Color(0, 0, 0, 0.35 * a))                  # shadow
	draw_rect(box, Color(wood.r, wood.g, wood.b, a))
	var dark := Color(wood.r * 0.6, wood.g * 0.6, wood.b * 0.6, a)
	draw_rect(box, Color(0.08, 0.06, 0.04, a), false, 2.0)
	for k in 3:                                                                                          # lid planks
		var y := box.position.y + box.size.y * (float(k) + 1.0) / 4.0
		draw_line(Vector2(box.position.x + 2, y), Vector2(box.end.x - 2, y), dark, 1.5)
	for cx in [box.position.x + 3.0, box.end.x - 3.0]:                                                   # metal corner straps
		draw_line(Vector2(cx, box.position.y + 1), Vector2(cx, box.end.y - 1), Color(0.62, 0.64, 0.68, a), 3.0)
	draw_line(box.position + Vector2(2, 2), Vector2(box.end.x - 2, box.position.y + 2), Color(wood.r * 1.3, wood.g * 1.3, wood.b * 1.3, a), 1.5)
	if cross:                                                                                            # white medical cross on the lid
		var cc := at + Vector2(0, -1.0)
		draw_rect(Rect2(cc - Vector2(h * 0.7, h * 0.22), Vector2(h * 1.4, h * 0.44)), Color(1, 1, 1, a))
		draw_rect(Rect2(cc - Vector2(h * 0.22, h * 0.7), Vector2(h * 0.44, h * 1.4)), Color(1, 1, 1, a))
		return
	var tex := icon if icon != null else _coin
	var isz := h * 1.25
	var ic := at + Vector2(0, -h * 0.15 - 2.0 * pulse)                                                   # the icon hovers a little
	draw_circle(ic, isz * 0.62, Color(1.0, 0.9, 0.4, 0.22 * a))
	draw_texture_rect(tex, Rect2(ic - Vector2(isz, isz) * 0.5, Vector2(isz, isz)), false, Color(1, 1, 1, a))
