extends Node
## Rewarded video ads. Game code only calls `Ads.show_rewarded(callback)`; the callback runs when
## the player has earned the reward (or straight away if ads are off / unavailable).
##
## WHERE TO PUT YOUR ID: data/ads.json (app_id_* and rewarded_* / interstitial_*). That is the
## only place. The values there now are Google's public TEST ids.
##
## This file does NOT contain the Google SDK. On a phone it looks for an AdMob plugin singleton
## (e.g. the "poing-studios Godot AdMob" plugin, installed in the Android/iOS export). Without
## one (desktop, editor, tests) it simulates a short ad so the flow can be played.
## The three `_plugin_*` functions are the only place to adapt if your plugin's API differs.

signal reward_earned
signal closed
signal note(text: String)        # what the ad did, for a toast (testing aid)

var _events: Array = []

const Config = preload("res://scripts/config.gd")

var _plugin: Object = null
var _pending: Callable = Callable()
var busy := false


func _ready() -> void:
	if not enabled():
		return
	for name in ["PoingGodotAdMob", "AdMob", "GodotAdMob"]:
		if Engine.has_singleton(name):
			_plugin = Engine.get_singleton(name)
			break
	if _plugin == null:                         # any other plugin that has "admob" in its singleton name
		for name in Engine.get_singleton_list():
			if str(name).to_lower().contains("admob"):
				_plugin = Engine.get_singleton(name)
				break
	if _plugin:
		_plugin_init()


## Last-resort signal that the ad is over: the game window got focus back after the ad screen was shown.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and busy and _shown:
		_left_app = true
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN and busy and _shown and _left_app:
		_left_app = false
		_events.append("back in game")
		_on_dismissed()


var _left_app := false


func _read_cfg() -> Dictionary:
	var f := FileAccess.open("res://data/ads.json", FileAccess.READ)
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {}


func enabled() -> bool:
	return bool(_read_cfg().get("enabled", false))


func has_real_ads() -> bool:
	return _plugin != null


func _key(base: String) -> String:
	return "%s_%s" % [base, "ios" if OS.get_name() == "iOS" else "android"]


func unit_id(kind: String) -> String:
	return str(_read_cfg().get(_key(kind), ""))


## Shows a rewarded video; calls `on_reward` once if the player watched it.
## If the real plugin cannot show one (not installed, wrong API, no fill, no answer in
## `real_timeout` seconds) the sample ad screen plays instead, with a line saying why, so the
## flow always works while testing. Set "fallback_to_sample": false in ads.json to disable that.
func show_rewarded(on_reward: Callable) -> void:
	if busy:
		return
	if not enabled():
		on_reward.call()
		return
	busy = true
	_pending = on_reward
	_token += 1
	if _plugin != null or _poing_available():
		var t := _token
		_real_started(t)
	else:
		_diag = "no ad plugin found. Singletons: %s" % _ad_singletons()
		await _sample()


var _token := 0
var _earned := false
var _shown := false          # the real ad has loaded / started playing
var _diag := ""


func _real_started(t: int) -> void:
	_shown = false
	_earned = false
	_events = []
	var ok := _plugin_show_rewarded()
	if not ok and _poing_available():
		ok = _poing_show()
	if not ok:
		await _fallback(t, "plugin found but its API was not recognised. %s" % _plugin_summary())
		return
	# Stage 1: the ad must load and start within real_timeout. Stage 2: once it is on screen it
	# may take as long as a video lasts (max_ad_seconds) before we give up on a reward callback.
	var waited := 0.0
	var load_limit := float(_read_cfg().get("real_timeout", 12.0))
	var play_limit := float(_read_cfg().get("max_ad_seconds", 120.0))
	while busy and t == _token:
		await get_tree().create_timer(0.25).timeout
		waited += 0.25
		if _shown:
			if waited > play_limit + load_limit:
				break
		elif waited > load_limit:
			break
	if busy and t == _token:
		await _fallback(t, "the ad %s. %s" % ["did not finish in time" if _shown else "did not start in time", _plugin_summary()])


func _fallback(t: int, why: String) -> void:
	if not busy or t != _token:
		return
	push_warning("Ads: " + why)
	if bool(_read_cfg().get("fallback_to_sample", true)):
		_diag = why
		await _sample()
	else:
		_finish(false)


func _sample() -> void:
	var secs := float(_read_cfg().get("desktop_fake_seconds", 3.0))
	var t := _token
	await _fake_ad(secs)
	if busy and t == _token:
		_finish(true)


func _ad_singletons() -> String:
	var out: Array = []
	for n in Engine.get_singleton_list():
		var l := str(n).to_lower()
		if "ad" in l or "admob" in l or "poing" in l:
			out.append(n)
	return ", ".join(out) if not out.is_empty() else "none"


## Stand-in for a real ad (no AdMob plugin installed): a visible screen with a countdown,
## so the flow can be seen and felt on a phone too.
func _fake_ad(secs: float) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.92)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(dim)
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 30)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.add_child(l)
	var left := secs
	while left > 0.0:
		l.text = "Sample ad\n\nReward in %d s\n\n(%s)" % [ceili(left), _diag]
		await get_tree().create_timer(0.1, true).timeout
		left -= 0.1
	layer.queue_free()


func _finish(earned: bool) -> void:
	busy = false
	var cb := _pending
	_pending = Callable()
	if earned:
		reward_earned.emit()
		if cb.is_valid():
			cb.call()
	closed.emit()


# --- plugin glue: adapt these three if your plugin is named differently ----------------------
func _plugin_init() -> void:
	for m in ["initialize", "init", "initialise"]:
		if _plugin.has_method(m):
			_plugin.call(m)
			break
	# Listen to the plugin's signals by what they are called, since every plugin names them differently.
	for sig in _plugin.get_signal_list():
		var n := str(sig["name"]).to_lower()
		var argc: int = sig["args"].size()
		if not ("reward" in n or "earn" in n):
			continue
		if "fail" in n or "error" in n:
			_conn(sig["name"], on_plugin_failed, argc)
		elif "earn" in n or "complete" in n or "granted" in n:
			_conn(sig["name"], on_plugin_rewarded, argc)
		elif "loaded" in n:
			_conn(sig["name"], _on_loaded, argc)
		elif "dismiss" in n or "closed" in n:
			_conn(sig["name"], _on_dismissed, argc)
		elif "show" in n or "opened" in n or "impression" in n:
			_conn(sig["name"], _on_started, argc)
		_events_for.append(str(sig["name"]))


func _conn(sig_name: String, c: Callable, argc: int) -> void:
	_plugin.connect(sig_name, c.unbind(argc) if argc > 0 else c)


func _find_method(words: Array) -> String:
	for m in _plugin.get_method_list():
		var n := str(m["name"]).to_lower()
		var ok := true
		for w in words:
			if not (w in n):
				ok = false
		if ok:
			return str(m["name"])
	return ""


func _plugin_summary() -> String:
	if _plugin == null:
		return "singletons: %s" % _ad_singletons()
	var sigs: Array = []
	for sg in _plugin.get_signal_list():
		if "reward" in str(sg["name"]).to_lower():
			sigs.append(sg["name"])
	var ms: Array = []
	for m in _plugin.get_method_list():
		if "reward" in str(m["name"]).to_lower():
			ms.append(m["name"])
	return "methods: %s | signals: %s" % [", ".join(ms), ", ".join(sigs)]


var _events_for: Array = []
var _load_name := ""
var _show_name := ""


func _plugin_show_rewarded() -> bool:
	if _plugin == null:
		return false
	_load_name = _find_method(["load", "reward"])
	_show_name = _find_method(["show", "reward"])
	if _show_name == "":
		return false
	var id := unit_id("rewarded")
	if _load_name != "":
		_plugin.call(_load_name, id)
		_awaiting_load = true
		_show_when_quiet()                      # plugins without a "loaded" signal: show after a moment
	else:
		_plugin.call(_show_name)
		_shown = true
	return true


var _awaiting_load := false


func _show_when_quiet() -> void:
	var t := _token
	await get_tree().create_timer(2.5).timeout
	if busy and t == _token and _awaiting_load:
		_on_loaded()


func _on_loaded() -> void:
	_events.append("loaded")
	if not busy or not _awaiting_load:
		return
	_awaiting_load = false
	_shown = true
	if _show_name != "":
		_plugin.call(_show_name)


func _on_started() -> void:
	_events.append("shown")
	_shown = true


func _on_dismissed() -> void:
	_events.append("closed")
	# Closed without the reward callback having come first: give the callbacks a moment, then count it as skipped.
	var t := _token
	await get_tree().create_timer(1.5).timeout
	if busy and t == _token:
		# closed, and no reward event ever came. Some plugins never send one: optionally pay out for a watched ad.
		if _shown and bool(_read_cfg().get("reward_on_close", true)):
			note.emit("Ad closed, no reward event received (events: %s). Rewarding anyway." % ", ".join(_events))
			_finish(true)
		else:
			note.emit("Ad closed without a reward (events: %s)" % ", ".join(_events))
			_finish(false)


# --- poing-studios "Godot AdMob" (Android): GDScript classes from addons/admob -----------------
func _poing_classes() -> Dictionary:
	var found := {}
	for g in ProjectSettings.get_global_class_list():
		found[str(g["class"])] = str(g["path"])
	return found


func _poing_available() -> bool:
	var c := _poing_classes()
	return c.has("RewardedAdLoader") and c.has("AdRequest") and c.has("RewardedAdLoadCallback") and c.has("OnUserEarnedRewardListener")


func _poing_show() -> bool:
	var c := _poing_classes()
	var loader = load(c["RewardedAdLoader"]).new()
	var cb = load(c["RewardedAdLoadCallback"]).new()
	var listener = load(c["OnUserEarnedRewardListener"]).new()
	listener.on_user_earned_reward = func(_item): on_plugin_rewarded()
	cb.on_ad_failed_to_load = func(err): _events.append("load failed"); on_plugin_failed("failed to load: %s" % str(err))
	cb.on_ad_loaded = func(ad):
		_events.append("loaded")
		_shown = true
		if c.has("FullScreenContentCallback"):
			var fs = load(c["FullScreenContentCallback"]).new()
			fs.on_ad_dismissed_full_screen_content = func(): _on_dismissed()
			fs.on_ad_failed_to_show_full_screen_content = func(_e): on_plugin_failed("failed to show")
			ad.full_screen_content_callback = fs
		ad.show(listener)
	loader.load(unit_id("rewarded"), load(c["AdRequest"]).new(), cb)
	return true


func on_plugin_rewarded() -> void:
	_events.append("reward")
	_earned = true
	if busy:
		_finish(true)


func on_plugin_failed(why := "the ad failed") -> void:
	if busy:
		await _fallback(_token, why)
