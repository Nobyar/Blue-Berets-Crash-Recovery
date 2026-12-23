class_name Weather
extends MultiMeshInstance3D
## What the air carries round the player: falling and wind-driven snow, desert dust, jungle pollen by day and fireflies
## by night, and the sheets of snow or sand that run along the ground in a gust (drawn by terrain.gdshader). It follows
## the same gusts the player hears (Ambience.gust). One draw call: the grains live in a box that wraps round the camera
## and are moved by shaders/weather.gdshader, so nothing is stepped in script but the wind.

## box: metres the grains fill round the camera · n: grains on High (Settings.QUALITY.air scales it) · size: metres across ·
## fall: metres per second down · wind, gust: metres per second in still air and in a full gust · flut: metres a grain
## wanders · lit: its own colour (linear) · a: opacity · run: how strongly snow or sand runs over the ground in a gust,
## and in still air
const KINDS := {
	"desert": {"box": Vector3(26, 9, 26), "n": 420, "size": 0.011, "fall": 0.04, "wind": 0.5, "gust": 7.0, "flut": 0.35, "lit": Vector3(1.0, 0.86, 0.66), "a": 0.38, "run": [0.55, 0.04]},
	"antarctic": {"box": Vector3(24, 11, 24), "n": 1500, "size": 0.015, "fall": 0.55, "wind": 1.6, "gust": 13.0, "flut": 0.22, "lit": Vector3(1.0, 1.0, 1.0), "a": 0.85, "run": [0.7, 0.16]},
	"jungle": {"box": Vector3(24, 8, 24), "n": 420, "size": 0.012, "fall": 0.03, "wind": 0.18, "gust": 1.6, "flut": 0.6, "lit": Vector3(1.0, 0.95, 0.62), "a": 0.5, "run": [0.0, 0.0]},
	"tundra": {"box": Vector3(24, 12, 24), "n": 1300, "size": 0.021, "fall": 0.95, "wind": 0.7, "gust": 7.0, "flut": 0.45, "lit": Vector3(1.0, 1.0, 1.0), "a": 0.9, "run": [0.6, 0.06]},
}
const WIND := Vector2(0.8, 0.6)   # the way the plants lean (Plants.tick)

var k: Dictionary
var mat: ShaderMaterial
var air := 1.0          # the preset's share of the grains
var blow := 0.0         # the gust now, 0 to 1
var _off := Vector3.ZERO
var _run := Vector2.ZERO   # how far the ground sheets have travelled along the wind
var _hide := 0.0

func setup(map_id: String) -> void:
	k = KINDS[map_id]
	mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/weather.gdshader")
	mat.render_priority = 1
	mat.set_shader_parameter("box", k.box)
	mat.set_shader_parameter("size", k.size)
	mat.set_shader_parameter("flutter", k.flut)
	mat.set_shader_parameter("night_glow", 1.0 if map_id == "jungle" else 0.0)
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
	var q := QuadMesh.new(); q.size = Vector2(2, 2)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = q
	multimesh.instance_count = int(k.n) * 2
	var rng := RandomNumberGenerator.new(); rng.seed = 77
	for i in multimesh.instance_count:   # the transform only carries where in the box a grain starts
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(rng.randf(), rng.randf(), rng.randf())))
	set_quality(1.0)

func set_quality(share: float) -> void:
	air = share
	multimesh.visible_instance_count = clampi(int(k.n * share), 0, multimesh.instance_count)

## Each frame from World.update_time. light: colour of the daylight on a grain (linear); night 0 to 1.
func tick(dt: float, light: Vector3, night: float, under: float, ground: Array) -> void:
	var g: float = clampf(float(G.amb.gust.v) / 0.8, 0.0, 1.0) if G.amb and is_instance_valid(G.amb) else blow
	blow = lerpf(blow, g, 1.0 - exp(-dt * 1.8))
	var sp: float = lerpf(k.wind, k.gust, blow)
	var b: Vector3 = k.box
	_off += Vector3(WIND.x * sp, -float(k.fall) * (1.0 + blow), WIND.y * sp) * dt
	_off = Vector3(fposmod(_off.x, b.x), fposmod(_off.y, b.y), fposmod(_off.z, b.z))
	# none of it indoors: the bunker, or the rooms inside the wreck
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var inside := under > 0.02
	if not inside and cam and not G.wreck.is_empty():
		var ch = G.wreck.get("chamber")
		inside = ch != null and is_instance_valid(ch) and ch.walled(cam.global_position)
	_hide = move_toward(_hide, 1.0 if inside else 0.0, maxf(dt, 0.001) * 3.0)
	visible = _hide < 0.98 and air > 0.0
	if visible:
		mat.set_shader_parameter("off", _off)
		mat.set_shader_parameter("streak", Vector3(WIND.x * sp, -float(k.fall) * (1.0 + blow), WIND.y * sp) * 0.006)
		mat.set_shader_parameter("tone", (k.lit as Vector3) * light)
		mat.set_shader_parameter("alpha", float(k.a) * (1.0 - _hide) * (0.6 + 0.4 * blow))
		mat.set_shader_parameter("night", night)
	var run: Array = k.run
	if run[0] > 0.0:
		_run.x = fposmod(_run.x + (3.0 + 11.0 * blow) * dt, 1200.0)
		_run.y = lerpf(run[1], run[0], blow) * minf(1.0, air * 1.6)
		for m in ground:
			if m: m.set_shader_parameter("blow", _run)
