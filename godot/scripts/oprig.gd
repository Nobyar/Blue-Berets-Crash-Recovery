class_name OpRig
extends RefCounted
## The browser game's team operator (src/04z_human.js, exported by tools/bake_chars.mjs to models/op_<role>.glb):
## rigid parts placed every frame between the body's joint points exactly as drawHuman() does. The points come from the
## Char's animation skeleton (hips, spine, head, arms, legs), read in the Char's own frame, so the parts follow it when
## it falls over. Point numbering is the JS one: 0 head, 1 neck base, 2 pelvis, 3/4 shoulders L/R, 5/6 elbows,
## 7/8 hands, 9/10 hips, 11/12 knees, 13/14 feet.

const LIMBS := [[3, 5], [5, 7], [4, 6], [6, 8], [9, 11], [11, 13], [10, 12], [12, 14]]

static var _meta := {}

static func meta() -> Dictionary:
	if _meta.is_empty(): _meta = Core.read_json("res://models/op.json")
	return _meta

static func has(role: String) -> bool:
	return meta().has(role) and ResourceLoader.exists("res://models/op_%s.glb" % role)

var M: Dictionary
var parts := {}
var fa := 0.3
var sl := 0.45
var look := Vector3.ZERO
var pts: Array = []
var body := {}   # OpBody's sculpted parts for this role (they replace the baked ones) and their bone lengths

func build(c: Node3D, role: String, fore_len: float, shin_len: float) -> void:
	M = meta()[role]
	fa = fore_len; sl = shin_len
	var scn := Core.scene("res://models/op_%s.glb" % role)
	var names := ["chest", "pelvis", "neck", "head", "gun", "hand0", "hand1", "boot0", "boot1"]
	for i in 8: names.append("limb%d" % i)
	if not _merged.has(role):
		var mm := {}
		for nm in names:
			var n := scn.find_child(nm, true, false) as Node3D
			if n: mm[nm] = _merge(n)
		_merged[role] = mm
	scn.free()
	body = OpBody.parts(role, _merged[role], M)
	for nm in _merged[role]:
		var mi := MeshInstance3D.new()
		mi.name = nm
		mi.mesh = body.get(nm, _merged[role][nm])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		c.add_child(mi)
		parts[nm] = mi
	pts.resize(15)
	pts.fill(Vector3.ZERO)

## One mesh per part, one surface per material: ~160 mesh pieces per operator become 17 draw groups.
static var _merged := {}
static func _merge(root: Node3D) -> ArrayMesh:
	var by_mat := {}
	for x in root.find_children("*", "MeshInstance3D", true, false) + ([root] if root is MeshInstance3D else []):
		var mi := x as MeshInstance3D
		if mi.mesh == null: continue
		var xf := _rel(mi, root)
		for si in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(si)
			if not by_mat.has(mat):
				var st0 := SurfaceTool.new(); st0.begin(Mesh.PRIMITIVE_TRIANGLES)
				by_mat[mat] = st0
			(by_mat[mat] as SurfaceTool).append_from(mi.mesh, si, xf)
	var am := ArrayMesh.new()
	for mat in by_mat:
		var st: SurfaceTool = by_mat[mat]
		st.set_material(mat)
		st.commit(am)
	return am

static func _rel(n: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t

func _sc(name: String) -> Vector3:
	var a: Array = M.scale.get(name, [1, 1, 1])
	return Vector3(a[0], a[1], a[2])

## basisQ() from 04_chars.js: +Y along y, +Z as close to ref as it can be.
static func basis_y(y: Vector3, ref: Vector3) -> Basis:
	var x := y.cross(ref)
	if x.length_squared() < 1e-4:
		x = y.cross(Vector3(1, 0, 0))
		if x.length_squared() < 1e-4: x = Vector3(0, 0, 1)
	x = x.normalized()
	return Basis(x, y, x.cross(y).normalized())

func _place(name: String, at: Vector3, b: Basis, sc: Vector3) -> void:
	var n: Node3D = parts.get(name)
	if n == null: return
	n.transform = Transform3D(b.scaled_local(sc), at)

# ---------------------------------------------------------------- pose (poseChar + poseHuman, soldier branch)
const GAIT := {"run_at": [2.0, 3.0], "cad_walk": [1.25, 0.45], "cad_run": [2.45, 0.12], "duty": [0.62, 0.36], "roll": 0.08,
	"heel": 0.045, "heel_run": 0.06, "clear": 0.04, "kick": 0.1, "sprint_kick": 0.05, "flex": 0.012, "flex_run": 0.045,
	"bob_walk": 0.008, "bob_run": 0.012}
## Riding a snowmobile: boots this far out from the hip line and forward of the pelvis (x height).
const RIDE := {"foot_out": 0.12, "foot_fwd": 0.1}
var sp_s := -1.0
var sp_p := 0.0
var acc_s := 0.0
var shift := 0.0

static func sstep(a: float, b: float, x: float) -> float: return Core.sstep(a, b, x)

## The 15 joint points in the Char's own frame (feet on the ground at y = 0, facing -Z), as poseChar()/poseHuman()
## place them for a soldier: planted-foot walk and run cycle, hips that sink rather than over-stretch a leg, weight
## shifting at rest, rifle at low ready or shouldered, two-bone arms and legs.
func pose(c: Char, dt: float) -> void:
	var real := c.speed_now
	if sp_s < 0: sp_s = real; sp_p = real
	sp_s = lerpf(sp_s, real, 1.0 - exp(-dt * 9))
	acc_s = lerpf(acc_s, (real - sp_p) / maxf(dt, 1e-3), 1.0 - exp(-dt * 5))
	sp_p = real
	var sp := sp_s
	var Hh := c.height
	var w: float = M.w
	var f := Vector3(0, 0, -1)
	var r := Vector3(1, 0, 0)
	var run := sstep(GAIT.run_at[0], GAIT.run_at[1], sp)
	var cad := lerpf(GAIT.cad_walk[0] + GAIT.cad_walk[1] * sp, GAIT.cad_run[0] + GAIT.cad_run[1] * sp, run) * minf(1.0, sp / 0.3)
	var step := sp / cad if cad > 1e-3 else 0.0
	var du := lerpf(GAIT.duty[0], GAIT.duty[1], run)
	var amp := clampf(sp / 3.2, 0, 1.25)
	var mv := sstep(0.05, 0.7, sp)
	var p := fposmod(c.phase_t, TAU)
	var sinP := sin(p); var cosP := cos(p)
	var idle := 1.0 - mv
	var kneel := c.pose == "kneel"
	var sit := c.pose == "sit"
	var ride := c.pose == "ride"   # astride a snowmobile (seatDriver in 05_craft.js)
	var out := pts
	var setp := func(i: int, x: float, y: float, z: float) -> void: out[i] = r * x + f * z + Vector3(0, y, 0)
	var sway := (-sinP * 0.016 * mv + sin(G.t * 0.45 + c.seed) * 0.012 * idle) * Hh
	var bob: float = (((1 - run) * GAIT.bob_walk - run * GAIT.bob_run) * -cos(2 * (p - PI * du)) + GAIT.flex + GAIT.flex_run * run + sstep(5, 7.5, sp) * 0.012) * Hh * mv
	var br := sin(G.t * 1.3 + c.seed) * 0.004
	var pelY := Hh * (0.525 - 0.012 * run) - bob
	var lean: float = (0.025 + amp * 0.035 + run * (0.06 + 0.04 * sstep(4.5, 7.5, sp))) * Hh
	var pz := 0.0
	if kneel: pelY = Hh * 0.3
	if sit: pelY = Hh * 0.3; lean = 0.02
	if ride: pelY = Hh * 0.3; lean = 0.09 * Hh
	var tw := cosP * 0.032 * Hh * mv * (0.3 if c.aim > 0.5 else 1.0)
	setp.call(2, sway, pelY, pz)
	setp.call(1, sway * 0.6, pelY + 0.31 * Hh + br, pz + lean)
	setp.call(0, sway * 0.4, pelY + 0.42 * Hh + br, pz + lean * 1.2 + 0.01)
	var ny := pelY + 0.29 * Hh + br
	var nz := pz + lean
	var sx := 0.105 * Hh * w
	var hx := 0.055 * Hh * w
	setp.call(3, -sx + sway * 0.6, ny, nz - tw)
	setp.call(4, sx + sway * 0.6, ny, nz + tw)
	setp.call(9, -hx + sway, pelY - 0.01, pz + tw * 0.5)
	setp.call(10, hx + sway, pelY - 0.01, pz - tw * 0.5)
	if kneel:
		setp.call(13, -hx, 0.02, pz - 0.26 * Hh); setp.call(14, hx, 0.02, pz - 0.26 * Hh)
		setp.call(11, -hx, 0.03, pz + 0.12 * Hh); setp.call(12, hx, 0.03, pz + 0.12 * Hh)
	elif ride:
		# knees forward and out, boots on the running boards (c.straddle = their height over the Char's origin)
		var kx := hx + 0.07 * Hh
		var fx := hx + RIDE.foot_out * Hh
		setp.call(11, -kx, pelY - 0.05 * Hh, pz + 0.22 * Hh); setp.call(12, kx, pelY - 0.05 * Hh, pz + 0.22 * Hh)
		setp.call(13, -fx, c.straddle, pz + RIDE.foot_fwd * Hh); setp.call(14, fx, c.straddle, pz + RIDE.foot_fwd * Hh)
	elif sit:
		setp.call(13, -hx, 0.02, pz + 0.42 * Hh); setp.call(14, hx, 0.02, pz + 0.42 * Hh)
		setp.call(11, -hx, pelY + 0.02, pz + 0.25 * Hh); setp.call(12, hx, pelY + 0.02, pz + 0.25 * Hh)
	else:
		# the planted foot slides back under the hip at body speed, rolling heel to toe; the swing foot comes through
		# low at a walk, kicks up behind at a run and reaches forward for the next step
		var D := du * 2 * step
		var roll := minf(GAIT.roll * Hh * (1 - 0.6 * run), D * 0.4)
		var a := (D - roll) / 2
		var heel := lerpf(GAIT.heel, GAIT.heel_run, run) * Hh * mv
		var clr: float = (GAIT.clear + GAIT.kick * run + GAIT.sprint_kick * sstep(5, 7.5, sp)) * Hh * mv
		var ex := 0.75 + 0.25 * (1 - run)
		for e in [[13, p, -1.0], [14, fmod(p + PI, TAU), 1.0]]:
			var u0: float = e[1] / TAU
			var fz: float; var fy: float
			if u0 < du:
				var u := u0 / du
				var rl := sstep(0.5, 1, u)
				fz = a - D * u + roll * rl; fy = heel * rl
			else:
				var u := (u0 - du) / (1 - du)
				var su := pow(u, 1 + 0.35 * run)
				var s2 := su * su * (3 - 2 * su)
				fz = -a + 2 * a * s2
				fy = heel * (1 - sstep(0, 0.3, u)) + clr * sin(PI * pow(u, ex))
			setp.call(e[0], e[2] * hx * (1.25 - 0.4 * run), fy, fz + pz)
		# a leg can only reach so far: if a foot is out of reach, the hips sink instead
		var L2 := (OpBody.LEG.thigh + OpBody.LEG.shin) / 1.8 * Hh * 0.98
		var sink := 0.0
		for e in [[13, 9], [14, 10]]:
			var q: Vector3 = out[e[1]]; var b: Vector3 = out[e[0]]
			var dh := Vector2(q.x - b.x, q.z - b.z).length()
			var dy := q.y - b.y
			if dh < L2 and dy > 0: sink = maxf(sink, dy - sqrt(L2 * L2 - dh * dh))
		if sink > 0:
			for i in [0, 1, 2, 3, 4, 9, 10]: out[i].y -= sink
	# hands
	if kneel:
		setp.call(8, sx * 0.75, pelY + 0.17 * Hh, nz + 0.11 * Hh)
		setp.call(7, -sx * 0.35, pelY + 0.2 * Hh, nz + 0.25 * Hh)
	elif ride and c.grips.size() == 2:
		out[7] = c.grips[0]; out[8] = c.grips[1]   # gloves on the handlebar grips (Char frame), turning with the bar
	elif sit:
		setp.call(7, -sx * 1.1, pelY + 0.05 * Hh, nz + 0.15 * Hh); setp.call(8, sx * 1.1, pelY + 0.05 * Hh, nz + 0.15 * Hh)
	elif c.aim > 0.5:
		setp.call(8, sx * 0.45, ny - 0.045 * Hh, nz + 0.17 * Hh)
		setp.call(7, -sx * 0.15, ny - 0.06 * Hh, nz + 0.34 * Hh)
	else:  # low ready
		var wb := sin(2 * p) * 0.008 * Hh * mv
		var ws := sinP * 0.018 * Hh * mv
		setp.call(8, sx * 0.75 + ws, pelY + (0.17 + run * 0.04) * Hh + wb, nz + 0.11 * Hh)
		setp.call(7, -sx * 0.35 + ws, pelY + (0.2 + run * 0.06) * Hh + wb, nz + 0.25 * Hh)
	# poseHuman: feet meet the terrain, the pelvis rides between them; weight onto one leg at rest
	if c.pose == "stand":
		var xf := c.global_transform
		var by := c.global_position.y
		var g13 := clampf(Core.height_at((xf * out[13]).x, (xf * out[13]).z) - by, -0.45, 0.45)
		var g14 := clampf(Core.height_at((xf * out[14]).x, (xf * out[14]).z) - by, -0.45, 0.45)
		out[13].y += g13; out[14].y += g14
		var drop := minf(minf(g13, g14), 0) * 0.85 + maxf(maxf(g13, g14), 0) * 0.15
		var shn := 1.0 if sin(G.t * 0.21 + c.seed * 3) > 0 else -1.0
		shift = lerpf(shift, shn, 1.0 - exp(-dt * 1.2))
		var ws2 := shift * idle * 0.028 * Hh
		drop -= absf(shift) * idle * 0.012 * Hh
		var ln: float = clampf(acc_s, -6, 6) * 0.012 * Hh
		var hip_drop := sin(p - PI * (du - 0.5)) * 0.012 * Hh * mv
		var breathe := sin(G.t * 1.5 + c.seed) * 0.003 * Hh
		for i in [0, 1, 2, 3, 4, 9, 10]: out[i] += Vector3(r.x * ws2, drop, r.z * ws2)
		for i in [0, 1, 3, 4]: out[i] += f * ln - r * ws2 * 0.55 + Vector3(0, breathe, 0)
		out[0] += f * ln * 0.3 - r * ws2 * 0.25
		out[9].y -= hip_drop + shift * idle * 0.01 * Hh; out[10].y += hip_drop + shift * idle * 0.01 * Hh
		out[3].y += hip_drop * 0.6 + shift * idle * 0.006 * Hh; out[4].y -= hip_drop * 0.6 + shift * idle * 0.006 * Hh
		for i in [5, 6, 7, 8]:
			if c.aim > 0.5: out[i].y += drop
			else: out[i] += Vector3(r.x * ws2 * 0.6, drop + breathe * 0.5, r.z * ws2 * 0.6) + f * ln * 0.8
	# two-bone legs and arms: knees forward and a little out, elbows down, out and back
	# legs: thigh and shin at their real lengths (OpBody.LEG), knee forward and a little out
	var LT: float = OpBody.LEG.thigh * Hh / 1.8
	var LS: float = OpBody.LEG.shin * Hh / 1.8
	for e in [[13, 9, 11, -1.0], [14, 10, 12, 1.0]]:
		var Hp: Vector3 = out[e[1]]
		var dv: Vector3 = out[e[0]] - Hp
		var d := clampf(dv.length(), absf(LT - LS) + 1e-3, (LT + LS) * 0.995)
		var dir := dv.normalized() if dv.length_squared() > 1e-8 else Vector3.DOWN
		var a := (d * d + LT * LT - LS * LS) / (2 * d)
		var h := sqrt(maxf(LT * LT - a * a, 0))
		var ax: Vector3 = f + r * (e[3] * 0.14)
		var perp := ax - dir * ax.dot(dir)
		perp = perp.normalized() if perp.length_squared() > 1e-6 else f
		out[e[2]] = Hp + dir * a + perp * h
	# arms: upper arm and forearm at their real lengths (OpBody.ARM), elbow found on the circle the two bones allow
	var LU: float = OpBody.ARM.upper * Hh / 1.8
	var LF: float = OpBody.ARM.fore * Hh / 1.8
	for e in [[3, 5, 7, -1.0], [4, 6, 8, 1.0]]:
		var S: Vector3 = out[e[0]]
		var dv: Vector3 = out[e[2]] - S
		var d := clampf(dv.length(), absf(LU - LF) + 1e-3, (LU + LF) * 0.995)
		var dir := dv.normalized() if dv.length_squared() > 1e-8 else Vector3.DOWN
		var a := (d * d + LU * LU - LF * LF) / (2 * d)
		var h := sqrt(maxf(LU * LU - a * a, 0))
		var ax: Vector3 = (Vector3(0, -0.8, 0) + r * (e[3] * 0.55) - f * 0.35).normalized()
		if kneel: ax = (r * e[3]).normalized()
		var perp := ax - dir * ax.dot(dir)
		perp = perp.normalized() if perp.length_squared() > 1e-6 else ax
		out[e[1]] = S + dir * a + perp * h

func draw(c: Char, dt: float) -> void:
	if c.dead: return
	pose(c, dt)
	var p := pts
	var s: float = M.s
	var wf: float = M.wf
	var alive := not c.dead
	var up: Vector3 = (p[1] - p[2]).normalized()
	var lf: Vector3 = (p[3] - p[4]).normalized()
	var fw := lf.cross(up).normalized()
	lf = up.cross(fw)
	var br := 1.0 + sin(G.t * 1.5 + c.seed) * 0.012 if alive else 1.0
	var cs := _sc("chest")
	if body.has("chest"): cs = Vector3(s * (0.97 + 0.03 * wf), s, s * (0.97 + 0.03 * wf))
	_place("chest", p[1], Basis(lf, up, fw), Vector3(cs.x, cs.y, cs.z * br))
	var t1: Vector3 = (p[9] - p[10]).normalized()
	var t2 := t1.cross(up).normalized()
	t1 = up.cross(t2)
	_place("pelvis", p[2], Basis(t1, up, t2), Vector3.ONE * s if body.has("pelvis") else _sc("pelvis"))
	# limbs: arms twist with the chest, legs with the hips, so elbows point back and knees forward
	for i in 8:
		var l: Array = LIMBS[i]
		var a: Vector3 = p[l[0]]
		var y: Vector3 = p[l[1]] - a
		var ln: float = maxf(y.length(), 1e-4)
		y /= ln
		var ref := (fw + up * 0.4) if i < 4 else (t2 + up * 0.5)
		var k := (0.9 + 0.1 * wf) if i < 4 else wf
		var L0 := float(M.len[i])
		if body.len.has(i): k = s * (0.97 + 0.03 * wf); L0 = float(body.len[i]) * s
		_place("limb%d" % i, a + y * ln * 0.5, basis_y(y, ref), Vector3(s * k, ln / L0, s * k))
	# hands at the wrists, palms in (and round the rifle when carrying it)
	for e in [[5, 7, 1.0, "hand0"], [6, 8, -1.0, "hand1"]]:
		var y2: Vector3 = (p[e[1]] - p[e[0]]).normalized()
		var hin: Vector3 = lf * e[2]
		if alive and c.pose == "stand": hin += up * (-0.2 if e[2] > 0 else 0.9)
		_place(e[3], p[e[1]], basis_y(y2, hin), _sc(e[3]))
	# boots: flat on the ground under a standing operator, along the shin otherwise
	for i in 2:
		var ft: Vector3 = p[13 + i]
		var bn := "boot%d" % i
		var bsc := Vector3.ONE * s if body.has(bn) else _sc(bn)
		if alive and (c.pose == "stand" or c.pose == "ride"):
			var f2 := Vector3(fw.x, 0, fw.z).normalized()
			_place(bn, ft, Basis(Vector3.UP.cross(f2), Vector3.UP, f2), bsc)
		else:
			_place(bn, ft, basis_y((p[11 + i] - ft).normalized(), fw), bsc)
	# head: steady on the neck, scanning slowly; looks along the rifle when aiming
	var want := fw
	if alive and c.stun <= 0:
		if c.aim > 0.5: want = Vector3(fw.x, 0, fw.z).normalized()
		elif c.pose == "ride": want = (Vector3(fw.x, 0, fw.z).normalized() + Vector3(0, -0.12, 0)).normalized()   # eyes on the snow ahead
		else:
			var a2 := sin(G.t * 0.31 + c.seed) * 0.6 + sin(G.t * 0.13 + c.seed * 2) * 0.3
			want = fw * cos(a2) + lf * sin(a2); want.y -= 0.05
	if look == Vector3.ZERO: look = want
	look = look.lerp(want, 1.0 - exp(-dt * 5)).normalized()
	var hy: Vector3 = (p[0] - p[1]).normalized()
	if alive: hy = hy.lerp(up, 0.6).normalized()
	var hb := basis_y(hy, look)
	if c.aim > 0.5 and alive: hb = hb * Basis.from_euler(Vector3(0.1, 0, -0.16))
	if body.has("head"): _place("head", p[0] - hy * OpBody.HEAD_DROP * s, hb, Vector3.ONE * OpBody.HEAD_UNIT * (0.75 + 0.25 * s))
	else: _place("head", p[0], hb, Vector3.ONE * float(M.head) * 1.1)
	var n1: Vector3 = p[1] + up * 0.01 * s
	var n2: Vector3 = p[0] - hy * 0.07 * s
	var ny := n2 - n1
	var nl := maxf(ny.length(), 1e-4)
	ny /= nl
	var nk := s * (OpBody.NECK_THICK if body.has("head") else 1.0)
	_place("neck", n1 + ny * nl / 2, basis_y(ny, fw), Vector3(nk, nl, nk))
	# rifle: along the line from the firing hand to the support hand, or straight ahead when aiming
	var gun: Node3D = parts.get("gun")
	if gun:
		gun.visible = alive and c.pose != "ride"   # slung while riding (the JS rider has no rifle in hand)
		if gun.visible:
			var d: Vector3 = (p[7] - p[8]).normalized()
			if c.aim > 0.5: d = Vector3(fw.x, 0, fw.z).normalized()
			var gx := d.cross(Vector3.UP).normalized()
			var gz := gx.cross(d)
			_place("gun", p[8] + d * 0.08 + gz * 0.04, Basis(gx, d, gz), _sc("gun"))
