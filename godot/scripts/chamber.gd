extends Node3D
class_name Chamber
## The room behind the blown hatch: a walkable interior where the tech is found and the occupants come out from.
## Built ahead of time (prepare, spread over frames while the player drives to the wreck) and shown by open() at the
## breach, which also swaps in hull meshes with the doorway (and anything that would show inside the room) cut away.
##
## Frame: this node sits at the hatch on the ground plane (y = 0), +Z points into the hull (-hatch_n), +X to the left
## looking in. Heights (y) are world heights. Walkable space is a set of convex outlines in that frame:
##   ramp (outside, from the ground up to the sill) -> sill -> stairs (down to the floor) -> room (+ extra rooms)
## joined by "bridges" (overlaps for collision; openings in the walls). Each outline has a floor and a ceiling that are
## linear in z. The species' look (chamber_<species>.gd, optional) adds props, lights and the tech's alcove.

## Doorway per species, [width, height] centred on hatch_p: the species hatch's opening (CraftHatch.OPEN in
## craft_hatch.gd, used when it is there, but never lower than this: reptilians stand 2.38 m, so theirs is 2.7 m). Round and oval openings are cut with chamfered corners (DOOR_CHAMFER).
const DOOR := {"grey": [1.8, 1.8], "insectoid": [1.6, 2.1], "reptilian": [1.5, 2.7], "nordic": [1.4, 2.9]}
const DOOR_CHAMFER := {"grey": 0.29, "insectoid": 0.22, "reptilian": 0.08, "nordic": [0.08, 0.46]}   # share of the smaller side ([sill, top] when they differ: the nordic's pointed arch on a flat sill)
const SILL_D := 0.6          # flat threshold inside the doorway before the stairs
const SILL_LIP := 0.3        # nordic: the threshold carries on at least this far out of the skin before the ramp drops
const MOUTH := -0.45         # default start of the passage (z); _fit_begin sets mouth to where the hull skin is
const STAIR_K := 1.25        # stairs run at least this many metres per metre of drop (about 39 degrees at most)
const HEADROOM := 0.12       # interior ceilings stay this far under the hull's top skin
## Room per species: shape, size (metres) and ceiling height above the floor.
##   grey: a tiny round room. insectoid: a hexagonal cell with an alcove in its back wall. reptilian: a long chamfered
##   hall. nordic: a chamfered room with an egg-shaped vestibule (an ellipsoid shell, EGG) behind it.
const EGG := {"rx": 1.35, "ry": 1.55, "rz": 1.9, "cy": 1.0, "cz": 0.75}   # radii; centre height over the floor, and
## how far behind the room's back wall the centre is (so the front of the egg is cut open where it meets the room)
const ROOM := {
	"grey": {"shape": "round", "r": 1.95, "h": 2.4},
	"insectoid": {"shape": "hex", "r": 2.9, "h": 3.0, "alcove": [1.6, 0.9, 2.5]},   # alcove: width, depth, height
	"reptilian": {"shape": "hall", "w": 5.6, "d": 6.4, "h": 3.2},
	"nordic": {"shape": "egg", "w": 4.4, "d": 3.8, "h": 2.7},
}
const PALETTE := {   # interior wall, floor, trim light
	"grey": [Color(0.55, 0.58, 0.62), Color(0.32, 0.34, 0.37), Color(0.75, 0.88, 1.0)],
	"insectoid": [Color(0.24, 0.2, 0.28), Color(0.14, 0.12, 0.16), Color(0.7, 0.35, 1.0)],
	"reptilian": [Color(0.36, 0.38, 0.4), Color(0.2, 0.21, 0.22), Color(1.0, 0.42, 0.16)],
	"nordic": [Color(0.72, 0.7, 0.66), Color(0.42, 0.4, 0.37), Color(1.0, 0.88, 0.55)],
}

var craft: Node3D
var hatch: Node3D   # the species hatch on the hull (craft_hatch.gd) this room sits behind, if any
var species := "grey"
var ready_ := false        # prepare() finished
var opened := false
var sill_y := 0.0
var sill_lip := 0.0         # nordic: how far the level threshold reaches out past the mouth, over the frame's sill band
var door_top := 0.0
var floor_y := 0.0
var ceil_y := 0.0
var z_room := 2.0          # where the room starts (local z)
var door_w := 1.5
var door_h := 2.1
var mouth := MOUTH         # the passage starts here (local z), just out from the hull skin round the doorway
var ramp_len := 0.0        # how far the outside ramp (or flat approach) runs out from the mouth
var ramp_drawn := false
var fit_top := 0.0          # weighted: how far the interior still pokes out of the hull's top skin / under its belly
var fit_bot := 0.0
var fit_poke := 0.0        # how far the interior still pokes through the hull top (m), after the fit; 0 is clean
var polys: Array = []      # {pts: PackedVector2Array (x, z), floor: Vector2(a, b), ceil: Vector2(a, b), name, walls}
var bridges: Array = []    # {pts, top}: openings between outlines (collision overlap, no wall there)
var spots: Array[Vector3] = []   # where the occupants wait inside (world)
var blocks: Array = []           # solid props a body walks round: Vector3(local x, local z, radius)
var tech_p := Vector3.ZERO       # where the tech rests (world); the species' look may move it
var tech_yaw := 0.0
var props: Node3D                # species dressing hangs here (local frame)
var room_light: OmniLight3D
var room_mesh: MeshInstance3D    # the passage, the room's front wall and the outside of it all; the rest of the room is ChamberKit's model
var _cut: Array = []       # per hull mesh: the ArrayMesh with the doorway cut, or null to keep it
var _tm: TriangleMesh
var _job: Array = []
var _shell_m: StandardMaterial3D

# ---------------------------------------------------------------- set-up
## Fit the room into this wreck and build it, hidden. Heavy parts are spread over frames; open() finishes them at once
## if the breach comes first.
func prepare(c: Node3D, hs: Node3D = null) -> void:
	craft = c
	species = c.species
	var dd: Array = DOOR.get(species, [1.5, 2.1])
	if hs == null and G.mission: hs = G.mission.get("hatch")   # the species hatch (craft_hatch.gd), when there is one
	hatch = hs
	if hs and is_instance_valid(hs):
		var op = hs.open_size() if hs.has_method("open_size") else hs.get_script().get_script_constant_map().get("OPEN", {}).get(species)
		if op is Vector2: dd = [op.x, op.y if species == "nordic" else maxf(op.y, float(dd[1]))]   # the nordic arch is fitted to the hull
	door_w = maxf(1.2, float(dd[0])); door_h = maxf(1.8, float(dd[1]))
	var f := Vector3(-c.hatch_n.x, 0, -c.hatch_n.z).normalized()
	var s := Vector3.UP.cross(f).normalized()   # a right-handed frame (x = up x z: to the left looking in)
	transform = Transform3D(Basis(s, Vector3.UP, f), Vector3(c.hatch_p.x, 0, c.hatch_p.z))
	visible = false
	_job = ["tm", "fit", "fitrow", "fitend", "build", "dress", "cut", "done"]

func _process(_dt: float) -> void:
	if not _job.is_empty(): _step()
	elif opened: ChamberKit.follow(species)

## One piece of the preparation.
func _step() -> void:
	var j = _job.pop_front()
	match j:
		"tm": _tm = _hull_tm()
		"fit": _fit_begin()
		"fitrow": if not _fit_row(): _job.push_front("fitrow")
		"fitend": _fit_end()
		"build": _build()
		"dress": _dress()
		"cut": if not _cut_step(): _job.push_front("cut")
		"done": ready_ = true

func finish() -> void:
	while not _job.is_empty(): _step()

## Show the room and open the doorway in the hull.
func open() -> void:
	finish()
	opened = true
	visible = true
	for k in craft.hull_meshes.size():
		if _cut[k] != null: (craft.hull_meshes[k] as MeshInstance3D).mesh = _cut[k]
	if _cut.size() > craft.hull_meshes.size() and _cut[-1] != null and is_instance_valid(hatch): hatch.frame_mi.mesh = _cut[-1]
	G.wreck["chamber"] = self
	# the hull's walking mask (hull_mask.gd) holds everyone off the skin everywhere but here: open the way up the ramp
	# to the doorway, as wide as the door (the chamber's own walls take over at the mouth), so no one on the ramp
	# leans into the hull beside the door frame
	if craft.mask: craft.mask.carve(to_w(0, 0, mouth + 0.3), to_w(0, 0, mouth - ramp_len - 1.5), door_w * 0.5)
	# the hatch's dark stand-in opening: the room is the way in now
	var vm = hatch.get("void_mi") if hatch and is_instance_valid(hatch) else null
	if vm and is_instance_valid(vm): vm.queue_free()

# ---------------------------------------------------------------- frame helpers
func to_w(x: float, y: float, z: float) -> Vector3:
	return transform * Vector3(x, 0, z) + Vector3(0, y, 0)

func to_l(p: Vector3) -> Vector3:
	var q := transform.affine_inverse() * Vector3(p.x, 0, p.z)
	return Vector3(q.x, p.y, q.z)

static func _lin(v: Vector2, z: float) -> float:
	return v.x + v.y * z

## The hull (dented, as it lies) as one TriangleMesh in world space.
func _hull_tm() -> TriangleMesh:
	craft.prep_wreck()
	var faces := PackedVector3Array()
	for k in craft.hull_meshes.size():
		var m3 := craft.hull_meshes[k] as MeshInstance3D
		var xf: Transform3D = Transform3D(craft.basis, craft.pos) * craft.hull.transform * (craft.global_transform.affine_inverse() * m3.global_transform)
		faces.append_array(xf * (craft._wreck_prep[k][2] as PackedVector3Array))
	var tm := TriangleMesh.new()
	tm.create_from_faces(faces)
	return tm

# ---------------------------------------------------------------- outlines
static func _rect(x0: float, z0: float, x1: float, z1: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)])

## Room outline (counter-clockwise seen from above in the local frame) with its front edge at z = z0 and centred on x = 0.
func _room_pts(z0: float) -> PackedVector2Array:
	var R: Dictionary = ROOM.get(species, ROOM.grey)
	var out := PackedVector2Array()
	match R.shape:
		"round":   # a circle with its front cut flat, wide enough for the doorway
			var r: float = R.r
			var zc := z0 + r - 0.32
			for i in 16:
				var a := TAU * i / 16.0
				out.append(Vector2(cos(a) * r, maxf(z0, zc + sin(a) * r)))
			out = _hull2d(out)
		"hex":     # flat front and back
			var r: float = R.r
			for i in 6:
				var a := TAU * i / 6.0
				out.append(Vector2(cos(a) * r, z0 + r * 0.866 + sin(a) * r))
		"hall", "egg":
			var w: float = R.w * 0.5; var d: float = R.d; var ch := 0.9
			out = PackedVector2Array([Vector2(-w + ch, z0), Vector2(w - ch, z0), Vector2(w, z0 + ch), Vector2(w, z0 + d - ch),
				Vector2(w - ch, z0 + d), Vector2(-w + ch, z0 + d), Vector2(-w, z0 + d - ch), Vector2(-w, z0 + ch)])
	return _ccw(out)

## The nordic egg vestibule's floor: the egg's section at floor height, cut flat at the room's back wall (zb).
func _egg_pts(zb: float) -> PackedVector2Array:
	var k := sqrt(1.0 - pow(EGG.cy / EGG.ry, 2.0))
	var rx: float = EGG.rx * k; var rz: float = EGG.rz * k
	var cz: float = zb + EGG.cz
	var out := PackedVector2Array()
	for i in 24:
		var a := TAU * i / 24.0
		out.append(Vector2(cos(a) * rx, maxf(zb, cz + sin(a) * rz)))
	return _ccw(_hull2d(out))

## Half-width of the egg's opening at the room's back wall, at floor height.
func egg_open() -> float:
	var k := sqrt(1.0 - pow(EGG.cy / EGG.ry, 2.0))
	return EGG.rx * k * sqrt(maxf(0.0, 1.0 - pow(EGG.cz / (EGG.rz * k), 2.0)))

static func _ccw(p: PackedVector2Array) -> PackedVector2Array:
	var a := 0.0
	for i in p.size():
		var q := p[i]; var r := p[(i + 1) % p.size()]
		a += q.x * r.y - r.x * q.y
	if a < 0: p.reverse()
	return p

static func _hull2d(p: PackedVector2Array) -> PackedVector2Array:
	return Geometry2D.convex_hull(p).slice(0, -1)

## Lay out every outline for a room front at zr with the floor at fl.
func _layout(zr: float, fl: float) -> void:
	var R: Dictionary = ROOM.get(species, ROOM.grey)
	var w := door_w * 0.5
	var cl := fl + float(R.h)
	var tun_top := minf(door_top, minf(cl, fl + (door_top - sill_y)))   # the passage's ceiling follows its stairs down
	var z_s := mouth + SILL_D            # stairs start
	polys.clear(); bridges.clear()
	# outside ramp: from the ground at its foot up to the sill at the mouth (the nordic sill reaches SILL_LIP further
	# out, level over the gold frame's sill band, which stands proud of the skin)
	var lip: float = sill_lip if ramp_len > sill_lip + 0.3 else 0.0
	if ramp_len > 0.0:
		var zf: float = mouth - ramp_len
		var g := Core.height_at(to_w(0, 0, zf).x, to_w(0, 0, zf).z)
		var b := (sill_y - g) / (ramp_len - lip)
		polys.append({"name": "ramp", "pts": _rect(-w, zf, w, mouth - lip), "floor": Vector2(sill_y - b * (mouth - lip), b), "ceil": Vector2(1e4, 0), "walls": false})
	bridges.append({"pts": _rect(-w, mouth - 0.8, w, mouth + 0.8), "top": door_top})
	if lip > 0.0: polys.append({"name": "lip", "pts": _rect(-w, mouth - lip, w, mouth), "floor": Vector2(sill_y, 0), "ceil": Vector2(1e4, 0), "walls": false})
	polys.append({"name": "sill", "pts": _rect(-w, mouth, w, z_s), "floor": Vector2(sill_y, 0), "ceil": Vector2(door_top, 0), "walls": true})
	var slope := (fl - sill_y) / (zr - z_s)
	var cslope := (tun_top - door_top) / (zr - z_s)
	polys.append({"name": "stairs", "pts": _rect(-w, z_s, w, zr), "floor": Vector2(sill_y - slope * z_s, slope), "ceil": Vector2(door_top - cslope * z_s, cslope), "walls": true})
	bridges.append({"pts": _rect(-w, z_s - 0.8, w, z_s + 0.8), "top": door_top})
	var room := _room_pts(zr)
	polys.append({"name": "room", "pts": room, "floor": Vector2(fl, 0), "ceil": Vector2(cl, 0), "walls": true})
	bridges.append({"pts": _rect(-w, zr - 0.8, w, zr + 0.8), "top": tun_top})
	if R.shape == "egg":   # walls: the egg's own shell (_egg_shell), not straight ones
		var zb: float = zr + float(R.d)
		var ow := egg_open() - 0.02
		polys.append({"name": "egg", "pts": _egg_pts(zb), "floor": Vector2(fl, 0), "ceil": Vector2(fl + EGG.cy + EGG.ry, 0), "walls": true, "shell": true})
		bridges.append({"pts": _rect(-ow, zb - 0.8, ow, zb + 0.8), "top": fl + 2.2})
	if R.has("alcove"):   # a recess in the middle of the back wall
		var al: Array = R.alcove
		var zb := _back_z(room)
		var aw: float = al[0] * 0.5
		polys.append({"name": "alcove", "pts": _rect(-aw, zb, aw, zb + float(al[1])), "floor": Vector2(fl, 0), "ceil": Vector2(fl + float(al[2]), 0), "walls": true})
		bridges.append({"pts": _rect(-aw, zb - 0.8, aw, zb + 0.8), "top": fl + float(al[2])})

## Points to test the fit at: each outline's corners pulled in a little, its edge midpoints and a 1 m grid inside.
func _samples() -> Array:
	var out: Array = []
	for P in polys:
		if not P.walls: continue
		var pts: PackedVector2Array = P.pts
		var ctr := Vector2.ZERO
		for q in pts: ctr += q
		ctr /= pts.size()
		for i in pts.size():
			out.append([P, pts[i].lerp(ctr, 0.06)])
			out.append([P, ((pts[i] + pts[(i + 1) % pts.size()]) * 0.5).lerp(ctr, 0.06)])
		var lo := Vector2(INF, INF); var hi := Vector2(-INF, -INF)
		for q in pts: lo = lo.min(q); hi = hi.max(q)
		var x := lo.x + 0.5
		while x < hi.x:
			var z := lo.y + 0.5
			while z < hi.y:
				if Geometry2D.is_point_in_polygon(Vector2(x, z), pts): out.append([P, Vector2(x, z)])
				z += 1.0
			x += 1.0
	return out

## Fit: the doorway sits on the hatch; the room goes as far in, and its floor as high or low, as it takes to lie inside
## the hull: floor on or above the hull's lower skin (or the ground, where the hull is sunk), ceiling under its top
## skin. Prefers the shortest walk in, then the fewest stairs. One room depth per frame (_fit_row).
var _fit := {}
func _fit_begin() -> void:
	var hp: Vector3 = craft.hatch_p
	var g_door := Core.height_at(hp.x, hp.z)
	var g_sill := -INF   # the threshold must clear the ground across its whole width
	for x in [-door_w * 0.5, 0.0, door_w * 0.5]:
		for z in [mouth, mouth + SILL_D * 0.5, mouth + SILL_D]:
			var w := to_w(x, 0, z)
			g_sill = maxf(g_sill, Core.height_at(w.x, w.z))
	sill_y = maxf(g_sill + 0.05, hp.y - door_h * 0.5)
	door_top = sill_y + door_h
	# the nordic arch is fitted to the hull (its middle need not be the hatch centre), and where the hull curves under
	# it leans back, its sill band with it: the floor goes over the band, not through it, and the doorway's top is the
	# arch's (its occupants duck under a low one)
	if species == "nordic" and hatch and is_instance_valid(hatch) and hatch.has_method("sill_top"):
		sill_y = maxf(g_sill + 0.05, float(hatch.sill_top()) + 0.02)
		door_top = maxf(sill_y + 1.95, float(hatch.open_top()))
	# the passage starts where the doorway meets the skin (the middle of nine rays round its edge: a flange or fin
	# sticking out past the rest of the skin is clipped away rather than the passage sticking out to meet it)
	var zs: Array = []
	for x in [-door_w * 0.45, 0.0, door_w * 0.45]:
		for y in [sill_y + 0.15, (sill_y + door_top) * 0.5, door_top - 0.15]:
			var r := _tm.intersect_ray(to_w(x, y, -8.0), transform.basis.z)
			if not r.is_empty(): zs.append(to_l(r.position).z)
	zs.sort()
	mouth = clampf((zs[zs.size() / 2] if zs.size() > 0 else MOUTH) - 0.05, -1.2, 0.4)
	# a thin rim (a saucer's edge) can be less than a doorway tall: keep the doorway under its top skin, never under 1.95 m
	var top_min := INF
	for x in [-door_w * 0.4, 0.0, door_w * 0.4]:
		for z in [mouth + 0.3, mouth + SILL_D]:
			var tb := _skin(to_w(x, 0, z))
			if tb.y > -INF: top_min = minf(top_min, tb.y)
	if top_min < INF: door_top = clampf(top_min - 0.1, sill_y + 1.95, door_top)
	for x in [-door_w * 0.5, 0.0, door_w * 0.5]:   # the threshold, now it reaches out to the mouth, still clears the ground
		for z in [mouth, mouth + SILL_D * 0.5, mouth + SILL_D]:
			var w := to_w(x, 0, z)
			g_sill = maxf(g_sill, Core.height_at(w.x, w.z))
	if sill_y < g_sill + 0.05:
		if species != "nordic": door_top += g_sill + 0.05 - sill_y   # (the nordic doorway stays the arch's height: they duck)
		sill_y = g_sill + 0.05
	# outside ramp: long enough to reach out past the hatch's standing spot, and no steeper than the stairs
	var st: Vector3 = craft.hatch_stand_p
	var stand_d := maxf(0.0, -to_l(st).z + mouth)
	var rise := sill_y - Core.height_at(to_w(0, 0, mouth - 1.0).x, to_w(0, 0, mouth - 1.0).z)
	# always some approach (a flat one on level ground, not drawn): the hull's footprint gives way to it, so the walk from
	# the standing spot to the doorway under an overhang is never blocked
	ramp_len = maxf(maxf(stand_d + 0.4, 0.8), rise * 1.7 + 0.3 if rise >= 0.2 else 0.0)
	# nordic: the threshold reaches out level over the gold frame's sill band (a hatch tilted up on the hull's lower
	# curve stands it well out of the skin) before the ramp drops
	sill_lip = 0.0
	if species == "nordic" and hatch and is_instance_valid(hatch) and hatch.has_method("sill_front"):
		var zmin := mouth
		for wp: Vector3 in hatch.sill_front(): zmin = minf(zmin, to_l(wp).z)
		sill_lip = clampf(mouth - zmin + 0.12, SILL_LIP, 1.2)
		ramp_len += sill_lip
	ramp_drawn = rise >= 0.2
	_fit = {"zr": mouth + SILL_D + 0.6, "best": {}, "score": INF, "g": g_door}

## Try every floor height for one room depth. True once the search is over.
func _fit_row() -> bool:
	var zr: float = _fit.zr
	if zr >= 11.0 or zr > float(_fit.score): return true   # nothing deeper can score better
	var fl := sill_y + 2.0   # from stairs up (a hull sunk into raised spoil) down to stairs well below the sill
	while fl > float(_fit.g) - 2.5:
		if absf(sill_y - fl) * STAIR_K <= zr - (mouth + SILL_D) + 0.01:
			_layout(zr, fl)
			# poking out of the top skin shows in daylight (worst); a room floor under the belly shows its walls under the
			# hull's edge; a passage under a thin rim is a boarding tube (least)
			var top := 0.0; var bot := 0.0; var under := -INF
			for smp in _samples():
				var P: Dictionary = smp[0]; var q: Vector2 = smp[1]
				var w := to_w(q.x, 0, q.y)
				var fy := _lin(P.floor, q.y)
				under = maxf(under, Core.height_at(w.x, w.z) + 0.03 - fy)
				if P.name == "sill": continue   # the doorway itself is on the skin
				var tb := _skin(w)
				if tb.x == -INF: top = maxf(top, 9.0); continue   # off the hull
				var room: bool = P.name == "room" or P.name == "egg"
				top = maxf(top, (_lin(P.ceil, q.y) + HEADROOM - tb.y) * (1.0 if room else 0.5))
				bot = maxf(bot, (tb.x - 0.1 - fy) * (1.0 if room else 0.2))
			if under <= 0.0: under = _under_fine()   # the 1 m grid can miss a hump of spoil between its points
			if under > 0.0: break   # the floor is under the ground somewhere; lower ones are too
			var score := zr + absf(sill_y - fl) * 1.5 + top * 40.0 + bot * 8.0
			if score < float(_fit.score): _fit.score = score; _fit.best = {"zr": zr, "fl": fl, "poke": maxf(top, bot), "top": top, "bot": bot}
		fl -= 0.2
	_fit.zr = zr + 0.4
	return false

## The ground's worst rise through the walled floors on a 0.4 m grid (positive: it shows through).
func _under_fine() -> float:
	var worst := -INF
	for P in polys:
		if not P.walls: continue
		var pts: PackedVector2Array = P.pts
		var lo := Vector2(INF, INF); var hi := Vector2(-INF, -INF)
		for q in pts: lo = lo.min(q); hi = hi.max(q)
		var x := lo.x + 0.05
		while x <= hi.x:
			var z := lo.y + 0.05
			while z <= hi.y:
				if Geometry2D.is_point_in_polygon(Vector2(x, z), pts):
					var w := to_w(x, 0, z)
					# the drawn ground (and the crash furrow's banks, under the hull) sit a little off height_at
					var m: float = 0.05 if P.name == "sill" or P.name == "stairs" else 0.3
					worst = maxf(worst, Core.height_at(w.x, w.z) + m - _lin(P.floor, z))
				z += 0.4
			x += 0.4
	return worst

func _fit_end() -> void:
	var best: Dictionary = _fit.best
	if best.is_empty(): best = {"zr": 3.0, "fl": sill_y, "poke": 9.0}
	z_room = best.zr; floor_y = best.fl; fit_poke = best.poke; fit_top = best.get("top", 9.0); fit_bot = best.get("bot", 9.0)
	_layout(z_room, floor_y)
	ceil_y = floor_y + float(ROOM.get(species, ROOM.grey).h)

## The hull's lower and top skin heights over a world x/z: Vector2(bottom, top), or -INF in x when it isn't over it.
func _skin(p: Vector3) -> Vector2:
	var hi: float = craft.pos.y + craft.R * 2.0; var lo: float = craft.pos.y - craft.R * 2.0
	var r := _tm.intersect_ray(Vector3(p.x, hi, p.z), Vector3.DOWN)
	if r.is_empty(): return Vector2(-INF, -INF)
	var r2 := _tm.intersect_ray(Vector3(p.x, lo, p.z), Vector3.UP)
	return Vector2((r2.position as Vector3).y if not r2.is_empty() else lo, (r.position as Vector3).y)

## Where to stand to tag the tech: on the floor, 1.4 m back toward the doorway from it (tests use it).
func tag_spot() -> Vector3:
	var q := to_l(tech_p)
	var v := Vector2(q.x, q.z - 1.4)
	for P in polys:
		if P.walls and Geometry2D.is_point_in_polygon(v, P.pts): break
	var best := v; var bd := INF
	for P in polys:
		if not P.walls: continue
		var u := _inset_clamp(P.pts, v, 0.4)
		if u.distance_squared_to(v) < bd: bd = u.distance_squared_to(v); best = u
	var w := to_w(best.x, 0, best.y)
	w = push(w, 0.4)
	w.y = ground(w.x, w.z) if opened else floor_y
	return w

# ---------------------------------------------------------------- walking
## Is the world point p in the room, its passage or on its ramp (the chamber, not the hull footprint, decides there)?
func claims(p: Vector3) -> bool:
	if not opened: return false
	var q := to_l(p)
	for P in polys:
		if Geometry2D.is_point_in_polygon(Vector2(q.x, q.z), P.pts): return true
	return false

## Is world p inside a walled outline (the sill, passage or room), where the chamber's walls alone hold a body?
func walled(p: Vector3) -> bool:
	if not opened: return false
	var q := to_l(p)
	for P in polys:
		if P.walls and Geometry2D.is_point_in_polygon(Vector2(q.x, q.z), P.pts): return true
	return false

## Floor height under world x/z inside the chamber, or NAN outside it.
func ground(x: float, z: float) -> float:
	if not opened: return NAN
	var q := to_l(Vector3(x, 0, z))
	var v := Vector2(q.x, q.z)
	var h := NAN
	for P in polys:
		if Geometry2D.is_point_in_polygon(v, P.pts):
			var fy := _lin(P.floor, q.z)
			if P.name == "ramp": fy = maxf(fy, Core.height_at(x, z))
			h = fy if is_nan(h) else maxf(h, fy)
	return h

## Keep a body of radius rad at world p inside the walkable outlines (walls), or return it untouched when it is not
## in the chamber at all.
func push(p: Vector3, rad: float) -> Vector3:
	var q := to_l(p)
	var v := Vector2(q.x, q.z)
	var v0 := v
	# the outside ramp has no walls: off its foot or its sides is just the ground, so it never holds a body in
	# (clamping to it kept the player from stepping off the end of the ramp on the way out)
	var walled := false
	for P in polys:
		if P.walls and Geometry2D.is_point_in_polygon(v, P.pts): walled = true; break
	if not walled: return p
	for b: Vector3 in blocks:   # the look's solid props (the drive's cradle, containers...)
		var d := v - Vector2(b.x, b.y)
		if d.length() < b.z + rad:
			v = Vector2(b.x, b.y) + (d.normalized() if d.length() > 1e-4 else Vector2(0, -1)) * (b.z + rad)
	var best := v; var bd := INF
	for set in [polys, bridges]:
		for P in set:
			var u := _inset_clamp(P.pts, v, rad)
			var d := u.distance_squared_to(v)
			if d < 1e-8:
				if v == v0: return p
				var wv := to_w(v.x, 0, v.y)
				return Vector3(wv.x, p.y, wv.z)
			if d < bd: bd = d; best = u
	var w := to_w(best.x, 0, best.y)
	return Vector3(w.x, p.y, w.z)

## Nearest point to v inside convex outline pts shrunk by r (a few passes of pushing in from each edge).
static func _inset_clamp(pts: PackedVector2Array, v: Vector2, r: float) -> Vector2:
	for it in 4:
		var moved := false
		for i in pts.size():
			var a := pts[i]; var b := pts[(i + 1) % pts.size()]
			var e := (b - a).normalized()
			var n := Vector2(-e.y, e.x)   # inward for a counter-clockwise outline
			var d := (v - a).dot(n)
			if d < r: v += n * (r - d); moved = true
		if not moved: break
	return v

## Path for an occupant at world p to walk out: to the room's front, up the stairs, over the sill, down the ramp and
## a few metres clear of the hull (lane spreads the last steps sideways so two never end on one spot).
func exit_path(p: Vector3, lane: float = 0.0) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var q := to_l(p)
	if q.z > z_room + 0.6: out.append(to_w(clampf(q.x, -0.5, 0.5) * 0.5, 0, z_room + 0.5))
	out.append(to_w(0, 0, mouth + SILL_D + 0.1))
	out.append(to_w(0, 0, mouth - 0.2))
	var zf := mouth - ramp_len
	if ramp_len > 0.0: out.append(to_w(0, 0, zf + 0.2))
	out.append(to_w(lane * 1.6, 0, zf - 2.6))
	for i in out.size():
		var g := ground(out[i].x, out[i].z)
		out[i].y = g if not is_nan(g) else Core.height_at(out[i].x, out[i].z)
	return out

## How far a ray from inside goes before it meets a wall, floor or ceiling; INF when it leaves through the doorway
## (or starts outside the chamber).
func ray(from: Vector3, dir: Vector3, max_t: float) -> float:
	if not claims(from): return INF
	var t := 0.0
	while t < max_t:
		t += 0.15
		var p := from + dir * t
		var q := to_l(p)
		if q.z < mouth + 0.05 and absf(q.x) < door_w * 0.5 and p.y < door_top: return INF
		var inside := false
		for P in polys:
			if Geometry2D.is_point_in_polygon(Vector2(q.x, q.z), P.pts) and p.y >= _lin(P.floor, q.z) and p.y <= _lin(P.ceil, q.z):
				inside = true; break
		if not inside: return t
	return INF

# ---------------------------------------------------------------- the doorway in the hull
## Rebuild the hull meshes with the doorway and the chamber's inside clipped out of them: triangles are cut against the
## doorway and every walled outline (convex prisms), so no hull skin, fin or belly shows inside the room and the doorway
## has clean edges. CUT_TRIS triangles per call so no frame stalls. Unchanged meshes stay null.
const CUT_TRIS := 2500
const SILL_CLEAR := 0.12     # a door frame's sill more than this over the floor is cut away with the doorway
var _cs := {}
var _vols: Array = []   # [planes (outward normals, inside <= 0), local AABB]
func _cut_step() -> bool:
	var hm: Array = craft.hull_meshes
	var fr: MeshInstance3D = null
	if hatch and is_instance_valid(hatch) and is_instance_valid(hatch.get("frame_mi")) and float(hatch.sill_top()) > sill_y + SILL_CLEAR:
		fr = hatch.frame_mi   # the door frame's lower edge stands in the way in (a hatch leaning back over a thin rim)
		hm = hm + [fr]
	if _cs.is_empty():
		_cut.resize(hm.size())
		_cs = {"k": 0}
		_vols = _volumes()
		_box = AABB()
		for v in _vols: _box = v[1] if _box.size == Vector3.ZERO else _box.merge(v[1])
	var budget := CUT_TRIS
	while budget > 0:
		var k: int = _cs.k
		if k >= hm.size(): return true
		var m3 := hm[k] as MeshInstance3D
		var src: Mesh = m3.mesh
		if not _cs.has("out"):
			_cs.out = ArrayMesh.new(); _cs.changed = false; _cs.si = 0
			var xf: Transform3D = Transform3D(craft.basis, craft.pos) * craft.hull.transform * (craft.global_transform.affine_inverse() * m3.global_transform)
			if m3 == fr: xf = fr.global_transform
			_cs.li = transform.affine_inverse() * xf    # mesh -> chamber frame (y stays the world height)
		var si: int = _cs.si
		if si >= src.get_surface_count():
			_cut[k] = _cs.out if _cs.changed else null
			_cs.erase("out"); _cs.k = k + 1
			continue
		if not _cs.has("arr"):
			var arr := src.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			_cs.arr = arr
			_cs.lv = (_cs.li as Transform3D) * vs
			_cs.ix = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(vs.size()))
			_cs.keep = PackedInt32Array(); _cs.i = 0; _cs.add = []
			# only plain surfaces are clipped (position, normal, tangent, uv, colour); anything else just loses the triangle
			_cs.clip_ok = true
			for ai in [Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS, Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
				if arr[ai] != null: _cs.clip_ok = false
		var lv: PackedVector3Array = _cs.lv
		var ix: PackedInt32Array = _cs.ix
		var keep: PackedInt32Array = _cs.keep
		var i: int = _cs.i
		var n := ix.size() - 2
		var lo: Vector3 = _box.position; var hi: Vector3 = _box.end
		while i < n and budget > 0:
			var a := lv[ix[i]]; var b := lv[ix[i + 1]]; var c := lv[ix[i + 2]]
			budget -= 1
			# most of the hull is nowhere near the chamber: a box test first
			if maxf(a.x, maxf(b.x, c.x)) < lo.x or minf(a.x, minf(b.x, c.x)) > hi.x or maxf(a.z, maxf(b.z, c.z)) < lo.z or minf(a.z, minf(b.z, c.z)) > hi.z or maxf(a.y, maxf(b.y, c.y)) < lo.y or minf(a.y, minf(b.y, c.y)) > hi.y:
				keep.append(ix[i]); keep.append(ix[i + 1]); keep.append(ix[i + 2])
			else:
				budget -= 4
				var pieces := _subtract([[a, Vector3(1, 0, 0)], [b, Vector3(0, 1, 0)], [c, Vector3(0, 0, 1)]])
				if pieces.size() == 1 and pieces[0].size() == 3 and pieces[0][0][1] == Vector3(1, 0, 0) and pieces[0][1][1] == Vector3(0, 1, 0) and pieces[0][2][1] == Vector3(0, 0, 1):
					keep.append(ix[i]); keep.append(ix[i + 1]); keep.append(ix[i + 2])
				else:
					_cs.changed = true
					if _cs.clip_ok and not pieces.is_empty(): _cs.add.append([ix[i], ix[i + 1], ix[i + 2], pieces])
			i += 3
		_cs.i = i; _cs.keep = keep
		if i >= n:
			var arr: Array = _cs.arr
			if not (_cs.add as Array).is_empty(): keep = _append_pieces(arr, keep, _cs.add)
			# keep a surface for every source one (even empty): the instance's material overrides follow surface indices
			if keep.is_empty(): keep = PackedInt32Array([0, 0, 0])
			arr[Mesh.ARRAY_INDEX] = keep
			var out: ArrayMesh = _cs.out
			out.add_surface_from_arrays(src.surface_get_primitive_type(si), arr)
			out.surface_set_material(si, src.surface_get_material(si))
			_cs.erase("arr"); _cs.si = si + 1
	return false

## Add the clipped pieces' vertices (attributes blended from their triangle's corners) to a surface's arrays, and their
## triangles (fans) to the index list.
static func _append_pieces(arr: Array, keep: PackedInt32Array, add: Array) -> PackedInt32Array:
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns = arr[Mesh.ARRAY_NORMAL]
	var ts = arr[Mesh.ARRAY_TANGENT]
	var uv = arr[Mesh.ARRAY_TEX_UV]
	var uv2 = arr[Mesh.ARRAY_TEX_UV2]
	var cs = arr[Mesh.ARRAY_COLOR]
	for e in add:
		var i0: int = e[0]; var i1: int = e[1]; var i2: int = e[2]
		for piece in e[3]:
			var base := vs.size()
			for q in piece:
				var w: Vector3 = q[1]
				vs.append(vs[i0] * w.x + vs[i1] * w.y + vs[i2] * w.z)
				if ns != null: ns.append((ns[i0] * w.x + ns[i1] * w.y + ns[i2] * w.z).normalized())
				if ts != null:
					for c in 4: ts.append(ts[i0 * 4 + c] * w.x + ts[i1 * 4 + c] * w.y + ts[i2 * 4 + c] * w.z)
				if uv != null: uv.append(uv[i0] * w.x + uv[i1] * w.y + uv[i2] * w.z)
				if uv2 != null: uv2.append(uv2[i0] * w.x + uv2[i1] * w.y + uv2[i2] * w.z)
				if cs != null: cs.append(cs[i0] * w.x + cs[i1] * w.y + cs[i2] * w.z)
			for t in range(1, piece.size() - 1):
				keep.append(base); keep.append(base + t); keep.append(base + t + 1)
	arr[Mesh.ARRAY_VERTEX] = vs
	if ns != null: arr[Mesh.ARRAY_NORMAL] = ns
	if ts != null: arr[Mesh.ARRAY_TANGENT] = ts
	if uv != null: arr[Mesh.ARRAY_TEX_UV] = uv
	if uv2 != null: arr[Mesh.ARRAY_TEX_UV2] = uv2
	if cs != null: arr[Mesh.ARRAY_COLOR] = cs
	return keep

## The space cleared of hull: the doorway box and every walled outline as a prism, each as outward planes + bounds,
## grown a few centimetres so hull skin lying on a wall goes too.
func _volumes() -> Array:
	var out: Array = []
	var g := 0.04
	var w := door_w * 0.5 + 0.06
	var z0 := mouth - 1.6; var z1 := mouth + SILL_D + 0.3
	var y0 := sill_y - 0.08; var y1 := door_top + 0.06
	var dp: Array = [Plane(Vector3(1, 0, 0), w), Plane(Vector3(-1, 0, 0), w), Plane(Vector3(0, 0, 1), z1), Plane(Vector3(0, 0, -1), -z0),
		Plane(Vector3(0, 1, 0), y1), Plane(Vector3(0, -1, 0), -y0)]
	var chv: Variant = DOOR_CHAMFER.get(species, 0.0)   # round / oval / arched openings
	var chs: Array = chv if chv is Array else [chv, chv]
	for sy in [-1.0, 1.0]:
		var ch := float(chs[0 if sy < 0 else 1]) * minf(2.0 * w, y1 - y0)
		if ch <= 0.01: continue
		for sx in [-1.0, 1.0]:
			var nn := Vector3(sx, sy, 0).normalized()
			var corner := Vector3(sx * w, y1 if sy > 0 else y0, 0)
			dp.append(Plane(nn, nn.dot(corner - Vector3(sx * ch, 0, 0))))
	out.append([dp, AABB(Vector3(-w, y0, z0), Vector3(2 * w, y1 - y0, z1 - z0))])
	for P in polys:
		if not P.walls: continue
		var pts: PackedVector2Array = P.pts
		var planes: Array = []
		var bb := AABB()
		for k in pts.size():
			var a := pts[k]; var b := pts[(k + 1) % pts.size()]
			var nn := Vector3(b.y - a.y, 0, a.x - b.x).normalized()   # outward
			planes.append(Plane(nn, nn.dot(Vector3(a.x, 0, a.y)) + g))
		var fl: Vector2 = P.floor; var ce: Vector2 = P.ceil
		var nf := Vector3(0, -1, fl.y); var L := nf.length()
		planes.append(Plane(nf / L, -fl.x / L + g))
		var nc := Vector3(0, 1, -ce.y); L = nc.length()
		planes.append(Plane(nc / L, ce.x / L + g))
		for q in pts:
			for y in [_lin(fl, q.y) - g, _lin(ce, q.y) + g]:
				var v := Vector3(q.x, y, q.y)
				bb = AABB(v, Vector3.ZERO) if bb.size == Vector3.ZERO and bb.position == Vector3.ZERO else bb.expand(v)
		out.append([planes, bb.grow(g)])
	return out

## A polygon (corners [local position, weights over its source triangle]) minus every volume: the pieces left outside.
func _subtract(poly: Array) -> Array:
	var pieces: Array = [poly]
	for vol in _vols:
		var bb: AABB = vol[1]
		var next: Array = []
		for pc in pieces:
			var lo := Vector3(INF, INF, INF); var hi := -lo
			for q in pc: lo = lo.min(q[0]); hi = hi.max(q[0])
			if not bb.intersects(AABB(lo, hi - lo)):
				next.append(pc); continue
			var rem: Array = pc
			for pl: Plane in vol[0]:
				var sp := _split(rem, pl)
				if sp[1].size() >= 3: next.append(sp[1])
				rem = sp[0]
				if rem.size() < 3: break
		pieces = next
	return pieces

## Split a convex polygon by a plane: [inside part (distance <= 0), outside part].
static func _split(poly: Array, pl: Plane) -> Array:
	var ins: Array = []; var outs: Array = []
	var n := poly.size()
	for i in n:
		var p = poly[i]; var q = poly[(i + 1) % n]
		var dp := pl.distance_to(p[0]); var dq := pl.distance_to(q[0])
		if dp <= 0: ins.append(p)
		if dp >= 0: outs.append(p)
		if (dp < 0 and dq > 0) or (dp > 0 and dq < 0):
			var t := dp / (dp - dq)
			var m := [(p[0] as Vector3).lerp(q[0], t), (p[1] as Vector3).lerp(q[1], t)]
			ins.append(m); outs.append(m)
	return [ins, outs]

var _box := AABB()

static func _inset(pts: PackedVector2Array, d: float) -> PackedVector2Array:
	var lo := Vector2(INF, INF); var hi := Vector2(-INF, -INF)
	for q in pts: lo = lo.min(q); hi = hi.max(q)
	return _rect(lo.x + d, lo.y + d, hi.x - d, hi.y - d)

static func _grow(pts: PackedVector2Array, d: float) -> PackedVector2Array:
	var ctr := Vector2.ZERO
	for q in pts: ctr += q
	ctr /= pts.size()
	var out := PackedVector2Array()
	for q in pts: out.append(q + (q - ctr).normalized() * d)
	return out

# ---------------------------------------------------------------- geometry
var _st_floor: SurfaceTool
var _st_wall: SurfaceTool
var _st_ceil: SurfaceTool
var _st_shell: SurfaceTool
var _st_ramp: SurfaceTool
var _st_strip: SurfaceTool
const SEEN := 45.0           # the room's model is not drawn from farther off than this

func _build() -> void:
	_st_floor = SurfaceTool.new(); _st_wall = SurfaceTool.new(); _st_ceil = SurfaceTool.new(); _st_shell = SurfaceTool.new(); _st_ramp = SurfaceTool.new(); _st_strip = SurfaceTool.new()
	for st in [_st_floor, _st_wall, _st_ceil, _st_shell, _st_ramp, _st_strip]: st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for P in polys:
		if (P.name == "ramp" or P.name == "lip") and not ramp_drawn: continue
		if P.get("shell", false): _egg_shell(P); continue
		if P.name == "ramp" or P.name == "lip": _ramp(P); continue
		_floor_ceil(P)
		if P.walls: _walls(P)
	var pal: Array = PALETTE.get(species, PALETTE.grey)
	_shell_m = _hull_skin_m()
	var mesh := ArrayMesh.new()
	var mats := [ChamberKit.mat(species, "C_floor"), ChamberKit.mat(species, "C_wall"), ChamberKit.mat(species, "C_wall"), _shell_m, ramp_mat(species), ChamberKit.mat(species, "glow_a")]
	var sts := [_st_floor, _st_wall, _st_ceil, _st_shell, _st_ramp, _st_strip]
	for i in sts.size():
		if i < 3: sts[i].generate_tangents()
		var had := mesh.get_surface_count()
		sts[i].commit(mesh)
		if mesh.get_surface_count() > had: mesh.surface_set_material(had, mats[i])
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED   # keeps the sun out of the room
	mi.layers = ChamberKit.LAYER
	add_child(mi)
	room_mesh = mi
	# everything else in the room comes ready-made and lit
	var rm := MeshInstance3D.new()
	rm.mesh = ChamberKit.fetch(species)
	rm.position = Vector3(0, floor_y, z_room)
	rm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rm.layers = ChamberKit.LAYER
	rm.visibility_range_end = SEEN
	add_child(rm)
	props = Node3D.new()
	add_child(props)
	# a dim light in the room (no shadows; the species' look adds its own glow)
	room_light = OmniLight3D.new()
	room_light.light_color = pal[2]
	room_light.light_energy = 1.6
	var Rm: Dictionary = ROOM.get(species, ROOM.grey)
	var depth: float = Rm.get("d", Rm.get("r", 2.0) * (1.73 if Rm.shape == "hex" else 2.0))
	room_light.omni_range = maxf(3.5, depth * 0.9)
	room_light.position = Vector3(0, ceil_y - 0.35, z_room + depth * 0.5)
	room_light.shadow_enabled = false
	room_light.light_cull_mask = ~ChamberKit.LAYER   # for the bodies in the room: its own light is in the model
	add_child(room_light)
	# occupants wait in the back half of the room, spread across it
	spots.clear()
	for i in 6:
		var x := (-1.0 if i % 2 else 1.0) * (0.45 + 0.55 * (i >> 1))
		var zq := z_room + depth * (0.62 - 0.12 * (i >> 1))
		var v := _inset_clamp(_room_poly().pts, Vector2(x, zq), 0.5)
		spots.append(to_w(v.x, floor_y, v.y))
	# the tech: on a low plinth against the back wall, unless the species' look puts it somewhere else
	var back := _back_z(_room_poly().pts)
	tech_p = to_w(0, floor_y + 0.95, back - 0.55)
	tech_yaw = atan2(-transform.basis.z.x, -transform.basis.z.z)

## The outside of the passage and room, where a part of it stands out of a thin or rounded hull: the hull's own
## plating (the material on the most of its surface), so it reads as part of the wreck instead of a dark box.
func _hull_skin_m() -> BaseMaterial3D:
	var best: Material = null; var most := -1
	for mi in craft.hull_meshes:
		var m: Mesh = (mi as MeshInstance3D).mesh
		if m == null: continue
		for i in m.get_surface_count():
			var n: int = m.surface_get_array_len(i)
			var mat: Material = (mi as MeshInstance3D).get_active_material(i)
			if n > most and mat is BaseMaterial3D: most = n; best = mat
	if best == null: return two_sided(Mk.metal(Color(0.13, 0.13, 0.14), 0.8, 0.25))
	var d := (best as BaseMaterial3D).duplicate() as BaseMaterial3D
	d.cull_mode = BaseMaterial3D.CULL_DISABLED
	d.uv1_triplanar = true; d.uv1_world_triplanar = false; d.uv1_scale = Vector3.ONE * 0.25
	return d

## The species' look (chamber_<species>.gd), or a plain plinth for the tech without one.
func _dress() -> void:
	var path := "res://scripts/chamber_%s.gd" % species
	if ResourceLoader.exists(path): load(path).dress(self)
	else: _plinth(Vector3(0, floor_y, back_z() - 0.55))
	for i in spots.size():   # clear of the look's props
		var q := push(spots[i], 0.45)
		spots[i] = Vector3(q.x, spots[i].y, q.z)

## A copy of a material drawn from both sides (the room is seen from inside and its shell from outside).
static func two_sided(m: BaseMaterial3D) -> BaseMaterial3D:
	var d := m.duplicate() as BaseMaterial3D
	d.cull_mode = BaseMaterial3D.CULL_DISABLED
	return d

## A lamp for the bodies in the room; the room's own surfaces carry their light already.
func lamp(l: OmniLight3D, col: Color, energy: float, reach: float, at: Vector3) -> void:
	l.light_color = col; l.light_energy = energy; l.omni_range = reach; l.position = at
	l.shadow_enabled = false
	l.light_cull_mask = ~ChamberKit.LAYER
	if l.get_parent() == null: props.add_child(l)

## The room's outline (local x, z), back wall depth, and the walled outlines' floor height: for a look to lay out by.
func room_pts() -> PackedVector2Array:
	return _room_poly().pts

func back_z() -> float:
	return _back_z(_room_poly().pts)

func _room_poly() -> Dictionary:
	for P in polys:
		if P.name == "room": return P
	return polys[-1]

static func _back_z(pts: PackedVector2Array) -> float:
	var z := -INF
	for q in pts:
		if absf(q.x) < 0.8: z = maxf(z, q.y)
	if z == -INF:
		for q in pts: z = maxf(z, q.y)
	return z

## A plain plinth for the tech (local position on the floor).
func _plinth(at: Vector3) -> void:
	var pal: Array = PALETTE.get(species, PALETTE.grey)
	Mk.box(props, Vector3(0.9, 0.9, 0.6), Mk.metal(pal[0] * 0.6, 0.5, 0.8), at + Vector3(0, 0.45, 0))
	Mk.box(props, Vector3(0.8, 0.03, 0.5), Mk.emissive(pal[2], 1.5), at + Vector3(0, 0.91, 0))

## One triangle facing `want` (Godot's front faces wind clockwise; the materials are two-sided, which flips the normal
## of a back face, so the winding has to agree with the side meant to be lit). Normal set flat.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, want: Vector3, ua: Vector2, ub: Vector2, uc: Vector2) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-12: return
	n = n.normalized()
	if n.dot(want) < 0:
		var t := b; b = c; c = t
		var tu := ub; ub = uc; uc = tu
		n = -n
	for v in [[a, ua], [b, ub], [c, uc]]:
		st.set_normal(n); st.set_uv(v[1]); st.add_vertex(v[0])

func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, want: Vector3, uva := Vector2.ZERO, uvb := Vector2.ONE) -> void:
	_tri(st, a, b, c, want, uva, Vector2(uvb.x, uva.y), uvb)
	_tri(st, a, c, d, want, uva, uvb, Vector2(uva.x, uvb.y))

const TILE := 2.4            # metres a wall or floor tile covers (tools/chamber_tiles.py)

## The passage's floor and ceiling are laid here; the rooms' own are in the model, and only their outsides are laid.
func _floor_ceil(P: Dictionary) -> void:
	var pts: PackedVector2Array = P.pts
	var passage: bool = P.name == "sill" or P.name == "stairs"
	for i in range(1, pts.size() - 1):
		var tri := [pts[0], pts[i], pts[i + 1]]
		var fl: Array[Vector3] = []; var ce: Array[Vector3] = []
		var uv: Array[Vector2] = []
		for q: Vector2 in tri:
			fl.append(Vector3(q.x, _lin(P.floor, q.y), q.y))
			ce.append(Vector3(q.x, _lin(P.ceil, q.y), q.y))
			uv.append(q / TILE)
		var dn := Vector3(0, 0.04, 0)
		_tri(_st_shell, fl[0] - dn, fl[1] - dn, fl[2] - dn, Vector3.DOWN, uv[0], uv[1], uv[2])
		_tri(_st_shell, ce[0] + dn, ce[1] + dn, ce[2] + dn, Vector3.UP, uv[0], uv[1], uv[2])
	if not passage: return
	var z0 := pts[0].y; var z1 := z0; var w := 0.0
	for q in pts: z0 = minf(z0, q.y); z1 = maxf(z1, q.y); w = maxf(w, q.x)
	var lit: float = ChamberKit.LOOK[species].strip
	var n := maxi(1, ceili((z1 - z0) / 0.5))
	for k in n:
		var za := lerpf(z0, z1, float(k) / n); var zb := lerpf(z0, z1, float(k + 1) / n)
		for j in 6:   # darker in the middle: the light runs along the foot of the walls
			var xa := lerpf(-w, w, j / 6.0); var xb := lerpf(-w, w, (j + 1) / 6.0)
			for up in [true, false]:
				var S: Vector2 = P.floor if up else P.ceil
				var st: SurfaceTool = _st_floor if up else _st_ceil
				var c: Array = []
				for q in [Vector2(xa, za), Vector2(xb, za), Vector2(xb, zb), Vector2(xa, zb)]:
					var e: float = absf(q.x) / w
					c.append([Vector3(q.x, _lin(S, q.y), q.y), q / TILE, (0.20 + lit * e * e if up else 0.13 + 0.05 * e)])
				_lit_quad(st, c, Vector3.UP if up else Vector3.DOWN, up)
	# the strips: a thin line of the ship's own light along the foot of each wall
	for sx in [-1.0, 1.0]:
		var x: float = sx * (w - 0.012)
		var y := 0.10
		_quad(_st_strip, Vector3(x, _lin(P.floor, z0) + y, z0), Vector3(x, _lin(P.floor, z1) + y, z1), Vector3(x, _lin(P.floor, z1) + y + 0.022, z1), Vector3(x, _lin(P.floor, z0) + y + 0.022, z0), Vector3(-sx, 0, 0))

## A quad of the lit inside, corners as [place, uv, strength of the light], in the room's own paint.
func _lit_quad(st: SurfaceTool, c: Array, want: Vector3, is_floor := false) -> void:
	var n: Vector3 = (c[1][0] - c[0][0]).cross(c[2][0] - c[0][0]).normalized()
	if n.dot(want) < 0.0: n = -n
	var paint: Color = ChamberKit.LOOK[species]["floor" if is_floor else "wall"]
	var b: float = 0.55 if species == "insectoid" else 0.0   # the violet of its tubes gets everywhere
	for f in [[0, 1, 2], [0, 2, 3]]:
		var t := [c[f[0]], c[f[1]], c[f[2]]]
		if ((t[2][0] - t[0][0]) as Vector3).cross(t[1][0] - t[0][0]).dot(want) < 0.0: t = [t[0], t[2], t[1]]
		for v in t:
			st.set_normal(n); st.set_uv(v[1]); st.set_uv2(Vector2(v[2] * (1.0 - b), v[2] * b)); st.set_color(paint); st.add_vertex(v[0])

## The boarding ramp outside: a plate with a thickness, turned-up edges and cross treads, in daylight.
func _ramp(P: Dictionary) -> void:
	var pts: PackedVector2Array = P.pts
	var z0 := pts[0].y; var z1 := z0; var w := 0.0
	for q in pts: z0 = minf(z0, q.y); z1 = maxf(z1, q.y); w = maxf(w, q.x)
	var y := func(z: float) -> float: return _lin(P.floor, z)
	var bar := func(xa: float, xb: float, za: float, zb: float, lo: float, hi: float) -> void:   # a box that follows the slope
		var v := []
		for q in [[xa, za], [xb, za], [xb, zb], [xa, zb]]:
			for h in [lo, hi]: v.append(Vector3(q[0], y.call(q[1]) + h, q[1]))
		var U := func(a: Vector3) -> Vector2: return Vector2(a.x, a.z) / 0.7
		for f in [[1, 3, 5, 7, Vector3.UP], [0, 2, 3, 1, Vector3.FORWARD], [4, 6, 7, 5, Vector3.BACK], [0, 6, 7, 1, Vector3.LEFT], [2, 4, 5, 3, Vector3.RIGHT]]:
			var a: Vector3 = v[f[0]]; var b: Vector3 = v[f[1]]; var c: Vector3 = v[f[2]]; var d: Vector3 = v[f[3]]
			var e := Vector2(0, 0.04) if f[4] != Vector3.UP else Vector2.ZERO
			_tri(_st_ramp, a, b, c, f[4], U.call(a), U.call(b), U.call(c) + e); _tri(_st_ramp, a, c, d, f[4], U.call(a), U.call(c) + e, U.call(d) + e)
	bar.call(-w, w, z0, z1, -0.07, 0.0)
	for sx in [-1.0, 1.0]: bar.call(minf(sx * w, sx * (w - 0.05)), maxf(sx * w, sx * (w - 0.05)), z0, z1, 0.0, 0.035)
	var n := int((z1 - z0) / 0.24)
	for k in n: bar.call(-w + 0.10, w - 0.10, z0 + (k + 0.4) * 0.24, z0 + (k + 0.4) * 0.24 + 0.05, 0.0, 0.014)

static func ramp_mat(sp: String) -> StandardMaterial3D:
	var m := Surf.mat("steel").duplicate() as StandardMaterial3D
	m.vertex_color_use_as_albedo = false
	m.normal_enabled = false
	m.albedo_color = Color(ChamberKit.LOOK[sp].wall).darkened(0.15) * Surf.grey(1.0 / Surf.MEAN)
	m.metallic = 0.5
	return m

## The outside of the egg vestibule: an ellipsoid open where it meets the room, flattened at the floor.
func _egg_shell(P: Dictionary) -> void:
	var fl: float = _lin(P.floor, 0.0)
	var zb := _back_z(_room_poly().pts)
	var c := Vector3(0, fl + EGG.cy, zb + EGG.cz)
	var t0 := acos(EGG.cz / EGG.rz) + 0.02   # the opening at the room's back wall
	var nt := 16; var nf := 48   # fine enough that its flats stay outside the model's shell
	var pt := func(t: float, f: float) -> Vector3:
		var v := Vector3(sin(t) * cos(f) * EGG.rx, sin(t) * sin(f) * EGG.ry, -cos(t) * EGG.rz)
		var w: Vector3 = c + v
		w.y = maxf(w.y, fl)
		return w
	for i in nt:
		var ta := t0 + (PI - t0) * i / nt; var tb := t0 + (PI - t0) * (i + 1) / nt
		for j in nf:
			var fa := TAU * j / nf; var fb := TAU * (j + 1) / nf
			var a: Vector3 = pt.call(ta, fa); var b: Vector3 = pt.call(tb, fa); var cc: Vector3 = pt.call(tb, fb); var d: Vector3 = pt.call(ta, fb)
			if a.y <= fl + 0.001 and b.y <= fl + 0.001 and cc.y <= fl + 0.001 and d.y <= fl + 0.001: continue
			var nin := (c - (a + cc) * 0.5).normalized()
			var uva := Vector2(float(j) / nf * 6.0, float(i) / nt * 3.0); var uvb := Vector2(float(j + 1) / nf * 6.0, float(i + 1) / nt * 3.0)
			var o := 0.06
			_quad(_st_shell, a - nin * o, b - nin * o, cc - nin * o, d - nin * o, -nin, uva, uvb)

## Walls round an outline, left open where a bridge crosses its edge; over an opening lower than this outline's
## ceiling a lintel fills the gap.
func _walls(P: Dictionary) -> void:
	var pts: PackedVector2Array = P.pts
	var run := 0.0
	for i in pts.size():
		var a := pts[i]; var b := pts[(i + 1) % pts.size()]
		var L := a.distance_to(b)
		var cuts: Array = []   # [t0, t1, top]
		for B in bridges:
			var iv := _clip(a, b, _inset(B.pts, 0.02))
			if iv.y - iv.x > 1e-4:
				# only a bridge that actually leads somewhere off this edge opens it
				cuts.append([iv.x, iv.y, float(B.top)])
		cuts.sort_custom(func(u, v): return u[0] < v[0])
		var t := 0.0
		for c in cuts:
			if c[0] > t: _wall_span(P, a, b, t, c[0], run + t * L, -INF)
			_wall_span(P, a, b, c[0], c[1], run + c[0] * L, c[2])
			t = maxf(t, c[1])
		if t < 1.0: _wall_span(P, a, b, t, 1.0, run + t * L, -INF)
		run += L

## One stretch of wall from t0 to t1 along edge a-b; with from_y set, only above that height (a lintel).
func _wall_span(P: Dictionary, a: Vector2, b: Vector2, t0: float, t1: float, u0: float, from_y: float) -> void:
	var p0 := a.lerp(b, t0); var p1 := a.lerp(b, t1)
	var f0 := _lin(P.floor, p0.y); var f1 := _lin(P.floor, p1.y)
	var c0 := _lin(P.ceil, p0.y); var c1 := _lin(P.ceil, p1.y)
	if from_y > -INF:
		if from_y >= minf(c0, c1) - 0.01: return
		f0 = from_y; f1 = from_y
	var A := Vector3(p0.x, f0, p0.y); var B := Vector3(p1.x, f1, p1.y)
	var C := Vector3(p1.x, c1, p1.y); var D := Vector3(p0.x, c0, p0.y)
	var u1 := u0 + p0.distance_to(p1)
	# inside face looks into the outline (counter-clockwise outline: inward is to the left of a->b)
	var o := Vector2(b.y - a.y, a.x - b.x).normalized()   # outward
	var oo := Vector3(o.x, 0, o.y)
	if P.name == "sill" or P.name == "stairs" or (P.name == "room" and absf(a.y - b.y) < 0.01 and absf(a.y - z_room) < 0.01):   # the rest is in the model
		var nx := maxi(1, ceili(p0.distance_to(p1) / 0.5))
		var ny := maxi(1, ceili((c0 - f0) / 0.4))
		var lit: float = ChamberKit.LOOK[species].strip
		var low := floor_y if P.name == "room" else -INF
		for i in nx:
			for k in ny:
				var q: Array = []
				for g in [[i, k], [i + 1, k], [i + 1, k + 1], [i, k + 1]]:
					var s := float(g[0]) / nx; var h := float(g[1]) / ny
					var v := A.lerp(B, s).lerp(D.lerp(C, s), h)
					var up := v.y - (low if low > -INF else lerpf(f0, f1, s))
					var top := (ceil_y if P.name == "room" else lerpf(c0, c1, s)) - v.y
					q.append([v, Vector2(lerpf(u0, u1, s), -up) / TILE, float(ChamberKit.LOOK[species].front if P.name == "room" else 0.24) + lit * exp(-up * 2.6) + (lit * exp(-top * 1.2) if P.name == "room" else 0.0)])
				_lit_quad(_st_wall, q, -oo)
	if P.name == "room" and species == "nordic" and maxf(a.y, b.y) > z_room + 1.0 and absf(a.y - b.y) < 0.01: return   # the egg opens here, wider than the way through
	_quad(_st_shell, A + oo * 0.04, B + oo * 0.04, C + oo * 0.04, D + oo * 0.04, oo, Vector2(u0, f0), Vector2(u1, c0))

## The part [t0, t1] of segment a-b inside convex outline pts (Cyrus-Beck); empty as Vector2(1, 0).
static func _clip(a: Vector2, b: Vector2, pts: PackedVector2Array) -> Vector2:
	var t0 := 0.0; var t1 := 1.0
	var d := b - a
	for i in pts.size():
		var p := pts[i]; var q := pts[(i + 1) % pts.size()]
		var e := q - p
		var n := Vector2(-e.y, e.x)   # inward (counter-clockwise)
		var num := (a - p).dot(n)
		var den := d.dot(n)
		if absf(den) < 1e-9:
			if num < -1e-6: return Vector2(1, 0)
			continue
		var t := -num / den
		if den > 0: t0 = maxf(t0, t)
		else: t1 = minf(t1, t)
		if t0 > t1: return Vector2(1, 0)
	return Vector2(t0, t1)
