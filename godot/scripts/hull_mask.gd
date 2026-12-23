class_name HullMask
extends RefCounted
## Where a body cannot stand round a settled wreck, taken from the wreck's own skin: a grid of CELL-metre cells
## over the hull, a cell blocked when skin hangs lower than BODY_H over the ground there (a rim, a seam, a fin, the
## hull itself) or when it is shut in by blocked cells (the inside of a hull sunk into its crater). Gaps narrower than
## CLOSE cells are filled, so no one squeezes into a slot between two parts of the hull.
## The footprint circles (craft.FOOT) are only a rough outline: a tilted saucer's rim reached 2-3 m past its circle
## at waist height, and the nordic boomerang's circles missed whole stretches of its wings, so the player walked
## with his body or head inside the skin. Bodies are kept out of blocked cells by push(), along a smoothed signed
## distance field so they glide along the hull; the opened chamber (chamber.gd) holds its passage and room itself,
## and carve() opens the lane up its ramp to the blown doorway (G.wreck_push).
## Built over frames at the crash (step(), a few ms each, ~70 frames) before the hatch search, which uses it.

const CELL := 0.3
const BODY_H := 1.85    # skin lower than this over the ground is in the way of a standing body
const CLOSE := 2        # cells: gaps up to 2 * CLOSE * CELL wide are shut
const RAYS_PER_STEP := 1500

var ox := 0.0; var oz := 0.0
var nx := 0; var nz := 0
var cells := PackedByteArray()   # 1 = blocked
var ready := false
var _tm: TriangleMesh
var _job := 0
var _row := 0

## Grid over the wreck's faces (world space) with a margin; build with step() until it returns true.
func _init(tm: TriangleMesh, faces_aabb: AABB) -> void:
	_tm = tm
	var m := (CLOSE + 2) * CELL
	ox = faces_aabb.position.x - m; oz = faces_aabb.position.z - m
	nx = int(ceil((faces_aabb.size.x + 2 * m) / CELL)); nz = int(ceil((faces_aabb.size.z + 2 * m) / CELL))
	cells.resize(nx * nz); cells.fill(0)

## Do a slice of the build; true once the mask is ready.
func step() -> bool:
	if ready: return true
	if _job == 0:   # rays: skin within the body's height over the ground
		# sampled at each cell's centre and its corners (a thin fin or a rim's edge can pass between centres)
		var n := 0
		if _corner.is_empty():
			_corner.resize(nx + 1); _corner_lo = _corner_row(0)
		while _row < nz and n < RAYS_PER_STEP:
			var z := oz + (_row + 0.5) * CELL
			var hi := _corner_row(_row + 1)
			for i in nx:
				var b := _corner_lo[i] or _corner_lo[i + 1] or hi[i] or hi[i + 1]
				if not b: b = _hits(ox + (i + 0.5) * CELL, z)
				if b: cells[_row * nx + i] = 1
			_corner_lo = hi
			n += nx * 2
			_row += 1
		if _row >= nz: _job = 1; _row = 0
	elif _job <= 4:   # closing: dilate along rows, then columns, then erode the same way (a square of 2*CLOSE+1 cells)
		var horiz := _job == 1 or _job == 3
		var to := 1 if _job <= 2 else 0
		if _row == 0: _src = cells.duplicate()
		var lines := nz if horiz else nx
		var n := 0
		while _row < lines and n < LINE_CELLS_PER_STEP:
			_filter_line(_row, horiz, to)
			n += nx if horiz else nz
			_row += 1
		if _row >= lines: _job += 1; _row = 0
	elif _job == 5:
		_fill_inside(); _tm = null; _src = PackedByteArray()
		_job = 6; _row = 0
	elif _job < 10:
		_edt_step()
	elif _blur_step(): _finish()
	return ready

func _finish() -> void:
	ready = true
	for cv in _carves: carve(cv[0], cv[1], cv[2])
	_carves.clear()

var _corner := PackedByteArray()
var _corner_lo := PackedByteArray()

func _hits(x: float, z: float) -> bool:
	var g := Core.height_at(x, z)
	return not _tm.intersect_segment(Vector3(x, g + 0.05, z), Vector3(x, g + BODY_H, z)).is_empty()

## Skin hits at the cell corners along grid line j (nx + 1 of them).
func _corner_row(j: int) -> PackedByteArray:
	var r := PackedByteArray(); r.resize(nx + 1)
	var z := oz + j * CELL
	for i in nx + 1: r[i] = 1 if _hits(ox + i * CELL, z) else 0
	return r

const LINE_CELLS_PER_STEP := 6000
var _src := PackedByteArray()

## One row (horiz) or column of the closing: a cell becomes `to` if any cell within CLOSE along the line is `to`
## (cells off the grid count as open). A running count keeps it one pass per line.
func _filter_line(l: int, horiz: bool, to: int) -> void:
	var L := nx if horiz else nz
	var stride := 1 if horiz else nx
	var base := l * nx if horiz else l
	var cnt := CLOSE if to == 0 else 0   # cells equal to `to` in the window [i - CLOSE, i + CLOSE]; off-grid ones are open
	for i in mini(CLOSE, L):
		if _src[base + i * stride] == to: cnt += 1
	for i in L:
		var a := i + CLOSE
		if a < L:
			if _src[base + a * stride] == to: cnt += 1
		elif to == 0: cnt += 1
		var b := i - CLOSE - 1
		if b >= 0:
			if _src[base + b * stride] == to: cnt -= 1
		elif b >= -CLOSE and to == 0: cnt -= 1
		cells[base + i * stride] = to if cnt > 0 else _src[base + i * stride]

func build_now() -> void:
	while not step(): pass

## Everything not reachable from the grid's border without crossing a blocked cell is inside the hull.
func _fill_inside() -> void:
	var seen := PackedByteArray(); seen.resize(nx * nz); seen.fill(0)
	var st := PackedInt32Array()
	for i in nx:
		st.append(i); st.append((nz - 1) * nx + i)
	for j in nz:
		st.append(j * nx); st.append(j * nx + nx - 1)
	while st.size() > 0:
		var k: int = st[st.size() - 1]
		st.resize(st.size() - 1)
		if seen[k] or cells[k]: continue
		seen[k] = 1
		var i := k % nx; var j := k / nx
		if i > 0: st.append(k - 1)
		if i < nx - 1: st.append(k + 1)
		if j > 0: st.append(k - nx)
		if j < nz - 1: st.append(k + nx)
	for k in cells.size():
		if not seen[k]: cells[k] = 1

## Open a lane of half-width hw along a-b (world x/z): the way up to a blown doorway, which the chamber's ramp
## climbs over the hull's lower skin. Kept until the build finishes when asked before it is ready.
var _carves: Array = []
var _lanes: Array = []   # [a, b, half-width] of each carved lane, world x/z
func carve(a: Vector3, b: Vector3, hw: float) -> void:
	if not ready: _carves.append([a, b, hw]); return
	var A := Vector2(a.x, a.z); var B := Vector2(b.x, b.z)
	var i0 := floori((minf(A.x, B.x) - hw - ox) / CELL); var i1 := floori((maxf(A.x, B.x) + hw - ox) / CELL)
	var j0 := floori((minf(A.y, B.y) - hw - oz) / CELL); var j1 := floori((maxf(A.y, B.y) + hw - oz) / CELL)
	for j in range(maxi(j0, 0), mini(j1, nz - 1) + 1):
		for i in range(maxi(i0, 0), mini(i1, nx - 1) + 1):
			var c := Vector2(ox + (i + 0.5) * CELL, oz + (j + 0.5) * CELL)
			if Geometry2D.get_closest_point_to_segment(c, A, B).distance_to(c) < hw: cells[j * nx + i] = 0
	_lanes.append([A, B, hw])   # and in the distance field: the lane is open (dist takes the larger)

func blocked_at(x: float, z: float) -> bool:
	var i := floori((x - ox) / CELL); var j := floori((z - oz) / CELL)
	if i < 0 or j < 0 or i >= nx or j >= nz: return false
	return cells[j * nx + i] == 1

## Any blocked cell within r of x/z?
func near(x: float, z: float, r: float) -> bool:
	return ready and dist(x, z) < r

# ---------------------------------------------------------------- signed distance
# Pushing straight off the grid's square cells caught a body on every step of a slanting edge: sliding along the
# hull crawled at 0.2-0.5 m/s, turning 36-69 deg a step. So the mask carries a signed distance field (metres to the
# nearest edge of the blocked cells, negative inside), from an 8-neighbour sweep (8SSEDT) over cell centres, read
# with bilinear filtering: its gradient turns smoothly along a staircase and a body glides along the hull.
var sdf := PackedFloat32Array()
# per cell, the offset (cells) to its nearest blocked cell (_a*: open cells' distance) and to its nearest open cell
# (_b*: blocked cells' depth)
var _ax := PackedInt32Array(); var _az := PackedInt32Array()
var _bx := PackedInt32Array(); var _bz := PackedInt32Array()
const _FAR := 4000
const EDT_ROWS := 12   # rows of both sweeps per step
const SDF_BLUR := 3    # [1 2 1] passes over the distance field: sliding along the hull turned 11-14 deg a step, 1-5 after

func _edt_step() -> bool:
	var n := nx * nz
	if _job == 6:   # seed: each grid's own sites at zero, the rest far
		_ax.resize(n); _az.resize(n); _bx.resize(n); _bz.resize(n)
		_az.fill(0); _bz.fill(0)
		for k in n:
			if cells[k] == 1: _ax[k] = 0; _bx[k] = _FAR
			else: _ax[k] = _FAR; _bx[k] = 0
		_job = 7; _row = 0
		return false
	if _job == 7:   # forward sweep, rows top to bottom
		for r in EDT_ROWS:
			if _row >= nz: break
			_sweep_a(_row, true); _sweep_b(_row, true); _row += 1
		if _row >= nz: _job = 8; _row = nz - 1
		return false
	if _job == 8:   # backward sweep, rows bottom to top
		for r in EDT_ROWS:
			if _row < 0: break
			_sweep_a(_row, false); _sweep_b(_row, false); _row -= 1
		if _row < 0: _job = 9; _row = 0
		return false
	# distances: open cells + to the nearest blocked one's edge, blocked cells - to the nearest open one's edge
	sdf.resize(n)
	for k in n:
		if cells[k] == 1: sdf[k] = -(sqrt(float(_bx[k] * _bx[k] + _bz[k] * _bz[k])) - 0.5) * CELL
		else: sdf[k] = (sqrt(float(_ax[k] * _ax[k] + _az[k] * _az[k])) - 0.5) * CELL
	_ax = PackedInt32Array(); _az = PackedInt32Array(); _bx = PackedInt32Array(); _bz = PackedInt32Array()
	_job = 10; _row = 0
	return false

## SDF_BLUR passes of softening, one per step; true when done.
func _blur_step() -> bool:
	if _row >= SDF_BLUR: return true
	_blur(); _row += 1
	return _row >= SDF_BLUR

## Soften the field with a [1 2 1] filter along rows then columns: rounds the grid's stair steps, so the push's
## direction turns smoothly along a slanting edge.
func _blur() -> void:
	var t := sdf.duplicate()
	for j in nz:
		for i in range(1, nx - 1):
			var k := j * nx + i
			t[k] = (sdf[k - 1] + 2.0 * sdf[k] + sdf[k + 1]) * 0.25
	for j in range(1, nz - 1):
		for i in nx:
			var k := j * nx + i
			sdf[k] = (t[k - nx] + 2.0 * t[k] + t[k + nx]) * 0.25

## One row of a sweep over the open cells' grid: take a neighbour's nearest site (offset + the step to it) where it is nearer.
func _sweep_a(j: int, fwd: bool) -> void:
	var dj := -1 if fwd else 1
	var jj := j + dj
	var row_ok := jj >= 0 and jj < nz
	var di := -1 if fwd else 1
	var i := 0 if fwd else nx - 1
	var r0 := j * nx; var r1 := jj * nx
	for c_ in nx:
		var k := r0 + i
		var bx := _ax[k]; var bz := _az[k]; var bd := bx * bx + bz * bz
		if bd > 0:
			var ii := i + di
			if ii >= 0 and ii < nx:
				var cx := _ax[k + di] + di; var cz := _az[k + di]; var cd := cx * cx + cz * cz
				if cd < bd: bx = cx; bz = cz; bd = cd
			if row_ok:
				for dd: int in [-1, 0, 1]:
					ii = i + dd
					if ii < 0 or ii >= nx: continue
					var cx := _ax[r1 + ii] + dd; var cz := _az[r1 + ii] + dj; var cd := cx * cx + cz * cz
					if cd < bd: bx = cx; bz = cz; bd = cd
			_ax[k] = bx; _az[k] = bz
		i -= di
	# and back along the row
	i = nx - 2 if fwd else 1
	for c_ in nx - 1:
		var k := r0 + i
		var cx := _ax[k - di] - di; var cz := _az[k - di]
		if cx * cx + cz * cz < _ax[k] * _ax[k] + _az[k] * _az[k]: _ax[k] = cx; _az[k] = cz
		i += di

## One row of a sweep over the blocked cells' grid: take a neighbour's nearest site (offset + the step to it) where it is nearer.
func _sweep_b(j: int, fwd: bool) -> void:
	var dj := -1 if fwd else 1
	var jj := j + dj
	var row_ok := jj >= 0 and jj < nz
	var di := -1 if fwd else 1
	var i := 0 if fwd else nx - 1
	var r0 := j * nx; var r1 := jj * nx
	for c_ in nx:
		var k := r0 + i
		var bx := _bx[k]; var bz := _bz[k]; var bd := bx * bx + bz * bz
		if bd > 0:
			var ii := i + di
			if ii >= 0 and ii < nx:
				var cx := _bx[k + di] + di; var cz := _bz[k + di]; var cd := cx * cx + cz * cz
				if cd < bd: bx = cx; bz = cz; bd = cd
			if row_ok:
				for dd: int in [-1, 0, 1]:
					ii = i + dd
					if ii < 0 or ii >= nx: continue
					var cx := _bx[r1 + ii] + dd; var cz := _bz[r1 + ii] + dj; var cd := cx * cx + cz * cz
					if cd < bd: bx = cx; bz = cz; bd = cd
			_bx[k] = bx; _bz[k] = bz
		i -= di
	# and back along the row
	i = nx - 2 if fwd else 1
	for c_ in nx - 1:
		var k := r0 + i
		var cx := _bx[k - di] - di; var cz := _bz[k - di]
		if cx * cx + cz * cz < _bx[k] * _bx[k] + _bz[k] * _bz[k]: _bx[k] = cx; _bz[k] = cz
		i += di

## Signed distance (m) at world x/z: to the edge of the blocked cells outside them, negative inside.
func dist(x: float, z: float) -> float:
	var u := (x - ox) / CELL - 0.5; var w := (z - oz) / CELL - 0.5
	if u < -1.0 or w < -1.0 or u > nx or w > nz: return 99.0
	var i0 := clampi(floori(u), 0, nx - 1); var j0 := clampi(floori(w), 0, nz - 1)
	var i1 := mini(i0 + 1, nx - 1); var j1 := mini(j0 + 1, nz - 1)
	var fx := clampf(u - i0, 0.0, 1.0); var fz := clampf(w - j0, 0.0, 1.0)
	var a := lerpf(sdf[j0 * nx + i0], sdf[j0 * nx + i1], fx)
	var b := lerpf(sdf[j1 * nx + i0], sdf[j1 * nx + i1], fx)
	var d := lerpf(a, b, fz)
	for L in _lanes:
		var q := Vector2(x, z)
		d = maxf(d, L[2] - Geometry2D.get_closest_point_to_segment(q, L[0], L[1]).distance_to(q))
	return d

## Direction (unit, x/z) in which the signed distance grows at world x/z.
func grad(x: float, z: float) -> Vector2:
	var e := CELL * 0.5
	var g := Vector2(dist(x + e, z) - dist(x - e, z), dist(x, z + e) - dist(x, z - e))
	return g.normalized() if g.length() > 1e-6 else Vector2.ZERO

## Push a body of radius rad at p clear of the blocked cells (x and z only), along the distance field's gradient:
## from a slanting edge he slides along the hull, and a body found inside it is lifted straight out.
func push(p: Vector3, rad: float) -> Vector3:
	if not ready: return p
	var v := Vector2(p.x, p.z)
	for it in 4:
		var d := dist(v.x, v.y)
		if d >= rad: break
		var g := grad(v.x, v.y)
		if g == Vector2.ZERO: break
		v += g * (rad - d + 0.001)
	return Vector3(v.x, p.y, v.y)

## How far from c the blocked cells reach along horizontal unit dir (0 when none lie that way).
func edge(c: Vector3, dir: Vector3) -> float:
	var far := (nx + nz) * CELL
	var t := far
	while t > 0.0:
		if blocked_at(c.x + dir.x * t, c.z + dir.z * t): return t
		t -= CELL * 0.5
	return 0.0

## Does the straight walk a-b pass within clear of a blocked cell? Only the part of it over the grid is walked, in steps
## as long as the hull is far away there: checked every 0.2 m from end to end, looking for a way round the wreck from
## 100 m off took 45-70 ms, every tick.
const SEG_STRIDE := 0.8   # of the distance to the hull, under 1 because the smoothed field can read a little long
func seg_hits(a: Vector3, b: Vector3, clear: float) -> bool:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var L := ab.length()
	if L < 0.001: return near(a.x, a.z, clear)
	var t0 := 0.0; var t1 := 1.0
	var lo := Vector2(ox - CELL, oz - CELL); var hi := Vector2(ox + (nx + 1) * CELL, oz + (nz + 1) * CELL)
	for k in 2:
		var p0: float = a.x if k == 0 else a.z
		if absf(ab[k]) < 1e-5:
			if p0 < lo[k] or p0 > hi[k]: return false
			continue
		var u := (lo[k] - p0) / ab[k]; var v := (hi[k] - p0) / ab[k]
		t0 = maxf(t0, minf(u, v)); t1 = minf(t1, maxf(u, v))
	if t0 > t1: return false
	var s := t0 * L
	while true:
		var d := dist(a.x + ab.x * s / L, a.z + ab.y * s / L)
		if d < clear: return ready
		if s >= t1 * L: return false
		s = minf(t1 * L, s + maxf(CELL * 0.75, (d - clear) * SEG_STRIDE if d < 90.0 else 0.0))
	return false
