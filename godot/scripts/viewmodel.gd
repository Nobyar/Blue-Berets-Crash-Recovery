class_name Viewmodel
## First-person weapon models, built by tools/build_viewmodels.py: the M4A1 with red dot, the Mk11 marksman rifle, the
## M17, the knife, the DEW-7, the designator and the RAD-7, each with sculpted gloved hands and sleeves. models/vm.json
## holds each one's aimed pose; the moving parts are nodes of the model (mag, bolt, slide, trigger, hand_l, glow...).

static var _meta := {}

static func meta(id: String) -> Dictionary:
	if _meta.is_empty():
		_meta = Core.read_json("res://models/vm.json")
	return _meta.get(id, {})

## Surface of each material name the models use. Everything matt or metallic runs on shaders/viewmodel.gdshader with one
## of the vm_* detail textures: [texture, tint, bare colour under the finish, wear, metal, bare metal, gloss, bump, tiles
## per metre, specular, dust]. Glass, lights and marks are plain materials (_plain).
const FINISH := {
	"alu": ["metal", Color(0.185, 0.19, 0.2), Color(0.56, 0.56, 0.57), 0.55, 0.35, 0.85, 0.46, 0.5, 11.0, 0.5, 0.35],
	"steel": ["metal", Color(0.30, 0.305, 0.315), Color(0.62, 0.62, 0.62), 0.6, 0.75, 0.95, 0.58, 0.4, 12.0, 0.5, 0.2],
	"chrome": ["metal", Color(0.72, 0.72, 0.71), Color(0.8, 0.8, 0.8), 0.3, 0.95, 0.95, 0.74, 0.25, 10.0, 0.5, 0.1],
	"nitride": ["metal", Color(0.165, 0.17, 0.18), Color(0.5, 0.5, 0.52), 0.5, 0.5, 0.9, 0.56, 0.4, 12.0, 0.5, 0.2],
	"optic": ["metal", Color(0.175, 0.178, 0.185), Color(0.5, 0.5, 0.51), 0.4, 0.3, 0.8, 0.44, 0.5, 12.0, 0.5, 0.3],
	"olive": ["metal", Color(0.255, 0.27, 0.215), Color(0.42, 0.42, 0.40), 0.35, 0.05, 0.6, 0.40, 0.5, 10.0, 0.45, 0.5],
	"yellow": ["metal", Color(0.80, 0.60, 0.10), Color(0.5, 0.5, 0.48), 0.55, 0.0, 0.7, 0.46, 0.5, 9.0, 0.45, 0.6],
	"dish": ["metal", Color(0.70, 0.71, 0.70), Color(0.8, 0.8, 0.8), 0.3, 0.9, 0.95, 0.72, 0.3, 7.0, 0.5, 0.1],
	"copper": ["metal", Color(0.72, 0.40, 0.24), Color(0.9, 0.55, 0.36), 0.4, 0.9, 0.95, 0.60, 0.4, 10.0, 0.5, 0.2],
	"brass": ["metal", Color(0.78, 0.58, 0.28), Color(0.9, 0.7, 0.4), 0.3, 0.9, 0.95, 0.66, 0.3, 12.0, 0.5, 0.1],
	"blade": ["metal", Color(0.40, 0.41, 0.42), Color(0.7, 0.7, 0.7), 0.5, 0.75, 0.95, 0.52, 0.45, 14.0, 0.5, 0.05],
	"bevel": ["metal", Color(0.80, 0.81, 0.82), Color(0.9, 0.9, 0.9), 0.2, 0.95, 0.95, 0.78, 0.2, 14.0, 0.5, 0.0],
	"fuller": ["metal", Color(0.26, 0.265, 0.275), Color(0.6, 0.6, 0.6), 0.3, 0.7, 0.9, 0.44, 0.5, 14.0, 0.5, 0.15],
	"poly": ["polymer", Color(0.20, 0.205, 0.21), Color(0.34, 0.34, 0.34), 0.35, 0.0, 0.0, 0.42, 0.6, 9.0, 0.4, 0.4],
	"rubber": ["polymer", Color(0.135, 0.137, 0.14), Color(0.25, 0.25, 0.25), 0.25, 0.0, 0.0, 0.24, 0.8, 11.0, 0.3, 0.5],
	"tan": ["polymer", Color(0.52, 0.435, 0.32), Color(0.62, 0.54, 0.42), 0.3, 0.0, 0.0, 0.36, 0.5, 11.0, 0.35, 0.3],
	"tangrip": ["polymer", Color(0.46, 0.385, 0.285), Color(0.58, 0.5, 0.38), 0.25, 0.0, 0.0, 0.22, 1.5, 17.0, 0.3, 0.4],
	"leather": ["polymer", Color(0.29, 0.165, 0.095), Color(0.55, 0.36, 0.22), 0.4, 0.0, 0.0, 0.42, 0.7, 10.0, 0.4, 0.2],
	"strap": ["cloth", Color(0.20, 0.21, 0.20), Color(0.3, 0.3, 0.3), 0.1, 0.0, 0.0, 0.10, 0.9, 16.0, 0.2, 0.3],
	"glove": ["glove", Color(0.215, 0.222, 0.235), Color(0.36, 0.35, 0.33), 0.15, 0.0, 0.0, 0.16, 0.75, 9.0, 0.25, 0.4],
	"sleeve": ["cloth", Color(0.225, 0.235, 0.255), Color(0.36, 0.36, 0.37), 0.1, 0.0, 0.0, 0.08, 0.6, 5.0, 0.18, 0.5],
}
const GLOVE_PALM := Color(0.15, 0.148, 0.145)
const GLOVE_HARD := Color(0.13, 0.133, 0.14)
static var _mats := {}

## How strongly the weapon's own soft light shines (viewmodel.gdshader, fill): most under the bunker's lamps, less at
## dusk, a little by day; at night the picture's exposure is up, so less again.
const FILL_BUNKER := Vector3(1.4, 1.28, 1.1)
const FILL_DUSK := Vector3(0.95, 0.84, 0.78)
const FILL_NIGHT := Vector3(0.38, 0.42, 0.48)
const FILL_DAY := Vector3(0.4, 0.4, 0.4)
static var _fill := Vector3.ZERO
static func light(day: float, night: float, under: float) -> void:
	var f := FILL_DUSK.lerp(FILL_DAY, day).lerp(FILL_NIGHT, night).lerp(FILL_BUNKER, under)
	if OS.has_environment("BB_VMFILL"): f = Vector3.ONE * float(OS.get_environment("BB_VMFILL"))
	if f.distance_to(_fill) < 0.01: return
	_fill = f
	for m in _mats.values():
		if m is ShaderMaterial: m.set_shader_parameter("fill", f)

static func finish(id: String) -> Material:
	if _mats.has(id): return _mats[id]
	var m: Material
	if FINISH.has(id):
		var f: Array = FINISH[id]
		var s := ShaderMaterial.new()
		s.shader = load("res://shaders/viewmodel.gdshader")
		s.set_shader_parameter("detail", load("res://textures/vm_%s.png" % f[0]))
		var keys := ["tint", "worn", "wear", "metal", "worn_metal", "gloss", "bump", "scale", "spec", "dust"]
		for i in keys.size(): s.set_shader_parameter(keys[i], f[i + 1])
		s.set_shader_parameter("tint2", GLOVE_PALM if id == "glove" else f[1])
		s.set_shader_parameter("tint3", GLOVE_HARD if id == "glove" else f[1])
		s.set_shader_parameter("fill", _fill)
		m = s
	elif id == "screen":
		m = ShaderMaterial.new(); m.shader = load("res://shaders/vm_screen.gdshader")
	else: m = _plain(id)
	_mats[id] = m
	return m

## [colour, metallic, roughness, emission, emission energy]
const PLAIN := {
	"hole": [Color(0.035, 0.036, 0.04), 0.0, 0.9, Color.BLACK, 0.0],
	"white": [Color(0.85, 0.85, 0.8), 0.0, 0.6, Color.BLACK, 0.0],
	"lume": [Color(0.55, 0.75, 0.62), 0.0, 0.5, Color(0.25, 0.95, 0.5), 0.8],
	"lens": [Color(0.05, 0.065, 0.10), 0.65, 0.05, Color.BLACK, 0.0],
	"laser": [Color(0.25, 0.02, 0.02), 0.2, 0.15, Color(1.0, 0.12, 0.06), 1.6],
	"lamp": [Color(0.16, 0.02, 0.02), 0.0, 0.3, Color(1.0, 0.18, 0.06), 0.0],
	"needle": [Color(0.95, 0.12, 0.08), 0.0, 0.5, Color(1.0, 0.15, 0.08), 0.8],
	"glow": [Color(0.07, 0.13, 0.2), 0.0, 0.3, Color(0.25, 0.78, 1.0), 1.0],
	"cell": [Color(0.05, 0.12, 0.2), 0.0, 0.3, Color(0.3, 0.75, 1.0), 1.4],
	"coil": [Color(0.55, 0.33, 0.2), 0.9, 0.3, Color(0.12, 0.36, 0.62), 0.4],
	"hazard": [Color(0.86, 0.55, 0.05), 0.0, 0.55, Color.BLACK, 0.0],
}
static func _plain(id: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	if id == "dot":
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.09, 0.03)
		return m
	if id == "glass":   # coated sight glass: nearly clear, a faint cool sheen where it catches the sky
		m.albedo_color = Color(0.35, 0.5, 0.75, 0.07)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 0.05; m.metallic_specular = 0.7
		return m
	var p: Array = PLAIN.get(id, PLAIN.hole)
	m.albedo_color = p[0]; m.metallic = p[1]; m.roughness = p[2]
	if p[3] != Color.BLACK:
		m.emission_enabled = true; m.emission = p[3]; m.emission_energy_multiplier = p[4]
	return m

static func build(id: String) -> Node3D:
	var g: Node3D = Core.scene("res://models/vm_%s.glb" % id)
	var md := meta(id)
	for mi in g.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.layers = 2
		for i in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(i)
			m.set_surface_override_material(i, finish(src.resource_name if src else "hole"))
	# parts that glow get a material of their own, so they can be driven without touching the shared ones
	for k in ["glow", "lamp", "dot"]:
		var n := part(g, k)
		if n is MeshInstance3D: (n as MeshInstance3D).material_override = (n as MeshInstance3D).get_active_material(0).duplicate()
	var ads: Array = md.get("ads", [0, -0.07, -0.3])
	g.set_meta("ads", Vector3(ads[0], ads[1], ads[2]))
	g.set_meta("mag_drop", float(md.get("magDrop", 0.2)))
	var mag := part(g, "mag")
	if mag: g.set_meta("mag_y0", mag.position.y)
	return g

## A named moving part ("mag", "rear", "dot", "glow", "needle", "lamp", "knife"); "rear" can be several (rear_0, rear_1).
static func part(g: Node3D, key: String) -> Node3D:
	return g.find_child(key, true, false) as Node3D

static func parts(g: Node3D, key: String) -> Array:
	var out := []
	var one := part(g, key)
	if one: out.append(one)
	var j := 0
	while true:
		var n := part(g, "%s_%d" % [key, j])
		if n == null: break
		out.append(n); j += 1
	return out
