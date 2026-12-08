class_name ShockFront extends Node3D
## The craft's first impact sends a pressure wave out at the speed of sound (Raybon, Dec 8: "the rush of air from the
## crash"). You see it coming: a white condensation flash balloons off the impact for half a second, then a low wall
## of dust and haze runs out across the ground at 343 m/s, thinning as it spreads, and reaches the player exactly when
## mission._blast_tick throws them (d / 343 s). Frees itself once it has run out to MAX_R.

const SPEED := 343.0
const MAX_R := 1500.0

const WALL_SH := """shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 col = vec3(0.7, 0.6, 0.45);
uniform float a = 1.0;
uniform float t = 0.0;
uniform float r = 10.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1.0, 0.0)), f.x), mix(h(i + vec2(0.0, 1.0)), h(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	float u = UV.x * 6.2832 * r * 0.08;   // around the ring, in ~12 m cells whatever its size
	float y = UV.y;                       // 0 at the ground, 1 at the top of the wall
	float billow = n(vec2(u, y * 3.0 - t * 1.5)) * 0.6 + n(vec2(u * 2.7, y * 6.0 + t)) * 0.4;
	float top = 1.0 - smoothstep(0.3 + 0.35 * billow, 1.0, y);   // dense low down, a ragged top edge
	float f = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	ALBEDO = col * (0.9 + 0.35 * billow) * mix(0.72, 1.05, y);   // shadowed at the foot, lit at the top
	ALPHA = clamp(top * (0.5 + 0.5 * billow) * a * 1.5 * (0.5 + 0.5 * f), 0.0, 0.92);
}
"""

const DOME_SH := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float a = 1.0;
uniform vec3 col = vec3(1.0);
void fragment() {
	float f = 1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	ALBEDO = col * pow(f, 2.0) * smoothstep(1.0, 0.85, f) * a;   // a soft rim, no hard silhouette
}
"""

static var _sh := {}
var t := 0.0
var wall: MeshInstance3D
var wall_m: ShaderMaterial
var ring: ImmediateMesh
const SEG := 120
var dome: MeshInstance3D
var dome_m: ShaderMaterial
var a0 := 1.0

static func _shader(code: String) -> Shader:
	if not _sh.has(code):
		var s := Shader.new(); s.code = code; _sh[code] = s
	return _sh[code]

## p: impact point on the ground; pw: impact strength; flash: species flash colour.
static func spawn(parent: Node3D, p: Vector3, pw: float, flash: Color) -> ShockFront:
	var s := ShockFront.new()
	parent.add_child(s)
	s.global_position = p
	s._build(pw, flash)
	return s

func _build(pw: float, flash: Color) -> void:
	a0 = clampf(0.55 + pw * 0.35, 0.4, 1.0)
	ring = ImmediateMesh.new()
	wall_m = ShaderMaterial.new(); wall_m.shader = _shader(WALL_SH)
	var d: Color = CrashImpact.dust_col()
	wall_m.set_shader_parameter("col", Vector3(lerpf(d.r, 1.0, 0.15), lerpf(d.g, 1.0, 0.15), lerpf(d.b, 1.0, 0.15)))   # dust with a little condensation haze in it
	wall = MeshInstance3D.new(); wall.mesh = ring; wall.material_override = wall_m
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; wall.extra_cull_margin = 4096.0
	add_child(wall)
	var sph := SphereMesh.new(); sph.radius = 1.0; sph.height = 2.0; sph.is_hemisphere = true; sph.radial_segments = 48; sph.rings = 16
	dome_m = ShaderMaterial.new(); dome_m.shader = _shader(DOME_SH)
	dome_m.set_shader_parameter("col", Vector3(lerpf(flash.r, 1.0, 0.6), lerpf(flash.g, 1.0, 0.6), lerpf(flash.b, 1.0, 0.6)))
	dome = MeshInstance3D.new(); dome.mesh = sph; dome.material_override = dome_m
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; dome.extra_cull_margin = 4096.0
	add_child(dome)
	_tick(0.0)

## The wall follows the ground it is running over: each of SEG columns starts 1.5 m under the terrain there.
func _ring(r: float, hgt: float) -> void:
	ring.clear_surfaces()
	ring.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var o := global_position
	var pts: Array[Vector3] = []
	for i in SEG + 1:
		var a := TAU * i / SEG
		var x := cos(a) * r; var z := sin(a) * r
		pts.append(Vector3(x, Core.height_at(o.x + x, o.z + z) - o.y - 1.5, z))
	for i in SEG:
		var u0 := float(i) / SEG; var u1 := float(i + 1) / SEG
		var b0 := pts[i]; var b1 := pts[i + 1]
		var t0 := b0 + Vector3(0, hgt, 0); var t1 := b1 + Vector3(0, hgt, 0)
		var nrm := Vector3(b0.x + b1.x, 0, b0.z + b1.z).normalized()
		for v in [[b0, u0, 0.0], [t0, u0, 1.0], [t1, u1, 1.0], [b0, u0, 0.0], [t1, u1, 1.0], [b1, u1, 0.0]]:
			ring.surface_set_normal(nrm); ring.surface_set_uv(Vector2(v[1], v[2])); ring.surface_add_vertex(v[0])
	ring.surface_end()

func _process(dt: float) -> void:
	_tick(dt)

func _tick(dt: float) -> void:
	t += dt
	var r := maxf(2.0, SPEED * t)
	var hgt := 8.0 + r * 0.045
	_ring(r, hgt)
	var a := a0 * clampf(1.15 - r / 1100.0, 0.0, 1.0) * clampf(t / 0.12, 0.0, 1.0)
	wall_m.set_shader_parameter("a", a)
	wall_m.set_shader_parameter("t", t)
	wall_m.set_shader_parameter("r", r)
	# the condensation flash: out fast, gone in half a second
	var dr := 30.0 + 260.0 * (1.0 - exp(-t / 0.18))
	dome.scale = Vector3(dr, dr * 0.7, dr)
	dome_m.set_shader_parameter("a", 0.6 * a0 * exp(-t / 0.16))
	dome.visible = t < 0.9
	if r > MAX_R: queue_free()
