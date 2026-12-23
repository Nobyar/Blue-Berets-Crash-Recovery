class_name Surf
## Shared surface materials for the built objects (vehicles, camp, buildings): models made by tools/meshkit.py carry only
## a material name "S_<class>"; dress() swaps in the class's one shared material, so everything of a class draws together
## after Mk.merge_static. The colour, occlusion and grime are in the vertex colours; the tiles (tools/gen_surfaces.py)
## add the wear, the roughness (albedo alpha) and the relief. UVs are baked in metres, one lookup per map.

const MEAN := 0.42   # the tiles' average linear brightness (gen_surfaces.py), divided back out here
const CLASS := {   # [metallic, normal strength, roughness multiplier]
	"paint": [0.12, 0.8, 1.0], "steel": [0.7, 0.8, 1.0], "rubber": [0.0, 0.8, 1.0], "canvas": [0.0, 0.9, 1.0], "plastic": [0.0, 0.7, 1.0],
	"concrete": [0.0, 1.0, 1.0], "plaster": [0.0, 1.0, 1.0], "wood": [0.0, 0.9, 1.0], "thatch": [0.0, 1.0, 1.0],
}
static var _mats := {}

static func mat(cls: String) -> StandardMaterial3D:
	if _mats.has(cls): return _mats[cls]
	var m := StandardMaterial3D.new()
	m.resource_name = "S_" + cls
	if cls == "glass":   # window panes: dark, smooth, no tile
		m.vertex_color_use_as_albedo = true; m.vertex_color_is_srgb = true
		m.roughness = 0.08; m.metallic = 0.4; m.metallic_specular = 0.7
		_mats[cls] = m
		return m
	var c: Array = CLASS[cls]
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
			if m == null: continue
			var nm := String(m.resource_name)
			if nm.begins_with("S_"): mesh.surface_set_material(i, mat(nm.substr(2)))
			elif nm == "chain": mesh.surface_set_material(i, chain())
			elif nm.begins_with("cloth"): _weave(m as BaseMaterial3D)

## Chain-link mesh: a cut-out tile, so it is drawn with the solid things (the grey see-through panes it replaces were sorted
## and blended one by one).
static func chain() -> StandardMaterial3D:
	if _mats.has("chain"): return _mats["chain"]
	var m := StandardMaterial3D.new()
	m.resource_name = "chain"
	m.albedo_color = Color(0.72, 0.73, 0.72)
	m.albedo_texture = load("res://textures/chain_link.png")
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.32
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.5; m.metallic = 0.4
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mats["chain"] = m
	return m

## Tent cloth keeps its own painted panels; the woven canvas tile is laid over it as a detail layer (UV2, in metres).
static func _weave(m: BaseMaterial3D) -> void:
	if m.detail_enabled: return
	m.detail_enabled = true
	m.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	m.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	m.detail_albedo = load("res://textures/srf_canvas.png")
	m.albedo_color = Color(m.albedo_color.srgb_to_linear() * (1.0 / MEAN), m.albedo_color.a).linear_to_srgb()   # the tile's own darkness divided out
