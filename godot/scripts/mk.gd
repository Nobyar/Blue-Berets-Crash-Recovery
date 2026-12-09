class_name Mk
## Small mesh/material helpers used by every builder (all geometry in the game is generated: no imported art).

static var _mats := {}

static func mat(col: Color, rough: float = 0.8, metal: float = 0.0, key: String = "") -> StandardMaterial3D:
	var k := key if key != "" else "%s|%.2f|%.2f" % [col.to_html(), rough, metal]
	if _mats.has(k): return _mats[k]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	_mats[k] = m
	return m

static func emissive(col: Color, energy: float = 4.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col * 0.2
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m

static func tex(path: String) -> Texture2D:
	return load(path)

## Detailed fabric (tents, uniforms, bags).
static func fabric(col: Color, rough: float = 0.95) -> StandardMaterial3D:
	var k := "fab" + col.to_html()
	if _mats.has(k): return _mats[k]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.normal_enabled = true
	m.normal_texture = tex("res://textures/fabric_n.png")
	m.normal_scale = 0.15
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.6, 0.6, 0.6)
	_mats[k] = m
	return m

## Painted / bare metal with wear.
static func metal(col: Color, rough: float = 0.45, metal_k: float = 0.8) -> StandardMaterial3D:
	var k := "met%s%.2f%.2f" % [col.to_html(), rough, metal_k]
	if _mats.has(k): return _mats[k]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal_k
	m.roughness_texture = tex("res://textures/metal_rough.png")
	m.normal_enabled = true
	m.normal_texture = tex("res://textures/metal_n.png")
	m.normal_scale = 0.3
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.8, 0.8, 0.8)
	_mats[k] = m
	return m

static func rock(col: Color) -> StandardMaterial3D:
	var k := "rock" + col.to_html()
	if _mats.has(k): return _mats[k]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.albedo_texture = tex("res://textures/rock_a.png")
	m.roughness = 0.88
	m.normal_enabled = true
	m.normal_texture = tex("res://textures/rock_n.png")
	m.normal_scale = 1.2
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.25, 0.25, 0.25)
	m.vertex_color_use_as_albedo = false
	_mats[k] = m
	return m

static func box(parent: Node3D, size: Vector3, m: Material, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return inst(parent, b, m, pos, rot)

static func cyl(parent: Node3D, r_top: float, r_bot: float, h: float, m: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, seg: int = 16) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return inst(parent, c, m, pos, rot)

static func sphere(parent: Node3D, r: float, m: Material, pos := Vector3.ZERO, scl := Vector3.ONE, seg: int = 16) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2
	s.radial_segments = seg
	s.rings = maxi(4, seg / 2)
	var mi := inst(parent, s, m, pos)
	mi.scale = scl
	return mi

static func capsule(parent: Node3D, r: float, h: float, m: Material, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = maxf(h, r * 2.0)
	c.radial_segments = 12
	c.rings = 4
	return inst(parent, c, m, pos, rot)

static func inst(parent: Node3D, mesh: Mesh, m: Material, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if m: mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

## Surface of revolution around Y from a [r, y] profile (craft hulls, domes, dish).
static func lathe(profile: Array, seg: int = 48) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		for k in profile.size() - 1:
			var p0: Array = profile[k]
			var p1: Array = profile[k + 1]
			var v00 := Vector3(cos(a0) * p0[0], p0[1], sin(a0) * p0[0])
			var v01 := Vector3(cos(a1) * p0[0], p0[1], sin(a1) * p0[0])
			var v10 := Vector3(cos(a0) * p1[0], p1[1], sin(a0) * p1[0])
			var v11 := Vector3(cos(a1) * p1[0], p1[1], sin(a1) * p1[0])
			st.set_uv(Vector2(float(i) / seg, float(k) / profile.size()))
			st.add_vertex(v00); st.add_vertex(v10); st.add_vertex(v01)
			st.add_vertex(v01); st.add_vertex(v10); st.add_vertex(v11)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()

## A lumpy rock: an icosphere-ish sphere pushed around by noise.
static func rock_mesh(seed: int, r: float = 1.0, flat: float = 0.7) -> ArrayMesh:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2
	sm.radial_segments = 14
	sm.rings = 8
	var arr := sm.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var o := Vector3(rng.randf() * 10, rng.randf() * 10, rng.randf() * 10)
	for i in v.size():
		var p := v[i]
		var n := p.normalized()
		var k := 0.75 + 0.5 * Core.vnoise(n.x * 2.2 + o.x, n.z * 2.2 + n.y * 1.7 + o.z) + 0.18 * Core.vnoise(n.x * 6 + o.y, n.y * 6 + n.z * 3)
		# facet: snap a little toward a few planes for a fractured look
		p = n * r * k
		p.y *= flat
		if p.y < -0.25 * r: p.y = -0.25 * r
		v[i] = p
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = null
	arr[Mesh.ARRAY_TANGENT] = null
	var st := SurfaceTool.new()
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	st.create_from(am, 0)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()

## Merge a node tree of MeshInstance3Ds into a single ArrayMesh (one surface per material) — for MultiMesh props.
static func merge(root: Node3D) -> ArrayMesh:
	var by_mat := {}
	_collect(root, Transform3D.IDENTITY, by_mat, true)
	var out := ArrayMesh.new()
	for m in by_mat:
		var st: SurfaceTool = by_mat[m]
		st.generate_tangents()
		st.commit(out)
		out.surface_set_material(out.get_surface_count() - 1, m)
	return out

static func _collect(n: Node, xf: Transform3D, by_mat: Dictionary, is_root: bool) -> void:
	var t := xf if is_root else xf * (n as Node3D).transform
	if n is MeshInstance3D and n.mesh:
		var mi := n as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var m: Material = mi.material_override if mi.material_override else mi.mesh.surface_get_material(s)
			if not by_mat.has(m):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				by_mat[m] = st
			(by_mat[m] as SurfaceTool).append_from(mi.mesh, s, t)
	for c in n.get_children():
		if c is Node3D: _collect(c, t, by_mat, false)

## Draw-call merge for a built model that does not move in parts: every visible MeshInstance3D under root (except under
## the nodes in skip) is baked into one mesh per material (and shadow setting, and CELL-metre block, so a model spread
## over the map still culls by area), and the separate parts are freed. Each part was one draw call per surface per
## pass (plus one per shadow split); a 4x4 was 100+ of them. classify(part, transform in root) can name a group a part
## belongs to (kept apart, set as the merged node's "tag" meta). Returns [parts before, merged surfaces after].
const MERGE_CELL := 48.0
static func merge_static(root: Node3D, skip: Array = [], classify: Callable = Callable()) -> Array:
	var skip_set := {}
	for n in skip: if n: skip_set[n] = true
	var groups := {}   # key -> [SurfaceTool, material, cast_shadow, cell]
	var done: Array = []
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var it: Array = stack.pop_back()
		var n: Node = it[0]
		var xf: Transform3D = it[1]
		if skip_set.has(n): continue
		if n is Node3D and n != root and not (n as Node3D).visible: continue
		for ch in n.get_children():
			if ch is Node3D: stack.append([ch, xf * (ch as Node3D).transform])
		if not (n is MeshInstance3D): continue
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.skin != null: continue
		var ok := true
		for si in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_primitive_type(si) != Mesh.PRIMITIVE_TRIANGLES: ok = false
		if not ok: continue
		var c := xf.origin
		var cell := Vector2i(floori(c.x / MERGE_CELL), floori(c.z / MERGE_CELL))
		var tag: String = classify.call(mi, xf) if classify.is_valid() else ""
		for si in mi.mesh.get_surface_count():
			var m := mi.get_active_material(si)
			var fmt: int = (mi.mesh as ArrayMesh).surface_get_format(si) if mi.mesh is ArrayMesh else 0
			fmt &= (Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TANGENT | Mesh.ARRAY_FORMAT_COLOR | Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_TEX_UV2)
			var key := "%d|%d|%d|%s|%s" % [m.get_instance_id() if m else 0, fmt, mi.cast_shadow, cell, tag]
			if not groups.has(key):
				var st := SurfaceTool.new()
				groups[key] = [st, m, mi.cast_shadow, cell, 0, tag]
			var g: Array = groups[key]
			(g[0] as SurfaceTool).append_from(mi.mesh, si, xf)
			g[4] += 1
		done.append(mi)
	var by_mi := {}   # one MeshInstance3D per (shadow setting, cell)
	var after := 0
	for k in groups:
		var g: Array = groups[k]
		var mk := "%d|%s|%s" % [g[2], g[3], g[5]]
		if not by_mi.has(mk):
			var nm := MeshInstance3D.new(); nm.mesh = ArrayMesh.new(); nm.cast_shadow = g[2]; nm.name = "merged"
			nm.set_meta("tag", g[5])
			root.add_child(nm)
			by_mi[mk] = nm
		var mi2: MeshInstance3D = by_mi[mk]
		var am: ArrayMesh = mi2.mesh
		(g[0] as SurfaceTool).commit(am)
		am.surface_set_material(am.get_surface_count() - 1, g[1])
		after += 1
	for mi in done:
		if mi.get_child_count() > 0: (mi as MeshInstance3D).mesh = null   # other parts hang off it: keep it as their pivot
		else:
			mi.get_parent().remove_child(mi)
			mi.queue_free()
	return [done.size(), after]
