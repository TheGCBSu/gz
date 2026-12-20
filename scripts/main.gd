extends Node2D
const TapScript = preload("res://scripts/tap.gd")
## GZ root. Builds the whole game from code, so the scene file is just this one
## node. Phases: DAY (build), NIGHT (zombies), DEAD (the player fell).
##
## A night ends when the horde is dead. Kills pay, the nightly reward is paid,
## destroyed blocks come back at dawn and the next day starts. If the player
## dies they can retry the night (an ad plugs in there) or start a new run.

const GroundScript = preload("res://scripts/ground.gd")
const WorldScript = preload("res://scripts/world.gd")
const GridScript = preload("res://scripts/grid.gd")
const PlayerScript = preload("res://scripts/player.gd")
const HordeScript = preload("res://scripts/horde.gd")
const WeaponData = preload("res://scripts/weapon_data.gd")
const SessionScript = preload("res://scripts/session.gd")
const TouchControlsScript = preload("res://scripts/touch_controls.gd")
const HotbarScript = preload("res://scripts/hotbar.gd")
const Config = preload("res://scripts/config.gd")
const Session = preload("res://scripts/session.gd")
const Upgrades = preload("res://scripts/upgrades.gd")
const Progression = preload("res://scripts/progression.gd")
const MinimapScript = preload("res://scripts/minimap.gd")
const HudStyle = preload("res://scripts/hud_style.gd")
const HudLayoutScript = preload("res://scripts/hud_layout.gd")
const AdsScript = preload("res://scripts/ads.gd")
const Icons = preload("res://scripts/icons.gd")
const CoreSystemScript = preload("res://scripts/core_system.gd")
const ShopScript = preload("res://scripts/shop_panel.gd")
const DebugOverlayScript = preload("res://scripts/debug_overlay.gd")
const HintsScript = preload("res://scripts/hints.gd")
const AlmanacScript = preload("res://scripts/almanac.gd")
const RunSave = preload("res://scripts/run_save.gd")
const ZombieStatsScript = preload("res://scripts/zombie_stats.gd")
const MoneyPilesScript = preload("res://scripts/money_piles.gd")
const ModToolsScript = preload("res://scripts/mod_tools.gd")
const ModEditorScript = preload("res://scripts/mod_editor.gd")
const FogScript = preload("res://scripts/fog.gd")
const RainScript = preload("res://scripts/rain.gd")
const AudioScript = preload("res://scripts/audio.gd")

enum Phase { DAY, NIGHT, DEAD }

const NO_CELL := Vector2i(1073741823, 1073741823)
const DAY_TINT := Color(1.0, 1.0, 1.0)
const NIGHT_TINT := Color(0.52, 0.56, 0.78)
const BOSS_TINT := Color(0.34, 0.38, 0.56)

var _gun_icon_name := ""
var phase := Phase.DAY
var day_time_left := -1.0       # seconds until night starts by itself; -1 = untimed (day 1, sandbox)
var day := 1
var money := 0
var scrap := 0                  # second material: blocks and upgrades cost money and scrap
var _scrap_rng := RandomNumberGenerator.new()
var _night_min_hp := 1.0        # lowest health share this night (the next night reads it to ease off)
var gun_levels_bought := 0       # gun upgrade levels bought this run: 1/10 of a zombie point each
var zombie_points := 0          # player stat points spent so far; zombies get as many
var selected_block := ""

var grid: GridScript
var player: PlayerScript
var horde: HordeScript
var projectiles: Node2D
var tint: CanvasModulate
var controls: TouchControlsScript
var hotbar: HotbarScript
var world: RefCounted
var day_label: Label
var portrait: TextureRect
var health_bar: ProgressBar
var health_text: Label
var hud: Label
var toast: Label
var phase_button: Button
var reload_button: Button
var medkit_button: Button
var medkits := 0                 # carried (max MEDKIT_MAX)
const MEDKIT_MAX := 3
var death_panel: PanelContainer
var death_dim: ColorRect
var ground: Node2D
var death_label: Label
var core_sys: Node
var hud_layout: Control
var _money_chip: Control
var _scrap_chip: Control
var minimap: Control
var money_label: Label
var scrap_label: Label
var _world_mode := ""         # map mode of this run (saved so a resumed run gets the same map)
var _retried_day := -1       # the night that already used its one ad retry
var retry_button: Button
var retry_hint: Label
var ads: Node              # ads.gd: rewarded video (retry night)
var hardcore := false           # blocks never come back or heal (only the core heals)
var _night_core := {}           # the core as it was when the night began
var core_placed: bool:
	get: return core_sys != null and core_sys.is_placed()
var core_cell: Vector2i:
	get: return core_sys.cell() if core_sys != null else Vector2i.ZERO
var stat_points := 0            # unspent
var stat_levels := {"health": 0, "vision": 0, "trigger": 0, "headshot": 0, "armor": 0}
var sandbox := false            # Mod mode
var shop: ColorRect
var portrait_box: PanelContainer
var points_badge: Label
var pause_button: Button
var pause_dim: ColorRect
var debug_overlay: Node2D
var mod_tools: PanelContainer
var piles: Node2D
var hints: Control
var _hint_t := 1.0
var almanac_view: Control
var mod_editor: ColorRect
var fog: CanvasLayer
var rain: CanvasLayer
var fog_enabled := true         # sandbox can switch the night fog off
var boss_night := false
var audio: Node
var shop_gun := 0               # which gun is open in the Upgrades screen

var _night_snapshot := {}       # the base as it was when the night began
var _night_money := 0
var _night_scrap := 0
var _last_cell := NO_CELL
var _hud_timer := 0.0
var _tint_tween: Tween
var _toast_tween: Tween


func _ready() -> void:
	Input.emulate_touch_from_mouse = not OS.has_feature("mobile")      # desktop: mouse acts as one finger. On a phone it must not (ghost fingers fight the real ones)
	RenderingServer.set_default_clear_color(Color(0.09, 0.11, 0.10))
	sandbox = Session.sandbox
	hardcore = Session.hardcore() and not sandbox
	money = Config.get_int("start_money", 100)
	scrap = Config.get_int("start_scrap", 20)
	_scrap_rng.randomize()
	if sandbox:
		money = 5000
		scrap = 500
		stat_points = 10
	_build_world()
	_build_ui()
	player.body_texture_name = Session.player_sprite()
	_apply_stats()
	if not SessionScript.resume.is_empty() and not sandbox:
		_apply_save(SessionScript.resume)
		SessionScript.resume = {}
	_start_day()


# ---------------------------------------------------------------- auto-save

## The run as it stands, for the dawn auto-save.
func _collect_save() -> Dictionary:
	var ws := []
	for w in player.weapons:
		ws.append(null if w == null else {"id": w.id, "levels": w.levels.duplicate(), "laser": w.laser_level})
	var blocks := []
	var snap: Dictionary = grid.snapshot()
	for c in snap:
		var e: Array = [c.x, c.y, snap[c]]
		if hardcore:
			e.append(grid._hp.get(c, -1.0))
		blocks.append(e)
	var broken := []
	for c in grid._broken:
		broken.append([c.x, c.y])
	var taken := []
	for r in piles._taken:
		taken.append([r.x, r.y])
	var core: Dictionary = core_sys.snapshot()
	return {
		"day": day, "money": money, "scrap": scrap, "medkits": medkits, "hardcore": hardcore,
		"stat_points": stat_points, "stat_levels": stat_levels.duplicate(), "zombie_points": zombie_points,
		"gun_levels_bought": gun_levels_bought, "mode": _world_mode, "seed": world.seed_value,
		"weapons": ws, "current": player.current, "gun_slots": hotbar._gun_slots.duplicate(),
		"blocks": blocks, "broken": broken, "taken": taken,
		"core": {"placed": core.get("placed", false), "x": core.get("cell", Vector2i.ZERO).x if core.get("placed", false) else 0,
			"y": core.get("cell", Vector2i.ZERO).y if core.get("placed", false) else 0, "hp": core.get("hp", 0.0)},
		"player": [player.global_position.x, player.global_position.y],
	}


func _apply_save(d: Dictionary) -> void:
	day = int(d.get("day", 1))
	money = int(d.get("money", 0))
	scrap = int(d.get("scrap", 0))
	medkits = clampi(int(d.get("medkits", 0)), 0, MEDKIT_MAX)
	_refresh_medkit_button()
	hardcore = bool(d.get("hardcore", false))
	stat_points = int(d.get("stat_points", 0))
	for k in d.get("stat_levels", {}):
		if stat_levels.has(k):
			stat_levels[k] = int(d["stat_levels"][k])
	zombie_points = int(d.get("zombie_points", 0))
	gun_levels_bought = int(d.get("gun_levels_bought", 0))
	_apply_stats()
	var list: Array = []
	for e in d.get("weapons", []):
		if e == null or not Config.data("weapons.json").has(str(e.get("id", ""))):
			list.append(null)
			continue
		var w := Config.make_weapon(str(e["id"]))
		for k in e.get("levels", {}):
			w.levels[k] = int(e["levels"][k])
		Upgrades.apply(w)
		w.laser_level = clampi(int(e.get("laser", w.laser_level)), 1, w.laser_max_level)
		list.append(w)
	if list.is_empty() or list.all(func(x): return x == null):
		list = _starting_weapons()
	player.set_weapons(list)
	player.switch_weapon(clampi(int(d.get("current", 0)), 0, list.size() - 1))
	hotbar.reset_guns()
	for i in mini(4, d.get("gun_slots", []).size()):
		hotbar._gun_slots[i] = int(d["gun_slots"][i])
	hotbar.set_weapons(player.weapons, player.current)
	for e in d.get("blocks", []):
		var c := Vector2i(int(e[0]), int(e[1]))
		if grid.place_block(c, str(e[2])) and e.size() > 3 and float(e[3]) > 0.0:
			grid._hp[c] = float(e[3])
	for e in d.get("broken", []):
		var c := Vector2i(int(e[0]), int(e[1]))
		grid._broken[c] = true
		if grid.is_natural(c):
			grid.remove_natural(c)
	grid.update_chunks(Vector2.ZERO, true)
	for e in d.get("taken", []):
		piles._taken[Vector2i(int(e[0]), int(e[1]))] = true
	var cs: Dictionary = d.get("core", {})
	if cs.get("placed", false):
		core_sys.restore({"placed": true, "cell": Vector2i(int(cs["x"]), int(cs["y"])), "hp": float(cs.get("hp", 600.0))})
	var p: Array = d.get("player", [0.0, 0.0])
	player.global_position = Vector2(float(p[0]), float(p[1]))
	_unstick_player()
	_show_toast("Run resumed: day %d" % day)


## Written at every dawn (and at the start of a run). Sandbox is never saved.
func _autosave() -> void:
	if sandbox or phase == Phase.DEAD:
		return
	RunSave.write(_collect_save())


# ---------------------------------------------------------------- world

func _build_world() -> void:
	ground = GroundScript.new()
	add_child(ground)

	grid = GridScript.new()
	add_child(grid)
	piles = MoneyPilesScript.new()
	piles.main = self
	add_child(piles)
	_make_world()

	horde = HordeScript.new()
	add_child(horde)

	projectiles = Node2D.new()
	add_child(projectiles)

	player = PlayerScript.new()
	player.position = grid.cell_center(Vector2i.ZERO)
	player.bullet_parent = projectiles
	add_child(player)
	player.set_weapons(_starting_weapons())

	horde.grid = grid
	horde.player = player

	audio = AudioScript.new()
	audio.player = player
	audio.horde = horde
	add_child(audio)
	audio.set_map(world.kind)

	ground.follow = player
	ground.load_all_now()

	var cam := Camera2D.new()
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 8.0
	var zoom := Config.get_float("camera_zoom", 1.5)
	cam.zoom = Vector2(zoom, zoom)       # closer in, so the marine reads as a person, not an RTS unit
	player.add_child(cam)

	tint = CanvasModulate.new()
	add_child(tint)

	debug_overlay = DebugOverlayScript.new()
	debug_overlay.game = self
	add_child(debug_overlay)


func _starting_weapons() -> Array:
	var list: Array = [Config.make_weapon("pistol")]
	if sandbox or Config.get_bool("test_give_all_guns", false):
		for id in ["rapid", "scatter", "sniper"]:
			list.append(Config.make_weapon(id))
	return list


# ------------------------------------------------------------------- ui

func _build_ui() -> void:
	fog = FogScript.new()
	fog.player = player
	fog.grid = grid
	grid.blocks_changed.connect(fog.mark_dirty)
	horde.fog = fog
	add_child(fog)
	rain = RainScript.new()
	add_child(rain)
	var layer := CanvasLayer.new()
	layer.layer = 2
	layer.process_mode = Node.PROCESS_MODE_ALWAYS     # the pause menu must keep working while the game is paused
	add_child(layer)

	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ui_theme := Theme.new()
	ui_theme.default_font_size = 20
	root.theme = ui_theme
	layer.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	controls = TouchControlsScript.new()
	root.add_child(controls)

	minimap = MinimapScript.new()
	minimap.main = self
	minimap.position = Vector2(14, 12)
	root.add_child(minimap)

	var mchip: Array = HudStyle.chip(Icons.coin(), Color(1.0, 0.92, 0.55))
	mchip[0].position = Vector2(14, 168)
	_money_chip = mchip[0]
	root.add_child(mchip[0])
	money_label = mchip[1]
	var schip: Array = HudStyle.chip(Icons.scrap(), Color(0.85, 0.9, 1.0))
	schip[0].position = Vector2(14, 212)
	_scrap_chip = schip[0]
	root.add_child(schip[0])
	scrap_label = schip[1]

	hud = Label.new()
	hud.position = Vector2(14, 258)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_theme_font_size_override("font_size", 20)
	HudStyle.style_label(hud)
	root.add_child(hud)

	toast = Label.new()
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.modulate.a = 0.0
	toast.add_theme_font_size_override("font_size", 30)
	toast.add_theme_color_override("font_outline_color", Color.BLACK)
	toast.add_theme_constant_override("outline_size", 8)
	root.add_child(toast)
	hints = HintsScript.new()
	root.add_child(hints)
	_place(toast, 0.5, 0.0, 0.5, 0.0, -300, 130, 300, 174)

	day_label = Label.new()
	day_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	day_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	day_label.add_theme_font_size_override("font_size", 30)
	day_label.add_theme_color_override("font_outline_color", Color.BLACK)
	day_label.add_theme_constant_override("outline_size", 8)
	root.add_child(day_label)
	_place(day_label, 0.5, 0.0, 0.5, 0.0, -200, 8, 200, 52)

	_build_portrait(root)

	phase_button = Button.new()
	phase_button.focus_mode = Control.FOCUS_NONE
	phase_button.pressed.connect(_on_phase_button)
	root.add_child(phase_button)
	phase_button.icon = Icons.moon()
	phase_button.expand_icon = true
	phase_button.add_theme_constant_override("icon_max_width", 30)
	phase_button.add_theme_constant_override("h_separation", 4)
	phase_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	phase_button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_place(phase_button, 0.5, 0.0, 0.5, 0.0, -110, 58, 110, 114)       # centred under the day counter
	HudStyle.round_button(phase_button, 28, 44)      # extra room left of the moon, which sits close to the text

	reload_button = Button.new()
	reload_button.focus_mode = Control.FOCUS_NONE
	reload_button.icon = Icons.bullet()
	reload_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reload_button.expand_icon = true
	reload_button.add_theme_constant_override("icon_max_width", 46)
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(60)
		sb.bg_color = Color(1, 1, 1, 0.28 if st == "pressed" else 0.08)
		sb.border_color = Color(1, 1, 1, 0.35)
		sb.set_border_width_all(3)
		reload_button.add_theme_stylebox_override(st, sb)
	reload_button.pressed.connect(player.start_reload)
	root.add_child(reload_button)
	_place(reload_button, 1.0, 1.0, 1.0, 1.0, -222, -420, -122, -320)     # a 100 px circle above the aim wheel, outside its touch zone

	medkit_button = Button.new()
	medkit_button.focus_mode = Control.FOCUS_NONE
	medkit_button.add_theme_font_size_override("font_size", 26)
	medkit_button.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45))
	medkit_button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.3))
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		var msb := StyleBoxFlat.new()
		msb.set_corner_radius_all(60)
		msb.bg_color = Color(0.7, 0.1, 0.1, 0.35 if st == "pressed" else 0.14)
		msb.border_color = Color(1, 0.5, 0.5, 0.45)
		msb.set_border_width_all(3)
		medkit_button.add_theme_stylebox_override(st, msb)
	medkit_button.pressed.connect(use_medkit)
	root.add_child(medkit_button)
	_place(medkit_button, 1.0, 1.0, 1.0, 1.0, -222, -540, -122, -440)      # above the reload button
	_refresh_medkit_button()

	pause_button = Button.new()
	pause_button.text = "II"
	pause_button.focus_mode = Control.FOCUS_NONE
	pause_button.pressed.connect(_open_pause)
	root.add_child(pause_button)
	_place(pause_button, 1.0, 0.0, 1.0, 0.0, -76, 12, -12, 68)
	HudStyle.round_button(pause_button, 28)

	ads = AdsScript.new()
	add_child(ads)
	ads.note.connect(func(t): _show_toast(t))
	core_sys = CoreSystemScript.new()
	core_sys.main = self
	add_child(core_sys)
	core_sys.run_over.connect(_end_run)
	core_sys.build_ui(root)

	hotbar = HotbarScript.new()
	root.add_child(hotbar)
	_place(hotbar, 0.5, 1.0, 0.5, 1.0, 0, -12, 0, -12)
	hotbar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hotbar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hotbar.setup(grid.defs, player.weapons)
	hotbar.set_current_weapon(player.current)

	_build_death_panel(root)

	shop = ShopScript.new()
	root.add_child(shop)
	shop.build(self)
	_build_pause_panel(root)
	mod_editor = ModEditorScript.new()
	root.add_child(mod_editor)
	mod_editor.build(self)
	controls.blockers = [hotbar, hotbar.popup_layer, portrait_box, phase_button, reload_button, medkit_button, pause_button,
			death_dim, shop, pause_dim, mod_editor, core_sys.tile, core_sys.place_button]
	if sandbox:
		mod_tools = ModToolsScript.new()
		root.add_child(mod_tools)
		mod_tools.build(self)
		mod_tools.position = Vector2(12, 190)
		root.move_child(mod_tools, hotbar.get_index() + 1)     # behind the overlays
		controls.blockers.append(mod_tools)

	hotbar.weapon_selected.connect(player.switch_weapon)
	hotbar.block_selected.connect(_on_block_selected)
	hotbar.weapon_hold.connect(func(i: int):
		shop_gun = i
		shop.open("guns"))
	hotbar.buy_gun_requested.connect(buy_base_gun)
	player.weapon_changed.connect(hotbar.set_current_weapon)
	player.ammo_changed.connect(_refresh_hud)
	player.health_changed.connect(_refresh_hud)
	player.died.connect(_on_player_died)
	horde.zombie_sighted.connect(func(kind: String):
		var info: Dictionary = Config.data("almanac.json").get("kinds", {}).get(kind, {})
		_show_toast("New in the almanac: %s" % str(info.get("name", kind))))
	horde.zombie_killed.connect(_on_zombie_killed)
	horde.cleared.connect(_on_horde_cleared)
	controls.world_pressed.connect(_on_world_pressed)
	controls.world_dragged.connect(_on_world_dragged)
	controls.world_released.connect(_on_world_released)

	hud_layout = HudLayoutScript.new()
	root.add_child(hud_layout)
	hud_layout.controls = controls
	hud_layout.register("reload", reload_button)
	hud_layout.register("medkit", medkit_button)
	hud_layout.register("phase", phase_button)
	hud_layout.register("pause", pause_button)
	hud_layout.register("hotbar", hotbar)
	hud_layout.register("portrait", portrait_box)
	hud_layout.register("core", core_sys.tile)
	hud_layout.register("place_core", core_sys.place_button)
	hud_layout.register("minimap", minimap, "pos")
	hud_layout.register("money", _money_chip, "pos")
	hud_layout.register("scrap", _scrap_chip, "pos")
	hud_layout.register("info", hud, "pos")
	hud_layout.apply_saved()
	hud_layout.closed.connect(_on_layout_closed)


## A small cartridge picture for the reload button, drawn in white like the wheels.
## The player's face with the health bar under it, mid right: the player's identity.
func _build_portrait(root: Control) -> void:
	var box := PanelContainer.new()
	portrait_box = box
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.tooltip_text = "Tap: your stats"
	box.gui_input.connect(func(e: InputEvent):
		if TapScript.pressed(e) and phase == Phase.DAY:
			shop.open("stats"))
	root.add_child(box)
	_place(box, 1.0, 0.5, 1.0, 0.5, -132, -190, -16, -52)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 4)
	box.add_child(col)
	portrait = TextureRect.new()
	portrait.custom_minimum_size = Vector2(96, 96)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.texture = SessionScript.face_texture()
	col.add_child(portrait)
	health_bar = ProgressBar.new()
	health_bar.custom_minimum_size = Vector2(0, 18)
	health_bar.show_percentage = false
	health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.8, 0.2, 0.2)
	health_bar.add_theme_stylebox_override("fill", fill)
	col.add_child(health_bar)
	health_text = Label.new()
	health_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	health_text.add_theme_font_size_override("font_size", 16)
	health_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(health_text)
	points_badge = Label.new()
	points_badge.add_theme_font_size_override("font_size", 22)
	points_badge.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25))
	points_badge.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	points_badge.add_theme_constant_override("outline_size", 6)
	points_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	points_badge.visible = false
	root.add_child(points_badge)
	_place(points_badge, 1.0, 0.5, 1.0, 0.5, -82, -214, -20, -186)


func _build_death_panel(root: Control) -> void:
	# A full-screen dimmer holds a centred card, so the card is always on screen
	# whatever the window shape, and no tap can leak through to the game behind it.
	death_dim = ColorRect.new()
	death_dim.color = Color(0, 0, 0, 0.55)
	death_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(death_dim)
	death_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var centre := CenterContainer.new()
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	death_dim.add_child(centre)
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	death_panel = PanelContainer.new()
	centre.add_child(death_panel)

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	death_panel.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)

	death_label = Label.new()
	death_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	death_label.add_theme_font_size_override("font_size", 30)
	box.add_child(death_label)

	var hint := Label.new()
	hint.text = "Watch an ad to retry this night, or start a new run."
	retry_hint = hint
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	hint.custom_minimum_size = Vector2(400, 0)
	box.add_child(hint)

	var retry := Button.new()
	retry.text = "Retry night (watch ad)"
	retry.custom_minimum_size = Vector2(0, 64)
	retry.focus_mode = Control.FOCUS_NONE
	retry.pressed.connect(_on_retry_pressed)
	retry_button = retry
	box.add_child(retry)

	var fresh := Button.new()
	fresh.text = "New run"
	fresh.custom_minimum_size = Vector2(0, 64)
	fresh.focus_mode = Control.FOCUS_NONE
	fresh.pressed.connect(_on_new_run_pressed)
	box.add_child(fresh)

	death_dim.hide()


func _build_pause_panel(root: Control) -> void:
	pause_dim = ColorRect.new()
	pause_dim.color = Color(0, 0, 0, 0.6)
	pause_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(pause_dim)
	pause_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var centre := CenterContainer.new()
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_dim.add_child(centre)
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := PanelContainer.new()
	centre.add_child(card)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	card.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.custom_minimum_size = Vector2(320, 0)
	margin.add_child(box)
	var t := Label.new()
	t.text = "Paused"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 30)
	box.add_child(t)
	var resume := Button.new()
	resume.text = "Resume"
	resume.custom_minimum_size = Vector2(0, 60)
	resume.focus_mode = Control.FOCUS_NONE
	resume.pressed.connect(_close_pause)
	box.add_child(resume)
	var snd := Button.new()
	snd.custom_minimum_size = Vector2(0, 60)
	snd.focus_mode = Control.FOCUS_NONE
	snd.text = "Sound: on" if SessionScript.sound_on() else "Sound: off"
	snd.pressed.connect(func():
		audio.set_enabled(not audio.enabled)
		snd.text = "Sound: on" if audio.enabled else "Sound: off")
	box.add_child(snd)
	var alm := Button.new()
	alm.text = "Zombie almanac"
	alm.custom_minimum_size = Vector2(0, 60)
	alm.focus_mode = Control.FOCUS_NONE
	alm.pressed.connect(_open_almanac)
	box.add_child(alm)
	var lay := Button.new()
	lay.text = "Customize layout"
	lay.custom_minimum_size = Vector2(0, 60)
	lay.focus_mode = Control.FOCUS_NONE
	lay.pressed.connect(_open_layout_editor)
	box.add_child(lay)
	var quit := Button.new()
	quit.text = "Quit to menu"
	quit.custom_minimum_size = Vector2(0, 60)
	quit.focus_mode = Control.FOCUS_NONE
	quit.pressed.connect(go_to_menu)
	box.add_child(quit)
	pause_dim.hide()


## Medkits: found in crates, carried up to MEDKIT_MAX, used with the button (0.4 s cast, heals 25%).
func add_medkit() -> bool:
	if medkits >= MEDKIT_MAX:
		return false
	medkits += 1
	_refresh_medkit_button()
	return true


func use_medkit() -> void:
	if medkits <= 0 or player == null:
		return
	if player.use_medkit(float(Config.scaling("medkit.heal_share", 0.25)), float(Config.scaling("medkit.cast_seconds", 0.4))):
		medkits -= 1
		_refresh_medkit_button()
		_float_text(player.global_position + Vector2(0, -26), "+25%", Color(0.5, 1.0, 0.5))


func _refresh_medkit_button() -> void:
	if medkit_button == null:
		return
	medkit_button.text = "+%d" % medkits
	medkit_button.disabled = medkits <= 0


func _open_layout_editor() -> void:
	pause_dim.hide()
	reload_button.show()                      # parts that only exist at night are shown while editing
	hud.text = "Zombies left: 5\nPistol  12 / 12"
	hud.show()
	hud_layout.open()


func _on_layout_closed() -> void:
	reload_button.visible = phase == Phase.NIGHT
	_refresh_hud()
	pause_dim.show()


func _open_almanac() -> void:
	SessionScript.almanac_flush()
	almanac_view = AlmanacScript.new()
	almanac_view.closed.connect(func():
		almanac_view.queue_free()
		almanac_view = null)
	hud.get_parent().add_child(almanac_view)


func _open_pause() -> void:
	pause_dim.show()
	get_tree().paused = true


func _close_pause() -> void:
	pause_dim.hide()
	get_tree().paused = false


func go_to_menu() -> void:
	SessionScript.almanac_flush()
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


func restart_sandbox() -> void:
	Config.reload()
	get_tree().paused = false
	get_tree().reload_current_scene()


## Anchors first, offsets second, so the final rectangle is exactly what we ask for.
func _place(c: Control, al: float, at: float, ar: float, ab: float,
		ol: float, ot: float, orr: float, ob: float) -> void:
	c.anchor_left = al
	c.anchor_top = at
	c.anchor_right = ar
	c.anchor_bottom = ab
	c.offset_left = ol
	c.offset_top = ot
	c.offset_right = orr
	c.offset_bottom = ob


func _refresh_hud() -> void:
	var lines := PackedStringArray()
	if money_label != null:
		money_label.text = str(money)
		scrap_label.text = str(scrap)
	if day_label != null:
		day_label.text = ("Night %d" if phase == Phase.NIGHT else "Day %d") % day
		_refresh_day_label()
	if health_bar != null:
		health_bar.max_value = player.max_health
		health_bar.value = player.health
		health_text.text = "%d / %d" % [roundi(player.health), roundi(player.max_health)]
	if phase == Phase.NIGHT:
		lines.append("Zombies left: %d" % horde.remaining())
		var w: WeaponData = player.current_weapon()
		if w != null:
			if player.is_reloading():
				lines.append("%s  (reloading)" % w.display_name)
			else:
				lines.append("%s  %d / %d" % [w.display_name, player.ammo[player.current], w.magazine_size])
	if hardcore:
		lines.append("HARDCORE")
	if total_zombie_points() > 0:
		lines.append("Zombie points: %d" % total_zombie_points())
	hud.text = "\n".join(lines)
	hud.visible = not lines.is_empty()
	hotbar.hardcore = hardcore
	hotbar.set_money(money, scrap)
	points_badge.text = "+%d" % stat_points
	points_badge.visible = stat_points > 0 and phase == Phase.DAY
	if shop != null and shop.visible:
		shop.refresh()


## Seconds of daylight for this day, or -1 for an untimed one (sandbox and the first days).
func _day_length() -> float:
	if sandbox or day <= int(Config.scaling("day.untimed_days", 0)):
		return -1.0
	if day == 1:
		return float(Config.scaling("day.first_day_seconds", 120))      # timed too, or the first day could be used to max everything
	return float(Config.scaling("day.seconds", 60))


## The clock stops while any menu is open, so upgrading never costs building time.
func _day_clock_running() -> bool:
	if phase != Phase.DAY or day_time_left < 0.0:
		return false
	if shop != null and shop.visible:
		return false
	if hotbar.popup_layer != null and hotbar.popup_layer.visible:
		return false
	if hud_layout != null and hud_layout.active:
		return false
	if pause_dim.visible or death_dim.visible:
		return false
	return true


func _tick_day(delta: float) -> void:
	if not _day_clock_running():
		return
	day_time_left -= delta
	if day_time_left <= 0.0:
		day_time_left = -1.0
		_show_toast("Night falls")           # no core placed yet is the player's choice: zombies go for the player instead
		_start_night()
		return
	_refresh_day_label()


func _refresh_day_label() -> void:
	if day_label == null:
		return
	if phase == Phase.DAY and day_time_left >= 0.0:
		var secs := ceili(day_time_left)
		day_label.text = "Day %d   %d:%02d" % [day, secs / 60, secs % 60]
		var late := day_time_left <= 10.0
		day_label.modulate = Color(1.0, 0.45, 0.4) if late else Color.WHITE
		day_label.scale = Vector2.ONE * (1.0 + (0.12 * (1.0 - fposmod(day_time_left, 1.0)) if late else 0.0))
		day_label.pivot_offset = day_label.size * 0.5
	else:
		day_label.modulate = Color.WHITE
		day_label.scale = Vector2.ONE


## Picks the tip that fits what the player is doing right now (see hints.gd).
func _hint_tick() -> void:
	if hints == null or phase == Phase.DEAD:
		return
	if phase == Phase.DAY:
		if not core_sys.is_placed():
			hints.show_hint("place_core", "Place your core with the button below. It is your base: if it falls, the run is over.")
		else:
			hints.done("place_core")
			hints.show_hint("build", "Pick a block on the bar, then tap the ground to build. Drag to build a line.")
		if stat_points > 0:
			hints.show_hint("points", "You have upgrade points. Tap your portrait to spend them.")
		if shop != null and shop.visible:
			hints.done("points")
		if day_time_left >= 0.0 and day >= 2:
			hints.show_hint("clock", "Night starts when the clock runs out. Menus pause it.")
		if piles != null and piles.pile_in_view():
			hints.show_hint("piles", "Gold piles are hidden around the map. Explore to find money.")
	elif phase == Phase.NIGHT:
		hints.show_hint("sticks", "Left stick moves. Right stick aims and fires. Tap the bullet to reload.")


func _show_toast(text: String) -> void:
	if _toast_tween:
		_toast_tween.kill()
	toast.text = text
	toast.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.4)
	_toast_tween.tween_property(toast, "modulate:a", 0.0, 0.6)


# --------------------------------------------------------------- phases

func _start_day() -> void:
	SessionScript.almanac_flush()
	var from_night := phase == Phase.NIGHT
	phase = Phase.DAY
	core_sys.on_day_start()
	if not hardcore:
		grid.reset_hp()                    # hardcore: damaged blocks stay damaged
	player.reset_for_day()
	day_time_left = _day_length()
	controls.aim_enabled = false
	player.show_aim = false
	reload_button.hide()
	hotbar.set_day_mode(true)
	grid.set_lines_visible(true)
	phase_button.show()
	phase_button.icon = Icons.moon()
	phase_button.text = "Night (sandbox)" if sandbox else "Skip to Night"
	boss_night = false
	rain.set_raining(false)
	if world.kind == "caves" and fog_enabled:
		# no sun underground: the flashlight stays on in the day too
		fog.target_radius = player.vision_tiles * GridScript.TILE * world.vision_mult
		fog.zombie_source = null
		fog.set_enabled(true, from_night)
	elif from_night:
		fog.dawn()                                  # eases open instead of snapping off
		var au := get_tree().get_first_node_in_group("audio")
		if au != null:
			au.dawn()
	else:
		fog.set_enabled(false)
	horde.fog_radius = INF
	horde.clear()                          # nothing hostile survives the dawn
	get_tree().call_group("hazard", "queue_free")     # slime pools, explosions
	if sandbox:
		horde.endless = true
	_fade_tint(NIGHT_TINT if world.kind == "caves" else DAY_TINT, 9.0 if from_night else 1.0, from_night)   # sunrise is slow and eased
	_refresh_hud()
	_autosave()


func _start_night() -> void:
	if phase != Phase.DAY:
		return
	phase = Phase.NIGHT
	core_sys.refresh_ui()
	_night_core = core_sys.snapshot()
	selected_block = ""
	_night_snapshot = grid.snapshot()
	_night_money = money
	_night_scrap = scrap
	hotbar.set_day_mode(false)
	controls.aim_enabled = true
	player.show_aim = true
	reload_button.show()
	grid.set_lines_visible(false)
	shop.hide()
	boss_night = not sandbox and HordeScript.is_boss_night(day)
	_fade_tint(BOSS_TINT if boss_night else NIGHT_TINT)
	rain.set_raining(boss_night and world.kind != "caves")
	var vision_mult: float = (float(Config.scaling("boss.vision_multiplier", 0.5)) if boss_night and world.kind != "caves" else 1.0) * world.vision_mult
	fog.target_radius = player.vision_tiles * GridScript.TILE * vision_mult
	fog.zombie_source = horde if hardcore else null     # hardcore: zombies block sight
	fog.set_enabled(fog_enabled)
	if sandbox:
		phase_button.text = "Back to day"
		phase_button.icon = Icons.sun()
		phase_button.show()
		horde.clear()
		horde.endless = true
		ZombieStatsScript.bias = {}
		horde.start_empty(total_zombie_points())
	else:
		phase_button.hide()
		ZombieStatsScript.bias = _spawn_bias()
		horde.start(day, total_zombie_points())
		_night_min_hp = 1.0
	_show_toast("HORDE NIGHT %d" % day if boss_night else "Night %d" % day)
	_refresh_hud()


## The horde is dead: pay the reward, bring the walls back, start the next day.
func _on_horde_cleared() -> void:
	if phase != Phase.NIGHT or sandbox:
		return
	var reward := Progression.night_reward(day, boss_night)
	money += reward
	var pts := Progression.night_stat_points(boss_night)
	stat_points += pts
	_show_toast("Night %d survived!  +$%d  +%d stat points" % [day, reward, pts])
	day += 1
	if not hardcore:                              # hardcore: what fell stays fallen
		grid.restore(_night_snapshot)
	_unstick_player()
	_start_day()


func _on_zombie_killed(reward: int) -> void:
	money += reward
	scrap += Progression.zombie_scrap(_scrap_rng, boss_night)
	_refresh_hud()


## Blocks come back at dawn. If one came back on top of the player, move the
## player to the nearest cell that is empty or passable.
func _unstick_player() -> void:
	if grid.circle_overlaps_solid(player.global_position, PlayerScript.RADIUS):
		var free := grid.nearest_free_cell(grid.world_to_cell(player.global_position))
		player.global_position = grid.cell_center(free)


func _fade_tint(target: Color, seconds := 1.0, eased := false) -> void:
	if _tint_tween:
		_tint_tween.kill()
	_tint_tween = create_tween()
	var tw := _tint_tween.tween_property(tint, "color", target, seconds)
	if eased:
		tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


# ---------------------------------------------------------- death / retry

func _on_player_died() -> void:
	if phase != Phase.NIGHT:
		return
	if core_sys.on_player_died():           # the core catches you: back on your feet in a few seconds
		return
	_end_run("You fell on night %d" % day)


func _end_run(text: String) -> void:
	phase = Phase.DEAD
	RunSave.clear()                        # the run is over (a retry will save again at its dawn)
	core_sys.respawn_t = 0.0
	core_sys.refresh_ui()
	horde.process_mode = Node.PROCESS_MODE_DISABLED   # zombies freeze
	controls.aim_enabled = false
	player.show_aim = false
	death_label.text = text
	var can_retry := _retried_day != day
	retry_button.visible = can_retry
	retry_hint.text = "Watch an ad to retry this night, or start a new run." if can_retry else "You already used this night's retry. Start a new run."
	death_dim.show()
	_refresh_hud()


func _on_phase_button() -> void:
	if sandbox and phase == Phase.NIGHT:
		_start_day()
	else:
		_start_night()


func _on_retry_pressed() -> void:
	# Rewarded video first (see scripts/ads.gd and data/ads.json), then the retry.
	ads.show_rewarded(_retry_night)


## Back to the day before this night, with the base and money as they were
## when the night began.
func _retry_night() -> void:
	_reset_battlefield()
	grid.restore(_night_snapshot)
	core_sys.restore(_night_core)
	money = _night_money
	scrap = _night_scrap
	_unstick_player()
	_start_day()
	_retried_day = day
	_show_toast("Day %d again" % day)


## Builds the map from the chosen mode and seed (seed 0 = a fresh random one each run).
func _make_world() -> void:
	if minimap != null:
		minimap.reset()
	var mode: String = SessionScript.force_map if SessionScript.force_map != "" else SessionScript.map_mode()
	var sd := SessionScript.map_seed()
	if sd == 0:
		sd = randi_range(1, 2000000000)
	if not SessionScript.resume.is_empty():
		mode = str(SessionScript.resume.get("mode", mode))        # a resumed run keeps its own map
		sd = int(SessionScript.resume.get("seed", sd))
	_world_mode = mode
	world = WorldScript.new(mode, sd)
	grid.world = world
	ground.world = world
	ground.reset()
	if ground.follow != null:
		ground.load_all_now()
	grid.clear_natural()
	if piles != null:
		piles.new_map()
	grid.update_chunks(Vector2.ZERO, true)
	if audio != null:
		audio.set_map(world.kind)


func _on_new_run_pressed() -> void:
	_retried_day = -1
	medkits = 0
	_refresh_medkit_button()
	_reset_battlefield()
	core_sys.restore({"placed": false})
	grid.clear()
	_make_world()
	day = 1
	money = Config.get_int("start_money", 100)
	scrap = Config.get_int("start_scrap", 20)
	zombie_points = 0
	gun_levels_bought = 0
	stat_points = 10 if sandbox else 0
	stat_levels = {"health": 0, "vision": 0, "trigger": 0, "headshot": 0, "armor": 0}
	_apply_stats()
	player.set_weapons(_starting_weapons())
	hotbar.reset_guns()
	hotbar.set_weapons(player.weapons, player.current)
	player.global_position = grid.cell_center(Vector2i.ZERO)
	_start_day()
	_show_toast("New run")


func _reset_battlefield() -> void:
	death_dim.hide()
	horde.clear()
	horde.process_mode = Node.PROCESS_MODE_INHERIT
	for b in projectiles.get_children():
		b.queue_free()


# ----------------------------------------------------- upgrades and shop

## Stat points you spent, plus a tenth of a point for every gun upgrade level you bought.
func total_zombie_points() -> int:
	return Progression.zombie_points(zombie_points, gun_levels_bought)


func _apply_stats() -> void:
	player.apply_stat_points(stat_levels["health"], stat_levels["vision"], stat_levels["trigger"], stat_levels["headshot"], stat_levels["armor"])


## Points the next level of a stat costs: from the stat's cost table when it has one
## (vision gets dearer as it grows), 5 per headshot level, otherwise 1.
func stat_cost(id: String) -> int:
	return Progression.stat_cost(id, stat_levels.get(id, 0))


func stat_max(id: String) -> int:
	return Progression.stat_max(id)


func stat_maxed(id: String) -> bool:
	return stat_levels.get(id, 0) >= stat_max(id)


func buy_stat(id: String) -> void:
	if not stat_levels.has(id) or stat_maxed(id) or stat_points < stat_cost(id):
		return
	stat_levels[id] += 1
	stat_points -= stat_cost(id)
	if id != "headshot":
		zombie_points += 1      # every normal point you take gives the zombies one too
	_apply_stats()
	_refresh_hud()


func buy_upgrade(slot: int, id: String) -> void:
	var w = player.weapons[slot]
	if w == null or not Upgrades.can_buy(w, id):
		return
	var c := Upgrades.cost(w, id)
	var sc := Progression.upgrade_scrap(c)
	if money < c or scrap < sc:
		return
	money -= c
	scrap -= sc
	Upgrades.buy(w, id)
	gun_levels_bought += 1
	player.ammo[slot] = w.magazine_size
	player.ammo_changed.emit()
	_refresh_hud()


func buy_base_gun() -> void:
	var c := int(Config.progression("buy_pistol_cost", 60))
	if money < c or not player.weapons.has(null):
		return
	money -= c
	player.give_weapon(Config.make_weapon(str(Config.progression("base_gun", "pistol"))))
	hotbar.set_weapons(player.weapons, player.current)
	_refresh_hud()


## A base pistol turns into another type. It keeps the upgrades already bought.
func evolve_gun(slot: int, to: String) -> void:
	var c := int(Config.progression("evolutions", {}).get(to, 0))
	var old = player.weapons[slot]
	if old == null or money < c:
		return
	money -= c
	var w := Config.make_weapon(to)
	w.levels = old.levels.duplicate()
	Upgrades.apply(w)
	player.replace_weapon(slot, w)
	hotbar.set_weapons(player.weapons, player.current)
	_refresh_hud()


# ---------------------------------------------------------- sandbox helpers

func sandbox_set_fog(on: bool) -> void:
	fog_enabled = on
	if phase == Phase.NIGHT or world.kind == "caves":
		fog.set_enabled(on, true)
		if not on:
			horde.fog_radius = INF


func sandbox_set_boss(on: bool) -> void:
	boss_night = on
	rain.set_raining(on and phase == Phase.NIGHT and world.kind != "caves")


func sandbox_spawn(n: int, variant := "") -> void:
	if phase != Phase.NIGHT:
		return            # no zombies by day: you could die with no way to fight
	for i in n:
		var pos := player.global_position
		for attempt in 20:             # an open spot (not inside rock) that a zombie can walk from
			pos = player.global_position + Vector2.from_angle(randf() * TAU) * randf_range(260.0, 420.0)
			var c: Vector2i = grid.world_to_cell(pos)
			if not grid.has_block(c) and horde.field != null and horde.field.cost_at(c) != INF:
				break
		horde.spawn_at(pos, total_zombie_points(), variant)


func sandbox_give_all_guns() -> void:
	var have := {}
	for w in player.weapons:
		if w != null:
			have[w.id] = true
	for id in Config.weapon_ids():
		if not str(id).begins_with("_") and not have.has(id):
			player.give_weapon(Config.make_weapon(id))
	hotbar.set_weapons(player.weapons, player.current)


# ------------------------------------------------------------- building

func _on_block_selected(id: String) -> void:
	selected_block = id
	_last_cell = NO_CELL


func _screen_to_world(p: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * p


func _on_world_pressed(p: Vector2) -> void:
	get_viewport().gui_release_focus()     # closes the search keyboard
	_last_cell = NO_CELL
	_use_tool_at(p, false)


func _on_world_dragged(p: Vector2) -> void:
	_use_tool_at(p, true)                  # dragging paints along the path


func _on_world_released(_p: Vector2) -> void:
	_last_cell = NO_CELL


func _use_tool_at(screen_pos: Vector2, dragging := false) -> void:
	if phase != Phase.DAY or selected_block == "":
		return
	var cell := grid.world_to_cell(_screen_to_world(screen_pos))
	if cell == _last_cell:
		return
	_last_cell = cell

	if selected_block == HotbarScript.REPAIR_ID:
		var rc := grid.repair_cost(cell)
		if rc > 0:
			if money < rc:
				if not dragging:
					_show_toast("Repair costs $%d" % rc)
				return
			money -= rc
			grid.repair(cell)
			_float_text(grid.cell_center(cell), "-$%d" % rc, Color(0.55, 0.85, 1.0))
			_refresh_hud()
		return

	if selected_block == HotbarScript.DEMOLISH_ID:
		if grid.is_permanent(cell):
			if not dragging:
				_show_toast("Holes cannot be cleared")
			return
		if grid.is_natural(cell):
			if not dragging:                      # a drag never spends money on rocks by accident
				_demolish(cell)
			return
		if core_sys.occupies(cell):
			core_sys.pickup()
			return
		var removed: String = grid.remove_block(cell)
		if removed != "":
			var back: int = Progression.block_refund(grid.defs[removed]["cost"])
			var back_scrap: int = Progression.scrap_refund(int(grid.defs[removed].get("scrap", 0)))
			money += back
			scrap += back_scrap
			_float_text(grid.cell_center(cell), "+$%d" % back + (("  +%d scrap" % back_scrap) if back_scrap > 0 else ""), Color(0.5, 1.0, 0.5))
			_refresh_hud()
		return

	var def: Dictionary = grid.defs[selected_block]
	if money < def["cost"] or scrap < int(def.get("scrap", 0)) or world.is_water(cell):
		return
	if not def["passable"] and _cell_overlaps_player(cell):
		return
	if grid.place_block(cell, selected_block):
		money -= def["cost"]
		scrap -= int(def.get("scrap", 0))
		_refresh_hud()


## Rises and fades: "+$7" when a block refunds, "-$25" when clearing a rock costs you.
func _float_text(pos: Vector2, text: String, color: Color) -> void:
	var l := Label.new()
	l.text = text
	l.position = pos - Vector2(24, 24)
	l.z_index = 60
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 6)
	add_child(l)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - 36.0, 0.8)
	tw.tween_property(l, "modulate:a", 0.0, 0.8).set_delay(0.3)
	tw.chain().tween_callback(l.queue_free)


## Demolish on a generated obstacle: free, and it gives nothing back.
func _demolish(cell: Vector2i) -> void:
	grid.remove_natural(cell)
	_refresh_hud()


func _cell_overlaps_player(cell: Vector2i) -> bool:
	var d := (player.global_position - grid.cell_center(cell)).abs()
	var reach := GridScript.TILE * 0.5 + PlayerScript.RADIUS
	return d.x < reach and d.y < reach


# ---------------------------------------------------------------- input

func _physics_process(_delta: float) -> void:
	# Keyboard fallback for desktop testing: WASD or arrows to move.
	var kb := Vector2.ZERO
	if not (get_viewport().gui_get_focus_owner() is LineEdit):
		kb.x = float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) \
				- float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
		kb.y = float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) \
				- float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP))

	var mv := controls.move_vector
	if mv.length() < 0.15:
		mv = Vector2.ZERO
	if mv == Vector2.ZERO and kb != Vector2.ZERO:
		mv = kb.normalized()
	player.move_input = mv if phase != Phase.DEAD else Vector2.ZERO
	player.aim_input = controls.aim_vector if phase == Phase.NIGHT else Vector2.ZERO


## What the player's build looks like, as spawn-weight multipliers for the special zombies. It starts
## subtle and grows with the night; it fades out when the last night went badly (health fell low).
func _spawn_bias() -> Dictionary:
	var cfg: Dictionary = Config.scaling("smart_horde", {})
	if cfg.is_empty() or not bool(cfg.get("enabled", true)) or day < int(cfg.get("start_night", 10)):
		return {}
	var strength := minf(1.0, float(cfg.get("start_strength", 0.25)) + float(cfg.get("per_night", 0.03)) * float(day - int(cfg.get("start_night", 10))))
	if _night_min_hp < float(cfg.get("struggle_hp", 0.3)):
		strength *= float(cfg.get("struggle_factor", 0.0))          # struggling: plain zombies only
	if strength <= 0.0:
		return {"": 0.0, "_off": 1.0}
	var walls := float(grid.block_count())
	var wall_share := clampf(walls / float(cfg.get("many_blocks", 150)), 0.0, 1.0)
	var rate := 0.0
	var dmg := 0.0
	for w in player.weapons:
		if w == null:
			continue
		rate += float(w.levels.get("firing", 0))
		dmg += float(w.levels.get("damage", 0))
	var tot := maxf(1.0, rate + dmg)
	var big := clampf((rate + dmg) / float(cfg.get("many_levels", 12)), 0.0, 1.0)
	var rate_share := rate / tot * big
	var dmg_share := dmg / tot * big
	var m := float(cfg.get("max_boost", 4.0)) - 1.0
	return {
		"exploder": 1.0 + m * strength * wall_share, "demolisher": 1.0 + m * strength * wall_share,
		"armored": 1.0 + m * strength * rate_share,
		"tank": 1.0 + m * strength * dmg_share, "juggernaut": 1.0 + m * strength * dmg_share,
	}


func _process(delta: float) -> void:
	if phase == Phase.NIGHT and player != null and player.max_health > 0.0:
		_night_min_hp = minf(_night_min_hp, player.health / player.max_health)
	core_sys.tick(delta)
	grid.update_chunks(player.global_position)
	var cur = player.current_weapon()
	var icon_name: String = cur.sprite if cur != null else ""
	if icon_name != _gun_icon_name:
		_gun_icon_name = icon_name
		controls.set_gun(Config.load_sprite(icon_name) if icon_name != "" else null)
	if phase == Phase.DAY and world.kind == "caves" and fog.enabled:
		fog.target_radius = player.vision_tiles * GridScript.TILE * world.vision_mult
	if phase == Phase.NIGHT and fog.enabled:
		var vm: float = (float(Config.scaling("boss.vision_multiplier", 0.5)) if boss_night and world.kind != "caves" else 1.0) * world.vision_mult
		fog.target_radius = player.vision_tiles * GridScript.TILE * vm
		horde.fog_radius = fog.radius_px
	elif phase != Phase.DEAD:
		horde.fog_radius = INF
	_tick_day(delta)
	if portrait_box != null:          # a soft glow on the portrait while there are points to spend (tap it)
		var want := stat_points > 0 and phase == Phase.DAY
		var k := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.005) if want else 0.0
		portrait_box.modulate = Color(1.0 + 0.35 * k, 1.0 + 0.3 * k, 1.0 - 0.15 * k)
	_hint_t -= delta
	if _hint_t <= 0.0:
		_hint_t = 0.5
		_hint_tick()
	if phase == Phase.DAY:
		var inv := get_viewport().get_canvas_transform().affine_inverse()
		grid.set_view_rect(inv * get_viewport().get_visible_rect())
	elif phase == Phase.NIGHT:
		_hud_timer -= delta
		if _hud_timer <= 0.0:
			_hud_timer = 0.25
			_refresh_hud()          # keeps "Zombies left" current while they spawn


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if Config.get_bool("debug_keys", false):
		if k.keycode == KEY_Y:                    # pretend 3 more stat points were spent
			zombie_points += 3
			_show_toast("Debug: zombie points %d" % zombie_points)
			_refresh_hud()
			return
		if k.keycode == KEY_K and phase == Phase.NIGHT:   # kill the whole horde
			horde.kill_all()
			return
	if phase != Phase.NIGHT:
		return
	if k.keycode == KEY_R:
		player.start_reload()
	elif k.keycode >= KEY_1 and k.keycode <= KEY_5:
		player.switch_weapon(k.keycode - KEY_1)
