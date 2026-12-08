class_name DewBeam
extends Node3D
## The DEW-7's beam, drawn as an electric laser (Raybon, Dec 8: "more electric and laser-like"):
##  - a white-hot core and a wide cyan glow, both cylinders whose shader brightens where they face the camera, with
##    bright pulses racing down the beam toward the target and a fast segment flicker;
##  - forked lightning arcs that crawl around the beam near the emitter and the impact, re-drawn every ARC_DT seconds
##    as camera-facing ribbons;
##  - a flare where it leaves the emitter, a flare and a light where it hits the hull.
## player.gd calls show_beam(o, e, hit, dt) each frame the trigger is down, and hide_beam() otherwise.

const COL := Color(0.45, 0.85, 1.0)
const ARCS := 4
const ARC_SEG := 18
const ARC_DT := 0.045

const BEAM_SH := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 col = vec3(0.45, 0.85, 1.0);
uniform float t = 0.0;
uniform float len = 100.0;
uniform float k = 1.0;
uniform float core = 1.0;
void fragment() {
	float f = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float y = UV.y * len;
	// pulses racing toward the target, and a fast flicker in short segments
	float pulse = 0.62 + 0.38 * pow(0.5 + 0.5 * sin(y * 0.22 - t * 70.0), 6.0);
	float seg = fract(sin(floor(y * 1.5 - t * 45.0) * 12.9898) * 43758.5453);
	float prof = core > 0.5 ? pow(f, 2.5) : pow(f, 1.6) * 0.8;
	vec3 c = mix(col, vec3(1.0), core * pow(f, 6.0));
	ALBEDO = c * prof * (0.72 + 0.28 * seg) * pulse * k * (core > 0.5 ? 2.6 : 1.0);
}
"""

const FLARE_SH := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled;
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

const ARC_SH := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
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
var flare_o: MeshInstance3D
var flare_e: MeshInstance3D
var flare_om: ShaderMaterial
var flare_em: ShaderMaterial
var hit_light: OmniLight3D
var t := 0.0
var arc_t := 0.0
var on_k := 0.0   # 0..1, ramps up when the trigger goes down so the beam snaps on with a flash
var _rng := RandomNumberGenerator.new()

static func _shader(code: String) -> Shader:
	if not _sh.has(code):
		var s := Shader.new(); s.code = code; _sh[code] = s
	return _sh[code]

func _ready() -> void:
	_rng.randomize()
	# a long thin cone, open at both ends: narrow at the emitter (-Y end), full width out along the beam
	var cyl := CylinderMesh.new(); cyl.top_radius = 1.0; cyl.bottom_radius = 0.1; cyl.height = 1.0; cyl.radial_segments = 10; cyl.rings = 1
	cyl.cap_top = false; cyl.cap_bottom = false
	core_m = ShaderMaterial.new(); core_m.shader = _shader(BEAM_SH); core_m.set_shader_parameter("core", 1.0)
	glow_m = ShaderMaterial.new(); glow_m.shader = _shader(BEAM_SH); glow_m.set_shader_parameter("core", 0.0)
	core = _mi(cyl, core_m); glow = _mi(cyl, glow_m)
	arc_mesh = ImmediateMesh.new()
	var am := ShaderMaterial.new(); am.shader = _shader(ARC_SH)
	arcs = _mi(arc_mesh, am)
	arcs.extra_cull_margin = 16384.0   # rebuilt in world space every few frames; never culled by a stale box
	var q := QuadMesh.new(); q.size = Vector2(2, 2)
	flare_om = ShaderMaterial.new(); flare_om.shader = _shader(FLARE_SH)
	flare_em = ShaderMaterial.new(); flare_em.shader = _shader(FLARE_SH)
	flare_o = _mi(q, flare_om); flare_e = _mi(q, flare_em)
	flare_o.extra_cull_margin = 64.0; flare_e.extra_cull_margin = 64.0
	hit_light = OmniLight3D.new(); hit_light.light_color = COL; hit_light.omni_range = 40.0; hit_light.shadow_enabled = false
	add_child(hit_light)
	hide_beam()

func _mi(m: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.mesh = m; mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi); return mi

func hide_beam() -> void:
	on_k = 0.0
	for n in [core, glow, arcs, flare_o, flare_e]: n.visible = false
	hit_light.visible = false

## o: the emitter, e: where the beam ends (on the hull when hit), cam: the viewer.
func show_beam(o: Vector3, e: Vector3, hit: bool, dt: float, cam: Vector3) -> void:
	t += dt
	on_k = minf(1.0, on_k + dt * 6.0)
	var flash := 1.0 + (1.0 - on_k) * 2.5   # the first instant is brightest
	var L := o.distance_to(e)
	if L < 0.1: return
	var dir := (e - o) / L
	var up := Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT
	var basis := Basis.looking_at(dir, up) * Basis(Vector3.RIGHT, -PI / 2)   # the cylinder's +Y along the beam
	var mid := (o + e) * 0.5
	var flick := _rng.randf_range(0.85, 1.15)
	var rc := 0.028 * (1.0 + L / 220.0) * flick
	var rg := 0.16 * (1.0 + L / 110.0) * flick
	core.global_transform = Transform3D(basis.scaled_local(Vector3(rc, L, rc)), mid)
	glow.global_transform = Transform3D(basis.scaled_local(Vector3(rg, L, rg)), mid)
	for m in [core_m, glow_m]:
		m.set_shader_parameter("t", t); m.set_shader_parameter("len", L); m.set_shader_parameter("k", flash * flick)
	core.visible = true; glow.visible = true
	# flares: always at the emitter, on the hull only when it bites
	flare_o.global_position = o + dir * 0.05
	flare_o.scale = Vector3.ONE * 0.05 * flick * flash
	flare_om.set_shader_parameter("t", t); flare_om.set_shader_parameter("k", 0.9)
	flare_o.visible = true
	flare_e.visible = hit; hit_light.visible = hit
	if hit:
		var de := cam.distance_to(e)
		flare_e.global_position = e - dir * 0.5
		flare_e.scale = Vector3.ONE * maxf(2.5, de * 0.035) * _rng.randf_range(0.8, 1.25)
		flare_em.set_shader_parameter("t", t); flare_em.set_shader_parameter("k", 1.2)
		hit_light.global_position = e - dir * 3.0
		hit_light.light_energy = _rng.randf_range(4.0, 7.0)
	# the arcs are drawn in the beam's own frame and carried with it, so a fast turn doesn't leave them hanging in the air
	var side := dir.cross(Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT).normalized()
	var fr := Transform3D(Basis(side, dir.cross(side).normalized(), dir), o)
	arcs.global_transform = fr
	arc_t -= dt
	if arc_t <= 0.0:
		arc_t = ARC_DT
		_arcs(L, hit, fr.affine_inverse() * cam, fr.affine_inverse() * e)
	arcs.visible = true

## Forked lightning: ARCS jagged ribbons hugging the beam, most near the emitter, some at the impact.
## Built in the beam's frame: the emitter at the origin, the beam along +Z; cam and e are given in that frame.
func _arcs(L: float, hit: bool, cam: Vector3, e: Vector3) -> void:
	arc_mesh.clear_surfaces()
	arc_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var o := Vector3.ZERO; var dir := Vector3.BACK; var side := Vector3.RIGHT; var up2 := Vector3.UP
	for a in ARCS:
		var at_hit := hit and a >= ARCS - 1
		var span := minf(L * 0.5, _rng.randf_range(6.0, 18.0)) if not at_hit else minf(L * 0.3, cam.distance_to(e) * 0.06)
		var s0 := 0.3 if not at_hit else L - span
		var amp := (0.25 if not at_hit else span * 0.12) * _rng.randf_range(0.6, 1.4)
		var ph := _rng.randf() * TAU
		var pts: Array[Vector3] = []
		for i in ARC_SEG + 1:
			var f := float(i) / ARC_SEG
			var along := s0 + span * f
			var env := sin(f * PI)   # pinned to the beam at both ends
			var ang := ph + f * _rng.randf_range(3.0, 7.0)
			var r := amp * env * _rng.randf_range(0.5, 1.3)
			pts.append(o + dir * along + (side * cos(ang) + up2 * sin(ang)) * r)
		var w := (0.018 if not at_hit else span * 0.008)
		var c := Color(0.75, 0.92, 1.0, _rng.randf_range(0.6, 1.0))
		_ribbon(pts, w, c, cam)
		# a short fork off the middle
		if _rng.randf() < 0.6:
			var k := _rng.randi_range(4, ARC_SEG - 6)
			var fk: Array[Vector3] = [pts[k]]
			for j in 5: fk.append(fk[-1] + dir * span * 0.04 + (side * _rng.randf_range(-1, 1) + up2 * _rng.randf_range(-1, 1)) * amp * 0.5)
			_ribbon(fk, w * 0.7, Color(c, c.a * 0.7), cam)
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
