extends RefCounted
## The auto-save: one file with the run as it stood at the last dawn (user://run_save.json).
## main.gd builds the dictionary (_collect_save) and applies it again (_apply_save).

const PATH := "user://run_save.json"
const VERSION := 1


static func exists() -> bool:
	return FileAccess.file_exists(PATH) and not read().is_empty()


static func write(data: Dictionary) -> void:
	data["v"] = VERSION
	var f := FileAccess.open(PATH + ".tmp", FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data))
	f.close()
	# write to a temp file first so a phone dying mid-save never leaves a half-written run
	DirAccess.rename_absolute(ProjectSettings.globalize_path(PATH + ".tmp"), ProjectSettings.globalize_path(PATH))


static func read() -> Dictionary:
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(d) != TYPE_DICTIONARY or int(d.get("v", 0)) != VERSION:
		return {}
	return d


static func clear() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


## Short text for the menu button, e.g. "Day 7".
static func summary() -> String:
	var d := read()
	return "Day %d" % int(d.get("day", 1)) if not d.is_empty() else ""
