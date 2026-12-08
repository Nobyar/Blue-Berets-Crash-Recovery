class_name DewHit
extends Node3D
## Where the DEW-7 bites the craft (Raybon, Dec 8: the strike drew as "a blocky square around the craft"; give it a
## more detailed effect). Everything sits on the hull itself, at the point the beam meets the skin (craft.skin_ray):
##  - a burn spot lying on the skin: white-hot centre, cyan-white ring, molten orange edge with a crackled rim, that
##    widens the longer the beam is held there;
##  - a small, tight glare facing the camera (it was a quad up to 0.035 x the distance wide, as big as the craft);
##  - current crawling over the skin: jagged arcs that run out from the spot, hugging the hull;
##  - a spray of sparks thrown off the skin that fall away under gravity, and thin dark smoke boiling off;
##  - a flickering cyan light on the hull.
## The particles use PFX materials (the stock particle billboard loses particle scale in GL Compatibility), and the
## drawn parts have fog off (fog added over an additive quad is what drew the square).
## DewBeam calls strike(p, n, cam, dt) each frame the beam is on the craft and stop() when it isn't.

const COL := Color(0.45, 0.85, 1.0)
const CRAWL := 4            # arcs crawling over the skin
const CRAWL_SEG := 10
const CRAWL_DT := 0.05
const SPOT_R := 0.1         # burn spot radius when the beam first bites, x the craft's radius (about 2 m)
const SPOT_GROW := 1.4      # ... and how much wider it gets over SPOT_FULL seconds of holding on
const SPOT_FULL := 3.0

## The burn on the skin: a disc lying on the hull (depth-tested, so the craft's curve and fittings hide what's behind).
const SPOT_SH := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float t = 0.0;
uniform float k = 1.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	// a ragged, boiling edge
	float rag = 0.78 + 0.22 * n2(vec2(a * 3.0, t * 6.0)) + 0.08 * n2(p * 9.0 + t * 3.0);
	float q = r / rag;
	float hot = exp(-q * q * 26.0) * 2.2;
	float ring = exp(-pow((q - 0.32) * 7.0, 2.0)) * 0.9;
	float molten = smoothstep(1.0, 0.45, q) * (0.35 + 0.65 * n2(p * 6.0 - t * 2.0));
	// fine cracks glowing through round the rim
	float cr = smoothstep(0.86, 0.98, n2(vec2(a * 14.0, q * 5.0 - t * 1.5))) * smoothstep(1.15, 0.6, q) * smoothstep(0.25, 0.5, q);
	vec3 c = vec3(1.0) * hot + vec3(0.6, 0.9, 1.0) * ring + vec3(1.0, 0.42, 0.1) * molten * 0.75 + vec3(1.0, 0.75, 0.35) * cr * 1.2;
	ALBEDO = c * k * smoothstep(1.0, 0.85, r);
}
"""

## The glare at the point of contact: camera-facing, small and tight, with two thin streaks.
const GLARE_SH := """shader_type spatial;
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
	float core = exp(-r * r * 40.0) * 2.0 + exp(-r * r * 9.0) * 0.5;
	float streak = exp(-abs(p.y) * 60.0) * exp(-abs(p.x) * 2.5) * 0.7 + exp(-abs(p.x) * 70.0) * exp(-abs(p.y) * 4.0) * 0.35;
	float e = (core + streak) * k * smoothstep(1.0, 0.8, r);
	ALBEDO = mix(col, vec3(1.0), clamp(exp(-r * r * 25.0), 0.0, 1.0)) * e;
}
"""

const ARC_SH := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
void fragment() {
	float across = 1.0 - abs(UV.y * 2.0 - 1.0);
	ALBEDO = COLOR.rgb * pow(across, 1.5) * COLOR.a * 2.4;
}
"""

static var _sh := {}
static var _spark_tex: Texture2D
var spot: MeshInstance3D
var spot_m: ShaderMaterial
var glare: MeshInstance3D
var glare_m: ShaderMaterial
var crawl: MeshInstance3D
var crawl_mesh: ImmediateMesh
var sparks: CPUParticles3D
var smoke: CPUParticles3D
var light: OmniLight3D
var t := 0.0
var dwell := 0.0           # seconds the beam has been held on the hull
var crawl_t := 0.0
var _rng := RandomNumberGenerator.new()

static func _shader(code: String) -> Shader:
	if not _sh.has(code):
		var s := Shader.new(); s.code = code; _sh[code] = s
	return _sh[code]

## A small round hot dot for the sparks.
static func _spark() -> Texture2D:
	if _spark_tex: return _spark_tex
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1)); g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.35, Color(1, 1, 1, 0.8))
	var tx := GradientTexture2D.new(); tx.gradient = g; tx.width = 32; tx.height = 32
	tx.fill = GradientTexture2D.FILL_RADIAL; tx.fill_from = Vector2(0.5, 0.5); tx.fill_to = Vector2(1.0, 0.5)
	_spark_tex = tx
	return tx

func _ready() -> void:
	_rng.randomize()
	var q := QuadMesh.new(); q.size = Vector2(2, 2)
	spot_m = ShaderMaterial.new(); spot_m.shader = _shader(SPOT_SH)
	spot = _mi(q, spot_m); spot.extra_cull_margin = 16.0
	glare_m = ShaderMaterial.new(); glare_m.shader = _shader(GLARE_SH)
	glare = _mi(q, glare_m); glare.extra_cull_margin = 64.0
	crawl_mesh = ImmediateMesh.new()
	var am := ShaderMaterial.new(); am.shader = _shader(ARC_SH)
	crawl = _mi(crawl_mesh, am); crawl.extra_cull_margin = 64.0
	sparks = _particles(140, 0.8, PFX.mat(_spark(), true))
	sparks.direction = Vector3.UP; sparks.spread = 60.0
	sparks.initial_velocity_min = 8.0; sparks.initial_velocity_max = 28.0
	sparks.gravity = Vector3(0, -14.0, 0); sparks.damping_min = 2.0; sparks.damping_max = 6.0
	sparks.lifetime_randomness = 0.5
	sparks.scale_amount_curve = _curve(1.0, 0.3)
	var sg := Gradient.new()
	sg.set_color(0, Color(1.0, 1.0, 0.95, 1.0)); sg.set_color(1, Color(0.8, 0.15, 0.02, 0.0))
	sg.add_point(0.25, Color(0.75, 0.95, 1.0, 1.0)); sg.add_point(0.55, Color(1.0, 0.7, 0.3, 0.9))
	sparks.color_ramp = sg
	smoke = _particles(18, 2.6, PFX.puff(false))
	smoke.direction = Vector3.UP; smoke.spread = 25.0
	smoke.initial_velocity_min = 1.5; smoke.initial_velocity_max = 4.0
	smoke.gravity = Vector3(0, 2.0, 0); smoke.damping_min = 0.5; smoke.damping_max = 1.0
	smoke.lifetime_randomness = 0.3
	smoke.scale_amount_curve = _curve(0.5, 1.8)
	var mg := Gradient.new()
	mg.set_color(0, Color(0.16, 0.17, 0.19, 0.0)); mg.set_color(1, Color(0.22, 0.22, 0.24, 0.0))
	mg.add_point(0.2, Color(0.14, 0.15, 0.17, 0.42))
	smoke.color_ramp = mg
	light = OmniLight3D.new(); light.light_color = COL; light.omni_range = 30.0; light.shadow_enabled = false
	add_child(light)
	stop()

func _mi(m: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); mi.mesh = m; mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi); return mi

func _particles(n: int, life: float, mat: Material) -> CPUParticles3D:
	var c := CPUParticles3D.new()
	add_child(c)
	c.amount = n; c.lifetime = life; c.local_coords = false; c.emitting = false
	var q := QuadMesh.new(); q.material = mat; c.mesh = q
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return c

static func _curve(a: float, b: float) -> Curve:
	var cv := Curve.new(); cv.max_value = maxf(a, b)
	cv.add_point(Vector2(0, a)); cv.add_point(Vector2(1, b))
	return cv

func stop() -> void:
	dwell = 0.0
	for n in [spot, glare, crawl]: n.visible = false
	light.visible = false
	sparks.emitting = false; smoke.emitting = false   # what's already in the air finishes its flight

## p: where the beam meets the skin, n: the skin's outward normal there, dir: the beam's direction, cam: the viewer,
## R: the craft's radius (the burn and the current crawling round it scale with the craft).
func strike(p: Vector3, n: Vector3, dir: Vector3, cam: Vector3, dt: float, R: float) -> void:
	t += dt
	dwell += dt
	var de := cam.distance_to(p)
	var grow := 1.0 + SPOT_GROW * minf(1.0, dwell / SPOT_FULL)
	# the burn lies on the skin, lifted a little so the hull's curve doesn't swallow it
	var up := Vector3.UP if absf(n.y) < 0.95 else Vector3.RIGHT
	var bx := up.cross(n).normalized()
	var spot_r := SPOT_R * R * grow * _rng.randf_range(0.95, 1.05)
	spot.global_transform = Transform3D(Basis(bx, n.cross(bx), n).scaled_local(Vector3(spot_r, spot_r, 1.0)), p + n * 0.2)
	spot_m.set_shader_parameter("t", t); spot_m.set_shader_parameter("k", 1.0 + 0.15 * sin(t * 53.0))
	spot.visible = true
	# a tight glare, a few metres wide up close and never more than a small fraction of the view
	glare.global_position = p + n * 0.6 - dir * 0.6
	glare.scale = Vector3.ONE * clampf(de * 0.008, 1.2, 9.0) * _rng.randf_range(0.85, 1.1)
	glare_m.set_shader_parameter("t", t); glare_m.set_shader_parameter("k", 1.1)
	glare.visible = true
	# sparks and smoke thrown off the skin; their size keeps a few pixels at any range
	sparks.global_position = p + n * 0.3
	sparks.direction = n
	var ss := clampf(de * 0.0011, 0.06, 1.0)
	sparks.scale_amount_min = ss * 0.5; sparks.scale_amount_max = ss
	sparks.emitting = true
	smoke.global_position = p + n * 0.8
	smoke.direction = (n + Vector3.UP).normalized()
	smoke.scale_amount_min = 2.0; smoke.scale_amount_max = 4.0 + minf(4.0, dwell * 1.5)
	smoke.emitting = dwell > 0.25
	light.global_position = p + n * 3.0
	light.light_energy = _rng.randf_range(4.0, 7.0)
	light.visible = true
	crawl_t -= dt
	if crawl_t <= 0.0:
		crawl_t = CRAWL_DT
		_crawl(p, n, bx, n.cross(bx), spot_r, cam)
	crawl.visible = true

## Arcs running out over the skin from the burn: jagged, forking once, lying in the hull's tangent plane and lifted
## a little off it. The hull curves away, so an arc that reaches further is lifted more.
func _crawl(p: Vector3, n: Vector3, u: Vector3, v: Vector3, r0: float, cam: Vector3) -> void:
	crawl_mesh.clear_surfaces()
	crawl_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for a in CRAWL:
		var ang := _rng.randf() * TAU
		var reach := r0 * _rng.randf_range(1.4, 2.6)
		var pts: Array[Vector3] = []
		var dir2 := u * cos(ang) + v * sin(ang)
		var side2 := n.cross(dir2)
		var wander := 0.0
		for i in CRAWL_SEG + 1:
			var f := float(i) / CRAWL_SEG
			wander += _rng.randf_range(-0.35, 0.35)
			var d := r0 * 0.3 + (reach - r0 * 0.3) * f
			pts.append(p + dir2 * d + side2 * wander * r0 * 0.5 + n * (0.15 + 0.06 * d * d / maxf(r0, 0.5)))
		var w := 0.03 + cam.distance_to(p) * 0.0007
		var c := Color(0.6, 0.88, 1.0, _rng.randf_range(0.3, 0.6))
		_ribbon(pts, w, c, cam)
		if _rng.randf() < 0.5:
			var k := _rng.randi_range(3, CRAWL_SEG - 3)
			var fk: Array[Vector3] = [pts[k]]
			var fd := (dir2 + side2 * _rng.randf_range(-1.2, 1.2)).normalized()
			for j in 4: fk.append(fk[-1] + fd * reach * 0.12 + side2 * _rng.randf_range(-0.2, 0.2) * r0 + n * 0.03)
			_ribbon(fk, w * 0.7, Color(c, c.a * 0.7), cam)
	crawl_mesh.surface_end()

func _ribbon(pts: Array[Vector3], w: float, c: Color, cam: Vector3) -> void:
	for i in pts.size() - 1:
		var a := pts[i]; var b := pts[i + 1]
		var sa := (b - a).cross(cam - a).normalized() * w
		var p0 := a - sa; var p1 := a + sa; var p2 := b + sa; var p3 := b - sa
		for vv in [[p0, 0.0], [p1, 1.0], [p2, 1.0], [p0, 0.0], [p2, 1.0], [p3, 0.0]]:
			crawl_mesh.surface_set_color(c)
			crawl_mesh.surface_set_uv(Vector2(0, vv[1]))
			crawl_mesh.surface_add_vertex(vv[0])
