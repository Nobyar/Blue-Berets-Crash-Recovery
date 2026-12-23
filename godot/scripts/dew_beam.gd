class_name DewBeam
extends Node3D
## The DEW-7's beam: one straight, steady, powerful line (Raybon, Dec 8: "a straight line again... a single powerful
## beam", the electric detail kept but much more subtle):
##  - a white-hot core and a cyan glow, both cylinders whose shader brightens where they face the camera, with only a
##    faint shimmer running down them (no flicker or wobble);
##  - two hair-thin filaments of current that hug the beam close to the emitter, re-drawn every ARC_DT seconds;
##  - the barrel lights up: a hot glow and slow-turning star at the muzzle (depth-tested, so the gun stays solid metal
##    in front of it), the coil rings round the barrel heat to cyan from the muzzle back, and a cyan light at the tip
##    plays over the metal and the ground;
##  - where it bites the craft, the strike on the hull is DewHit's (scripts/dew_hit.gd).
## player.gd calls set_gun(emitter model) once, show_beam(o, e, hit, dt, cam, n) each frame the trigger is down, and
## hide_beam() otherwise. Every material here has fog off: fog added onto an additive quad drew it as a solid square.

const COL := Color(0.45, 0.85, 1.0)
const ARCS := 2             # filaments of current along the beam
const ARC_SEG := 48
const ARC_DT := 0.06
const ARC_AMP := 0.05       # metres they stray from the beam (was 0.25, a tangle round the gun)
const MUZZLE_R := 0.24      # muzzle blast radius, metres (was 0.13): a flare that swallows the barrel end
const TIP_LIGHT := 4.5      # energy of the light at the barrel tip (was 2.2)
const TIP_RANGE := 4.5      # its reach, metres (was 2.6): the blast lights the ground round the player
## Beam size (Raybon, Dec 9: "increase the size... a more powerful blast out of the weapon"): radii in metres near the
## gun, growing with range so it still reads as a heavy beam far off. Was core 0.04 / glow 0.12, no sheath.
const CORE_R := 0.10
const GLOW_R := 0.32
const SHEATH_R := 0.75      # a faint wide haze round the glow, so the beam has body
const SURGE := 0.35         # how strongly the surges of power racing down the beam brighten it

const BEAM_SH := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 col = vec3(0.45, 0.85, 1.0);
uniform float t = 0.0;
uniform float len = 100.0;
uniform float k = 1.0;
uniform float core = 1.0;
uniform float surge = 0.35;
uniform float fade_in = 0.0;
varying float along;
varying float dim;
varying vec3 axis;
void vertex() {
	along = VERTEX.y + 0.5;      // 0 at the emitter, 1 at the target
	axis = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	// never thinner than a couple of pixels: far off it dims a little instead of breaking into a dotted line
	vec3 mid = (MODELVIEW_MATRIX * vec4(0.0, VERTEX.y, 0.0, 1.0)).xyz;
	vec3 r = (MODELVIEW_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 0.0)).xyz;
	float px = (core > 0.5 ? 1.5 : 4.0) * 2.0 * max(-mid.z, 0.0) / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float w = max(length(r), 0.0001);
	dim = mix(1.0, clamp(w / max(px, 0.0001), 0.0, 1.0), 0.6);
	POSITION = PROJECTION_MATRIX * vec4(mid + r * max(1.0, px / w), 1.0);
}
void fragment() {
	// how near the middle of the beam this is, 0 at its edge to 1 on its axis, whatever angle it is seen from
	vec3 v = normalize(VIEW);
	float slant = sqrt(max(1.0 - pow(dot(v, axis), 2.0), 0.0));
	float f = clamp(abs(dot(normalize(NORMAL), v)) / max(slant, 0.2), 0.0, 1.0);
	float x2 = 1.0 - f * f;
	float y = along * len;
	// a faint shimmer running toward the target; the beam itself holds steady
	float shim = 0.96 + 0.04 * sin(y * 0.12 - t * 38.0);
	// surges of power racing out of the gun toward the target: soft bands of extra brightness, the beam stays straight
	float sg = 1.0 + surge * pow(0.5 + 0.5 * sin(y * 0.05 - t * 22.0), 6.0);
	// fine strands of current wound round it, seen only where there are pixels enough to draw them
	float a = UV.x * 6.2832;
	float w1 = a * 3.0 + y * 1.1 - t * 9.0 + 0.9 * sin(y * 0.37 + t * 3.0);
	float w2 = a * 2.0 - y * 0.7 - t * 7.0 + 1.1 * sin(y * 0.23 - t * 2.0);
	float fine = clamp(1.4 - fwidth(y) * 1.5, 0.0, 1.0);
	float strand = (pow(0.5 + 0.5 * sin(w1), 14.0) + pow(0.5 + 0.5 * sin(w2), 18.0)) * fine;
	// looking down it from behind the gun the soft layers thin out, or they stack into a solid white cone
	float down = mix(0.3, 1.0, smoothstep(0.03, 0.3, slant));
	// core: a white-hot line in a cyan skin; glow (core 0): cyan; sheath (core < 0): a faint wide haze
	vec3 c;
	if (core > 0.5) c = (vec3(1.0) * exp(-x2 * 6.0) * 2.6 + col * exp(-x2 * 1.6) * 1.1 * down) * smoothstep(0.0, 0.5, f);
	else if (core > -0.5) c = col * (exp(-x2 * 3.0) * 0.55 + strand * 0.3 * f) * f * f * down;
	else c = col * (exp(-x2 * 2.6) * 0.13 + strand * 0.03) * f * f * f * down;
	// the wide layers fade in over their first metres: seen from behind the gun, their open end drew a hard polygon
	float fin = fade_in > 0.0 ? smoothstep(0.0, fade_in, y) : 1.0;
	ALBEDO = c * shim * sg * k * fin * dim;
}
"""

## The glow at the muzzle: depth-tested (the gun's own metal hides what's behind it), a white-hot centre, a cyan
## bloom, a thin ring and a slow-turning four-point star; steady, with a gentle hum in its brightness.
const MUZZLE_SH := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 col = vec3(0.45, 0.85, 1.0);
uniform float k = 1.0;
uniform float t = 0.0;
void vertex() {
	vec3 c = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 wp = c + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * s;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x) + t * 0.6;
	float hot = exp(-r * r * 60.0) * 2.4;
	float bloom = exp(-r * r * 7.0) * 0.9 + exp(-r * 3.5) * 0.25;
	float ring = exp(-pow((r - 0.42) * 22.0, 2.0)) * 0.22;
	float star = pow(abs(cos(a * 2.0)), 160.0) * exp(-r * 2.6) * 0.8;
	// fine rays of different lengths between the points, drifting slowly
	float ray = pow(0.5 + 0.5 * sin(a * 17.0 + sin(a * 5.0 - t) * 2.0), 10.0) * exp(-r * (4.5 + 2.0 * sin(a * 7.0 + t * 1.7))) * 0.5;
	float e = (hot + bloom + ring + star + ray) * k * smoothstep(1.0, 0.75, r);
	ALBEDO = mix(col, vec3(1.0), clamp(hot * 0.5 + exp(-r * r * 18.0), 0.0, 1.0)) * e;
}
"""

static var _sh := {}
var core: MeshInstance3D
var glow: MeshInstance3D
var core_m: ShaderMaterial
var glow_m: ShaderMaterial
var sheath: MeshInstance3D
var sheath_m: ShaderMaterial
var arcs: MeshInstance3D
var arc_mesh: ArrayMesh
var muzzle: MeshInstance3D
var muzzle_m: ShaderMaterial
var tip_light: OmniLight3D
var hit_fx: DewHit
var t := 0.0
var arc_t := 0.0
var on_k := 0.0   # 0..1, ramps up when the trigger goes down so the beam snaps on with a flash
var heat_k := 0.0 # 0..1, the barrel coils warming up while it fires and cooling after
var _rng := RandomNumberGenerator.new()
var _gun_glow: MeshInstance3D          # the emitter's glowing core part
var _coils: Array = []                 # [MeshInstance3D, StandardMaterial3D own copy, base emission, base energy], muzzle first

static func _shader(code: String) -> Shader:
	if not _sh.has(code):
		var s := Shader.new(); s.code = code; _sh[code] = s
	return _sh[code]

func _ready() -> void:
	_rng.randomize()
	# long thin cones, open at both ends: narrow at the emitter (-Y end), full width out along the beam, so it reads as
	# one even line from the muzzle to the target. The core starts at a good part of its width (a strong line right
	# out of the barrel); the glow starts narrow, or seen from behind the gun its open end filled the view.
	core_m = ShaderMaterial.new(); core_m.shader = _shader(BEAM_SH); core_m.set_shader_parameter("core", 1.0)
	glow_m = ShaderMaterial.new(); glow_m.shader = _shader(BEAM_SH); glow_m.set_shader_parameter("core", 0.0)
	sheath_m = ShaderMaterial.new(); sheath_m.shader = _shader(BEAM_SH); sheath_m.set_shader_parameter("core", -1.0)
	core = _mi(_cone(0.35), core_m); glow = _mi(_cone(0.12), glow_m); sheath = _mi(_cone(0.05), sheath_m)
	for m in [core_m, glow_m, sheath_m]: m.set_shader_parameter("surge", SURGE)
	glow_m.set_shader_parameter("fade_in", 2.5); sheath_m.set_shader_parameter("fade_in", 8.0)
	arc_mesh = ArrayMesh.new()
	arcs = _mi(arc_mesh, PFX.arc())
	arcs.extra_cull_margin = 16384.0   # rebuilt in its own frame every few frames; never culled by a stale box
	var q := QuadMesh.new(); q.size = Vector2(2, 2)
	muzzle_m = ShaderMaterial.new(); muzzle_m.shader = _shader(MUZZLE_SH)
	muzzle = _mi(q, muzzle_m); muzzle.extra_cull_margin = 4.0
	tip_light = OmniLight3D.new(); tip_light.light_color = COL; tip_light.omni_range = TIP_RANGE; tip_light.omni_attenuation = 1.6
	tip_light.shadow_enabled = false; tip_light.light_cull_mask = 1 | 2   # the world and the gun itself
	add_child(tip_light)
	hit_fx = DewHit.new()
	add_child(hit_fx)
	hide_beam()

func _cone(start: float) -> CylinderMesh:
	var cyl := CylinderMesh.new(); cyl.top_radius = 1.0; cyl.bottom_radius = start; cyl.height = 1.0
	cyl.radial_segments = 32; cyl.rings = 1; cyl.cap_top = false; cyl.cap_bottom = false
	return cyl

func _mi(m: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.mesh = m; mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi); return mi

## The emitter's first-person model: its glowing core and the copper coil rings round the barrel (the emissive metal
## parts), which heat to cyan while it fires. Each gets its own material so nothing shared is touched.
func set_gun(g: Node3D) -> void:
	_gun_glow = Viewmodel.part(g, "glow") as MeshInstance3D
	_coils.clear()
	for mi in g.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m == _gun_glow or not m.mesh: continue
		var bm := m.get_active_material(0) as StandardMaterial3D
		if bm and bm.emission_enabled and bm.metallic > 0.8:
			var own := bm.duplicate() as StandardMaterial3D
			m.material_override = own
			_coils.append([m, own, own.emission, own.emission_energy_multiplier])
	# the ring nearest the muzzle first (the barrel points down -Z)
	_coils.sort_custom(func(a, b): return a[0].position.z < b[0].position.z)

func hide_beam() -> void:
	on_k = 0.0
	for n in [core, glow, sheath, arcs, muzzle]: n.visible = false
	tip_light.visible = false
	if hit_fx: hit_fx.stop()

## The barrel's coils and core: heat up while firing, cool after. Called every frame by player.gd, firing or not.
func tick_gun(dt: float, firing: bool) -> void:
	heat_k = clampf(heat_k + (dt * 2.5 if firing else -dt * 0.8), 0.0, 1.0)
	var hum := 0.92 + 0.08 * sin(t * 47.0)
	if _gun_glow and _gun_glow.material_override:
		var gm := _gun_glow.material_override as StandardMaterial3D
		gm.emission = Color(0.12, 0.25, 0.4).lerp(Color(0.7, 0.95, 1.0), heat_k)
		gm.emission_energy_multiplier = lerpf(2.0, 14.0 * hum, heat_k)
	for i in _coils.size():
		var c: Array = _coils[i]
		var k := heat_k * (1.0 - float(i) / maxf(1.0, _coils.size()) * 0.6)   # hottest at the muzzle
		(c[1] as StandardMaterial3D).emission = (c[2] as Color).lerp(COL, k)
		(c[1] as StandardMaterial3D).emission_energy_multiplier = lerpf(c[3], 6.0 * hum, k)

## o: the emitter, e: where the beam ends (on the hull when hit), cam: the viewer, n: the hull's normal at e,
## R: the craft's radius.
func show_beam(o: Vector3, e: Vector3, hit: bool, dt: float, cam: Vector3, n := Vector3.ZERO, R := 20.0) -> void:
	t += dt
	on_k = minf(1.0, on_k + dt * 6.0)
	var flash := 1.0 + (1.0 - on_k) * 2.5   # the first instant is a blast, brightest and widest
	var L := o.distance_to(e)
	if L < 0.1: return
	var dir := (e - o) / L
	var up := Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT
	var basis := Basis.looking_at(dir, up) * Basis(Vector3.RIGHT, -PI / 2)   # the cylinder's +Y along the beam
	var mid := (o + e) * 0.5
	var hum := 1.0 + 0.03 * sin(t * 90.0)   # steady: a faint hum, not a random wobble
	var burst := 1.0 + (1.0 - on_k) * 0.6   # and the beam punches out fat, then settles
	var rc := CORE_R * (1.0 + L / 200.0) * burst
	var rg := GLOW_R * (1.0 + L / 110.0) * burst
	var rs := SHEATH_R * (1.0 + L / 120.0) * burst
	core.global_transform = Transform3D(basis.scaled_local(Vector3(rc, L, rc)), mid)
	glow.global_transform = Transform3D(basis.scaled_local(Vector3(rg, L, rg)), mid)
	sheath.global_transform = Transform3D(basis.scaled_local(Vector3(rs, L, rs)), mid)
	for m in [core_m, glow_m, sheath_m]:
		m.set_shader_parameter("t", t); m.set_shader_parameter("len", L); m.set_shader_parameter("k", flash * hum)
	core.visible = true; glow.visible = true; sheath.visible = true
	# the muzzle: a glow just in front of the emitter dish (o is its core, set back inside the dish), seen from behind
	# as a bright rim round the barrel end, and a light that plays over the metal
	muzzle.global_position = o + dir * 0.05
	muzzle.scale = Vector3.ONE * MUZZLE_R * (0.9 + 0.25 * flash) * hum
	muzzle_m.set_shader_parameter("t", t); muzzle_m.set_shader_parameter("k", 1.3 * hum)
	muzzle.visible = true
	tip_light.global_position = o + dir * 0.06
	tip_light.light_energy = TIP_LIGHT * flash * hum
	tip_light.visible = true
	if hit: hit_fx.strike(e, n if n != Vector3.ZERO else -dir, dir, cam, dt, R)
	else: hit_fx.stop()
	# the filaments are drawn in the beam's own frame and carried with it, so a fast turn doesn't leave them hanging
	var side := dir.cross(up).normalized()
	var fr := Transform3D(Basis(side, dir.cross(side).normalized(), dir), o)
	arcs.global_transform = fr
	arc_t -= dt
	if arc_t <= 0.0:
		arc_t = ARC_DT
		_arcs(L, fr.affine_inverse() * cam)
	arcs.visible = true

## Electric detail, kept subtle: ARCS hair-thin filaments twisting close round the beam for its first stretch.
## Built in the beam's frame: the emitter at the origin, the beam along +Z.
func _arcs(L: float, cam: Vector3) -> void:
	var side := Vector3.RIGHT; var up2 := Vector3.UP
	for a in ARCS:
		var span := minf(L * 0.4, _rng.randf_range(14.0, 30.0))
		var s0 := _rng.randf_range(0.8, 1.6)
		var amp := ARC_AMP * _rng.randf_range(0.6, 1.2)
		var ph := _rng.randf() * TAU
		var turns := _rng.randf_range(2.0, 4.0)
		var jit := 1.0
		var pts: Array[Vector3] = []
		for i in ARC_SEG + 1:
			var f := float(i) / ARC_SEG
			var env := sin(f * PI)   # pinned to the beam at both ends
			var ang := ph + f * turns * TAU
			jit = lerpf(jit, _rng.randf_range(0.5, 1.5), 0.5)
			var r := amp * env * jit
			pts.append(Vector3.BACK * (s0 + span * f) + (side * cos(ang) + up2 * sin(ang)) * r)
		var w := 0.004
		PFX.ribbon(pts, w, Color(0.7, 0.92, 1.0, _rng.randf_range(0.22, 0.4)), cam)
	PFX.ribbons_to(arc_mesh)
