## Vegetation and ground rocks, baked from the browser game (tools/bake_plants.mjs): the same plant meshes, the same far
## scatter placements, and the same near-scatter rules (dense dressing streamed round the player, NearScatter in
## src/02_world.js, placed with the same hash so a bush stands in the same spot in both games).
extends Node3D

var mats: Array[ShaderMaterial] = []
var near_sets := []
var _leaf_mat: ShaderMaterial
var _meshes := []
var _geo_h := []   # mesh heights, for draw distance

func build(map_id: String) -> void:
	var f := FileAccess.open("res://data/plants_%s.bin" % map_id, FileAccess.READ)
	if f == null: push_warning("no plant data for " + map_id); return
	var buf := f.get_buffer(f.get_length())
	var hl := buf.decode_u32(0)
	var hdr: Dictionary = JSON.parse_string(buf.slice(4, 4 + hl).get_string_from_utf8())
	var base := 4 + hl
	_leaf_mat = _new_leaf_mat(0.0)
	for g in hdr.geos: _meshes.append(_mesh(buf, base, g))
	var cache := {}
	for s in hdr.far: _far(buf, base, s, cache)
	for s in hdr.near: _near_init(s)

func _floats(buf: PackedByteArray, base: int, off: float, n: int) -> PackedFloat32Array:
	var o := base + int(off)
	return buf.slice(o, o + n * 4).to_float32_array()

func _mesh(buf: PackedByteArray, base: int, g: Dictionary) -> ArrayMesh:
	var nv := int(g.nv)
	var p := _floats(buf, base, g.pos, nv * 3)
	var verts := PackedVector3Array(); verts.resize(nv)
	var miny := 1e9; var maxy := -1e9
	for i in nv:
		verts[i] = Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2])
		miny = minf(miny, verts[i].y); maxy = maxf(maxy, verts[i].y)
	_geo_h.append(maxy - miny)
	var idx := PackedInt32Array(); idx.resize(nv)
	for t in nv / 3:  # three.js winds front faces counter-clockwise, Godot clockwise
		idx[t * 3] = t * 3; idx[t * 3 + 1] = t * 3 + 2; idx[t * 3 + 2] = t * 3 + 1
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_INDEX] = idx
	if g.nrm >= 0:
		var q := _floats(buf, base, g.nrm, nv * 3)
		var nn := PackedVector3Array(); nn.resize(nv)
		for i in nv: nn[i] = Vector3(q[i * 3], q[i * 3 + 1], q[i * 3 + 2]).normalized()
		arr[Mesh.ARRAY_NORMAL] = nn
	if g.uv >= 0:
		var u := _floats(buf, base, g.uv, nv * 2)
		var uu := PackedVector2Array(); uu.resize(nv)
		for i in nv: uu[i] = Vector2(u[i * 2], u[i * 2 + 1])
		arr[Mesh.ARRAY_TEX_UV] = uu
	var cc := PackedColorArray(); cc.resize(nv)
	if g.col >= 0:
		var c := _floats(buf, base, g.col, nv * 3)
		for i in nv: cc[i] = Color(c[i * 3], c[i * 3 + 1], c[i * 3 + 2])
	else: cc.fill(Color.WHITE)
	arr[Mesh.ARRAY_COLOR] = cc
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

func _new_leaf_mat(fade: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/plant.gdshader")
	m.set_shader_parameter("atlas", load("res://textures/leaf_atlas.png"))
	m.set_shader_parameter("leaf_n", load("res://textures/leaf_n.png"))
	m.set_shader_parameter("fade_far", fade)
	mats.append(m)
	return m

func _mat_for(md: Dictionary, cache: Dictionary, fade: float = 0.0) -> Material:
	if md.kind == "leaf": return _leaf_mat if fade == 0.0 else _new_leaf_mat(fade)
	var key := JSON.stringify(md)
	if cache.has(key): return cache[key]
	var c: Array = md.col
	if md.kind != "plain" or c[2] > 0.9:   # the only near-white plain set is the snow lumps
		cache[key] = _stone_mat({"rock": 0, "ice": 1, "plain": 2}[md.kind])
		return cache[key]
	var m: StandardMaterial3D = Mk.mat(Color(c[0], c[1], c[2]), md.rough)
	m.vertex_color_use_as_albedo = true
	cache[key] = m
	return m

## What lies on top of the stones: dust, snow, moss.
const CAP := {"desert": 0.15, "antarctic": 0.75, "jungle": 0.6, "tundra": 0.6}

## Stones, ice and snow lumps wear the ground's own materials (shaders/stone.gdshader).
func _stone_mat(kind: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/stone.gdshader")
	var g: ShaderMaterial = get_parent().terrain_mat
	for k in ["mat_a", "mat_n", "tint_map", "half_map", "rock_col", "snow_col", "snow_cover"]:
		var v = g.get_shader_parameter(k)
		if v != null: m.set_shader_parameter(k, v)
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("cap", CAP.get(Core.map_id, 0.4))
	return m

var dens := 1.0          # Settings plant density (preset low 0.35, medium 0.65, high 1, ultra 1.4)
var far_mms: Array = []   # every far multimesh, thinned by visible_instance_count
var far_mis: Array = []   # [MultiMeshInstance3D, base draw distance, casts shadow] per far tile

## The preset's plant draw distance factor and whether far plants cast shadows (Settings.QUALITY prange / pshadow).
## The near dressing round the player keeps its own reach and shadows.
func set_quality(prange: float, pshadow: bool, relief: float = 1.0) -> void:
	for m in mats: m.set_shader_parameter("relief", 22.0 * relief)   # how far out leaf folds and veins are drawn
	for e in far_mis:
		var mi: MultiMeshInstance3D = e[0]
		mi.visibility_range_end = float(e[1]) * prange
		mi.visibility_range_end_margin = float(e[1]) * prange * 0.1
		# trees keep theirs on every preset (a tree without a shadow floats); bushes and grass only on the full ones
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if e[2] and (pshadow or float(e[1]) >= 1100.0) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## The density setting (buildScatter(dens) in 02_world.js): far placements were baked at density 1 in random order, so
## showing the first dens-share of each tile thins them evenly; near scatter uses min(dens, 1.15) of its rate.
func set_density(d: float) -> void:
	dens = maxf(0.05, d)
	for mm in far_mms:
		mm.visible_instance_count = -1 if dens >= 1.0 else maxi(0, int(mm.instance_count * dens))
	refill_near()
	var vis := 0; var tot := 0
	for mm in far_mms: tot += mm.instance_count; vis += mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count
	print("plant density %.2f: far %d of %d" % [dens, vis, tot])

func _far(buf: PackedByteArray, base: int, s: Dictionary, cache: Dictionary) -> void:
	var n := int(s.n)
	if n == 0: return
	var mesh: ArrayMesh = _meshes[int(s.geo)]
	var h: float = _geo_h[int(s.geo)]
	var mat := _mat_for(s.mat, cache)
	var m := _floats(buf, base, s.m, n * 16)
	var cols := PackedFloat32Array()
	if s.c >= 0: cols = _floats(buf, base, s.c, n * 3)
	# split into map tiles so each tile is culled by distance (and left out of the shadow cascades) on its own; a tile
	# is about half the set's draw distance across. Whole map quarters (4x4) drew every bush in a quarter once any
	# corner of it was in range, and cast all of them into each shadow split.
	var vis := 260.0 if h < 0.8 else (520.0 if h < 2.5 else (1100.0 if h < 8.0 else 2400.0))
	var G := clampi(ceili(2.0 * Core.HALF / (vis * 0.5)), 4, 16)
	var tiles := {}
	for i in n:
		var o := i * 16
		var x := m[o + 12]; var z := m[o + 14]
		var key := clampi(int((x + Core.HALF) / (2.0 * Core.HALF) * G), 0, G - 1) + G * clampi(int((z + Core.HALF) / (2.0 * Core.HALF) * G), 0, G - 1)
		if not tiles.has(key): tiles[key] = []
		tiles[key].append(i)
	for key in tiles:
		var ids: Array = tiles[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = cols.size() > 0
		mm.mesh = mesh
		mm.instance_count = ids.size()
		for j in ids.size():
			var o: int = ids[j] * 16
			var b := Basis(Vector3(m[o], m[o + 1], m[o + 2]), Vector3(m[o + 4], m[o + 5], m[o + 6]), Vector3(m[o + 8], m[o + 9], m[o + 10]))
			mm.set_instance_transform(j, Transform3D(b, Vector3(m[o + 12], m[o + 13], m[o + 14])))
			if mm.use_colors:
				var c: int = ids[j] * 3
				mm.set_instance_color(j, Color(cols[c], cols[c + 1], cols[c + 2]))
		far_mms.append(mm)
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.visibility_range_end = vis
		mi.visibility_range_end_margin = vis * 0.1
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if s.shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		far_mis.append([mi, vis, bool(s.shadow)])
		add_child(mi)

# ---------------------------------------------------------------- near scatter
## A near set's ring is drawn as SECTORS quarters round the player, each culled on its own: as one mesh all of it was
## drawn whichever way the player looked, about two thirds of it off screen.
const SECTORS := 4
func _near_init(s: Dictionary) -> void:
	var mat := _mat_for(s.mat, {}, float(s.radius) if s.fade else 0.0)
	var mms := []
	for q in SECTORS:
		var mi := MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _meshes[int(s.geo)]
		mm.instance_count = 0
		mi.multimesh = mm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if s.shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mms.append(mm)
	near_sets.append({ "s": s, "mms": mms, "n": 0, "cx": 999999, "cz": 999999 })

## Refill every near set on the next update (after the crash furrow clears ground).
func refill_near() -> void:
	for ns in near_sets: ns.cx = 999999

## Microseconds of near-scatter refill per frame. A refill walks a few thousand grid cells in script, which on a phone
## is tens of milliseconds; done whole it was a hitch every few metres on foot and a stutter in a vehicle. Refills now
## run as jobs a few rows at a time and swap in when complete (the old ring stays up meanwhile).
const FILL_US := 1800

## Called every frame with the camera / player position. budget >= 10 fills every set that is due right now, whole
## (still shots, and the first fill after a site loads).
func update_near(c: Vector3, budget: int = 2) -> void:
	var now := budget >= 10
	for ns in near_sets:
		var s: Dictionary = ns.s
		var cell: float = s.cell
		var cx := roundi(c.x / (cell * 3.0))
		var cz := roundi(c.z / (cell * 3.0))
		if cx == ns.cx and cz == ns.cz: continue
		if ns.get("job") != null and not now: continue   # let the running refill finish, then catch up
		var first: bool = ns.cx == 999999 and int(ns.n) == 0
		ns.cx = cx; ns.cz = cz
		ns.job = _near_job(ns, c)
		if now or first: _near_run(ns, 1 << 40)
	# the set whose shown ring trails furthest (for its size) goes first
	var jobs: Array = near_sets.filter(func(x): return x.get("job") != null)
	if jobs.is_empty(): return
	jobs.sort_custom(func(x, y): return _trail(x, c) > _trail(y, c))
	var t_end := Time.get_ticks_usec() + FILL_US
	for ns in jobs:
		if Time.get_ticks_usec() >= t_end: break
		_near_run(ns, t_end)

func _trail(ns: Dictionary, c: Vector3) -> float:
	var f = ns.get("fc")
	if f == null: return 9.0
	return Vector2(c.x - f.x, c.z - f.z).length() / float(ns.s.radius)

func _near_job(ns: Dictionary, c: Vector3) -> Dictionary:
	var s: Dictionary = ns.s
	var R: float = s.radius
	var cell: float = s.cell
	var prob: float = s.prob * minf(dens, 1.15)
	var maxn := ceili(PI * pow(R / cell, 2) * prob * 1.25) + 16
	var out := PackedFloat32Array()
	out.resize(maxn * 12)
	var outs := []
	for q in SECTORS: outs.append(out.duplicate())
	return {"c": c, "prob": prob, "maxn": maxn, "outs": outs, "ns": PackedInt32Array([0, 0, 0, 0]), "lo": INF, "hi": -INF, "n": 0,
		"i0": floori((c.x - R) / cell), "i1": ceili((c.x + R) / cell), "j": floori((c.z - R) / cell), "j1": ceili((c.z + R) / cell)}

## Work on a set's refill job, a row at a time, until the clock passes t_end; swap it in once every row is done.
func _near_run(ns: Dictionary, t_end: int) -> void:
	var jb: Dictionary = ns.job
	var s: Dictionary = ns.s
	var R: float = s.radius
	var cell: float = s.cell
	var prob: float = jb.prob
	var seed: int = int(s.seed)
	var mask: Array = s.mask
	var s0: float = s.s0
	var s1: float = s.s1
	var c: Vector3 = jb.c
	var outs: Array = jb.outs
	var cnt: PackedInt32Array = jb.ns
	var lo: float = jb.lo
	var hi: float = jb.hi
	var n: int = jb.n
	var maxn: int = jb.maxn
	var R2 := R * R
	var j: int = jb.j
	var j1: int = jb.j1
	var i0: int = jb.i0
	var i1: int = jb.i1
	while j <= j1 and n < maxn:
		for i in range(i0, i1 + 1):
			if n >= maxn: break
			var h := Core.hash2(i + seed * 131, j - seed * 17)
			if h > prob: continue
			var x := (i + Core.hash2(i, j + seed)) * cell
			var z := (j + Core.hash2(i + seed, j)) * cell
			if (x - c.x) * (x - c.x) + (z - c.z) * (z - c.z) > R2 or absf(x) > Core.EDGE or absf(z) > Core.EDGE: continue
			if not mask[Core.biome_at(x, z)]: continue
			if Core.in_pad(x, z, 0.6) or (not Core.CLEARS.is_empty() and Core.in_clear(x, z)): continue
			var sc := lerpf(s0, s1, h / prob)
			var a := h * 97.0
			var ca := cos(a) * sc; var sa := sin(a) * sc
			var y := Core.height_at(x, z) - sc * 0.05
			lo = minf(lo, y); hi = maxf(hi, y)
			var q := (1 if x > c.x else 0) + (2 if z > c.z else 0)
			var o := cnt[q] * 12
			cnt[q] += 1
			# rows of the 3x4 matrix (Godot multimesh buffer layout): rotation about Y, uniform scale
			var out: PackedFloat32Array = outs[q]
			out[o] = ca; out[o + 1] = 0.0; out[o + 2] = sa; out[o + 3] = x
			out[o + 4] = 0.0; out[o + 5] = sc; out[o + 6] = 0.0; out[o + 7] = y
			out[o + 8] = -sa; out[o + 9] = 0.0; out[o + 10] = ca; out[o + 11] = z
			n += 1
		j += 1
		if Time.get_ticks_usec() >= t_end: break
	jb.j = j; jb.n = n; jb.ns = cnt; jb.lo = lo; jb.hi = hi
	if j <= j1 and n < maxn: return
	for q in SECTORS:
		var out: PackedFloat32Array = outs[q]
		out.resize(cnt[q] * 12)
		var mm: MultiMesh = ns.mms[q]
		mm.instance_count = cnt[q]
		if cnt[q] == 0: continue
		mm.buffer = out
		# its bounds: the quarter of the ring, plus a plant's own size
		var pad: float = (mm.mesh.get_aabb().size.length()) * s1
		mm.custom_aabb = AABB(Vector3(c.x if q & 1 else c.x - R, lo, c.z if q & 2 else c.z - R), Vector3(R, hi - lo, R)).grow(pad)
	ns.n = n
	ns.job = null
	ns.fc = jb.c   # where the ring now shown is centred

var _gust := 0.0
var _gust_dir := Vector2(0.8, 0.6)
## A blast going past (mission._gust): every plant whipped hard along dir, dying away over a few seconds.
func gust(dir: Vector2, pw: float) -> void:
	_gust = maxf(_gust, clampf(pw, 0.2, 1.3) * 7.0)
	_gust_dir = dir.normalized() if dir.length() > 0.01 else _gust_dir

func tick(time_s: float) -> void:
	var dt := clampf(time_s - _last_t, 0.0, 0.1); _last_t = time_s
	if _gust > 0.0 or _gust_was:
		_gust = maxf(0.0, _gust - dt * _gust * 0.9 - dt * 0.2)
		for m in mats:
			m.set_shader_parameter("sway", 1.0 + _gust)
			m.set_shader_parameter("wind_dir", Vector2(0.8, 0.6).lerp(_gust_dir, clampf(_gust, 0.0, 1.0)))
		_gust_was = _gust > 0.0
	for m in mats: m.set_shader_parameter("time_s", time_s)
var _last_t := 0.0
var _gust_was := false
