class_name OpBody
extends RefCounted
## Sculpted operator body parts, built in code at real human proportions, that take the place of the browser game's
## baked tube limbs (models/op_<role>.glb). Each part keeps the frame OpRig places it in:
##   limbs: centred on the bone, -Y toward the body, +Y out along the bone, +Z the front (biceps, knee), +X the right.
##   hands: origin at the wrist, +Y out along the forearm, the palm facing +Z.
## Materials are the baked operator's own (uniform, gloves, pads), so every role keeps its look and colours.
## Everything is cached per role, so a squad costs one build per role.

## Bone lengths in metres for a 1.8 m operator (anthropometric averages, shoulder joint to wrist and hip to sole).
const ARM := {"upper": 0.31, "fore": 0.263}
const LEG := {"thigh": 0.43, "shin": 0.5}   # hip joint to knee, knee to the sole
## The eight limbs' bone lengths in OpRig.LIMBS order.
const LEN := [0.31, 0.263, 0.31, 0.263, 0.43, 0.5, 0.43, 0.5]
## Mesh resolution (around, along): the bodies carry their own distance detail levels (tools/bake_people.gd), so near figures can afford it.
const SEG := 20

static var _cache := {}

## role -> {part name: ArrayMesh, "len": {limb index: bone length}}
static func parts(role: String, baked: Dictionary, meta := {}) -> Dictionary:
	if _cache.has(role): return _cache[role]
	var M := _mats(baked)
	var out := {"len": {}}
	for i in 4:
		var sd := -1.0 if i < 2 else 1.0   # limb0/1 left arm, limb2/3 right arm (+X is the operator's right)
		out["limb%d" % i] = upper_arm(M, sd) if i % 2 == 0 else forearm(M, sd, i == 1)
		out.len[i] = ARM.upper if i % 2 == 0 else ARM.fore
	for i in range(4, 8):
		var sd := -1.0 if i < 6 else 1.0     # limb4/5 left leg, limb6/7 right leg
		out["limb%d" % i] = thigh(M, sd, i == 4) if i % 2 == 0 else shin(M, sd)
		out.len[i] = LEG.thigh if i % 2 == 0 else LEG.shin
	out["chest"] = chest(M, baked, meta, role)
	out["pelvis"] = pelvis(M, baked, meta)
	if baked.has("head"): out["head"] = head_gear(M, baked.head, role)
	out["gun"] = rifle(M)
	out["neck"] = neck(M, baked)
	out["boot0"] = boot(M, -1.0)
	out["boot1"] = boot(M, 1.0)
	out["hand0"] = glove(M, 1.0)
	out["hand1"] = glove(M, -1.0)
	_cache[role] = out
	return out

## What each piece of kit is made of (People.stuff): colour, roughness, metal, detail layer, relief, ground dust. The
## team's dark slate uniform as before, light enough for its weave, camouflage and stitching to read in daylight.
static func _mats(b: Dictionary) -> Dictionary:
	var skin := Color(0.6, 0.45, 0.35)
	var nk: ArrayMesh = b.get("neck")
	if nk and nk.surface_get_material(0) is StandardMaterial3D: skin = (nk.surface_get_material(0) as StandardMaterial3D).albedo_color
	return {
		"shirt": People.stuff("shirt", Color(0.47, 0.49, 0.515), 0.93, 0.0, People.RIPSTOP, 0.8, 0.25),
		"pants": People.stuff("pants", Color(0.45, 0.468, 0.49), 0.93, 0.0, People.RIPSTOP, 0.8, 0.45),
		"nylon": People.stuff("nylon", Color(0.4, 0.415, 0.435), 0.88, 0.0, People.CORDURA, 0.85, 0.3),
		"molle": People.stuff("molle", Color(0.375, 0.39, 0.41), 0.88, 0.0, People.CORDURA, 0.85, 0.3),
		"strap": People.stuff("strap", Color(0.32, 0.33, 0.345), 0.85, 0.0, People.WEBBING, 0.8, 0.25),
		"holster": People.stuff("holster", Color(0.33, 0.34, 0.35), 0.62, 0.0, People.PLAIN, 0.8, 0.25),
		"hard": People.stuff("hard", Color(0.31, 0.32, 0.335), 0.58, 0.0, People.PLAIN, 0.8, 0.4),
		"shell": People.stuff("shell", Color(0.42, 0.435, 0.455), 0.78, 0.0, People.RIPSTOP, 0.45, 0.2),
		"glove": People.stuff("glove", Color(0.38, 0.38, 0.385), 0.8, 0.0, People.LEATHER, 0.7, 0.3),
		"leather": People.stuff("leather", Color(0.54, 0.46, 0.36), 0.72, 0.0, People.LEATHER, 0.8, 0.4),
		"sole": People.stuff("sole", Color(0.2, 0.195, 0.19), 0.9, 0.0, People.PLAIN, 0.9, 0.8),
		"metal": People.stuff("metal", Color(0.36, 0.365, 0.38), 0.46, 0.65, People.METAL, 0.7, 0.08),
		"poly": People.stuff("poly", Color(0.32, 0.328, 0.34), 0.62, 0.0, People.PLAIN, 0.8, 0.1),
		"skin": People.stuff("skin" + skin.to_html(), skin_tone(skin), 0.56, 0.0, People.SKIN, 0.6, 0.0, 1.0),
	}

## The browser game's skin tones brought up to how light real skin is (they went muddy in Godot's daylight).
static func skin_tone(c: Color) -> Color:
	var k := 0.62 if c.get_luminance() > 0.4 else 0.76
	var o := Color(pow(c.r, k), pow(c.g, k), pow(c.b, k))
	var l := o.get_luminance()
	return o.lerp(Color(l, l, l), 0.2)

# ---------------------------------------------------------------- geometry kernel
## Collects triangles per material; commit() gives one ArrayMesh with a surface per material.
class Mb:
	var surf := {}   # Material -> [verts, normals, uvs, indices, colours]
	var xf := Transform3D.IDENTITY
	var col := Callable()   # optional (local point) -> vertex colour for what grid() builds; white without it

	func _s(m: Material) -> Array:
		if not surf.has(m): surf[m] = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedInt32Array(), PackedColorArray()]
		return surf[m]

	## A grid of points rows x cols (cols wrap round when `wrap`), smooth normals pointing away from each row's centre.
	func grid(m: Material, P: Array, ctr: Array, wrap := true, cap0 := false, cap1 := false, inward := false) -> void:
		var S := _s(m)
		var rows := P.size()
		var cols: int = (P[0] as PackedVector3Array).size()
		var base: int = (S[0] as PackedVector3Array).size()
		var bs := xf.basis
		for i in rows:
			var row: PackedVector3Array = P[i]
			var c: Vector3 = ctr[i]
			for j in cols + (1 if wrap else 0):
				var jj := j % cols
				var jp := (jj + 1) % cols if wrap else mini(jj + 1, cols - 1)
				var jm := (jj - 1 + cols) % cols if wrap else maxi(jj - 1, 0)
				var du: Vector3 = row[jp] - row[jm]
				var dv: Vector3 = (P[mini(i + 1, rows - 1)] as PackedVector3Array)[jj] - (P[maxi(i - 1, 0)] as PackedVector3Array)[jj]
				var n := du.cross(dv)
				if n.length_squared() < 1e-14: n = row[jj] - c
				if (n.dot(row[jj] - c) < 0) != inward: n = -n
				S[0].append(xf * row[jj])
				S[1].append((bs * n).normalized())
				S[2].append(Vector2(float(j) / cols * 4.0, row[jj].y * 9.0))
				S[4].append(col.call(row[jj]) if col.is_valid() else Color.WHITE)
		var w := cols + (1 if wrap else 0)
		for i in rows - 1:
			for j in w - 1:
				var a := base + i * w + j
				_quad(S, a, a + 1, a + w + 1, a + w)
		if cap0: _cap(m, P[0], ctr[0], -(ctr[mini(1, rows - 1)] - ctr[0]))
		if cap1: _cap(m, P[rows - 1], ctr[rows - 1], ctr[rows - 1] - ctr[maxi(rows - 2, 0)])

	func _cap(m: Material, row: PackedVector3Array, c: Vector3, out_dir: Vector3) -> void:
		var S := _s(m)
		var n := (xf.basis * out_dir).normalized()
		var b0: int = (S[0] as PackedVector3Array).size()
		S[0].append(xf * c); S[1].append(n); S[2].append(Vector2(0.5, 0.5)); S[4].append(col.call(c) if col.is_valid() else Color.WHITE)
		for p in row:
			S[0].append(xf * p); S[1].append(n); S[2].append(Vector2(p.x, p.z) * 4.0); S[4].append(col.call(p) if col.is_valid() else Color.WHITE)
		for j in row.size():
			_tri(S, b0, b0 + 1 + j, b0 + 1 + (j + 1) % row.size())

	## Front faces wind clockwise in Godot: order each triangle against its vertex normals.
	func _tri(S: Array, a: int, b: int, c: int) -> void:
		var V: PackedVector3Array = S[0]
		var N: PackedVector3Array = S[1]
		var fn := (V[b] - V[a]).cross(V[c] - V[a])
		if fn.dot(N[a] + N[b] + N[c]) > 0: S[3].append_array([a, c, b])
		else: S[3].append_array([a, b, c])

	func _quad(S: Array, a: int, b: int, c: int, d: int) -> void:
		_tri(S, a, b, c); _tri(S, a, c, d)

	## Copy the surfaces of mesh `src` (skipping materials in `skip`; printed_only = just the tapes and patches) through transform t.
	func add_mesh(src: ArrayMesh, t: Transform3D, skip: Array, printed_only := false) -> void:
		for si in src.get_surface_count():
			var m := src.surface_get_material(si)
			if m in skip or (printed_only and not People.is_print(m)): continue
			var ar := src.surface_get_arrays(si)
			var S := _s(m)
			var b0: int = (S[0] as PackedVector3Array).size()
			var V: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
			var N = ar[Mesh.ARRAY_NORMAL]
			var U = ar[Mesh.ARRAY_TEX_UV]
			var Q = ar[Mesh.ARRAY_COLOR]
			var nb := t.basis.inverse().transposed()
			for i in V.size():
				S[0].append(xf * (t * V[i]))
				S[1].append((xf.basis * (nb * (N[i] if N != null else Vector3.UP))).normalized())
				S[2].append(U[i] if U != null else Vector2.ZERO)
				S[4].append(Q[i] if Q != null else Color.WHITE)
			var I = ar[Mesh.ARRAY_INDEX]
			if I == null:
				I = PackedInt32Array(range(V.size()))
			for i in I.size(): S[3].append(b0 + I[i])

	func commit() -> ArrayMesh:
		var am := ArrayMesh.new()
		for m in surf:
			var S: Array = surf[m]
			if (S[3] as PackedInt32Array).is_empty(): continue
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = S[0]; arr[Mesh.ARRAY_NORMAL] = S[1]; arr[Mesh.ARRAY_TEX_UV] = S[2]; arr[Mesh.ARRAY_INDEX] = S[3]
			arr[Mesh.ARRAY_COLOR] = S[4]
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			am.surface_set_material(am.get_surface_count() - 1, m)
		return am

## Loft along Y through sections [y, rx, rz_front, rz_back, ox, oz, squareness]: each ring a (super)ellipse whose front
## half (+Z) and back half have their own depth. `mod(y, ang) -> radius factor` sculpts muscle and folds into it.
## Angle 0 is +X, PI/2 the front (+Z).
## `bend` curves the whole section back at its sides (z -= bend * x^2), for plates and panels that wrap the body.
static func loft(mb: Mb, m: Material, secs: Array, n := SEG, caps := true, mod := Callable(), bend := 0.0) -> void:
	var P := []
	var C := []
	for s in secs:
		var y: float = s[0]
		var rx: float = s[1]; var rf: float = s[2]; var rb: float = s[3] if s.size() > 3 else rf
		var ox: float = s[4] if s.size() > 4 else 0.0
		var oz: float = s[5] if s.size() > 5 else 0.0
		var sq: float = s[6] if s.size() > 6 else 2.0
		var row := PackedVector3Array()
		for j in n:
			var a := TAU * j / n
			var ca := cos(a); var sa := sin(a)
			var e := 2.0 / sq
			var cx := signf(ca) * pow(absf(ca), e); var sz := signf(sa) * pow(absf(sa), e)
			var k := 1.0 if not mod.is_valid() else float(mod.call(y, a))
			var px := ox + rx * cx * k
			row.append(Vector3(px, y, oz + (rf if sa > 0 else rb) * sz * k - bend * (px - ox) * (px - ox)))
		P.append(row)
		C.append(Vector3(ox, y, oz))
	mb.grid(m, P, C, true, caps, caps)

## A tube swept along a path of points with a radius (or [rx, rz] pair) at each; `up` keeps its cross-section's
## orientation steady (the ellipse's z radius lies along it).
static func tube(mb: Mb, m: Material, path: Array, radii: Array, n := 8, caps := true, up := Vector3(0, 0, 1)) -> void:
	var P := []
	var C := []
	for i in path.size():
		var p: Vector3 = path[i]
		var t: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var sx := up.cross(t)
		if sx.length_squared() < 1e-6: sx = Vector3(1, 0, 0).cross(t)
		sx = sx.normalized()
		var sz := t.cross(sx).normalized()
		var r = radii[i]
		var rx: float = r[0] if r is Array else float(r)
		var rz: float = r[1] if r is Array else float(r)
		var row := PackedVector3Array()
		for j in n:
			var a := TAU * j / n
			row.append(p + sx * cos(a) * rx + sz * sin(a) * rz)
		P.append(row)
		C.append(p)
	mb.grid(m, P, C, true, caps, caps)

## Ellipsoid (or the part of one above latitude `from`, 0 = whole) at c with radii r, turned by b.
static func ellipsoid(mb: Mb, m: Material, c: Vector3, r: Vector3, b := Basis.IDENTITY, nu := 12, nv := 7, from := 0.0) -> void:
	var P := []
	var C := []
	for i in nv + 1:
		var v := lerpf(from * PI, PI, float(i) / nv)   # 0 = top
		var row := PackedVector3Array()
		var y := cos(v); var rr := maxf(sin(v), 0.002)
		for j in nu:
			var a := TAU * j / nu
			row.append(c + b * Vector3(cos(a) * rr * r.x, y * r.y, sin(a) * rr * r.z))
		P.append(row)
		C.append(c)
	mb.grid(m, P, C, true, from > 0.0, false)

## Rounded block: size s, centre c, turned by b, corners rounded by r (a loft of squarish rings with bevelled ends).
static func block(mb: Mb, m: Material, s: Vector3, c: Vector3, b := Basis.IDENTITY, r := 0.006, n := 12) -> void:
	var h := s.y / 2
	var hx := s.x / 2; var hz := s.z / 2
	var sq := 2.0 + 10.0 * clampf(1.0 - r / minf(hx, hz), 0.0, 1.0)
	var keep := mb.xf
	mb.xf = keep * Transform3D(b, c)
	loft(mb, m, [[-h, hx - r, hz - r, hz - r, 0, 0, sq], [-h + r * 0.6, hx, hz, hz, 0, 0, sq], [h - r * 0.6, hx, hz, hz, 0, 0, sq],
		[h, hx - r, hz - r, hz - r, 0, 0, sq]], n)
	mb.xf = keep

## Fabric: shallow folds running round a sleeve or trouser leg, stronger near the joints where cloth bunches.
static func folds(y: float, a: float, amp: float, bunch_at: Array) -> float:
	var k := 0.35
	for b in bunch_at: k += exp(-pow((y - float(b)) / 0.05, 2))
	return 1.0 + amp * k * (sin(a * 3.0 + y * 41.0) * 0.6 + sin(a * 5.0 - y * 67.0 + 1.3) * 0.4)

# ---------------------------------------------------------------- arms
## Muscle on a round section: a bump of height h centred on angle a0 with width w (radians).
static func _bump(a: float, a0: float, w: float, h: float) -> float:
	var d := wrapf(a - a0, -PI, PI)
	return h * exp(-d * d / (w * w))

## Upper arm in a combat-shirt sleeve, shoulder to elbow: deltoid cap rounding over the shoulder joint, biceps in front,
## triceps behind, tapering to the elbow. Side sd: -1 left, +1 right (the outer side carries the sleeve pocket).
static func upper_arm(M: Dictionary, sd: float) -> ArrayMesh:
	var mb := Mb.new()
	var L: float = ARM.upper
	var outer := 0.0 if sd > 0 else PI
	var sculpt := func(y: float, a: float) -> float:
		var t := y / L + 0.5   # 0 shoulder .. 1 elbow
		var k := 1.0
		k += _bump(a, outer, 0.9, 0.11) * exp(-pow((t - 0.16) / 0.17, 2))    # deltoid, out and over the joint
		k += _bump(a, PI / 2, 0.75, 0.12) * exp(-pow((t - 0.52) / 0.2, 2))    # biceps
		k += _bump(a, -PI / 2, 0.9, 0.1) * exp(-pow((t - 0.38) / 0.22, 2))    # triceps
		return k * folds(y, a, 0.035, [L * 0.42])
	loft(mb, M.shirt, [
		[-L * 0.64, 0.014, 0.014, 0.014],
		[-L * 0.61, 0.030, 0.029, 0.031],
		[-L * 0.55, 0.043, 0.042, 0.045],
		[-L * 0.45, 0.051, 0.050, 0.051],
		[-L * 0.3, 0.051, 0.05, 0.05],
		[-L * 0.1, 0.048, 0.049, 0.048],
		[L * 0.1, 0.045, 0.046, 0.045],
		[L * 0.3, 0.042, 0.041, 0.043],
		[L * 0.44, 0.04, 0.037, 0.041],
		[L * 0.53, 0.036, 0.032, 0.037],
		[L * 0.58, 0.022, 0.02, 0.022],
	], SEG + 2, true, sculpt)
	# sleeve pocket with its flap on the outside of the arm, and a seam band round the top of the sleeve
	var ob := Basis(Vector3(0, 1, 0), PI / 2 * sd)
	block(mb, M.nylon, Vector3(0.075, 0.085, 0.012), Vector3(sd * 0.056, -L * 0.18, 0.004), ob, 0.004, 8)
	block(mb, M.nylon, Vector3(0.079, 0.024, 0.016), Vector3(sd * 0.058, -L * 0.18 - 0.036, 0.004), ob, 0.004, 8)
	return mb.commit()

## Forearm, elbow to wrist: elbow pad cupped over the point of the elbow, the forearm muscles thick below the elbow and
## thinning to a flat wrist, a cuff at the end of the sleeve; a watch on the left wrist.
static func forearm(M: Dictionary, sd: float, watch: bool) -> ArrayMesh:
	var mb := Mb.new()
	var L: float = ARM.fore
	var sculpt := func(y: float, a: float) -> float:
		var t := y / L + 0.5
		var k := 1.0 + _bump(a, PI * 0.25 * (1.0 if sd > 0 else 3.0), 0.9, 0.1) * exp(-pow((t - 0.22) / 0.2, 2))  # brachioradialis
		return k * folds(y, a, 0.03, [-L * 0.42, L * 0.4])
	loft(mb, M.shirt, [
		[-L * 0.62, 0.02, 0.02, 0.02],
		[-L * 0.57, 0.038, 0.036, 0.04],
		[-L * 0.48, 0.045, 0.043, 0.047],
		[-L * 0.3, 0.046, 0.045, 0.043],
		[-L * 0.05, 0.042, 0.039, 0.038],
		[L * 0.2, 0.037, 0.032, 0.032],
		[L * 0.38, 0.034, 0.027, 0.028],
		[L * 0.44, 0.038, 0.031, 0.032],
		[L * 0.52, 0.038, 0.031, 0.032],
		[L * 0.55, 0.03, 0.024, 0.025],
	], SEG, true, sculpt)
	# elbow pad: a hard cup over the back of the elbow on a strap
	ellipsoid(mb, M.hard, Vector3(0, -L * 0.5, -0.03), Vector3(0.05, 0.062, 0.034), Basis(Vector3(1, 0, 0), -0.15), 12, 6, 0.0)
	loft(mb, M.strap, [[-L * 0.31, 0.049, 0.047, 0.045], [-L * 0.25, 0.049, 0.047, 0.045]], SEG, false)
	if watch:
		loft(mb, M.strap, [[L * 0.3, 0.037, 0.031, 0.031], [L * 0.37, 0.037, 0.031, 0.031]], SEG, false)
		block(mb, M.hard, Vector3(0.036, 0.034, 0.012), Vector3(-sd * 0.0, L * 0.335, 0.034), Basis.IDENTITY, 0.005, 10)
	return mb.commit()

## Glove (origin at the wrist, +Y toward the fingers, palm toward +Z), fingers curled as round a grip; side sd puts the
## thumb on the right edge of the hand (+1 left hand, -1 right hand, as drawHuman has it). Knuckle armour on the back.
static func glove(M: Dictionary, sd: float) -> ArrayMesh:
	var mb := Mb.new()
	# cuff and the back of the hand / palm as one rounded slab, wider at the knuckles
	loft(mb, M.glove, [
		[-0.012, 0.031, 0.024, 0.024, 0, 0, 2.2],
		[0.012, 0.035, 0.02, 0.02, 0, 0, 2.6],
		[0.045, 0.042, 0.019, 0.017, 0, 0.004, 3.2],
		[0.08, 0.045, 0.018, 0.015, 0, 0.004, 3.4],
		[0.098, 0.043, 0.015, 0.013, 0, 0.006, 3.0],
		[0.106, 0.035, 0.01, 0.01, 0, 0.006, 2.4],
	], 14)
	# fingers: three segments each, curling forward and into the palm; index longest after middle
	var lens := [0.95, 1.0, 0.96, 0.8]
	for f in 4:
		var x := (float(f) - 1.5) * 0.0205 * -sd
		var k: float = lens[f]
		var p0 := Vector3(x, 0.094, 0.006)
		var p1 := p0 + Vector3(0, 0.04, 0.012) * k
		var p2 := p1 + Vector3(0, 0.012, 0.026) * k
		var p3 := p2 + Vector3(x * 0.04, -0.012, 0.018) * k
		tube(mb, M.glove, [p0 - Vector3(0, 0.008, 0), p0, p1, p2, p3], [0.0085, 0.0095, 0.009, 0.0082, 0.0072], 7, true, Vector3(1, 0, 0))
	# thumb: from the heel of the palm, across in front of the fingers
	var t0 := Vector3(sd * 0.03, 0.03, 0.01)
	var t1 := t0 + Vector3(sd * 0.022, 0.03, 0.018)
	var t2 := t1 + Vector3(-sd * 0.004, 0.03, 0.016)
	var t3 := t2 + Vector3(-sd * 0.012, 0.02, 0.012)
	tube(mb, M.glove, [t0, t1, t2, t3], [0.013, 0.011, 0.0095, 0.0085], 7, true, Vector3(0, 0, 1))
	# hard knuckle guard across the back of the hand and the velcro cuff tab
	block(mb, M.hard, Vector3(0.078, 0.022, 0.012), Vector3(0, 0.092, -0.014), Basis(Vector3(1, 0, 0), 0.15), 0.005, 10)
	block(mb, M.hard, Vector3(0.05, 0.03, 0.008), Vector3(0, 0.055, -0.019), Basis.IDENTITY, 0.004, 8)
	loft(mb, M.strap, [[-0.004, 0.034, 0.027, 0.027], [0.014, 0.036, 0.025, 0.025]], 14, false)
	return mb.commit()

# ---------------------------------------------------------------- legs
## Thigh in combat trousers, hip to knee: full at the top where the quads, hamstrings and the seat meet, tapering to
## the knee; cargo pocket on the outer side, and a drop-leg holster strap on the left thigh.
static func thigh(M: Dictionary, sd: float, strap: bool) -> ArrayMesh:
	var mb := Mb.new()
	var L: float = LEG.thigh
	var outer := 0.0 if sd > 0 else PI
	var sculpt := func(y: float, a: float) -> float:
		var t := y / L + 0.5
		var k := 1.0
		k += _bump(a, PI / 2, 0.8, 0.09) * exp(-pow((t - 0.45) / 0.28, 2))        # quadriceps
		k += _bump(a, outer + sd * 0.0, 0.8, 0.05) * exp(-pow((t - 0.3) / 0.25, 2))  # outer thigh
		k += _bump(a, -PI / 2, 0.9, 0.07) * exp(-pow((t - 0.25) / 0.25, 2))       # hamstrings
		return k * folds(y, a, 0.03, [-L * 0.48, L * 0.42])
	loft(mb, M.pants, [
		[-L * 0.62, 0.05, 0.05, 0.05],
		[-L * 0.56, 0.076, 0.074, 0.078],
		[-L * 0.45, 0.083, 0.08, 0.084],
		[-L * 0.25, 0.08, 0.078, 0.078],
		[0.0, 0.072, 0.072, 0.068],
		[L * 0.25, 0.063, 0.063, 0.06],
		[L * 0.42, 0.057, 0.056, 0.056],
		[L * 0.54, 0.055, 0.057, 0.054],
		[L * 0.6, 0.035, 0.035, 0.035],
	], SEG + 2, true, sculpt)
	# bellows cargo pocket and its flap, on the outer side a little forward
	var ob := Basis(Vector3(0, 1, 0), PI / 2 * sd + sd * -0.2)
	var px := Vector3(sd * 0.074, L * 0.02, 0.014)
	block(mb, M.pants, Vector3(0.13, 0.16, 0.026), px, ob, 0.008, 10)
	block(mb, M.pants, Vector3(0.136, 0.04, 0.03), px + Vector3(sd * 0.003, -0.07, 0), ob, 0.008, 10)
	if strap:
		loft(mb, M.strap, [[-L * 0.12, 0.083, 0.081, 0.081], [-L * 0.06, 0.082, 0.08, 0.08]], SEG + 2, false)
	return mb.commit()

## Lower leg, knee to the sole: hard knee pad strapped over the knee, the calf full behind, the trouser leg bloused
## over the top of the boot.
static func shin(M: Dictionary, sd: float) -> ArrayMesh:
	var mb := Mb.new()
	var L: float = LEG.shin
	var sculpt := func(y: float, a: float) -> float:
		var t := y / L + 0.5
		var k := 1.0 + _bump(a, -PI / 2 + sd * 0.25, 0.9, 0.14) * exp(-pow((t - 0.3) / 0.16, 2))   # calf
		return k * folds(y, a, 0.045, [-L * 0.06, -L * 0.01])
	loft(mb, M.pants, [
		[-L * 0.56, 0.035, 0.035, 0.035],
		[-L * 0.5, 0.055, 0.056, 0.056],
		[-L * 0.38, 0.054, 0.052, 0.056],
		[-L * 0.2, 0.052, 0.048, 0.058],
		[-L * 0.12, 0.048, 0.045, 0.052],
		[-L * 0.06, 0.053, 0.053, 0.058],   # bloused over the top of the boot
		[-L * 0.01, 0.054, 0.055, 0.058],
		[L * 0.03, 0.046, 0.048, 0.05],
		[L * 0.5, 0.036, 0.04, 0.04],
	], SEG + 2, true, sculpt)
	# knee pad: shaped cap, thicker rim, two straps round the back
	var kp := Vector3(0, -L * 0.47, 0.036)
	ellipsoid(mb, M.hard, kp, Vector3(0.058, 0.078, 0.034), Basis(Vector3(1, 0, 0), 0.12), 14, 7, 0.0)
	block(mb, M.hard, Vector3(0.07, 0.016, 0.012), kp + Vector3(0, -0.06, 0.012), Basis(Vector3(1, 0, 0), 0.4), 0.005, 8)
	loft(mb, M.strap, [[-L * 0.42, 0.058, 0.055, 0.058], [-L * 0.38, 0.058, 0.055, 0.058]], SEG, false)
	loft(mb, M.strap, [[-L * 0.6, 0.057, 0.058, 0.055], [-L * 0.57, 0.057, 0.058, 0.055]], SEG, false)
	return mb.commit()

## Boot (origin on the ground under the ankle, +Z the toe): lugged sole with a raised heel, leather foot shaped to the
## toes, the shaft round the ankle with laces up the front and a padded collar.
static func boot(M: Dictionary, sd: float) -> ArrayMesh:
	var mb := Mb.new()
	# sole: one rounded slab, the heel block a step under it, the toe lifting
	var keep := mb.xf
	mb.xf = Transform3D(Basis(Vector3(1, 0, 0), -PI / 2), Vector3.ZERO)
	# along the foot: world z = -y here; rings [y, half width, top, bottom, x offset, z(world -y... up) offset]
	loft(mb, M.sole, [
		[0.088, 0.026, 0.006, 0.01, 0, 0.014, 2.2],
		[0.078, 0.04, 0.011, 0.012, 0, 0.013, 2.6],
		[0.055, 0.047, 0.012, 0.013, 0, 0.012, 3.6],
		[-0.02, 0.05, 0.012, 0.014, sd * 0.002, 0.012, 5.0],
		[-0.1, 0.053, 0.012, 0.014, sd * 0.006, 0.014, 5.0],
		[-0.17, 0.05, 0.012, 0.012, sd * 0.008, 0.02, 4.0],
		[-0.205, 0.038, 0.009, 0.01, sd * 0.007, 0.028, 3.0],
		[-0.215, 0.02, 0.005, 0.005, sd * 0.006, 0.03, 2.5],
	], 16)
	# the leather foot over it, high at the instep and round at the toe
	loft(mb, M.leather, [
		[0.084, 0.022, 0.028, 0.01, 0, 0.05, 2.0],
		[0.074, 0.038, 0.05, 0.01, 0, 0.05, 2.2],
		[0.05, 0.045, 0.064, 0.01, 0, 0.048, 2.4],
		[0.0, 0.047, 0.07, 0.01, sd * 0.001, 0.045, 2.6],
		[-0.06, 0.049, 0.052, 0.01, sd * 0.004, 0.04, 2.6],
		[-0.13, 0.048, 0.036, 0.01, sd * 0.007, 0.036, 2.6],
		[-0.18, 0.042, 0.028, 0.01, sd * 0.008, 0.035, 2.4],
		[-0.2, 0.025, 0.016, 0.006, sd * 0.008, 0.036, 2.2],
	], 16)
	mb.xf = keep
	# shaft round the ankle and lower calf
	loft(mb, M.leather, [
		[0.06, 0.05, 0.06, 0.056, 0, -0.008],
		[0.12, 0.047, 0.05, 0.052, 0, -0.016],
		[0.19, 0.046, 0.047, 0.05, 0, -0.02],
		[0.235, 0.049, 0.049, 0.052, 0, -0.022],
	], 16, false)
	loft(mb, M.strap, [[0.235, 0.051, 0.051, 0.054, 0, -0.022], [0.255, 0.05, 0.05, 0.053, 0, -0.022], [0.262, 0.042, 0.042, 0.045, 0, -0.022]], 16, false)
	# laces: a tongue up the front and crossed laces over it
	block(mb, M.strap, Vector3(0.036, 0.17, 0.01), Vector3(0, 0.15, 0.03), Basis(Vector3(1, 0, 0), -0.38), 0.004, 8)
	for k in 6:
		var y := 0.09 + k * 0.026
		var z := 0.062 - k * 0.0095
		block(mb, M.hard, Vector3(0.048, 0.006, 0.006), Vector3(0, y, z), Basis(Vector3(0, 0, 1), 0.3 * (1 if k % 2 else -1)).rotated(Vector3(1, 0, 0), -0.38), 0.002, 6)
	return mb.commit()

# ---------------------------------------------------------------- torso
## The baked part's build-time scale (op.json), so its kept gear lands where the browser game put it.
static func _bsc(meta: Dictionary, part: String) -> Transform3D:
	var a: Array = meta.get("scale", {}).get(part, [1, 1, 1])
	return Transform3D(Basis.from_scale(Vector3(a[0], a[1], a[2])), Vector3.ZERO)

## Chest (origin at the base of the neck, +X the operator's LEFT here, +Z the front): a man's torso, trapezius
## sloping up into the neck, broad across the chest and lats, narrowing to the waist, in the combat shirt; over it the
## plate carrier: front and back plates curved to the body with the shooter's cut at the top corners, cummerbund round
## the sides, padded shoulder straps. The browser game's pouches, pack and radio stay on it (sculpted in the gear pass).
static func chest(M: Dictionary, baked: Dictionary, meta: Dictionary, role := "") -> ArrayMesh:
	var mb := Mb.new()
	var sculpt := func(y: float, a: float) -> float:
		var k := 1.0
		k += (_bump(a, PI / 2 - 0.55, 0.5, 0.06) + _bump(a, PI / 2 + 0.55, 0.5, 0.06)) * exp(-pow((y + 0.1) / 0.06, 2))   # pectorals
		k += (_bump(a, -0.35, 0.45, 0.05) + _bump(a, PI + 0.35, 0.45, 0.05)) * exp(-pow((y + 0.14) / 0.09, 2))           # lats
		return k * folds(y, a, 0.02, [-0.02])
	loft(mb, M.shirt, [
		[0.05, 0.064, 0.053, 0.063, 0, -0.005],
		[0.024, 0.11, 0.064, 0.075, 0, -0.008],
		[-0.003, 0.158, 0.08, 0.09, 0, -0.01],
		[-0.03, 0.185, 0.094, 0.1, 0, -0.008],
		[-0.07, 0.196, 0.112, 0.106],
		[-0.13, 0.19, 0.122, 0.106],
		[-0.2, 0.172, 0.118, 0.1],
		[-0.28, 0.156, 0.108, 0.098],
		[-0.38, 0.15, 0.104, 0.1],
	], 22, true, sculpt)
	# plates: curved, thick, the top corners cut away for the rifle stock
	for side in [1.0, -1.0]:
		var zf := 0.152 if side > 0 else -0.133
		var tilt := -0.06 if side > 0 else 0.03
		var keep := mb.xf
		mb.xf = Transform3D(Basis(Vector3(1, 0, 0), tilt), Vector3(0, -0.205, zf))
		loft(mb, M.molle, [
			[0.155, 0.075, 0.016, 0.016, 0, 0, 4.0],
			[0.145, 0.1, 0.019, 0.019, 0, 0, 5.0],
			[0.095, 0.13, 0.019, 0.019, 0, 0, 6.0],
			[0.07, 0.137, 0.019, 0.019, 0, 0, 7.0],
			[-0.13, 0.137, 0.019, 0.019, 0, 0, 7.0],
			[-0.155, 0.13, 0.016, 0.016, 0, 0, 5.0],
		], 18, true, Callable(), 0.9 * side)
		mb.xf = keep
	# cummerbund wrapping the sides low on the ribs
	loft(mb, M.molle, [[-0.2, 0.198, 0.13, 0.118], [-0.215, 0.204, 0.134, 0.124], [-0.34, 0.19, 0.126, 0.118], [-0.355, 0.183, 0.12, 0.112]], 22, false)
	# padded shoulder straps from plate to plate over the trapezius
	for sd in [-1.0, 1.0]:
		var pth := [Vector3(sd * 0.1, -0.075, 0.15), Vector3(sd * 0.105, -0.01, 0.085), Vector3(sd * 0.11, 0.012, 0.0),
			Vector3(sd * 0.105, -0.01, -0.08), Vector3(sd * 0.1, -0.07, -0.13)]
		tube(mb, M.molle, pth, [[0.03, 0.009], [0.032, 0.011], [0.033, 0.012], [0.032, 0.011], [0.03, 0.009]], 8, true, Vector3(1, 0, 0))
	chest_gear(mb, M, role)
	# the browser game's call-sign tapes and role kit (medic pouch, tablet, flag patch) stay as they were
	if baked.has("chest"): mb.add_mesh(baked.chest, _bsc(meta, "chest"), [], true)
	return mb.commit()

## Pelvis (origin between the hip joints, +X the operator's LEFT, +Z the front): hips and seat in the combat trousers,
## glutes behind, the crotch narrowing between the thighs; the browser game's belt kit stays on it.
static func pelvis(M: Dictionary, baked: Dictionary, meta: Dictionary) -> ArrayMesh:
	var mb := Mb.new()
	var sculpt := func(y: float, a: float) -> float:
		var k := 1.0 + (_bump(a, -PI / 2 + 0.6, 0.5, 0.07) + _bump(a, -PI / 2 - 0.6, 0.5, 0.07)) * exp(-pow((y + 0.03) / 0.06, 2))   # glutes
		return k * folds(y, a, 0.02, [-0.12])
	loft(mb, M.pants, [
		[0.3, 0.15, 0.1, 0.094],
		[0.16, 0.152, 0.1, 0.096],
		[0.07, 0.16, 0.098, 0.102],
		[0.0, 0.158, 0.094, 0.104],
		[-0.06, 0.14, 0.086, 0.1],
		[-0.1, 0.105, 0.07, 0.08],
		[-0.13, 0.05, 0.04, 0.045],
		[-0.14, 0.015, 0.015, 0.015],
	], 22, true, sculpt)
	belt_kit(mb, M)
	return mb.commit()

## Neck (placed along the line from the base of the neck to the skull, length 1 here): thick, flaring into the
## trapezius at the base, the shirt's collar round it. Uses the baked neck's material (skin, or a gaiter).
static func neck(M: Dictionary, baked: Dictionary) -> ArrayMesh:
	var mb := Mb.new()
	loft(mb, M.skin, [[-0.55, 0.075, 0.066, 0.078], [-0.3, 0.062, 0.058, 0.066], [0.0, 0.057, 0.055, 0.06], [0.3, 0.056, 0.054, 0.058],
		[0.55, 0.054, 0.05, 0.056]], SEG, false, func(y: float, a: float) -> float:
			return 1.0 + _bump(a, PI / 2, 0.35, 0.06) * exp(-pow((y - 0.05) / 0.18, 2)))   # Adam's apple / throat
	loft(mb, M.shirt, [[-0.58, 0.08, 0.07, 0.083], [-0.36, 0.068, 0.063, 0.073], [-0.3, 0.07, 0.066, 0.076]], SEG, false)
	return mb.commit()

# ---------------------------------------------------------------- gear
## MOLLE webbing: rows of stitched strap across a face of width w at the given heights (local to the current xf).
static func _molle(mb: Mb, M: Dictionary, c: Vector3, w: float, rows: int, pitch := 0.025, b := Basis.IDENTITY) -> void:
	for k in rows:
		block(mb, M.strap, Vector3(w, 0.01, 0.004), c + b * Vector3(0, -k * pitch, 0), b, 0.0015, 6)

## A pouch: body, lid flap overhanging the top edge, a webbing row, a snap/tab on the flap.
static func _pouch(mb: Mb, M: Dictionary, size: Vector3, c: Vector3, b := Basis.IDENTITY, flap := true) -> void:
	block(mb, M.nylon, size, c, b, minf(0.008, size.z * 0.3), 10)
	if flap:
		block(mb, M.nylon, Vector3(size.x + 0.004, size.y * 0.32, size.z * 0.4), c + b * Vector3(0, size.y * 0.36, size.z * 0.36), b, 0.004, 10)
		block(mb, M.strap, Vector3(0.016, size.y * 0.2, 0.004), c + b * Vector3(0, size.y * 0.2, size.z * 0.58), b, 0.0015, 6)
	block(mb, M.strap, Vector3(size.x + 0.002, 0.01, size.z + 0.003), c + b * Vector3(0, -size.y * 0.15, 0), b, 0.002, 8)

## Chest rig on the plate carrier (frame of chest(): +X the operator's left, +Z front, metres): three rifle-mag
## pouches with mags and pull tabs, admin pouch, push-to-talk, radio with its whip antenna and cable, the assault pack
## with zip, compression straps, outer pocket and drag handle. The weapons sergeant carries two extra ammo pouches.
static func chest_gear(mb: Mb, M: Dictionary, role: String) -> void:
	var tf := Basis(Vector3(1, 0, 0), -0.06)
	for px in [-0.088, 0.0, 0.088]:
		var c := Vector3(px, -0.285, 0.19)
		block(mb, M.nylon, Vector3(0.074, 0.12, 0.038), c, tf, 0.008, 10)
		block(mb, M.strap, Vector3(0.076, 0.012, 0.04), c + Vector3(0, -0.02, 0), tf, 0.002, 8)
		block(mb, M.strap, Vector3(0.076, 0.012, 0.04), c + Vector3(0, -0.045, 0), tf, 0.002, 8)
		block(mb, M.poly, Vector3(0.062, 0.05, 0.025), c + Vector3(0, 0.07, -0.002), tf.rotated(Vector3(1, 0, 0), 0.05), 0.004, 8)   # mag
		tube(mb, M.strap, [c + Vector3(0, 0.09, 0.0), c + Vector3(0, 0.112, 0.006), c + Vector3(0, 0.104, 0.016)], [0.004, 0.005, 0.004], 5, true)  # pull tab
		block(mb, M.strap, Vector3(0.05, 0.02, 0.006), c + Vector3(0, 0.08, 0.017), tf, 0.002, 6)   # bungee
	_molle(mb, M, Vector3(0, -0.15, 0.174), 0.25, 2, 0.022, tf)
	_pouch(mb, M, Vector3(0.155, 0.075, 0.03), Vector3(0.02, -0.105, 0.178), tf.rotated(Vector3(1, 0, 0), -0.02), true)   # admin
	block(mb, M.hard, Vector3(0.042, 0.054, 0.026), Vector3(0.118, -0.07, 0.15), Basis.IDENTITY, 0.007, 10)      # push-to-talk
	ellipsoid(mb, M.hard, Vector3(0.118, -0.07, 0.165), Vector3(0.014, 0.014, 0.006), Basis(Vector3(1, 0, 0), PI / 2), 8, 4)
	# radio on the left side: pouch, radio top with knobs, whip antenna, coiled cable to the push-to-talk
	var rc := Vector3(0.195, -0.27, -0.025)
	_pouch(mb, M, Vector3(0.075, 0.13, 0.055), rc, Basis(Vector3(0, 1, 0), PI / 2), false)
	block(mb, M.hard, Vector3(0.066, 0.05, 0.048), rc + Vector3(0, 0.085, 0), Basis.IDENTITY, 0.006, 10)
	for kx in [-0.016, 0.014]:
		tube(mb, M.hard, [rc + Vector3(kx, 0.108, 0), rc + Vector3(kx, 0.125, 0)], [0.008, 0.008], 8, true, Vector3(1, 0, 0))
	tube(mb, M.hard, [rc + Vector3(0.006, 0.11, -0.012), rc + Vector3(0.0, 0.25, -0.03), rc + Vector3(-0.012, 0.45, -0.05)], [0.006, 0.004, 0.0025], 5, true, Vector3(1, 0, 0))
	tube(mb, M.strap, [rc + Vector3(-0.02, 0.1, 0.02), Vector3(0.17, -0.13, 0.11), Vector3(0.14, -0.1, 0.15), Vector3(0.122, -0.085, 0.152)], [0.004, 0.0045, 0.0045, 0.004], 5, false)
	# assault pack
	var pc := Vector3(0, -0.185, -0.184)
	var keep := mb.xf
	mb.xf = keep * Transform3D(Basis.IDENTITY, pc)
	loft(mb, M.nylon, [[-0.155, 0.1, 0.03, 0.026, 0, 0, 5.0], [-0.14, 0.118, 0.04, 0.038, 0, 0, 6.0], [0.1, 0.122, 0.042, 0.04, 0, 0, 6.0],
		[0.14, 0.112, 0.036, 0.03, 0, -0.004, 5.0], [0.158, 0.08, 0.018, 0.014, 0, -0.006, 4.0]], 16)
	mb.xf = keep
	tube(mb, M.strap, [pc + Vector3(-0.11, 0.12, -0.034), pc + Vector3(0, 0.15, -0.032), pc + Vector3(0.11, 0.12, -0.034)], [0.0035, 0.0035, 0.0035], 4, false)   # zip line
	for sx in [-0.075, 0.075]:
		block(mb, M.strap, Vector3(0.022, 0.25, 0.006), pc + Vector3(sx, -0.02, -0.043), Basis.IDENTITY, 0.002, 6)
		block(mb, M.hard, Vector3(0.03, 0.018, 0.01), pc + Vector3(sx, -0.06, -0.047), Basis.IDENTITY, 0.003, 6)   # buckles
	_pouch(mb, M, Vector3(0.16, 0.1, 0.045), pc + Vector3(0, -0.085, -0.055), Basis(Vector3(0, 1, 0), PI), true)
	tube(mb, M.strap, [Vector3(-0.045, -0.02, -0.15), Vector3(-0.03, 0.01, -0.165), Vector3(0.03, 0.01, -0.165), Vector3(0.045, -0.02, -0.15)], [0.006, 0.008, 0.008, 0.006], 6, true)  # drag handle
	# tourniquet on the left strap, chem lights and shears, a fragmentation grenade each side, drinking tube, carabiner
	var red := People.stuff("tab", Color(0.72, 0.3, 0.12), 0.7, 0.0, People.WEBBING, 0.6)
	var lit := People.stuff("chem", Color(0.42, 0.6, 0.3), 0.3, 0.0, People.PLAIN, 0.2)
	tube(mb, M.strap, [Vector3(0.09, -0.115, 0.172), Vector3(0.1, -0.06, 0.142), Vector3(0.106, -0.015, 0.098)], [[0.018, 0.009], [0.018, 0.01], [0.018, 0.009]], 8, true, Vector3(1, 0, 0))
	tube(mb, M.hard, [Vector3(0.095, -0.1, 0.178), Vector3(0.104, -0.035, 0.132)], [0.0045, 0.0045], 6, true, Vector3(1, 0, 0))
	block(mb, red, Vector3(0.036, 0.012, 0.004), Vector3(0.09, -0.112, 0.184), tf, 0.0015, 6)
	for k in 2:
		tube(mb, lit, [Vector3(-0.1 - k * 0.014, -0.085, 0.176), Vector3(-0.1 - k * 0.014, -0.16, 0.184)], [0.0055, 0.0055], 8, true, Vector3(1, 0, 0))
	block(mb, M.strap, Vector3(0.036, 0.012, 0.018), Vector3(-0.107, -0.13, 0.181), tf, 0.003, 6)
	for sx in [-1.0, 1.0]:
		var gc := Vector3(sx * 0.152, -0.235, 0.142)
		ellipsoid(mb, People.stuff("frag", Color(0.3, 0.33, 0.24), 0.6, 0.1, People.METAL, 0.6, 0.2), gc, Vector3(0.026, 0.033, 0.026), Basis.IDENTITY, 12, 8)
		tube(mb, M.metal, [gc + Vector3(0, 0.03, 0), gc + Vector3(0, 0.046, 0)], [0.011, 0.009], 8, true, Vector3(1, 0, 0))
		block(mb, M.metal, Vector3(0.012, 0.05, 0.004), gc + Vector3(sx * 0.016, 0.02, 0.016), Basis(Vector3(0, 0, 1), sx * 0.25), 0.001, 6)
		tube(mb, M.metal, [gc + Vector3(-0.014, 0.04, 0.012), gc + Vector3(-0.02, 0.028, 0.02), gc + Vector3(-0.012, 0.018, 0.022), gc + Vector3(-0.006, 0.03, 0.018), gc + Vector3(-0.014, 0.04, 0.012)], [0.0016, 0.0016, 0.0016, 0.0016, 0.0016], 5, false)
		block(mb, M.strap, Vector3(0.012, 0.075, 0.05), gc + Vector3(0, -0.008, -0.012), Basis(Vector3(0, 1, 0), sx * 0.6), 0.003, 6)
	tube(mb, M.hard, [Vector3(-0.06, 0.0, -0.15), Vector3(-0.1, 0.028, -0.04), Vector3(-0.116, 0.02, 0.07), Vector3(-0.108, -0.06, 0.158), Vector3(-0.104, -0.11, 0.185)], [0.006, 0.0065, 0.0065, 0.0065, 0.005], 8, true)
	tube(mb, M.poly, [Vector3(-0.104, -0.108, 0.185), Vector3(-0.1, -0.13, 0.194)], [0.0075, 0.006], 8, true, Vector3(1, 0, 0))
	# stitched edge binding round the plate pocket, side buckles on the cummerbund
	for sx in [-1.0, 1.0]:
		tube(mb, M.strap, [Vector3(sx * 0.076, -0.052, 0.16), Vector3(sx * 0.128, -0.112, 0.158), Vector3(sx * 0.137, -0.2, 0.157), Vector3(sx * 0.137, -0.335, 0.165)], [[0.003, 0.004], [0.003, 0.004], [0.003, 0.004], [0.003, 0.004]], 5, true)
		for yy in [-0.235, -0.3]:
			block(mb, M.hard, Vector3(0.012, 0.03, 0.036), Vector3(sx * 0.198, yy, 0.055), Basis(Vector3(0, 1, 0), sx * -0.3), 0.004, 8)
			block(mb, M.strap, Vector3(0.006, 0.022, 0.12), Vector3(sx * 0.203, yy, -0.02), Basis.IDENTITY, 0.002, 6)
	if role == "weapons":
		for px in [-0.16, 0.16]:
			_pouch(mb, M, Vector3(0.06, 0.12, 0.05), Vector3(px * 1.15, -0.27, 0.14), Basis(Vector3(0, 1, 0), 0.5 if px > 0 else -0.5), true)

## Rigger's belt on a padded sleeve (pelvis frame: +X the operator's LEFT, +Z front): cobra buckle, drop holster with
## the pistol on the right hip, two pistol-mag pouches on the left, dump pouch and the trauma kit behind.
static func belt_kit(mb: Mb, M: Dictionary) -> void:
	loft(mb, M.nylon, [[0.045, 0.186, 0.118, 0.14], [0.11, 0.19, 0.118, 0.142]], 22, false)
	loft(mb, M.strap, [[0.06, 0.192, 0.12, 0.144], [0.095, 0.192, 0.12, 0.144]], 22, false)
	block(mb, M.hard, Vector3(0.056, 0.042, 0.014), Vector3(0, 0.078, 0.124), Basis.IDENTITY, 0.006, 10)
	block(mb, M.hard, Vector3(0.022, 0.03, 0.01), Vector3(0, 0.078, 0.133), Basis.IDENTITY, 0.003, 8)
	# holster on the right hip (-X), hanging from the belt on a short drop, the pistol's grip and slide in it
	var hc := Vector3(-0.205, -0.03, 0.012)
	var hb := Basis(Vector3(0, 0, 1), -0.06).rotated(Vector3(1, 0, 0), 0.1)
	block(mb, M.holster, Vector3(0.032, 0.11, 0.05), Vector3(-0.2, 0.055, 0.0), hb, 0.006, 8)             # drop adapter
	block(mb, M.holster, Vector3(0.05, 0.17, 0.11), hc, hb, 0.014, 12)
	block(mb, M.hard, Vector3(0.032, 0.085, 0.045), hc + Vector3(-0.003, 0.11, -0.04), Basis(Vector3(1, 0, 0), -0.3), 0.008, 10)   # grip
	block(mb, M.hard, Vector3(0.03, 0.03, 0.08), hc + Vector3(0, 0.09, 0.012), hb, 0.006, 8)              # slide back
	block(mb, M.holster, Vector3(0.054, 0.03, 0.06), hc + Vector3(0, 0.07, 0.03), hb, 0.006, 8)           # retention hood
	for px in [0.118, 0.168]:
		var mb_b := Basis(Vector3(0, 1, 0), 0.6 if px > 0.15 else 0.2)
		block(mb, M.holster, Vector3(0.034, 0.085, 0.024), Vector3(px, 0.04, 0.124 - (px - 0.118) * 0.7), mb_b, 0.005, 8)
		block(mb, M.hard, Vector3(0.026, 0.02, 0.016), Vector3(px, 0.09, 0.124 - (px - 0.118) * 0.7), mb_b, 0.003, 6)
	_pouch(mb, M, Vector3(0.12, 0.13, 0.06), Vector3(0.135, 0.0, -0.125), Basis(Vector3(0, 1, 0), PI - 0.5), false)    # dump pouch
	_pouch(mb, M, Vector3(0.11, 0.075, 0.055), Vector3(-0.025, 0.06, -0.165), Basis(Vector3(0, 1, 0), PI), true)       # trauma kit
	block(mb, People.stuff("medred", Color(0.55, 0.08, 0.06), 0.8, 0.0, People.CORDURA, 0.5), Vector3(0.03, 0.03, 0.002), Vector3(-0.025, 0.06, -0.193), Basis.IDENTITY, 0.001, 6)

## The rifle (frame: +Y the muzzle, +Z up, X across; origin at the receiver, as drawHuman holds it): M4-pattern carbine
## with a free-float M-LOK handguard, suppressor, collapsible stock, curved polymer magazine, vertical grip, red dot on
## a riser, laser/illuminator up front and a light on the right rail.
static func rifle(M: Dictionary) -> ArrayMesh:
	var mb := Mb.new()
	var m: Material = M.metal
	var pl: Material = M.poly
	var up := Basis(Vector3(1, 0, 0), PI / 2)   # boxes are built Y-up: turn them so their Y runs along the barrel
	var bx := func(mt: Material, s: Vector3, c: Vector3, r := 0.003, b := Basis.IDENTITY) -> void: block(mb, mt, Vector3(s.x, s.y, s.z), c, b, r, 8)
	# upper receiver with its rail, ejection port and forward assist; lower with magwell and trigger guard
	bx.call(m, Vector3(0.03, 0.17, 0.042), Vector3(0, -0.005, 0.02), 0.005)
	bx.call(m, Vector3(0.022, 0.16, 0.008), Vector3(0, 0.0, 0.045), 0.0015)
	for k in 8: bx.call(m, Vector3(0.024, 0.006, 0.004), Vector3(0, -0.07 + k * 0.02, 0.05), 0.001)
	bx.call(pl, Vector3(0.004, 0.05, 0.016), Vector3(0.016, 0.0, 0.02), 0.001)
	tube(mb, m, [Vector3(0.016, -0.045, 0.03), Vector3(0.03, -0.05, 0.03)], [0.007, 0.007], 8, true, Vector3(0, 1, 0))
	bx.call(m, Vector3(0.028, 0.15, 0.04), Vector3(0, -0.02, -0.02), 0.005)
	bx.call(m, Vector3(0.03, 0.06, 0.05), Vector3(0, 0.04, -0.04), 0.004)   # magwell
	tube(mb, m, [Vector3(0, 0.005, -0.04), Vector3(0, -0.005, -0.058), Vector3(0, -0.04, -0.06), Vector3(0, -0.055, -0.045)], [0.003, 0.003, 0.003, 0.003], 5, true, Vector3(1, 0, 0))
	tube(mb, m, [Vector3(0, -0.02, -0.035), Vector3(0, -0.017, -0.05)], [0.0025, 0.0018], 5, true, Vector3(1, 0, 0))   # trigger
	# pistol grip, raked back
	bx.call(pl, Vector3(0.03, 0.04, 0.085), Vector3(0, -0.075, -0.075), 0.01, Basis(Vector3(1, 0, 0), 0.38))
	# magazine: curved polymer mag in three steps, ridges on the base
	tube(mb, pl, [Vector3(0, 0.04, -0.035), Vector3(0, 0.044, -0.07), Vector3(0, 0.056, -0.12), Vector3(0, 0.078, -0.168), Vector3(0, 0.086, -0.18)],
		[[0.029, 0.0125], [0.03, 0.0125], [0.03, 0.0125], [0.03, 0.0125], [0.027, 0.0135]], 10, true, Vector3(1, 0, 0))
	bx.call(pl, Vector3(0.03, 0.07, 0.012), Vector3(0, 0.088, -0.184), 0.004, Basis(Vector3(1, 0, 0), -0.45))   # base plate
	# handguard: long, octagonal, slotted, top rail; vertical grip under it
	var hk := mb.xf
	mb.xf = hk * Transform3D(Basis(Vector3(1, 0, 0), 0), Vector3(0, 0, 0.012))
	loft(mb, m, [[0.08, 0.019, 0.022, 0.024, 0, 0, 3.0], [0.088, 0.021, 0.024, 0.026, 0, 0, 3.4], [0.38, 0.021, 0.024, 0.026, 0, 0, 3.4], [0.386, 0.018, 0.02, 0.022, 0, 0, 3.0]], 12)
	mb.xf = hk
	for k in 6:
		for sd in [-1.0, 1.0]:
			bx.call(pl, Vector3(0.003, 0.03, 0.009), Vector3(sd * 0.021, 0.12 + k * 0.045, 0.012), 0.001)
	bx.call(m, Vector3(0.02, 0.3, 0.007), Vector3(0, 0.235, 0.04), 0.0015)
	for k in 14: bx.call(m, Vector3(0.022, 0.006, 0.004), Vector3(0, 0.1 + k * 0.02, 0.045), 0.001)
	tube(mb, pl, [Vector3(0, 0.26, -0.012), Vector3(0, 0.262, -0.05), Vector3(0, 0.264, -0.09)], [0.014, 0.013, 0.013], 10, true, Vector3(0, 1, 0))
	# barrel, flash hider and suppressor
	tube(mb, m, [Vector3(0, 0.38, 0.012), Vector3(0, 0.45, 0.012)], [0.009, 0.009], 10, false, Vector3(0, 0, 1))
	var sk := mb.xf
	mb.xf = sk * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.012))
	loft(mb, m, [[0.44, 0.012, 0.012, 0.012], [0.445, 0.02, 0.02, 0.02], [0.452, 0.021, 0.021, 0.021], [0.62, 0.021, 0.021, 0.021], [0.628, 0.019, 0.019, 0.019], [0.632, 0.008, 0.008, 0.008]], 14)
	mb.xf = sk
	# buffer tube and collapsible stock with cheek riser and butt pad
	tube(mb, m, [Vector3(0, -0.09, 0.02), Vector3(0, -0.25, 0.02)], [0.015, 0.015], 10, true, Vector3(0, 0, 1))
	bx.call(pl, Vector3(0.036, 0.15, 0.05), Vector3(0, -0.27, 0.012), 0.012)
	bx.call(pl, Vector3(0.03, 0.07, 0.03), Vector3(0, -0.255, 0.045), 0.01)
	bx.call(pl, Vector3(0.04, 0.02, 0.12), Vector3(0, -0.35, -0.02), 0.008)
	bx.call(pl, Vector3(0.03, 0.06, 0.06), Vector3(0, -0.315, -0.04), 0.008, Basis(Vector3(1, 0, 0), 0.4))
	# red dot on a riser, lens caps flipped up
	bx.call(m, Vector3(0.024, 0.04, 0.028), Vector3(0, 0.02, 0.064), 0.003)
	tube(mb, m, [Vector3(0, -0.012, 0.088), Vector3(0, 0.05, 0.088)], [0.017, 0.017], 12, true, Vector3(0, 0, 1))
	bx.call(pl, Vector3(0.012, 0.02, 0.012), Vector3(0.022, 0.02, 0.088), 0.002)
	# PEQ box on the top rail, weapon light on the right side
	bx.call(pl, Vector3(0.036, 0.075, 0.03), Vector3(0, 0.32, 0.062), 0.004)
	tube(mb, m, [Vector3(0.03, 0.27, 0.012), Vector3(0.03, 0.37, 0.012)], [0.012, 0.013], 10, true, Vector3(0, 0, 1))
	bx.call(m, Vector3(0.014, 0.03, 0.012), Vector3(0.022, 0.31, 0.012), 0.002)
	return mb.commit()

# ---------------------------------------------------------------- head and face
## Metres per head unit at operator scale 1. The skull below is built in these units (and the helmet kit round it):
## crown to chin 2.26 units = 0.226 m, about 1/8 of a 1.8 m man, 0.15 m across the temples and 0.195 m front to back
## (adult male averages); with the helmet on, the head is about 1/7.3 of his height. The browser game's head was
## 0.1155 m a unit on a skull 1.62 units wide and 2.2 deep (0.19 x 0.25 m): about a quarter too big every way.
const HEAD_UNIT := 0.1
## Skull rings [y, half width, front z, back z] in head units: y = 0 level with the ear canals, +Z the face.
const SKULL := [[-1.24, 0.05, 0.66, 0.5], [-1.18, 0.17, 0.77, 0.4], [-1.08, 0.31, 0.83, 0.22], [-0.95, 0.45, 0.85, 0.0],
	[-0.8, 0.545, 0.86, -0.22], [-0.6, 0.605, 0.88, -0.46], [-0.4, 0.675, 0.89, -0.72], [-0.2, 0.72, 0.9, -0.9],
	[0.0, 0.74, 0.9, -0.97], [0.2, 0.752, 0.92, -1.0], [0.35, 0.76, 0.9, -1.0]]
const CROWN := 1.02
## The smaller head sits this far (m) lower on the neck than the browser game's, so the chin keeps its height above
## the collar instead of leaving a long bare neck; and the neck is this much thicker, as a fit man's is.
const HEAD_DROP := 0.016
const NECK_THICK := 1.08
## The helmet's tip back (radians about the ear axis) from where the browser game wore it on its bigger head.
const HELMET_TILT := -0.2
## Per role: facial hair (0 clean-shaven .. 1 a short full beard) and eye colour.
const FACE := {"lead": [0.9, Color(0.28, 0.19, 0.11)], "a1": [0.6, Color(0.14, 0.09, 0.05)], "a2": [0.06, Color(0.24, 0.36, 0.48)],
	"a3": [0.4, Color(0.3, 0.32, 0.2)], "tech": [0.25, Color(0.22, 0.15, 0.09)], "viewer": [0.15, Color(0.3, 0.4, 0.48)],
	"weapons": [0.75, Color(0.2, 0.14, 0.08)]}

static func _cdist(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)

static func _g(x: float, y: float, cx: float, cy: float, sx: float, sy: float) -> float:
	return exp(-pow((x - cx) / sx, 2) - pow((y - cy) / sy, 2))

static func _ss(a: float, b: float, x: float) -> float:
	return smoothstep(a, b, x) if a < b else 1.0 - smoothstep(b, a, x)

## The skull's ring at height y: (half width, front z, back z), Catmull-Rom through SKULL, the crown rounded over.
static func _ring(y: float) -> Vector3:
	if y >= 0.35:
		var t := clampf((y - 0.35) / (CROWN - 0.35), 0.0, 1.0)
		var k := sqrt(maxf(1.0 - t * t, 0.0))
		var zc := -0.05 - 0.05 * t   # the crown sits a little behind the ears
		return Vector3(0.76 * k, zc + 0.95 * k, zc - 0.95 * k)
	var i := 0
	while i < SKULL.size() - 2 and y > SKULL[i + 1][0]: i += 1
	var y0: float = SKULL[i][0]; var y1: float = SKULL[i + 1][0]
	var t := clampf((y - y0) / (y1 - y0), 0.0, 1.0)
	var out := Vector3.ZERO
	for c in 3:
		var p0: float = SKULL[maxi(i - 1, 0)][c + 1]; var p1: float = SKULL[i][c + 1]
		var p2: float = SKULL[i + 1][c + 1]; var p3: float = SKULL[mini(i + 2, SKULL.size() - 1)][c + 1]
		out[c] = 0.5 * (2.0 * p1 + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t)
	return out

## Ring centre and front/back depths: widest a little behind the ear line up top, the jaw a U opening forward below.
static func _rc(r: Vector3) -> Vector3:
	var zc := minf((r.y + r.z) * 0.5, 0.05)
	if zc < r.z + 0.3 * (r.y - r.z): zc = r.z + 0.3 * (r.y - r.z)
	return Vector3(zc, r.y - zc, zc - r.z)

## How far the face stands out of the plain skull at (x, y): brow ridge, eye sockets, nose, cheekbones, lips, chin.
static func _feat(x: float, y: float) -> float:
	var ax := absf(x)
	var d := 0.0
	d += 0.055 * _g(ax, y, 0.3, 0.28, 0.2, 0.07) + 0.03 * _g(x, y, 0.0, 0.22, 0.1, 0.08)      # brow ridge, glabella
	d -= 0.13 * _g(ax, y, 0.3, 0.09, 0.13, 0.1)                                               # eye sockets
	d -= 0.04 * _g(ax, y, 0.66, 0.38, 0.1, 0.16)                                              # temples
	# nose: a narrow bridge between the eyes rising to the tip, then tucking under to the lip
	var t := clampf((0.12 - y) / 0.36, 0.0, 1.0)
	var h := 0.04 + 0.2 * pow(t, 1.3)
	if y < -0.24: h *= exp(-pow((y + 0.24) / 0.075, 2))
	if y > 0.12: h *= exp(-pow((y - 0.12) / 0.09, 2))
	var sxn := 0.065 + 0.045 * t
	d += h * exp(-pow(x / sxn, 2))
	d += 0.07 * _g(ax, y, 0.115, -0.3, 0.05, 0.055)                                           # nostril wings
	d += 0.055 * _g(ax, y, 0.47, -0.07, 0.15, 0.1)                                            # cheekbones
	d -= 0.035 * _g(ax, y, 0.47, -0.47, 0.12, 0.13)                                           # hollow under them
	d += 0.02 * _g(ax, y, 0.17, -0.42, 0.08, 0.1)                                             # nasolabial fold, either side of the lip
	d += 0.06 * _g(x, y, 0.0, -0.53, 0.19, 0.055)                                             # upper lip
	d -= 0.035 * _g(x, y, 0.0, -0.6, 0.18, 0.02)                                              # the line of the mouth
	d += 0.05 * _g(x, y, 0.0, -0.665, 0.16, 0.045)                                            # lower lip
	d -= 0.03 * _g(x, y, 0.0, -0.79, 0.15, 0.05)                                              # under the lip
	d += 0.07 * _g(x, y, 0.0, -1.0, 0.21, 0.1)                                                # chin
	return d

## The face's surface z at (x, y) (front half), for placing the eyes, brows and straps on it.
static func front_z(x: float, y: float) -> float:
	var r := _ring(y)
	var c := _rc(r)
	var u := clampf(absf(x) / maxf(r.x, 1e-3), 0.0, 1.0)
	return c.x + c.y * sqrt(1.0 - u * u) + _feat(x, y)

## A round patch lying on the eyeball (centre E, radii R, turned by b) at (x, y) from its middle: iris, pupil, glint.
static func _eye_disc(mb: Mb, m: Material, E: Vector3, R: Vector3, b: Basis, x: float, y: float, r: float) -> void:
	var P := []
	var C := []
	for k in 4:
		var row := PackedVector3Array()
		var rr := r * maxf(1.0 - k / 3.0, 0.02)
		for j in 16:
			var px := x + cos(TAU * j / 16) * rr
			var py := y + sin(TAU * j / 16) * rr
			row.append(E + b * Vector3(px, py, R.z * sqrt(maxf(0.0, 1.0 - pow(px / R.x, 2) - pow(py / R.y, 2)))))
		P.append(row); C.append(E)
	mb.grid(m, P, C, true, false, false)

## The head: skull and face in one skin-toned sheet coloured by vertex (buzz-cut hair under the helmet, stubble or a
## short beard by role, lips, shading in the eye sockets and nostrils), eyes with lids, brows. Head units, +Z the face.
static func face(mb: Mb, skin: Material, hair: Color, skin_col: Color, role: String) -> void:
	var f: Array = FACE.get(role, [0.3, Color(0.22, 0.15, 0.09)])
	var beard: float = f[0]
	var hd := hair * 0.5   # a buzz cut reads darker than the hair's own colour
	var hc := Color(clampf(hd.r / maxf(skin_col.r, 0.02), 0, 1), clampf(hd.g / maxf(skin_col.g, 0.02), 0, 1), clampf(hd.b / maxf(skin_col.b, 0.02), 0, 1))
	var hr := Color(clampf(hair.r / maxf(skin_col.r, 0.02), 0, 1), clampf(hair.g / maxf(skin_col.g, 0.02), 0, 1), clampf(hair.b / maxf(skin_col.b, 0.02), 0, 1))
	var ys := []
	var y := -1.24
	while y < -0.901: ys.append(y); y += 0.034
	for k in 63: ys.append(-0.9 + 0.02 * k)          # fine rows across the face (one lands on the mouth at -0.6)
	for k in 9: ys.append(0.36 + (CROWN - 0.005 - 0.36) * sin(PI / 2 * (k + 1) / 9.0))
	var n := 72
	var P := []
	var C := []
	for yy in ys:
		var r := _ring(yy)
		var c := _rc(r)
		var row := PackedVector3Array()
		for j in n:
			var t := -1.0 + 2.0 * j / n
			var a := PI / 2 + PI * signf(t) * pow(absf(t), 1.5)   # columns crowd onto the face
			var ca := cos(a); var sa := sin(a)
			var p := Vector3(r.x * ca, yy, c.x + (c.y if sa > 0 else c.z) * sa)
			var w := _ss(-0.1, 0.35, sa)
			if w > 0.0:
				var nrm := Vector3(ca / maxf(r.x, 1e-3), 0, sa / maxf(c.y, 1e-3)).normalized()
				p += nrm * _feat(p.x, yy) * w
			row.append(p)
		P.append(row)
		C.append(Vector3(0, yy, c.x))
	var lip_c := Color(0.92, 0.74, 0.71)
	mb.col = func(p: Vector3) -> Color:
		var ax := absf(p.x)
		var front := _ss(0.35, 0.6, p.z)
		var k := Color.WHITE
		# buzz cut: scalp above the hairline, sides above the ears, back down to the nape; sideburns
		var hm := maxf(_ss(0.58, 0.7, p.y), maxf(_ss(-0.5, -0.36, p.y) * _ss(-0.05, -0.3, p.z), _ss(-0.14, 0.0, p.y) * _ss(0.32, 0.18, p.z)))
		hm = maxf(hm, _ss(-0.36, -0.22, p.y) * _ss(0.3, 0.16, p.z) * _ss(-0.1, 0.02, p.z) * _ss(0.55, 0.65, ax))
		k = k.lerp(hc, clampf(hm, 0, 1) * 0.92)
		# lips, and the line between them
		var lip := (1.0 - _ss(0.75, 1.1, pow(p.x / 0.17, 2) + pow((p.y + 0.6) / 0.085, 2))) * front
		# beard / stubble: cheeks below the cheekbones, jaw, chin and under it, the moustache over the lip
		var yl := lerpf(-0.46, -0.27, clampf(ax / 0.6, 0, 1))
		var bz := _ss(yl + 0.06, yl - 0.06, p.y) * _ss(-0.3, -0.12, p.z) * (1.0 - lip)
		if beard > 0.0: k = k.lerp(hr, clampf(bz * (0.2 + 0.6 * beard) * (0.82 + 0.18 * sin(p.x * 23.0 + p.y * 31.0)), 0, 1) * (0.55 + 0.35 * beard))
		k = k.lerp(lip_c, lip * (1.0 - 0.6 * beard * _ss(-0.62, -0.56, p.y)))
		var line := exp(-pow((p.y + 0.6) / 0.022, 2)) * (1.0 - _ss(0.15, 0.2, ax)) * front
		k = k.lerp(Color(0.42, 0.28, 0.27), line * 0.8)
		# shading: eye sockets, nostrils, under the jaw; a little colour in the cheeks and on the nose
		k = k.lerp(Color(0.78, 0.7, 0.68), 0.35 * _g(ax, p.y, 0.3, 0.1, 0.17, 0.12) * front)
		k = k.lerp(Color(0.3, 0.2, 0.2), 0.9 * _g(ax, p.y, 0.075, -0.36, 0.035, 0.03) * front)
		k = k.lerp(Color(1.0, 0.9, 0.87), 0.4 * (_g(ax, p.y, 0.45, -0.2, 0.14, 0.12) + _g(p.x, p.y, 0.0, -0.22, 0.06, 0.06)) * front)
		k = k * (1.0 - 0.18 * _ss(-0.98, -1.18, p.y))
		k.a = 1.0
		return k
	mb.grid(skin, P, C, true, true, true)
	mb.col = Callable()
	# eyes: whites, iris and pupil, looking ahead, under upper and lower lids of skin
	var white := People.stuff("eyewhite", Color(0.8, 0.77, 0.73), 0.16, 0.0, People.PLAIN, 0.0, 0.0, 0.5)
	var iris := People.stuff("iris" + role, (f[1] as Color).lightened(0.22), 0.12, 0.0, People.PLAIN, 0.0)
	var pupil := People.stuff("pupil", Color(0.02, 0.02, 0.02), 0.08, 0.0, People.PLAIN, 0.0)
	var rim := People.stuff("irisrim" + role, (f[1] as Color) * 0.45, 0.12, 0.0, People.PLAIN, 0.0)
	var glint := People.stuff("glint", Color(0.9, 0.92, 0.95), 0.1, 0.0, People.PLAIN, 0.0)
	var lash := People.stuff("lash", Color(0.09, 0.065, 0.05), 0.8, 0.0, People.STRAND, 0.3)
	for sd in [-1.0, 1.0]:
		# the opening is about 30 x 11 mm, almond-shaped, the outer corner a touch higher
		var E := Vector3(sd * 0.305, 0.095, 0.0)
		E.z = front_z(E.x, E.y) - 0.062
		var tilt := Basis(Vector3(0, 0, 1), sd * 0.07) * Basis(Vector3(0, 1, 0), sd * 0.2)
		var R := Vector3(0.165, 0.105, 0.112)
		ellipsoid(mb, white, E, R, tilt, 20, 12)
		_eye_disc(mb, rim, E, R * 1.008, tilt, -sd * 0.03, 0.0, 0.059)
		_eye_disc(mb, iris, E, R * 1.014, tilt, -sd * 0.03, 0.0, 0.051)
		_eye_disc(mb, pupil, E, R * 1.02, tilt, -sd * 0.03, 0.0, 0.022)
		_eye_disc(mb, glint, E, R * 1.03, tilt, -sd * 0.03 + 0.016, 0.018, 0.007)
		var up_b := tilt * Basis(Vector3(1, 0, 0), 0.05)
		ellipsoid(mb, skin, E, R * 1.09, up_b * Basis(Vector3(0, 0, 1), PI), 24, 8, 0.6)      # upper lid
		ellipsoid(mb, skin, E, R * 1.07, tilt * Basis(Vector3(1, 0, 0), -0.1), 24, 7, 0.66)   # lower lid
		# lashes: a dark line along the edge of the upper lid
		var lp := []
		for k in 7:
			var aa := lerpf(0.18, 0.82, k / 6.0) * PI
			lp.append(E + up_b * Vector3(cos(aa) * 0.951 * R.x * 1.1, 0.309 * R.y * 1.1, sin(aa) * 0.951 * R.z * 1.12))
		tube(mb, lash, lp, [0.004, 0.007, 0.008, 0.008, 0.008, 0.007, 0.004], 5, true, Vector3(0, 0, 1))
		# brow, following the ridge
		var bp := []
		var br := []
		for k in 8:
			var bx: float = sd * (0.12 + 0.05 * k)
			var by: float = 0.25 + 0.04 * sin(PI * (k + 1.2) / 9.8)
			bp.append(Vector3(bx, by, front_z(bx, by) + 0.004))
			br.append([[0.012, 0.02, 0.023, 0.023, 0.021, 0.017, 0.012, 0.005][k], 0.012])
		tube(mb, People.stuff("hair" + hair.to_html(), hair, 0.75, 0.0, People.STRAND, 0.8), bp, br, 6, true, Vector3(0, 0, 1))

## Head gear, in the head's own units (1 = about the skull's radius; +Z the face): the browser game's face and hair kept,
## its helmet replaced by a high-cut ballistic shell (lower at the back, cut high over the ears) with a rubber edge trim,
## side rails, NVG shroud, velcro panels, counterweight pouch, electronic ear defenders on a headband, boom mic and
## chin strap; eye protection on the brim (or worn); NVG tubes flipped up for the lead and the rifleman, an IR strobe
## for a1, a helmet camera for a3.
static func head_gear(M: Dictionary, baked: ArrayMesh, role: String) -> ArrayMesh:
	var mb := Mb.new()
	var shell: Material = null
	var lens: Material = null
	for si in baked.get_surface_count():
		var sm := baked.surface_get_material(si) as StandardMaterial3D
		if sm == null: continue
		if lens == null and sm.roughness < 0.08: lens = sm
	shell = M.shell
	lens = People.stuff("lens", Color(0.06, 0.065, 0.07), 0.08, 0.3, People.PLAIN, 0.0, 0.05)
	# the browser game's face is replaced by a sculpted one; its skin tone and hair colour carry over
	var skin_src: StandardMaterial3D = null
	var hair := Color(0.2, 0.16, 0.12)
	var strap_c: Color = (M.strap as StandardMaterial3D).albedo_color if M.strap is StandardMaterial3D else Color.BLACK
	var hair_found := false
	for si in baked.get_surface_count():
		var sm := baked.surface_get_material(si) as StandardMaterial3D
		if sm == null or sm.albedo_texture != null or sm.has_meta("stuff"): continue
		if skin_src == null and absf(sm.roughness - 0.65) < 0.02: skin_src = sm
		if not hair_found and sm.roughness > 0.97 and _cdist(sm.albedo_color, strap_c) > 0.03 and sm != M.strap:
			hair = sm.albedo_color; hair_found = true
	if skin_src == null and M.skin is StandardMaterial3D: skin_src = M.skin
	var tone: Color = skin_src.albedo_color if skin_src else Color(0.6, 0.45, 0.35)
	var skin := People.stuff("skin" + tone.to_html(), skin_tone(tone), 0.56, 0.0, People.SKIN, 0.6, 0.0, 1.0)
	face(mb, skin, hair, skin.albedo_color, role)
	# the helmet and everything on it sit tipped back on the smaller skull, the brim at the top of the forehead
	var hx := Transform3D(Basis(Vector3(1, 0, 0), HELMET_TILT), Vector3(0, 0.03, 0))
	mb.xf = hx
	var c := Vector3(0, 0.2, -0.06)
	var R := Vector3(0.98, 1.0, 1.14)
	var nu := 24
	var nv := 9
	var vmax := func(a: float) -> float:
		return 1.47 + 0.34 * pow(maxf(0.0, -sin(a)), 2) - 0.36 * pow(cos(a), 2) * (1.0 if sin(a) > -0.3 else 0.4)
	for layer in 2:
		var P := []
		var C := []
		var k := 1.0 if layer == 0 else 0.93
		for i in nv + 1:
			var row := PackedVector3Array()
			for j in nu:
				var a := TAU * j / nu
				var v: float = vmax.call(a) * i / nv
				row.append(c + Vector3(sin(v) * cos(a) * R.x, cos(v) * R.y, sin(v) * sin(a) * R.z) * k)
			P.append(row); C.append(c)
		mb.grid(shell if layer == 0 else M.strap, P, C, true, false, false, layer == 1)
	# rubber edge trim round the rim
	var rim := []
	var rr := []
	for j in nu + 1:
		var a := TAU * j / nu
		var v: float = vmax.call(a)
		rim.append(c + Vector3(sin(v) * cos(a) * R.x, cos(v) * R.y, sin(v) * sin(a) * R.z) * 0.965)
		rr.append(0.045)
	tube(mb, M.strap, rim, rr, 6, false, Vector3.UP)
	for sd in [-1.0, 1.0]:
		# side rail following the shell, with a mount on it
		var pts := []
		var rad := []
		for k in 6:
			var a: float = PI * (0.5 - sd * 0.5) + sd * (-0.75 + k * 0.28) * 0.6
			var v: float = vmax.call(a) - 0.12
			pts.append(c + Vector3(sin(v) * cos(a) * R.x, cos(v) * R.y, sin(v) * sin(a) * R.z) * 1.02)
			rad.append([0.05, 0.07])
		tube(mb, M.hard, pts, rad, 6, true, Vector3(sd, 0, 0))
		mb.xf = Transform3D.IDENTITY
		# ear defender cup on a headband
		var ec := Vector3(sd * 0.86, -0.28, -0.02)
		ellipsoid(mb, M.hard, ec, Vector3(0.16, 0.34, 0.3), Basis.IDENTITY, 12, 7)
		ellipsoid(mb, M.strap, ec - Vector3(sd * 0.08, 0, 0), Vector3(0.12, 0.3, 0.27), Basis.IDENTITY, 10, 5)
		tube(mb, M.hard, [ec + Vector3(sd * 0.1, 0.12, -0.12), ec + Vector3(sd * 0.12, 0.17, -0.05)], [0.035, 0.035], 6, true, Vector3(0, 0, 1))   # volume knob
		tube(mb, M.strap, [ec + Vector3(0, 0.3, 0), Vector3(sd * 0.92, 0.25, -0.05)], [[0.03, 0.1], [0.03, 0.1]], 6, false, Vector3(0, 0, 1))
		# chin strap from the shell down round the jaw to the chin cup
		tube(mb, M.strap, [Vector3(sd * 0.82, -0.1, 0.22), Vector3(sd * 0.63, -0.72, 0.3), Vector3(sd * 0.3, -1.18, 0.6), Vector3(0, -1.27, 0.62)],
			[[0.012, 0.05], [0.012, 0.05], [0.012, 0.05], [0.012, 0.05]], 4, false, Vector3(sd, 0, 0))
		# Y-harness straps over the ears to the back of the shell
		tube(mb, M.strap, [Vector3(sd * 0.82, -0.1, 0.22), Vector3(sd * 0.8, -0.35, -0.45), Vector3(sd * 0.6, -0.15, -0.85)], [[0.012, 0.05], [0.012, 0.05], [0.012, 0.05]], 4, false, Vector3(sd, 0, 0))
		mb.xf = hx
	mb.xf = Transform3D.IDENTITY
	block(mb, M.strap, Vector3(0.3, 0.08, 0.12), Vector3(0, -1.27, 0.62), Basis.IDENTITY, 0.03, 8)            # chin cup
	mb.xf = hx
	# NVG shroud, velcro, counterweight pouch
	block(mb, M.hard, Vector3(0.3, 0.24, 0.08), Vector3(0, 0.44, 1.06), Basis(Vector3(1, 0, 0), -0.42), 0.03, 10)
	block(mb, M.nylon, Vector3(0.5, 0.012, 0.36), Vector3(0, 1.2, 0.2), Basis(Vector3(1, 0, 0), 0.25), 0.004, 8)
	block(mb, M.nylon, Vector3(0.6, 0.012, 0.3), Vector3(0, 1.08, -0.55), Basis(Vector3(1, 0, 0), -0.75), 0.004, 8)
	_pouch(mb, M, Vector3(0.38, 0.36, 0.14), Vector3(0, 0.25, -1.2), Basis(Vector3(0, 1, 0), PI).rotated(Vector3(1, 0, 0), 0.32), true)
	mb.xf = Transform3D.IDENTITY
	# boom mic from the right cup
	tube(mb, M.hard, [Vector3(0.88, -0.38, 0.2), Vector3(0.75, -0.6, 0.55), Vector3(0.42, -0.72, 0.82)], [0.022, 0.02, 0.02], 5, false)
	ellipsoid(mb, M.strap, Vector3(0.4, -0.73, 0.84), Vector3(0.07, 0.06, 0.06), Basis.IDENTITY, 8, 5)
	# eye protection: worn by a2 and a3, pushed up on the brim for the rest
	if role == "a2" or role == "a3":
		var gb := Basis.IDENTITY
		loft_lens(mb, lens, Vector3(0, 0.1, 1.0), 0.45, 0.1, 0.24, gb)
		for sd in [-1.0, 1.0]: block(mb, M.hard, Vector3(0.02, 0.03, 0.8), Vector3(sd * 0.63, 0.12, 0.4), Basis(Vector3(0, 1, 0), -sd * 0.4), 0.008, 6)
	mb.xf = hx
	if not (role == "a2" or role == "a3"):
		loft_lens(mb, lens, Vector3(0, 0.6, 1.12), 0.62, 0.15, 0.3, Basis(Vector3(1, 0, 0), -0.42))
	# NVG: mount arm off the shroud, binocular tubes flipped up
	if role == "lead" or role == "a1":
		block(mb, M.hard, Vector3(0.16, 0.2, 0.2), Vector3(0, 0.62, 1.18), Basis(Vector3(1, 0, 0), -0.6), 0.03, 8)
		block(mb, M.hard, Vector3(0.5, 0.1, 0.16), Vector3(0, 0.78, 1.18), Basis(Vector3(1, 0, 0), -0.6), 0.03, 8)
		for sd in [-1.0, 1.0]:
			var b0 := Vector3(sd * 0.2, 0.8, 1.15)
			tube(mb, M.hard, [b0, b0 + Vector3(0, 0.36, -0.12)], [0.12, 0.11], 12, true, Vector3(0, 0, 1))
			tube(mb, M.strap, [b0 + Vector3(0, 0.36, -0.12), b0 + Vector3(0, 0.42, -0.14)], [0.1, 0.1], 12, true, Vector3(0, 0, 1))
		tube(mb, M.strap, [Vector3(-0.2, 0.9, 1.0), Vector3(-0.5, 0.7, 0.6), Vector3(-0.8, 0.3, -0.3)], [0.02, 0.02, 0.02], 4, false)  # power cable
	if role == "a1":
		block(mb, People.stuff("strobe", Color(0.5, 1.0, 0.82), 0.4, 0.0, People.PLAIN, 0.0, 0.0, 0.0, 0.6), Vector3(0.2, 0.1, 0.2), Vector3(0, 1.08, -0.6), Basis(Vector3(1, 0, 0), -0.6), 0.03, 8)
		block(mb, M.hard, Vector3(0.24, 0.06, 0.24), Vector3(0, 1.02, -0.58), Basis(Vector3(1, 0, 0), -0.6), 0.02, 8)
	if role == "a3":
		block(mb, M.hard, Vector3(0.16, 0.16, 0.36), Vector3(0.98, 0.42, 0.3), Basis.IDENTITY, 0.03, 10)
		tube(mb, lens, [Vector3(0.98, 0.42, 0.48), Vector3(0.98, 0.42, 0.52)], [0.06, 0.06], 10, true, Vector3(0, 1, 0))
	mb.xf = Transform3D.IDENTITY
	return mb.commit()

## Curved wrap-around lens band (ballistic glasses or goggles) centred at c, half width w, half height h, wrap depth d.
static func loft_lens(mb: Mb, m: Material, c: Vector3, w: float, h: float, d: float, b: Basis) -> void:
	var keep := mb.xf
	mb.xf = keep * Transform3D(b, c)
	loft(mb, m, [[-h, w * 0.95, 0.03, 0.03, 0, 0, 4.0], [-h * 0.7, w, 0.035, 0.035, 0, 0, 5.0], [h * 0.7, w, 0.035, 0.035, 0, 0, 5.0], [h, w * 0.95, 0.03, 0.03, 0, 0, 4.0]], 14, true, Callable(), d / (w * w))
	mb.xf = keep
