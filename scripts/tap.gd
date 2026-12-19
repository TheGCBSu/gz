extends RefCounted
## One place that says "was this a tap/click", for UI built from raw gui_input.
## A touch counts only when the engine is not already turning touches into mouse clicks
## (otherwise the same finger would be seen twice).


static func pressed(e: InputEvent) -> bool:
	if e is InputEventMouseButton:
		return e.pressed and e.button_index == MOUSE_BUTTON_LEFT
	if e is InputEventScreenTouch:
		return e.pressed and not Input.emulate_mouse_from_touch
	return false


static func released(e: InputEvent) -> bool:
	if e is InputEventMouseButton:
		return (not e.pressed) and e.button_index == MOUSE_BUTTON_LEFT
	if e is InputEventScreenTouch:
		return (not e.pressed) and not Input.emulate_mouse_from_touch
	return false


static func moved(e: InputEvent) -> bool:
	if e is InputEventMouseMotion:
		return true
	return e is InputEventScreenDrag and not Input.emulate_mouse_from_touch
