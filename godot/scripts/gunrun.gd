class_name GunRun
extends RefCounted
## The teammate at the wheel while the player is on the .50: boards at the driver's door, drives out to a firing spot
## STANDOFF metres off the wreck's hull with a clear line to the hatch, and holds there for HOLD_T seconds; then
## brings the truck in alongside the hull and drives one slow lap round it LAP_GAP metres off the skin at LAP_V, and
## goes back out to a firing spot to hold again before the next lap.
## Whenever a hostile occupant shoots at or claws the gunner, the driver leaves the route and circles that alien
## CIRCLE_R metres out at CIRCLE_V, round its (eased) position as it moves, until it is dead, then picks the route
## back up where it left it. Speed is eased (never more than
## ACCEL m/s per second) and the wheel is steered toward a point LOOK metres ahead, so the gun platform stays smooth.

const STANDOFF := 50.0      # metres off the hull edge
const RUN_V := 7.0          # cruising to the firing spot
const NEAR_V := 3.0         # last stretch in
const ACCEL := 1.2          # m/s per second, up or down
const LOOK := 10.0          # steering look-ahead
const ARRIVE := 3.0         # metres: there
const CLEAR := 2.0          # metres kept from obstacles along the way
const REPEL := 3.2          # an obstacle this near and ahead pushes the wheel away
const THR_UP := 0.2         # throttle caps: about 1.4 m/s2 up, 1.8 m/s2 down
const THR_DN := 0.15
const HOLD_T := 20.0        # seconds at the firing spot before a lap
const LAP_GAP := 12.0       # metres off the hull on the lap
const LAP_V := 3.5          # m/s on the lap: slow enough to aim off the side
const LAP_STEP := 8.0       # degrees between the lap route's points
const CIRCLE_R := 22.0      # metres round an alien that attacked the gunner
const CIRCLE_V := 3.0       # m/s on that circle
const CIRCLE_EASE := 0.6    # how fast the circle's centre follows the alien (1/s)
const HULL_KEEP := 8.0      # the circle keeps this far off the hull
const SPEED_K := 1.08       # every target speed above, taken 8% faster with the player on the gun (Raybon, Dec 9)
const EXTRACT_V := 16.0     # m/s for the LZ once the tech is in hand and the hostiles are down: a fast run, not a crawl
const EXTRACT_ACC := 3.0    # m/s per second the target speed builds by on that run
const EXTRACT_THR := 0.4    # throttle cap on that run (about 2.8 m/s2)
const EXTRACT_STOP := 4.0   # metres from the LZ beacon: there

var v: Node3D               # the truck
var driver: Char
var state := "board"        # board | approach | hold | lap | circle | extract | stop
var spot := Vector3.INF
var tv := 0.0               # eased target speed
var t_state := 0.0
var lap_dir := 1.0          # +1 / -1: which way round
var lap_ang := 0.0          # radians covered on this lap
var lap_prev := 0.0
var laps := 0
var foe: Char = null        # the alien being circled
var foe_c := Vector3.INF    # the circle's centre, easing after it
var circ_dir := 1.0
var resume := ""            # hold | lap: what to go back to
var circles := 0

func _init(truck: Node3D) -> void:
	v = truck

func set_state(s: String) -> void:
	state = s; t_state = 0.0

## Distance from the wreck's centre to the outside of its hull along the flat direction d (footprint circles).
static func hull_edge(d: Vector3) -> float:
	var W: Vector3 = G.wreck.pos
	var e := 0.0
	for f in G.wreck_foot():
		var c := Vector2(float(f.x) - W.x, float(f.y) - W.z)
		var along := c.dot(Vector2(d.x, d.z))
		var off := absf(c.cross(Vector2(d.x, d.z)))
		var fr: float = f.z
		if off < fr: e = maxf(e, along + sqrt(fr * fr - off * off))
	var m = G.wreck.get("mask")
	if m and m.ready: e = maxf(e, m.edge(W, d))
	return maxf(e, 4.0)

## The firing spot: STANDOFF off the hull, preferring the hatch side (where the occupants come out), a short drive
## from the truck, open ground and a clear line from the gun to the hatch.
func pick_spot() -> Vector3:
	var W: Vector3 = G.wreck.pos
	var hn: Vector3 = G.craft.hatch_n if G.craft else Vector3.FORWARD
	var hp: Vector3 = G.craft.hatch_p if G.craft else W
	var best := Vector3.INF
	var bc := INF
	for i in 24:
		var a := TAU * i / 24.0
		var d := Vector3(cos(a), 0, sin(a))
		var p := W + d * (hull_edge(d) + STANDOFF)
		p.y = Core.height_at(p.x, p.z)
		var cost := p.distance_to(v.pos) + 40.0 * (1.0 - d.dot(Vector3(hn.x, 0, hn.z).normalized()))
		if absf(p.x) > Core.EDGE - 30 or absf(p.z) > Core.EDGE - 30: cost += 5000
		if not Core.terrain_los(p + Vector3(0, 2.6, 0), hp + Vector3(0, 0.8, 0)): cost += 1000
		if G.world:
			for c in G.world.colliders:
				if Vector2(c.x - p.x, c.z - p.z).length() < c.get("rad", 3.0) + 6.0: cost += 800; break
		if cost < bc: bc = cost; best = p
	return best

func go() -> void:
	spot = pick_spot()
	path = plan(v.pos, spot)
	set_state("approach")

## The tech is in hand and nothing hostile is left: drive the gunner to the LZ, fast, round the camp and the wreck.
func go_extract(to: Vector3) -> void:
	foe = null
	spot = Vector3(to.x, Core.height_at(to.x, to.z), to.z)
	path = plan(v.pos, spot)
	set_state("extract")

## A route from a to b round the camp's buildings, sandbags and walls and the wreck: A* over a CELL-metre grid on the
## box spanning both ends (plus a margin), with every cell within INFLATE of a collider (or 6 m of the hull) costly
## rather than closed, so a truck parked tight against a wall still finds its way out. Then pulled taut: a corner is
## dropped when the straight run past it stays on free cells.
const CELL := 2.5
const INFLATE := 3.4
var path: Array = []
var path_i := 0
var hk := PackedFloat32Array()   # A* open list: a binary heap of (estimate, cell)
var hv := PackedInt32Array()

func plan(a: Vector3, b: Vector3) -> Array:
	var lo := Vector2(minf(a.x, b.x), minf(a.z, b.z)) - Vector2(40, 40)
	var hi := Vector2(maxf(a.x, b.x), maxf(a.z, b.z)) + Vector2(40, 40)
	var nx := int(ceil((hi.x - lo.x) / CELL)) + 1
	var nz := int(ceil((hi.y - lo.y) / CELL)) + 1
	var bad := PackedByteArray(); bad.resize(nx * nz)
	var cols: Array = G.world.colliders if G.world else []
	for col in cols:
		if col.get("dead", false) or float(col.get("y1", 9.0)) - Core.height_at(col.x, col.z) < 0.4: continue
		var r: float = float(col.rad) + INFLATE
		if col.x + r < lo.x or col.x - r > hi.x or col.z + r < lo.y or col.z - r > hi.y: continue
		for ix in range(maxi(0, int((col.x - r - lo.x) / CELL)), mini(nx, int((col.x + r - lo.x) / CELL) + 2)):
			for iz in range(maxi(0, int((col.z - r - lo.y) / CELL)), mini(nz, int((col.z + r - lo.y) / CELL) + 2)):
				var q := Vector2(lo.x + ix * CELL, lo.y + iz * CELL)
				if _box_closest(col, q).distance_to(q) < INFLATE: bad[ix * nz + iz] = 1
	if G.wreck.has("pos"):
		for f in G.wreck_foot():
			var fr: float = float(f.z) + 6.0
			for ix in range(maxi(0, int((f.x - fr - lo.x) / CELL)), mini(nx, int((f.x + fr - lo.x) / CELL) + 2)):
				for iz in range(maxi(0, int((f.y - fr - lo.y) / CELL)), mini(nz, int((f.y + fr - lo.y) / CELL) + 2)):
					if Vector2(lo.x + ix * CELL, lo.y + iz * CELL).distance_to(Vector2(f.x, f.y)) < fr: bad[ix * nz + iz] = 1
	var cell := func(p: Vector3) -> Vector2i: return Vector2i(clampi(roundi((p.x - lo.x) / CELL), 0, nx - 1), clampi(roundi((p.z - lo.y) / CELL), 0, nz - 1))
	var s: Vector2i = cell.call(a)
	var g: Vector2i = cell.call(b)
	var cost := PackedFloat32Array(); cost.resize(nx * nz); cost.fill(INF)
	var from := PackedInt32Array(); from.resize(nx * nz); from.fill(-1)
	hk = PackedFloat32Array(); hv = PackedInt32Array()
	_push(0.0, s.x * nz + s.y)
	cost[s.x * nz + s.y] = 0.0
	var gi := g.x * nz + g.y
	var done := PackedByteArray(); done.resize(nx * nz)
	while hk.size() > 0:
		var cur: int = _pop()
		if done[cur]: continue
		done[cur] = 1
		if cur == gi: break
		var cx := cur / nz
		var cz := cur % nz
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				if dx == 0 and dz == 0: continue
				var x: int = cx + dx
				var z: int = cz + dz
				if x < 0 or z < 0 or x >= nx or z >= nz: continue
				var ni := x * nz + z
				var c2: float = cost[cur] + (1.414 if dx != 0 and dz != 0 else 1.0) * (60.0 if bad[ni] else 1.0)
				if c2 < cost[ni]:
					cost[ni] = c2; from[ni] = cur
					_push(c2 + Vector2(x - g.x, z - g.y).length(), ni)
	var pts: Array = []
	var at := gi
	if from[gi] == -1 and gi != s.x * nz + s.y: return [b]
	while at != -1:
		pts.push_front(Vector2(lo.x + (at / nz) * CELL, lo.y + (at % nz) * CELL))
		at = from[at]
	# pull taut
	var out: Array = [Vector2(a.x, a.z)]
	var k := 0
	while k < pts.size() - 1:
		var j := pts.size() - 1
		while j > k + 1 and not _free_run(out[-1], pts[j], bad, lo, nx, nz): j -= 1
		out.append(pts[j]); k = j
	out[-1] = Vector2(b.x, b.z)
	var res: Array = []
	for p in out: res.append(Vector3(p.x, 0, p.y))
	path_i = 0
	return res

func _push(k: float, val: int) -> void:
	hk.append(k); hv.append(val)
	var i := hk.size() - 1
	while i > 0:
		var p := (i - 1) / 2
		if hk[p] <= hk[i]: break
		var tk := hk[p]; hk[p] = hk[i]; hk[i] = tk
		var tv_ := hv[p]; hv[p] = hv[i]; hv[i] = tv_
		i = p

func _pop() -> int:
	var top_v := hv[0]
	var n := hk.size() - 1
	hk[0] = hk[n]; hv[0] = hv[n]
	hk.resize(n); hv.resize(n)
	var i := 0
	while true:
		var l := i * 2 + 1
		var r := l + 1
		var m := i
		if l < n and hk[l] < hk[m]: m = l
		if r < n and hk[r] < hk[m]: m = r
		if m == i: break
		var tk := hk[m]; hk[m] = hk[i]; hk[i] = tk
		var tv_ := hv[m]; hv[m] = hv[i]; hv[i] = tv_
		i = m
	return top_v

func _free_run(p: Vector2, q: Vector2, bad: PackedByteArray, lo: Vector2, nx: int, nz: int) -> bool:
	var n := int(p.distance_to(q) / (CELL * 0.5)) + 1
	for i in n + 1:
		var r := p.lerp(q, float(i) / n)
		var ix := clampi(roundi((r.x - lo.x) / CELL), 0, nx - 1)
		var iz := clampi(roundi((r.y - lo.y) / CELL), 0, nz - 1)
		if bad[ix * nz + iz] and p.distance_to(r) > CELL * 1.5: return false
	return true

## The aim point LOOK metres on along the planned path from the truck's nearest point on it.
func _follow() -> Vector3:
	if path.size() < 2: return path[0] if path.size() == 1 else spot
	var p2 := Vector2(v.pos.x, v.pos.z)
	# nearest segment at or after the last one reached
	var best := path_i
	var bd := INF
	for i in range(path_i, mini(path_i + 4, path.size() - 1)):
		var q := Geometry2D.get_closest_point_to_segment(p2, Vector2(path[i].x, path[i].z), Vector2(path[i + 1].x, path[i + 1].z))
		var d := q.distance_to(p2)
		if d < bd: bd = d; best = i
	path_i = best
	var a := Vector2(path[best].x, path[best].z)
	var b := Vector2(path[best + 1].x, path[best + 1].z)
	var q0 := Geometry2D.get_closest_point_to_segment(p2, a, b)
	var left := LOOK
	var cur := q0
	var i := best + 1
	while i < path.size():
		var nxt := Vector2(path[i].x, path[i].z)
		var L := cur.distance_to(nxt)
		if L >= left: var r := cur + (nxt - cur) / L * left; return Vector3(r.x, 0, r.y)
		left -= L; cur = nxt; i += 1
	return Vector3(cur.x, 0, cur.y)

## Throttle and steering for this frame (vehicle.tick).
func steer(dt: float) -> Vector2:
	t_state += dt
	_dt = dt
	var want_v := 0.0
	var aim := Vector3.INF
	match state:
		"approach":
			var d := Vector2(spot.x - v.pos.x, spot.z - v.pos.z).length()
			if d < ARRIVE or (d < 8.0 and v.speed < 0.3 and t_state > 4.0):
				set_state("hold")
			else:
				# ease off to a crawl for the last stretch, then to a stop on the spot
				want_v = clampf(d * 0.25, 1.0, RUN_V) if d > 14.0 else clampf(d * 0.25, 0.6, NEAR_V)
				aim = _around(_follow())
		"hold":
			if t_state > HOLD_T and G.wreck.has("pos"): start_lap()
		"extract":
			var d := Vector2(spot.x - v.pos.x, spot.z - v.pos.z).length()
			if d > EXTRACT_STOP:
				# flat out on the open stretch, easing down over the last 60 m to stop on the beacon
				want_v = clampf(d * 0.25, 1.0, EXTRACT_V) if d > 12.0 else clampf(d * 0.3, 0.6, NEAR_V)
				aim = _around(_follow())
		"circle":
			if not foe_alive():
				_end_circle()
			else:
				foe_c = foe_c.lerp(Vector3(foe.pos.x, 0, foe.pos.z), 1.0 - exp(-dt * CIRCLE_EASE))
				var rel := Vector3(v.pos.x - foe_c.x, 0, v.pos.z - foe_c.z)
				var rn := rel.length()
				var ang := atan2(rel.z, rel.x)
				# a point LOOK metres on round the circle, the radius closing on CIRCLE_R as it goes
				var a2 := ang + circ_dir * LOOK / maxf(rn, CIRCLE_R)
				var r2 := lerpf(rn, CIRCLE_R, 0.5) if rn < CIRCLE_R * 2.5 else CIRCLE_R
				var c := foe_c + Vector3(cos(a2), 0, sin(a2)) * r2
				if rn > CIRCLE_R * 2.5: c = foe_c + rel / rn * CIRCLE_R   # far off: head for the near side first
				# (a swarm drone outruns the truck and stays on it: the gun depresses far enough to reach it there)
				want_v = CIRCLE_V if rn < CIRCLE_R * 1.6 else 5.0
				aim = _around(_off_hull(c))
		"lap":
			var W: Vector3 = G.wreck.pos
			var a := atan2(v.pos.z - W.z, v.pos.x - W.x)
			lap_ang += Core.ang_diff(a, lap_prev) * lap_dir
			lap_prev = a
			if lap_ang >= TAU:
				laps += 1
				spot = pick_spot()
				path = plan(v.pos, spot)
				set_state("approach")
			else:
				want_v = LAP_V
				aim = _around(_follow())
	tv = move_toward(tv, want_v * SPEED_K, (EXTRACT_ACC if state == "extract" else ACCEL) * SPEED_K * dt)
	return _drive_to(aim, tv)

## In alongside the hull and once round it: the route is a ring LAP_GAP off the skin (hull_edge per bearing, smoothed
## so a long hull gives a rounded oval, kept clear of buildings), entered on a gentle slant from where the truck is,
## the way round that needs the least turning from its heading.
func start_lap() -> void:
	var W: Vector3 = G.wreck.pos
	var a0 := atan2(v.pos.z - W.z, v.pos.x - W.x)
	var tang := Vector3(-sin(a0), 0, cos(a0))   # increasing angle
	lap_dir = 1.0 if Core.fwd_of(v.yaw).dot(tang) >= 0.0 else -1.0
	var n := int(360.0 / LAP_STEP)
	var radii: Array = []
	for i in n:
		var a := a0 + deg_to_rad(LAP_STEP) * i * lap_dir
		radii.append(hull_edge(Vector3(cos(a), 0, sin(a))) + LAP_GAP)
	var sm: Array = []
	for i in n:
		sm.append((radii[(i - 1 + n) % n] + 2.0 * radii[i] + radii[(i + 1) % n]) * 0.25)
	path = [v.pos]
	# from the firing spot, slant in over the first 50 degrees; go 400 degrees so the look-ahead never runs out
	for k in range(1, int(400.0 / LAP_STEP) + 1):
		var a := a0 + deg_to_rad(LAP_STEP) * k * lap_dir
		var r: float = sm[k % n]
		var r0 := Vector2(v.pos.x - W.x, v.pos.z - W.z).length()
		var blend := clampf(k * LAP_STEP / 50.0, 0.0, 1.0)
		r = lerpf(r0, r, blend * blend * (3.0 - 2.0 * blend))
		var p := W + Vector3(cos(a), 0, sin(a)) * r
		path.append(_clear_of_buildings(p, W))
	path_i = 0
	lap_ang = 0.0
	lap_prev = a0
	set_state("lap")
	if G.mission: G.radio(driver.role if driver else "lead", "Taking us around the hull. Nice and slow.", {"pri": 2})

func foe_alive() -> bool:
	return foe != null and is_instance_valid(foe) and not foe.dead and not foe.captured and not foe.hidden \
		and foe.beh != "gone" and foe.hostile

## An occupant went for the gunner: circle it, unless the truck is already circling a live one.
func attacked_by(a: Char) -> void:
	if a == null or a.dead or not a.hostile: return
	if state in ["board", "stop", "extract"] or not G.wreck.has("pos"): return   # on the way out, keep going
	if state == "circle" and foe_alive(): return
	if state != "circle": resume = "lap" if state == "lap" else "hold"
	foe = a
	foe_c = Vector3(a.pos.x, 0, a.pos.z)
	var rel := Vector3(v.pos.x - a.pos.x, 0, v.pos.z - a.pos.z)
	var tang := Vector3(-rel.z, 0, rel.x)   # increasing angle round it
	circ_dir = 1.0 if Core.fwd_of(v.yaw).dot(tang) >= 0.0 else -1.0
	circles += 1
	set_state("circle")
	if G.mission: G.radio(driver.role if driver else "lead", "It is on us! Circling it. Light it up, Six!", {"pri": 3})

func _end_circle() -> void:
	foe = null
	if G.mission: G.radio(driver.role if driver else "lead", "Target down. Back on the route.", {"pri": 2})
	if resume == "lap":
		start_lap()
	else:
		spot = pick_spot()
		path = plan(v.pos, spot)
		set_state("approach")

## A circle point too near the hull moves straight out from the wreck.
func _off_hull(p: Vector3) -> Vector3:
	var W: Vector3 = G.wreck.pos
	var d := Vector3(p.x - W.x, 0, p.z - W.z)
	var keep := hull_edge(d.normalized()) + HULL_KEEP
	if d.length() < keep: return W + d.normalized() * keep
	return p

## A lap point inside a building's clearance moves straight out from the wreck until it is clear.
func _clear_of_buildings(p: Vector3, W: Vector3) -> Vector3:
	if G.world == null: return p
	var out := Vector3(p.x - W.x, 0, p.z - W.z).normalized()
	for it in 12:
		var hit := false
		for col in G.world.colliders:
			if col.get("dead", false) or float(col.get("y1", 9.0)) - Core.height_at(col.x, col.z) < 0.4: continue
			if Vector2(col.x - p.x, col.z - p.z).length() > float(col.rad) + INFLATE: continue
			if _box_closest(col, Vector2(p.x, p.z)).distance_to(Vector2(p.x, p.z)) < INFLATE: hit = true; break
		if not hit: break
		p += out * 2.0
	return p

## Bend the aim point round buildings, sandbags and parked kit (world colliders, oriented boxes) that sit across the
## way to it: sample the line, and push the point off the side of any box a sample comes within CLEAR of.
func _around(c: Vector3) -> Vector3:
	if G.world == null: return c
	var a2 := Vector2(v.pos.x, v.pos.z)
	var b2 := Vector2(c.x, c.z)
	var push := Vector2.ZERO
	var fw := Vector2(Core.fwd_of(v.yaw).x, Core.fwd_of(v.yaw).z)
	for col in G.world.colliders:
		if col.get("dead", false) or float(col.get("y1", 9.0)) - Core.height_at(col.x, col.z) < 0.4: continue
		if Vector2(col.x, col.z).distance_to(a2) > LOOK + float(col.rad) + CLEAR: continue
		# close by and ahead: steer off it hard, whatever the aim point says
		var cn := _box_closest(col, a2)
		var dn := cn.distance_to(a2)
		if dn < REPEL and (cn - a2).dot(fw) > -0.5:
			push += (a2 - cn).normalized() * (REPEL - dn) * 2.5
		for k in range(1, 6):
			var q := a2.lerp(b2, k / 5.0)
			var cp := _box_closest(col, q)
			var d := cp.distance_to(q)
			if d < CLEAR:
				var away := (q - cp).normalized() if d > 0.05 else (q - Vector2(col.x, col.z)).normalized()
				push += away * (CLEAR - d)
				break
	return Vector3(c.x + push.x * 1.5, c.y, c.z + push.y * 1.5)

## Closest point of a collider's box to q (q itself when inside).
static func _box_closest(col: Dictionary, q: Vector2) -> Vector2:
	var dx: float = q.x - col.x
	var dz: float = q.y - col.z
	var cs: float = col.cs
	var sn: float = col.sn
	var lx := clampf(dx * cs - dz * sn, -col.hw, col.hw)
	var lz := clampf(dx * sn + dz * cs, -col.hd, col.hd)
	return Vector2(col.x + lx * cs + lz * sn, col.z - lx * sn + lz * cs)

var _dt := 1.0 / 30.0
var st_k := 0.0             # the wheel as the driver holds it (rate-limited)
const STEER_RATE := 1.4     # how fast the driver winds the wheel (full lock per second)

func _drive_to(aim: Vector3, want_v: float) -> Vector2:
	var thr := 0.0
	if want_v < 0.05:
		thr = -0.25 if v.speed > 0.3 else 0.0   # a firm stop, about 3 m/s2, not a slam
	else:
		var ex := state == "extract"
		thr = clampf((want_v - v.speed) * 0.6, -(0.25 if ex else THR_DN), EXTRACT_THR if ex else THR_UP)
	var st := 0.0
	if aim != Vector3.INF:
		var err := Core.ang_diff(Core.yaw_to(aim.x - v.pos.x, aim.z - v.pos.z), v.yaw)
		st = clampf(err * 1.6, -1, 1)
		# a tight turn: slow down for it so it stays a smooth arc
		# (on the run to the LZ it swings round at a brisker 4.5 m/s, so a U-turn takes seconds, not a crawl)
		var tv_turn := 4.5 if state == "extract" else 1.6
		if absf(err) > 0.9: thr = minf(thr, clampf((tv_turn - v.speed) * 0.6, -THR_DN, THR_UP))
	st_k = move_toward(st_k, st, STEER_RATE * _dt)
	return Vector2(thr, st_k)

func label() -> String:
	match state:
		"board": return "DRIVER BOARDING"
		"approach": return "MOVING TO FIRING POINT · %d M" % roundi(Vector2(spot.x - v.pos.x, spot.z - v.pos.z).length())
		"hold": return "HOLDING %d M OFF THE WRECK · LAP IN %d S" % [roundi(STANDOFF), maxi(0, ceili(HOLD_T - t_state))]
		"circle": return "CIRCLING THE CONTACT · %d M" % roundi(Vector2(foe.pos.x - v.pos.x, foe.pos.z - v.pos.z).length()) if foe_alive() else "CIRCLING THE CONTACT"
		"lap": return "LAP OF THE WRECK · %d%%" % clampi(roundi(lap_ang / TAU * 100.0), 0, 100)
		"extract":
			var dl := roundi(Vector2(spot.x - v.pos.x, spot.z - v.pos.z).length())
			return "EXTRACT · LZ %d M" % dl if dl > EXTRACT_STOP else "AT THE LZ"
		"stop": return "STOPPING"
	return ""
