class_name MuzzleFlash
extends Node3D
## The muzzle flash on the player's guns: a ragged star facing down the barrel, flame tongues along it, a hot core,
## and a few sparks; picked at random from several drawn variants each shot and gone after two or three frames.
## Replaces a single quad whose soft texture showed as a plain square (alpha-hash cut-out drawn solid).

const LIFE := 0.05          # seconds a flash stays up (the browser game's 0.045)
const STARS := 4            # front-on star variants
const TONGUES := 8          # side flame variants

const SHADER := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D sheet : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 cell = vec4(0.0, 0.0, 1.0, 1.0);      // corner and size on the sheet
uniform float gain = 1.0;
void fragment() {
	// it covers what is behind it as well as shining: added on top of bright sand or snow it was only a white smear
	vec3 c = texture(sheet, cell.xy + UV * cell.zw).rgb;
	float a = max(c.r, max(c.g, c.b));
	ALBEDO = c / max(a, 0.02) * (0.7 + 1.5 * a) * gain;
	ALPHA = smoothstep(0.0, 0.75, a);
}
"""
static var _sh: Shader
static var _star_m: Array = []
static var _tongue_m: Array = []

var t := 0.0
var star: MeshInstance3D
var core: MeshInstance3D
var sides: Array = []       # two crossed planes along the barrel
var sparks: Array = []
var wisp: CPUParticles3D    # the smoke that curls off the muzzle after a shot

## Every flash shares these: the variants are cells of one baked sheet (tools/gen_fx.py). Drawing them pixel by pixel
## in script took a good part of a second at the start of each sortie on a phone.
static func _mats() -> void:
	if not _star_m.is_empty(): return
	_sh = Shader.new(); _sh.code = SHADER
	for i in STARS: _star_m.append(_mat(Vector4(i * 0.25, 0.0, 0.25, 0.5)))
	for i in TONGUES: _tongue_m.append(_mat(Vector4((i % 4) * 0.25, 0.5 + (i / 4) * 0.25, 0.25, 0.25)))

static func _mat(cell: Vector4) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _sh
	m.set_shader_parameter("sheet", load("res://textures/fx_muzzle.png"))
	m.set_shader_parameter("cell", cell)
	return m

func _ready() -> void:
	_mats()
	# front star: in the plane across the barrel (the barrel runs along -z), seen nearly face-on from behind the gun
	var q := QuadMesh.new(); q.size = Vector2(0.3, 0.3)
	star = _part(q, _star_m[0])
	core = _part(PFX.card(PFX.glow()), null)
	# two flame tongues lying along the barrel, crossed
	var qt := QuadMesh.new(); qt.size = Vector2(0.36, 0.13)
	for i in 2:
		var s := _part(qt, _tongue_m[0])
		s.basis = Basis(Vector3.FORWARD, PI / 2 * i) * Basis(Vector3.UP, PI / 2)
		s.position = Vector3(0, 0, -0.17)
		sides.append(s)
	# sparks: thin bright streaks thrown forward and out
	for i in 5: sparks.append(_part(PFX.card(PFX.spark(16.0), true), null))
	wisp = CPUParticles3D.new(); add_child(wisp)
	PFX.dress(wisp, PFX.smoke())
	wisp.layers = 2; wisp.emitting = false
	wisp.amount = 12; wisp.lifetime = 0.9; wisp.lifetime_randomness = 0.4; wisp.local_coords = false
	wisp.direction = Vector3(0, 0.35, -1); wisp.spread = 14
	wisp.initial_velocity_min = 0.3; wisp.initial_velocity_max = 1.6; wisp.damping_min = 1.5; wisp.damping_max = 3.0
	wisp.gravity = Vector3(0, 0.35, 0)
	wisp.scale_amount_min = 0.05; wisp.scale_amount_max = 0.1; wisp.scale_amount_curve = CrashImpact._grow(1.0, 4.0)
	star.visible = false; core.visible = false
	_show(false)

func _show(on: bool) -> void:
	star.visible = on; core.visible = on
	for s in sides: s.visible = on
	if not on: for s in sparks: s.visible = false

func _part(mesh: Mesh, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if m: mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = 2
	add_child(mi)
	return mi

## A new flash: size is the gun's (rifle 1, marksman rifle 0.55 by the browser game's MUZZLE table; pistol 0.7).
func fire(size: float) -> void:
	t = LIFE
	visible = true
	_show(true)
	star.material_override = _star_m[randi() % STARS]
	star.rotation.z = randf() * TAU
	star.scale = Vector3.ONE * randf_range(0.8, 1.2)
	core.scale = Vector3.ONE * randf_range(0.3, 0.42)
	for i in sides.size():
		var s: MeshInstance3D = sides[i]
		s.material_override = _tongue_m[randi() % TONGUES]
		var ln := randf_range(0.75, 1.25)
		s.basis = Basis(Vector3.FORWARD, PI / 2 * i + randf_range(-0.3, 0.3)) * Basis(Vector3.UP, PI / 2) * Basis.from_scale(Vector3(ln, randf_range(0.8, 1.2), 1.0))
		s.position.z = -0.17 * ln
	for sp: MeshInstance3D in sparks:
		var dir := Vector3(randf_range(-1, 1), randf_range(-1, 1), -randf_range(1.5, 3.0)).normalized()
		sp.basis = Basis(Quaternion(Vector3.UP, dir)) * Basis.from_scale(Vector3.ONE * randf_range(0.002, 0.004))
		sp.position = dir * randf_range(0.1, 0.32)
		sp.visible = randf() < 0.6
	scale = Vector3.ONE * size
	var g := 0.62 * CrashImpact.smoke_light()
	wisp.color_ramp = _wisp_ramp(g)
	wisp.emitting = true

static var _ramps := {}
static func _wisp_ramp(g: float) -> Gradient:
	var k := snappedf(g, 0.05)
	if not _ramps.has(k): _ramps[k] = CrashImpact._ramp([Color(k, k, k, 0.0), Color(k, k, k, 0.2), Color(k, k, k, 0.0)], 0.2)
	return _ramps[k]

func tick(dt: float) -> void:
	if t <= -1.2: return
	t -= dt
	if t <= 0.0:
		_show(false)
		wisp.emitting = false      # what is already in the air drifts off
	if t <= -1.2: visible = false
