class_name AlienRig
extends RefCounted
## The browser game's occupants (buildAlien/alienDef in src/04_chars.js, exported by tools/bake_aliens.mjs to
## models/alien_<kind>.glb): rigid parts placed between 15 joint points as drawAlienRig() does, with the points from
## poseChar()'s non-soldier walk and alienArms()'s species arm poses. Points are in the Char's own frame (facing -Z).

static var _meta := {}
static var _merged := {}

static func meta() -> Dictionary:
	if _meta.is_empty():
		_meta = Core.read_json("res://models/alien.json")
		if _meta.has("reptilian"):
			ReptBody.tune(_meta.reptilian)   # the rebuilt reptilian's leaner frame
			_meta["reptilian_brute"] = ReptBody.brute_meta(_meta.reptilian)
	return _meta

## A variant ("reptilian_brute") is its species' glb built to its own alien.json entry.
static func species_of(key: String) -> String:
	return key.get_slice("_", 0)

static func has(kind: String) -> bool:
	return meta().has(kind) and ResourceLoader.exists("res://models/alien_%s.glb" % species_of(kind))

var M: Dictionary
var kind := ""
var parts := {}
var pts: Array = []
var look := Vector3.ZERO
var jaw: Node3D
var mand: Array = []
var wings: Array = []
var hair: Node3D
var jaw_k := 0.0

func build(c: Node3D, k: String) -> void:
	kind = species_of(k)
	M = meta()[k]
	# the glb is read and its parts merged once per species (tens of milliseconds, a visible hitch when the occupants
	# came out at the crash, more on a phone); every alien after that shares the merged meshes
	if not _merged.has(k): _merged[k] = _template(k)
	for nm in _merged[k]:
		var tp: Dictionary = _merged[k][nm]
		var holder := Node3D.new()
		holder.name = nm
		var mi := MeshInstance3D.new()
		mi.mesh = tp.mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		holder.add_child(mi)
		for ps: PackedScene in tp.keep:
			var x: Node3D = ps.instantiate()
			holder.add_child(x)
			match str(x.name):
				"jaw": jaw = x
				"mand0", "mand1": mand.append(x)
				"wing0", "wing1": wings.append(x)
				"hair": hair = x
		c.add_child(holder)
		parts[nm] = holder
	pts.resize(15)
	pts.fill(Vector3.ZERO)

## One species' parts, read from its glb: per part the merged mesh and the live bits (jaw, mandibles, hair, wings)
## packed as scenes to copy. Built once and kept for the session.
static func _template(k: String) -> Dictionary:
	var out := {}
	var Mk_: Dictionary = meta()[k]
	var names := ["torso", "head", "hand0", "hand1", "foot0", "foot1"]
	for i in 8: names.append("limb%d" % i)
	for i in int(Mk_.ntail): names.append("tail%d" % i)
	for i in int(Mk_.nxl): names.append("xleg%d" % i)
	var sp := species_of(k)
	var scn := Core.scene("res://models/alien_%s.glb" % sp)
	# the head keeps its moving bits (jaw, mandibles, hair) and the torso its wings as live nodes; the rest is merged
	var live := {"head": ["jaw", "mand0", "mand1", "hair"], "torso": ["wing0", "wing1"]}
	for nm in names:
		var n := scn.find_child(nm, true, false) as Node3D
		if n == null: continue
		var keep: Array = []
		for ln in live.get(nm, []):
			var x := n.find_child(ln, true, false) as Node3D
			if x:
				var xf := OpRig._rel(x, n)
				x.get_parent().remove_child(x)
				x.owner = null
				for sub in x.find_children("*", "", true, false): sub.owner = null
				x.transform = xf
				for sub in x.find_children("*", "MeshInstance3D", true, false) + ([x] if x is MeshInstance3D else []):
					(sub as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
					if sp == "reptilian": (sub as MeshInstance3D).mesh = ReptBody.reskin((sub as MeshInstance3D).mesh, float(Mk_.head))
				for sub in x.find_children("*", "", true, false): sub.owner = x
				var ps := PackedScene.new()
				ps.pack(x)
				x.free()
				keep.append(ps)
		out[nm] = {"mesh": OpRig._merge(n), "keep": keep}
	scn.free()
	if sp == "reptilian": ReptBody.rebuild(out, Mk_)
	return out

## Build every species' parts ahead (during loading), so no alien is the first of its kind mid-mission.
static func warm(kinds: Array) -> void:
	for k in kinds:
		if has(k) and not _merged.has(k): _merged[k] = _template(k)

func _sc(name: String) -> Vector3:
	var a: Array = M.scale.get(name, [1, 1, 1])
	return Vector3(a[0], a[1], a[2])

func _place(name: String, at: Vector3, b: Basis, sc: Vector3) -> void:
	var n: Node3D = parts.get(name)
	if n: n.transform = Transform3D(b.scaled_local(sc), at)

# ---------------------------------------------------------------- pose
func pose(c: Char) -> void:
	var Hh: float = M.h
	var w: float = M.w
	var f := Vector3(0, 0, -1)
	var r := Vector3(1, 0, 0)
	var sp := c.speed_now
	var amp := clampf(sp / 3.2, 0, 1.25)
	var run := Core.sstep(4.2, 6.6, sp)
	var mv := Core.sstep(0.05, 0.7, sp)
	var p := fposmod(c.phase_t, TAU)
	var sinP := sin(p); var cosP := cos(p)
	var idle := 1.0 - mv
	var out := pts
	var setp := func(i: int, x: float, y: float, z: float) -> void: out[i] = r * x + f * z + Vector3(0, y, 0)
	var hunch := 0.07 if kind == "insectoid" else (0.1 if kind == "reptilian" else (0.02 if kind == "grey" else 0.0))
	var sway := (-sinP * 0.016 * mv + sin(G.t * 0.45 + c.seed) * 0.012 * idle) * Hh
	var bob := (0.5 + 0.5 * cos(2 * p)) * (0.014 + 0.02 * run) * Hh * mv
	var br := sin(G.t * 1.3 + c.seed) * 0.004
	var crouch := c.pose == "crouch"   # bent double to get through a door too low for it (the reptilian brute)
	var kneel := c.pose == "kneel" or c.pose == "plead" or crouch
	var pelY := Hh * (0.525 - hunch * 0.3) - bob
	var lean := (0.025 + amp * 0.035 + run * 0.09 + hunch) * Hh
	var pz := 0.0
	if kneel: pelY = Hh * (0.24 if crouch else 0.3)
	var tw := cosP * 0.032 * Hh * mv * (0.3 if c.aim > 0.5 else 1.0)
	setp.call(2, sway, pelY, pz)
	var cy := 0.24 if crouch else 0.31   # crouched: chest folded forward over the knees, head low
	setp.call(1, sway * 0.6, pelY + cy * Hh + br, pz + lean + (0.14 * Hh if crouch else 0.0))
	setp.call(0, sway * 0.4, pelY + (0.31 if crouch else 0.42) * Hh + br, pz + lean * 1.2 + 0.01 + (0.24 * Hh if crouch else 0.0))
	var ny := pelY + (0.22 if crouch else 0.29) * Hh + br
	var nz := pz + lean + (0.14 * Hh if crouch else 0.0)
	var sx := 0.105 * Hh * w
	var hx := 0.055 * Hh * w
	setp.call(3, -sx + sway * 0.6, ny, nz - tw)
	setp.call(4, sx + sway * 0.6, ny, nz + tw)
	setp.call(9, -hx + sway, pelY - 0.01, pz + tw * 0.5)
	setp.call(10, hx + sway, pelY - 0.01, pz - tw * 0.5)
	var st := Hh * (0.12 + 0.15 * amp) * mv
	var lift := (0.05 + 0.11 * run) * Hh * mv
	if kneel:
		setp.call(13, -hx, 0.02, pz - 0.26 * Hh); setp.call(14, hx, 0.02, pz - 0.26 * Hh)
		setp.call(11, -hx, 0.03, pz + 0.12 * Hh); setp.call(12, hx, 0.03, pz + 0.12 * Hh)
	else:
		for e in [[13, 9, 11, p, -1.0], [14, 10, 12, fmod(p + PI, TAU), 1.0]]:
			var ph: float = e[3]
			var fz: float; var fy := 0.0
			if ph < PI: fz = st * (1 - 2 * ph / PI)
			else:
				var u := (ph - PI) / PI
				fz = -st * cos(PI * u)
				fy = sin(PI * u) * lift + (run * 0.06 * Hh * mv if u < 0.4 else 0.0)
			setp.call(e[0], e[4] * hx * 1.25, fy, fz + pz)
	for e in [[13, 9, 11, -1.0], [14, 10, 12, 1.0]]:
		var L := 0.262 * Hh
		var d := minf((out[e[1]] as Vector3).distance_to(out[e[0]]), L * 1.99)
		var off := sqrt(maxf(L * L - d * d / 4, 0))
		out[e[2]] = (out[e[1]] + out[e[0]]) * 0.5 + f * (off * (-1.0 if kind == "insectoid" else 1.0)) + r * (e[3] * off * 0.12)
	# hands: the base pose (hands up when pleading, else hanging and swinging), then each species' own
	if crouch:
		setp.call(7, -sx * 1.3, pelY + 0.02 * Hh, nz + 0.1 * Hh); setp.call(8, sx * 1.3, pelY + 0.02 * Hh, nz + 0.1 * Hh)
	elif kneel:
		setp.call(7, -sx * 1.5, ny + 0.12 * Hh, nz - 0.04 * Hh); setp.call(8, sx * 1.5, ny + 0.12 * Hh, nz - 0.04 * Hh)
	else:
		var sw2 := 0.15 * Hh * mv * (1 + run * 0.4)
		var up := run * 0.13 * Hh
		setp.call(7, -sx * 1.22, pelY + 0.03 * Hh + up + maxf(0, -cosP) * up, nz * 0.5 - cosP * sw2 + up * 0.6)
		setp.call(8, sx * 1.22, pelY + 0.03 * Hh + up + maxf(0, cosP) * up, nz * 0.5 + cosP * sw2 + up * 0.6)
	_arms(c, kneel and not crouch, sx, mv)

## alienArms(): species arm poses, then elbows by two-bone IK at each species' arm length.
func _arms(c: Char, hy: bool, sx: float, mv: float) -> void:
	var out := pts
	var h: float = M.h
	var f := Vector3(0, 0, -1)
	var r := Vector3(1, 0, 0)
	var cs := cos(c.phase_t)
	var sp := 0.0
	var mid: Vector3 = (out[3] + out[4]) * 0.5
	var setp := func(i: int, x: float, y: float, z: float) -> void: out[i] = mid + r * x + f * z + Vector3(0, y * h, 0)
	if c.pose == "stand":
		if kind == "insectoid":
			var b := sin(G.t * 2.1 + c.seed) * 0.012
			for s in [-1.0, 1.0]: setp.call(7 if s < 0 else 8, s * sx * 0.8, 0.03 + b * s, (0.16 + s * cs * 0.03 * mv) * h)
		elif kind == "reptilian":
			var sw := cs * 0.1 * mv
			if c.aim > 0.5 or c.hostile:
				setp.call(8, sx * 0.75, -0.03, 0.3 * h); setp.call(7, -sx * 1.55, -0.1, 0.16 * h)
			else:
				setp.call(7, -sx * 1.5, -0.2, (0.09 - sw) * h); setp.call(8, sx * 1.5, -0.2, (0.09 + sw) * h)
		elif kind == "grey":
			var sw := cs * 0.08 * mv
			var tw := sin(G.t * 0.9 + c.seed) * 0.006
			if c.beh == "stare":
				setp.call(8, sx * 0.7, 0.03, 0.3 * h); setp.call(7, -sx * 1.4, -0.33, 0.03 * h)
			else:
				setp.call(7, -sx * 1.45, -0.345 + tw, (0.035 - sw) * h); setp.call(8, sx * 1.45, -0.345 - tw, (0.035 + sw) * h)
	var E: Array = M.elb
	var L: float = 0.158 * h * float(M.arm)
	for e in [[3, 5, 7, -1.0], [4, 6, 8, 1.0]]:
		var d := (out[e[0]] as Vector3).distance_to(out[e[2]])
		if d > L * 1.98:
			out[e[2]] = out[e[0]] + (out[e[2]] - out[e[0]]) * (L * 1.98 / d); d = L * 1.98
		var ax: Vector3 = (Vector3(0, E[1], 0) + r * (e[3] * E[0]) + f * E[2]).normalized()
		if hy: ax = r * e[3]
		out[e[1]] = (out[e[0]] + out[e[2]]) * 0.5 + ax * sqrt(maxf(L * L - d * d / 4, 0))

# ---------------------------------------------------------------- draw
func draw(c: Char, dt: float) -> void:
	if c.dead: return
	pose(c)
	var p := pts
	var h: float = M.h
	var alive := not c.dead
	var up: Vector3 = (p[1] - p[2]).normalized()
	var lf: Vector3 = (p[3] - p[4]).normalized()
	var fw := lf.cross(up).normalized()
	lf = up.cross(fw)
	_place("torso", (p[1] + p[2]) * 0.5, Basis(lf, up, fw), _sc("torso"))
	# head: follows the neck, turns to keep watching the player when it is in front
	var want := fw
	if alive and c.stun <= 0 and G.cam:
		var t2: Vector3 = c.global_transform.affine_inverse() * G.cam.global_position - p[0]
		t2.y *= 0.4
		t2 = t2.normalized()
		if t2.dot(fw) > 0.1: want = t2
	if look == Vector3.ZERO: look = want
	look = look.lerp(want, 0.1).normalized()
	_place("head", p[0], OpRig.basis_y((p[0] - p[1]).normalized(), look), _sc("head"))
	var ref := (fw + up * 0.9).normalized()
	for i in 8:
		var l: Array = OpRig.LIMBS[i]
		var a: Vector3 = p[l[0]]
		var y: Vector3 = p[l[1]] - a
		var ln := maxf(y.length(), 1e-4)
		y /= ln
		_place("limb%d" % i, a + y * ln * 0.5, OpRig.basis_y(y, ref), Vector3(h, ln / float(M.len[i]), h))
	for e in [[5, 7, "hand0", false], [6, 8, "hand1", false], [11, 13, "foot0", true], [12, 14, "foot1", true]]:
		var y2: Vector3 = (p[e[1]] - p[e[0]]).normalized()
		var b: Basis
		if not e[3]: b = OpRig.basis_y(y2, ref)
		else: b = OpRig.basis_y(Vector3.UP, Vector3(fw.x, 0, fw.z).normalized())
		_place(e[2], p[e[1]], b, _sc(e[2]))
	if jaw:
		jaw_k = lerpf(jaw_k, 1.0 if alive and (c.aim > 0.5 or c.hostile) else 0.0, 0.15)
		jaw.rotation.x = 0.08 + jaw_k * 0.5 + sin(G.t * 1.7 + c.seed) * 0.03
	if mand.size() == 2:
		var o := 0.2 + 0.3 * absf(sin(G.t * 7 + c.seed)) if alive else 0.5
		mand[0].rotation.z = o; mand[1].rotation.z = -o
	if wings.size() == 2:
		var lift := clampf((c.speed_now - 4.5) / 3, 0, 1) * 0.6
		var vib := sin(G.t * 95 + c.seed) * 0.12 if lift > 0.05 else 0.0
		wings[0].rotation = Vector3(0.04 + lift * 0.6 + vib, -(0.05 + lift * 0.55), 0)
		wings[1].rotation = Vector3(0.04 + lift * 0.6 - vib, 0.05 + lift * 0.55, 0)
	if hair:
		hair.rotation = Vector3(0.1 + minf(c.speed_now, 4) * 0.07 + sin(G.t * 0.8 + c.seed) * 0.05, 0, sin(G.t * 0.55 + c.seed * 2) * 0.035)
	# thick tail: droops from the hips, levels out, tip lifts; sways as it walks
	var nt := int(M.ntail)
	if nt > 0:
		var ap: Vector3 = p[2] - fw * 0.05 * h - up * 0.03 * h
		for i in nt:
			var t := float(i) / (nt - 1)
			var pitch := lerpf(ReptBody.TAIL.pitch0, ReptBody.TAIL.pitch1, t) if kind == "reptilian" else -0.62 + 0.95 * t
			var sw := sin(G.t * 1.5 - i * 0.5 + c.seed) * (0.05 + minf(c.speed_now, 5) * 0.02) * i
			var aq := ap + (fw * -cos(pitch) + Vector3.UP * sin(pitch) + lf * sw).normalized() * 0.1 * h * (1 - t * 0.2)
			var y3 := aq - ap
			var ln3 := maxf(y3.length(), 1e-4)
			var rad := h * (lerpf(ReptBody.TAIL.r0, ReptBody.TAIL.r1, pow(t, ReptBody.TAIL.curve)) if kind == "reptilian" else lerpf(0.064, 0.011, pow(t, 0.8)))
			_place("tail%d" % i, ap + y3 * 0.5, OpRig.basis_y(y3 / ln3, Vector3.UP), Vector3(rad, ln3, rad))
			ap = aq
