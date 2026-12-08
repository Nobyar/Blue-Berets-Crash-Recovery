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
##  - a flare and a light where it hits the hull.
## player.gd calls set_gun(emitter model) once, show_beam(o, e, hit, dt, cam) each frame the trigger is down, and
## hide_beam() otherwise. Every material here has fog off: fog added onto an additive quad drew it as a solid square.

const COL := Color(0.45, 0.85, 1.0)
const ARCS := 2             # filaments of current along the beam
const ARC_SEG := 22
const ARC_DT := 0.06
const ARC_AMP := 0.05       # metres they stray from the beam (was 0.25, a tangle round the gun)
const MUZZLE_R := 0.13      # muzzle glow radius, metres: wider than the dish, so it rims the barrel end
const TIP_LIGHT := 2.2      # energy of the light at the barrel tip

const BEAM_SH := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 col = vec3(0.45, 0.85, 1.0);
uniform float t = 0.0;
uniform float len = 100.0;
uniform float k = 1.0;
uniform float core = 1.0;
void fragment() {
	float f = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float y = UV.y * len;
	// a faint shimmer running toward the target; the beam itself holds steady
	float shim = 0.93 + 0.07 * sin(y * 0.12 - t * 38.0);
	float prof = core > 0.5 ? pow(f, 2.0) : pow(f, 1.8) * 0.55;
	vec3 c = mix(col, vec3(1.0), core * pow(f, 3.0));
	ALBEDO = c * prof * shim * k * (core > 0.5 ? 3.0 : 1.0);
}
"""

const FLARE_SH := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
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
	float a = atan(p.y, p.x);
	float glow = exp(-r * r * 9.0) * 1.6 + exp(-r * 3.2) * 0.35;
	// a few spikes that turn and flicker
	float spikes = pow(abs(cos(a * 3.0 + t * 7.0)), 40.0) * exp(-r * 2.2) * 0.9 + pow(abs(cos(a * 2.0 - t * 5.0)), 60.0) * exp(-r * 1.6) * 0.6;
	float e = (glow + spikes) * k * smoothstep(1.0, 0.7, r);
	ALBEDO = mix(col, vec3(1.0), clamp(exp(-r * r * 30.0), 0.0, 1.0)) * e;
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
	float star = pow(abs(cos(a * 2.0)), 90.0) * exp(-r * 3.0) * 0.8;
	float e = (hot + bloom + ring + star) * k * smoothstep(1.0, 0.75, r);
	ALBEDO = mix(col, vec3(1.0), clamp(hot * 0.5 + exp(-r * r * 18.0), 0.0, 1.0)) * e;
}
"""

const ARC_SH := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
void fragment() {
	float across = 1.0 - abs(UV.y * 2.0 - 1.0);
	ALBEDO = COLOR.rgb * pow(across, 1.5) * COLOR.a * 2.2;
}
"""

static var _sh := {}
var core: MeshInstance3D
var glow: MeshInstance3D
var core_m: ShaderMaterial
var glow_m: ShaderMaterial
var arcs: MeshInstance3D
var arc_mesh: ImmediateMesh
var muzzle: MeshInstance3D
var muzzle_m: ShaderMaterial
var tip_light: OmniLight3D
var flare_e: MeshInstance3D
var flare_em: ShaderMaterial
var hit_light: OmniLight3D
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
	core = _mi(_cone(0.35), core_m); glow = _mi(_cone(0.08), glow_m)
	arc_mesh = ImmediateMesh.new()
	var am := ShaderMaterial.new(); am.shader = _shader(ARC_SH)
	arcs = _mi(arc_mesh, am)
	arcs.extra_cull_margin = 16384.0   # rebuilt in its own frame every few frames; never culled by a stale box
	var q := QuadMesh.new(); q.size = Vector2(2, 2)
	muzzle_m = ShaderMaterial.new(); muzzle_m.shader = _shader(MUZZLE_SH)
	muzzle = _mi(q, muzzle_m); muzzle.extra_cull_margin = 4.0
	flare_em = ShaderMaterial.new(); flare_em.shader = _shader(FLARE_SH)
	flare_e = _mi(q, flare_em); flare_e.extra_cull_margin = 64.0
	tip_light = OmniLight3D.new(); tip_light.light_color = COL; tip_light.omni_range = 2.6; tip_light.omni_attenuation = 1.6
	tip_light.shadow_enabled = false; tip_light.light_cull_mask = 1 | 2   # the world and the gun itself
	add_child(tip_light)
	hit_light = OmniLight3D.new(); hit_light.light_color = COL; hit_light.omni_range = 40.0; hit_light.shadow_enabled = false
	add_child(hit_light)
	hide_beam()

func _cone(start: float) -> CylinderMesh:
	var cyl := CylinderMesh.new(); cyl.top_radius = 1.0; cyl.bottom_radius = start; cyl.height = 1.0
	cyl.radial_segments = 12; cyl.rings = 1; cyl.cap_top = false; cyl.cap_bottom = false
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
	for n in [core, glow, arcs, muzzle, flare_e]: n.visible = false
	hit_light.visible = false; tip_light.visible = false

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

## o: the emitter, e: where the beam ends (on the hull when hit), cam: the viewer.
func show_beam(o: Vector3, e: Vector3, hit: bool, dt: float, cam: Vector3) -> void:
	t += dt
	on_k = minf(1.0, on_k + dt * 6.0)
	var flash := 1.0 + (1.0 - on_k) * 1.5   # the first instant is brightest
	var L := o.distance_to(e)
	if L < 0.1: return
	var dir := (e - o) / L
	var up := Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT
	var basis := Basis.looking_at(dir, up) * Basis(Vector3.RIGHT, -PI / 2)   # the cylinder's +Y along the beam
	var mid := (o + e) * 0.5
	var hum := 1.0 + 0.03 * sin(t * 90.0)   # steady: a faint hum, not a random wobble
	var rc := 0.04 * (1.0 + L / 200.0)
	var rg := 0.12 * (1.0 + L / 110.0)
	core.global_transform = Transform3D(basis.scaled_local(Vector3(rc, L, rc)), mid)
	glow.global_transform = Transform3D(basis.scaled_local(Vector3(rg, L, rg)), mid)
	for m in [core_m, glow_m]:
		m.set_shader_parameter("t", t); m.set_shader_parameter("len", L); m.set_shader_parameter("k", flash * hum)
	core.visible = true; glow.visible = true
	# the muzzle: a glow just in front of the emitter dish (o is its core, set back inside the dish), seen from behind
	# as a bright rim round the barrel end, and a light that plays over the metal
	muzzle.global_position = o + dir * 0.05
	muzzle.scale = Vector3.ONE * MUZZLE_R * (0.9 + 0.25 * flash) * hum
	muzzle_m.set_shader_parameter("t", t); muzzle_m.set_shader_parameter("k", 1.1 * hum)
	muzzle.visible = true
	tip_light.global_position = o + dir * 0.06
	tip_light.light_energy = TIP_LIGHT * flash * hum
	tip_light.visible = true
	flare_e.visible = hit; hit_light.visible = hit
	if hit:
		var de := cam.distance_to(e)
		flare_e.global_position = e - dir * 0.5
		flare_e.scale = Vector3.ONE * maxf(2.5, de * 0.035) * _rng.randf_range(0.8, 1.25)
		flare_em.set_shader_parameter("t", t); flare_em.set_shader_parameter("k", 1.2)
		hit_light.global_position = e - dir * 3.0
		hit_light.light_energy = _rng.randf_range(4.0, 7.0)
	# the filaments are drawn in the beam's own frame and carried with it, so a fast turn doesn't leave them hanging
	var side := dir.cross(up).normalized()
	var fr := Transform3D(Basis(side, dir.cross(side).normalized(), dir), o)
	arcs.global_transform = fr
	arc_t -= dt
	if arc_t <= 0.0:
		arc_t = ARC_DT
		_arcs(L, hit, fr.affine_inverse() * cam, fr.affine_inverse() * e)
	arcs.visible = true

## Electric detail, kept subtle: ARCS hair-thin filaments twisting close round the beam for its first stretch, and
## one at the impact. Built in the beam's frame: the emitter at the origin, the beam along +Z.
func _arcs(L: float, hit: bool, cam: Vector3, e: Vector3) -> void:
	arc_mesh.clear_surfaces()
	arc_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var side := Vector3.RIGHT; var up2 := Vector3.UP
	for a in ARCS + (1 if hit else 0):
		var at_hit := a >= ARCS
		var span := minf(L * 0.4, _rng.randf_range(14.0, 30.0)) if not at_hit else minf(L * 0.3, cam.distance_to(e) * 0.05)
		var s0 := _rng.randf_range(0.8, 1.6) if not at_hit else L - span
		var amp := (ARC_AMP if not at_hit else span * 0.08) * _rng.randf_range(0.6, 1.2)
		var ph := _rng.randf() * TAU
		var turns := _rng.randf_range(2.0, 4.0)
		var pts: Array[Vector3] = []
		for i in ARC_SEG + 1:
			var f := float(i) / ARC_SEG
			var env := sin(f * PI)   # pinned to the beam at both ends
			var ang := ph + f * turns * TAU
			var r := amp * env * _rng.randf_range(0.7, 1.2)
			pts.append(Vector3.BACK * (s0 + span * f) + (side * cos(ang) + up2 * sin(ang)) * r)
		var w := 0.004 if not at_hit else span * 0.005
		_ribbon(pts, w, Color(0.7, 0.92, 1.0, _rng.randf_range(0.22, 0.4)), cam)
	arc_mesh.surface_end()

func _ribbon(pts: Array[Vector3], w: float, c: Color, cam: Vector3) -> void:
	for i in pts.size() - 1:
		var a := pts[i]; var b := pts[i + 1]
		var sa := (b - a).cross(cam - a).normalized() * w * (1.0 + cam.distance_to(a) * 0.004)
		var p0 := a - sa; var p1 := a + sa; var p2 := b + sa; var p3 := b - sa
		for v in [[p0, 0.0], [p1, 1.0], [p2, 1.0], [p0, 0.0], [p2, 1.0], [p3, 0.0]]:
			arc_mesh.surface_set_color(c)
			arc_mesh.surface_set_uv(Vector2(0, v[1]))
			arc_mesh.surface_add_vertex(v[0])
