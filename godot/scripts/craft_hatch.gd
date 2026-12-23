class_name CraftHatch
extends Node3D
## The hatch on a wreck's hull, where the breaching charge goes: modelled per species so each craft has its own
## unmistakable door. Built in code (like everything else) in the hatch's own frame (x right, y up, z out of the
## skin along craft.hatch_sn), then bent onto the crumpled skin: a grid of rays through the craft's skin
## TriangleMesh gives the skin's depth under every point, and a gentle curve through them the lie of the frame.
##   grey       iris hatch: nine spiral blades in a bolted collar, clamp lugs, glyph panel
##   insectoid  sphincter: chitin petals closing on a glowing slit, amber resin lip, ribs and spines
##   reptilian  armoured blast door: two leaves, hazard band, hydraulic rams, hex bolts, script panel
##   nordic     pointed-arch petal door: four pearl petals, gold filigree, a star crystal, gold finials; drawn
##              tall and flat-silled (up to NORDIC_W x NORDIC_H, as much as the hull has room for) for their 2.5 m
##              occupants, who duck under a lower one (mission._emerge_tick, Char.stoop)
## Parts: frame (stays on the hull), door (blown off by the charge), void (the dark behind the door; the tech
## chamber can free it to open the way in), mark (the team's paint line round the hatch, shown by HatchMark).

## Size of the opening the door covers (metres, w x h), centred on craft.hatch_p.
const OPEN := {"grey": Vector2(1.8, 1.8), "insectoid": Vector2(1.6, 2.1), "reptilian": Vector2(1.5, 2.7), "nordic": Vector2(1.4, 2.9)}
## Half extents of the whole fitting (frame and trim), used by the hatch search to want skin under all of it.
const SIZE := {"grey": Vector2(1.9, 1.35), "insectoid": Vector2(1.35, 1.65), "reptilian": Vector2(1.25, 1.76), "nordic": Vector2(1.0, 1.4)}
const GRID := 0.2        # skin depth sample spacing (m)
const SHAPE_MS := 6.0    # time a frame given to shaping the hatch while the wreck settles
const PROBE := 1.6       # depth rays start this far out of the hatch plane (past any bulge of the skin)

var species := "grey"
var frame_mi: MeshInstance3D
var door: Node3D
var void_mi: MeshInstance3D
var mark_mi: MeshInstance3D
var face := 0.07         # door front, metres out from the skin at the centre (the charge sits there)
var opening := PackedVector2Array()   # the clear way through the frame (hatch frame, before _sy), set by the species' shape
var frame_edge := PackedVector2Array()   # the whole fitting's outer edge (hatch frame, before _sy)
var nh := NORDIC_H       # the nordic opening's height as built, and how far its middle sits above (+) the hatch centre
var nyc := 0.0
var _ok := PackedByteArray()   # depth samples that met the skin (not filled in from a neighbour)
var blown := false

var _st := {}            # "group|mat" -> SurfaceTool
var _mats := {}
var _dg := PackedFloat32Array()
var _gw := 0; var _gh := 0; var _gx := 0.0; var _gy := 0.0
var _sy := 1.0           # vertical stretch of a whole design (the reptilian door is drawn 2.0 m tall, built 2.7)
const NORDIC_W := 1.4     # nordic clear opening: the occupants stand 2.5 m (alien.json), 0.52 m across the shoulders,
const NORDIC_H := 2.9     # so at full height the arch springs 1.69 m up and peaks 2.9 m over the sill (the old 1.26 x 1.98 oval
const NORDIC_MIN := 2.0   # was half their height at the head); on a low or sunk hull it is cut down to fit, never under this
const NORDIC_BAND := 0.25 # the gold frame round the opening
const NORDIC_CURVE := 0.8 # metres the skin may fall away under the frame (it is bent onto it) before the arch stops
const REPT_SY := 1.35    # reptilian door 2.0 -> 2.7 m: its occupants stand 2.38 m and the chamber passage is 2.7 m

## Build the hatch for craft c (after its _settle) under parent; returns it.
static func build(parent: Node3D, c) -> CraftHatch:
	var h := CraftHatch.new()
	h.name = "hatch"
	parent.add_child(h)
	h.species = c.species
	var z: Vector3 = c.hatch_sn if c.hatch_sn != Vector3.ZERO else c.hatch_n
	if z.y < -0.25:   # on the curve of a belly: lean it no further toward the ground than this, and bend the rest
		var hz: Vector3 = Vector3(z.x, 0, z.z).normalized() if Vector2(z.x, z.z).length() > 0.05 else c.hatch_n
		z = (hz * sqrt(1.0 - 0.25 * 0.25) + Vector3(0, -0.25, 0)).normalized()
	var x := Vector3.UP.cross(z)
	if x.length() < 0.1: x = Vector3.RIGHT.cross(z)
	x = x.normalized()
	var y := z.cross(x).normalized()
	h.global_transform = Transform3D(Basis(x, y, z), c.hatch_p)
	h._sample(c)
	h._fit_plane()
	h._sample(c)
	h._make()
	return h

## build() a step per frame (each sampling pass, the shapes and the meshes are 5-25 ms each here): the crash frame did them all.
static func build_staged(parent: Node3D, c) -> CraftHatch:
	var h := CraftHatch.new()
	h.name = "hatch"
	h.visible = false
	parent.add_child(h)
	h.species = c.species
	var z: Vector3 = c.hatch_sn if c.hatch_sn != Vector3.ZERO else c.hatch_n
	if z.y < -0.25:
		var hz: Vector3 = Vector3(z.x, 0, z.z).normalized() if Vector2(z.x, z.z).length() > 0.05 else c.hatch_n
		z = (hz * sqrt(1.0 - 0.25 * 0.25) + Vector3(0, -0.25, 0)).normalized()
	var x := Vector3.UP.cross(z)
	if x.length() < 0.1: x = Vector3.RIGHT.cross(z)
	x = x.normalized()
	var y := z.cross(x).normalized()
	h.global_transform = Transform3D(Basis(x, y, z), c.hatch_p)
	var tree := parent.get_tree()
	for step in 4:
		await tree.process_frame
		if not is_instance_valid(h) or not is_instance_valid(c): return h
		match step:
			0: h._sample(c)
			1: h._fit_plane(); h._sample(c)
			2:
				h._listing = true; h._make_shapes(); h._listing = false
				while not h._shape_some(SHAPE_MS):
					await tree.process_frame
					if not is_instance_valid(h) or not is_instance_valid(c): return h
			3: h._make_nodes()
	h.visible = true
	return h

## Turn the hatch to the skin's average plane under it (a least-squares fit of the depth samples), so a door on a
## sloping or curved patch lies along it instead of standing proud of it at one edge.
func _fit_plane() -> void:
	var sz: Vector2 = SIZE.get(species, SIZE.grey)
	var sxx := 0.0; var syy := 0.0; var sxy := 0.0; var sxd := 0.0; var syd := 0.0; var sd := 0.0; var n := 0
	for j in _gh:
		for i in _gw:
			var x := -_gx + i * GRID; var y := -_gy + j * GRID
			if absf(x) > sz.x or absf(y) > sz.y: continue
			var d := _dg[j * _gw + i]
			sxx += x * x; syy += y * y; sxy += x * y; sxd += x * d; syd += y * d; sd += d; n += 1
	if n < 6: return
	# d = a x + b y (+ c, which is ~0 by construction): solve the 2x2 normal equations
	var det := sxx * syy - sxy * sxy
	if absf(det) < 1e-6: return
	var a := (sxd * syy - syd * sxy) / det
	var b := (syd * sxx - sxd * sxy) / det
	var B := global_transform.basis
	var z := (B.z - B.x * a - B.y * b).normalized()
	if z.y < -0.25 or z.y > 0.8: return   # don't lay a door face down or flat on a roof
	var x := Vector3.UP.cross(z).normalized()
	global_transform = Transform3D(Basis(x, z.cross(x).normalized(), z), global_transform.origin)

## Where the charge goes and which way it faces (on the door, at its centre).
func charge_at() -> Array:
	var z := global_transform.basis.z.normalized()
	return [global_transform.origin + z * (face + _depth(0, 0)), z]

## Size of the opening as built (the nordic arch is fitted to the hull; the rest are OPEN).
func open_size() -> Vector2:
	return Vector2(NORDIC_W, nh) if species == "nordic" else OPEN.get(species, OPEN.grey)

## Bottom and top of the opening in the hatch's own frame, before _sy.
func _span() -> Vector2:
	if species == "nordic": return Vector2(nyc - nh * 0.5, nyc + nh * 0.5)
	var hy: float = (OPEN.get(species, OPEN.grey) as Vector2).y * 0.5 / _sy
	return Vector2(-hy, hy)

## World height of the top of the opening (its lowest, back or front of the frame).
func open_top() -> float:
	var t := INF
	for z in [-0.3, 0.16]: t = minf(t, (global_transform * _b(Vector3(0, _span().y, z))).y)
	return t

## The clear way through the frame once the door is gone, in the hatch's own frame (x right, y up, metres).
func opening_outline() -> PackedVector2Array:
	var op: Vector2 = OPEN.get(species, OPEN.grey) * 0.5
	var src := opening if not opening.is_empty() else PackedVector2Array([Vector2(-op.x, -op.y), Vector2(op.x, -op.y), Vector2(op.x, op.y), Vector2(-op.x, op.y)])
	var out := PackedVector2Array()
	for p in src: out.append(Vector2(p.x, p.y * _sy))
	return out

## World height of the frame's lower inner edge (the top of its sill band), the highest point of it across the opening
## from the back of the frame to its face: a floor through the doorway at least this high clears it, also where the
## hatch leans back on a hull that curves under.
func sill_top() -> float:
	var op: Vector2 = open_size() * 0.5
	var y := _span().x
	var top := -INF
	for k in 9:
		var x := lerpf(-op.x, op.x, k / 8.0) * 0.9
		for z in [-0.3, 0.16]:
			top = maxf(top, (global_transform * _b(Vector3(x, y, z))).y)
	return top

## The fitting's outer edge, in the hatch's own frame (metres).
func frame_outline() -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in frame_edge: out.append(Vector2(p.x, p.y * _sy))
	return out

## World points along the front edge of the frame's sill band (where a floor over it has to reach out to).
func sill_front() -> PackedVector3Array:
	var op: Vector2 = open_size() * 0.5
	var y := _span().x - NORDIC_BAND if species == "nordic" else _span().x
	var out := PackedVector3Array()
	for k in 5: out.append(global_transform * _b(Vector3(lerpf(-op.x, op.x, k / 4.0), y, 0.16)))
	return out

## Where the blown door may not land: the walk to and from the doorway, in a frame at the foot of the way in
## (x to the side, y out from the hull along the ground, metres). The ramp (or flat approach) from the foot back up to
## the mouth, the fan the occupants spread over as they step off its foot (Chamber.exit_path: lanes up to 1.5 x 1.6 m
## out to the side, 2.6 m on), and the straight approach out front, all with some room round them.
const LANE_X := 3.0        # half width of the walk-out fan at its far end (lanes reach 2.4 m; a body is 0.6 across)
const FAN_D := 3.2         # how far past the ramp's foot that fan runs
const APPROACH := [1.1, 9.0]   # straight-on approach to the foot: half width, length
const DOOR_GAP := 0.5      # the door's nearest edge stays at least this far out of the walk
static func walk_zone(ramp_len: float, half_w: float) -> Array[PackedVector2Array]:
	var w := maxf(half_w, 0.7) + 0.3
	var back := ramp_len + 1.5   # up the ramp and on into the doorway
	return [
		PackedVector2Array([Vector2(-w, -back), Vector2(w, -back), Vector2(w, 0.0), Vector2(-w, 0.0)]),
		PackedVector2Array([Vector2(-w, 0.0), Vector2(w, 0.0), Vector2(LANE_X, FAN_D), Vector2(-LANE_X, FAN_D)]),
		PackedVector2Array([Vector2(-APPROACH[0], 0.0), Vector2(APPROACH[0], 0.0), Vector2(APPROACH[0], APPROACH[1]), Vector2(-APPROACH[0], APPROACH[1])]),
	]

## How far a point (zone frame) is from the walk zone: negative inside it.
static func zone_gap(zone: Array[PackedVector2Array], q: Vector2) -> float:
	var best := INF
	for P in zone:
		var d := INF
		for i in P.size(): d = minf(d, Geometry2D.get_closest_point_to_segment(q, P[i], P[(i + 1) % P.size()]).distance_to(q))
		# convex outlines: inside when on the inner side of every edge (Geometry2D.is_point_in_polygon misreads edges)
		var inside := true
		var cw := (P[1] - P[0]).cross(P[2] - P[1]) < 0.0
		for i in P.size():
			var e := P[(i + 1) % P.size()] - P[i]
			var c := e.cross(q - P[i])
			if (c > 0.0) == cw and absf(c) > 1e-6: inside = false; break
		best = minf(best, -d if inside else d)
	return best

## The frame the walk zone is drawn in, from the chamber's ramp (or, with none, the hatch's standing spot): [foot, side, out].
func zone_frame(stand: Vector3, ch: Node3D = null) -> Array:
	if ch and is_instance_valid(ch) and ch.get("ramp_len") != null and (ch.get("ready_") or ch.get("opened")):
		var out: Vector3 = -ch.transform.basis.z; out.y = 0; out = out.normalized()
		var rl: float = ch.get("ramp_len")
		var foot: Vector3 = ch.call("to_w", 0.0, 0.0, float(ch.get("mouth")) - rl)
		return [foot, Vector3(-out.z, 0, out.x), out, rl, float(ch.get("door_w")) * 0.5]
	var z := global_transform.basis.z; z.y = 0; z = z.normalized()
	var op: Vector2 = open_size()
	var to_stand := Vector2(stand.x - global_position.x, stand.z - global_position.z).length()
	return [stand, Vector3(-z.z, 0, z.x), z, to_stand, op.x * 0.5]

## The door's corners on the ground plane in the zone frame, about its own origin (after it is turned to lie).
func _door_flat(side: Vector3, out: Vector3) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var o := door.global_position
	for mi: MeshInstance3D in door.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null: continue
		var xf := mi.global_transform
		var fs := mi.mesh.get_faces()
		for k in range(0, fs.size(), 3):
			var v: Vector3 = xf * fs[k] - o
			pts.append(Vector2(v.dot(side), v.dot(out)))
	return pts

## The charge went off: the door is thrown out past the foot of the way in and off to one side of it, clear of the
## ramp, the occupants' walk out and the approach (walk_zone), and the dark behind it shows. ch is the room behind
## the hatch (chamber.gd) when it is laid out: its ramp sets where the walk runs.
func blow(stand: Vector3, ch: Node3D = null) -> void:
	if blown: return
	blown = true
	if is_instance_valid(void_mi) and not void_mi.is_queued_for_deletion(): void_mi.visible = true
	var fr := zone_frame(stand, ch)
	var foot: Vector3 = fr[0]; var side: Vector3 = fr[1]; var out: Vector3 = fr[2]
	var zone := walk_zone(fr[3], fr[4])
	var dt := door.global_transform
	remove_child(door)
	get_parent().add_child(door)
	# lying face up, turned and tipped a little, as if it came down on an edge
	var b := Basis(Vector3.RIGHT, -PI / 2).rotated(Vector3.UP, randf() * TAU).rotated(Vector3(1, 0, 0), randf_range(-0.12, 0.12))
	door.global_transform = Transform3D(b, foot + b.z * 0.15)
	# its footprint as it lies, then a spot past the foot and off to a side where none of it is in the walk
	var flat := _door_flat(side, out)
	var lo := Vector2(INF, INF); var hi := Vector2(-INF, -INF)
	for q in flat: lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y)); hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
	var s := 1.0 if randf() < 0.5 else -1.0
	var land := foot
	for tries in 24:
		var sd := s if tries % 2 == 0 else -s   # this side, then the other
		var push := 0.6 * float(tries / 2)
		var cx := (LANE_X + DOOR_GAP + randf_range(0.1, 0.9) + push) * sd - (lo.x if sd > 0 else hi.x)
		var cy := randf_range(0.6, 2.2) + push * 0.5 - lo.y
		land = foot + side * cx + out * cy
		var ok := true
		for q in flat:
			if zone_gap(zone, q + Vector2(cx, cy)) < DOOR_GAP: ok = false; break
		# and not into the hull's footprint (a long low hull can reach round beside the way in)
		if ok and G.wreck.has("pos"):
			var r := maxf(hi.x - lo.x, hi.y - lo.y) * 0.5
			var pushed: Vector3 = G.wreck_push(land, r)
			if Vector2(pushed.x - land.x, pushed.z - land.z).length() > 0.05: ok = false
		if ok: break
	land.y = Core.height_at(land.x, land.z)
	door.global_transform = Transform3D(b, land + b.z * 0.15)
	# then let down until its lowest point rests on the ground (it was bent to the hull, and a tall door tips a long way)
	var rest := INF
	for mi: MeshInstance3D in door.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null: continue
		var xf := mi.global_transform
		var fs := mi.mesh.get_faces()
		for k in range(0, fs.size(), 3):
			var v: Vector3 = xf * fs[k]
			rest = minf(rest, v.y - Core.height_at(v.x, v.z))
	if rest < INF: door.global_position.y -= rest - 0.02
	door.set_meta("from", dt)

## How far the blown door's nearest point is from the walk zone (negative: that far into it), for tests.
func door_gap(stand: Vector3, ch: Node3D = null) -> float:
	var fr := zone_frame(stand, ch)
	var zone := walk_zone(fr[3], fr[4])
	var o: Vector3 = door.global_position - (fr[0] as Vector3)
	var off := Vector2(o.dot(fr[1]), o.dot(fr[2]))
	var g := INF
	for q in _door_flat(fr[1], fr[2]): g = minf(g, zone_gap(zone, q + off))
	return g

# ---------------------------------------------------------------- skin depth

func _sample(c) -> void:
	var sz: Vector2 = SIZE.get(species, SIZE.grey)
	_gx = sz.x + 1.0; _gy = sz.y + 1.0   # the insectoid ribs and the nordic spurs reach past the frame
	_gw = int(ceil(2.0 * _gx / GRID)) + 1; _gh = int(ceil(2.0 * _gy / GRID)) + 1
	_dg.resize(_gw * _gh)
	var tm: TriangleMesh = c.wreck_tm
	var xf := global_transform
	var ok := PackedByteArray(); ok.resize(_gw * _gh)
	for j in _gh:
		for i in _gw:
			var k := j * _gw + i
			_dg[k] = 0.0; ok[k] = 0
			if tm == null: continue
			var o := xf * Vector3(-_gx + i * GRID, -_gy + j * GRID, PROBE)
			var r := tm.intersect_ray(o, -xf.basis.z)
			if r.is_empty(): continue
			var d := PROBE - o.distance_to(r.position)
			if d < -0.9 or d > 1.3: continue
			_dg[k] = d; ok[k] = 1
	_ok = ok.duplicate()
	# fill holes (off the edge of the hull) from the nearest sampled neighbour in the row, then the column
	for pass_ in 2:
		for j in _gh:
			for i in _gw:
				var k := j * _gw + i
				if ok[k]: continue
				for s in range(1, maxi(_gw, _gh)):
					var cand := [[i - s, j], [i + s, j]] if pass_ == 0 else [[i, j - s], [i, j + s]]
					var got := false
					for q in cand:
						if q[0] >= 0 and q[0] < _gw and q[1] >= 0 and q[1] < _gh and ok[q[1] * _gw + q[0]]:
							_dg[k] = _dg[q[1] * _gw + q[0]]; ok[k] = 2; got = true; break
					if got: break
	# ride on the highest skin round each sample (a 3x3 max): a dent or crease between samples can't poke
	# through the door's face, and the embedded walls hide any gap under an edge
	var hi := _dg.duplicate()
	for j in _gh:
		for i in _gw:
			var m := -INF
			for dj in range(-1, 2):
				for di in range(-1, 2):
					var ii := clampi(i + di, 0, _gw - 1); var jj := clampi(j + dj, 0, _gh - 1)
					m = maxf(m, _dg[jj * _gw + ii])
			hi[j * _gw + i] = m
	_dg = hi
	# the centre sits at 0 by construction (hatch_p is on the skin); keep it exactly there
	var d0 := _raw(0, 0)
	for k in _dg.size(): _dg[k] -= d0
	_smooth()

## The fitting is stiff: it is bent to a gentle curve through the skin (the raw samples wrapped it round every dent and rim),
## stands far enough off it to clear all but the odd bump, and its walls reach back down to where the skin falls away.
const BEND := 0.10          # greatest curvature (per metre) it takes
const LIFT := 1.10          # and the most it stands off
var _q := PackedFloat32Array([0, 0, 0, 0, 0, 0])   # d = q0 + q1 x + q2 y + q3 x^2 + q4 y^2 + q5 xy
var _deep := 0.3            # how far back the frame's walls go
var _hug := false           # parts that lie on the skin itself (paint, roots) follow the raw samples
func _smooth() -> void:
	var sz: Vector2 = SIZE.get(species, SIZE.grey)
	var pts: Array[Vector3] = []
	var mx := 0.0; var my := 0.0; var md := 0.0
	for j in _gh:
		for i in _gw:
			var v := Vector3(-_gx + i * GRID, -_gy + j * GRID, _dg[j * _gw + i])
			if absf(v.x) > sz.x or absf(v.y) > sz.y: continue
			pts.append(v); mx += v.x * v.x; my += v.y * v.y; md += v.z
	if pts.size() < 6: return
	mx /= pts.size(); my /= pts.size(); md /= pts.size()
	var num := [0.0, 0.0, 0.0, 0.0, 0.0]; var den := [1e-6, 1e-6, 1e-6, 1e-6, 1e-6]
	for v in pts:   # the samples lie on an even, centred grid, so these terms do not mix
		var f := [v.x, v.y, v.x * v.x - mx, v.y * v.y - my, v.x * v.y]
		for k in 5: num[k] += f[k] * v.z; den[k] += f[k] * f[k]
	var c := []
	for k in 5: c.append(clampf(num[k] / den[k], -0.35 if k < 2 else -BEND, 0.35 if k < 2 else BEND))
	_q = PackedFloat32Array([md - c[2] * mx - c[3] * my, c[0], c[1], c[2], c[3], c[4]])
	var off := PackedFloat32Array()
	for v in pts:
		if v.x * v.x / (sz.x * sz.x) + v.y * v.y / (sz.y * sz.y) < 1.1: off.append(v.z - _depth(v.x, v.y))
	off.sort()
	var up := _q[0]
	var over := maxf(off[int(off.size() * 0.98)], 0.0)
	over += 0.36 * smoothstep(0.35, 0.9, over)   # a sharp rim comes to its edge between the samples
	_q[0] = clampf(_q[0] + over, 0.0, LIFT)
	up = _q[0] - up
	_deep = clampf(up - off[int(off.size() * 0.08)] + 0.12, 0.3, 1.6)

func _depth(x: float, y: float) -> float:
	return _q[0] + _q[1] * x + _q[2] * y + _q[3] * x * x + _q[4] * y * y + _q[5] * x * y

func _raw(x: float, y: float) -> float:
	if _dg.is_empty(): return 0.0
	var fx := clampf((x + _gx) / GRID, 0, _gw - 1.001)
	var fy := clampf((y + _gy) / GRID, 0, _gh - 1.001)
	var i := int(fx); var j := int(fy)
	var tx := fx - i; var ty := fy - j
	var a := lerpf(_dg[j * _gw + i], _dg[j * _gw + i + 1], tx)
	var b := lerpf(_dg[(j + 1) * _gw + i], _dg[(j + 1) * _gw + i + 1], tx)
	return lerpf(a, b, ty)

# ---------------------------------------------------------------- materials

const LOOK := {   # [colour, roughness, metallic, tile, the tile's mean, metres it covers] or [colour, glow]
	"grey": {"hull": [Color(0.70, 0.73, 0.77), 0.8, 0.55, "srf_steel", 0.42, 0.9], "trim": [Color(0.34, 0.36, 0.40), 0.9, 0.6, "srf_steel", 0.42, 0.6], "door": [Color(0.58, 0.62, 0.67), 0.7, 0.65, "srf_steel", 0.42, 0.8], "glow": [Color(0.45, 0.85, 1.0), 1.2]},
	"insectoid": {"chitin": [Color(0.13, 0.20, 0.17), 0.75, 0.25, "hulldet_chitin", 0.36, 0.7], "door": [Color(0.19, 0.29, 0.20), 0.6, 0.2, "hulldet_chitin", 0.36, 0.5], "resin": [Color(0.40, 0.25, 0.10), 0.55, 0.05, "hulldet_chitin", 0.36, 0.9], "glow": [Color(0.4, 1.0, 0.5), 0.7]},
	"reptilian": {"armor": [Color(0.36, 0.37, 0.36), 1.0, 0.45, "srf_paint", 0.42, 1.2], "door": [Color(0.46, 0.46, 0.43), 1.0, 0.35, "srf_paint", 0.42, 1.0], "chrome": [Color(0.76, 0.77, 0.79), 0.6, 0.8, "srf_steel", 0.42, 0.5], "amber": [Color(0.85, 0.47, 0.08), 1.0, 0.1, "srf_paint", 0.42, 0.8], "black": [Color(0.05, 0.05, 0.05), 1.0, 0.1, "srf_paint", 0.42, 0.8], "glow": [Color(1.0, 0.42, 0.1), 1.3]},
	"nordic": {"gold": [Color(0.86, 0.66, 0.30), 0.6, 0.8, "srf_steel", 0.42, 0.7], "pearl": [Color(0.91, 0.88, 0.81), 1.2, 0.15, "chm_nordic_wall", 0.53, 1.6], "glow": [Color(1.0, 0.86, 0.5), 0.8], "crystal": [Color(0.85, 0.95, 1.0), 1.6]},
}

func _mat(key: String) -> Material:
	if _mats.has(key): return _mats[key]
	var m := StandardMaterial3D.new()
	if key == "dark":
		m.albedo_color = Color(0.008, 0.008, 0.01); m.roughness = 1.0
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # a hole: no light gets in
	elif key == "paint":
		m.albedo_color = HatchMark.PAINT; m.roughness = 0.95
	else:
		var v: Array = LOOK[species][key]
		if v.size() == 2:
			m.albedo_color = (v[0] as Color) * 0.35
			m.emission_enabled = true; m.emission = v[0]; m.emission_energy_multiplier = v[1]
		else:   # the shared surface tiles, with the shade in the joints carried by the vertex colours
			m.albedo_color = Color((v[0] as Color).srgb_to_linear() * (1.0 / float(v[4])), 1.0).linear_to_srgb()
			m.vertex_color_use_as_albedo = true
			m.roughness = v[1]; m.metallic = v[2]
			m.albedo_texture = load("res://textures/%s.png" % v[3])
			m.roughness_texture = m.albedo_texture
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_ALPHA
			m.normal_enabled = true
			m.normal_texture = load("res://textures/%s_n.png" % v[3])
			m.normal_scale = 0.7
			m.uv1_scale = Vector3.ONE / float(v[5])
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mats[key] = m
	return m

# ---------------------------------------------------------------- geometry

## While a hatch is built over several frames its parts are listed first (cheap) and shaped a few at a time (_shape_some).
var _listing := false
var _todo: Array = []     # [the part's call, whether it lies on the skin]
func _later(part: Callable) -> bool:
	if _listing: _todo.append([part, _hug])
	return _listing

func _shape_some(ms: float) -> bool:
	var t := Time.get_ticks_usec()
	while not _todo.is_empty():
		if Time.get_ticks_usec() - t > ms * 1000.0: return false
		var e: Array = _todo.pop_front()
		_hug = e[1]
		(e[0] as Callable).call()
	_hug = false
	return true

func _s(group: String, key: String) -> SurfaceTool:
	var k := group + "|" + key
	if not _st.has(k):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_st[k] = st
	return _st[k]

## A vertex in the hatch frame, bent onto the skin.
func _b(p: Vector3) -> Vector3:
	var y := p.y * _sy
	return Vector3(p.x, y, p.z + (maxf(_raw(p.x, y), _depth(p.x, y) - 0.15) if _hug else _depth(p.x, y)))

## Its normal, leaning with the bend.
func _bn(p: Vector3, n: Vector3) -> Vector3:
	var y := p.y * _sy
	return Vector3(n.x - n.z * (_q[1] + 2.0 * _q[3] * p.x + _q[5] * y), n.y / _sy - n.z * (_q[2] + 2.0 * _q[4] * y + _q[5] * p.x), n.z).normalized()

## One vertex: place, normal, a tile coordinate in metres, and how much shade it sits in (1 = none).
func _v(st: SurfaceTool, p: Vector3, n: Vector3, lit := 1.0) -> void:
	var nn := _bn(p, n)
	var w := _b(p)
	st.set_normal(nn)
	var t := (Vector3.RIGHT - nn * nn.x) if absf(nn.x) < 0.9 else (Vector3.UP - nn * nn.y)
	t = t.normalized()
	st.set_tangent(Plane(t.x, t.y, t.z, 1.0))
	st.set_uv(Vector2(w.x + w.z * 0.8, -w.y + w.z * 0.6))
	st.set_color(Color(lit, lit, lit))
	st.add_vertex(w)

## One triangle facing n (Godot front faces wind clockwise as seen from the front); its own normal for each corner if given.
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, na := Vector3.ZERO, nb := Vector3.ZERO, nc := Vector3.ZERO, la := 1.0, lb := 1.0, lc := 1.0) -> void:
	if na == Vector3.ZERO: na = n; nb = n; nc = n
	if (b - a).cross(c - a).dot(n) > 0:
		var t := b; b = c; c = t
		var tn := nb; nb = nc; nc = tn
		var tl := lb; lb = lc; lc = tl
	_v(st, a, na, la); _v(st, b, nb, lb); _v(st, c, nc, lc)

## A face triangle cut small enough to follow the bend.
func _cap(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	if maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) <= (0.16 if _hug else 0.55):
		_tri(st, a, b, c, n); return
	var ab := (a + b) * 0.5; var bc := (b + c) * 0.5; var ca := (c + a) * 0.5
	_cap(st, a, ab, ca, n); _cap(st, ab, b, bc, n); _cap(st, ca, bc, c, n); _cap(st, ab, bc, ca, n)

## Outward normal of each edge of an outline, whichever way round it runs.
static func _edges(poly: PackedVector2Array) -> PackedVector2Array:
	var area := 0.0
	var n := poly.size()
	for i in n: area += poly[i].cross(poly[(i + 1) % n])
	var sg := 1.0 if area > 0.0 else -1.0
	var out := PackedVector2Array()
	for i in n:
		var d := poly[(i + 1) % n] - poly[i]
		out.append(Vector2(d.y, -d.x).normalized() * sg)
	return out

## An outline drawn in by a distance (or out, when it is negative), its edges staying parallel.
static func _shrink(poly: PackedVector2Array, by: float) -> PackedVector2Array:
	if by == 0.0: return poly
	var e := _edges(poly)
	var out := PackedVector2Array()
	for i in poly.size():
		var a := e[i - 1] if i > 0 else e[e.size() - 1]
		var m := a + e[i]
		var l := m.length_squared() * 0.5
		out.append(poly[i] - (m / maxf(l, 0.45) * by if l > 1e-4 else e[i] * by))
	return out

## The wall round an outline from z0 to z1 with its front edge rounded over by bevel; inward: seen from inside it.
func _wall(st: SurfaceTool, poly: PackedVector2Array, z0: float, z1: float, bevel: float, xf: Transform3D, inward := false) -> void:
	if _later(_wall.bind(st, poly, z0, z1, bevel, xf, inward)): return
	var e := _edges(poly)
	var n := poly.size()
	var sg := -1.0 if inward else 1.0
	var rows := [[poly, z0, 1.0, 0.0]]
	if z0 < -0.02 and z1 > 0.03: rows.append([poly, 0.0, 1.0, 0.0])   # where it meets the skin, for the shade there
	if bevel > 0.0:
		rows.append([poly, z1 - bevel, 1.0, 0.0])
		rows.append([_shrink(poly, sg * bevel * 0.29), z1 - bevel * 0.29, 0.71, 0.71])
		rows.append([_shrink(poly, sg * bevel), z1, 0.0, 1.0])
	else: rows.append([poly, z1, 1.0, 0.0])
	for k in rows.size() - 1:
		var A: Array = rows[k]; var B: Array = rows[k + 1]
		var la := clampf(0.45 + (A[1] as float) * 9.0, 0.45, 1.0); var lb := clampf(0.45 + (B[1] as float) * 9.0, 0.45, 1.0)
		for i in n:
			var j := (i + 1) % n
			var ni := e[i - 1] if i > 0 else e[n - 1]; var nj := e[j]
			ni = (ni + e[i]).normalized() if ni.dot(e[i]) > 0.78 else e[i]   # a curve is smooth, a corner stays a corner
			nj = (nj + e[i]).normalized() if nj.dot(e[i]) > 0.78 else e[i]
			var pa: Vector2 = A[0][i]; var pb: Vector2 = A[0][j]; var pc: Vector2 = B[0][j]; var pd: Vector2 = B[0][i]
			var a := xf * Vector3(pa.x, pa.y, A[1]); var b := xf * Vector3(pb.x, pb.y, A[1]); var c := xf * Vector3(pc.x, pc.y, B[1]); var d := xf * Vector3(pd.x, pd.y, B[1])
			var f := func(q: Vector2, r: Array) -> Vector3: return xf.basis * Vector3(q.x * sg * r[2], q.y * sg * r[2], r[3])
			var want: Vector3 = xf.basis * Vector3(e[i].x * sg, e[i].y * sg, 0.3 if B[3] > 0.0 else 0.0)
			_tri(st, a, b, c, want, f.call(ni, A), f.call(nj, A), f.call(nj, B), la, la, lb)
			_tri(st, a, c, d, want, f.call(ni, A), f.call(nj, B), f.call(ni, B), la, lb, lb)

## A slab: the outline from z0 (inside the skin) out to z1, its front edge rounded over by bevel. xf places it in the
## hatch frame (tilted parts).
func _prism(group: String, key: String, poly: PackedVector2Array, z0: float, z1: float, bevel := 0.0, xf := Transform3D.IDENTITY) -> void:
	if _later(_prism.bind(group, key, poly, z0, z1, bevel, xf)): return
	var st := _s(group, key)
	var fr := _shrink(poly, bevel)
	var tris := Geometry2D.triangulate_polygon(fr)
	if tris.is_empty(): tris = Geometry2D.triangulate_polygon(poly); fr = poly; bevel = 0.0
	if tris.is_empty(): push_warning("hatch: a %s part would not triangulate" % species)
	var fz := xf.basis * Vector3(0, 0, 1)
	for i in range(0, tris.size(), 3):
		var a := fr[tris[i]]; var b := fr[tris[i + 1]]; var d := fr[tris[i + 2]]
		_cap(st, xf * Vector3(a.x, a.y, z1), xf * Vector3(b.x, b.y, z1), xf * Vector3(d.x, d.y, z1), fz)
	_wall(st, poly, -_deep if z0 <= -0.29 else z0, z1, bevel, xf)

## A ring between two outlines with the same number of points: front face, outer wall, inner wall.
func _ring(group: String, key: String, outer: PackedVector2Array, inner: PackedVector2Array, z0: float, z1: float, bevel := 0.0) -> void:
	if _later(_ring.bind(group, key, outer, inner, z0, z1, bevel)): return
	var st := _s(group, key)
	var of := _shrink(outer, bevel)
	var inf := _shrink(inner, -bevel)
	var n := outer.size()
	for i in n:
		var j := (i + 1) % n
		_cap(st, Vector3(of[i].x, of[i].y, z1), Vector3(of[j].x, of[j].y, z1), Vector3(inf[j].x, inf[j].y, z1), Vector3(0, 0, 1))
		_cap(st, Vector3(of[i].x, of[i].y, z1), Vector3(inf[j].x, inf[j].y, z1), Vector3(inf[i].x, inf[i].y, z1), Vector3(0, 0, 1))
	var zb := -_deep if z0 <= -0.29 else z0
	_wall(st, outer, zb, z1, bevel, Transform3D.IDENTITY)
	_wall(st, inner, minf(z0, 0.0), z1, bevel, Transform3D.IDENTITY, true)

## A smooth skin through rows of points. Rows that close on themselves face away from their middles, open ones face out (+z).
func _skin(group: String, key: String, rows: Array, closed := false, lit: Array = []) -> void:
	if _later(_skin.bind(group, key, rows, closed, lit)): return
	var st := _s(group, key)
	var m := rows.size(); var n: int = rows[0].size()
	var nr: Array = []
	var sum := 0.0
	for i in m:
		var cen := Vector3.ZERO
		for q: Vector3 in rows[i]: cen += q / n
		var out := PackedVector3Array()
		for j in n:
			var du: Vector3 = rows[mini(i + 1, m - 1)][j] - rows[maxi(i - 1, 0)][j]
			var dv: Vector3 = (rows[i][(j + 1) % n] - rows[i][(j - 1 + n) % n]) if closed else (rows[i][mini(j + 1, n - 1)] - rows[i][maxi(j - 1, 0)])
			if dv.length_squared() < 1e-9 and m > 1:   # a tip: the neighbouring row's direction round it
				var k := i + 1 if i + 1 < m and i < m / 2 else i - 1
				dv = (rows[k][(j + 1) % n] - rows[k][(j - 1 + n) % n]) if closed else (rows[k][mini(j + 1, n - 1)] - rows[k][maxi(j - 1, 0)])
			var nn := du.cross(dv).normalized()
			out.append(nn)
			sum += nn.dot(rows[i][j] - cen) if closed else nn.z
		nr.append(out)
	var sg := 1.0 if sum >= 0.0 else -1.0
	for i in m - 1:
		var la: float = lit[i] if not lit.is_empty() else 1.0
		var lb: float = lit[i + 1] if not lit.is_empty() else 1.0
		for j in (n if closed else n - 1):
			var k := (j + 1) % n
			var a: Vector3 = rows[i][j]; var b: Vector3 = rows[i][k]; var c: Vector3 = rows[i + 1][k]; var d: Vector3 = rows[i + 1][j]
			var na: Vector3 = nr[i][j] * sg; var nb: Vector3 = nr[i][k] * sg; var nc: Vector3 = nr[i + 1][k] * sg; var nd: Vector3 = nr[i + 1][j] * sg
			var w := na + nb + nc + nd
			if (b - a).cross(c - a).length_squared() > 1e-14: _tri(st, a, b, c, w, na, nb, nc, la, la, lb)
			if (c - a).cross(d - a).length_squared() > 1e-14: _tri(st, a, c, d, w, na, nc, nd, la, lb, lb)

## A round bar along a path, its radius given for the whole or (from, to) with a swell in between for horns and roots.
func _tube(group: String, key: String, pts: PackedVector3Array, r0: float, r1 := -1.0, seg := 8, closed := false) -> void:
	if r1 < 0.0: r1 = r0
	var n := pts.size()
	var rows: Array = []
	var u := Vector3.ZERO
	for i in n:
		var d := (pts[(i + 1) % n] - pts[(i - 1 + n) % n]) if closed else (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)])
		d = d.normalized()
		if u == Vector3.ZERO: u = d.cross(Vector3.BACK if absf(d.z) < 0.9 else Vector3.RIGHT)
		u = (u - d * u.dot(d)).normalized()
		var w := d.cross(u)
		var r := lerpf(r0, r1, float(i) / maxf(1, n - 1))
		var row := PackedVector3Array()
		for k in seg: row.append(pts[i] + (u * cos(TAU * k / seg) + w * sin(TAU * k / seg)) * r)
		if i == 0 and not closed: rows.append(_dot(pts[i], seg))
		rows.append(row)
	if closed: rows.append(rows[0])
	else: rows.append(_dot(pts[n - 1], seg))
	_skin(group, key, rows, true)

static func _dot(p: Vector3, n: int) -> PackedVector3Array:
	var o := PackedVector3Array(); o.resize(n); o.fill(p); return o

func _rod(group: String, key: String, a: Vector3, b: Vector3, r: float, seg := 10) -> void:
	_tube(group, key, PackedVector3Array([a, b]), r, r, seg)

## An egg-shaped bead: middle and half sizes.
func _bead(group: String, key: String, c: Vector3, r: Vector3, seg := 10, n := 6) -> void:
	var rows: Array = []
	for i in n + 1:
		var a := PI * i / n
		var row := PackedVector3Array()
		for k in seg: row.append(c + Vector3(sin(a) * cos(TAU * k / seg) * r.x, sin(a) * sin(TAU * k / seg) * r.y, cos(a) * r.z))
		rows.append(row)
	_skin(group, key, rows, true)

## An outline as a path at height z, closed on itself by the tube.
static func path(poly: PackedVector2Array, z: float) -> PackedVector3Array:
	var o := PackedVector3Array()
	for p in poly: o.append(Vector3(p.x, p.y, z))
	return o

static func circle(r: float, n: int, sx := 1.0, sy := 1.0, a0 := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		var a := a0 + TAU * i / n
		out.append(Vector2(cos(a) * r * sx, sin(a) * r * sy))
	return out

static func at(poly: PackedVector2Array, off: Vector2, rot := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in poly: out.append(p.rotated(rot) + off)
	return out

## Rectangle with its corners cut by ch.
static func crect(w: float, h: float, ch: float) -> PackedVector2Array:
	var x := w * 0.5; var y := h * 0.5
	return PackedVector2Array([Vector2(-x + ch, -y), Vector2(x - ch, -y), Vector2(x, -y + ch), Vector2(x, y - ch), Vector2(x - ch, y), Vector2(-x + ch, y), Vector2(-x, y - ch), Vector2(-x, -y + ch)])

## Pointed arch top and bottom (a vesica), n points.
static func vesica(w: float, h: float, n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		var t := TAU * i / n
		var s := sin(t)
		out.append(Vector2(-signf(s) * pow(absf(s), 1.35) * w * 0.5, cos(t) * h * 0.5))
	return out

## Fit the nordic arch to the hull round the hatch: from the centre, how far up and down the skin carries on under
## the frame's whole width (met by the depth rays, not curving away more than NORDIC_CURVE: the roof or the belly
## turning) and stays above the ground. The opening (nh) takes that room less the frame band, between NORDIC_MIN and
## NORDIC_H, its middle (nyc) in the middle of the room, but always over the centre where the charge goes.
func _nordic_fit() -> void:
	nh = NORDIC_H; nyc = 0.0
	if _ok.is_empty() or _dg.is_empty(): return
	var d0 := _raw(0, 0)
	var room := [0.0, 0.0]   # up, down
	for si in 2:
		var sg := 1.0 if si == 0 else -1.0
		var y := 0.0
		while y < _gy - GRID:
			var yn := y + GRID
			var good := true
			for x in [-(NORDIC_W * 0.5 + NORDIC_BAND), 0.0, NORDIC_W * 0.5 + NORDIC_BAND]:
				var i := clampi(int(round((x + _gx) / GRID)), 0, _gw - 1)
				var j := clampi(int(round((sg * yn + _gy) / GRID)), 0, _gh - 1)
				var k := j * _gw + i
				if _ok[k] != 1 or absf(_dg[k] - d0) > NORDIC_CURVE: good = false; break
				var w := global_transform * Vector3(x, sg * yn, _dg[k])
				if w.y < Core.height_at(w.x, w.z) - 0.05: good = false; break
			if not good: break
			y = yn
		room[si] = y
	var span: float = room[0] + room[1]
	nh = clampf(span - 2.0 * NORDIC_BAND, NORDIC_MIN, NORDIC_H)
	nyc = clampf((room[0] - room[1]) * 0.5, -nh * 0.5 + 0.35, nh * 0.5 - 0.35)
	print("hatch: nordic arch %.2f m (room %.2f up, %.2f down), middle %+.2f m" % [nh, room[0], room[1], nyc])

## A pointed (equilateral) arch w x h centred on the origin: straight sides, a flat sill with rounded corners, two arcs
## of radius w meeting at the point. n points (a multiple of 4) in the same order as vesica(): from the point down the
## left side to the middle of the sill and up the right side, a quarter of them between each of the point, the left
## side at y = 0, the sill's middle and the right side at y = 0, so outlines of different sizes pair up point for point.
static func arch(w: float, h: float, n: int) -> PackedVector2Array:
	var a := w * 0.5
	var rise := a * sqrt(3.0)
	var ys := minf(h * 0.5 - rise, h * 0.5)
	var rc := minf(0.1 * w, 0.15)
	var dense := PackedVector2Array()
	for k in 33:   # left arc: centre (a, ys), radius w, from the point down to the springing
		var ang := lerpf(PI * 2.0 / 3.0, PI, k / 32.0)
		dense.append(Vector2(a + w * cos(ang), ys + w * sin(ang)))
	var yb := -h * 0.5
	for k in range(1, 17): dense.append(Vector2(-a, lerpf(ys, yb + rc, k / 16.0)))
	for k in range(1, 9):
		var ang := PI + PI * 0.5 * k / 8.0
		dense.append(Vector2(-a + rc + rc * cos(ang), yb + rc + rc * sin(ang)))
	for k in range(1, 9): dense.append(Vector2(lerpf(-a + rc, 0.0, k / 8.0), yb))
	var half := dense.size()
	for k in range(half - 2, 0, -1): dense.append(Vector2(-dense[k].x, dense[k].y))   # the right half, mirrored
	# anchors: the point (0), the left side at y = 0, the sill's middle, the right side at y = 0
	var il := 0; var best := INF
	for k in half:
		if dense[k].x < 0 and absf(dense[k].y) < best: best = absf(dense[k].y); il = k
	var anchors := [0, il, half - 1, dense.size() - il, dense.size()]
	var out := PackedVector2Array()
	var q := n / 4
	for s in 4:
		var seg := PackedVector2Array()
		for k in range(anchors[s], anchors[s + 1] + 1): seg.append(dense[k % dense.size()])
		var lens := PackedFloat32Array([0.0])
		for k in range(1, seg.size()): lens.append(lens[k - 1] + seg[k].distance_to(seg[k - 1]))
		var tot: float = lens[lens.size() - 1]
		var j := 0
		for k in q:
			var d := tot * k / q
			while j < seg.size() - 2 and lens[j + 1] < d: j += 1
			var t := (d - lens[j]) / maxf(lens[j + 1] - lens[j], 1e-6)
			out.append(seg[j].lerp(seg[j + 1], t))
	return out

# ---------------------------------------------------------------- build

func _make() -> void:
	_make_shapes()
	_make_nodes()

func _make_shapes() -> void:
	var outline: PackedVector2Array
	match species:
		"insectoid": outline = _insectoid()
		"reptilian":
			_sy = REPT_SY
			outline = _reptilian()
		"nordic": outline = _nordic()
		_: outline = _grey()
	frame_edge = outline
	# the team's paint line, a hand's width outside the frame
	if species in ["grey", "insectoid"] and global_transform.basis.z.y < 0.3:   # standing off a rounded hull: a sleeve through the frame back to the passage
		var sl := circle(0.9, 56) if species == "grey" else circle(1.0, 56, 0.88, 1.13)
		_wall(_s("frame", "trim" if species == "grey" else "chitin"), sl, -_q[0] - 0.62, 0.02, 0.0, Transform3D.IDENTITY, true)
	_hug = true
	_ring("mark", "paint", _shrink(outline, -0.2), _shrink(outline, -0.14), 0.0, 0.03)
	_hug = false

## The shapes built by _make_shapes() turned into meshes and nodes.
func _make_nodes() -> void:
	frame_mi = _commit("frame")
	frame_mi.name = "frame"
	add_child(frame_mi)
	door = Node3D.new(); door.name = "door"
	add_child(door)
	door.add_child(_commit("door"))
	void_mi = _commit("void"); void_mi.name = "void"
	add_child(void_mi)
	void_mi.visible = false   # only once the door is off: drawn with it, it showed through the door's face
	mark_mi = _commit("mark"); mark_mi.name = "mark"
	mark_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mark_mi)

func _commit(group: String) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	for k: String in _st:
		if not k.begins_with(group + "|"): continue
		var st: SurfaceTool = _st[k]
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _mat(k.get_slice("|", 1)))
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	return mi

## Grey: an iris of nine overlapping spiral blades in a heavy bolted collar.
func _grey() -> PackedVector2Array:
	var R0 := 0.9
	_ring("frame", "hull", circle(1.32, 72), circle(1.10, 72), -0.3, 0.13, 0.05)
	_ring("frame", "trim", circle(1.11, 72), circle(1.0, 72), -0.3, 0.085, 0.02)
	_ring("frame", "hull", circle(1.02, 72), circle(0.9, 72), -0.3, 0.11, 0.035)
	_tube("frame", "trim", path(circle(1.21, 72), 0.128), 0.014, -1.0, 6, true)
	_prism("void", "dark", circle(0.92, 48), -0.01, 0.03)
	_prism("door", "trim", circle(R0, 48), -0.12, 0.0)   # the plate the blades slide on
	_back("trim", circle(R0, 48), -0.12)
	var nb := 9
	for i in nb:
		var a := TAU * i / nb
		var w := TAU / nb
		var rows: Array = []
		var shade := []
		for q in [[0.0, 0.012, 0.3], [0.0, 0.066, 0.9], [0.035, 0.078, 1.0], [0.10, 0.074, 1.0], [0.45, 0.052, 0.95], [0.80, 0.028, 0.75], [1.0, 0.012, 0.35], [1.06, 0.010, 0.3]]:
			var row := PackedVector3Array()
			for k in 11:   # each blade's leading edge (a spiral from the middle to the rim) rides over the one before it
				var r := lerpf(0.05, R0 - 0.004, k / 10.0)
				var t: float = a + 1.1 * (1.0 - r / R0) + w * q[0]
				row.append(Vector3(cos(t) * r, sin(t) * r, q[1]))
			rows.append(row); shade.append(q[2])
		_skin("door", "door", rows, false, shade)
		var rib := PackedVector3Array()   # a stiffening rib down each blade, with a pivot at the rim
		for k in 7:
			var r := lerpf(0.26, 0.80, k / 6.0)
			var th: float = a + 1.1 * (1.0 - r / R0) + w * 0.42
			rib.append(Vector3(cos(th) * r, sin(th) * r, 0.056))
		_tube("door", "trim", rib, 0.006, 0.012, 6)
		_prism("door", "trim", at(circle(0.034, 14), Vector2(cos(a + w * 0.42), sin(a + w * 0.42)) * 0.845), 0.03, 0.078, 0.010)
	_prism("door", "hull", circle(0.12, 28), -0.05, 0.105, 0.03)
	_tube("door", "trim", path(circle(0.075, 24), 0.104), 0.008, -1.0, 6, true)
	for i in 24:   # collar bolts, on washers
		var a := TAU * (i + 0.5) / 24
		var p := Vector2(cos(a), sin(a)) * 1.055
		_prism("frame", "hull", at(circle(0.026, 6, 1.0, 1.0, a), p), 0.06, 0.110, 0.006)
	for i in 8:    # the collar's joints
		var a := TAU * i / 8 + PI / 8
		_prism("frame", "dark", at(crect(0.20, 0.010, 0.0), Vector2(cos(a), sin(a)) * 1.21, a), 0.10, 0.1315)
	for i in 4:    # clamp lugs over the seam between collar and iris: a jaw, its pin and its spring housing
		var a := TAU * i / 4 + PI / 4
		var d := Vector2(cos(a), sin(a))
		_prism("frame", "trim", at(crect(0.44, 0.19, 0.045), d * 1.05, a), -0.1, 0.185, 0.030)
		_prism("frame", "hull", at(crect(0.20, 0.10, 0.025), d * 0.98, a), 0.17, 0.205, 0.012)
		_prism("frame", "hull", at(circle(0.045, 18), d * 1.19), 0.17, 0.215, 0.012)
		_prism("frame", "trim", at(circle(0.022, 6), d * 1.19), 0.20, 0.228, 0.004)
	# glyph panel beside the iris, on a conduit from the collar
	var pp := Vector2(1.6, 0.2)
	_tube("frame", "trim", PackedVector3Array([Vector3(1.27, 0.34, 0.09), Vector3(1.33, 0.36, 0.10), Vector3(1.40, 0.36, 0.09), Vector3(1.46, 0.36, 0.05)]), 0.028, -1.0, 8)
	_tube("frame", "trim", PackedVector3Array([Vector3(1.28, 0.04, 0.09), Vector3(1.33, 0.05, 0.10), Vector3(1.40, 0.05, 0.09), Vector3(1.46, 0.05, 0.05)]), 0.028, -1.0, 8)
	_prism("frame", "hull", at(crect(0.46, 0.7, 0.10), pp), -0.3, 0.10, 0.03)
	_ring("frame", "trim", at(crect(0.39, 0.62, 0.075), pp), at(crect(0.33, 0.56, 0.06), pp), 0.05, 0.112, 0.008)
	_prism("frame", "dark", at(crect(0.34, 0.56, 0.05), pp), -0.1, 0.103)
	for c in [Vector2(-0.19, 0.30), Vector2(0.19, 0.30), Vector2(-0.19, -0.30), Vector2(0.19, -0.30)]: _prism("frame", "trim", at(circle(0.014, 10), pp + c), 0.09, 0.108, 0.004)
	var glyphs := [[-0.08, 0.18, 0.12, 0.03], [0.06, 0.18, 0.03, 0.1], [-0.06, 0.05, 0.03, 0.12], [0.05, 0.0, 0.1, 0.03], [0.0, -0.12, 0.16, 0.03], [-0.07, -0.2, 0.03, 0.06], [0.08, -0.2, 0.03, 0.06]]
	for g in glyphs:
		_prism("frame", "glow", at(crect(g[2], g[3], 0.008), pp + Vector2(g[0], g[1])), 0.1, 0.110)
	return circle(1.32, 64)

## The back of a door, seen once it lies on the ground.
func _back(key: String, poly: PackedVector2Array, z: float) -> void:
	var st := _s("door", key)
	var tris := Geometry2D.triangulate_polygon(poly)
	for i in range(0, tris.size(), 3):
		var a := poly[tris[i]]; var b := poly[tris[i + 1]]; var c := poly[tris[i + 2]]
		_cap(st, Vector3(a.x, a.y, z), Vector3(b.x, b.y, z), Vector3(c.x, c.y, z), Vector3(0, 0, -1))

## Insectoid: a sphincter of chitin petals closing on a glowing slit, in a folded resin lip, with roots and spines.
func _insectoid() -> PackedVector2Array:
	var k5 := func(a: float) -> float: return 1.0 + 0.035 * sin(a * 5.0 + 0.7) + 0.02 * sin(a * 11.0)
	# the lip: a thick fold of resin round the opening, creased across
	var n := 72
	var lip: Array = []; var skirt: Array = []
	for i in n + 1:
		var a := TAU * i / n
		var d := Vector2(cos(a), sin(a))
		var kk: float = k5.call(a)
		var crease := 1.0 - 0.13 * pow(0.5 + 0.5 * cos(a * 26.0), 3.0)
		var row := PackedVector3Array()
		for q in 13:   # from inside the mouth, over the top, down to the skirt
			var t := lerpf(-0.25, 1.08, q / 12.0) * PI
			var rr := 0.155 * crease
			var off := -cos(t) * rr
			row.append(Vector3(d.x * (0.975 * kk + off), d.y * (1.215 * kk + off), 0.055 + sin(t) * rr * 1.05))
		lip.append(row)
		var sk := PackedVector3Array()
		var wav := 1.0 + 0.05 * sin(a * 9.0) + 0.025 * sin(a * 17.0 + 1.0)
		for q in [[1.06, 1.33, 0.10], [1.14, 1.42, 0.115], [1.22, 1.52, 0.085], [1.28 * wav, 1.60 * wav, 0.03], [1.33 * wav, 1.65 * wav, -0.06], [1.35 * wav, 1.67 * wav, -_deep]]: sk.append(Vector3(d.x * q[0], d.y * q[1], q[2]))
		skirt.append(sk)
	_skin("frame", "resin", lip)
	_skin("frame", "chitin", skirt)
	for i in 22:   # scales lying over the skirt like tiles
		var a := TAU * (i + 0.5) / 22
		var c := Vector2(cos(a) * 1.19, sin(a) * 1.48); var out := Vector2(cos(a) * 1.3, sin(a) * 1.62).normalized(); var side := Vector2(-out.y, out.x)
		var rows: Array = []
		var big := 1.0 if i % 2 == 0 else 0.8
		for u in 6:
			var v := u / 5.0
			var w := 0.155 * sqrt(maxf(0.0, 1.0 - pow(v, 2.6))) * big
			var row := PackedVector3Array()
			for j in 7:
				var x := lerpf(-1.0, 1.0, j / 6.0)
				var p := c + out * (-0.10 + 0.27 * v * big) + side * w * x
				row.append(Vector3(p.x, p.y, 0.115 + 0.035 * (1.0 - x * x) * (1.0 - v * 0.4) - 0.075 * v))
			rows.append(row)
		_skin("frame", "chitin", rows)
	_prism("void", "dark", circle(1.0, 40, 0.8, 1.06), -0.01, 0.03)
	_hug = true
	for i in 10:   # roots running out over the hull and into it
		var a := TAU * (i + 0.5) / 10
		var d := Vector2(cos(a) * 1.3, sin(a) * 1.62).normalized()
		var side := Vector2(-d.y, d.x)
		var p0 := Vector2(cos(a) * 1.20, sin(a) * 1.50)
		var bend := 0.16 if i % 2 == 0 else -0.13
		for f in [[0.0, 1.0, 0.075], [0.10, 0.62, 0.045], [-0.10, 0.70, 0.045]]:   # one thick, a thinner one either side
			var pts := PackedVector3Array()
			for k in 9:
				var t := k / 8.0
				var p: Vector2 = p0 + d * t * f[1] + side * (f[0] * (1.0 + t * 1.4) + bend * t * t)
				pts.append(Vector3(p.x, p.y, 0.05 - 0.07 * t * t))
			_tube("frame", "chitin" if f[0] == 0.0 else "resin", pts, f[2], 0.012, 8)
	_hug = false
	for i in 7:    # spines on the upper lip, curling out
		var a := PI / 2 + (i - 3) * 0.24
		var d := Vector2(cos(a), sin(a))
		var p0 := Vector2(cos(a) * 1.08, sin(a) * 1.36)
		var L := 0.36 if i % 2 == 0 else 0.24
		var pts := PackedVector3Array()
		for k in 7:
			var t := k / 6.0
			pts.append(Vector3(p0.x + d.x * L * t, p0.y + d.y * L * t, 0.13 + 0.26 * L * sin(t * 2.2)))
		_tube("frame", "resin", pts, 0.042, 0.003, 8)
	for i in 8:    # dim nodules set in the lip
		var a := TAU * i / 8 + 0.3
		var p := Vector2(cos(a) * 0.975, sin(a) * 1.215) * (k5.call(a) as float)
		_bead("frame", "resin", Vector3(p.x, p.y, 0.19), Vector3(0.055, 0.055, 0.045), 12, 5)
		_bead("frame", "glow", Vector3(p.x, p.y, 0.222), Vector3(0.028, 0.028, 0.024), 10, 5)
	# seven petals closing on the middle, each domed, keeled and tucked under the next
	_prism("door", "resin", circle(1.0, 40, 0.88, 1.13), -0.15, -0.01)
	_back("resin", circle(1.0, 40, 0.88, 1.13), -0.15)
	var np := 7
	for i in np:
		var a0 := TAU * i / np; var w := TAU / np
		var rows: Array = []
		var shade := []
		for j in 12:
			var x := lerpf(-0.05, 1.06, j / 11.0)
			var dome := pow(maxf(0.0, sin(clampf(x, 0.0, 1.0) * PI)), 0.6)
			var row := PackedVector3Array()
			for u in 9:
				var r := lerpf(0.03, 1.0, u / 8.0)
				var a := a0 + w * x + 0.22 * (1.0 - r)
				row.append(Vector3(cos(a) * r * 0.90, sin(a) * r * 1.15, 0.12 * dome * sin(clampf(r * 1.12, 0.0, 1.0) * PI * 0.62 + 0.35) + 0.012 * sin(r * 34.0) * dome * r + 0.012 * x))
			rows.append(row); shade.append(0.3 + 0.7 * dome)
		_skin("door", "door", rows, false, shade)
		var keel := PackedVector3Array()
		for u in 8:
			var r := lerpf(0.16, 0.90, u / 7.0)
			var a := a0 + w * 0.5 + 0.22 * (1.0 - r)
			keel.append(Vector3(cos(a) * r * 0.90, sin(a) * r * 1.15, 0.012 + 0.12 * sin(clampf(r * 1.12, 0.0, 1.0) * PI * 0.62 + 0.35)))
		_tube("door", "resin", keel, 0.012, 0.026, 7)
	_bead("door", "resin", Vector3(0, 0, 0.070), Vector3(0.075, 0.36, 0.035), 16, 6)   # the slit's own lips
	_bead("door", "glow", Vector3(0, 0, 0.096), Vector3(0.016, 0.28, 0.016), 10, 6)
	return circle(1.0, 48, 1.3, 1.62)

## Reptilian: an armoured two-leaf blast door with a hazard band, hydraulic rams and hex bolts.
func _reptilian() -> PackedVector2Array:
	var outer := crect(1.95, 2.45, 0.36)
	_ring("frame", "armor", outer, crect(1.66, 2.16, 0.29), -0.3, 0.17, 0.045)
	_ring("frame", "armor", crect(1.67, 2.17, 0.295), crect(1.5, 2.0, 0.24), -0.3, 0.12, 0.022)
	_prism("void", "dark", crect(1.52, 2.02, 0.25), -0.01, 0.03)
	_prism("door", "black", crect(1.47, 1.97, 0.235), -0.15, 0.02)   # the seal behind the leaves
	_back("armor", crect(1.47, 1.97, 0.235), -0.15)
	var leaf := crect(1.46, 1.96, 0.23)
	for up in [true, false]:
		var half := PackedVector2Array([Vector2(-1, 0.012), Vector2(1, 0.012), Vector2(1, 1.2), Vector2(-1, 1.2)]) if up else PackedVector2Array([Vector2(-1, -1.2), Vector2(1, -1.2), Vector2(1, -0.012), Vector2(-1, -0.012)])
		for poly in Geometry2D.intersect_polygons(leaf, half):
			_prism("door", "door", poly, -0.10, 0.07, 0.022)
		var sg := 1.0 if up else -1.0
		# an armour plate bolted to each leaf, and a stiffener down either side
		_prism("door", "armor", at(crect(0.86, 0.50, 0.09), Vector2(0, sg * 0.60)), 0.05, 0.105, 0.018)
		for c in [Vector2(-0.37, 0.20), Vector2(0.37, 0.20), Vector2(-0.37, -0.20), Vector2(0.37, -0.20), Vector2(0, 0.20), Vector2(0, -0.20)]:
			_prism("door", "chrome", at(circle(0.022, 6), Vector2(0, sg * 0.60) + c), 0.09, 0.122, 0.006)
		for q in [-1.0, 1.0]:
			_prism("door", "door", at(crect(0.07, 0.40, 0.02), Vector2(q * 0.55, sg * 0.54)), 0.05, 0.100, 0.014)
			for k in 4: _bead("door", "chrome", Vector3(q * 0.665, sg * (0.34 + k * 0.10), 0.070), Vector3(0.013, 0.013, 0.010), 8, 4)
	# hazard band across the seam: slanted amber and black stripes, chipped along the edges
	var band := PackedVector2Array([Vector2(-0.70, -0.24), Vector2(0.70, -0.24), Vector2(0.70, 0.24), Vector2(-0.70, 0.24)])
	for k in range(-9, 10):
		var x0 := k * 0.14
		var stripe := PackedVector2Array([Vector2(x0 - 0.2, -0.3), Vector2(x0 - 0.06, -0.3), Vector2(x0 + 0.20, 0.3), Vector2(x0 + 0.06, 0.3)])
		for poly in Geometry2D.intersect_polygons(stripe, band):
			for part in Geometry2D.clip_polygons(poly, PackedVector2Array([Vector2(-1, -0.03), Vector2(1, -0.03), Vector2(1, 0.03), Vector2(-1, 0.03)])):
				_prism("door", "amber" if k % 2 == 0 else "black", part, 0.06, 0.074)
	for q in [-1.0, 1.0]: _prism("door", "armor", at(crect(0.10, 0.20, 0.03), Vector2(q * 0.40, 0.0)), 0.05, 0.115, 0.016)   # the bolts that lock the leaves
	_ring("door", "armor", at(crect(0.66, 0.17, 0.05), Vector2(0, 0.62)), at(crect(0.56, 0.09, 0.02), Vector2(0, 0.62)), 0.09, 0.130, 0.012)   # vision slit in its hood
	_prism("door", "dark", at(crect(0.57, 0.10, 0.02), Vector2(0, 0.62)), 0.06, 0.108)
	_tube("door", "chrome", PackedVector3Array([Vector3(-0.30, -0.62, 0.10), Vector3(-0.30, -0.62, 0.165), Vector3(-0.27, -0.62, 0.19), Vector3(0.27, -0.62, 0.19), Vector3(0.30, -0.62, 0.165), Vector3(0.30, -0.62, 0.10)]), 0.024, -1.0, 10)   # grab bar
	for s in [-1.0, 1.0]: _prism("door", "armor", at(circle(0.055, 18), Vector2(s * 0.30, -0.62)), 0.09, 0.118, 0.010)
	for s in [-1.0, 1.0]:   # hydraulic rams: housing on the frame, chrome rod up to the top leaf, feed hose
		_prism("frame", "armor", at(crect(0.2, 0.2, 0.04), Vector2(s * 0.86, -0.95)), 0.1, 0.30, 0.03)
		_rod("frame", "chrome", Vector3(s * 0.86 - 0.12, -0.95, 0.24), Vector3(s * 0.86 + 0.12, -0.95, 0.24), 0.030, 12)
		_rod("frame", "armor", Vector3(s * 0.86, -0.90, 0.24), Vector3(s * 0.86, 0.02, 0.27), 0.072, 18)
		for y in [-0.78, -0.40, 0.0]: _rod("frame", "chrome", Vector3(s * 0.86, y - 0.018, 0.246 + (y + 0.9) * 0.032), Vector3(s * 0.86, y + 0.018, 0.247 + (y + 0.9) * 0.032), 0.082, 18)
		_rod("frame", "chrome", Vector3(s * 0.86, 0.05, 0.27), Vector3(s * 0.66, 0.78, 0.17), 0.034, 14)
		_prism("door", "armor", at(crect(0.17, 0.17, 0.035), Vector2(s * 0.62, 0.8)), 0.04, 0.17, 0.024)
		_tube("frame", "black", PackedVector3Array([Vector3(s * 0.90, -0.70, 0.30), Vector3(s * 0.955, -0.66, 0.31), Vector3(s * 0.985, -0.50, 0.24), Vector3(s * 0.965, -0.20, 0.19), Vector3(s * 0.935, 0.20, 0.18), Vector3(s * 0.93, 0.44, 0.165)]), 0.017, -1.0, 8)
	for p in [Vector2(-0.80, 1.12), Vector2(-0.3, 1.155), Vector2(0.3, 1.155), Vector2(0.80, 1.12), Vector2(-0.80, -1.12), Vector2(-0.3, -1.155), Vector2(0.3, -1.155), Vector2(0.80, -1.12), Vector2(-0.90, 0.62), Vector2(0.90, 0.62)]:
		_prism("frame", "armor", at(circle(0.052, 18), p), 0.15, 0.182, 0.006)
		_prism("frame", "chrome", at(circle(0.036, 6), p), 0.17, 0.215, 0.010)
	_ring("frame", "armor", at(crect(0.46, 0.085, 0.02), Vector2(0, 1.10)), at(crect(0.42, 0.045, 0.01), Vector2(0, 1.10)), 0.15, 0.19, 0.008)
	_prism("frame", "glow", at(crect(0.42, 0.045, 0.0), Vector2(0, 1.10)), 0.16, 0.178)   # the ship's amber band
	# script panel on the frame's right post
	var pp := Vector2(1.22, 0.35)
	_prism("frame", "armor", at(crect(0.3, 0.62, 0.06), pp), -0.3, 0.12, 0.025)
	_prism("frame", "dark", at(crect(0.2, 0.5, 0.03), pp), -0.1, 0.124)
	_ring("frame", "armor", at(crect(0.24, 0.54, 0.04), pp), at(crect(0.2, 0.5, 0.03), pp), 0.10, 0.138, 0.007)
	for k in 4:
		_prism("frame", "glow", at(crect(0.12, 0.022, 0.006), pp + Vector2(0, 0.17 - k * 0.11), 0.4 * (1 if k % 2 == 0 else -1)), 0.12, 0.130)
	return outer

## Nordic: a pointed-arch door of four pearl petals with gold filigree and a star crystal, in a gold frame. Tall and
## flat-silled: the clear opening (inside the glow line) is NORDIC_W x NORDIC_H, centred on the hatch like the rest.
func _nordic() -> PackedVector2Array:
	_nordic_fit()
	var W := NORDIC_W; var H := nh
	var up := func(poly: PackedVector2Array) -> PackedVector2Array:   # the design is drawn round its own middle
		var o := PackedVector2Array()
		for p in poly: o.append(p + Vector2(0, nyc))
		return o
	var B := NORDIC_BAND * 2.0
	var outer: PackedVector2Array = up.call(arch(W + B, H + B, 96))
	var ar := func(b: float) -> PackedVector2Array: return up.call(arch(W + b, H + b, 96))
	# the frame: a gold moulding, a pearl band with a gold cord twined on it, a gold inner bead and a thread of light
	_ring("frame", "gold", outer, ar.call(0.36), -0.3, 0.12, 0.04)
	_ring("frame", "pearl", ar.call(0.37), ar.call(0.16), -0.3, 0.085, 0.01)
	_ring("frame", "gold", ar.call(0.17), ar.call(0.07), -0.3, 0.13, 0.035)
	_ring("frame", "glow", ar.call(0.07), ar.call(0.0), -0.3, 0.075, 0.0)
	var mid: PackedVector2Array = ar.call(0.265)
	var en := _edges(mid)
	for ph in [0.0, PI]:
		var cord := PackedVector3Array()
		for i in mid.size() * 3:
			var j := i / 3; var t := (i % 3) / 3.0
			var p := mid[j].lerp(mid[(j + 1) % mid.size()], t)
			var th: float = TAU * i / 12.0 + ph
			cord.append(Vector3(p.x + en[j].x * 0.026 * sin(th), p.y + en[j].y * 0.026 * sin(th), 0.092 + 0.010 * cos(th)))
		_tube("frame", "gold", cord, 0.010, -1.0, 5, true)
	opening = up.call(arch(W, H, 64))
	_prism("void", "dark", up.call(arch(W + 0.02, H + 0.02, 48)), -0.01, 0.03)
	var leaf: PackedVector2Array = up.call(arch(W - 0.01, H - 0.02, 96))
	_prism("door", "gold", leaf, -0.15, 0.012)   # seen as fine gold lines between the petals
	_back("pearl", leaf, -0.15)
	var g := 0.007
	var quads := [
		PackedVector2Array([Vector2(g, g), Vector2(2, g), Vector2(2, 2), Vector2(g, 2)]),
		PackedVector2Array([Vector2(-2, g), Vector2(-g, g), Vector2(-g, 2), Vector2(-2, 2)]),
		PackedVector2Array([Vector2(-2, -2), Vector2(-g, -2), Vector2(-g, -g), Vector2(-2, -g)]),
		PackedVector2Array([Vector2(g, -2), Vector2(2, -2), Vector2(2, -g), Vector2(g, -g)])]
	for q in quads:
		var qq: PackedVector2Array = up.call(q)
		for poly in Geometry2D.intersect_polygons(leaf, qq):
			_prism("door", "pearl", poly, -0.10, 0.05, 0.022)
	# filigree: gold cords following each petal's curve, with a tendril and leaves growing between them
	for sc in [0.82]:
		var arc: PackedVector2Array = up.call(arch((W - 0.01) * sc, (H - 0.02) * sc, 96))
		for qi in 4:
			var pts := PackedVector3Array()
			for k in range(qi * 24 + 3, qi * 24 + 22):
				var p := arc[k % 96]
				pts.append(Vector3(p.x, p.y, 0.052))
			_tube("door", "gold", pts, 0.011, -1.0, 6)
			for e in [0, pts.size() - 1]: _bead("door", "gold", pts[e], Vector3(0.022, 0.022, 0.016), 10, 4)
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var ten := PackedVector3Array()
			var reach := H * (0.30 if sy > 0 else 0.36)
			for k in 15:
				var t := k / 14.0
				ten.append(Vector3(sx * (0.10 + 0.16 * sin(t * 2.2) + 0.035 * sin(t * 13.0)), nyc + sy * (0.16 + reach * t), 0.052))
			_tube("door", "gold", ten, 0.008, 0.004, 5)
			for k in [3, 6, 9, 12]:
				var p := ten[k]
				var s2 := 1.0 if k % 2 == 0 else -1.0
				_leaf(Vector2(p.x, p.y), Vector2(sx * s2 * 0.8, sy).normalized(), 0.085, 0.022)
	_prism("door", "gold", at(circle(0.185, 48), Vector2(0, nyc)), 0.0, 0.066, 0.012)
	_prism("door", "pearl", at(circle(0.150, 48), Vector2(0, nyc)), 0.03, 0.074, 0.008)
	for k in 8:   # the star: long and short rays round a cut crystal
		var a := TAU * k / 8.0
		var d := Vector2(cos(a), sin(a))
		var L := 0.29 if k % 2 == 0 else 0.20
		var sd := Vector2(-d.y, d.x) * 0.026
		var c := Vector2(0, nyc)
		var st := _s("door", "gold")
		var tip := c + d * L; var r0 := c + d * 0.06
		var top := Vector3(r0.x, r0.y, 0.108); var t3 := Vector3(tip.x, tip.y, 0.062)
		for q in [-1.0, 1.0]:
			var b: Vector2 = r0 + sd * q
			_tri(st, top, t3, Vector3(b.x, b.y, 0.070), (Vector3(sd.x * q, sd.y * q, 0.02)).normalized())
	var ring6 := circle(0.062, 8, 1.0, 1.0, PI / 8)
	_prism("door", "crystal", at(ring6, Vector2(0, nyc)), 0.05, 0.128, 0.026)
	var topy := nyc + (H + B) * 0.5   # a finial over the point and swept spurs down the sides
	_bead("frame", "gold", Vector3(0, topy + 0.02, 0.07), Vector3(0.060, 0.045, 0.060), 16, 6)
	_tube("frame", "gold", PackedVector3Array([Vector3(0, topy + 0.04, 0.07), Vector3(0, topy + 0.09, 0.075), Vector3(0, topy + 0.16, 0.07), Vector3(0, topy + 0.30, 0.05)]), 0.040, 0.004, 10)
	_bead("frame", "crystal", Vector3(0, topy + 0.02, 0.118), Vector3(0.022, 0.022, 0.018), 10, 5)
	for s in [-1.0, 1.0]:
		var side: PackedVector2Array = ar.call(B + 0.09)   # lying along the frame's own curve
		var sp := PackedVector3Array()
		for k in 25:
			var y := nyc + lerpf(0.26, -0.40, k / 24.0) * H
			for i in side.size():
				var p := side[i]; var q := side[(i + 1) % side.size()]
				if p.x * s > 0.0 and q.x * s > 0.0 and minf(p.y, q.y) <= y and maxf(p.y, q.y) > y:
					sp.append(Vector3(lerpf(p.x, q.x, (y - p.y) / (q.y - p.y)), y, 0.05)); break
		var h := sp.size() / 2
		if h < 2: continue
		_tube("frame", "gold", sp.slice(0, h + 1), 0.005, 0.030, 8)
		_tube("frame", "gold", sp.slice(h), 0.030, 0.005, 8)
		_bead("frame", "pearl", sp[h] + Vector3(0, 0, 0.012), Vector3(0.045, 0.075, 0.040), 14, 6)
	return up.call(arch(W + B, H + B, 64))

## A small gold leaf on the door: a pointed blade with a crease down it.
func _leaf(p: Vector2, d: Vector2, l: float, w: float) -> void:
	var sd := Vector2(-d.y, d.x)
	var rows: Array = []
	for i in 6:
		var t := i / 5.0
		var ww := w * sin(PI * pow(t, 0.75))
		var c := p + d * l * t
		rows.append(PackedVector3Array([Vector3(c.x - sd.x * ww, c.y - sd.y * ww, 0.050), Vector3(c.x, c.y, 0.064), Vector3(c.x + sd.x * ww, c.y + sd.y * ww, 0.050)]))
	_skin("door", "gold", rows)
