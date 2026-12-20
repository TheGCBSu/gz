extends RefCounted
## Reads the JSON files in res://data.
## A file with the same name in user://data/ replaces the one in res://data/,
## which is how mods can change numbers or add guns and blocks without code.

const WeaponData = preload("res://scripts/weapon_data.gd")

static var _cache: Dictionary = {}


static func reload() -> void:
	_cache.clear()
	_sprites.clear()


const MODS_DIR := "user://mods"
const EDITOR_MOD := "editor"      # the mod the in-game editor writes to

static var _sprites: Dictionary = {}


## Mod folders in load order (alphabetical, the last one wins).
static func mod_names() -> Array:
	var out: Array = []
	var d := DirAccess.open(MODS_DIR)
	if d != null:
		for n in d.get_directories():
			out.append(n)
	out.sort()
	if out.has(EDITOR_MOD):          # the in-game editor always has the last word
		out.erase(EDITOR_MOD)
		out.append(EDITOR_MOD)
	return out


## A JSON file as the game sees it: the base file in res://data/ with every mod's
## copy merged on top, field by field. A mod that says {"sniper": {"damage": 80}}
## changes only the sniper's damage; an id the base file lacks is added.
static func _read(file: String) -> Dictionary:
	if _cache.has(file):
		return _cache[file]
	var data: Dictionary = read_base(file)
	for m in mod_names():
		data = merge(data, read_mod(m, file))
	_cache[file] = data
	return data


## The base file alone, or the base plus every mod except `skip`.
static func read_base(file: String, skip := "") -> Dictionary:
	var data: Dictionary = _parse("res://data/" + file, true)
	for m in mod_names():
		if m != skip and skip != "":
			data = merge(data, read_mod(m, file))
	return data


static func read_mod(mod: String, file: String) -> Dictionary:
	return _parse("%s/%s/%s" % [MODS_DIR, mod, file], false)


static func _parse(path: String, required: bool) -> Dictionary:
	if not FileAccess.file_exists(path):
		if required:
			push_error("Config: missing %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		return parsed
	push_error("Config: %s is not a valid JSON object" % path)
	return {}


## Deep merge: values in `over` win; nested dictionaries merge field by field.
static func merge(base: Dictionary, over: Dictionary) -> Dictionary:
	var out: Dictionary = base.duplicate(true)
	for k in over:
		if out.has(k) and out[k] is Dictionary and over[k] is Dictionary:
			out[k] = merge(out[k], over[k])
		else:
			out[k] = over[k]
	return out


## Only the fields of `edited` that differ from `base` (what a mod file should hold).
static func diff(base: Dictionary, edited: Dictionary) -> Dictionary:
	var out := {}
	for k in edited:
		if not base.has(k):
			out[k] = edited[k]
		elif edited[k] is Dictionary and base[k] is Dictionary:
			var sub := diff(base[k], edited[k])
			if not sub.is_empty():
				out[k] = sub
		elif typeof(edited[k]) != typeof(base[k]) or edited[k] != base[k]:
			if not (edited[k] is float and base[k] is int and is_equal_approx(edited[k], float(base[k]))):
				out[k] = edited[k]
	return out


static func save_mod_file(mod: String, file: String, data: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute("%s/%s" % [MODS_DIR, mod])
	var path := "%s/%s/%s" % [MODS_DIR, mod, file]
	if data.is_empty():
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	else:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(JSON.stringify(data, "\t"))
		f.close()
	reload()


## The merged contents of any data file, for editors and tools.
static func data(file: String) -> Dictionary:
	return _read(file)


## Looks a sprite up in the mods first (last mod wins), then in res://sprites/.
## Returns null when the file does not exist anywhere.
static var _sounds := {}


## A sound from <mod>/sounds/ or res://sounds/ (name without ".wav"); null when missing.
## Reads 16-bit PCM WAV files directly, so new files work before Godot imports them.
const SOUND_EXTS := ["wav", "ogg", "mp3"]


## Looks for sounds/<name>.wav|ogg|mp3 in the mods (newest first) and then in the game.
static func load_sound(name: String) -> AudioStream:
	if _sounds.has(name):
		return _sounds[name]
	var st: AudioStream = null
	var names := mod_names()
	names.reverse()
	for m in names:
		for ext in SOUND_EXTS:
			var path := "%s/%s/sounds/%s.%s" % [MODS_DIR, m, name, ext]
			if FileAccess.file_exists(path):
				st = _stream_from_bytes(FileAccess.get_file_as_bytes(path), ext)
				if st != null:
					break
		if st != null:
			break
	if st == null:
		for ext in SOUND_EXTS:
			var rp := "res://sounds/%s.%s" % [name, ext]
			if ResourceLoader.exists(rp):
				st = load(rp)
			elif FileAccess.file_exists(rp):
				st = _stream_from_bytes(FileAccess.get_file_as_bytes(rp), ext)
			if st != null:
				break
	_sounds[name] = st
	return st


static func _stream_from_bytes(b: PackedByteArray, ext: String) -> AudioStream:
	match ext:
		"mp3":
			var m := AudioStreamMP3.new()
			m.data = b
			return m
		"ogg":
			return AudioStreamOggVorbis.load_from_buffer(b)
	return parse_wav(b)


static func parse_wav(b: PackedByteArray) -> AudioStreamWAV:
	if b.size() < 44 or b.slice(0, 4).get_string_from_ascii() != "RIFF":
		return null
	var pos := 12
	var channels := 1
	var rate := 22050
	var bits := 16
	while pos + 8 <= b.size():
		var id := b.slice(pos, pos + 4).get_string_from_ascii()
		var size := b.decode_u32(pos + 4)
		if id == "fmt ":
			channels = b.decode_u16(pos + 10)
			rate = b.decode_u32(pos + 12)
			bits = b.decode_u16(pos + 22)
		elif id == "data":
			if bits != 16:
				return null
			var w := AudioStreamWAV.new()
			w.format = AudioStreamWAV.FORMAT_16_BITS
			w.mix_rate = rate
			w.stereo = channels == 2
			w.data = b.slice(pos + 8, mini(b.size(), pos + 8 + size))
			return w
		pos += 8 + size + (size & 1)
	return null


static func load_sprite(file: String, quiet := false) -> Texture2D:
	if file == "":
		return null
	if _sprites.has(file):
		return _sprites[file]
	var tex: Texture2D = null
	var names := mod_names()
	names.reverse()
	for m in names:
		var path := "%s/%s/sprites/%s" % [MODS_DIR, m, file]
		if FileAccess.file_exists(path):
			var img := Image.load_from_file(path)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
				break
	if tex == null:
		var rp := "res://sprites/" + file
		if ResourceLoader.exists(rp):
			tex = load(rp)           # null when the .import file is there but nothing was imported yet
		if tex == null and FileAccess.file_exists(rp):
			# The picture is in the project but Godot has not imported it yet (a new file that
			# was never opened in the editor): read the PNG directly so it still shows.
			var raw := Image.load_from_file(ProjectSettings.globalize_path(rp))
			if raw != null and not raw.is_empty():
				tex = ImageTexture.create_from_image(raw)
		if tex == null and not quiet:
			push_warning("GZ: sprite not found: " + file)
	_sprites[file] = tex
	return tex


## Copies an image the player picked into the editor mod and returns its file name.
## Saves a drawn picture into the editor mod as sprites/<file>.
static func save_sprite_image(img: Image, file: String) -> void:
	DirAccess.make_dir_recursive_absolute("%s/%s/sprites" % [MODS_DIR, EDITOR_MOD])
	img.save_png("%s/%s/sprites/%s" % [MODS_DIR, EDITOR_MOD, file])
	_sprites.erase(file)


static func import_sprite(source_path: String, name_hint: String) -> String:
	var img := Image.load_from_file(source_path)
	if img == null or img.is_empty():
		return ""
	var file := name_hint.get_basename() + ".png"
	DirAccess.make_dir_recursive_absolute("%s/%s/sprites" % [MODS_DIR, EDITOR_MOD])
	img.save_png("%s/%s/sprites/%s" % [MODS_DIR, EDITOR_MOD, file])
	_sprites.erase(file)
	return file


## progression.json by dotted path (stat points, upgrades, prices).
static func progression(path: String, default: Variant) -> Variant:
	var node: Variant = _read("progression.json")
	for key in path.split("."):
		if node is Dictionary and node.has(key):
			node = node[key]
		else:
			return default
	return node


## Reads config.json by dotted path, e.g. get_value("horde.start_count", 6).
static func get_value(path: String, default: Variant) -> Variant:
	var node: Variant = _read("config.json")
	for key in path.split("."):
		if node is Dictionary and node.has(key):
			node = node[key]
		else:
			return default
	return node


## Same as get_value but reads scaling.json (difficulty tuning).
static func scaling(path: String, default: Variant) -> Variant:
	var node: Variant = _read("scaling.json")
	for key in path.split("."):
		if node is Dictionary and node.has(key):
			node = node[key]
		else:
			return default
	return node


static func get_float(path: String, default: float) -> float:
	return float(get_value(path, default))


static func get_int(path: String, default: int) -> int:
	return int(get_value(path, default))


static func get_bool(path: String, default: bool) -> bool:
	return bool(get_value(path, default))


## blocks.json with colours turned into Color and missing fields filled in.
static func blocks() -> Dictionary:
	var out: Dictionary = {}
	var raw: Dictionary = _read("blocks.json")
	for id in raw:
		if str(id).begins_with("_"):
			continue
		var b: Dictionary = raw[id]
		out[id] = {
			"name": str(b.get("name", id)),
			"cost": int(b.get("cost", 10)),
			"scrap": int(b.get("scrap", 0)),
			"short": str(b.get("short", "")),
			"hp": float(b.get("hp", 50.0)),
			"passable": bool(b.get("passable", false)),
			"solid": bool(b.get("solid", false)),
			"family": str(b.get("family", "barricade")),
			"material": str(b.get("material", id)),
			"color": Color.html(str(b.get("color", "#888888"))),
		}
	return out


static func weapon_ids() -> Array:
	return _read("weapons.json").keys()


static func make_weapon(id: String) -> WeaponData:
	var raw: Dictionary = _read("weapons.json")
	if not raw.has(id):
		push_error("Config: unknown weapon '%s'" % id)
		return null
	var d: Dictionary = raw[id]
	var w := WeaponData.new()
	w.id = id
	w.display_name = str(d.get("name", id))
	w.sprite = str(d.get("sprite", ""))
	w.pose = str(d.get("pose", "handgun"))
	w.sound = str(d.get("sound", ""))
	w.sound_db = float(d.get("sound_db", 0.0))
	w.damage = float(d.get("damage", w.damage))
	w.fire_rate = float(d.get("fire_rate", w.fire_rate))
	w.bullet_range = float(d.get("range", w.bullet_range))
	w.bullet_speed = float(d.get("bullet_speed", w.bullet_speed))
	w.projectile_count = int(d.get("projectiles", w.projectile_count))
	w.fan_degrees = float(d.get("fan_degrees", w.fan_degrees))
	w.veer_chance = float(d.get("veer_chance", w.veer_chance))
	w.veer_degrees = float(d.get("veer_degrees", w.veer_degrees))
	w.magazine_size = int(d.get("magazine", w.magazine_size))
	w.reload_time = float(d.get("reload_time", w.reload_time))
	w.pierce_bodies = float(d.get("pierce_bodies", 1.0))
	w.knockback = float(d.get("knockback", 30.0))
	w.headshot_bonus = float(d.get("headshot_bonus", 0.0))
	w.bullet_radius = float(d.get("bullet_radius", w.bullet_radius))
	w.laser_level = int(d.get("laser_level", 1))
	w.laser_max_level = int(d.get("laser_max_level", 5))
	w.upgrade_overrides = d.get("upgrade_overrides", {})
	w.fixed = bool(d.get("fixed", false))
	w.effect = str(d.get("effect", ""))
	w.blast_radius = float(d.get("blast_radius", 70.0))
	w.chain_range = float(d.get("chain_range", 130.0))
	w.base = load("res://scripts/upgrades.gd").snapshot(w)
	w.color = Color.html(str(d.get("color", "#ffe680")))
	return w
