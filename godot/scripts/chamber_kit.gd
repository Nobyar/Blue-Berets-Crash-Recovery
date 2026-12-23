class_name ChamberKit
## The four chambers' models (models/chamber_<species>.glb, built and lit by tools/build_chambers.py) and the materials for them
## and for the parts chamber.gd builds itself (the front wall and the passage, which differ from wreck to wreck).

const LAYER := 1 << 10   # the baked room is on its own layer, so the lamps that light bodies in it do not light it twice
const LOOK := {   # colours of the steady and the beating light, the beat, the small marks; how strong the passage's strips are and how light the front wall is; wall and floor paint, floor tile
	"grey": {"strip": 0.3, "front": 0.22, "a": Color(0.74, 0.87, 1.0), "b": Color(0.32, 0.85, 0.95), "beat": 1, "c": Color(0.45, 0.85, 1.0), "wall": Color(0.80, 0.83, 0.87), "floor": Color(0.56, 0.60, 0.65), "floor_tile": "chm_grey_floor", "metal": 0.5},
	"insectoid": {"strip": 0.55, "front": 0.4, "a": Color(0.90, 0.83, 1.0), "b": Color(0.74, 0.34, 1.0), "beat": 1, "c": Color(0.38, 1.0, 0.56), "wall": Color(0.44, 0.34, 0.50), "floor": Color(0.34, 0.29, 0.36), "floor_tile": "hull_insectoid", "metal": 0.1},
	"reptilian": {"strip": 0.6, "front": 0.42, "a": Color(0.80, 0.90, 1.0), "b": Color(1.0, 0.42, 0.18), "beat": 2, "c": Color(1.0, 0.45, 0.12), "wall": Color(0.40, 0.42, 0.44), "floor": Color(0.42, 0.43, 0.45), "floor_tile": "chm_reptilian_floor", "metal": 0.5},
	"nordic": {"strip": 0.28, "front": 0.22, "a": Color(1.0, 0.89, 0.68), "b": Color(1.0, 0.82, 0.46), "beat": 1, "c": Color(1.0, 0.86, 0.5), "wall": Color(0.93, 0.915, 0.88), "floor": Color(0.62, 0.58, 0.53), "floor_tile": "chm_nordic_floor", "metal": 0.1},
}
const MEAN := {"chm_grey_wall": 0.70, "chm_grey_floor": 0.61, "chm_insectoid_wall": 0.60, "hull_insectoid": 0.45, "chm_reptilian_wall": 0.62, "chm_reptilian_floor": 0.62, "chm_nordic_wall": 0.75, "chm_nordic_floor": 0.47}   # the tiles' own brightness (sRGB), divided back out
const METAL := {"steel": 0.9, "paint": 0.25}

static var torch: SpotLight3D   # the player's flashlight (player.gd)
static var muzzle: OmniLight3D   # and the flash of his gun
static var _scenes := {}
static var _mats := {}

## Fetched while the map loads (craft.gd), so the wreck's room is at hand when it is wanted.
static func fetch(species: String) -> Mesh:
	if not _scenes.has(species):
		var root := (load("res://models/chamber_%s.glb" % species) as PackedScene).instantiate()
		var mesh: Mesh = (root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		root.free()
		for i in mesh.get_surface_count():
			mesh.surface_set_material(i, mat(species, String(mesh.surface_get_material(i).resource_name)))
		_scenes[species] = mesh
	return _scenes[species]

static func mat(species: String, nm: String) -> Material:
	var key := species + nm
	if _mats.has(key): return _mats[key]
	var L: Dictionary = LOOK[species]
	var m: Material
	if nm.begins_with("glow_"):
		var s := ShaderMaterial.new()
		s.shader = load("res://shaders/chamber_glow.gdshader")
		s.set_shader_parameter("colour", L[nm.substr(5)])
		s.set_shader_parameter("power", {"glow_a": 0.8 if species == "insectoid" else 1.7, "glow_b": 2.0, "glow_c": 1.3}[nm])
		s.set_shader_parameter("beat", L.beat if nm == "glow_b" else 0)
		m = s
	elif nm.begins_with("C_"): m = _lit(L, species, nm.substr(2))
	else: m = _clear(L, nm)
	_mats[key] = m
	return m

## The flashlight and the muzzle flash, handed to a room's materials each frame while the room is open.
static func follow(species: String) -> void:
	var on := is_instance_valid(torch) and torch.is_visible_in_tree()
	var c := Color.BLACK
	var k := Vector4.ZERO
	if on:
		c = torch.light_color.srgb_to_linear() * torch.light_energy
		k = Vector4(torch.spot_range, cos(deg_to_rad(torch.spot_angle)), torch.spot_attenuation, torch.spot_angle_attenuation)
	var f := Color.BLACK
	if is_instance_valid(muzzle) and muzzle.is_visible_in_tree(): f = muzzle.light_color.srgb_to_linear() * muzzle.light_energy
	for cls in ["wall", "floor", "steel", "paint", "plastic", "canvas", "rubber"]:
		var m := _mats.get(species + "C_" + cls) as ShaderMaterial
		if m == null: continue
		m.set_shader_parameter("torch_c", Vector3(c.r, c.g, c.b))
		m.set_shader_parameter("shot_c", Vector3(f.r, f.g, f.b))
		if f != Color.BLACK: m.set_shader_parameter("shot_p", muzzle.global_position)
		if not on: continue
		m.set_shader_parameter("torch_p", torch.global_position)
		m.set_shader_parameter("torch_d", -torch.global_basis.z)
		m.set_shader_parameter("torch_k", k)

static func _lit(L: Dictionary, species: String, cls: String) -> ShaderMaterial:
	var s := ShaderMaterial.new()
	s.shader = load("res://shaders/chamber.gdshader")
	var t := "srf_" + cls
	var mean: float = Surf.MEAN
	if cls == "wall" or cls == "floor":
		t = L.floor_tile if cls == "floor" else "chm_%s_wall" % species
		mean = pow(MEAN[t], 2.2)
	s.set_shader_parameter("tile", load("res://textures/%s.png" % t))
	s.set_shader_parameter("tile_n", load("res://textures/%s_n.png" % t))
	s.set_shader_parameter("gain", 1.0 / mean)
	s.set_shader_parameter("metal", METAL.get(cls, L.metal if cls == "wall" else 0.0))
	s.set_shader_parameter("col_a", L.a)
	s.set_shader_parameter("col_b", L.b)
	s.set_shader_parameter("beat", L.beat)
	return s

## Glass, crystal, lenses and spilled fluid.
static func _clear(L: Dictionary, nm: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.disable_ambient_light = true
	m.roughness = 0.06
	m.metallic_specular = 0.8
	match nm:
		"glass":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color = Color(L.b, 0.13)
			m.emission_enabled = true; m.emission = L.b; m.emission_energy_multiplier = 0.10
			m.rim_enabled = true; m.rim = 1.0; m.rim_tint = 0.4
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"fluid":
			m.albedo_color = Color(L.b) * 0.4
			m.emission_enabled = true; m.emission = L.b; m.emission_energy_multiplier = 0.28
		"wet":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color = Color(Color(L.b) * 0.35, 0.55)
			m.emission_enabled = true; m.emission = L.b; m.emission_energy_multiplier = 0.08
		"lens":
			m.albedo_color = Color(0.02, 0.03, 0.05); m.metallic = 0.6
			m.emission_enabled = true; m.emission = L.a; m.emission_energy_multiplier = 0.03
		_:   # crystal_a violet, crystal_b sea green
			var c := Color(0.55, 0.28, 1.0) if nm == "crystal_a" else Color(0.18, 0.78, 0.80)
			m.albedo_color = Color(c * 0.55, 0.80)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.emission_enabled = true; m.emission = c; m.emission_energy_multiplier = 0.38
			m.rim_enabled = true; m.rim = 0.8; m.rim_tint = 0.6
	return m
