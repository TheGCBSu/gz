extends RefCounted
## Settings that survive a scene change (menu -> game).

static var sandbox := false     # true when the game was started from "Mod mode"


## Hardcore: blocks never come back or heal (only the core heals). Remembered between launches.
static func hardcore() -> bool:
	var cf := ConfigFile.new()
	return cf.load(SETTINGS) == OK and bool(cf.get_value("mode", "hardcore", false))


static func set_hardcore(on: bool) -> void:
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	cf.set_value("mode", "hardcore", on)
	cf.save(SETTINGS)

const SETTINGS := "user://settings.cfg"
const Config = preload("res://scripts/config.gd")

static var _tex_cache := {}


## The player's picture as a name: "marine:<male|female>:<Colour>" or "player_custom.png".
static func player_sprite() -> String:
	var cf := ConfigFile.new()
	var custom := false
	var gender := "male"
	var color := ""
	if cf.load(SETTINGS) == OK:
		custom = bool(cf.get_value("player", "custom", false))
		gender = str(cf.get_value("player", "gender", "male"))
		color = str(cf.get_value("player", "color", ""))
	if custom and Config.load_sprite("player_custom.png", true) != null:
		return "player_custom.png"
	if color == "" or not marine_colors().has(color):
		color = str(Config.data("marines.json").get("default_" + gender, "Forest"))
	return "marine:%s:%s" % [gender, color]


static func portrait_is_custom() -> bool:
	var cf := ConfigFile.new()
	return cf.load(SETTINGS) == OK and bool(cf.get_value("player", "portrait_custom", false)) \
			and Config.load_sprite("player_custom_portrait.png", true) != null


static func set_portrait_custom(on: bool) -> void:
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	cf.set_value("player", "portrait_custom", on)
	cf.save(SETTINGS)


## The marine's gender and colour even while a custom body is chosen.
static func marine_settings() -> Array:
	var cf := ConfigFile.new()
	var gender := "male"
	var color := ""
	if cf.load(SETTINGS) == OK:
		gender = str(cf.get_value("player", "gender", "male"))
		color = str(cf.get_value("player", "color", ""))
	if color == "" or not marine_colors().has(color):
		color = str(Config.data("marines.json").get("default_" + gender, "Forest"))
	return [gender, color]


## The picture beside the health bar: your own portrait, or the marine's.
static func face_texture() -> Texture2D:
	if portrait_is_custom():
		return Config.load_sprite("player_custom_portrait.png")
	var m := marine_settings()
	return texture_for("marine:%s:%s" % [m[0], m[1]], true)


static func marine_colors() -> Dictionary:
	return Config.data("marines.json").get("colors", {})


static func marine_gender() -> String:
	return str(marine_settings()[0])


static func set_marine(gender: String, color: String) -> void:
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	cf.set_value("player", "custom", false)
	cf.set_value("player", "gender", gender)
	cf.set_value("player", "color", color)
	cf.save(SETTINGS)


## Choosing the custom image (or any image file name) as the player.
static func set_player_sprite(file: String) -> void:
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	cf.set_value("player", "custom", file == "player_custom.png")
	cf.save(SETTINGS)


## The picture for a player name: a recoloured marine, or an image file.
## portrait=true gives the head-and-shoulders picture (facing left) for the health bar.
static func texture_for(name: String, portrait := false) -> Texture2D:
	var parts := name.split(":")
	if parts.size() != 3 or parts[0] != "marine":
		if portrait:
			var own := Config.load_sprite("player_custom_portrait.png")
			if own != null:
				return own
		return Config.load_sprite(name)
	var key := "%s|%s" % [name, portrait]
	if _tex_cache.has(key):
		return _tex_cache[key]
	var base := "marine_%s%s" % [parts[1], "_portrait" if portrait else ""]
	var img: Image = _image_of(base)
	var mask: Image = _image_of(base + "_mask")
	if img == null:
		return null
	if mask == null:                       # no colour mask: show the picture as it is
		var plain := ImageTexture.create_from_image(img)
		_tex_cache[key] = plain
		return plain
	var cols := marine_colors()
	var tint := Color.html(str(cols.get(parts[2], "#3f6b3a")))
	var trim := Color.html(str(Config.data("marines.json").get("trim", "#d9dde2")))
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var m := mask.get_pixel(x, y).r
			if m < 0.01:
				continue
			var px := img.get_pixel(x, y)
			var lum := minf(1.0, px.r * 1.25)
			var armour := tint * lum
			if m < 0.75:                         # trim: a lighter mix of the uniform colour
				armour = tint.lerp(trim, 0.55) * minf(1.0, px.r * 1.15)
			armour.a = px.a
			img.set_pixel(x, y, px.lerp(armour, minf(1.0, m * 1.0 if m > 0.75 else 1.0)))
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex


static func _image_of(sprite: String) -> Image:
	var t: Texture2D = Config.load_sprite(sprite + ".png")
	return t.get_image() if t != null else null


## The head picture shown beside the health bar.
static func player_face() -> String:
	return player_sprite()


## Which map to play and its seed (0 = a new random seed every run). Kept in settings.cfg.
static func map_mode() -> String:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS) == OK:
		return str(cf.get_value("map", "mode", "wilds"))
	return "wilds"


static func map_seed() -> int:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS) == OK:
		return int(cf.get_value("map", "seed", 0))
	return 0


static func set_map(mode: String, seed_in: int) -> void:
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	cf.set_value("map", "mode", mode)
	cf.set_value("map", "seed", seed_in)
	cf.save(SETTINGS)


## Tests and mods can force a map without touching the saved setting.
static var force_map := ""
static var resume := {}            # a loaded run save the next main scene should pick up (set by the menu's Continue)


static func sound_on() -> bool:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS) == OK:
		return bool(cf.get_value("audio", "on", true))
	return true


static func set_sound_on(on: bool) -> void:
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	cf.set_value("audio", "on", on)
	cf.save(SETTINGS)


## The four block slots of the hotbar (block ids), kept between runs.
static func hotbar_blocks() -> Array:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS) == OK and cf.has_section_key("hotbar", "blocks"):
		var v = cf.get_value("hotbar", "blocks")
		if v is Array and v.size() == 4:
			return v
	return ["wood_wall", "wood", "stone_wall", "wood_gate"]


static func set_hotbar_blocks(list: Array) -> void:
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	cf.set_value("hotbar", "blocks", list)
	cf.save(SETTINGS)


## Where the player moved and resized HUD parts: key -> [dx, dy, scale] (pixels on the 1280x720 screen).
static func hud_layout() -> Dictionary:
	var cf := ConfigFile.new()
	var out := {}
	if cf.load(SETTINGS) == OK and cf.has_section("hud"):
		for k in cf.get_section_keys("hud"):
			var v = cf.get_value("hud", k)
			if v is Array and v.size() == 3:
				out[k] = v
	return out


static func set_hud_item(key: String, v: Array) -> void:
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	cf.set_value("hud", key, v)
	cf.save(SETTINGS)


static func reset_hud() -> void:
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	if cf.has_section("hud"):
		cf.erase_section("hud")
	cf.save(SETTINGS)


# ------------------------------------------------------------ tutorial hints (saved on the device)

## Hints on or off. On by default; the menu switch is saved, so it is toggled once and forgotten.
static func tutorial_on() -> bool:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS) == OK and cf.has_section_key("tutorial", "on"):
		return bool(cf.get_value("tutorial", "on"))
	return true


## Switching hints back on makes every hint show again.
static func set_tutorial(on: bool) -> void:
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	cf.set_value("tutorial", "on", on)
	if on:
		cf.set_value("tutorial", "seen", [])
	cf.save(SETTINGS)


static func hint_seen(id: String) -> bool:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS) == OK and cf.has_section_key("tutorial", "seen"):
		return id in (cf.get_value("tutorial", "seen") as Array)
	return false


static func mark_hint(id: String) -> void:
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	var seen: Array = cf.get_value("tutorial", "seen", []) if cf.has_section_key("tutorial", "seen") else []
	if not id in seen:
		seen.append(id)
		cf.set_value("tutorial", "seen", seen)
		cf.save(SETTINGS)


# ------------------------------------------------------------------ almanac (saved on the device)

static var _alm := {}             # kind ("" = plain walker) -> kills; a key exists once the kind was seen
static var _alm_loaded := false


static func _alm_load() -> void:
	if _alm_loaded:
		return
	_alm_loaded = true
	var cf := ConfigFile.new()
	if cf.load(SETTINGS) == OK and cf.has_section("almanac"):
		for k in cf.get_section_keys("almanac"):
			_alm[("" if k == "walker" else k)] = int(cf.get_value("almanac", k))


static func almanac() -> Dictionary:
	_alm_load()
	return _alm


## True the first time this kind is seen (and saved right away).
static func almanac_see(kind: String) -> bool:
	_alm_load()
	if _alm.has(kind):
		return false
	_alm[kind] = 0
	almanac_flush()
	return true


static func almanac_kill(kind: String) -> void:
	_alm_load()
	_alm[kind] = int(_alm.get(kind, 0)) + 1


static func almanac_flush() -> void:
	_alm_load()
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	for k in _alm:
		cf.set_value("almanac", "walker" if k == "" else k, int(_alm[k]))
	cf.save(SETTINGS)


## For tests: forget everything in memory.
static func almanac_reset_memory() -> void:
	_alm = {}
	_alm_loaded = false
