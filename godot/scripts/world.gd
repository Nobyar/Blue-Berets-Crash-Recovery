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
var under_k := 0.0   # 1 while the player is underground: sky light and sun fade out
var colliders := []   # [center Vector3, half extents Vector3, yaw] boxes for props that block movement

func build(map_id: String) -> void:
	Core.set_map(map_id)
	Core.load_terrain()
	tod = Core.MAP.tod
	var t := Time.get_ticks_msec()
	_build_env(); print("env ", Time.get_ticks_msec() - t); t = Time.get_ticks_msec()
	_build_terrain(); print("terrain ", Time.get_ticks_msec() - t); t = Time.get_ticks_msec()
	plants = load("res://scripts/plants.gd").new()
	add_child(plants)
	plants.build(map_id); print("plants ", Time.get_ticks_msec() - t); t = Time.get_ticks_msec()
	bunker = load("res://scripts/bunker.gd").new()
	add_child(bunker)
	bunker.build(map_id); print("bunker ", Time.get_ticks_msec() - t); t = Time.get_ticks_msec()
	_place_boulders(map_id)

# ---------------------------------------------------------------- big boulders (PR 44)
## BOULDER + placeBoulders() in 02_world.js: eight big boulders per map, placed fresh each deploy, kept off the
## FOB-to-crash route, the crash area, the trails and each other, on ground that isn't lakebed / gravel / mud. Each has
## a collider, so they stop the player and the trucks and give the aliens real cover.
const BOULDER := {"n": 8, "s": [2.4, 3.8], "route": 160.0, "area": 320.0, "trail": 50.0, "gap": 350.0}
var boulders: Array = []

static func trail_dist(x: float, z: float) -> float:
	var best := 1e9
	for pts in Core.TRAILS:
		for i in pts.size() - 1:
			var ax: float = pts[i][0]; var az: float = pts[i][1]
			if absf(x - ax) > 80 and absf(z - az) > 80: continue
			var dx: float = pts[i + 1][0] - ax; var dz: float = pts[i + 1][1] - az
			var t := clampf(((x - ax) * dx + (z - az) * dz) / maxf(dx * dx + dz * dz, 1e-6), 0.0, 1.0)
			best = minf(best, Vector2(x - ax - dx * t, z - az - dz * t).length())
	return best

func _place_boulders(map_id: String) -> void:
	boulders.clear()
	var col: Array = {"desert": [0.6, 0.42, 0.32], "antarctic": [0.3, 0.3, 0.35], "jungle": [0.34, 0.38, 0.28]}.get(map_id, [0.5, 0.5, 0.52])
	var F: Vector3 = Core.LM.fob
	var A: Vector3 = Core.AREA
	var ax := A.x - F.x; var az := A.z - F.z; var al2 := ax * ax + az * az
	var rng := RandomNumberGenerator.new(); rng.randomize()
	var tries := 0
	var lo := -Core.EDGE + 60.0; var hi := Core.EDGE - 60.0
	while boulders.size() < BOULDER.n and tries < 4000:
		tries += 1
		var x := rng.randf_range(lo, hi); var z := rng.randf_range(lo, hi)
		var b := Core.biome_at(x, z)
		if b == 2 or b == 4 or b == 6 or Core.in_pad(x, z, 1.4): continue
		var t := clampf(((x - F.x) * ax + (z - F.z) * az) / al2, 0.0, 1.0)
		if Vector2(x - F.x - ax * t, z - F.z - az * t).length() < BOULDER.route or Vector2(x - A.x, z - A.z).length() < BOULDER.area: continue
		if trail_dist(x, z) < BOULDER.trail: continue
		var near := false
		for o in boulders: if Vector2(o.x - x, o.z - z).length() < BOULDER.gap: near = true; break
		if near: continue
		var sc := rng.randf_range(BOULDER.s[0], BOULDER.s[1])
		var y := Core.height_at(x, z) - 0.3 * sc
		var mi := MeshInstance3D.new()
		mi.mesh = Mk.rock_mesh(rng.randi(), 1.0, 0.85)
		var v := rng.randf_range(0.8, 1.05)
		mi.material_override = Mk.rock(Color(col[0] * v, col[1] * v, col[2] * v).linear_to_srgb())
		mi.position = Vector3(x, y, z)
		mi.rotation = Vector3(rng.randf_range(-0.25, 0.25), rng.randf_range(0, TAU), rng.randf_range(-0.25, 0.25))
		mi.scale = Vector3(sc, sc * rng.randf_range(0.8, 1.05), sc)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)
		var hw := sc * 0.7
		colliders.append({"x": x, "z": z, "hw": hw, "hd": hw, "cs": 1.0, "sn": 0.0, "rad": Vector2(hw, hw).length(), "y0": y - 1.0, "y1": y + sc * 0.9})
		boulders.append({"x": x, "z": z, "r": sc})
	print("boulders %d (%d tries)" % [boulders.size(), tries])

# ---------------------------------------------------------------- environment, sky, light
func _build_env() -> void:
	var M: Dictionary = Core.MAP
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	sky_mat.set_shader_parameter("haze", Vector3(M.haze[0], M.haze[1], M.haze[2]))
	sky_mat.set_shader_parameter("cloud_cov", M.cloud)
	sky_mat.set_shader_parameter("aurora", float(M.aurora))
	sky_mat.set_shader_parameter("pack", load("res://textures/ground_pack.png"))
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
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
	env.fog_density = 0.00028 * M.fog
	env.fog_sky_affect = 0.25
	env.fog_sun_scatter = 0.35
	env.fog_aerial_perspective = 0.4
	env.fog_height_density = 0.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.08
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

## Sky colours, sun, ambient and fog from the time of day, as updateEnv() sets them (clear weather).
func update_time(dt: float) -> void:
	time_s += dt
	tod = fposmod(tod + dt * TIME_SCALE / 3600.0, 24.0)
	var sd := sun_dir_for(tod)
	var md := Vector3(0.35, 0.72, -0.6).normalized()
	var e := sd.y
	var day := Core.sstep(-0.1, 0.22, e)
	var night := 1.0 - Core.sstep(-0.3, -0.04, e)
	var gold := exp(-(e * e) / 0.035) * Core.sstep(-0.25, 0.0, e)
	var hot := Core.sstep(0.5, 1.0, e)
	var zen := Vector3(lerpf(0.0015, lerpf(0.12, 0.3, hot), day), lerpf(0.0025, lerpf(0.3, 0.5, hot), day), lerpf(0.007, lerpf(0.78, 0.85, hot), day))
	var hor := Vector3(lerpf(0.006, 0.72, day) + gold * 0.9, lerpf(0.008, 0.78, day) + gold * 0.3, lerpf(0.018, 0.86, day) * (1.0 - gold * 0.5))
	var sun_c := Vector3(1.0, lerpf(0.42, 0.96, Core.sstep(0.0, 0.45, e)), lerpf(0.16, 0.88, Core.sstep(0.0, 0.5, e)))
	var hz: Array = Core.MAP.haze
	var dust := Vector3(hz[0], hz[1], hz[2]) * lerpf(0.035, 1.0, day)
	var fog_mul: float = Core.MAP.fog
	var fogc := hor.lerp(dust, clampf(0.15 + (0.35 if fog_mul > 4 else 0.0), 0.0, 1.0))
	sky_mat.set_shader_parameter("sun_dir", sd)
	sky_mat.set_shader_parameter("moon_dir", md)
	sky_mat.set_shader_parameter("time_s", time_s)
	sky_mat.set_shader_parameter("zenith", zen)
	sky_mat.set_shader_parameter("horizon", hor)
	sky_mat.set_shader_parameter("sun_col", sun_c)
	sky_mat.set_shader_parameter("fog_col", fogc)
	sky_mat.set_shader_parameter("night", night)
	sun.look_at_from_position(Vector3.ZERO, -sd if sd.y > -0.05 else -Vector3(sd.x, 0.05, sd.z), Vector3.UP)
	sun.light_color = lin(sun_c)
	# three.js lights are physically based (a Lambert surface takes intensity / pi); Godot's energy is that quotient
	sun.light_energy = (0.25 + 3.4 * Core.sstep(-0.02, 0.25, e)) * Core.sstep(-0.1, -0.02, e) / PI
	sun.visible = sun.light_energy > 0.01
	moon.look_at_from_position(Vector3.ZERO, -md, Vector3.UP)
	moon.light_energy = 0.85 * night / PI   # JS: moonlight strong enough to read the ground by
	# the JS hemisphere light (sky colour over warm ground, 0.42-0.85) plus its low bounce light
	var hemi := lerpf(0.42, 0.85, Core.sstep(-0.3, 0.2, e))
	var hs := zen.lerp(Vector3(0.8, 0.88, 1.0), 0.55 * day + 0.36)
	if float(Core.MAP.get("aurora", 0)) > 0: hs = hs.lerp(Vector3(0.25, 0.9, 0.5), 0.18 * float(Core.MAP.aurora) * night)
	var amb := hs * 0.6 + Vector3(0.55, 0.42, 0.3) * 0.4
	env.ambient_light_color = lin(amb)
	env.ambient_light_energy = (hemi + 0.35 * day) / PI * (1.0 - under_k * 0.85)
	sun.light_energy *= 1.0 - under_k
	# FogExp2 (JS, clear weather 0.00005 x the map's fog factor) matched to Godot's exponential fog at half visibility
	env.fog_density = 0.00005 * fog_mul * 0.83
	env.fog_light_color = lin(fogc)
	env.tonemap_exposure = lerpf(1.0, 2.3, Core.sstep(-0.05, -0.3, e))
	if plants: plants.tick(time_s)

## three.js colours set with setRGB are linear; Godot light/ambient/fog colours are sRGB and converted to linear,
## so hand Godot the sRGB encoding of the JS value to land on the same linear colour.
static func lin(v: Vector3) -> Color:
	return Color(maxf(v.x, 0.0), maxf(v.y, 0.0), maxf(v.z, 0.0)).linear_to_srgb()

func is_night() -> bool:
	return sun_dir_for(tod).y < -0.05

# ---------------------------------------------------------------- terrain
func _build_terrain() -> void:
	terrain_mat = ShaderMaterial.new()
	terrain_mat.shader = load("res://shaders/terrain.gdshader")
	terrain_mat.set_shader_parameter("pack", load("res://textures/ground_pack.png"))
	terrain_mat.set_shader_parameter("gnorm", load("res://textures/ground_n.png"))
	terrain_mat.set_shader_parameter("rpack", load("res://textures/rock_pack.png"))
	terrain_mat.set_shader_parameter("rnorm", load("res://textures/rock_n.png"))
	var M: Dictionary = Core.MAP
	terrain_mat.set_shader_parameter("rock_col", Vector3(M.rock[0], M.rock[1], M.rock[2]))
	terrain_mat.set_shader_parameter("strata", M.strata)
	terrain_mat.set_shader_parameter("ripple", 1.0 if Core.map_id in ["desert", "antarctic"] else 0.2)
	terrain_mat.set_shader_parameter("ice", 1.0 if Core.map_id in ["antarctic", "tundra"] else 0.0)
	terrain_mat.set_shader_parameter("wet", 1.0 if Core.map_id == "jungle" else 0.0)
	terrain_mat.set_shader_parameter("litter", 1.0 if Core.map_id == "jungle" else (0.35 if Core.map_id == "tundra" else 0.0))
	terrain_mat.set_shader_parameter("snow_cover", 0.6 if Core.map_id == "tundra" else 0.0)
	for cz in CHN:
		for cx in CHN:
			var mi := MeshInstance3D.new()
			mi.material_override = terrain_mat
			add_child(mi)
			var ch := {"cx": cx, "cz": cz, "mi": mi}
			chunks.append(ch)
			_fill_chunk(ch)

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
	var idx := PackedInt32Array()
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
	for j in CS:
		for i in CS:
			var a := j * CV + i
			var b := a + 1
			var c := a + CV
			var d := c + 1
			idx.append_array([a, b, c, b, d, c])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TANGENT] = tans
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	(ch.mi as MeshInstance3D).mesh = m

## Re-mesh chunks touched by a deformation (crash craters), scorching the colour map under it.
func refresh_rect(r: Rect2i, scorch_at := Vector3.INF, scorch_r := 0.0) -> void:
	if scorch_at != Vector3.INF:
		for j in range(r.position.y, r.end.y + 1):
			for i in range(r.position.x, r.end.x + 1):
				var x := i * Core.CELL - Core.HALF
				var z := j * Core.CELL - Core.HALF
				var k := Vector2(x - scorch_at.x, z - scorch_at.z).length() / scorch_r
				if k < 1.3:
					var c := Core.COLMAP.get_pixel(i, j)
					var s := 1.0 - 0.55 * (1.0 - k / 1.3)
					Core.COLMAP.set_pixel(i, j, Color(c.r * s, c.g * s, c.b * s))
	for ch in chunks:
		if ch.cx * CS <= r.end.x + 1 and (ch.cx + 1) * CS >= r.position.x - 1 and ch.cz * CS <= r.end.y + 1 and (ch.cz + 1) * CS >= r.position.y - 1:
			_fill_chunk(ch)

# ---------------------------------------------------------------- vegetation (scripts/plants.gd)
## Streams the near-ground plants round the player.
func update_grass(p: Vector3, budget: int = 2) -> void:
	if plants: plants.update_near(p, budget)
