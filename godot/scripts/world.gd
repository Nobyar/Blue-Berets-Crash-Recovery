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
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.05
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
	env.fog_height = 30.0
	env.fog_height_density = 0.004 * M.fog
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
	moon.light_color = Color(0.55, 0.65, 0.95)
	moon.shadow_enabled = false
	moon.light_energy = 0.0
	add_child(moon)
	update_time(0.0)

## Sun position from the time of day (same idea as the JS: low sun late afternoon, night after ~19:30).
func sun_dir_for(t: float) -> Vector3:
	# day 06:00-18:90 (sunset ~18:54); the night half runs the other 11.1 h
	var a := (t - 6.0) / 12.9 * PI if t >= 6.0 and t <= 18.9 else PI + fposmod(t - 18.9, 24.0) / 11.1 * PI
	var el := sin(a) * 0.62                    # elevation proxy (low sun all afternoon)
	var az := a * 0.5 + 2.2                    # sweeps across the southern/western sky
	return Vector3(cos(az) * cos(asin(clampf(el, -1, 1))), el, sin(az) * cos(asin(clampf(el, -1, 1)))).normalized()

func update_time(dt: float) -> void:
	time_s += dt
	tod = fposmod(tod + dt * TIME_SCALE / 3600.0, 24.0)
	var sd := sun_dir_for(tod)
	var md := Vector3(0.35, 0.72, -0.6).normalized()
	sky_mat.set_shader_parameter("sun_dir", sd)
	sky_mat.set_shader_parameter("moon_dir", md)
	sky_mat.set_shader_parameter("time_s", time_s)
	var day := Core.sstep(-0.1, 0.18, sd.y)
	var warm := 1.0 - Core.sstep(0.02, 0.45, sd.y)
	sun.look_at_from_position(Vector3.ZERO, -sd if sd.y > -0.05 else -Vector3(sd.x, 0.05, sd.z), Vector3.UP)
	sun.light_color = Color(1.0, 0.93, 0.85).lerp(Color(1.0, 0.58, 0.3), warm)
	sun.light_energy = 2.4 * Core.sstep(-0.04, 0.12, sd.y)
	sun.visible = sun.light_energy > 0.01
	moon.look_at_from_position(Vector3.ZERO, -md, Vector3.UP)
	moon.light_energy = 0.22 * (1.0 - day)
	env.ambient_light_energy = lerpf(0.55, 1.0, day) * (1.0 - under_k * 0.85)
	sun.light_energy *= 1.0 - under_k
	var hz: Array = Core.MAP.haze
	var fogc := Color(hz[0], hz[1], hz[2])
	fogc = fogc.lerp(Color(1.0, 0.6, 0.38), warm * 0.45 * day)
	env.fog_light_color = fogc.lerp(Color(0.02, 0.025, 0.04), 1.0 - day)
	env.tonemap_exposure = lerpf(1.6, 1.05, day)
	if plants: plants.tick(time_s)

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
