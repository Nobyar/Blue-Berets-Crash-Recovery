class_name PFX
## Materials and meshes for every particle effect: smoke and dust, flames, fireballs, sparks and glows. The stock
## StandardMaterial3D BILLBOARD_PARTICLES mode loses each particle's scale in the GL Compatibility renderer (every puff
## drew 1 m wide), so these shaders face the camera themselves and keep the particle's scale and colour.
##
## Until Dec 22 everything shared one 64-pixel noise dot, which read as specks and blocky blobs. Now (tools/gen_fx.py):
##  - smoke() is a ray-marched cloud lit from the side the sun is on, eaten away at the edges as it ages;
##  - flame() plays a simulated flame, blending from frame to frame; blast() a fireball that rolls over into soot;
##  - spark() is a streak along the particle's flight that never gets thinner than a pixel, so it doesn't flicker;
##  - glow() is a smooth round light.
## Puffs fade out where they meet the ground instead of being cut off along a hard line (the terrain heights are a
## texture the vertex shader reads: no copy of the depth buffer, which phones pay dearly for), and fade as the camera
## gets inside them, so one puff never covers the whole screen. card() is an eight-sided mesh round the puff: it has
## a sixth less to fill than a square one.

const COMMON := """
uniform highp sampler2D ground : filter_nearest, repeat_disable;
uniform vec3 grid = vec3(0.0, 1.0, 0.0);      // cell size, half the map's width, 1 when the heights are loaded
float h1(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
float ground_y(vec2 p) {
	vec2 g = clamp((p + grid.y) / grid.x, vec2(0.0), vec2(511.0));
	ivec2 i = ivec2(g); vec2 f = g - vec2(i);
	return mix(mix(texelFetch(ground, i, 0).r, texelFetch(ground, i + ivec2(1, 0), 0).r, f.x),
		mix(texelFetch(ground, i + ivec2(0, 1), 0).r, texelFetch(ground, i + ivec2(1, 1), 0).r, f.x), f.y);
}
// height of wp over the ground, in units of the depth the puff fades over; big when the puff is indoors underground
float lift(vec3 wp, vec3 c, float soft) {
	if (grid.z < 0.5 || c.y < ground_y(c.xz) - 1.5 - soft) return 9.0;
	return (wp.y - ground_y(wp.xz)) / soft;
}
"""

const SMOKE := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D sheet : filter_linear_mipmap, repeat_disable;
uniform vec3 sun_dir = vec3(0.3, 0.8, 0.5);
uniform vec3 sun_tint = vec3(1.0);
uniform vec3 sky_tint = vec3(1.0);
""" + COMMON + """
varying vec2 uv;
varying vec4 lw;      // how much of the sheet's right / top / left light to use, and a flat share
varying vec3 fade;    // near-camera fade, height over the ground, how much of the edge is eaten away
void vertex() {
	vec3 c = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	float id = float(INSTANCE_ID);
	float life = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	// its own way up, turning slowly as it goes
	float a = INSTANCE_CUSTOM.x + h1(id + 1.7) * 6.2832 + (h1(id + 5.1) - 0.5) * 1.4 * life;
	float ca = cos(a), sa = sin(a);
	vec2 v = vec2(VERTEX.x * ca - VERTEX.y * sa, VERTEX.x * sa + VERTEX.y * ca);
	vec3 wp = c + (INV_VIEW_MATRIX[0].xyz * v.x + INV_VIEW_MATRIX[1].xyz * v.y) * s;
	float cell = floor(h1(id + 9.3) * 4.0);
	uv = (UV * 0.985 + 0.0075 + vec2(mod(cell, 2.0), floor(cell * 0.5))) * 0.5;
	float near = smoothstep(0.35, 1.1, distance(c, CAMERA_POSITION_WORLD) / max(s, 0.01));
	fade = vec3(near, lift(wp, c, clamp(s * 0.22, 0.05, 2.5)), life);
	// the sun and the open sky, seen in the puff's own turned frame
	vec3 sv = mat3(VIEW_MATRIX) * sun_dir, uw = mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0);
	vec2 sl = vec2(sv.x * ca + sv.y * sa, sv.y * ca - sv.x * sa), ul = vec2(uw.x * ca + uw.y * sa, uw.y * ca - uw.x * sa);
	vec4 ws = vec4(max(sl.x, 0.0), max(sl.y, 0.0), max(-sl.x, 0.0), 0.0) + vec4(0.4) * vec4(max(sv.z, 0.0));
	ws += vec4(0.12, 0.12, 0.12, 0.0) * max(-sl.y, 0.0) + vec4(0.15, 0.15, 0.15, 0.0) * max(-sv.z, 0.0);
	vec4 wu = vec4(max(ul.x, 0.0), max(ul.y, 0.0), max(-ul.x, 0.0), 0.0) + vec4(0.12, 0.12, 0.12, 0.0) * max(-ul.y, 0.0) + vec4(0.25) * abs(uw.z);
	lw = ws * 0.68 + wu * 0.32;
	POSITION = near < 0.01 ? vec4(2.0, 2.0, 2.0, 1.0) : PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
}
void fragment() {
	vec4 t = texture(sheet, uv);
	float lit = dot(t.rgb, lw.rgb) + lw.a;
	float cut = fade.z * 0.35;                       // the thin parts go first as it ages
	float a = smoothstep(cut, cut + 0.85, t.a);
	ALBEDO = COLOR.rgb * mix(sky_tint * 0.55, sun_tint * 1.6, clamp(lit, 0.0, 1.2));
	ALPHA = a * COLOR.a * fade.x * smoothstep(0.0, 1.0, fade.y);
}
"""

## Colour of burning gas: the particle's colour, whiter where it is hottest and falling back to its deepest hue where
## it cools (red for a wood fire, blue or green for the craft's).
const HEAT := """
uniform float gain = 1.0;      // less at night, when the camera opens up and fire would burn out to white
vec3 burn(vec3 col, float h) {
	float m = max(max(col.r, col.g), max(col.b, 0.001));
	vec3 c = pow(max(col / m, vec3(0.004)), vec3(mix(1.9, 0.75, h)));
	return mix(c, vec3(1.0, 0.97, 0.9), smoothstep(0.75, 1.0, h) * 0.55) * m * h * (0.5 + 0.85 * h) * gain;
}
"""

const FLAME := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D sheet : filter_linear_mipmap, repeat_disable;
uniform float fps = 15.0;
uniform float life_s = 1.0;
""" + COMMON + HEAT + """
varying vec2 uv;
varying flat vec4 cells;
varying vec2 k;       // blend between the two frames, near-camera fade
void vertex() {
	vec3 c = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	float id = float(INSTANCE_ID);
	float fr = h1(id + 3.1) * 16.0 + INSTANCE_CUSTOM.y * life_s * fps;
	float f0 = mod(floor(fr), 16.0), f1 = mod(f0 + 1.0, 16.0);
	cells = vec4(mod(f0, 4.0), floor(f0 / 4.0), mod(f1, 4.0), floor(f1 / 4.0));
	float near = smoothstep(0.3, 1.0, distance(c, CAMERA_POSITION_WORLD) / max(s, 0.01));
	k = vec2(fract(fr), near);
	uv = vec2(h1(id + 7.7) < 0.5 ? UV.x : 1.0 - UV.x, UV.y) * 0.98 + 0.01;
	// stands upright on its foot, turned to the camera; seen from above it leans back so it never goes edge-on
	vec3 up = normalize(vec3(0.0, 1.0, 0.0) + INV_VIEW_MATRIX[1].xyz * 0.5);
	vec3 wp = c + (INV_VIEW_MATRIX[0].xyz * VERTEX.x * (1.15 + 0.6 * h1(id)) + up * (VERTEX.y + 0.42) * 1.3) * s;
	POSITION = near < 0.01 ? vec4(2.0, 2.0, 2.0, 1.0) : PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
}
void fragment() {
	float h = mix(texture(sheet, (uv + cells.xy) * 0.25).r, texture(sheet, (uv + cells.zw) * 0.25).r, k.x);
	float a = COLOR.a * k.y;
	h = clamp(h * (0.35 + 0.85 * a), 0.0, 1.0);      // it shrinks back into its core as it dies
	ALBEDO = burn(COLOR.rgb, h) * 1.25;
	ALPHA = smoothstep(0.03, 0.6, h) * 0.95 * min(a * 2.0, 1.0);
}
"""

const BLAST := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D sheet : filter_linear_mipmap, repeat_disable;
uniform vec3 soot = vec3(0.09, 0.08, 0.07);
""" + COMMON + HEAT + """
varying vec2 uv;
varying flat vec4 cells;
varying vec4 k;       // frame blend, near fade, height over the ground, age
void vertex() {
	vec3 c = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	float id = float(INSTANCE_ID);
	float life = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	float fr = min(life * 15.0 + h1(id + 3.1) * 1.5, 14.99);
	float f0 = floor(fr), f1 = f0 + 1.0;
	cells = vec4(mod(f0, 4.0), floor(f0 / 4.0), mod(f1, 4.0), floor(f1 / 4.0));
	float a = INSTANCE_CUSTOM.x + h1(id + 1.7) * 6.2832 + (h1(id + 5.1) - 0.5) * 1.2 * life;
	vec2 v = vec2(VERTEX.x * cos(a) - VERTEX.y * sin(a), VERTEX.x * sin(a) + VERTEX.y * cos(a));
	vec3 wp = c + (INV_VIEW_MATRIX[0].xyz * v.x + INV_VIEW_MATRIX[1].xyz * v.y) * s;
	float near = smoothstep(0.3, 1.0, distance(c, CAMERA_POSITION_WORLD) / max(s, 0.01));
	k = vec4(fract(fr), near, lift(wp, c, clamp(s * 0.15, 0.05, 2.0)), life);
	uv = vec2(h1(id + 7.7) < 0.5 ? UV.x : 1.0 - UV.x, UV.y) * 0.98 + 0.01;
	POSITION = near < 0.01 ? vec4(2.0, 2.0, 2.0, 1.0) : PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
}
void fragment() {
	vec2 t = mix(texture(sheet, (uv + cells.xy) * 0.25).gb, texture(sheet, (uv + cells.zw) * 0.25).gb, k.x);
	float a = t.y * k.y * smoothstep(0.0, 1.0, k.z) * COLOR.a;
	t.x = max(t.x, (0.75 - k.w * 2.2) * t.y);      // young fire has no cold soot between its lumps yet
	ALBEDO = burn(COLOR.rgb, t.x * 0.86) * 0.8 + soot * (1.0 - t.x);
	ALPHA = a;
}
"""

const SPARK := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float stretch = 8.0;      // length over width
varying float dim;
void vertex() {
	vec3 c = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 along = normalize(MODEL_MATRIX[1].xyz + vec3(0.0, 1e-7, 0.0));      // the emitter lines the particle up with its flight
	vec3 to = CAMERA_POSITION_WORLD - c;
	float d = length(to);
	vec3 side = normalize(cross(along, to / max(d, 0.001)) + INV_VIEW_MATRIX[0].xyz * 0.001);
	// never thinner than a pixel and a half: it dims instead, so far sparks glow steadily rather than flickering
	float px = d * 3.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float w = max(s, px);
	dim = clamp(s / w, 0.12, 1.0);
	vec3 wp = c + side * VERTEX.x * w * 1.6 + along * VERTEX.y * max(s * stretch, w * 1.6);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
}
void fragment() {
	float x = abs(UV.x * 2.0 - 1.0), y = 1.0 - UV.y;      // y: 0 at the tail, 1 at the head
	float core = exp(-x * x * 9.0) - 0.0001;
	float body = smoothstep(0.0, 0.8, y) * smoothstep(1.0, 0.86, y);
	ALBEDO = mix(COLOR.rgb, vec3(max(max(COLOR.r, COLOR.g), COLOR.b)), core * core * 0.5) * core * body * COLOR.a * dim * 1.6;
}
"""

## A bullet's streak: one flat strip along the shot, Y its length and X its width in metres.
const TRACER := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec3 col = vec3(1.0, 0.75, 0.4);
varying float dim;
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(0.0, VERTEX.y, 0.0, 1.0)).xyz;
	vec3 to = CAMERA_POSITION_WORLD - wp;
	float d = length(to), w = length(MODEL_MATRIX[0].xyz);
	vec3 side = normalize(cross(normalize(MODEL_MATRIX[1].xyz), to / max(d, 0.001)) + INV_VIEW_MATRIX[0].xyz * 0.001);
	float px = d * 6.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);      // three pixels: a one-pixel core and its glow
	float ww = max(w, px);
	dim = clamp(sqrt(w / ww), 0.35, 1.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp + side * VERTEX.x * ww, 1.0);
}
void fragment() {
	float x = abs(UV.x * 2.0 - 1.0), y = 1.0 - UV.y;
	float body = pow(y, 1.2) * smoothstep(1.0, 0.94, y);      // bright at the head, burning out behind
	ALBEDO = (vec3(1.0, 0.95, 0.85) * exp(-x * x * 50.0) * 2.2 + col * (exp(-x * x * 7.0) - 0.0009) * 0.9) * body * dim;
}
"""

## Current: a hair-thin white-hot thread in a soft halo of its colour. UV.y runs across the ribbon.
const ARC := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
void fragment() {
	float x = UV.y * 2.0 - 1.0;
	ALBEDO = (vec3(1.0) * exp(-x * x * 70.0) * 1.6 + COLOR.rgb * (exp(-x * x * 6.0) - 0.0025) * 0.9) * COLOR.a;
}
"""

const GLOW := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
varying float near;
void vertex() {
	vec3 c = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	near = smoothstep(0.25, 0.9, distance(c, CAMERA_POSITION_WORLD) / max(s, 0.01));
	vec3 wp = c + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * s;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r2 = dot(p, p);
	ALBEDO = COLOR.rgb * COLOR.a * near * (exp(-r2 * 5.0) * 0.55 + exp(-r2 * 24.0) * 0.8) * smoothstep(1.0, 0.55, r2);
}
"""

static var _shaders := {}
static var _mats := {}
static var _cards := {}
static var _ground: ImageTexture
static var _tod := -99.0
## Set when Core's height map changes (a new map, a crater); the texture is sent again at the next use.
static var ground_dirty := true

static func _make(key: String, code: String) -> ShaderMaterial:
	if _mats.has(key): return _mats[key]
	if not _shaders.has(code):
		var sh := Shader.new(); sh.code = code; _shaders[code] = sh
	var m := ShaderMaterial.new(); m.shader = _shaders[code]
	_mats[key] = m
	if code == SMOKE: m.set_shader_parameter("sheet", load("res://textures/fx_smoke.png"))
	elif code == FLAME or code == BLAST: m.set_shader_parameter("sheet", load("res://textures/fx_fire.png"))
	ground_dirty = true; _tod = -99.0      # a new material needs the heights and the light too
	sync()
	return m

static func smoke() -> ShaderMaterial: return _make("smoke", SMOKE)
static func glow() -> ShaderMaterial: return _make("glow", GLOW)
static func blast() -> ShaderMaterial: return _make("blast", BLAST)
## life_s: the emitter's particle lifetime, so the flame burns at the same speed whatever it is.
static func flame(life_s := 1.0) -> ShaderMaterial:
	var m := _make("flame%.1f" % life_s, FLAME)
	m.set_shader_parameter("life_s", life_s)
	return m
static func spark(stretch := 8.0) -> ShaderMaterial:
	var m := _make("spark%.0f" % stretch, SPARK)
	m.set_shader_parameter("stretch", stretch)
	return m

static func tracer(col: Color) -> ShaderMaterial:
	var m := _make("tracer" + col.to_html(false), TRACER)
	m.set_shader_parameter("col", Vector3(col.r, col.g, col.b))
	return m

## Smoke or dust (false) or a soft glow (true).
static func puff(additive := false) -> ShaderMaterial:
	return glow() if additive else smoke()

## The mesh for an emitter: 1 m across, shared by every emitter with the same material.
static func card(m: ShaderMaterial, square := false) -> Mesh:
	if _cards.has(m): return _cards[m]
	var me := ArrayMesh.new()
	var v := PackedVector3Array(); var uv := PackedVector2Array(); var nr := PackedVector3Array(); var ix := PackedInt32Array()
	var pts: Array = [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]
	if not square:
		pts = []
		for i in 8: pts.append(Vector2.from_angle(TAU * (i + 0.5) / 8.0) * 0.5 / cos(PI / 8.0))
	for p: Vector2 in pts: v.append(Vector3(p.x, p.y, 0)); uv.append(Vector2(p.x + 0.5, 0.5 - p.y)); nr.append(Vector3(0, 0, 1))
	for i in range(1, pts.size() - 1): ix.append_array([0, i + 1, i])
	var ar := []; ar.resize(Mesh.ARRAY_MAX)
	ar[Mesh.ARRAY_VERTEX] = v; ar[Mesh.ARRAY_TEX_UV] = uv; ar[Mesh.ARRAY_NORMAL] = nr; ar[Mesh.ARRAY_INDEX] = ix
	me.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ar)
	me.surface_set_material(0, m)
	_cards[m] = me
	return me

## Give an emitter its look: the mesh, no shadow, and for sparks the turn along the flight path.
static func dress(c: CPUParticles3D, m: ShaderMaterial) -> CPUParticles3D:
	var sp: bool = m.shader.code == SPARK
	c.mesh = card(m, sp or m.shader.code == FLAME)
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if sp: c.set_particle_flag(CPUParticles3D.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
	return c

static func arc() -> ShaderMaterial: return _make("arc", ARC)

## One arc of current through pts, for arc()'s material: a single unbroken strip that faces cam and tapers to its end.
## w: half the width of the bright thread; the halo reaches 4 times as far. ribbons_to() puts all since the last call
## into mesh m as one surface.
static var _rv := PackedVector3Array()
static var _ru := PackedVector2Array()
static var _rc := PackedColorArray()
static var _ri := PackedInt32Array()
static func ribbon(pts: Array[Vector3], w: float, c: Color, cam: Vector3) -> void:
	var last := pts.size() - 1
	for i in last + 1:
		var p := pts[i]
		var f := float(i) / last
		var s := (pts[mini(i + 1, last)] - pts[maxi(i - 1, 0)]).cross(cam - p).normalized() * (w * 4.0 * (1.0 + cam.distance_to(p) * 0.004) * lerpf(1.0, 0.35, f))
		var k := _rv.size()
		_rv.append(p - s); _rv.append(p + s)
		_ru.append(Vector2(0, 0)); _ru.append(Vector2(0, 1))
		c.a = c.a if f < 0.67 else c.a * (1.0 - f) / maxf(1.0 - f + 1.0 / last, 0.001)
		_rc.append(c); _rc.append(c)
		if i < last: _ri.append_array([k, k + 1, k + 3, k, k + 3, k + 2])

static func ribbons_to(m: ArrayMesh) -> void:
	m.clear_surfaces()
	if _rv.is_empty(): return
	var a := []; a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _rv; a[Mesh.ARRAY_TEX_UV] = _ru; a[Mesh.ARRAY_COLOR] = _rc; a[Mesh.ARRAY_INDEX] = _ri
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_rv.clear(); _ru.clear(); _rc.clear(); _ri.clear()

## Set a one-shot burst off. Only switching a new emitter on loses every particle due in its first frame, and a burst
## is due almost whole in one frame: at 30 frames a second a grenade threw a handful of its sparks, or none.
## Call it last: the first step runs at once, so a speed, size or colour set after it is missed by the whole burst.
static func burst(c: CPUParticles3D) -> void:
	c.restart()
	c.emitting = true

## Keep the smoke's light and the terrain heights up to date. World.update_time calls it every frame; it does nothing
## until the sun has moved or the ground has changed.
static func sync() -> void:
	var W = G.world
	if W == null or not is_instance_valid(W) or _mats.is_empty(): return
	if absf(W.tod - _tod) > 0.02:
		_tod = W.tod
		var d: Vector3 = W.sun_dir_for(_tod)
		var up := clampf((d.y + 0.05) / 0.35, 0.0, 1.0)      # 0 at sunset, 1 in the day
		# orange light near the horizon; after dark the moon, cool and from high up
		var tint := Vector3(1.12, 0.62, 0.36).lerp(Vector3(1.0, 0.985, 0.95), up)
		if d.y < -0.05: d = Vector3(0.35, 0.72, -0.6).normalized(); tint = Vector3(0.8, 0.92, 1.15)
		for k in _mats:
			var m: ShaderMaterial = _mats[k]
			if m.shader.code == FLAME or m.shader.code == BLAST: m.set_shader_parameter("gain", pow(W.env.tonemap_exposure, -0.6))
			if m.shader.code != SMOKE: continue
			m.set_shader_parameter("sun_dir", d); m.set_shader_parameter("sun_tint", tint)
			m.set_shader_parameter("sky_tint", Vector3(0.88, 0.96, 1.12))
	if ground_dirty and Core.H.size() == Core.NV * Core.NV:
		ground_dirty = false
		var img := Image.create_from_data(Core.NV, Core.NV, false, Image.FORMAT_RF, Core.H.to_byte_array())
		if _ground: _ground.update(img)
		else: _ground = ImageTexture.create_from_image(img)
		for k in _mats:
			var m: ShaderMaterial = _mats[k]
			if not m.shader.code.contains("ground_y"): continue
			m.set_shader_parameter("ground", _ground)
			m.set_shader_parameter("grid", Vector3(Core.CELL, Core.HALF, 1.0))
