class_name Surf
## Shared surface materials for the built objects (vehicles, camp, buildings): models made by tools/meshkit.py carry only
## a material name "S_<class>"; dress() swaps in the class's one shared material, so everything of a class draws together
## after Mk.merge_static. The colour, occlusion and grime are in the vertex colours; the tiles (tools/gen_surfaces.py)
## add the wear, the roughness (albedo alpha) and the relief. UVs are baked in metres, one lookup per map.

const MEAN := 0.42   # the tiles' average linear brightness (gen_surfaces.py), divided back out here
const CLASS := {   # [metallic, normal strength, roughness multiplier]
	"paint": [0.12, 0.8, 1.0], "steel": [0.7, 0.8, 1.0], "rubber": [0.0, 0.8, 1.0], "canvas": [0.0, 0.9, 1.0], "plastic": [0.0, 0.7, 1.0],
}
static var _mats := {}

static func mat(cls: String) -> StandardMaterial3D:
	if _mats.has(cls): return _mats[cls]
	var c: Array = CLASS[cls]
	var m := StandardMaterial3D.new()
	m.resource_name = "S_" + cls
	m.albedo_color = grey(1.0 / MEAN)
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.albedo_texture = load("res://textures/srf_%s.png" % cls)
	m.roughness_texture = m.albedo_texture
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_ALPHA
	m.roughness = c[2]
	m.metallic = c[0]
	m.metallic_specular = 0.45
	m.normal_enabled = true
	m.normal_texture = load("res://textures/srf_%s_n.png" % cls)
	m.normal_scale = c[1]
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mats[cls] = m
	return m

## A linear grey as the sRGB Color that Godot turns back into it (values over 1 carry through).
static func grey(v: float) -> Color:
	var s := 1.055 * pow(v, 1.0 / 2.4) - 0.055 if v > 0.0031308 else v * 12.92
	return Color(s, s, s)

## Put the shared materials on every "S_<class>" surface under root.
static func dress(root: Node) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (n as MeshInstance3D).mesh
		if mesh == null: continue
		for i in mesh.get_surface_count():
			var m := mesh.surface_get_material(i)
			if m == null or not String(m.resource_name).begins_with("S_"): continue
			mesh.surface_set_material(i, mat(String(m.resource_name).substr(2)))
