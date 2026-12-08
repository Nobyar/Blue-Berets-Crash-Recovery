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
float n(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	float u = UV.x * r * 0.08;   // around the ring, in ~12 m cells whatever its size
	float y = 1.0 - UV.y;        // 0 at the ground, 1 at the top of the wall
	float billow = n(vec2(u, y * 3.0 - t * 1.5)) * 0.6 + n(vec2(u * 2.7, y * 6.0 + t)) * 0.4;
	float top = smoothstep(0.35 + 0.45 * billow, 0.0, y);   // ragged top edge
	float f = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	ALBEDO = col * (0.85 + 0.3 * billow);
	ALPHA = clamp(top * (0.35 + 0.65 * billow) * a * (0.35 + 0.65 * f), 0.0, 1.0);
}
"""

const DOME_SH := """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float a = 1.0;
uniform vec3 col = vec3(1.0);
void fragment() {
	float f = 1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	ALBEDO = col * pow(f, 3.0) * a;
}
"""

static var _sh := {}
var t := 0.0
var wall: MeshInstance3D
var wall_m: ShaderMaterial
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
	var cyl := CylinderMesh.new(); cyl.top_radius = 1.0; cyl.bottom_radius = 1.0; cyl.height = 1.0
	cyl.radial_segments = 96; cyl.rings = 1; cyl.cap_top = false; cyl.cap_bottom = false
	wall_m = ShaderMaterial.new(); wall_m.shader = _shader(WALL_SH)
	var d: Color = CrashImpact.dust_col()
	wall_m.set_shader_parameter("col", Vector3(lerpf(d.r, 0.9, 0.25), lerpf(d.g, 0.9, 0.25), lerpf(d.b, 0.9, 0.25)))
	wall = MeshInstance3D.new(); wall.mesh = cyl; wall.material_override = wall_m
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; wall.extra_cull_margin = 4096.0
	add_child(wall)
	var sph := SphereMesh.new(); sph.radius = 1.0; sph.height = 2.0; sph.is_hemisphere = true; sph.radial_segments = 48; sph.rings = 16
	dome_m = ShaderMaterial.new(); dome_m.shader = _shader(DOME_SH)
	dome_m.set_shader_parameter("col", Vector3(lerpf(flash.r, 1.0, 0.6), lerpf(flash.g, 1.0, 0.6), lerpf(flash.b, 1.0, 0.6)))
	dome = MeshInstance3D.new(); dome.mesh = sph; dome.material_override = dome_m
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; dome.extra_cull_margin = 4096.0
	add_child(dome)
	_tick(0.0)

func _process(dt: float) -> void:
	_tick(dt)

func _tick(dt: float) -> void:
	t += dt
	var r := maxf(2.0, SPEED * t)
	var hgt := 5.0 + r * 0.028
	wall.scale = Vector3(r, hgt, r)
	wall.position = Vector3(0, hgt * 0.5 - 1.5, 0)   # sunk a little so it hugs uneven ground
	var a := a0 * clampf(1.15 - r / 1100.0, 0.0, 1.0) * clampf(t / 0.12, 0.0, 1.0)
	wall_m.set_shader_parameter("a", a)
	wall_m.set_shader_parameter("t", t)
	wall_m.set_shader_parameter("r", r)
	# the condensation flash: out fast, gone in half a second
	var dr := 30.0 + 260.0 * (1.0 - exp(-t / 0.18))
	dome.scale = Vector3(dr, dr * 0.7, dr)
	dome_m.set_shader_parameter("a", 1.4 * a0 * exp(-t / 0.16))
	dome.visible = t < 0.9
	if r > MAX_R: queue_free()
