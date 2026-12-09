extends Node3D
class_name MenuRoom
## The main menu's backdrop: the Skywatch command center at South Pole Station, seen from the mezzanine, as
## buildCommandCenter / updateCommandCenter in src/065_menu3d.js. The room itself is the browser game's own scene
## (tools/bake_menu.mjs -> models/menu_room.glb + .json: lights, fog, camera); the main wall screen shows the live
## satellite globe (scripts/globe.gd); the windows show the aurora over the polar night; snow blows past outside.

var globe: Globe
var cam: Camera3D
var meta := {}
var aurora_mat: ShaderMaterial
var screen: MeshInstance3D
var t := 0.0
var _look := Vector3.ZERO
var _cam0 := Vector3.ZERO
var mx := 0.0
var my := 0.0
var red: OmniLight3D

const AURORA_SH := """shader_type spatial;
render_mode unshaded, fog_disabled;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	vec2 vU = vec2(UV.x, 1.0 - UV.y); float uT = TIME;
	vec3 c = mix(vec3(0.004, 0.008, 0.02), vec3(0.0, 0.004, 0.012), vU.y);
	float st = step(0.9975, h(floor(vU * vec2(700.0, 300.0)))); c += st * vec3(0.7, 0.8, 1.0) * smoothstep(0.22, 0.35, vU.y);
	float b = sin(vU.x * 9.0 + n(vec2(vU.x * 4.0, uT * 0.05)) * 5.0 + uT * 0.07);
	float cur = smoothstep(0.35, 1.0, b * 0.5 + 0.5) * smoothstep(0.3, 0.45, vU.y) * smoothstep(1.0, 0.55, vU.y) * (0.5 + 0.5 * n(vec2(vU.x * 80.0, uT * 0.3)));
	c += cur * mix(vec3(0.1, 1.3, 0.5), vec3(0.6, 0.2, 0.9), smoothstep(0.5, 0.95, vU.y)) * 0.9;
	float sn = smoothstep(0.24, 0.2, vU.y + n(vec2(vU.x * 6.0, 1.0)) * 0.04); c = mix(c, vec3(0.05, 0.09, 0.12) + cur * 0.05, sn);
	ALBEDO = c;
}"""

const FRAME := {"fov": 50.0, "look_y": -0.6}

## The stack of four red classified folders on the watch desk in the foreground (the mezzanine desk in
## src/065_menu3d.js: top at y 3.76, x -3.25..3.25, z 6.95..8.25), in the gap between its two left-hand panels.
const FOLDERS := {"at": Vector3(-1.1, 3.76, 7.35), "yaw": 0.35, "n": 4, "size": Vector3(0.235, 0.009, 0.305)}
var folders: Node3D

static func lin(a: Array) -> Color:
	return Color(a[0], a[1], a[2]).linear_to_srgb()

func _ready() -> void:
	meta = Core.read_json("res://models/menu_room.json")
	var scn: Node3D = Core.scene("res://models/menu_room.glb")
	add_child(scn)
	for l in scn.find_children("*", "Light3D", true, false): l.queue_free()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR; env.background_color = lin(meta.bg)
	var hemi: Dictionary = {}
	for l in meta.lights: if l.type == "hemi": hemi = l
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	if hemi.size(): env.ambient_light_color = lin(hemi.col); env.ambient_light_energy = float(hemi.i) * 0.6
	env.fog_enabled = true; env.fog_light_color = lin(meta.fog.col); env.fog_density = float(meta.fog.density) * 0.83
	env.glow_enabled = true; env.glow_intensity = 0.6; env.glow_bloom = 0.05; env.glow_hdr_threshold = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	for l in meta.lights:
		if l.type != "point": continue
		var o := OmniLight3D.new()
		o.light_color = lin(l.col); o.light_energy = float(l.i) / PI; o.omni_range = float(l.d) if float(l.d) > 0 else 30.0
		o.omni_attenuation = float(l.decay); o.position = Vector3(l.p[0], l.p[1], l.p[2])
		add_child(o)
		if l.name == "red": red = o
	# the main wall screen: the live globe
	globe = Globe.new(); add_child(globe)
	screen = scn.find_child("screen", true, false) as MeshInstance3D
	if screen:
		var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_texture = globe.get_texture(); m.albedo_color = Color(1.35, 1.35, 1.35)
		m.disable_fog = true
		# a SubViewport's texture comes out upside down on this mesh in the Compatibility renderer: flip it back
		m.uv1_scale = Vector3(1, -1, 1); m.uv1_offset = Vector3(0, 1, 0)
		screen.material_override = m
	aurora_mat = ShaderMaterial.new(); aurora_mat.shader = Shader.new(); aurora_mat.shader.code = AURORA_SH
	for a in scn.find_children("aurora*", "MeshInstance3D", true, false): (a as MeshInstance3D).material_override = aurora_mat
	_folders()
	# framed as the browser menu is: the wall screen in the upper part of the view, above the console panel
	cam = Camera3D.new(); cam.fov = FRAME.fov; cam.near = 0.1; cam.far = 200.0
	_cam0 = Vector3(meta.cam.p[0], meta.cam.p[1], meta.cam.p[2]); _look = Vector3(meta.cam.look[0], FRAME.look_y, meta.cam.look[2])
	add_child(cam); cam.position = _cam0; cam.look_at(_look, Vector3.UP); cam.current = true

## Four red pressboard folders squared up roughly on one another, each a little off the one below, with paper edges
## showing on the open side; the cover (textures/folder_red.png, tools/gen_folder.py) on top of each.
func _folders() -> void:
	folders = Node3D.new(); folders.name = "folders"; add_child(folders)
	folders.position = FOLDERS.at; folders.rotation.y = FOLDERS.yaw
	var sz: Vector3 = FOLDERS.size
	var red_m := StandardMaterial3D.new(); red_m.albedo_color = Color(0.55, 0.07, 0.08); red_m.roughness = 0.92; red_m.metallic_specular = 0.25
	var cover_m := StandardMaterial3D.new(); cover_m.albedo_texture = load("res://textures/folder_red.png"); cover_m.roughness = 0.9; cover_m.metallic_specular = 0.25
	cover_m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var paper_m := StandardMaterial3D.new(); paper_m.albedo_color = Color(0.86, 0.84, 0.78); paper_m.roughness = 0.95
	var body := BoxMesh.new(); body.size = sz
	var paper := BoxMesh.new(); paper.size = Vector3(sz.x - 0.008, sz.y * 0.6, sz.z - 0.012)
	var tab := BoxMesh.new(); tab.size = Vector3(0.012, sz.y * 0.9, 0.09)
	var cover := QuadMesh.new(); cover.size = Vector2(sz.x, sz.z)
	var rng := RandomNumberGenerator.new(); rng.seed = 412
	for i in int(FOLDERS.n):
		var f := Node3D.new(); folders.add_child(f)
		f.position = Vector3(rng.randf_range(-0.012, 0.012), sz.y * (i + 0.5), rng.randf_range(-0.012, 0.012))
		f.rotation.y = rng.randf_range(-0.07, 0.07)
		var b := MeshInstance3D.new(); b.mesh = body; b.material_override = red_m; f.add_child(b)
		var p := MeshInstance3D.new(); p.mesh = paper; p.material_override = paper_m; p.position = Vector3(0.01, 0, 0.003); f.add_child(p)
		var t := MeshInstance3D.new(); t.mesh = tab; t.material_override = red_m; f.add_child(t)
		t.position = Vector3(-sz.x * 0.5 - 0.006, 0, -sz.z * 0.5 + 0.05 + 0.08 * (i % 3))
		var c := MeshInstance3D.new(); c.mesh = cover; c.material_override = cover_m; f.add_child(c)
		c.rotation.x = -PI * 0.5; c.position.y = sz.y * 0.5 + 0.0008

## Mouse parallax (the JS eases the view toward the pointer), the red beacon's slow pulse, the globe.
func tick(dt: float) -> void:
	t += dt
	var vp := get_viewport()
	if vp:
		var r := vp.get_visible_rect().size
		var mp := vp.get_mouse_position()
		mx = lerpf(mx, clampf(mp.x / r.x * 2.0 - 1.0, -1, 1), minf(1.0, dt * 2.0))
		my = lerpf(my, clampf(mp.y / r.y * 2.0 - 1.0, -1, 1), minf(1.0, dt * 2.0))
	cam.position = _cam0 + Vector3(mx * 0.35, -my * 0.15, 0)
	cam.look_at(_look + Vector3(mx * 1.6, -my * 0.8, 0), Vector3.UP)
	if red: red.light_energy = maxf(0.0, sin(t * 1.3)) * 6.0 / PI
	globe.tick(dt)

## A click on the main screen: the hotspot under it, or "".
func pick_at(screen_pos: Vector2) -> String:
	if screen == null: return ""
	var o := cam.project_ray_origin(screen_pos); var d := cam.project_ray_normal(screen_pos)
	var inv := screen.global_transform.affine_inverse()
	var lo := inv * o; var ld := inv.basis * d
	if absf(ld.z) < 1e-5: return ""
	var k := -lo.z / ld.z
	if k < 0: return ""
	var hit := lo + ld * k
	var uv := Vector2(hit.x / 15.0 + 0.5, 0.5 - hit.y / 7.5)
	if uv.x < 0 or uv.x > 1 or uv.y < 0 or uv.y > 1: return ""
	return globe.pick(uv)
