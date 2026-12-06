class_name Viewmodel
## First-person weapon models, exported from the browser game itself (tools/bake_viewmodels.mjs): the M4A1 with red dot,
## the Mk11 marksman rifle, the M17, the knife, the DEW-7, the designator and the RAD-7, each with gloved hands and
## sleeves. models/vm.json holds each one's aimed pose and the names of its moving parts (magazine, sight, glow...).

static var _meta := {}

static func meta(id: String) -> Dictionary:
	if _meta.is_empty():
		var f := FileAccess.open("res://models/vm.json", FileAccess.READ)
		_meta = JSON.parse_string(f.get_as_text())
	return _meta.get(id, {})

static func build(id: String) -> Node3D:
	var g: Node3D = load("res://models/vm_%s.glb" % id).instantiate()
	var md := meta(id)
	for mi in g.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.layers = 2
		# cloth, gloves and polymer: little specular, or a bright sun washes the black sleeves out to tan
		for i in m.mesh.get_surface_count():
			var bm := m.mesh.surface_get_material(i) as BaseMaterial3D
			if bm and bm.metallic < 0.3 and bm.roughness > 0.55:
				var d := bm.duplicate() as BaseMaterial3D
				d.metallic_specular = 0.12
				m.set_surface_override_material(i, d)
	# give parts that glow their own material so they can be driven without touching the shared ones
	for k in ["glow", "lamp", "dot"]:
		var n := part(g, k)
		if n is MeshInstance3D and (n as MeshInstance3D).mesh:
			var mat := (n as MeshInstance3D).mesh.surface_get_material(0)
			if mat: (n as MeshInstance3D).material_override = mat.duplicate()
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
