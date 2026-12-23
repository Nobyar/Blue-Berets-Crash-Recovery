extends Node
## Blue Berets (Godot rebuild): shared world data, terrain generation and small utilities.
## The terrain maths is a straight port of hBase()/generateTerrain() in src/01_core.js so the
## landmarks, FOB, crash area and trails sit where they do in the browser game.

const M32 := 0xFFFFFFFF
const MAP_K := 0.9486832980505138  # sqrt(0.9)
const N := 512
const NV := 513
const CELL := 8.0 * MAP_K
const HALF := N * CELL / 2.0
const EDGE := 1800.0 * MAP_K
const FOB_H := 3.0
const VIEW_W := 70.0

var LM := {
	"fob": Vector3(-900, 0, -700) * MAP_K,
	"lake": Vector3(500, 0, 350) * MAP_K,
	"gas": Vector3(-200, 0, 915) * MAP_K,
	"canyon": Vector3(1000, 0, -1450) * MAP_K,
	"bunkers": Vector3(1450, 0, 1250) * MAP_K,
	"dunes": Vector3(-1760, 0, 300) * MAP_K,
	"butte": Vector3(1500, 0, -300) * MAP_K,
}
var LAKE_R := 760.0 * MAP_K

const MAPS := {
	"desert": {"lon": -115.8, "lat": 37.2, "name": "Southwest US Desert", "site": "SITE SIERRA", "cond": "34°C · clear · visibility 40 km",
		"blurb": "Dry lakebed, red mesas and an abandoned highway stop. Hot, clear, long sightlines.",
		"base": [[0.80, 0.63, 0.43], [0.56, 0.36, 0.26], [0.90, 0.84, 0.72], [0.90, 0.70, 0.43], [0.62, 0.50, 0.37], [0.66, 0.52, 0.38]],
		"rock": [0.58, 0.34, 0.24], "strata": 1.0, "snow": 0.0, "t": {"amp": 1.0, "mesa": 1.0, "dune": 1.0, "can": 1.0, "hill": 1.0},
		"haze": [0.62, 0.48, 0.33], "fog": 1.0, "cloud": 0.45, "tod": 17.55, "aurora": 0, "veg": "desert",
		"tent": [0.35, 0.37, 0.26], "lake": "the dry lake", "outro": "None of this leaves the desert."},
	"antarctic": {"lon": 62, "lat": -80.5, "name": "Antarctic Plateau", "site": "SITE AUSTRAL", "cond": "−48°C · katabatic wind · aurora",
		"blurb": "Blue-ice field under black nunataks, a crevasse field and a station nobody lists. Whiteouts and aurora.",
		"base": [[0.90, 0.93, 0.97], [0.24, 0.25, 0.29], [0.56, 0.76, 0.92], [0.96, 0.97, 1.0], [0.80, 0.84, 0.90], [0.62, 0.80, 0.94]],
		"rock": [0.27, 0.28, 0.33], "strata": 0.0, "snow": 0.0, "t": {"amp": 0.7, "mesa": 1.35, "dune": 0.45, "can": 1.2, "hill": 0.7},
		"haze": [0.85, 0.9, 0.96], "fog": 1.6, "cloud": 0.3, "tod": 18.3, "aurora": 1, "veg": "none",
		"tent": [0.76, 0.27, 0.18], "lake": "the blue-ice field", "outro": "None of this leaves the ice."},
	"jungle": {"lon": -63.2, "lat": -3.8, "name": "Brazilian Amazon", "site": "SITE VERDE", "cond": "31°C · 94% humidity · canopy cover",
		"blurb": "Tepui ridge above unbroken canopy, a mudflat clearing and a red logging road. Rain kills visibility.",
		"base": [[0.2, 0.29, 0.12], [0.36, 0.31, 0.25], [0.42, 0.35, 0.23], [0.17, 0.27, 0.11], [0.56, 0.29, 0.19], [0.3, 0.3, 0.2]],
		"rock": [0.38, 0.34, 0.29], "strata": 0.5, "snow": 0.0, "t": {"amp": 1.35, "mesa": 1.6, "dune": 0.8, "can": 1.0, "hill": 1.1},
		"haze": [0.5, 0.6, 0.5], "fog": 9.0, "cloud": 0.95, "tod": 16.9, "aurora": 0, "veg": "jungle",
		"tent": [0.25, 0.29, 0.19], "lake": "the mudflat clearing", "outro": "None of this leaves the jungle."},
	"tundra": {"lon": 101.5, "lat": 61.5, "name": "Siberian Tundra", "site": "SITE TAIGA", "cond": "−19°C · ground fog · low sun",
		"blurb": "Frozen lake, permafrost and scattered larch around a dead Soviet radar site. Blizzards roll in fast.",
		"base": [[0.42, 0.4, 0.26], [0.4, 0.4, 0.43], [0.8, 0.88, 0.95], [0.9, 0.92, 0.96], [0.4, 0.38, 0.34], [0.52, 0.55, 0.55]],
		"rock": [0.42, 0.42, 0.46], "strata": 0.0, "snow": 0.5, "t": {"amp": 0.8, "mesa": 0.6, "dune": 0.5, "can": 0.7, "hill": 1.4},
		"haze": [0.7, 0.75, 0.8], "fog": 2.2, "cloud": 0.8, "tod": 16.4, "aurora": 0, "veg": "tundra",
		"tent": [0.31, 0.33, 0.25], "lake": "the frozen lake", "outro": "None of this leaves the tundra."},
}

const SPECIES := {
	"grey": {"name": "GREY", "craft": "classic saucer", "R": 7.0, "light": Color(0.81, 0.91, 1.0), "col": [0.75, 0.9, 1.0], "alt": [130, 360], "keys": ["Memory-metal foil", "Navigation orb", "Six-fingered control panel", "Glyph-marked I-beam", "Power-core fragment"]},
	"insectoid": {"name": "INSECTOID", "craft": "chitin saucer", "R": 6.0, "light": Color(0.38, 1.0, 0.56), "col": [0.4, 1.0, 0.5], "alt": [90, 260], "keys": ["Chitin hull plate", "Resin hive cell", "Bioluminescent sac", "Wing-fin membrane", "Queen-signal node"]},
	"reptilian": {"name": "REPTILIAN", "craft": "tic-tac gunship", "R": 9.0, "light": Color(1.0, 0.35, 0.13), "col": [1.0, 0.45, 0.15], "alt": [110, 240], "keys": ["Seamless hull shard", "Plasma cannon breech", "Inertial core fragment", "Command harness", "Amber running band"]},
	"nordic": {"name": "NORDIC", "craft": "luminous boomerang", "R": 8.0, "light": Color(1.0, 0.86, 0.44), "col": [1.0, 0.93, 0.7], "alt": [180, 420], "keys": ["Pale-gold hull petal", "Light-loom filament", "Star chart crystal", "Unmarked sphere", "Woven-metal garment"]},
}
const CRAFT_SCALE := 3.0

var map_id := "desert"
var MAP: Dictionary = MAPS["desert"]
var MESAS: Array = []
var ROAD: Array = []
var CANYON: Array = []
var SITES := {}
var PADS: Array = []
var TRAIL_RAW: Array = []
var TRAILS: Array = []
var CLEARS: Array = []   # [x, z, r] circles kept free of ground plants (the crash furrow)
var KEEP := PackedFloat32Array()   # per height-field vertex: 1 = open ground, 0 = under a structure (see _keep_structures)
var AREA := Vector3.ZERO

var H := PackedFloat32Array()
var BIO := PackedByteArray()
var COLMAP: Image

func _init() -> void:
	_layout()

func mk(pts: Array) -> Array:
	var o := []
	for p in pts:
		var q := [p[0] * MAP_K, p[1] * MAP_K]
		for i in range(2, p.size()): q.append(p[i])
		o.append(q)
	return o

func _layout() -> void:
	ROAD = mk([[-900, -640], [-860, -360], [-640, 20], [-430, 500], [-250, 900], [150, 1150], [800, 1260], [1400, 1230]])
	CANYON = mk([[450, -1950], [700, -1600], [1000, -1450], [1250, -1150], [1600, -1000], [1900, -650]])
	MESAS = []
	for m in [[-900, -760, 420, 220, FOB_H, 0.8], [1500, -300, 190, 150, 115, 0.9], [-300, -1650, 260, 170, 95, 0.9], [300, 1780, 160, 130, 85, 0.9], [-1250, 1500, 200, 240, 60, 0.88]]:
		MESAS.append([m[0] * MAP_K, m[1] * MAP_K, m[2] * MAP_K, m[3] * MAP_K, float(m[4]), m[5]])
	var F: Vector3 = LM.fob
	var L: Vector3 = LM.lake
	var dx := L.x - F.x
	var dz := L.z - F.z
	var L0 := sqrt(dx * dx + dz * dz)
	var ux := dx / L0
	var uz := dz / L0
	var at := func(a: float, s: float) -> Array: return [F.x + ux * a - uz * s, F.z + uz * a + ux * s]
	var d := 656.0
	SITES = {"d": d, "ux": ux, "uz": uz, "area": at.call(d, 0.0), "c1": at.call(875 * 0.42, -150.0), "c2": at.call(875 * 0.78, 170.0), "guard": at.call(70.0, 24.0)}
	SITES["at"] = at
	PADS = [[F.x + 10, F.z + 2, 88.0], [LM.gas.x + 10, LM.gas.z + 2, 46.0], [LM.bunkers.x + 18, LM.bunkers.z - 2, 84.0],
		[SITES.c1[0], SITES.c1[1], 50.0], [SITES.c2[0], SITES.c2[1], 50.0], [SITES.guard[0], SITES.guard[1], 14.0]]
	var K := MAP_K
	TRAIL_RAW = [
		[[F.x + 26, F.z + 40], SITES.guard, at.call(190.0, -60.0), SITES.c1, at.call(520.0, -70.0), SITES.area],
		[SITES.c1, at.call(480.0, 90.0), SITES.c2, [LM.gas.x + 60, LM.gas.z - 260], [LM.gas.x + 6, LM.gas.z - 30]],
		[[LM.gas.x - 30, LM.gas.z + 10], [-700 * K, 800 * K], [-1150 * K, 560 * K], [-1560 * K, 330 * K]],
		[[-880 * K, -600 * K], [-1180 * K, -420 * K], [-1420 * K, -60 * K], [-1560 * K, 330 * K]],
		[[LM.bunkers.x - 40, LM.bunkers.z - 50], [1380 * K, 700 * K], [1300 * K, 150 * K], [1330 * K, -330 * K], [1150 * K, -900 * K], [1000 * K, -1300 * K]],
		[SITES.area, [120 * K, -520 * K], [520 * K, -900 * K], [900 * K, -1180 * K]],
		[[-640 * K, 20 * K], [-1000 * K, 250 * K], [-1150 * K, 560 * K]],
	]
	AREA = Vector3(F.x + dx / L0 * d, 0, F.z + dz / L0 * d)

func set_map(id: String) -> void:
	map_id = id if MAPS.has(id) else "desert"
	MAP = MAPS[map_id]

# ---------------------------------------------------------------- noise (bit-exact with the JS)
static func hash2(ix: int, iz: int) -> float:
	var h: int = (ix * 374761393 + iz * 668265263) & M32
	h = ((h ^ (h >> 13)) * 1274126177) & M32
	h = h ^ (h >> 16)
	return float(h) / 4294967295.0

static func vnoise(x: float, z: float) -> float:
	var ix := floori(x)
	var iz := floori(z)
	var fx := x - ix
	var fz := z - iz
	fx = fx * fx * (3.0 - 2.0 * fx)
	fz = fz * fz * (3.0 - 2.0 * fz)
	var a := hash2(ix, iz)
	var b := hash2(ix + 1, iz)
	var c := hash2(ix, iz + 1)
	var d := hash2(ix + 1, iz + 1)
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fz)

static func fbm(x: float, z: float, oct: int = 4) -> float:
	var s := 0.0
	var a := 0.5
	var f := 1.0
	for i in oct:
		s += a * vnoise(x * f, z * f)
		a *= 0.5
		f *= 2.03
	return s

static func sstep(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

func gi(i: int, j: int) -> int:
	return j * NV + i

# ---------------------------------------------------------------- asset loading
## A JSON file as a Dictionary; {} (with an error in the log) if it is missing or broken, so a bad asset never
## takes the game down with it.
func read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): push_error("missing " + path); return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (d is Dictionary): push_error("bad JSON in " + path); return {}
	return d

## An exported model as a fresh node tree; an empty Node3D (with an error in the log) if it is missing.
func scene(path: String) -> Node3D:
	var ps = load(path) if ResourceLoader.exists(path) else null
	if ps is PackedScene:
		var n = ps.instantiate()
		if n is Node3D:
			_crisp(n)
			return n
		if n: n.free()
	push_error("missing model " + path)
	return Node3D.new()

## Textures of an exported model filtered for slanted views (roads, floors, hulls seen end on went to a blur); how far is
## the quality preset's `aniso`. Materials are shared by every copy of a model, so each is set once.
func _crisp(root: Node) -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).mesh
		if m == null: continue
		for i in m.get_surface_count():
			var bm := m.surface_get_material(i) as BaseMaterial3D
			if bm and bm.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS: bm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

## Loads the height field, biome ids, trails and colour map baked by tools/bake_terrain.mjs from the browser game's own code.
func load_terrain() -> void:
	var f := FileAccess.open("res://data/%s.hgt" % map_id, FileAccess.READ)
	H = f.get_buffer(NV * NV * 4).to_float32_array()
	PFX.ground_dirty = true
	BIO = f.get_buffer(NV * NV)
	var n := f.get_32()
	var meta: Dictionary = JSON.parse_string(f.get_buffer(n).get_string_from_utf8())
	f.close()
	TRAILS = meta.trails
	CLEARS = []
	PADS = meta.pads
	var tex: Texture2D = load("res://data/%s_col.png" % map_id)
	COLMAP = tex.get_image()
	if COLMAP.is_compressed(): COLMAP.decompress()
	var cols: Array = read_json("res://data/world_%s.json" % map_id).get("cols", [])
	_keep_mask(cols)
	_undulate()
	_seat_structures(cols)

## Ground under the structures is left as the browser game built it. Every collider baked with the map (buildings,
## walls, posts, pumps) protects the height-field vertices whose triangles could reach under its footprint (its radius
## plus KEEP_IN cells), fading back to open ground over KEEP_FADE metres. The gentle hills, the crash crater and the
## crash furrow all scale their change by this mask, so none of them can drop the ground out from under a building
## (Raybon, Dec 8: a desert house left floating over the crash furrow, the wreck half under it).
const KEEP_IN := 1.45     # cells: a vertex this close can tilt a triangle that lies under the footprint
const KEEP_FADE := 14.0   # metres from protected to fully open ground
func _keep_mask(cols: Array) -> void:
	KEEP = PackedFloat32Array(); KEEP.resize(NV * NV); KEEP.fill(1.0)
	for c in cols:
		var r0: float = Vector2(c[2], c[3]).length() + KEEP_IN * CELL
		var r1: float = r0 + KEEP_FADE
		var i0 := maxi(0, floori((c[0] - r1 + HALF) / CELL)); var i1 := mini(N, ceili((c[0] + r1 + HALF) / CELL))
		var j0 := maxi(0, floori((c[1] - r1 + HALF) / CELL)); var j1 := mini(N, ceili((c[1] + r1 + HALF) / CELL))
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var g := gi(i, j)
				KEEP[g] = minf(KEEP[g], sstep(r0, r1, Vector2(i * CELL - HALF - c[0], j * CELL - HALF - c[1]).length()))

## A few structures were built on a slope in the browser game and stand clear of the ground on their low side (the
## gas station shop by up to 2.6 m, a run of bunker-yard walls by about 1 m). Raise the ground under any footprint
## whose base sits more than SEAT_GAP above it, never lowering anything and never past the base, so it stands on
## the terrain. Colliders that start above the ground everywhere (a canopy roof, a raised deck) are left alone.
const SEAT_GAP := 0.15
func _seat_structures(cols: Array) -> void:
	for c in cols:
		var cs := cos(c[4]); var sn := sin(c[4])
		var hw: float = c[2]; var hd: float = c[3]; var y0: float = c[5]
		var lo := INF; var hi := -INF
		for u in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			for v in [-1.0, -0.5, 0.0, 0.5, 1.0]:
				var h := height_at(c[0] + u * hw * cs + v * hd * sn, c[1] - u * hw * sn + v * hd * cs)
				lo = minf(lo, h); hi = maxf(hi, h)
		if y0 - lo <= SEAT_GAP or hi < y0 - 0.3: continue
		var ext := CELL * 1.05
		var r: float = Vector2(hw, hd).length() + ext
		var i0 := maxi(0, floori((c[0] - r + HALF) / CELL)); var i1 := mini(N, ceili((c[0] + r + HALF) / CELL))
		var j0 := maxi(0, floori((c[1] - r + HALF) / CELL)); var j1 := mini(N, ceili((c[1] + r + HALF) / CELL))
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var dx: float = i * CELL - HALF - c[0]; var dz: float = j * CELL - HALF - c[1]
				var lx := dx * cs - dz * sn; var lz := dx * sn + dz * cs
				if absf(lx) > hw + ext or absf(lz) > hd + ext: continue
				var g := gi(i, j)
				H[g] = maxf(H[g], y0 - 0.05)

## Gentle ups and downs over the open ground (Raybon, Dec 7: "slight ups and downs so the player gets a sense of a
## natural terrain", no extremes). Two soft noise layers on top of the baked height field, a broad swell and a
## shorter roll, faded out over the pads (FOB, gas stop, bunkers, camps, guard post), the lake, the road and the
## canyon floor, and eased along the FOB-to-crash view corridor and around the crash area.
const UNDULATE := {"swell": 3.4, "swell_m": 170.0, "roll": 1.2, "roll_m": 60.0, "pad_in": 1.0, "pad_out": 1.7, "corridor": 0.45, "area": 0.5}
var undulate_k := 1.0   # tests set 0 to compare against the plain bake
func _undulate() -> void:
	if undulate_k <= 0.0 or OS.get_environment("BB_FLAT") == "1": return
	var U := UNDULATE
	var seed_k := hash(map_id) % 997
	var nz := FastNoiseLite.new()
	nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nz.fractal_type = FastNoiseLite.FRACTAL_NONE
	nz.seed = seed_k
	nz.frequency = CELL / U.swell_m
	var swell := nz.get_image(NV, NV, false, false, false)
	nz.seed = seed_k + 31
	nz.frequency = CELL / U.roll_m
	var roll := nz.get_image(NV, NV, false, false, false)
	# soft masks: lake / road / canyon floor cells blurred by a down-and-up resize, then the pads stamped on
	var wm := Image.create(NV, NV, false, Image.FORMAT_RF)
	wm.fill(Color(1, 0, 0))
	for g in NV * NV:
		var b := BIO[g]
		if b == 2 or b == 4 or b == 5: wm.set_pixel(g % NV, g / NV, Color(0, 0, 0))
	wm.resize(65, 65, Image.INTERPOLATE_BILINEAR)
	wm.resize(NV, NV, Image.INTERPOLATE_CUBIC)
	var m := PackedFloat32Array(); m.resize(NV * NV)
	for g in NV * NV: m[g] = clampf(wm.get_pixel(g % NV, g / NV).r, 0.0, 1.0) ** 2
	for p in PADS:
		var r1: float = p[2] * U.pad_out
		var i0 := maxi(0, floori((p[0] - r1 + HALF) / CELL)); var i1 := mini(N, ceili((p[0] + r1 + HALF) / CELL))
		var j0 := maxi(0, floori((p[1] - r1 + HALF) / CELL)); var j1 := mini(N, ceili((p[1] + r1 + HALF) / CELL))
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var d := Vector2(i * CELL - HALF - p[0], j * CELL - HALF - p[1]).length()
				m[gi(i, j)] *= sstep(p[2] * U.pad_in, r1, d)
	if KEEP.size() == NV * NV:
		for g in NV * NV: m[g] *= KEEP[g]
	var F: Vector3 = LM.fob
	var A := Vector2(SITES.area[0], SITES.area[1])
	var ux := A.x - F.x; var uz := A.y - F.z; var ul := ux * ux + uz * uz
	for j in NV:
		var z := j * CELL - HALF
		for i in NV:
			var g := j * NV + i
			if m[g] <= 0.001: continue
			var x := i * CELL - HALF
			var t := clampf(((x - F.x) * ux + (z - F.z) * uz) / ul, 0.0, 1.0)
			var hc := Vector2(x - F.x - ux * t, z - F.z - uz * t).length()
			var k: float = m[g] * lerpf(U.corridor, 1.0, sstep(VIEW_W, VIEW_W * 2.5, hc)) * lerpf(U.area, 1.0, sstep(160.0, 420.0, Vector2(x - A.x, z - A.y).length()))
			var sw := swell.get_pixel(i, j).r * 2.0 - 1.0
			var rl := roll.get_pixel(i, j).r * 2.0 - 1.0
			H[g] += (sw * U.swell + rl * U.roll) * k * undulate_k

func height_at(x: float, z: float) -> float:
	var fx := clampf((x + HALF) / CELL, 0.0, N - 1e-3)
	var fz := clampf((z + HALF) / CELL, 0.0, N - 1e-3)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var a := H[j * NV + i]
	var b := H[j * NV + i + 1]
	var c := H[(j + 1) * NV + i]
	var d := H[(j + 1) * NV + i + 1]
	if tx + tz <= 1.0: return a + (b - a) * tx + (c - a) * tz
	return d + (c - d) * (1.0 - tx) + (b - d) * (1.0 - tz)

func normal_at(x: float, z: float) -> Vector3:
	var e := 3.0
	return Vector3(height_at(x - e, z) - height_at(x + e, z), 2.0 * e, height_at(x, z - e) - height_at(x, z + e)).normalized()

func biome_at(x: float, z: float) -> int:
	var i := clampi(roundi((x + HALF) / CELL), 0, N)
	var j := clampi(roundi((z + HALF) / CELL), 0, N)
	return BIO[gi(i, j)]

func in_clear(x: float, z: float) -> bool:
	for p in CLEARS:
		if (x - p[0]) ** 2 + (z - p[1]) ** 2 < p[2] * p[2]: return true
	return false

func in_pad(x: float, z: float, k: float = 1.0) -> bool:
	for p in PADS:
		if (x - p[0]) ** 2 + (z - p[1]) ** 2 < (p[2] * k) ** 2: return true
	return false

## Line of sight over terrain (coarse march), as terrainLOS().
func terrain_los(a: Vector3, b: Vector3) -> bool:
	var d := a.distance_to(b)
	var n := mini(40, ceili(d / 12.0))
	for i in range(1, n):
		var t := float(i) / n
		var p := a.lerp(b, t)
		if height_at(p.x, p.z) > p.y: return false
	return true

## Lower the ground in a bowl with a raised rim (crash craters). Returns the touched cell rect.
func deform(x: float, z: float, rad: float, depth: float, rim: float = 0.3) -> Rect2i:
	var i0 := maxi(0, floori((x - rad * 1.6 + HALF) / CELL))
	var i1 := mini(N, ceili((x + rad * 1.6 + HALF) / CELL))
	var j0 := maxi(0, floori((z - rad * 1.6 + HALF) / CELL))
	var j1 := mini(N, ceili((z + rad * 1.6 + HALF) / CELL))
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var k := sqrt((i * CELL - HALF - x) ** 2 + (j * CELL - HALF - z) ** 2) / rad
			if k > 1.6: continue
			var g := gi(i, j)
			var kp: float = KEEP[g] if KEEP.size() == NV * NV else 1.0
			H[g] += (-depth * (1.0 - k * k) if k < 1.0 else depth * rim * sin((k - 1.0) / 0.6 * PI)) * kp
	PFX.ground_dirty = true      # the smoke fades out along the new ground
	return Rect2i(i0, j0, i1 - i0, j1 - j0)

# ---------------------------------------------------------------- headings (JS convention: yaw 0 looks to -Z)
static func fwd_of(yaw: float) -> Vector3: return Vector3(-sin(yaw), 0, -cos(yaw))
static func right_of(yaw: float) -> Vector3: return Vector3(cos(yaw), 0, -sin(yaw))
static func yaw_to(dx: float, dz: float) -> float: return atan2(-dx, -dz)
static func bearing_deg(dx: float, dz: float) -> float: return fposmod(rad_to_deg(atan2(dx, -dz)), 360.0)
static func ang_diff(a: float, b: float) -> float:
	var d := fmod(a - b, TAU)
	if d > PI: d -= TAU
	if d < -PI: d += TAU
	return d

## FNV-1a in base 36, as vhash() in src/03z_samples.js: voice clip keys are role + "_" + vhash(text).
static func vhash(s: String) -> String:
	var h := 2166136261
	for i in s.length():
		h = h ^ s.unicode_at(i)
		h = (h * 16777619) & M32
	if h == 0: return "0"
	var digits := "0123456789abcdefghijklmnopqrstuvwxyz"
	var o := ""
	while h > 0:
		o = digits[h % 36] + o
		h = h / 36
	return o
