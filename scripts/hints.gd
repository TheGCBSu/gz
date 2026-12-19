extends Control
## One-time tips that appear at the moment they matter, if "Tutorial hints" is on in the menu.
## Each tip shows once and is remembered on the device. Turning the switch off hides them all;
## turning it on again brings them back. Only one is on screen at a time.

const SessionScript = preload("res://scripts/session.gd")
const HudStyle = preload("res://scripts/hud_style.gd")

var _label: Label
var _queue: Array = []        # [id, text, seconds]
var _current := ""
var _left := 0.0
var _session_shown := {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_size_override("font_size", 22)
	var sb := HudStyle.pill(16, 0.78)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	sb.border_color = Color(1.0, 0.85, 0.35, 0.6)
	sb.set_border_width_all(2)
	_label.add_theme_stylebox_override("normal", sb)
	_label.anchor_left = 0.5
	_label.anchor_right = 0.5
	_label.anchor_top = 0.0
	_label.anchor_bottom = 0.0
	_label.offset_left = -330
	_label.offset_right = 330
	_label.offset_top = 128
	_label.grow_vertical = Control.GROW_DIRECTION_END
	_label.modulate.a = 0.0
	add_child(_label)


## Ask to show a tip. Ignored when tips are off or this one has been shown before.
func show_hint(id: String, text: String, seconds := 7.0) -> void:
	if not SessionScript.tutorial_on() or _session_shown.has(id) or SessionScript.hint_seen(id):
		return
	_session_shown[id] = true
	_queue.append([id, text, seconds])


## Takes the current tip away early (the player did what it asked).
func done(id: String) -> void:
	if _current == id:
		_left = minf(_left, 0.4)
	_queue = _queue.filter(func(q): return q[0] != id)


func _process(delta: float) -> void:
	if _current == "" and not _queue.is_empty():
		var q: Array = _queue.pop_front()
		_current = q[0]
		_label.text = q[1]
		_left = float(q[2])
		SessionScript.mark_hint(_current)
	if _current != "":
		_left -= delta
		var a := clampf(minf(_left, 6.0) * 2.0, 0.0, 1.0)
		_label.modulate.a = move_toward(_label.modulate.a, a, delta * 4.0)
		if _left <= 0.0 and _label.modulate.a <= 0.01:
			_current = ""
	elif _label.modulate.a > 0.0:
		_label.modulate.a = move_toward(_label.modulate.a, 0.0, delta * 4.0)
