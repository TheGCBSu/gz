extends Node
## Finger-drag scrolling for a ScrollContainer, whatever the buttons inside it are.
## Godot's own touch scrolling gives up when the finger starts on a button, which is most of
## our menus. This listens for press / drag / release (mouse or touch, see tap.gd), scrolls
## the parent, cancels the button the finger started on, and coasts a little after release.
## Controls that need their own drag (sliders, text boxes, the sprite paint grid) are left alone:
## give such a control the meta "no_scroll", or use one of the classes in _OWN_DRAG.

const TapScript = preload("res://scripts/tap.gd")
const THRESHOLD := 12.0
const _OWN_DRAG := ["Slider", "LineEdit", "TextEdit", "SpinBox", "ItemList", "ScrollBar"]

static var suspended := false     # true while something else is dragging (the hotbar palette)
var sc: ScrollContainer
var _down := false
var _dragging := false
var _last := Vector2.ZERO
var _from := Vector2.ZERO
var _vel := 0.0
var _coast := 0.0


static func attach(container: ScrollContainer) -> void:
	container.scroll_deadzone = 100000          # switch off the built-in touch scroll; this replaces it
	var n: Node = (load("res://scripts/touch_scroll.gd") as GDScript).new()
	n.set("sc", container)
	n.name = "TouchScroll"
	container.add_child(n)


func _input(event: InputEvent) -> void:
	if sc == null or not sc.is_visible_in_tree() or suspended:
		_down = false
		return
	if TapScript.pressed(event):
		_coast = 0.0
		_down = false
		_dragging = false
		var p: Vector2 = event.position
		if sc.get_global_rect().has_point(p) and not _deeper_scroll_has(p) and not _own_drag_at(sc, p):
			_down = true
			_from = p
			_last = p
			_vel = 0.0
	elif TapScript.released(event):
		if _dragging:
			_coast = _vel
		_down = false
		_dragging = false
	elif TapScript.moved(event) and _down:
		var p: Vector2 = event.position
		if not _dragging:
			if p.distance_to(_from) < THRESHOLD:
				return
			_dragging = true
			_cancel_buttons(sc)
			_last = p
		var dy := p.y - _last.y
		_last = p
		sc.scroll_vertical = int(sc.scroll_vertical - dy)
		_vel = lerpf(_vel, -dy / maxf(get_process_delta_time(), 0.001), 0.4)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _coast != 0.0 and not _down:
		sc.scroll_vertical = int(sc.scroll_vertical + _coast * delta)
		_coast *= exp(-5.0 * delta)
		if absf(_coast) < 20.0:
			_coast = 0.0


## A ScrollContainer nested inside this one that also holds the point scrolls instead of this one.
func _deeper_scroll_has(p: Vector2) -> bool:
	for n in sc.find_children("*", "ScrollContainer", true, false):
		if n != sc and n.is_visible_in_tree() and n.get_global_rect().has_point(p) and n.has_node("TouchScroll"):
			return true
	return false


func _own_drag_at(root: Node, p: Vector2) -> bool:
	for c in root.get_children():
		if c is Control and c.visible:
			if c.get_global_rect().has_point(p):
				if c.has_meta("no_scroll"):
					return true
				for cls in _OWN_DRAG:
					if c.is_class(cls):
						return true
			if _own_drag_at(c, p):
				return true
	return false


## The button the finger went down on must not fire when the finger lifts after a drag.
func _cancel_buttons(root: Node) -> void:
	for c in root.get_children():
		if c is BaseButton and c.get_global_rect().has_point(_from) and not c.disabled:
			c.disabled = true
			c.disabled = false
		_cancel_buttons(c)
