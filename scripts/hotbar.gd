extends PanelContainer
const TouchScroll = preload("res://scripts/touch_scroll.gd")
const TapScript = preload("res://scripts/tap.gd")
## One bar: [pickaxe] [slot][slot][slot][slot] [...] [swap]
##   Day:   the swap button flips the four slots between blocks and guns.
##          The pickaxe (blocks mode) demolishes: your blocks refund, natural ones cost.
##   Night: guns only; the swap button and the pickaxe are gone, "..." still opens the gun inventory.
## "..." opens a palette: all block types (blocks mode) or your guns, up to 10 (gun mode).
## Hold a gun slot by day to upgrade that gun.

signal weapon_selected(index: int)     # index into the player's gun inventory
signal weapon_hold(index: int)         # held by day: open its upgrades
signal block_selected(id: String)      # "" means nothing selected, DEMOLISH_ID is the pickaxe
signal buy_gun_requested

const Config = preload("res://scripts/config.gd")
const Session = preload("res://scripts/session.gd")
const DEMOLISH_ID := "demolish"
const REPAIR_ID := "repair"
const SLOT := Vector2(96, 84)
const SLOTS := 4
const HOLD_SECONDS := 0.45

var popup_layer: Control               # full-screen catcher behind the palette; main adds it to the touch blockers

var _day_mode := "blocks"             # the bar used last in the day; the next morning starts there
var _mode := "blocks"                  # what the four slots show
var _night := false
var _slots: Array[Button] = []
var _slot_bars: Array[ProgressBar] = []
var _pick_button: Button
var _repair_button: Button
var hardcore := false:                # the repair tool only exists in hardcore mode
	set(v):
		hardcore = v
		if _repair_button != null:
			_sync()
var _more_button: Button
var _swap_button: Button
var _block_defs := {}                  # id -> def
var _block_slots: Array = []           # 4 block ids
var _gun_slots: Array = [0, -1, -1, -1]    # 4 inventory indices (-1 = empty)
var _weapons: Array = []
var _current := 0
var _selected := ""
var _money := 0
var _scrap := 0
var _target_slot := 0                  # which slot the palette fills
var _seen := {}                        # gun instance ids that were already placed on the bar
var _selected_style: StyleBoxFlat
var _hold_slot := -1
var _hold_t := 0.0
var _hold_fired := false
var _palette: PanelContainer
var _palette_body: VBoxContainer
var _palette_head: VBoxContainer       # title and the slot chooser (always visible)
var _palette_list: VBoxContainer       # what scrolls
var _palette_scroll: ScrollContainer
var _items: Array = []                 # palette entries: {btn, kind ("block"/"gun"), id}
var _tiles: Array[Button] = []         # the bar shown at the top of the palette (drop targets)
var _drag := {}                        # {item, from, t, active}
var _ghost: Control
const DRAG_HOLD := 0.22                # seconds a finger rests on an item before it can be dragged


func _ready() -> void:
	_selected_style = StyleBoxFlat.new()
	_selected_style.bg_color = Color(0.20, 0.36, 0.58)
	_selected_style.border_color = Color(1.0, 0.85, 0.3)
	_selected_style.set_border_width_all(3)
	_selected_style.set_corner_radius_all(4)

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	margin.add_child(row)

	_pick_button = _make_slot()
	_pick_button.custom_minimum_size = Vector2(76, SLOT.y)
	_pick_button.icon = Config.load_sprite("icon_pickaxe.png", true)
	_pick_button.text = "Demolish" if _pick_button.icon == null else ""
	_pick_button.tooltip_text = "Demolish"
	_pick_button.add_theme_constant_override("icon_max_width", 44)
	_pick_button.expand_icon = true
	_pick_button.pressed.connect(_on_pick_pressed)
	row.add_child(_pick_button)
	_repair_button = _make_slot()
	_repair_button.custom_minimum_size = Vector2(76, SLOT.y)
	_repair_button.text = "Repair"
	_repair_button.add_theme_font_size_override("font_size", 20)
	_repair_button.pressed.connect(_on_repair_pressed)
	row.add_child(_repair_button)

	for i in SLOTS:
		var b := _make_slot()
		b.custom_minimum_size = SLOT
		b.add_theme_constant_override("icon_max_width", 48)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.button_down.connect(_slot_down.bind(i))
		b.button_up.connect(_slot_up.bind(i))
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.max_value = 1.0
		bar.custom_minimum_size = Vector2(0, 6)
		bar.size_flags_vertical = Control.SIZE_SHRINK_END
		bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.visible = false
		b.add_child(bar)
		row.add_child(b)
		_slots.append(b)
		_slot_bars.append(bar)

	_more_button = _make_slot()
	_more_button.toggle_mode = false
	_more_button.custom_minimum_size = Vector2(60, SLOT.y)
	_more_button.text = "..."
	_more_button.add_theme_font_size_override("font_size", 30)
	_more_button.pressed.connect(_open_palette)
	row.add_child(_more_button)

	_swap_button = _make_slot()
	_swap_button.toggle_mode = false
	_swap_button.custom_minimum_size = Vector2(84, SLOT.y)
	_swap_button.add_theme_constant_override("icon_max_width", 36)
	_swap_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_swap_button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	_swap_button.text = "Swap"
	_swap_button.pressed.connect(_on_swap_pressed)
	row.add_child(_swap_button)

	_build_palette()


## blocks: the Grid.defs dictionary. weapons: the player's inventory (WeaponData or null).
func setup(blocks: Dictionary, weapons: Array) -> void:
	_block_defs = blocks
	_block_slots = Session.hotbar_blocks().duplicate()
	for i in _block_slots.size():
		if not _block_defs.has(_block_slots[i]):
			_block_slots[i] = _block_defs.keys()[0]
	reset_guns()
	set_weapons(weapons, 0)


## A fresh run: only the first gun is on the bar.
func reset_guns() -> void:
	_gun_slots = [0, -1, -1, -1]
	_seen.clear()


func _process(delta: float) -> void:
	_drag_tick(delta)
	if _hold_slot < 0:
		return
	_hold_t += delta
	_slot_bars[_hold_slot].value = minf(1.0, _hold_t / HOLD_SECONDS)
	if _hold_t >= HOLD_SECONDS and not _hold_fired:
		_hold_fired = true
		_slot_bars[_hold_slot].visible = false
		var gi: int = _gun_slots[_hold_slot]
		if _mode == "guns" and not _night and gi >= 0:
			weapon_hold.emit(gi)


func _slot_down(i: int) -> void:
	_hold_slot = i
	_hold_t = 0.0
	_hold_fired = false
	if _mode == "guns" and not _night and _gun_slots[i] >= 0:
		_slot_bars[i].visible = true
		_slot_bars[i].value = 0.0


func _slot_up(i: int) -> void:
	_slot_bars[i].visible = false
	var fired := _hold_fired
	_hold_slot = -1
	if fired:
		return
	_target_slot = i
	if _mode == "blocks":
		var id: String = _block_slots[i]
		if not _slots[i].disabled:
			_selected = "" if _selected == id else id
			_sync()
			block_selected.emit(_selected)
	else:
		var gi: int = _gun_slots[i]
		if gi >= 0 and gi < _weapons.size() and _weapons[gi] != null:
			weapon_selected.emit(gi)
			_sync()


func _on_repair_pressed() -> void:
	_selected = "" if _selected == REPAIR_ID else REPAIR_ID
	_sync()
	block_selected.emit(_selected)


func _on_pick_pressed() -> void:
	_selected = "" if _selected == DEMOLISH_ID else DEMOLISH_ID
	_sync()
	block_selected.emit(_selected)


func _on_swap_pressed() -> void:
	clear_selection()
	_mode = "guns" if _mode == "blocks" else "blocks"
	if not _night:
		_day_mode = _mode
	_sync()


func set_day_mode(day: bool) -> void:
	var was_night := _night
	_night = not day
	if _night:
		_mode = "guns"
		clear_selection()
		close_palette()
	elif was_night:
		_mode = _day_mode             # morning: back on the bar it was last used on
	_sync()


func set_weapons(weapons: Array, current: int) -> void:
	_weapons = weapons
	_current = current
	# Drop slots that lost their gun, put newly bought guns on the first free slot.
	for s in SLOTS:
		var gi: int = _gun_slots[s]
		if gi >= 0 and (gi >= _weapons.size() or _weapons[gi] == null):
			_gun_slots[s] = -1
	for i in _weapons.size():
		var w = _weapons[i]
		if w == null:
			continue
		var key: int = w.get_instance_id()
		if _seen.has(key) or _gun_slots.has(i):
			_seen[key] = true
			continue
		_seen[key] = true
		var free := _gun_slots.find(-1)
		if free >= 0:
			_gun_slots[free] = i
	_sync()
	if _palette.visible:
		_fill_palette()


func set_current_weapon(index: int) -> void:
	_current = index
	_sync()


## Greys out blocks the player cannot afford. Deselects one that became unaffordable.
func _can_afford(d: Dictionary) -> bool:
	return int(d["cost"]) <= _money and int(d.get("scrap", 0)) <= _scrap


func _price(d: Dictionary) -> String:
	var sc := int(d.get("scrap", 0))
	return "$%d" % d["cost"] + (" +%ds" % sc if sc > 0 else "")


func set_money(money: int, scrap := 0) -> void:
	_money = money
	_scrap = scrap
	for i in SLOTS:
		if _mode == "blocks":
			var id: String = _block_slots[i]
			var dis: bool = not _can_afford(_block_defs[id])
			_slots[i].disabled = dis
			if dis and _selected == id:
				_selected = ""
				_sync()
				block_selected.emit("")


func clear_selection() -> void:
	if _selected == "":
		return
	_selected = ""
	_sync()
	block_selected.emit("")


func _make_slot() -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 14)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.clip_text = true
	b.add_theme_stylebox_override("pressed", _selected_style)
	b.add_theme_stylebox_override("hover_pressed", _selected_style)
	return b


## Redraws the four slots, the swap button and the pickaxe for the current mode.
func _sync() -> void:
	_pick_button.visible = _mode == "blocks" and not _night
	_pick_button.set_pressed_no_signal(_selected == DEMOLISH_ID)
	_repair_button.visible = hardcore and _mode == "blocks" and not _night
	_repair_button.set_pressed_no_signal(_selected == REPAIR_ID)
	_swap_button.visible = not _night
	if _mode == "blocks":
		_swap_button.icon = _gun_icon()
	else:
		_swap_button.icon = Config.load_sprite("block_wood_wall.png", true)
	for i in SLOTS:
		var b := _slots[i]
		b.disabled = false
		if _mode == "blocks":
			var id: String = _block_slots[i]
			var d: Dictionary = _block_defs[id]
			b.icon = Config.load_sprite("block_%s.png" % id, true)
			b.text = "%s\n%s" % [d["name"], _price(d)]
			b.set_pressed_no_signal(_selected == id)
			b.disabled = not _can_afford(d)
		else:
			var gi: int = _gun_slots[i]
			var w = _weapons[gi] if gi >= 0 and gi < _weapons.size() else null
			b.icon = Config.load_sprite(w.sprite) if w != null else null
			b.text = "%s" % (w.display_name if w != null else "-")
			b.set_pressed_no_signal(w != null and gi == _current)
			b.disabled = w == null


func _gun_icon() -> Texture2D:
	for w in _weapons:
		if w != null:
			return Config.load_sprite(w.sprite)
	return Config.load_sprite("pistol.png", true)


# --------------------------------------------------------------------- palette

func _build_palette() -> void:
	popup_layer = Control.new()
	popup_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	popup_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	popup_layer.visible = false
	popup_layer.gui_input.connect(func(e: InputEvent):
		if TapScript.pressed(e):
			close_palette())
	(func(): get_parent().add_child(popup_layer)).call_deferred()      # sits beside the bar, over the whole screen
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	popup_layer.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_palette = PanelContainer.new()
	_palette.mouse_filter = Control.MOUSE_FILTER_STOP
	popup_layer.add_child(_palette)
	_palette.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_palette.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_palette.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_palette.offset_bottom = -168
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.09, 0.10, 0.12, 0.97)
	bg.set_corner_radius_all(6)
	bg.border_color = Color(1, 1, 1, 0.15)
	bg.set_border_width_all(2)
	_palette.add_theme_stylebox_override("panel", bg)
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 12)
	_palette.add_child(m)
	_palette_body = VBoxContainer.new()
	_palette_body.add_theme_constant_override("separation", 8)
	_palette_body.custom_minimum_size = Vector2(640, 0)
	m.add_child(_palette_body)
	_palette_head = VBoxContainer.new()
	_palette_head.add_theme_constant_override("separation", 8)
	_palette_body.add_child(_palette_head)
	_palette_scroll = ScrollContainer.new()
	_palette_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_palette_scroll.custom_minimum_size = Vector2(0, 300)
	_palette_body.add_child(_palette_scroll)
	TouchScroll.attach(_palette_scroll)
	_palette_list = VBoxContainer.new()
	_palette_list.add_theme_constant_override("separation", 8)
	_palette_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_palette_scroll.add_child(_palette_list)
	var close := Button.new()
	close.text = "Done"
	close.custom_minimum_size = Vector2(0, 52)
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(close_palette)
	_palette_body.add_child(close)


func _open_palette() -> void:
	popup_layer.visible = true
	_fill_palette()


func close_palette() -> void:
	_end_drag()
	if popup_layer != null:
		popup_layer.visible = false


func _fill_palette() -> void:
	var keep := _palette_scroll.scroll_vertical
	_items.clear()
	_tiles.clear()
	for box in [_palette_head, _palette_list]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	var title := Label.new()
	title.text = ("Blocks" if _mode == "blocks" else "Guns") + ":  tap a slot, then tap an item  (or hold an item and drag it onto a slot)"
	title.add_theme_font_size_override("font_size", 18)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_palette_head.add_child(_slot_chooser())
	_palette_head.add_child(title)
	if _mode == "blocks":
		_fill_blocks()
	else:
		_fill_guns()
	(func(): _palette_scroll.scroll_vertical = keep).call_deferred()


## After a pick the chooser moves on to the next slot, so a bar is prepared by tapping through it.
func _next_slot() -> void:
	_target_slot = (_target_slot + 1) % SLOTS
	_fill_palette()


## The bar as it is now, at the top of the palette: tap a slot to choose it, or drop a dragged item on it.
func _slot_chooser() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	for i in SLOTS:
		var b := Button.new()
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(0, 84)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 14)
		b.add_theme_constant_override("icon_max_width", 38)
		b.expand_icon = true
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.clip_text = true
		var label := "-"
		if _mode == "blocks":
			var id: String = _block_slots[i]
			var d: Dictionary = _block_defs[id]
			b.icon = Config.load_sprite("block_%s.png" % id, true)
			label = str(d.get("short", "")) if str(d.get("short", "")) != "" else str(d.get("material", id)).capitalize()
		else:
			var gi: int = _gun_slots[i]
			var w = _weapons[gi] if gi >= 0 and gi < _weapons.size() else null
			if w != null:
				b.icon = Config.load_sprite(w.sprite)
				label = w.display_name
		b.text = "%d  %s" % [i + 1, label]
		b.set_pressed_no_signal(i == _target_slot)
		b.add_theme_stylebox_override("pressed", _selected_style)
		b.pressed.connect(func(): _target_slot = i; _fill_palette())
		h.add_child(b)
		_tiles.append(b)
	return h


func _fill_blocks() -> void:
	var families := ["wall", "barricade", "gate"]
	var names := {"wall": "Walls: block sight and shots (cheap)", "barricade": "Barricades: see and shoot through",
			"gate": "Gates: you walk through"}
	for fam in families:
		var l := Label.new()
		l.text = names[fam]
		l.add_theme_font_size_override("font_size", 16)
		l.modulate = Color(1, 1, 1, 0.75)
		_palette_list.add_child(l)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_palette_list.add_child(row)
		for id in _block_defs:
			var d: Dictionary = _block_defs[id]
			if d.get("family", "barricade") != fam:
				continue
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(0, 84)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.icon = Config.load_sprite("block_%s.png" % id, true)
			b.add_theme_constant_override("icon_max_width", 40)
			b.expand_icon = true
			b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.text = "%s\n%s" % [(str(d.get("short", "")) if str(d.get("short", "")) != "" else str(d.get("material", id)).capitalize()), _price(d)]
			b.pressed.connect(func(): _assign_block(id))
			_items.append({"btn": b, "kind": "block", "id": id})
			row.add_child(b)


func _assign_block(id: String, advance := true) -> void:
	clear_selection()
	_block_slots[_target_slot] = id
	Session.set_hotbar_blocks(_block_slots)
	_sync()
	_after_assign(advance)


## After a tap the chooser moves on to the next slot; after a drop it stays and the bar just redraws.
func _after_assign(advance: bool) -> void:
	if advance:
		_next_slot()
	else:
		_fill_palette()


func _fill_guns() -> void:
	var g := GridContainer.new()
	g.columns = 5
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	_palette_list.add_child(g)
	for i in _weapons.size():
		var w = _weapons[i]
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 88)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_constant_override("icon_max_width", 46)
		b.expand_icon = true
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if w == null:
			b.text = "empty"
			b.disabled = true
		else:
			b.icon = Config.load_sprite(w.sprite)
			var on := _gun_slots.find(i)
			b.text = w.display_name + ("\nslot %d" % (on + 1) if on >= 0 else "")
			b.pressed.connect(func(): _assign_gun(i))
			_items.append({"btn": b, "kind": "gun", "id": i})
		g.add_child(b)
	if not _night:
		var buy := Button.new()
		buy.text = "Buy another pistol  $%d" % int(Config.progression("buy_pistol_cost", 60))
		buy.custom_minimum_size = Vector2(0, 50)
		buy.focus_mode = Control.FOCUS_NONE
		buy.disabled = not _weapons.has(null) or _money < int(Config.progression("buy_pistol_cost", 60))
		buy.pressed.connect(func(): buy_gun_requested.emit())
		_palette_list.add_child(buy)
		var tip := Label.new()
		tip.text = "Hold a gun on the bar to upgrade it."
		tip.add_theme_font_size_override("font_size", 14)
		tip.modulate = Color(1, 1, 1, 0.6)
		_palette_list.add_child(tip)


## Puts inventory gun `i` into the chosen slot; if it is already on another slot the two swap.
func _assign_gun(i: int, advance := true) -> void:
	var other := _gun_slots.find(i)
	var old: int = _gun_slots[_target_slot]
	if other >= 0 and other != _target_slot:
		_gun_slots[other] = old
	_gun_slots[_target_slot] = i
	_sync()
	weapon_selected.emit(i)
	_after_assign(advance)


# ------------------------------------------------------------ dragging

func _item_at(p: Vector2) -> Variant:
	if not _palette_scroll.get_global_rect().has_point(p):
		return null
	for it in _items:
		var b: Button = it["btn"]
		if is_instance_valid(b) and not b.disabled and b.is_visible_in_tree() and b.get_global_rect().has_point(p):
			return it
	return null


func _tile_at(p: Vector2) -> int:
	for i in _tiles.size():
		if is_instance_valid(_tiles[i]) and _tiles[i].get_global_rect().has_point(p):
			return i
	return -1


func _input(event: InputEvent) -> void:
	if popup_layer == null or not popup_layer.visible:
		return
	if TapScript.pressed(event):
		var it = _item_at(event.position)
		_drag = {} if it == null else {"item": it, "from": event.position, "t": 0.0, "active": false}
	elif TapScript.moved(event) and not _drag.is_empty():
		if _drag["active"]:
			_ghost.position = event.position - _ghost.size * 0.5
			var hover := _tile_at(event.position)
			for i in _tiles.size():
				_tiles[i].modulate = Color(1.3, 1.3, 0.8) if i == hover else Color.WHITE
			get_viewport().set_input_as_handled()
		elif event.position.distance_to(_drag["from"]) > 14.0:
			_drag = {}                                     # it moved before the hold: that is a scroll
	elif TapScript.released(event) and not _drag.is_empty():
		if _drag["active"]:
			var slot := _tile_at(event.position)
			var it: Dictionary = _drag["item"]
			_end_drag()
			var b: Button = it["btn"]
			if is_instance_valid(b):
				b.disabled = true                           # cancels the press so the tap does not also fire
				b.disabled = false
			if slot >= 0:
				_target_slot = slot
				if it["kind"] == "block":
					_assign_block(str(it["id"]), false)
				else:
					_assign_gun(int(it["id"]), false)
			get_viewport().set_input_as_handled()
		else:
			_drag = {}


func _drag_tick(delta: float) -> void:
	if _drag.is_empty() or _drag["active"]:
		return
	_drag["t"] += delta
	if _drag["t"] >= DRAG_HOLD:
		_drag["active"] = true
		TouchScroll.suspended = true
		var it: Dictionary = _drag["item"]
		var b: Button = it["btn"]
		_ghost = TextureRect.new()
		_ghost.texture = b.icon
		_ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_ghost.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_ghost.custom_minimum_size = Vector2(64, 64)
		_ghost.size = Vector2(64, 64)
		_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ghost.modulate = Color(1, 1, 1, 0.85)
		popup_layer.add_child(_ghost)
		_ghost.position = _drag["from"] - _ghost.size * 0.5


func _end_drag() -> void:
	TouchScroll.suspended = false
	if _ghost != null:
		_ghost.queue_free()
		_ghost = null
	for t in _tiles:
		if is_instance_valid(t):
			t.modulate = Color.WHITE
	_drag = {}
