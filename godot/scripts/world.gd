extends Node3D
## Builds the map: terrain chunks, sky, sun/moon, fog and post, rocks and vegetation, and the time of day.

const CS := 32          # cells per chunk side
const CHN := 16         # chunks per side (16 * 32 = 512 cells)
const TIME_SCALE := 40.0  # game minutes per real minute, as G.timeScale

var env: Environment
var sky_mat: ShaderMaterial
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var terrain_mat: ShaderMaterial
var chunks := []
var tod := 17.55
var time_s := 0.0
var plants: Node3D
var bunker: Node3D
var weather: Weather
var under_k := 0.0   # 1 while the player is underground: sky light and sun fade out
var colliders := []   # [center Vector3, half extents Vector3, yaw] boxes for props that block movement

## The colliders a body at p could touch (within NEAR_PAD of their bounds), from a grid of NEAR_CELL squares. Every
## walking teammate, alien, truck and the player went through all 270 or so boxes of a map each frame, almost all of
## them hundreds of metres away. Sorted into the grid again whenever boxes are added or taken away.
const NEAR_CELL := 16.0
const NEAR_PAD := 3.0
var _near := {}
var _near_n := -1
var _near_last = null
const _NONE := []
func near(p: Vector3) -> Array:
	if _near_n != colliders.size() or (_near_n > 0 and not is_same(_near_last, colliders[-1])):
		_near_n = colliders.size()
		_near_last = colliders[-1] if _near_n > 0 else null
		_near.clear()
		for c in colliders:
			var r: float = c.rad + NEAR_PAD
			for i in range(floori((c.x - r) / NEAR_CELL), floori((c.x + r) / NEAR_CELL) + 1):
				for j in range(floori((c.z - r) / NEAR_CELL), floori((c.z + r) / NEAR_CELL) + 1):
					var k := Vector2i(i, j)
					if not _near.has(k): _near[k] = []
					_near[k].append(c)
	return _near.get(Vector2i(floori(p.x / NEAR_CELL), floori(p.z / NEAR_CELL)), _NONE)

func build(map_id: String) -> void:
	Core.set_map(map_id)
	Core.load_terrain()
	tod = Core.MAP.tod
	var t := Time.get_ticks_msec()
	_build_env(); print("env ", Time.get_ticks_msec() - t); t = Time.get_ticks_msec()
	_build_terrain(); print("terrain ", Time.get_ticks_msec() - t); t = Time.get_ticks_msec()
	plants = load("res://scripts/plants.gd").new()
	add_child(plants)
	plants.build(map_id)
	var dn := OS.get_environment("BB_DENS")   # tests: force a density
	plants.set_density(float(dn) if dn != "" else float(G.settings.get("dens", 1.0)))
	print("plants ", Time.get_ticks_msec() - t); t = Time.get_ticks_msec()
	weather = Weather.new()
	add_child(weather)
	weather.setup(map_id)
	bunker = load("res://scripts/bunker.gd").new()
	add_child(bunker)
	bunker.build(map_id); print("bunker ", Time.get_ticks_msec() - t); t = Time.get_ticks_msec()

## The preset's shadow and plant settings (Settings.QUALITY).
func apply_quality(q: Dictionary) -> void:
	if sun:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if int(q.splits) >= 4 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_max_distance = float(q.sdist)
		# two splits: the near one over the first fifth (the player, team and trucks), the far one the rest
		sun.directional_shadow_split_1 = 0.06 if int(q.splits) >= 4 else 0.2
	sky_mat.set_shader_parameter("cloud_steps", int(q.get("csteps", 8)))
	for m in [terrain_mat, strip_mat]:
		if m: m.set_shader_parameter("detail", float(q.get("relief", 1.0)))
	if weather: weather.set_quality(float(q.get("air", 1.0)))
	if plants: plants.set_quality(float(q.prange), bool(q.pshadow), float(q.get("relief", 1.0)))
	for fob in find_children("*", "Node3D", false, false):
		if fob.has_method("set_light_shadows"): fob.set_light_shadows(bool(q.lshadow))

## Settings > plant density.
func set_density(d: float) -> void:
	if plants: plants.set_density(d)

# ---------------------------------------------------------------- environment, sky, light
func _build_env() -> void:
	var M: Dictionary = Core.MAP
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	sky_mat.set_shader_parameter("cloud_cov", M.cloud)
	sky_mat.set_shader_parameter("aurora", float(M.aurora))
	sky_mat.set_shader_parameter("pack", load("res://textures/sky_pack.png"))
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL   # reflections: a slice a frame, and only when the light has moved
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY   # shade takes the sky's colour from above, the ground's from below
	env.ambient_light_sky_contribution = 0.45
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES   # the browser game renders with ACES filmic
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.glow_strength = 1.0
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 2.4
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.set_glow_level(0, 0.0); env.set_glow_level(1, 0.6); env.set_glow_level(2, 1.0); env.set_glow_level(3, 0.7); env.set_glow_level(4, 0.4)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(M.haze[0], M.haze[1], M.haze[2])
	env.fog_sky_affect = 0.0          # the sky shader does its own haze
	env.fog_sun_scatter = 0.25
	env.fog_aerial_perspective = 0.65  # far hills take the colour of the sky behind them
	env.fog_height_density = 0.0
	env.adjustment_enabled = true
	env.adjustment_contrast = AIR[Core.map_id].con
	env.adjustment_saturation = AIR[Core.map_id].sat
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 220.0
	sun.directional_shadow_split_1 = 0.06
	sun.directional_shadow_split_2 = 0.18
	sun.directional_shadow_split_3 = 0.45
	sun.shadow_blur = 1.2
	sun.shadow_bias = 0.1
	sun.shadow_normal_bias = 2.5
	sun.light_angular_distance = 0.6
	add_child(sun)
	moon = DirectionalLight3D.new()
	moon.light_color = lin(Vector3(0.6, 0.7, 1.0))
	moon.shadow_enabled = false
	moon.light_energy = 0.0
	add_child(moon)
	update_time(0.0)

## Sun position from the time of day: the browser game's own path (updateEnv in 02_world.js).
func sun_dir_for(t: float) -> Vector3:
	var a := (t - 6.0) / 12.0 * PI
	return Vector3(cos(a) * 0.92, sin(a), 0.38).normalized()

## The sky through the day, by the sun's height (sine of its elevation); linear light, blended between rows.
## [height, zenith, middle, horizon, glow round the sun, clouds in light, clouds in shade]
const SKY_KEYS := [
	[-0.30, Vector3(0.0283, 0.0459, 0.1038), Vector3(0.0457, 0.0731, 0.1444), Vector3(0.0813, 0.1109, 0.1758), Vector3(0, 0, 0), Vector3(0.120, 0.145, 0.210), Vector3(0.0420, 0.0580, 0.0980)],
	[-0.16, Vector3(0.0420, 0.0800, 0.1950), Vector3(0.0980, 0.1200, 0.2450), Vector3(0.2300, 0.1550, 0.1800), Vector3(0.42, 0.125, 0.055), Vector3(0.260, 0.130, 0.140), Vector3(0.0720, 0.0720, 0.1250)],
	[-0.05, Vector3(0.0538, 0.1042, 0.2707), Vector3(0.1725, 0.1691, 0.3027), Vector3(0.4435, 0.2368, 0.1965), Vector3(1.20, 0.36, 0.09), Vector3(0.950, 0.330, 0.220), Vector3(0.1050, 0.0820, 0.1300)],
	[0.04, Vector3(0.0924, 0.1890, 0.4512), Vector3(0.3024, 0.3260, 0.4695), Vector3(0.7885, 0.4736, 0.2895), Vector3(1.50, 0.60, 0.18), Vector3(1.450, 0.760, 0.420), Vector3(0.2500, 0.2100, 0.2700)],
	[0.16, Vector3(0.1042, 0.2599, 0.6345), Vector3(0.2873, 0.4678, 0.7106), Vector3(0.7638, 0.6584, 0.5377), Vector3(0.90, 0.58, 0.30), Vector3(1.350, 1.060, 0.800), Vector3(0.3300, 0.3500, 0.4400)],
	[0.40, Vector3(0.0868, 0.2685, 0.7139), Vector3(0.2268, 0.4961, 0.8883), Vector3(0.6272, 0.7409, 0.8107), Vector3(0.42, 0.38, 0.30), Vector3(1.300, 1.250, 1.150), Vector3(0.4000, 0.4700, 0.5900)],
	[1.00, Vector3(0.0753, 0.2520, 0.6918), Vector3(0.1966, 0.4678, 0.8756), Vector3(0.5896, 0.7291, 0.8212), Vector3(0.26, 0.25, 0.22), Vector3(1.300, 1.280, 1.220), Vector3(0.4300, 0.5100, 0.6400)],
]
static func sky_at(e: float) -> Array:
	var i := 0
	while i < SKY_KEYS.size() - 2 and e > SKY_KEYS[i + 1][0]: i += 1
	var a: Array = SKY_KEYS[i]; var b: Array = SKY_KEYS[i + 1]
	var k := Core.sstep(a[0], b[0], e)
	var o := []
	for j in range(1, a.size()): o.append((a[j] as Vector3).lerp(b[j], k))
	return o

## Air and light per map. fog: haze per metre (0.0001 hides about 18% at 2 km) · exp: daylight exposure · sat, con: colour
## grade · bounce: light the ground throws back up onto undersides, as a share of the sunlight (linear colour)
const AIR := {
	"desert": {"fog": 0.00011, "exp": 0.80, "sat": 1.03, "con": 1.04, "bounce": Vector3(0.30, 0.25, 0.19)},
	"antarctic": {"fog": 0.00015, "exp": 0.72, "sat": 1.02, "con": 1.05, "bounce": Vector3(0.44, 0.49, 0.56)},
	"jungle": {"fog": 0.00040, "exp": 0.92, "sat": 0.98, "con": 1.02, "bounce": Vector3(0.11, 0.12, 0.06)},
	"tundra": {"fog": 0.00020, "exp": 0.80, "sat": 1.02, "con": 1.04, "bounce": Vector3(0.34, 0.34, 0.34)},
}

var _sky_tod := -99.0   # time of day the sky shader's colours were last set for
const SKY_STEP := 0.004   # game hours between those updates (a third of a second): each one rebuilds the reflections

## Sky colours, sun, ambient and fog from the time of day (clear weather).
func update_time(dt: float) -> void:
	time_s += dt
	tod = fposmod(tod + dt * TIME_SCALE / 3600.0, 24.0)
	var sd := sun_dir_for(tod)
	var md := Vector3(0.35, 0.72, -0.6).normalized()
	var e := sd.y
	var day := Core.sstep(-0.1, 0.22, e)
	var night := 1.0 - Core.sstep(-0.3, -0.04, e)
	var sk := sky_at(e)
	var air: Dictionary = AIR[Core.map_id]
	var hz: Array = Core.MAP.haze
	var dust := Vector3(hz[0], hz[1], hz[2]) * lerpf(0.035, 1.0, day)
	var zen: Vector3 = sk[0]
	var hor: Vector3 = (sk[2] as Vector3).lerp(dust, 0.14)
	var sun_c := Vector3(1.0, lerpf(0.42, 0.96, Core.sstep(0.0, 0.45, e)), lerpf(0.16, 0.88, Core.sstep(0.0, 0.5, e)))
	var fogc := hor.lerp(dust, 0.4 if Core.map_id == "jungle" else 0.12)
	RenderingServer.global_shader_parameter_set("sky_time", time_s)
	if absf(tod - _sky_tod) > SKY_STEP:
		_sky_tod = tod
		sky_mat.set_shader_parameter("sun_dir", sd)
		sky_mat.set_shader_parameter("moon_dir", md)
		sky_mat.set_shader_parameter("zenith", zen)
		sky_mat.set_shader_parameter("middle", sk[1])
		sky_mat.set_shader_parameter("horizon", hor)
		sky_mat.set_shader_parameter("glow", sk[3])
		sky_mat.set_shader_parameter("cloud_lit", sk[4])
		sky_mat.set_shader_parameter("cloud_dark", sk[5])
		sky_mat.set_shader_parameter("sun_col", sun_c)
		sky_mat.set_shader_parameter("fog_col", fogc)
		sky_mat.set_shader_parameter("night", night)
		var sun_k := Core.sstep(-0.04, 0.35, e)
		sky_mat.set_shader_parameter("ground", (air.bounce as Vector3) * (sun_c * sun_k * 1.3 + hor * 0.55))
	sun.look_at_from_position(Vector3.ZERO, -sd if sd.y > -0.05 else -Vector3(sd.x, 0.05, sd.z), Vector3.UP)
	sun.light_color = lin(sun_c)
	# three.js lights are physically based (a Lambert surface takes intensity / pi); Godot's energy is that quotient
	sun.light_energy = (0.25 + 3.4 * Core.sstep(-0.02, 0.25, e)) * Core.sstep(-0.1, -0.02, e) / PI
	# A sun that casts no shadow (Low) stays switched on at night at zero strength: switching it off changed every
	# material's lighting shader, and the first nightfall froze the game for seconds while they all rebuilt. A shadowed
	# sun is drawn in its own pass, so turning it off is cheap, and saves its shadow maps all night.
	sun.visible = sun.light_energy > 0.01 or not sun.shadow_enabled
	moon.look_at_from_position(Vector3.ZERO, -md, Vector3.UP)
	moon.light_energy = 0.85 * night / PI   # JS: moonlight strong enough to read the ground by
	# the JS hemisphere light (sky colour over warm ground, 0.42-0.85) plus its low bounce light
	var hemi := lerpf(0.42, 0.85, Core.sstep(-0.3, 0.2, e))
	var hs := zen.lerp(Vector3(0.8, 0.88, 1.0), 0.55 * day + 0.36)
	if float(Core.MAP.get("aurora", 0)) > 0: hs = hs.lerp(Vector3(0.25, 0.9, 0.5), 0.18 * float(Core.MAP.aurora) * night)
	var amb := hs * 0.6 + Vector3(0.55, 0.42, 0.3) * 0.4
	env.ambient_light_color = lin(amb)
	# low sun: more fill, so shade keeps its colour instead of going black
	var low := Core.sstep(-0.32, -0.04, e) * (1.0 - Core.sstep(0.10, 0.45, e))
	env.ambient_light_energy = ((hemi + 0.35 * day) / PI * 1.9 + 0.35 * low) * (1.0 - under_k * 0.85)
	sun.light_energy *= 1.0 - under_k
	Viewmodel.light(day, night, under_k)
	env.fog_density = air.fog * lerpf(1.0, 0.45, night)
	env.fog_light_color = lin(fogc)
	env.tonemap_exposure = lerpf(lerpf(air.exp, 1.05, low), 2.3, Core.sstep(-0.03, -0.2, e))
	if plants: plants.tick(time_s)
	if weather:
		var gl := sun_c * Core.sstep(-0.04, 0.35, e) * 0.75 + hor * 0.55 + zen * 0.25
		weather.tick(dt, gl, night, under_k, [terrain_mat, strip_mat])
	PFX.sync()

## three.js colours set with setRGB are linear; Godot light/ambient/fog colours are sRGB and converted to linear,
## so hand Godot the sRGB encoding of the JS value to land on the same linear colour.
static func lin(v: Vector3) -> Color:
	return Color(maxf(v.x, 0.0), maxf(v.y, 0.0), maxf(v.z, 0.0)).linear_to_srgb()

func is_night() -> bool:
	return sun_dir_for(tod).y < -0.05

# ---------------------------------------------------------------- terrain
## How each map's ground reads (shaders/terrain.gdshader); colours are linear light. The materials themselves are drawn
## by tools/gen_ground.py.
const GROUND := {
	"desert": {"rock_col": Vector3(0.27, 0.155, 0.10), "track_col": Vector3(0.27, 0.165, 0.095), "track_mix": 0.7, "blow_col": Vector3(0.62, 0.50, 0.36)},
	"antarctic": {"rock_col": Vector3(0.075, 0.075, 0.085), "track_col": Vector3(0.34, 0.38, 0.44), "track_mix": 0.7, "ice": 1.0, "blow_col": Vector3(0.70, 0.74, 0.80)},
	"jungle": {"rock_col": Vector3(0.105, 0.098, 0.08), "track_col": Vector3(0.15, 0.062, 0.032), "track_mix": 0.85, "wet": 1.0},
	"tundra": {"rock_col": Vector3(0.12, 0.12, 0.13), "track_col": Vector3(0.13, 0.112, 0.095), "track_mix": 0.75, "ice": 1.0, "snow_cover": 1.0, "snow_col": Vector3(0.50, 0.53, 0.565), "blow_col": Vector3(0.66, 0.70, 0.75)},
}
var strip_mat: ShaderMaterial   # the same ground for the crash furrow, which carries its own colour
var _scorch: Array = []         # burnt patches: Vector4(x, z, radius, strength), newest last

func _add_scorch(at: Vector3, r: float) -> void:
	_scorch.append(Vector4(at.x, at.z, r * 1.15, 0.85))
	if _scorch.size() > 8: _scorch.pop_front()
	var a := _scorch.duplicate()
	while a.size() < 8: a.append(Vector4.ZERO)
	for m in [terrain_mat, strip_mat]:
		m.set_shader_parameter("scorch", a)
		m.set_shader_parameter("scorch_n", _scorch.size())

func _build_terrain() -> void:
	terrain_mat = ShaderMaterial.new()
	terrain_mat.shader = load("res://shaders/terrain.gdshader")
	var id := Core.map_id
	var lk: Dictionary = GROUND[id]
	terrain_mat.set_shader_parameter("mat_a", load("res://textures/ground/%s_a.webp" % id))
	terrain_mat.set_shader_parameter("mat_n", load("res://textures/ground/%s_n.webp" % id))
	terrain_mat.set_shader_parameter("tint_map", load("res://data/%s_ground.png" % id))
	terrain_mat.set_shader_parameter("mask_map", load("res://data/%s_mask.png" % id))
	terrain_mat.set_shader_parameter("pack", load("res://textures/ground_pack.png"))
	terrain_mat.set_shader_parameter("half_map", Core.HALF)
	for k in lk: terrain_mat.set_shader_parameter(k, lk[k])
	_scorch.clear()
	strip_mat = terrain_mat.duplicate()
	strip_mat.set_shader_parameter("strip", 1.0)
	for cz in CHN:
		for cx in CHN:
			var mi := MeshInstance3D.new()
			mi.material_override = terrain_mat
			add_child(mi)
			var ch := {"cx": cx, "cz": cz, "mi": mi}
			chunks.append(ch)
			_fill_chunk(ch)

## Distant ground in fewer triangles: each chunk's mesh also carries index lists that skip vertices (every 2nd, 4th, 8th),
## and the renderer picks one by how far the chunk is: a list is used only once its error is under a pixel on screen.
## The rim of a chunk keeps every vertex in every list, so neighbours at different detail meet without cracks.
const LOD_STEPS := [2, 4, 8]
const LOD_CELL_PX := 12.0   # a coarser cell may cover at most this many pixels (the ground's colour is per vertex)
static var _grids := {}
static func _grid_idx(st: int) -> PackedInt32Array:
	if _grids.has(st): return _grids[st]
	var CV := CS + 1
	var idx := PackedInt32Array()
	var lo := 0 if st == 1 else st
	for j in range(lo, CS - lo, st):
		for i in range(lo, CS - lo, st):
			var a := j * CV + i
			idx.append_array([a, a + st, a + st * CV, a + st, a + st * CV + st, a + st * CV])
	if st > 1:
		# the band round the rim: full-detail vertices along the outside joined to the coarse square inside
		for side in 4:
			var at := func(u: int, v: int) -> int:   # u along the side, v in from the rim
				match side:
					0: return v * CV + u
					1: return u * CV + CS - v
					2: return (CS - v) * CV + CS - u
				return (CS - u) * CV + v
			var o := 0; var n := st
			while o < CS or n < CS - st:
				# step whichever edge is behind (the outer one runs st further at both ends)
				if n >= CS - st or (o < CS and o + 1 <= n + st / 2):
					idx.append_array([at.call(o, 0), at.call(o + 1, 0), at.call(n, st)]); o += 1
				else:
					idx.append_array([at.call(o, 0), at.call(n + st, st), at.call(n, st)]); n += st
	_grids[st] = idx
	return idx

## How far (m) the ground of the chunk at grid x0, z0 strays from its mesh with every st-th vertex, measured halfway
## along the coarse edges, and never less than keeps a coarse cell within LOD_CELL_PX.
func _lod_error(x0: int, z0: int, st: int) -> float:
	var H := Core.H
	var NV := Core.NV
	var h := st / 2
	var e := st * Core.CELL / LOD_CELL_PX
	for j in range(0, CS, st):
		for i in range(0, CS, st):
			var g := (z0 + j) * NV + x0 + i
			var a := H[g]
			e = maxf(e, maxf(absf(H[g + h] - (a + H[g + st]) * 0.5), absf(H[g + h * NV] - (a + H[g + st * NV]) * 0.5)))
	return e

func _fill_chunk(ch: Dictionary) -> void:
	var CV := CS + 1
	var H := Core.H
	var NV := Core.NV
	var N := Core.N
	var CELL := Core.CELL
	var HALF := Core.HALF
	var col := Core.COLMAP.get_data()
	var bio := Core.BIO
	var verts := PackedVector3Array(); verts.resize(CV * CV)
	var norms := PackedVector3Array(); norms.resize(CV * CV)
	var tans := PackedFloat32Array(); tans.resize(CV * CV * 4)
	var cols := PackedColorArray(); cols.resize(CV * CV)
	for j in CV:
		for i in CV:
			var gx: int = ch.cx * CS + i
			var gz: int = ch.cz * CS + j
			var g := gz * NV + gx
			var o := j * CV + i
			verts[o] = Vector3(gx * CELL - HALF, H[g], gz * CELL - HALF)
			var hl := H[gz * NV + maxi(gx - 1, 0)]
			var hr := H[gz * NV + mini(gx + 1, N)]
			var hu := H[maxi(gz - 1, 0) * NV + gx]
			var hd := H[mini(gz + 1, N) * NV + gx]
			norms[o] = Vector3(hl - hr, 2.0 * CELL, hu - hd).normalized()
			var t := Vector3(2.0 * CELL, hr - hl, 0).normalized()
			tans[o * 4] = t.x; tans[o * 4 + 1] = t.y; tans[o * 4 + 2] = t.z; tans[o * 4 + 3] = 1.0
			cols[o] = Color(col[g * 3] / 255.0, col[g * 3 + 1] / 255.0, col[g * 3 + 2] / 255.0, bio[g] / 7.0)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TANGENT] = tans
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = _grid_idx(1)
	var lods := {}
	for st in LOD_STEPS: lods[_lod_error(ch.cx * CS, ch.cz * CS, st)] = _grid_idx(st)
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], lods)
	(ch.mi as MeshInstance3D).mesh = m

## Re-mesh chunks touched by a deformation (crash craters), scorching the colour map under it.
func refresh_rect(r: Rect2i, scorch_at := Vector3.INF, scorch_r := 0.0) -> void:
	if scorch_at != Vector3.INF:
		_add_scorch(scorch_at, scorch_r)
		for j in range(r.position.y, r.end.y + 1):
			for i in range(r.position.x, r.end.x + 1):
				var x := i * Core.CELL - Core.HALF
				var z := j * Core.CELL - Core.HALF
				var k := Vector2(x - scorch_at.x, z - scorch_at.z).length() / scorch_r
				if k < 1.3:
					var c := Core.COLMAP.get_pixel(i, j)
					var s := 1.0 - 0.55 * (1.0 - k / 1.3)
					Core.COLMAP.set_pixel(i, j, Color(c.r * s, c.g * s, c.b * s))
	if G.craft and is_instance_valid(G.craft) and G.craft.has_method("drape_scar"): G.craft.drape_scar(r)
	for ch in chunks:
		if ch.cx * CS <= r.end.x + 1 and (ch.cx + 1) * CS >= r.position.x - 1 and ch.cz * CS <= r.end.y + 1 and (ch.cz + 1) * CS >= r.position.y - 1:
			_fill_chunk(ch)

# ---------------------------------------------------------------- vegetation (scripts/plants.gd)
## Streams the near-ground plants round the player.
func update_grass(p: Vector3, budget: int = 2) -> void:
	if plants: plants.update_near(p, budget)
