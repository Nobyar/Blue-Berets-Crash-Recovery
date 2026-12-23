extends Node
## Builds every body the game draws (models/people/<key>.res, see scripts/people.gd) from the part builders: OpBody for the
## team, ReptBody and the browser game's exported parts (models/alien_*.glb, models/op_*.glb: sources only, not shipped)
## for the rest. Per body: all parts welded into one skinned mesh, sleeves / trousers / skin blended across the joints,
## what each surface is made of and how much light reaches it (ambient occlusion, traced here) written into the vertices,
## and distance detail levels.
##   xvfb-run -a godot --path godot --rendering-driver opengl3 res://tools/bake_people.tscn [-- op_lead reptilian ...]
const ALL := ["op_lead", "op_a1", "op_a2", "op_a3", "op_tech", "grey", "insectoid", "reptilian", "reptilian_brute", "nordic"]
## Ambient occlusion: rays per vertex and their reach in metres (scaled by body height / 1.8).
const RAYS := 26
const FULL := 70000   # triangles in the nearest level at most
const REACH := 0.3
## Joints that bend smoothly: [body-side part, far part, half width of the blend in metres].
const BLEND := [["limb0", "limb1", 0.05], ["limb2", "limb3", 0.05], ["limb4", "limb5", 0.065], ["limb6", "limb7", 0.065]]

func _ready() -> void:
	var keys := OS.get_cmdline_user_args()
	if keys.is_empty(): keys = PackedStringArray(ALL)
	for k in keys: bake(k)
	OpBody._cache.clear(); ReptBody._skins.clear(); People.clear()
	get_tree().quit()

# ---------------------------------------------------------------- the browser game's exported parts
## One mesh per part, one surface per material.
static func merge(root: Node3D) -> ArrayMesh:
	var by_mat := {}
	for x in root.find_children("*", "MeshInstance3D", true, false) + ([root] if root is MeshInstance3D else []):
		var mi := x as MeshInstance3D
		if mi.mesh == null: continue
		var xf := rel(mi, root)
		for si in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(si)
			if not by_mat.has(mat):
				var st0 := SurfaceTool.new(); st0.begin(Mesh.PRIMITIVE_TRIANGLES)
				by_mat[mat] = st0
			# pieces without colours of their own would come out black once merged with one that has them
			var ar := mi.mesh.surface_get_arrays(si)
			if ar[Mesh.ARRAY_COLOR] == null:
				var wh := PackedColorArray(); wh.resize((ar[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()); wh.fill(Color.WHITE)
				ar[Mesh.ARRAY_COLOR] = wh
			var pm := ArrayMesh.new()
			pm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ar)
			(by_mat[mat] as SurfaceTool).append_from(pm, 0, xf)
	var am := ArrayMesh.new()
	for mat in by_mat:
		var st: SurfaceTool = by_mat[mat]
		st.set_material(mat)
		st.deindex(); st.index()   # corners shared, so the distance levels can be made and the file is a third of the size
		st.commit(am)
	return am

static func rel(n: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t

## {part: mesh}, and the moving bits {name: [part, place, scale, mesh]}.
static func parts_of(key: String) -> Array:
	var out := {}
	var live := {}
	var op := key.begins_with("op_")
	var scn := Core.scene("res://models/%s.glb" % (key if op else "alien_" + AlienRig.species_of(key)))
	var moving := {} if op else {"head": ["jaw", "mand0", "mand1", "hair"], "torso": ["wing0", "wing1"]}
	for n in scn.find_children("*", "Node3D", true, false):
		if not is_instance_valid(n): continue   # inside a moving bit already taken off
		var nm := str(n.name)
		if not (nm in ["torso", "head", "chest", "pelvis", "neck", "gun"] or nm.substr(0, nm.length() - 1) in ["limb", "hand", "foot", "boot", "tail", "xleg"]): continue
		if out.has(nm): continue
		for ln in moving.get(nm, []):
			var x := n.find_child(ln, true, false) as Node3D
			if x == null: continue
			var xf := rel(x, n)
			x.get_parent().remove_child(x)
			live[ln] = [nm, xf.origin, xf.basis.get_scale(), merge(x)]
			x.free()
		out[nm] = merge(n)
	scn.free()
	return [out, live]

# ---------------------------------------------------------------- one body
class Recorder:   # stands in for People.Body while a rig lays the parts out
	var at := {}
	var live := {}
	func has(p: String) -> bool: return live.has(p)
	func place(p: String, t: Transform3D) -> void: at[p] = t
	func hinge(p: String, turn: Vector3) -> void:
		var l: Array = live[p]
		at[p] = at[l[0]] * Transform3D(Basis.from_euler(turn).scaled_local(l[2]), l[1])
	func show_part(_p: String, _on: bool) -> void: pass

func bake(key: String) -> void:
	var t0 := Time.get_ticks_msec()
	var got := parts_of(key)
	var parts: Dictionary = got[0]
	var live: Dictionary = got[1]
	var op := key.begins_with("op_")
	var rig: RefCounted = OpRig.new() if op else AlienRig.new()
	var H: float
	if op:
		rig.setup(key.substr(3))
		parts = OpBody.parts(key.substr(3), parts, rig.M)
	else:
		rig.setup(key)
		if rig.kind == "reptilian":
			var tp := {}
			for nm in parts: tp[nm] = {"mesh": parts[nm]}
			ReptBody.rebuild(tp, rig.M)
			for nm in tp: parts[nm] = tp[nm].mesh
			for ln in live: live[ln][3] = ReptBody.reskin(live[ln][3], float(rig.M.head))
	H = rig.M.h
	var rec := Recorder.new()
	rec.live = live
	rig.body = rec
	rig.pts = rest_points(rig.M, op)
	var c := Char.new()
	c.pose = "stand"; c.stun = 1.0
	if op: (rig as OpRig).arrange(c, 0.0)
	else: (rig as AlienRig).arrange(c)
	c.free()
	for ln in live: parts[ln] = live[ln][3]
	var names := PackedStringArray()
	for nm in rec.at:
		if parts.has(nm): names.append(nm)
	weld(key, parts, live, rec.at, names, H, op)
	print("%s baked in %.1f s" % [key, (Time.get_ticks_msec() - t0) / 1000.0])

## The figure at rest: upright, legs straight down, arms straight and held clear of the body.
static func rest_points(M: Dictionary, op: bool) -> Array:
	var h: float = M.h
	var w: float = M.w
	var p := []; p.resize(15)
	var pel := 0.525 * h
	var ch := 0.31 * h
	p[2] = Vector3(0, pel, 0); p[1] = Vector3(0, pel + ch, -0.025 * h); p[0] = Vector3(0, pel + 0.42 * h, -0.03 * h - 0.01)
	var la := (OpBody.ARM.upper + OpBody.ARM.fore) * h / 1.8 if op else 0.316 * h * float(M.arm)
	var ku: float = OpBody.ARM.upper / (OpBody.ARM.upper + OpBody.ARM.fore) if op else 0.5
	var kt: float = OpBody.LEG.thigh / (OpBody.LEG.thigh + OpBody.LEG.shin) if op else 0.5
	for s in 2:
		var sd := -1.0 if s == 0 else 1.0
		var sh := Vector3(sd * 0.105 * h * w, pel + 0.29 * h, -0.025 * h)
		var d := Vector3(sd * 0.62, -0.78, -0.12).normalized()
		p[3 + s] = sh; p[7 + s] = sh + d * la; p[5 + s] = sh + d * la * ku
		var hip := Vector3(sd * 0.055 * h * w, pel - 0.01, 0)
		var ft := Vector3(sd * 0.06 * h * w, 0, 0)
		p[9 + s] = hip; p[13 + s] = ft; p[11 + s] = hip.lerp(ft, kt)
	return p

func weld(key: String, parts: Dictionary, live: Dictionary, at: Dictionary, names: PackedStringArray, H: float, op: bool) -> void:
	var idx := {}
	for i in names.size(): idx[names[i]] = i
	var link := {}   # part -> [other part, metres past the joint is toward the other: sign, joint at +1 / -1 half length]
	for b in BLEND:
		if idx.has(b[0]) and idx.has(b[1]):
			link[b[0]] = [b[1], b[2] * H / 1.8, 1.0]; link[b[1]] = [b[0], b[2] * H / 1.8, -1.0]
	for i in 12:   # the tail bends as one
		var a := "tail%d" % i; var b := "tail%d" % (i + 1)
		if idx.has(a) and idx.has(b): link["%s+" % a] = b; link["%s-" % b] = a
	# buckets: "body" (one material), "glass" (see-through wings), one per printed patch
	var bk := {}
	var boxes := []
	for i in names.size():
		var nm := names[i]
		var X: Transform3D = at[nm]
		var sc := X.basis.get_scale()
		var nb := X.basis.inverse().transposed()
		var m: ArrayMesh = parts[nm]
		boxes.append(m.get_aabb())
		# where the far joint of a limb is, in its own units
		var box := m.get_aabb()
		for si in m.get_surface_count():
			var mt := m.surface_get_material(si)
			var S := look_of(key, mt)
			var kind: String = "print%d" % mt.get_instance_id() if People.is_print(mt) else ("glass" if S.has("alpha") else "body")
			if not bk.has(kind): bk[kind] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "uv": PackedVector2Array(),
				"uv2": PackedVector2Array(), "c0": PackedFloat32Array(), "c1": PackedFloat32Array(), "b": PackedInt32Array(), "w": PackedFloat32Array(), "i": PackedInt32Array(), "mat": mt, "gun": PackedByteArray()}
			var B: Dictionary = bk[kind]
			var ar := m.surface_get_arrays(si)
			var V: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
			var N: PackedVector3Array = ar[Mesh.ARRAY_NORMAL]
			var Q = ar[Mesh.ARRAY_COLOR]
			var U = ar[Mesh.ARRAY_TEX_UV]
			var I = ar[Mesh.ARRAY_INDEX]
			if I == null: I = PackedInt32Array(range(V.size()))
			var b0: int = B.v.size()
			var off := Vector3(fposmod(i * 0.37, 1.0), fposmod(i * 0.61, 1.0), fposmod(i * 0.83, 1.0))   # no two parts start the pattern at the same spot
			var bends: bool = S.get("bends", true)
			var skirt: bool = key == "nordic" and nm == "torso" and mt is StandardMaterial3D and (mt as StandardMaterial3D).cull_mode == BaseMaterial3D.CULL_DISABLED
			for v in V.size():
				var p: Vector3 = X * V[v]
				var n := (nb * N[v]).normalized()
				# a skirt is one open sheet the browser game drew from both sides: here its outside has to face out
				if skirt and p.y < 0.5 * H and n.dot(Vector3(p.x, 0.0, p.z)) < 0.0: n = -n
				B.v.append(p); B.n.append(n)
				var q: Color = Q[v] if Q != null else Color.WHITE
				var col: Color = S.col
				B.c.append(Color(col.r * q.r, col.g * q.g, col.b * q.b, 1.0))
				B.uv.append(U[v] if kind.begins_with("print") and U != null else Vector2(S.rough, S.metal))
				B.uv2.append(Vector2(S.glow, S.sheen))
				B.c0.append_array(PackedFloat32Array([V[v].x * sc.x + off.x, V[v].y * sc.y + off.y, V[v].z * sc.z + off.z, float(S.layer) + clampf(S.relief, 0.0, 0.98)]))
				var rn := (X.basis.transposed() * n).normalized() if skirt else Vector3(N[v].x / sc.x, N[v].y / sc.y, N[v].z / sc.z).normalized()
				# dust lies low on the body, on what faces up, on knees and elbows
				var low := 1.0 - smoothstep(0.02, 0.62, p.y / H)
				var du := clampf(float(S.dust) * (low * low * 1.25 + 0.12 + 0.25 * maxf(n.y, 0.0)), 0.0, 1.0)
				B.c1.append_array(PackedFloat32Array([rn.x, rn.y, rn.z, du]))
				var other := i
				var wo := 0.0
				if bends:
					var root: String = ("chest" if op else "torso") if nm in ["limb0", "limb2"] else (("pelvis" if op else "torso") if nm in ["limb4", "limb6"] else "")
					if op and root != "" and V[v].y < 0.0:
						var Lr: float = (OpBody.LEN[int(nm.right(1))] if op else float(AlienRig.meta()[key].len[int(nm.right(1))])) * 0.5
						var before: float = (-Lr - V[v].y) * sc.y   # metres short of the joint, inside the body
						wo = 0.6 * smoothstep(-0.05 * H / 1.8, 0.05 * H / 1.8, before)
						other = idx[root]
					if wo == 0.0 and link.has(nm):
						var l: Array = link[nm]
						var L: float = (OpBody.LEN[int(nm.right(1))] if op else float(AlienRig.meta()[key].len[int(nm.right(1))])) * 0.5
						var past: float = (V[v].y * float(l[2]) - L) * sc.y   # metres past the joint
						wo = smoothstep(-float(l[1]), float(l[1]), past)
						other = idx[l[0]]
					elif nm.begins_with("tail"):
						if V[v].y > 0.0 and link.has(nm + "+"): wo = smoothstep(0.0, 1.0, V[v].y); other = idx[link[nm + "+"]]
						elif V[v].y < 0.0 and link.has(nm + "-"): wo = smoothstep(0.0, 1.0, -V[v].y); other = idx[link[nm + "-"]]
				B.b.append_array(PackedInt32Array([i, other, 0, 0]))
				B.w.append_array(PackedFloat32Array([1.0 - wo, wo, 0.0, 0.0]))
				B.gun.append(1 if nm == "gun" else 0)
			for k in range(0, I.size(), 3):
				var a: int = b0 + I[k]; var b: int = b0 + I[k + 1]; var d: int = b0 + I[k + 2]
				if skirt and (B.v[b] - B.v[a]).cross(B.v[d] - B.v[a]).dot(B.n[a] + B.n[b] + B.n[d]) > 0.0:   # front faces wind clockwise
					var x := b; b = d; d = x
				B.i.append(a); B.i.append(b); B.i.append(d)
	print("  phase welded"); occlude(bk, H, op, 0.85 if key == "nordic" else 0.55); print("  phase shaded")
	var im := ImporterMesh.new()
	var order := bk.keys()
	order.sort_custom(func(a, b): return a == "body" and b != "body")
	# full floats: the web renderer (Godot 4.7 Compatibility) reads the half-float and byte custom formats wrongly
	var fmt := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	for k in order:
		var B: Dictionary = bk[k]
		var a := []; a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = B.v; a[Mesh.ARRAY_NORMAL] = B.n; a[Mesh.ARRAY_TEX_UV] = B.uv; a[Mesh.ARRAY_BONES] = B.b; a[Mesh.ARRAY_WEIGHTS] = B.w; a[Mesh.ARRAY_INDEX] = B.i
		var mat: Material = null
		if k == "body":
			a[Mesh.ARRAY_COLOR] = B.c; a[Mesh.ARRAY_TEX_UV2] = B.uv2; a[Mesh.ARRAY_CUSTOM0] = B.c0; a[Mesh.ARRAY_CUSTOM1] = B.c1
		else:
			mat = (B.mat as Material).duplicate()   # its own copy, or the file would point back into the source .glb
			mat.resource_path = ""
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, mat, k, fmt if k == "body" else 0)
	im.generate_lods(60.0, 25.0, [])
	if bk.body.i.size() / 3 > FULL: im = thinned(im)
	var am := im.get_mesh()
	var binds: Array[Transform3D] = []
	var bx: Array[AABB] = []
	for i in names.size():
		binds.append((at[names[i]] as Transform3D).affine_inverse()); bx.append(boxes[i])
	var lv := {}
	for ln in live: lv[ln] = [live[ln][0], live[ln][1], live[ln][2]]
	am.set_meta("bones", names); am.set_meta("binds", binds); am.set_meta("boxes", bx); am.set_meta("live", lv)
	var path: String = People.DIR % key
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var err := ResourceSaver.save(am, path, ResourceSaver.FLAG_COMPRESS)
	var lods := []
	var ba := im.get_surface_arrays(0)
	for l in im.get_surface_lod_count(0): lods.append("%d@%.3f" % [im.get_surface_lod_indices(0, l).size() / 3, im.get_surface_lod_size(0, l)])
	print("%s: %d surfaces %s, %d vertices, %d triangles, then %s; %d KB, err %d" % [key, order.size(), order, ba[Mesh.ARRAY_VERTEX].size(), ba[Mesh.ARRAY_INDEX].size() / 3, lods, FileAccess.get_file_as_bytes(path).size() / 1024, err])

## A mesh far finer than any screen shows starts from its first distance level under FULL triangles, without the vertices that no longer count.
func thinned(im: ImporterMesh) -> ImporterMesh:
	var out := ImporterMesh.new()
	for si in im.get_surface_count():
		var a := im.get_surface_arrays(si)
		var I: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for l in im.get_surface_lod_count(si):
			if I.size() / 3 <= FULL: break
			I = im.get_surface_lod_indices(si, l)
		var to := {}
		var from := PackedInt32Array()
		for k in I.size():
			if not to.has(I[k]): to[I[k]] = from.size(); from.append(I[k])
			I[k] = to[I[k]]
		var nv: int = a[Mesh.ARRAY_VERTEX].size()
		for t in Mesh.ARRAY_MAX:
			if t == Mesh.ARRAY_INDEX or a[t] == null: continue
			var src = a[t]
			var w: int = src.size() / nv
			var dst = src.duplicate(); dst.resize(from.size() * w)
			for v in from.size():
				for c in w: dst[v * w + c] = src[from[v] * w + c]
			a[t] = dst
		a[Mesh.ARRAY_INDEX] = I
		out.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, im.get_surface_material(si), im.get_surface_name(si), im.get_surface_format(si))
	out.generate_lods(60.0, 25.0, [])
	return out

## Light reaching every vertex, traced against the resting body (the rifle only shades itself: it moves about).
func occlude(bk: Dictionary, H: float, op: bool, open: float) -> void:
	var tm := []
	for g in 2:
		var F := PackedVector3Array()
		var B: Dictionary = bk.body
		for t in range(0, B.i.size(), 3):
			if B.gun[B.i[t]] == g: for k in 3: F.append(B.v[B.i[t + k]])
		var m := TriangleMesh.new()
		if F.size() > 0: m.create_from_faces(F)
		tm.append(m if F.size() > 0 else null)
	var dirs := []
	for r in RAYS:   # cosine-weighted over the hemisphere (Fibonacci spiral)
		var u := (r + 0.5) / RAYS
		var ph := r * 2.399963
		dirs.append(Vector3(cos(ph) * sqrt(u), sin(ph) * sqrt(u), sqrt(1.0 - u)))
	var reach := REACH * H / 1.8
	var B: Dictionary = bk.body
	var seen := {}
	for v in B.v.size():
		var p: Vector3 = B.v[v]
		var n: Vector3 = B.n[v]
		var ck := "%.4f %.4f %.4f %.1f %.1f %.1f" % [p.x, p.y, p.z, n.x, n.y, n.z]
		if not seen.has(ck):
			var T: TriangleMesh = tm[B.gun[v]]
			var x := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
			var y := n.cross(x)
			var o := p + n * 0.003
			var hit := 0.0
			for d: Vector3 in dirs:
				var h := T.intersect_ray(o, x * d.x + y * d.y + n * d.z)
				if h.is_empty(): continue
				var L: float = (h.position as Vector3).distance_to(o)
				if L < reach: hit += 1.0 - L / reach * 0.7
			seen[ck] = clampf(1.0 - hit / RAYS * 0.95, 0.12, 1.0)
		var c: Color = B.c[v]
		c.a = seen[ck] if op else lerpf(open, 1.0, seen[ck])   # an alien's joints open as it moves: no black rims there
		B.c[v] = c

# ---------------------------------------------------------------- what the exported parts are made of
## By species and the baked material's colour (hex): [layer, relief, roughness, metal, sheen, colour or null, glow]
const LOOK := {
	"nordic": {
		"e6c4aa": [People.SKIN, 0.16, 0.46, 0.0, 0.5, Color(0.86, 0.77, 0.71)],
		"1f2a3d": [People.STRAND, 0.4, 0.5, 0.0, 0.0, Color(0.25, 0.33, 0.5)],     # gown: heavy silk
		"c9ced6": [People.STRAND, 0.8, 0.4, 0.0, 0.3, Color(0.8, 0.81, 0.83)],      # silver hair
		"e0b84e": [People.METAL, 0.4, 0.28, 0.9, 0.0, Color(0.88, 0.72, 0.36)],
		"5e4426": [People.LEATHER, 0.7, 0.6, 0.0, 0.0, Color(0.46, 0.34, 0.22)],
		"2a5f9a": [People.PLAIN, 0.0, 0.1, 0.0, 0.0, null],
		"f2f1ec": [People.PLAIN, 0.0, 0.16, 0.0, 0.5, null],
		"050505": [People.PLAIN, 0.0, 0.1, 0.0, 0.0, null]},
	"grey": {
		"868e8d": [People.HIDE, 0.28, 0.4, 0.0, 0.8, Color(0.55, 0.585, 0.58)],     # skin: fine wrinkled, faintly moist
		"24262a": [People.CORDURA, 0.7, 0.6, 0.0, 0.0, Color(0.3, 0.315, 0.345)],
		"000000": [People.PLAIN, 0.0, 0.07, 0.0, 0.0, Color(0.015, 0.015, 0.02)],   # eyes: wet black
		"c9ccb8": [People.SKIN, 0.2, 0.3, 0.0, 0.3, null]},                         # teeth
	"insectoid": {
		"3d7426": [People.CHITIN, 0.85, 0.3, 0.2, -0.6, Color(0.36, 0.52, 0.24)],
		"0d1208": [People.CHITIN, 0.7, 0.34, 0.25, -0.35, Color(0.17, 0.2, 0.12)],
		"123a10": [People.CHITIN, 0.25, 0.1, 0.0, -0.5, Color(0.34, 0.92, 0.42), 0.45],   # compound eyes
		"a8e0a8": [People.CHITIN, 0.3, 0.15, 0.0, -0.8, null],                      # wings
		"9aa44a": [People.PLATES, 0.6, 0.4, 0.0, 0.3, null],
		"020302": [People.PLAIN, 0.0, 0.15, 0.0, 0.0, null]},
	"reptilian": {
		"546236": [People.SCALES, 0.95, 0.56, 0.0, 0.15, Color(0.44, 0.49, 0.29)],
		"968c60": [People.PLATES, 0.85, 0.5, 0.0, 0.3, Color(0.68, 0.63, 0.44)],
		"0f0d0a": [People.LEATHER, 0.35, 0.26, 0.1, 0.0, Color(0.14, 0.12, 0.1)],   # claws
		"15171a": [People.METAL, 0.8, 0.4, 0.8, 0.0, Color(0.34, 0.35, 0.38)],
		"4a0a10": [People.SKIN, 0.6, 0.28, 0.0, 1.0, Color(0.5, 0.14, 0.16)],       # mouth
		"d9d0ae": [People.STRAND, 0.25, 0.34, 0.0, 0.4, null],                      # teeth, spurs
		"050505": [People.PLAIN, 0.0, 0.12, 0.0, 0.0, null]}}

func look_of(key: String, m: Material) -> Dictionary:
	var sm := m as StandardMaterial3D
	var o := {"col": Color.WHITE, "rough": 0.8, "metal": 0.0, "layer": People.PLAIN, "relief": 0.5, "dust": 0.0, "sheen": 0.0, "glow": 0.0}
	if sm == null: return o
	o.col = sm.albedo_color; o.rough = sm.roughness; o.metal = sm.metallic
	if sm.has_meta("stuff"):
		o.merge(sm.get_meta("stuff"), true)
		return o
	if sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED: o.alpha = true
	if sm.emission_enabled and sm.emission_energy_multiplier * sm.emission.get_luminance() > 0.5:
		o.col = sm.emission; o.glow = sm.emission_energy_multiplier
	var hx := sm.albedo_color.to_html(false)
	var tb: Dictionary = LOOK.get(AlienRig.species_of(key), {})
	if tb.has(hx):
		var r: Array = tb[hx]
		o.layer = r[0]; o.relief = r[1]; o.rough = r[2]; o.metal = r[3]; o.sheen = r[4]
		if r.size() > 5 and r[5] != null: o.col = r[5]
		if r.size() > 6: o.glow = r[6]
	elif o.glow == 0.0: print("  %s: no look for %s rough %.2f metal %.2f glow %.2f" % [key, hx, o.rough, o.metal, o.glow])
	return o
