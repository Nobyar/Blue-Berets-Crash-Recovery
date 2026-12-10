class_name CraftHatch
extends Node3D
## The hatch on a wreck's hull, where the breaching charge goes: modelled per species so each craft has its own
## unmistakable door. Built in code (like everything else) in the hatch's own frame (x right, y up, z out of the
## skin along craft.hatch_sn), then bent onto the crumpled skin: a grid of rays through the craft's skin
## TriangleMesh gives the skin's depth under every point, so the frame sits flush on a curved or dented hull.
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
			2: h._make_shapes()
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
	var d0 := _depth(0, 0)
	for k in _dg.size(): _dg[k] -= d0

func _depth(x: float, y: float) -> float:
	if _dg.is_empty(): return 0.0
	var fx := clampf((x + _gx) / GRID, 0, _gw - 1.001)
	var fy := clampf((y + _gy) / GRID, 0, _gh - 1.001)
	var i := int(fx); var j := int(fy)
	var tx := fx - i; var ty := fy - j
	var a := lerpf(_dg[j * _gw + i], _dg[j * _gw + i + 1], tx)
	var b := lerpf(_dg[(j + 1) * _gw + i], _dg[(j + 1) * _gw + i + 1], tx)
	return lerpf(a, b, ty)

# ---------------------------------------------------------------- materials

func _mat(key: String) -> Material:
	if _mats.has(key): return _mats[key]
	var m: StandardMaterial3D
	var P := {
		"grey": {"hull": [Color(0.68, 0.71, 0.75), 0.4, 0.6], "trim": [Color(0.36, 0.38, 0.42), 0.45, 0.6], "door": [Color(0.55, 0.59, 0.64), 0.35, 0.65], "glow": [Color(0.45, 0.85, 1.0), 1.4]},
		"insectoid": {"chitin": [Color(0.06, 0.17, 0.11), 0.28, 0.35], "door": [Color(0.1, 0.26, 0.16), 0.22, 0.3], "resin": [Color(0.42, 0.28, 0.07), 0.18, 0.1], "glow": [Color(0.4, 1.0, 0.5), 1.3]},
		"reptilian": {"armor": [Color(0.4, 0.41, 0.4), 0.55, 0.45], "door": [Color(0.5, 0.5, 0.47), 0.5, 0.4], "chrome": [Color(0.8, 0.81, 0.83), 0.22, 0.8], "amber": [Color(0.95, 0.55, 0.1), 0.6, 0.1], "black": [Color(0.03, 0.03, 0.03), 0.7, 0.1], "glow": [Color(1.0, 0.42, 0.1), 1.6]},
		"nordic": {"gold": [Color(0.9, 0.72, 0.36), 0.3, 0.8], "pearl": [Color(0.92, 0.89, 0.8), 0.3, 0.35], "glow": [Color(1.0, 0.86, 0.5), 0.9], "crystal": [Color(0.85, 0.95, 1.0), 2.2]},
	}
	if key == "dark":
		m = StandardMaterial3D.new(); m.albedo_color = Color(0.008, 0.008, 0.01); m.roughness = 1.0
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # a hole: no light gets in
	elif key == "paint":
		m = StandardMaterial3D.new(); m.albedo_color = HatchMark.PAINT; m.roughness = 0.95
	else:
		var v: Array = P[species][key]
		if v.size() == 2:
			m = StandardMaterial3D.new()
			m.albedo_color = (v[0] as Color) * 0.35
			m.emission_enabled = true; m.emission = v[0]; m.emission_energy_multiplier = v[1]
		else:
			m = Mk.metal(v[0], v[1], v[2]).duplicate()
	_mats[key] = m
	return m

# ---------------------------------------------------------------- geometry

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
	return Vector3(p.x, y, p.z + _depth(p.x, y))

## One triangle facing n (Godot front faces wind clockwise as seen from the front).
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	if (b - a).cross(c - a).dot(n) > 0: var t := b; b = c; c = t
	var nn := n.normalized()
	st.set_normal(nn); st.add_vertex(_b(a))
	st.set_normal(nn); st.add_vertex(_b(b))
	st.set_normal(nn); st.add_vertex(_b(c))

## A face triangle cut small enough to follow the bend: bent only at its corners, a big flat triangle on a
## rounded hull would dip under the skin in its middle.
const CAP_EDGE := 0.16
func _cap(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	if maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) <= CAP_EDGE:
		_tri(st, a, b, c, n); return
	var ab := (a + b) * 0.5; var bc := (b + c) * 0.5; var ca := (c + a) * 0.5
	_cap(st, a, ab, ca, n); _cap(st, ab, b, bc, n); _cap(st, ca, bc, c, n); _cap(st, ab, bc, ca, n)

func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3) -> void:
	var n := (b - a).cross(d - a)
	if n.length() < 1e-8: n = (c - b).cross(a - b)
	if n.dot(out) < 0: n = -n
	_tri(st, a, b, c, n); _tri(st, a, c, d, n)

static func _cen(poly: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for p in poly: c += p
	return c / maxf(1, poly.size())

static func _shrink(poly: PackedVector2Array, by: float) -> PackedVector2Array:
	if by == 0.0: return poly
	var c := _cen(poly)
	var out := PackedVector2Array()
	for p in poly:
		var d := p - c
		out.append(c + d * maxf(0.05, (d.length() - by) / maxf(d.length(), 1e-4)))
	return out

## A slab: the outline from z0 (inside the skin) out to z1, its front face inset by bevel. xf places it in the
## hatch frame (rods, tilted parts).
func _prism(group: String, key: String, poly: PackedVector2Array, z0: float, z1: float, bevel := 0.0, xf := Transform3D.IDENTITY) -> void:
	var st := _s(group, key)
	var fr := _shrink(poly, bevel)
	var c := _cen(poly)
	var tris := Geometry2D.triangulate_polygon(fr)
	if tris.is_empty(): tris = Geometry2D.triangulate_polygon(poly); fr = poly
	if tris.is_empty(): push_warning("hatch: a %s part would not triangulate" % species)
	var fz := xf.basis * Vector3(0, 0, 1)
	for i in range(0, tris.size(), 3):
		var a := fr[tris[i]]; var b := fr[tris[i + 1]]; var d := fr[tris[i + 2]]
		_cap(st, xf * Vector3(a.x, a.y, z1), xf * Vector3(b.x, b.y, z1), xf * Vector3(d.x, d.y, z1), fz)
	var n := poly.size()
	for i in n:
		var j := (i + 1) % n
		var mid := (poly[i] + poly[j]) * 0.5 - c
		_quad(st, xf * Vector3(poly[i].x, poly[i].y, z0), xf * Vector3(poly[j].x, poly[j].y, z0), xf * Vector3(fr[j].x, fr[j].y, z1), xf * Vector3(fr[i].x, fr[i].y, z1), xf.basis * Vector3(mid.x, mid.y, 0))

## A ring between two outlines with the same number of points: front face, outer wall, inner wall.
func _ring(group: String, key: String, outer: PackedVector2Array, inner: PackedVector2Array, z0: float, z1: float, bevel := 0.0) -> void:
	var st := _s(group, key)
	var c := _cen(outer)
	var of := _shrink(outer, bevel)
	var inf := _shrink(inner, -bevel)
	var n := outer.size()
	for i in n:
		var j := (i + 1) % n
		_cap(st, Vector3(of[i].x, of[i].y, z1), Vector3(of[j].x, of[j].y, z1), Vector3(inf[j].x, inf[j].y, z1), Vector3(0, 0, 1))
		_cap(st, Vector3(of[i].x, of[i].y, z1), Vector3(inf[j].x, inf[j].y, z1), Vector3(inf[i].x, inf[i].y, z1), Vector3(0, 0, 1))
		var mo := (outer[i] + outer[j]) * 0.5 - c
		_quad(st, Vector3(outer[i].x, outer[i].y, z0), Vector3(outer[j].x, outer[j].y, z0), Vector3(of[j].x, of[j].y, z1), Vector3(of[i].x, of[i].y, z1), Vector3(mo.x, mo.y, 0))
		var mi := (inner[i] + inner[j]) * 0.5 - c
		_quad(st, Vector3(inner[i].x, inner[i].y, z0), Vector3(inner[j].x, inner[j].y, z0), Vector3(inf[j].x, inf[j].y, z1), Vector3(inf[i].x, inf[i].y, z1), Vector3(-mi.x, -mi.y, 0))

## A round rod from a to b (hatch frame).
func _rod(group: String, key: String, a: Vector3, b: Vector3, r: float, seg := 10) -> void:
	var z := (b - a).normalized()
	var x := z.cross(Vector3.UP)
	if x.length() < 0.1: x = z.cross(Vector3.RIGHT)
	x = x.normalized()
	_prism(group, key, circle(r, seg), 0.0, a.distance_to(b), 0.0, Transform3D(Basis(x, z.cross(x), z), a))

## A flat strip along a polyline, w wide.
static func ribbon(pts: PackedVector2Array, w: float) -> PackedVector2Array:
	var l := PackedVector2Array(); var r := PackedVector2Array()
	for i in pts.size():
		var d := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var nn := Vector2(-d.y, d.x) * w * 0.5
		l.append(pts[i] + nn); r.append(pts[i] - nn)
	r.reverse()
	l.append_array(r)
	return l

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
	var d0 := _depth(0, 0)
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
	_ring("mark", "paint", _shrink(outline, -0.2), _shrink(outline, -0.14), 0.0, 0.03)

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

## Grey: an iris of nine spiral blades in a heavy bolted collar.
func _grey() -> PackedVector2Array:
	var R0 := 0.9
	_ring("frame", "hull", circle(1.32, 64), circle(1.0, 64), -0.3, 0.15, 0.06)
	_ring("frame", "trim", circle(1.0, 64), circle(0.9, 64), -0.3, 0.07, 0.015)
	_ring("frame", "trim", circle(1.2, 64), circle(1.16, 64), 0.15, 0.165)   # a fine groove line on the collar face
	_prism("void", "dark", circle(0.92, 48), -0.01, 0.03)
	var nb := 9
	for i in nb:
		var a := TAU * i / nb
		var w := TAU / nb
		var pts := PackedVector2Array()
		for k in 9:   # leading edge: a spiral from the middle out to the rim
			var r := lerpf(0.04, R0, k / 8.0)
			var th := a + 1.1 * (1.0 - r / R0)
			pts.append(Vector2(cos(th), sin(th)) * r)
		for k in range(1, 5):   # along the rim
			var th := a + (w - 0.035) * k / 4.0
			pts.append(Vector2(cos(th), sin(th)) * R0)
		for k in range(8, -1, -1):   # trailing edge: the next blade's spiral, less a seam
			var r := lerpf(0.04, R0, k / 8.0)
			var th := a + w - 0.035 + 1.1 * (1.0 - r / R0)
			pts.append(Vector2(cos(th), sin(th)) * r)
		_prism("door", "door", pts, -0.12, 0.06 + i * 0.004)
	_prism("door", "trim", circle(0.11, 16), -0.05, 0.1, 0.02)
	for i in 12:   # collar bolts
		var a := TAU * (i + 0.5) / 12
		_prism("frame", "trim", at(circle(0.045, 8), Vector2(cos(a), sin(a)) * 1.08), 0.1, 0.2, 0.01)
	for i in 4:    # clamp lugs over the seam between collar and iris
		var a := TAU * i / 4 + PI / 4
		_prism("frame", "trim", at(crect(0.5, 0.2, 0.05), Vector2(cos(a), sin(a)) * 1.02, a), -0.1, 0.22, 0.03)
	# glyph panel beside the iris
	var pp := Vector2(1.6, 0.2)
	_prism("frame", "hull", at(crect(0.46, 0.7, 0.08), pp), -0.3, 0.1, 0.02)
	_prism("frame", "dark", at(crect(0.34, 0.56, 0.05), pp), -0.1, 0.115)
	var glyphs := [[-0.08, 0.18, 0.12, 0.03], [0.06, 0.18, 0.03, 0.1], [-0.06, 0.05, 0.03, 0.12], [0.05, 0.0, 0.1, 0.03], [0.0, -0.12, 0.16, 0.03], [-0.07, -0.2, 0.03, 0.06], [0.08, -0.2, 0.03, 0.06]]
	for g in glyphs:
		_prism("frame", "glow", at(crect(g[2], g[3], 0.0), pp + Vector2(g[0], g[1])), 0.1, 0.125)
	return circle(1.32, 64)

## Insectoid: a sphincter of chitin petals closing on a glowing slit, in a lumpy resin lip, with ribs and spines.
func _insectoid() -> PackedVector2Array:
	var lump := func(r: float, n: int, sx: float, sy: float) -> PackedVector2Array:
		var out := PackedVector2Array()
		for i in n:
			var a := TAU * i / n
			var k := 1.0 + 0.045 * sin(a * 5.0 + 0.7) + 0.03 * sin(a * 11.0)
			out.append(Vector2(cos(a) * r * sx * k, sin(a) * r * sy * k))
		return out
	var outer := circle(1.0, 48, 1.3, 1.62)
	_ring("frame", "chitin", outer, circle(1.0, 48, 1.02, 1.32), -0.3, 0.08, 0.04)
	_ring("frame", "resin", lump.call(1.0, 48, 1.05, 1.36), lump.call(1.0, 48, 0.78, 1.04), -0.3, 0.22, 0.1)
	_prism("void", "dark", circle(1.0, 40, 0.8, 1.06), -0.01, 0.03)
	for i in 10:   # ribs running out over the hull
		var a := TAU * (i + 0.5) / 10
		var d := Vector2(cos(a) * 1.3, sin(a) * 1.62).normalized()
		var p0 := Vector2(cos(a) * 1.22, sin(a) * 1.52)
		var side := Vector2(-d.y, d.x)
		var rib := PackedVector2Array([p0 + side * 0.09, p0 + d * 0.55 + side * 0.05, p0 + d * 1.05, p0 + d * 0.55 - side * 0.05, p0 - side * 0.09])
		_prism("frame", "chitin", rib, -0.3, 0.06, 0.02)
	for i in 5:    # spines on the upper lip
		var a := PI / 2 + (i - 2) * 0.32
		var d := Vector2(cos(a), sin(a))
		var p0 := Vector2(cos(a) * 1.25, sin(a) * 1.58)
		var side := Vector2(-d.y, d.x)
		_prism("frame", "resin", PackedVector2Array([p0 + side * 0.06, p0 + d * (0.34 + 0.1 * (i % 2)), p0 - side * 0.06]), 0.0, 0.16, 0.0)
	for i in 8:    # glowing nodules in the lip
		var a := TAU * i / 8 + 0.3
		_prism("frame", "glow", at(circle(0.045, 8), Vector2(cos(a) * 0.95, sin(a) * 1.24)), 0.1, 0.25, 0.02)
	# seven petals closing on the middle
	var np := 7
	for i in np:
		var a0 := TAU * i / np + 0.03
		var a1 := TAU * (i + 1) / np - 0.03
		var pts := PackedVector2Array([Vector2(cos((a0 + a1) * 0.5), sin((a0 + a1) * 0.5)) * 0.03])
		for k in 7:
			var a := lerpf(a0, a1, k / 6.0)
			pts.append(Vector2(cos(a) * 0.8, sin(a) * 1.06))
		_prism("door", "door", pts, -0.15, 0.05 + 0.012 * (i % 3), 0.035)
		var am := (a0 + a1) * 0.5
		_rod("door", "resin", Vector3(cos(am) * 0.16, sin(am) * 0.2, 0.06), Vector3(cos(am) * 0.66, sin(am) * 0.88, 0.04), 0.022, 6)
	_prism("door", "glow", crect(0.035, 0.62, 0.0), 0.04, 0.1)   # the slit
	return outer

## Reptilian: an armoured two-leaf blast door with a hazard band, hydraulic rams and hex bolts.
func _reptilian() -> PackedVector2Array:
	var outer := crect(1.95, 2.45, 0.36)
	_ring("frame", "armor", outer, crect(1.5, 2.0, 0.24), -0.3, 0.17, 0.05)
	_prism("void", "dark", crect(1.52, 2.02, 0.25), -0.01, 0.03)
	var leaf := crect(1.46, 1.96, 0.23)
	for up in [true, false]:
		var half := PackedVector2Array([Vector2(-1, 0.02), Vector2(1, 0.02), Vector2(1, 1.2), Vector2(-1, 1.2)]) if up else PackedVector2Array([Vector2(-1, -1.2), Vector2(1, -1.2), Vector2(1, -0.02), Vector2(-1, -0.02)])
		for poly in Geometry2D.intersect_polygons(leaf, half):
			_prism("door", "door", poly, -0.15, 0.07, 0.03)
	# hazard band across the seam: slanted amber and black stripes
	var band := PackedVector2Array([Vector2(-0.68, -0.24), Vector2(0.68, -0.24), Vector2(0.68, 0.24), Vector2(-0.68, 0.24)])
	for k in range(-9, 10):
		var x0 := k * 0.14
		var stripe := PackedVector2Array([Vector2(x0 - 0.2, -0.3), Vector2(x0 - 0.13, -0.3), Vector2(x0 + 0.13, 0.3), Vector2(x0 + 0.06, 0.3)])
		for poly in Geometry2D.intersect_polygons(stripe, band):
			for part in Geometry2D.clip_polygons(poly, PackedVector2Array([Vector2(-1, -0.03), Vector2(1, -0.03), Vector2(1, 0.03), Vector2(-1, 0.03)])):
				_prism("door", "amber" if k % 2 == 0 else "black", part, 0.06, 0.078)
	_prism("door", "dark", crect(0.56, 0.09, 0.02), 0.06, 0.08, 0.0, Transform3D(Basis(), Vector3(0, 0.62, 0)))   # vision slit
	_rod("door", "chrome", Vector3(-0.3, -0.62, 0.17), Vector3(0.3, -0.62, 0.17), 0.028, 8)   # grab bar and its posts
	_rod("door", "chrome", Vector3(-0.3, -0.62, 0.05), Vector3(-0.3, -0.62, 0.19), 0.025, 6)
	_rod("door", "chrome", Vector3(0.3, -0.62, 0.05), Vector3(0.3, -0.62, 0.19), 0.025, 6)
	for s in [-1.0, 1.0]:   # hydraulic rams: housing on the frame, chrome rod up to the top leaf
		_prism("frame", "armor", at(crect(0.2, 0.2, 0.04), Vector2(s * 0.86, -0.95)), 0.1, 0.3, 0.02)
		_rod("frame", "armor", Vector3(s * 0.86, -0.95, 0.24), Vector3(s * 0.86, 0.05, 0.27), 0.075, 10)
		_rod("frame", "chrome", Vector3(s * 0.86, 0.05, 0.27), Vector3(s * 0.66, 0.78, 0.15), 0.035, 8)
		_prism("door", "armor", at(crect(0.16, 0.16, 0.03), Vector2(s * 0.62, 0.8)), 0.04, 0.17, 0.02)
	for p in [Vector2(-0.86, 1.08), Vector2(-0.3, 1.11), Vector2(0.3, 1.11), Vector2(0.86, 1.08), Vector2(-0.86, -1.08), Vector2(-0.3, -1.11), Vector2(0.3, -1.11), Vector2(0.86, -1.08), Vector2(-0.88, 0.5), Vector2(0.88, 0.5)]:
		_prism("frame", "chrome", at(circle(0.05, 6), p), 0.15, 0.23, 0.012)
	_prism("frame", "glow", crect(1.1, 0.05, 0.0), 0.16, 0.185, 0.0, Transform3D(Basis(), Vector3(0, 1.165, 0)))   # amber running band
	# script panel on the frame's right post
	var pp := Vector2(1.22, 0.35)
	_prism("frame", "armor", at(crect(0.3, 0.62, 0.06), pp), -0.3, 0.12, 0.02)
	_prism("frame", "dark", at(crect(0.2, 0.5, 0.03), pp), -0.1, 0.13)
	for k in 4:
		_prism("frame", "glow", at(crect(0.12, 0.025, 0.0), pp + Vector2(0, 0.17 - k * 0.11), 0.4 * (1 if k % 2 == 0 else -1)), 0.12, 0.14)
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
	var outer: PackedVector2Array = up.call(arch(W + B, H + B, 64))
	_ring("frame", "gold", outer, up.call(arch(W + 0.07, H + 0.07, 64)), -0.3, 0.13, 0.05)
	_ring("frame", "glow", up.call(arch(W + 0.07, H + 0.07, 64)), up.call(arch(W, H, 64)), -0.3, 0.16, 0.0)
	opening = up.call(arch(W, H, 64))
	_prism("void", "dark", up.call(arch(W + 0.02, H + 0.02, 48)), -0.01, 0.03)
	var leaf: PackedVector2Array = up.call(arch(W - 0.01, H - 0.02, 64))
	var g := 0.018
	var quads := [
		PackedVector2Array([Vector2(g, g), Vector2(2, g), Vector2(2, 2), Vector2(g, 2)]),
		PackedVector2Array([Vector2(-2, g), Vector2(-g, g), Vector2(-g, 2), Vector2(-2, 2)]),
		PackedVector2Array([Vector2(-2, -2), Vector2(-g, -2), Vector2(-g, -g), Vector2(-2, -g)]),
		PackedVector2Array([Vector2(g, -2), Vector2(2, -2), Vector2(2, -g), Vector2(g, -g)])]
	for q in quads:
		var qq: PackedVector2Array = up.call(q)
		for poly in Geometry2D.intersect_polygons(leaf, qq):
			_prism("door", "pearl", poly, -0.15, 0.05, 0.025)
	# filigree: two gold lines following each petal's curve, and a fine line up the middle seam's sides
	for sc in [0.78, 0.55]:
		var arc: PackedVector2Array = up.call(arch((W - 0.01) * sc, (H - 0.02) * sc, 64))
		for qi in 4:
			var pts := PackedVector2Array()
			for k in range(qi * 16 + 2, qi * 16 + 15):
				pts.append(arc[k % 64])
			_prism("door", "gold", ribbon(pts, 0.022), 0.04, 0.07)
	_prism("door", "crystal", up.call(PackedVector2Array([Vector2(0, 0.16), Vector2(0.1, 0), Vector2(0, -0.16), Vector2(-0.1, 0)])), 0.0, 0.14, 0.045)
	_prism("door", "gold", up.call(PackedVector2Array([Vector2(0, 0.22), Vector2(0.14, 0), Vector2(0, -0.22), Vector2(-0.14, 0)])), -0.02, 0.07, 0.02)
	var top := nyc + (H + B) * 0.5   # a finial over the point and swept spurs down the sides
	_prism("frame", "gold", PackedVector2Array([Vector2(0, top + 0.3), Vector2(0.09, top + 0.08), Vector2(0, top - 0.04), Vector2(-0.09, top + 0.08)]), -0.1, 0.13, 0.03)
	for s in [-1.0, 1.0]:
		var sp := PackedVector2Array()
		for k in 10:
			var t := k / 9.0
			sp.append(Vector2(s * ((W + B) * 0.5 + 0.06 + 0.16 * sin(t * PI)), nyc + lerpf(0.31, -0.345, t) * H))
		_prism("frame", "gold", ribbon(sp, 0.05), -0.1, 0.08)
	return outer
