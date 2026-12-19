extends Control
const TapScript = preload("res://scripts/tap.gd")
## Lets the player move and resize the on-screen buttons (Pause > Customize layout).
## Parts register themselves; each one keeps its original place and the saved layout is only a
## shift (dx, dy) and a scale, so a reset or a changed default never strands a button off-screen.

const SessionScript = preload("res://scripts/session.gd")

signal closed

var controls: Control                  # touch_controls.gd: the two wheels
var _items := {}                       # key -> {node, mode, base}
var _layout := {}
var _selected := ""
var _dragging := false
var _resizing := false
var _start_scale := 1.0
var _start_dist := 1.0
var _drag_from := Vector2.ZERO
var _bar: PanelContainer
var _hint: Label
var active := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	_build_bar()


## mode "pos": the part is placed with `position`; "off": with anchors and offsets (_place).
func register(key: String, node: Control, mode := "off") -> void:
	var base := {}
	if mode == "pos":
		base["pos"] = node.position
	else:
		base["off"] = Vector4(node.offset_left, node.offset_top, node.offset_right, node.offset_bottom)
	_items[key] = {"node": node, "mode": mode, "base": base}


func apply_saved() -> void:
	_layout = SessionScript.hud_layout()
	for k in _items:
		_apply(k)
	if controls != null:
		_apply_sticks()


func _lay(key: String) -> Array:
	return _layout.get(key, [0.0, 0.0, 1.0])


func _apply(key: String) -> void:
	var it: Dictionary = _items[key]
	var node: Control = it["node"]
	var v: Array = _lay(key)
	var d := Vector2(float(v[0]), float(v[1]))
	if it["mode"] == "pos":
		node.position = it["base"]["pos"] + d
	else:
		var b: Vector4 = it["base"]["off"]
		node.offset_left = b.x + d.x
		node.offset_top = b.y + d.y
		node.offset_right = b.z + d.x
		node.offset_bottom = b.w + d.y
	node.scale = Vector2.ONE * float(v[2])
	node.pivot_offset = node.size * 0.5
	if not node.resized.is_connected(_refit.bind(node)):
		node.resized.connect(_refit.bind(node))


func _refit(node: Control) -> void:
	node.pivot_offset = node.size * 0.5


func _apply_sticks() -> void:
	var m: Array = _lay("move_stick")
	var a: Array = _lay("aim_stick")
	controls.move_offset = Vector2(float(m[0]), float(m[1]))
	controls.aim_offset = Vector2(float(a[0]), float(a[1]))
	controls.move_scale = float(m[2])
	controls.aim_scale = float(a[2])
	controls.queue_redraw()


# --------------------------------------------------------------------- editing

func open() -> void:
	active = true
	show()
	_selected = ""
	if controls != null:
		controls.set_process_input(false)
		controls.edit_mode = true
		controls.queue_redraw()
	_hint.text = _HELP
	_place_bar()
	queue_redraw()


func close() -> void:
	active = false
	hide()
	if controls != null:
		controls.set_process_input(true)
		controls.edit_mode = false
		controls.queue_redraw()
	closed.emit()


func _rect_of(key: String) -> Rect2:
	if key == "move_stick" or key == "aim_stick":
		var c: Vector2 = controls._move_center() if key == "move_stick" else controls._aim_center()
		var r: float = controls.ZONE_RADIUS * (controls.move_scale if key == "move_stick" else controls.aim_scale)
		return Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)
	var n: Control = _items[key]["node"]
	return n.get_global_transform() * Rect2(Vector2.ZERO, n.size)


func _keys() -> Array:
	var ks: Array = _items.keys()
	ks.append("move_stick")
	ks.append("aim_stick")
	return ks


func _vis(key: String) -> bool:
	if key == "move_stick" or key == "aim_stick":
		return true
	var n: Control = _items[key]["node"]
	return n.visible or active and key in ["reload", "info"]


func _pick(p: Vector2) -> String:
	var best := ""
	var best_area := INF
	for k in _keys():
		if not _vis(k):
			continue
		var r := _rect_of(k).grow(8.0)
		if r.has_point(p) and r.get_area() < best_area:
			best = k
			best_area = r.get_area()
	return best


## Puts the help card where it covers the fewest parts (top, upper-middle, lower-middle or bottom of the screen).
func _place_bar() -> void:
	var h := maxf(_bar.size.y, 130.0)
	var w := 500.0
	var s := get_viewport_rect().size
	var best_y := 400.0
	var best_cost := INF
	for y in [70.0, 230.0, 400.0, s.y - h - 12.0]:
		var card := Rect2(Vector2((s.x - w) * 0.5, y), Vector2(w, h))
		var cost := 0.0
		for k in _keys():
			if _vis(k):
				var inter := card.intersection(_rect_of(k))
				cost += maxf(0.0, inter.size.x) * maxf(0.0, inter.size.y)
		if cost < best_cost - 1.0:
			best_cost = cost
			best_y = y
	_bar.offset_top = best_y


## True when the point is on the rim of the part (the outer band, or just outside it): that is the resize zone.
func _on_edge(key: String, p: Vector2) -> bool:
	var r := _rect_of(key)
	var band := clampf(minf(r.size.x, r.size.y) * 0.28, 16.0, 40.0)
	return not r.grow(-band).has_point(p)


func _gui_input(event: InputEvent) -> void:
	if not active:
		return
	if TapScript.pressed(event):
		_selected = _pick(event.position)
		_dragging = false
		_resizing = false
		_drag_from = event.position
		if _selected != "":
			if _on_edge(_selected, event.position):
				_resizing = true
				_start_scale = float(_lay(_selected)[2])
				_start_dist = maxf(8.0, event.position.distance_to(_rect_of(_selected).get_center()))
				_hint.text = "Resizing: drag away from the middle to grow, toward it to shrink."
			else:
				_dragging = true
				_hint.text = "Moving: drag to place it."
		else:
			_hint.text = _HELP
		queue_redraw()
	elif TapScript.released(event):
		if (_dragging or _resizing) and _selected != "":
			_save(_selected)
		_dragging = false
		_resizing = false
		_place_bar()
		queue_redraw()
	elif TapScript.moved(event) and _selected != "":
		if _dragging:
			var delta: Vector2 = event.position - _drag_from
			_drag_from = event.position
			_shift(_selected, delta)
			queue_redraw()
		elif _resizing:
			var d: float = event.position.distance_to(_rect_of(_selected).get_center())
			_set_scale(_start_scale * d / _start_dist)
			queue_redraw()


func _shift(key: String, delta: Vector2) -> void:
	var v: Array = _lay(key).duplicate()
	var nx := float(v[0]) + delta.x
	var ny := float(v[1]) + delta.y
	var before := _rect_of(key)
	var want := Rect2(before.position + delta, before.size)
	var screen := get_viewport_rect()
	if want.position.x < 0.0 or want.position.y < 0.0 or want.end.x > screen.size.x or want.end.y > screen.size.y:
		nx = float(v[0]) + clampf(delta.x, -before.position.x, screen.size.x - before.end.x)
		ny = float(v[1]) + clampf(delta.y, -before.position.y, screen.size.y - before.end.y)
	v[0] = nx
	v[1] = ny
	_layout[key] = v
	_refresh(key)


func _refresh(key: String) -> void:
	if key == "move_stick" or key == "aim_stick":
		_apply_sticks()
	else:
		_apply(key)


func _save(key: String) -> void:
	SessionScript.set_hud_item(key, _lay(key))


func _set_scale(value: float) -> void:
	var v: Array = _lay(_selected).duplicate()
	v[2] = clampf(value, 0.6, 1.8)
	_layout[_selected] = v
	_refresh(_selected)
	var r := _rect_of(_selected)                     # growing must not push it off the screen
	var s := get_viewport_rect()
	var fix := Vector2(maxf(0.0, -r.position.x) - maxf(0.0, r.end.x - s.size.x), maxf(0.0, -r.position.y) - maxf(0.0, r.end.y - s.size.y))
	if fix != Vector2.ZERO:
		_shift(_selected, fix)


func _reset_all() -> void:
	SessionScript.reset_hud()
	_layout = {}
	apply_saved()
	_selected = ""
	queue_redraw()


func _draw() -> void:
	if not active:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.35))
	for k in _keys():
		if not _vis(k):
			continue
		var r := _rect_of(k)
		var sel: bool = k == _selected
		draw_rect(r, Color(1, 0.9, 0.2, 0.18) if sel else Color(1, 1, 1, 0.06))
		draw_rect(r, Color(1, 0.9, 0.2, 0.95) if sel else Color(1, 1, 1, 0.5), false, 3.0 if sel else 1.5)
		if sel:
			for c in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
				draw_circle(c, 9.0, Color(1, 0.9, 0.2, 1))
				draw_circle(c, 9.0, Color(0, 0, 0, 0.6), false, 2.0)


const _HELP := "Drag the middle of a part to move it. Drag its edge to resize it."


func _build_bar() -> void:
	_bar = PanelContainer.new()
	add_child(_bar)
	_bar.anchor_left = 0.5
	_bar.anchor_right = 0.5
	_bar.anchor_top = 0.0
	_bar.anchor_bottom = 0.0
	_bar.offset_left = -250
	_bar.offset_right = 250
	_bar.offset_top = 400
	_bar.grow_vertical = Control.GROW_DIRECTION_END
	_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_bar.add_child(box)
	_hint = Label.new()
	_hint.text = _HELP
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.custom_minimum_size = Vector2(480, 0)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_hint)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	for spec in [["Reset all", func(): _reset_all()], ["Done", func(): close()]]:
		var b := Button.new()
		b.text = spec[0]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(130, 56)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(spec[1])
		row.add_child(b)
