class_name ReptBody
extends RefCounted
## The reptilian occupants' body, built in code to take the place of the browser game's baked one
## (models/alien_reptilian.glb): a lean, sinewy 7-8 ft frame (narrow waist, ribs and spine showing, ropey limbs)
## in place of the old stack of muscle balls, and rough overlapping scales on every bit of skin
## (textures/rep_scale_*.png from tools/gen_scales.py, mapped in each part's own space so they ride with it).
## Parts keep the frames AlienRig places them in (see alienrig.gd / buildAlien in src/04_chars.js):
##   torso: centred between chest and pelvis points, +Y up, +Z front, in body-height units (x h when placed)
##   limbs: centred on the bone, +Y out along it (proximal end at -len/2), +Z front, in body-height units
##   head: head-radius units; hands, feet: metres; tail segments: unit cylinders scaled per segment.
## The head (with its jaw), hands, feet and tail keep their baked shapes and get the new skin.
## Everything is built once per session and shared by every reptilian.

## Shoulder/hip spread the body geometry is drawn for (alien.json had 1.55: shoulders 0.38 m out, a hulking box);
## a wider build (BUILD.w, BRUTE.w) pushes the shoulders out from here.
const W := 1.3
## Metres of skin one tile of the scale texture covers (14 scales across, so a scale is about 2.5 cm).
const TILE := 0.34
## Thick, alligator-style tail (AlienRig.draw lays it out): radius at the hips and at the tip as a share of body
## height, the taper's curve, and its pitch at the hips and at the tip (radians, negative = down).
const TAIL := {"r0": 0.085, "r1": 0.012, "curve": 1.35, "pitch0": -0.6, "pitch1": -0.05}
## Metres of skin per unit of a tail segment's mesh (segments are unit meshes scaled by their radius).
const TAIL_UNIT := 0.14
## Mesh resolution round each part; kept low for phones (smooth normals hide the facets).
const SEG := 14

static var _skins := {}

## The body is drawn in metres for this height and placed in body-height units, so a taller variant scales it whole.
const REF_H := 2.35
## The brute (Raybon, Dec 9): one 12 ft reptilian per reptilian craft, heavier built, climbs out last after the
## breach. Height (m), shoulder spread (alien.json w), girth of torso and legs, extra on the arms, and hit points
## times a reptilian's: 160 -> 1680, so carbine body hits (34) to put him down go 5 -> 50, head hits 3 -> 23.
const BRUTE := {"h": 3.66, "w": 1.75, "bulk": 1.6, "arm": 1.22, "hp_x": 10.5}

## alien.json entry for the brute, from the (tuned) reptilian one.
static func brute_meta(R: Dictionary) -> Dictionary:
	var M: Dictionary = R.duplicate(true)
	var k: float = BRUTE.h / float(R.h)
	M.h = BRUTE.h
	M.w = BRUTE.w
	M.bulk = BRUTE.bulk
	M.arm_x = BRUTE.arm
	M.scale.torso = [BRUTE.h, BRUTE.h, BRUTE.h]
	for nm in ["head", "foot0", "foot1"]:
		var a: Array = R.scale[nm]
		M.scale[nm] = [a[0] * k, a[1] * k, a[2] * k]
	for nm in ["hand0", "hand1"]:
		var a: Array = R.scale[nm]
		M.scale[nm] = [a[0] * k * 1.15, a[1] * k * 1.1, a[2] * k * 1.15]   # big, heavy hands
	return M

## The leaner frame in alien.json terms: narrower shoulders and hips, slimmer hands and feet (baked for the bulky body).
## Build of the regular reptilian (Raybon, Dec 9 afternoon: thicker and more muscular than PR 156's lean frame, still
## well short of the brute): shoulder spread, girth of torso and legs, extra on the arms. 1.3 / 1.0 / 1.0 was the lean one.
const BUILD := {"w": 1.5, "bulk": 1.38, "arm": 1.15}

static func tune(M: Dictionary) -> void:
	M.w = BUILD.w
	M.bulk = BUILD.bulk
	M.arm_x = BUILD.arm
	for nm in ["hand0", "hand1"]: M.scale[nm] = [0.88, 0.92, 0.88]
	for nm in ["foot0", "foot1"]: M.scale[nm] = [1.2, 1.2, 1.2]   # raptor_foot is drawn for a 2 m animal; this one is 2.38 m

## Colours of the baked materials, by job (alienMats() in 04_chars.js).
const SKIN := "38461f"
const BELLY := "80733f"

## Scaly skin (or belly plates) for a part whose mesh units are `unit` metres.
static func skin(belly: bool, unit: float) -> StandardMaterial3D:
	var k := "%s%.4f" % ["b" if belly else "s", unit]
	if _skins.has(k): return _skins[k]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color8(150, 140, 96) if belly else Color8(84, 98, 54)
	m.albedo_texture = load("res://textures/rep_scale_a.png")
	m.normal_enabled = true
	m.normal_texture = load("res://textures/rep_scale_n.png")
	m.normal_scale = 1.0 if belly else 1.3
	m.roughness = 0.74 if belly else 0.8
	m.metallic = 0.0
	m.metallic_specular = 0.45
	m.uv1_triplanar = true
	m.uv1_triplanar_sharpness = 2.0
	# belly plates are broader than the scales on the back and limbs
	m.uv1_scale = Vector3.ONE * unit / (TILE * (1.7 if belly else 1.0))
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_skins[k] = m
	return m

## A copy of mesh `src` with its skin and belly surfaces swapped for the scaly ones.
static func reskin(src: Mesh, unit: float) -> ArrayMesh:
	var am := ArrayMesh.new()
	for si in src.get_surface_count():
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, src.surface_get_arrays(si))
		am.surface_set_material(si, _swap(src.surface_get_material(si), unit))
	return am

static func _swap(m: Material, unit: float) -> Material:
	var sm := m as StandardMaterial3D
	if sm == null: return m
	var hx := sm.albedo_color.to_html(false)
	if hx == SKIN: return skin(false, unit)
	if hx == BELLY: return skin(true, unit)
	return m

## Replace the parts in AlienRig's per-part template (name -> {mesh, keep}) with the lean, scaly ones.
## M is the species' alien.json entry (h, len).
static func rebuild(parts: Dictionary, M: Dictionary) -> void:
	var h := REF_H   # geometry for the reference height; AlienRig scales it to M.h
	var bulk := float(M.get("bulk", 1.0))
	var wk := float(M.w) / W   # shoulders further out on a wider frame
	var mats := {}
	for nm in parts:
		var src: Mesh = parts[nm].mesh
		for si in src.get_surface_count():
			var sm := src.surface_get_material(si) as StandardMaterial3D
			if sm: mats[sm.albedo_color.to_html(false)] = sm
	var claw: Material = mats.get("0f0d0a", Mk.mat(Color(0.06, 0.05, 0.04), 0.25, 0.3))
	var bone: Material = mats.get("d9d0ae", Mk.mat(Color(0.85, 0.82, 0.68), 0.35))
	var gear: Material = mats.get("15171a", Mk.metal(Color(0.08, 0.09, 0.1)))
	var glow: Material = mats.get("1a0d08", Mk.emissive(Color(1.0, 0.31, 0.06), 3.0))
	var S := skin(false, h)
	var B := skin(true, h)
	if parts.has("torso"): parts.torso.mesh = torso(S, B, claw, gear, glow, h, bulk, wk)
	var L: Array = M.len
	for i in 8:
		var nm := "limb%d" % i
		if not parts.has(nm): continue
		var Lm: float = float(L[i]) * h
		var arm := i < 4
		var upper := i % 2 == 0
		var ab := bulk * float(M.get("arm_x", 1.0))
		if arm and upper: parts[nm].mesh = upper_arm(S, Lm, h, ab)
		elif arm: parts[nm].mesh = forearm(S, bone, gear, glow, Lm, h, i == 3, ab)
		elif upper: parts[nm].mesh = thigh(S, Lm, h, bulk)
		else: parts[nm].mesh = shin(S, bone, Lm, h, bulk)
	var nt := int(M.ntail)
	for i in nt:
		if parts.has("tail%d" % i): parts["tail%d" % i].mesh = gator_tail(skin(false, TAIL_UNIT), i, nt)
	for i in 2:
		if parts.has("foot%d" % i): parts["foot%d" % i].mesh = raptor_foot(skin(false, 1.0), claw, 1.0 if i == 0 else -1.0)
	for nm in parts:
		if nm == "torso" or nm.begins_with("limb") or nm.begins_with("tail") or nm.begins_with("foot"): continue
		var unit := 1.0
		if nm == "head": unit = float(M.head)
		parts[nm].mesh = reskin(parts[nm].mesh, unit)

# ---------------------------------------------------------------- helpers
## Radius factor for skin that is not smooth: a low, irregular ripple of hide over the shape.
static func _hide(y: float, a: float) -> float:
	return 1.0 + 0.014 * sin(a * 7.0 + y * 31.0) * sin(a * 3.0 - y * 53.0 + 0.7)

## Interpolate a knot table [[y, rx, rf, rb], ...] into `rows` evenly spaced loft sections.
static func _resample(knots: Array, rows: int) -> Array:
	var out := []
	var y0: float = knots[0][0]
	var y1: float = knots[knots.size() - 1][0]
	for r in rows:
		var y := lerpf(y0, y1, float(r) / (rows - 1))
		var i := 0
		while i < knots.size() - 2 and y > float(knots[i + 1][0]): i += 1
		var a: Array = knots[i]
		var b: Array = knots[i + 1]
		var t := smoothstep(float(a[0]), float(b[0]), y)
		var s := [y]
		for j in range(1, a.size()): s.append(lerpf(float(a[j]), float(b[j]), t))
		out.append(s)
	return out

## A horn / spine / spur: a cone from `base` along `dir` (metres, through mb.xf).
static func _spike(mb: OpBody.Mb, m: Material, base: Vector3, dir: Vector3, length: float, r: float) -> void:
	var d := dir.normalized()
	OpBody.tube(mb, m, [base, base + d * length * 0.55, base + d * length], [r, r * 0.45, r * 0.04], 6, true,
		Vector3(0, 0, 1) if absf(d.z) < 0.9 else Vector3(1, 0, 0))

static func _bump(a: float, a0: float, w: float, hgt: float) -> float:
	var d := wrapf(a - a0, -PI, PI)
	return hgt * exp(-d * d / (w * w))

static func _g(y: float, y0: float, w: float) -> float:
	return exp(-pow((y - y0) / w, 2))

# ---------------------------------------------------------------- torso
## Lean, long torso in metres for a 2.35 m body: narrow waist, ribcage showing at the sides, flat pectoral slabs,
## shoulder blades and a ridged spine with a crest of short spines, plated belly, a war harness.
## Angle 0 is the body's +X side, PI/2 the front, -PI/2 the back.
static func torso(S: Material, B: Material, claw: Material, gear: Material, glow: Material, h: float, bulk := 1.0, wk := 1.0) -> ArrayMesh:
	var mb := OpBody.Mb.new()
	mb.xf = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE / h), Vector3.ZERO)
	var mus := 1.0 + (bulk - 1.0) * 2.5   # muscle relief: pectorals, lats, shoulder blades stand out more on a heavy build
	var knots0 := [
		[-0.47, 0.05, 0.04, 0.05],
		[-0.44, 0.14, 0.095, 0.11],
		[-0.38, 0.19, 0.11, 0.125],     # hips
		[-0.29, 0.18, 0.1, 0.115],
		[-0.18, 0.145, 0.09, 0.1],
		[-0.08, 0.135, 0.095, 0.1],     # waist
		[0.03, 0.165, 0.115, 0.105],
		[0.13, 0.2, 0.135, 0.115],      # ribcage
		[0.23, 0.232, 0.14, 0.125],
		[0.31, 0.25, 0.125, 0.125],     # shoulder line
		[0.38, 0.215, 0.1, 0.115],
		[0.44, 0.14, 0.085, 0.105],     # trapezius sloping to the neck
		[0.5, 0.085, 0.075, 0.085],
		[0.57, 0.075, 0.07, 0.08],
	]
	var knots := []
	for kn in knots0:
		# heavy build: deeper chest and broad upper back flaring into the shoulders, the waist still narrower
		var up := smoothstep(-0.1, 0.35, float(kn[0]))
		var g := lerpf(bulk * 0.92, bulk * lerpf(1.0, wk, 0.8), up) if bulk > 1.0 else 1.0
		knots.append([kn[0], float(kn[1]) * g, float(kn[2]) * lerpf(1.0, g, 0.85), float(kn[3]) * g])
	var sculpt := func(y: float, a: float) -> float:
		var side := absf(cos(a))
		var front := maxf(sin(a), 0.0)
		var back := maxf(-sin(a), 0.0)
		var k := 1.0
		# ribs: ridges round the sides and front of the ribcage, fading into the belly
		var rib := (0.5 + 0.5 * cos((y - 0.02) * TAU / 0.055)) * Core.sstep(-0.04, 0.03, y) * (1.0 - Core.sstep(0.2, 0.27, y))
		k += rib * 0.035 * (side * 0.8 + front * 0.4) * (1.0 - _bump(a, PI / 2, 0.35, 1.0))
		# pectoral slabs: flat, not round
		k += (_bump(a, PI / 2 - 0.55, 0.42, 0.075) + _bump(a, PI / 2 + 0.55, 0.42, 0.075)) * _g(y, 0.235, 0.055) * mus
		# belly: a shallow groove down the middle and stacked plates
		k -= _bump(a, PI / 2, 0.14, 0.035) * Core.sstep(-0.3, -0.2, y) * (1.0 - Core.sstep(0.12, 0.2, y))
		# shoulder blades and the spine ridge
		k += (_bump(a, -PI / 2 - 0.6, 0.35, 0.07) + _bump(a, -PI / 2 + 0.6, 0.35, 0.07)) * _g(y, 0.26, 0.07) * mus
		k += side * 0.05 * (mus - 1.0) * _g(y, 0.12, 0.1)   # lats
		k += _bump(a, -PI / 2, 0.16, 0.08) * Core.sstep(-0.4, -0.3, y) * back
		# obliques pinching into the waist
		k -= side * 0.04 * _g(y, -0.12, 0.08)
		return k * _hide(y, a)
	OpBody.loft(mb, S, _resample(knots, 30), SEG + 8, true, sculpt)
	# shoulder joints: knobs of muscle and bone bridging the torso to the arms, so a raised arm never shows a gap
	for s: float in [-1.0, 1.0]:
		OpBody.ellipsoid(mb, S, Vector3(s * 0.29 * wk, 0.305, -0.005), Vector3(0.085, 0.07, 0.075) * bulk, Basis(Vector3(0, 0, 1), s * 0.5), 12, 7)
	# belly plates, front centre from the groin to the sternum
	for i in 6:
		var y := -0.29 + i * 0.075
		var rf := _front_r(knots, y)
		OpBody.ellipsoid(mb, B, Vector3(0, y, rf - 0.012), Vector3((0.078 - absf(i - 2.5) * 0.006) * bulk, 0.033, 0.016), Basis.IDENTITY, 10, 5)
	# dorsal crest: short hooked spines down the ridge of the back
	for i in 8:
		var y := 0.47 - i * 0.075
		var rb := _back_r(knots, y) + 0.06
		_spike(mb, claw, Vector3(0, y, -rb + 0.035), Vector3(0, 0.55, -1.0), 0.07 - i * 0.004, 0.016)
	# shoulder spurs, small
	for s: float in [-1.0, 1.0]: _spike(mb, claw, Vector3(s * 0.2 * wk, 0.38, -0.05), Vector3(s * 0.8, 1.0, -0.3), 0.08, 0.018)
	# war harness: belt at the hips, a strap from shoulder to hip across the chest and back, buckle glowing
	var belt := []
	var br := []
	for j in 17:
		var a := TAU * j / 16
		belt.append(Vector3(cos(a) * _rx(knots, -0.34) * 1.02, -0.34, sin(a) * (_front_r(knots, -0.34) if sin(a) > 0 else _back_r(knots, -0.34)) * 1.04))
		br.append([0.016, 0.03])
	OpBody.tube(mb, gear, belt, br, 6, false, Vector3(0, 1, 0))
	for sd: float in [1.0, -1.0]:
		var path := []
		var rr := []
		for j in 9:
			var t := j / 8.0
			var y := lerpf(0.36, -0.31, t)
			var x := lerpf(0.17, -0.15, t)
			var rx := _rx(knots, y)
			var rz := (_front_r(knots, y) if sd > 0 else _back_r(knots, y)) * 1.04
			var z := sd * rz * sqrt(maxf(0.0, 1.0 - pow(x / (rx * 1.05), 2))) + sd * 0.008
			path.append(Vector3(x, y, z))
			rr.append([0.035, 0.006])
		OpBody.tube(mb, gear, path, rr, 4, true, Vector3(0, 0, sd))
	var bz := _front_r(knots, 0.02) + 0.02
	OpBody.block(mb, gear, Vector3(0.06, 0.06, 0.02), Vector3(0.0, 0.02, bz), Basis.IDENTITY, 0.008, 8)
	OpBody.ellipsoid(mb, glow, Vector3(0.0, 0.02, bz + 0.01), Vector3(0.016, 0.016, 0.008), Basis.IDENTITY, 8, 4)
	# pouches on the belt at the back
	for s: float in [-1.0, 1.0]:
		OpBody.block(mb, gear, Vector3(0.08, 0.1, 0.04), Vector3(s * 0.08, -0.37, -_back_r(knots, -0.37) - 0.015), Basis(Vector3.UP, s * 0.35), 0.012, 8)
	return mb.commit()

static func _knot(knots: Array, y: float, col: int) -> float:
	for i in knots.size() - 1:
		if y <= float(knots[i + 1][0]):
			return lerpf(float(knots[i][col]), float(knots[i + 1][col]), smoothstep(float(knots[i][0]), float(knots[i + 1][0]), y))
	return float(knots[knots.size() - 1][col])

static func _rx(knots: Array, y: float) -> float: return _knot(knots, y, 1)
static func _front_r(knots: Array, y: float) -> float: return _knot(knots, y, 2)
static func _back_r(knots: Array, y: float) -> float: return _knot(knots, y, 3)

# ---------------------------------------------------------------- limbs
## Each limb in metres along a bone of length Lm, scaled back to body units. Lean and ropey: a long muscle belly
## near the body tapering to a bony joint, tendons showing near the far end, a rounded cap over each joint.
static func _limb(m: Material, Lm: float, h: float, knots: Array, sculpt: Callable, n := SEG, bulk := 1.0) -> OpBody.Mb:
	var mb := OpBody.Mb.new()
	mb.xf = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE / h), Vector3.ZERO)
	var secs := []
	for k in knots:
		# thicker toward the body on a heavy build: the joints grow less than the muscle
		var t := float(k[0]) + 0.5
		var g := lerpf(bulk, lerpf(1.0, bulk, 0.55), t)
		secs.append([float(k[0]) * Lm, float(k[1]) * g, float(k[2]) * g, float(k[3]) * g])
	OpBody.loft(mb, m, _resample(secs, 18), n, true, sculpt)
	return mb

static func upper_arm(S: Material, Lm: float, h: float, bulk := 1.0) -> ArrayMesh:
	var mus := 1.0 + (bulk - 1.0) * 3.0
	var sculpt := func(y: float, a: float) -> float:
		var t := y / Lm + 0.5
		var k := 1.0
		k += _bump(a, PI / 2, 0.7, 0.1) * _g(t, 0.45, 0.2) * mus       # biceps, long and flat (bulging on the brute)
		k += _bump(a, -PI / 2, 0.8, 0.12) * _g(t, 0.35, 0.22) * mus    # triceps
		k += (_bump(a, 0.0, 0.9, 0.12) + _bump(a, PI, 0.9, 0.12)) * _g(t, 0.08, 0.12)   # deltoid cap over the joint
		return k * _hide(y, a)
	return _limb(S, Lm, h, [
		[-0.62, 0.02, 0.02, 0.02], [-0.58, 0.052, 0.05, 0.054], [-0.5, 0.066, 0.062, 0.066], [-0.38, 0.064, 0.06, 0.064],
		[-0.15, 0.055, 0.054, 0.056], [0.1, 0.05, 0.048, 0.05], [0.32, 0.043, 0.04, 0.045], [0.46, 0.042, 0.038, 0.046],
		[0.54, 0.035, 0.03, 0.038], [0.58, 0.016, 0.016, 0.016]], sculpt, SEG, bulk).commit()

static func forearm(S: Material, bone: Material, gear: Material, glow: Material, Lm: float, h: float, emitter: bool, bulk := 1.0) -> ArrayMesh:
	var mus := 1.0 + (bulk - 1.0) * 3.0
	var sculpt := func(y: float, a: float) -> float:
		var t := y / Lm + 0.5
		var k := 1.0 + _bump(a, PI * 0.3, 0.8, 0.1) * _g(t, 0.25, 0.18) * mus   # forearm muscle near the elbow
		# tendons standing out toward the wrist
		k += (0.5 + 0.5 * cos(a * 5.0)) * 0.05 * Core.sstep(0.5, 0.85, t) * (1.0 - Core.sstep(0.9, 0.98, t))
		return k * _hide(y, a)
	var mb := _limb(S, Lm, h, [
		[-0.58, 0.02, 0.02, 0.02], [-0.54, 0.043, 0.042, 0.046], [-0.45, 0.05, 0.048, 0.054], [-0.25, 0.048, 0.044, 0.048],
		[0.05, 0.04, 0.036, 0.038], [0.3, 0.033, 0.027, 0.03], [0.46, 0.031, 0.025, 0.028], [0.53, 0.026, 0.021, 0.024],
		[0.56, 0.014, 0.012, 0.014]], sculpt, SEG, bulk)
	# three bony spurs along the back of the forearm
	for j in 3:
		var y := (-0.3 + j * 0.22) * Lm
		_spike(mb, bone, Vector3(0, y, -0.035 + j * 0.004), Vector3(0, 0.9, -0.6), 0.055 - j * 0.008, 0.011)
	if emitter:
		# wrist-mounted plasma emitter, strapped along the forearm
		var eb := lerpf(1.0, bulk, 0.7)
		OpBody.loft(mb, gear, [[0.08 * Lm, 0.046 * eb, 0.044 * eb, 0.044 * eb], [0.12 * Lm, 0.048 * eb, 0.046 * eb, 0.046 * eb], [0.38 * Lm, 0.04 * eb, 0.036 * eb, 0.036 * eb], [0.42 * Lm, 0.036 * eb, 0.032 * eb, 0.032 * eb]], 10)
		OpBody.block(mb, gear, Vector3(0.028, 0.24, 0.026), Vector3(0, 0.25 * Lm, 0.05), Basis.IDENTITY, 0.008, 8)
		OpBody.tube(mb, glow, [Vector3(0, 0.25 * Lm + 0.11, 0.05), Vector3(0, 0.25 * Lm + 0.15, 0.05)], [0.011, 0.011], 8, true)
	return mb.commit()

static func thigh(S: Material, Lm: float, h: float, bulk := 1.0) -> ArrayMesh:
	var mus := 1.0 + (bulk - 1.0) * 2.5
	var sculpt := func(y: float, a: float) -> float:
		var t := y / Lm + 0.5
		var k := 1.0
		k += _bump(a, PI / 2 + 0.3, 0.8, 0.1) * _g(t, 0.35, 0.22) * mus   # quadriceps
		k += _bump(a, -PI / 2, 0.9, 0.08) * _g(t, 0.3, 0.2)         # hamstrings
		k -= _bump(a, PI / 2, 0.5, 0.06) * Core.sstep(0.7, 0.85, t)  # bony knee
		return k * _hide(y, a)
	return _limb(S, Lm, h, [
		[-0.6, 0.03, 0.03, 0.03], [-0.55, 0.075, 0.072, 0.078], [-0.45, 0.092, 0.088, 0.094], [-0.25, 0.088, 0.085, 0.09],
		[0.0, 0.074, 0.074, 0.074], [0.25, 0.06, 0.06, 0.058], [0.42, 0.054, 0.058, 0.05], [0.52, 0.05, 0.056, 0.048],
		[0.58, 0.022, 0.022, 0.022]], sculpt, SEG, bulk).commit()

static func shin(S: Material, bone: Material, Lm: float, h: float, bulk := 1.0) -> ArrayMesh:
	var mus := 1.0 + (bulk - 1.0) * 2.5
	var sculpt := func(y: float, a: float) -> float:
		var t := y / Lm + 0.5
		var k := 1.0
		k += _bump(a, -PI / 2, 0.8, 0.16) * _g(t, 0.22, 0.16) * mus      # calf, high and tight
		k -= _bump(a, PI / 2, 0.4, 0.08) * Core.sstep(0.15, 0.3, t) # shin bone ridge in front
		return k * _hide(y, a)
	var mb := _limb(S, Lm, h, [
		[-0.58, 0.022, 0.022, 0.022], [-0.53, 0.054, 0.056, 0.052], [-0.42, 0.056, 0.052, 0.06], [-0.2, 0.05, 0.044, 0.056],
		[0.1, 0.04, 0.036, 0.042], [0.35, 0.034, 0.03, 0.034], [0.46, 0.036, 0.032, 0.038], [0.52, 0.03, 0.026, 0.03],
		[0.56, 0.014, 0.014, 0.014]], sculpt, SEG, bulk)
	_spike(mb, bone, Vector3(0, -0.5 * Lm, 0.045), Vector3(0, 0.7, 1.0), 0.06, 0.014)   # spur on the knee
	return mb.commit()

# ---------------------------------------------------------------- tail
## One segment of the alligator tail (Raybon, Dec 9: thick, gator style), a unit mesh AlienRig scales by
## (radius, length, radius): centred, +Y down the tail, +Z up, +X sideways. Taller than it is wide like a gator's
## (flattened from the sides, flatter underneath), a ball at the near end so the segments flex without gaps, and
## raised bony scutes along the top: two rows near the body merging into one crest toward the tip.
static func gator_tail(S: Material, i: int, n: int) -> ArrayMesh:
	var mb := OpBody.Mb.new()
	var t := float(i) / maxf(n - 1, 1)
	# taper inside the segment to meet the next one (radius ratio of the next segment to this one)
	var r_this := lerpf(TAIL.r0, TAIL.r1, pow(t, TAIL.curve))
	var r_next := lerpf(TAIL.r0, TAIL.r1, pow(minf(float(i + 1) / maxf(n - 1, 1), 1.0), TAIL.curve))
	var k := clampf(r_next / r_this, 0.3, 1.0) if i < n - 1 else 0.25
	var sx := lerpf(0.86, 0.62, t)   # sideways: flatter toward the tip, like a paddle
	var sculpt := func(y: float, a: float) -> float: return _hide(y * 4.0, a)
	OpBody.loft(mb, S, [[-0.5, sx, 1.0, 0.82], [-0.15, sx * lerpf(1.0, k, 0.35), lerpf(1.0, k, 0.35), 0.82 * lerpf(1.0, k, 0.35)],
		[0.2, sx * lerpf(1.0, k, 0.7), lerpf(1.0, k, 0.7), 0.82 * lerpf(1.0, k, 0.7)], [0.5, sx * k, k, 0.82 * k]], 12, i == n - 1, sculpt)
	OpBody.ellipsoid(mb, S, Vector3(0, -0.5, -0.04), Vector3(sx, 0.34, 0.95), Basis.IDENTITY, 12, 6)
	if i == n - 1:
		OpBody.tube(mb, S, [Vector3(0, 0.5, 0), Vector3(0, 0.8, 0.02), Vector3(0, 1.0, 0.05)], [[sx * k, k], [sx * k * 0.6, k * 0.6], [0.02, 0.02]], 8, true, Vector3(0, 0, 1))
	# scutes: [x, rows] two rows out on the back, one central crest from about two thirds of the way along
	var rows := [[0.0]] if t > 0.62 else [[-0.36], [0.36]]
	for row in rows:
		var x: float = row[0]
		for yy in [-0.32, 0.05, 0.4]:
			var kk := lerpf(1.0, k, (yy + 0.5))
			var hgt := (0.34 if x == 0.0 else 0.26) * kk
			var top := sqrt(maxf(0.0, 1.0 - pow(x / (sx * kk), 2))) * kk
			OpBody.tube(mb, S, [Vector3(x, yy - 0.1, top - 0.05), Vector3(x, yy + 0.02, top + hgt * 0.7), Vector3(x, yy + 0.08, top + hgt)],
				[[0.07 * kk, 0.11], [0.05 * kk, 0.07], [0.01, 0.01]], 5, true, Vector3(1, 0, 0))
	return mb.commit()

# ---------------------------------------------------------------- feet
## A velociraptor-style foot (Raybon, Dec 9: less bulky), in metres. Origin where the shin meets the ground, +Y up,
## +Z forward, +X the creature's left; `outer` is +1 for the left foot (its outer side is +X), -1 for the right.
## Three slim, knuckled toes walk on the ground (the middle one longest), the inner toe holds its big sickle claw
## cocked up off the ground, a small dewclaw sits behind it, and a spur juts back from the heel.
static func raptor_foot(S: Material, claw: Material, outer: float) -> ArrayMesh:
	var mb := OpBody.Mb.new()
	# the ball of the foot, where the toes spread from: narrow and bony, not a pad
	OpBody.ellipsoid(mb, S, Vector3(0, 0.036, 0.012), Vector3(0.042, 0.036, 0.052), Basis.IDENTITY, 10, 6)
	OpBody.tube(mb, S, [Vector3(0, 0.02, -0.035), Vector3(0, 0.05, 0.0), Vector3(0, 0.085, 0.01)], [0.03, 0.036, 0.022], 8, true)
	# walking toes: [sideways angle, length, base x]
	for t in [[0.0, 0.2, 0.0], [0.32 * outer, 0.165, 0.022 * outer]]:
		var ang: float = t[0]
		var ln: float = t[1]
		var d := Vector3(sin(ang), 0, cos(ang))
		var b0 := Vector3(t[2], 0.03, 0.035)
		var k1 := b0 + d * ln * 0.45 + Vector3(0, 0.012, 0)   # first knuckle rides a little high
		var k2 := b0 + d * ln * 0.78 + Vector3(0, 0.004, 0)
		var tip := b0 + d * ln + Vector3(0, -0.006, 0)
		OpBody.tube(mb, S, [b0, k1, k2, tip], [0.026, 0.021, 0.017, 0.013], 8, true, Vector3(0, 1, 0))
		# toe pads underneath at each joint
		for q: Vector3 in [k1, k2]: OpBody.ellipsoid(mb, S, q + Vector3(0, -0.012, 0), Vector3(0.018, 0.012, 0.022), Basis(Vector3.UP, ang), 8, 4)
		_claw(mb, claw, tip + d * 0.008, d, 0.055, 0.011)
	# inner toe: short, raised, carrying the sickle claw up and forward, its point clear of the ground
	var di := Vector3(-0.3 * outer, 0, 1).normalized()
	var i0 := Vector3(-0.024 * outer, 0.045, 0.03)
	var i1 := i0 + di * 0.06 + Vector3(0, 0.03, 0)
	var i2 := i1 + di * 0.035 + Vector3(0, 0.025, 0)
	OpBody.tube(mb, S, [i0, i1, i2], [0.024, 0.02, 0.017], 8, true, Vector3(0, 1, 0))
	OpBody.tube(mb, claw, [i2, i2 + di * 0.02 + Vector3(0, 0.035, 0), i2 + di * 0.065 + Vector3(0, 0.05, 0),
		i2 + di * 0.11 + Vector3(0, 0.03, 0), i2 + di * 0.13 + Vector3(0, 0.005, 0)], [0.016, 0.014, 0.01, 0.005, 0.0008], 7, true, Vector3(-outer, 0, 0))
	# dewclaw behind the inner toe, and a heel spur pointing back
	var dc := Vector3(-0.034 * outer, 0.06, -0.012)
	OpBody.tube(mb, S, [dc + Vector3(0.01 * outer, 0.01, 0.01), dc], [0.012, 0.01], 6, true)
	_claw(mb, claw, dc, Vector3(-0.4 * outer, -0.5, 0.6).normalized(), 0.03, 0.007)
	_claw(mb, claw, Vector3(0, 0.045, -0.06), Vector3(0, 0.25, -1).normalized(), 0.05, 0.012)
	return mb.commit()

## A hooked claw from `base` along `d`, curling down at the tip.
static func _claw(mb: OpBody.Mb, m: Material, base: Vector3, d: Vector3, ln: float, r: float) -> void:
	var dn := (d + Vector3(0, -0.9, 0)).normalized()
	OpBody.tube(mb, m, [base, base + d * ln * 0.45 + Vector3(0, 0.004, 0), base + (d * 0.7 + dn * 0.3) * ln, base + (d * 0.75 + dn * 0.55) * ln],
		[r, r * 0.75, r * 0.4, r * 0.03], 6, true, Vector3(0, 1, 0) if absf(d.y) < 0.9 else Vector3(0, 0, 1))
