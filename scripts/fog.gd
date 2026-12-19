extends CanvasLayer
## Night fog around the player. A full-screen shader darkens everything beyond the
## player's vision radius; walls do not block sight. The radius eases toward its
## target so a vision change (or the rain) fades in instead of snapping.

const SHADER := """
shader_type canvas_item;
uniform vec2 center = vec2(640.0, 360.0);
uniform float radius = 300.0;
uniform vec2 size = vec2(1280.0, 720.0);
uniform float strength = 0.72;
uniform vec3 tint = vec3(0.03, 0.04, 0.07);
uniform vec2 facing = vec2(1.0, 0.0);
uniform float side_share = 0.25;
uniform float cos_in = 0.86;
uniform float cos_out = 0.5;
uniform sampler2D rays : filter_linear, repeat_enable;   // how far you see in each direction (walls cut it)
uniform float ray_scale = 1024.0;
uniform float zoom = 1.0;          // screen px per world px: ray distances are in world px
void fragment() {
	vec2 delta = UV * size - center;
	float d = length(delta);
	float hit = texture(rays, vec2((atan(delta.y, delta.x) + 3.14159265) / 6.2831853, 0.5)).r * ray_scale * zoom;
	float lobe = smoothstep(cos_out, cos_in, dot(delta / max(d, 0.001), facing));
	float eff = radius * mix(side_share, 1.0, lobe);
	float a = smoothstep(eff * 0.5, eff * 1.05, d) * strength;
	if (hit < ray_scale * zoom * 0.99) {
		a = max(a, smoothstep(hit, hit + 10.0 * zoom, d) * strength);      // behind a wall or rock: plain fog of war, no darker
	}
	COLOR = vec4(tint, a);
}
"""

const LIGHT := """
shader_type canvas_item;
render_mode blend_add;
uniform vec2 center = vec2(640.0, 360.0);
uniform float radius = 300.0;
uniform vec2 size = vec2(1280.0, 720.0);
uniform vec2 facing = vec2(1.0, 0.0);
uniform float side_share = 0.25;
uniform float cos_in = 0.86;
uniform float cos_out = 0.5;
uniform float brightness = 0.22;
uniform sampler2D rays : filter_linear, repeat_enable;
uniform float ray_scale = 1024.0;
uniform float zoom = 1.0;          // screen px per world px: ray distances are in world px
void fragment() {
	vec2 delta = UV * size - center;
	float d = length(delta);
	float hit = texture(rays, vec2((atan(delta.y, delta.x) + 3.14159265) / 6.2831853, 0.5)).r * ray_scale * zoom;
	float lobe = smoothstep(cos_out, cos_in, dot(delta / max(d, 0.001), facing));
	float eff = radius * mix(side_share, 1.0, lobe);
	float fall = 1.0 - smoothstep(0.0, eff, d);
	float k = fall * fall * (0.2 + 0.8 * lobe);
	if (hit < ray_scale * zoom * 0.99) {
		k *= 1.0 - smoothstep(hit - 6.0 * zoom, hit + 10.0 * zoom, d);
	}
	COLOR = vec4(vec3(1.0, 0.92, 0.72) * k * brightness, 1.0);
}
"""

const Config = preload("res://scripts/config.gd")

var player: Node2D
var enabled := false
var target_radius := 300.0       # px
var facing_angle := 0.0           # smoothed aim direction the lobe points along
var radius_px := INF             # what the zombies and the shader currently use

const RAYS := 360
const RAY_MAX := 1020.0

var grid: Node2D
var _rect: ColorRect
var _mat: ShaderMaterial
var _light: ColorRect               # the flashlight glow (additive, over the fog)
var _lmat: ShaderMaterial
var _rays := PackedFloat32Array()      # distance you see along each of RAYS directions, RAY_MAX = open
var _ray_img: Image
var _ray_tex: ImageTexture
var _ray_timer := 0.0
var _ray_from := Vector2(1e9, 1e9)
var _dirty := true
var zombie_source: Node           # hardcore: the horde, whose bodies block sight like walls (null = they do not)


func _ready() -> void:
	layer = 1
	_rect = ColorRect.new()
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_rect.material = _mat
	add_child(_rect)
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.hide()
	_light = ColorRect.new()
	_light.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lsh := Shader.new()
	lsh.code = LIGHT
	_lmat = ShaderMaterial.new()
	_lmat.shader = lsh
	_light.material = _lmat
	add_child(_light)
	_light.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_light.hide()
	_rays.resize(RAYS)
	_rays.fill(RAY_MAX)
	_ray_img = Image.create(RAYS, 1, false, Image.FORMAT_R8)
	_ray_img.fill(Color(1, 1, 1))
	_ray_tex = ImageTexture.create_from_image(_ray_img)
	_mat.set_shader_parameter("rays", _ray_tex)
	_mat.set_shader_parameter("strength", float(Config.scaling("fog.strength", 0.72)))
	_mat.set_shader_parameter("ray_scale", RAY_MAX + 4.0)
	_lmat.set_shader_parameter("rays", _ray_tex)
	_lmat.set_shader_parameter("ray_scale", RAY_MAX + 4.0)


## Called when blocks appear or break so the lit area is recomputed.
func mark_dirty() -> void:
	_dirty = true


func _update_rays(delta: float) -> void:
	_ray_timer -= delta
	if _ray_timer > 0.0 or grid == null:
		return
	var pos: Vector2 = player.global_position
	if not _dirty and zombie_source == null and pos.distance_to(_ray_from) < 3.0:
		return
	_ray_timer = 0.07
	_dirty = false
	_ray_from = pos
	var reach := clampf(maxf(radius_px, target_radius), 96.0, RAY_MAX - 20.0)
	for i in RAYS:
		var a := (float(i) + 0.5) / float(RAYS) * TAU - PI
		var d: float = grid.sight_cast(pos, Vector2.from_angle(a), reach)
		_rays[i] = RAY_MAX if d >= reach else minf(RAY_MAX - 1.0, d + 20.0)     # +20: the wall face itself is lit
	if zombie_source != null:
		_block_by_zombies(pos, reach)
	for i in RAYS:
		_ray_img.set_pixel(i, 0, Color(_rays[i] / (RAY_MAX + 4.0), 0, 0))
	_ray_tex.update(_ray_img)


## Hardcore: every zombie is a solid round body. A ray that reaches one stops just behind its centre,
## so the zombie itself is lit but whatever is behind it is in the dark.
func _block_by_zombies(pos: Vector2, reach: float) -> void:
	var step := TAU / float(RAYS)
	for z in zombie_source.zombies():
		if not is_instance_valid(z) or not z.visible:
			continue
		var rel: Vector2 = z.global_position - pos
		var d := rel.length()
		var r: float = z.stats.radius
		if d <= r + 2.0 or d > reach + r:
			continue                                   # on top of you: it cannot hide anything
		var half := asin(minf(1.0, r / d))
		var ac := rel.angle()
		var c := int(floor((ac + PI) / TAU * float(RAYS)))
		var span := int(ceil(half / step)) + 1
		for k in range(c - span, c + span + 1):
			var i := posmod(k, RAYS)
			var a := (float(i) + 0.5) * step - PI
			var da := wrapf(a - ac, -PI, PI)
			var perp := d * sin(da)
			if absf(perp) > r:
				continue
			var proj := d * cos(da)
			if proj <= 0.0:
				continue
			_rays[i] = minf(_rays[i], proj + 14.0)


## How far you can see toward an offset before a wall or rock stops your sight.
func sight_limit(offset: Vector2) -> float:
	var f := (offset.angle() + PI) / TAU * float(RAYS) - 0.5
	var i0 := floori(f)
	var w := f - float(i0)
	var a: float = _rays[posmod(i0, RAYS)]
	var b: float = _rays[posmod(i0 + 1, RAYS)]
	var m := minf(a, b) if w > 0.0 else a
	return INF if m >= RAY_MAX else lerpf(a, b, w) if absf(a - b) < 40.0 else m


var _dawn := false

## Morning: the fog does not snap off, the sight radius opens up and then it is switched off.
func dawn() -> void:
	if enabled:
		_dawn = true


func set_enabled(on: bool, instant := false) -> void:
	_dawn = false
	enabled = on
	_rect.visible = on
	_light.visible = on and float(Config.scaling("flashlight.brightness", 0.28)) > 0.0
	if on and (radius_px == INF or instant):
		radius_px = target_radius * (1.0 if instant else 4.0)   # starts wide and closes in
	if not on:
		radius_px = INF


func _process(delta: float) -> void:
	if not enabled or player == null:
		return
	if _dawn:
		radius_px += delta * (radius_px + 260.0) * 0.28       # opens up over about eight seconds
		if radius_px > 1500.0:
			set_enabled(false)
			return
	else:
		radius_px = lerpf(radius_px, target_radius, minf(1.0, delta * 3.0))
	_update_rays(delta)
	facing_angle = lerp_angle(facing_angle, player.facing().angle(), minf(1.0, delta * 10.0))
	var half := deg_to_rad(float(Config.progression("vision_lobe.half_angle_degrees", 30)))
	var soft := deg_to_rad(float(Config.progression("vision_lobe.soft_degrees", 40)))
	_mat.set_shader_parameter("facing", Vector2.from_angle(facing_angle))
	_mat.set_shader_parameter("side_share", float(Config.progression("vision_lobe.side_share", 0.25)))
	_mat.set_shader_parameter("cos_in", cos(half))
	_mat.set_shader_parameter("cos_out", cos(minf(PI, half + soft)))
	var size := get_viewport().get_visible_rect().size
	_mat.set_shader_parameter("size", size)
	_mat.set_shader_parameter("center", get_viewport().get_canvas_transform() * player.global_position)
	var zoom := get_viewport().get_canvas_transform().get_scale().x
	_mat.set_shader_parameter("radius", radius_px * zoom)
	_mat.set_shader_parameter("zoom", zoom)
	for k in ["facing", "side_share", "cos_in", "cos_out", "size", "center", "radius", "zoom"]:
		_lmat.set_shader_parameter(k, _mat.get_shader_parameter(k))
	_lmat.set_shader_parameter("brightness", float(Config.scaling("flashlight.brightness", 0.28)))


## How far the player sees toward a world offset: full radius where the gun points,
## side_share of it elsewhere. Zombies use this to decide whether they are drawn.
func effective_radius(offset: Vector2) -> float:
	if offset.length_squared() < 1.0:
		return 0.0
	var half := deg_to_rad(float(Config.progression("vision_lobe.half_angle_degrees", 30)))
	var soft := deg_to_rad(float(Config.progression("vision_lobe.soft_degrees", 40)))
	var share := float(Config.progression("vision_lobe.side_share", 0.25))
	var diff := absf(angle_difference(offset.angle(), facing_angle))
	var lobe := 1.0 - smoothstep(half, half + soft, diff)
	return minf(radius_px * lerpf(share, 1.0, lobe), sight_limit(offset))
