class_name MuzzleFlash
extends Node3D
## The muzzle flash on the player's guns: a ragged star facing down the barrel, flame tongues along it, a hot core,
## and a few sparks; picked at random from several drawn variants each shot and gone after two or three frames.
## Replaces a single quad whose soft texture showed as a plain square (alpha-hash cut-out drawn solid).

const LIFE := 0.05          # seconds a flash stays up (the browser game's 0.045)
const STARS := 4            # front-on star variants
const TONGUES := 3          # side flame variants

static var _star_tex: Array = []
static var _tongue_tex: Array = []
static var _core_tex: Texture2D

var t := 0.0
var star: MeshInstance3D
var core: MeshInstance3D
var sides: Array = []       # two crossed planes along the barrel
var sparks: Array = []
var star_mats: Array = []
var tongue_mats: Array = []

static func _textures() -> void:
	if not _star_tex.is_empty(): return
	var rng := RandomNumberGenerator.new()
	for v in STARS:
		rng.seed = 1000 + v * 77
		_star_tex.append(_star(rng, 4 + v % 3))
	for v in TONGUES:
		rng.seed = 2000 + v * 31
		_tongue_tex.append(_tongue(rng))
	_core_tex = _glow()

## Colour ramp of hot propellant gas: white core, yellow, orange, dull red at the ragged edge.
static func _heat(k: float) -> Color:
	k = clampf(k, 0.0, 1.0)
	if k > 0.75: return Color(1.0, 0.97, 0.88).lerp(Color(1, 1, 1), (k - 0.75) * 4.0)
	if k > 0.45: return Color(1.0, 0.78, 0.36).lerp(Color(1.0, 0.97, 0.88), (k - 0.45) / 0.3)
	if k > 0.2: return Color(1.0, 0.45, 0.12).lerp(Color(1.0, 0.78, 0.36), (k - 0.2) / 0.25)
	return Color(0.55, 0.14, 0.03).lerp(Color(1.0, 0.45, 0.12), k / 0.2)

## Front-on flash: n uneven petals with jagged edges, a bright middle, broken up by noise.
static func _star(rng: RandomNumberGenerator, n: int) -> Texture2D:
	var S := 128
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new(); noise.seed = rng.randi(); noise.frequency = 0.09
	var lens: Array = []; var offs: Array = []
	for i in n:
		lens.append(rng.randf_range(0.55, 1.0)); offs.append(rng.randf_range(-0.25, 0.25))
	var rot := rng.randf() * TAU
	for y in S:
		for x in S:
			var d := Vector2(x - S / 2.0 + 0.5, y - S / 2.0 + 0.5) / (S / 2.0)
			var r := d.length()
			var a := atan2(d.y, d.x) + rot
			# petal shape: the nearest petal's reach at this angle
			var reach := 0.18
			for i in n:
				var pa: float = TAU * i / n + float(offs[i])
				var da := absf(wrapf(a - pa, -PI, PI))
				var w := 0.42 / n * TAU / PI
				reach = maxf(reach, float(lens[i]) * pow(maxf(0.0, 1.0 - da / w), 1.6))
			var jag := 0.82 + 0.3 * noise.get_noise_2d(x, y)
			var k := clampf(1.0 - r / maxf(0.01, reach * jag), 0.0, 1.0)
			var hot := clampf(1.0 - r / 0.32, 0.0, 1.0)
			var v := clampf(k * 0.85 + hot * 0.9, 0.0, 1.0)
			var c := _heat(v)
			img.set_pixel(x, y, Color(c.r, c.g, c.b, clampf(v * 1.3, 0.0, 1.0) * clampf(k * 3.0 + hot, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)

## Side-on flame tongue: starts at u = 0 (the muzzle), widens, frays and fades out ahead of it.
static func _tongue(rng: RandomNumberGenerator) -> Texture2D:
	var W := 128; var H := 32
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new(); noise.seed = rng.randi(); noise.frequency = 0.12
	var bulge := rng.randf_range(0.25, 0.45)
	for y in H:
		for x in W:
			var u := (x + 0.5) / W
			var v := absf((y + 0.5) / H - 0.5) * 2.0
			var width := (0.3 + 0.7 * sin(PI * 0.5 * clampf(u / bulge, 0.0, 1.0))) * (1.0 - pow(u, 2.2))
			width *= 0.85 + 0.35 * noise.get_noise_2d(x * 0.6, y * 2.0)
			var k := clampf(1.0 - v / maxf(0.02, width), 0.0, 1.0) * (1.0 - pow(u, 1.5))
			var c := _heat(k * 1.1)
			img.set_pixel(x, y, Color(c.r, c.g, c.b, clampf(k * 1.6, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)

static func _glow() -> Texture2D:
	var S := 64
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	for y in S:
		for x in S:
			var r := Vector2(x - S / 2.0 + 0.5, y - S / 2.0 + 0.5).length() / (S / 2.0)
			var v := clampf(1.0 - r, 0.0, 1.0)
			v = v * v
			img.set_pixel(x, y, Color(1.0, 0.8, 0.5, v))
	return ImageTexture.create_from_image(img)

static func _mat(tex: Texture2D, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	m.albedo_texture = tex
	m.albedo_color = Color(energy, energy, energy, 1.0)
	m.disable_receive_shadows = true
	return m

func _ready() -> void:
	_textures()
	for tx in _star_tex: star_mats.append(_mat(tx, 1.0))
	for tx in _tongue_tex: tongue_mats.append(_mat(tx, 1.0))
	# front star: in the plane across the barrel (the barrel runs along -z), seen nearly face-on from behind the gun
	var q := QuadMesh.new(); q.size = Vector2(0.26, 0.26)
	star = _part(q, star_mats[0])
	core = _part(q, _mat(_core_tex, 1.0))
	core.scale = Vector3.ONE * 0.55
	# two flame tongues lying along the barrel, crossed
	var qt := QuadMesh.new(); qt.size = Vector2(0.34, 0.085)
	for i in 2:
		var s := _part(qt, tongue_mats[0])
		# the quad's long (x) axis turned onto the barrel, then the second one rolled a quarter turn about the barrel
		s.basis = Basis(Vector3.FORWARD, PI / 2 * i) * Basis(Vector3.UP, PI / 2)
		s.position = Vector3(0, 0, -0.17)
		sides.append(s)
	# sparks: thin bright streaks thrown forward and out
	var qs := QuadMesh.new(); qs.size = Vector2(0.006, 0.06)
	var sm := _mat(_core_tex, 1.0); sm.albedo_color = Color(1.0, 0.85, 0.5)
	for i in 4:
		sparks.append(_part(qs, sm))
	visible = false

func _part(mesh: Mesh, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = 2
	add_child(mi)
	return mi

## A new flash: size is the gun's (rifle 1, marksman rifle 0.55 by the browser game's MUZZLE table; pistol 0.7).
func fire(size: float) -> void:
	t = LIFE
	visible = true
	star.material_override = star_mats[randi() % star_mats.size()]
	star.rotation.z = randf() * TAU
	star.scale = Vector3.ONE * randf_range(0.8, 1.2)
	core.scale = Vector3.ONE * randf_range(0.45, 0.65)
	for s in sides:
		s.material_override = tongue_mats[randi() % tongue_mats.size()]
		var ln := randf_range(0.75, 1.25)
		s.basis = Basis(Vector3.FORWARD, PI / 2 * sides.find(s) + randf_range(-0.3, 0.3)) * Basis(Vector3.UP, PI / 2) * Basis.from_scale(Vector3(ln, randf_range(0.8, 1.2), 1.0))
		s.position.z = -0.17 * ln
	for sp in sparks:
		var dir := Vector3(randf_range(-1, 1), randf_range(-1, 1), -randf_range(1.5, 3.0)).normalized()
		sp.position = dir * randf_range(0.08, 0.22)
		sp.look_at_from_position(sp.position, sp.position + dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT)
		sp.rotate_object_local(Vector3.RIGHT, PI / 2)
		sp.visible = randf() < 0.6
	scale = Vector3.ONE * size

func tick(dt: float) -> void:
	if t <= 0.0: return
	t -= dt
	if t <= 0.0: visible = false
