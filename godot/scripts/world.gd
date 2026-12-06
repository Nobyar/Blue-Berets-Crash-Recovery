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
var foliage_mats: Array[ShaderMaterial] = []
var grass_mm: MultiMeshInstance3D
var grass_center := Vector2i(999999, 999999)
var grass_on := true
var colliders := []   # [center Vector3, half extents Vector3, yaw] boxes for props that block movement

func build(map_id: String) -> void:
	Core.set_map(map_id)
	Core.load_terrain()
	tod = Core.MAP.tod
	var t := Time.get_ticks_msec()
	_build_env(); print("env ", Time.get_ticks_msec() - t); t = Time.get_ticks_msec()
	_build_terrain(); print("terrain ", Time.get_ticks_msec() - t); t = Time.get_ticks_msec()
	_build_rocks(); print("rocks ", Time.get_ticks_msec() - t); t = Time.get_ticks_msec()
	_build_vegetation(); print("veg ", Time.get_ticks_msec() - t); t = Time.get_ticks_msec()
	_build_grass()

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
	env.glow_intensity = 0.55
	env.glow_strength = 1.0
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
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
	env.ambient_light_energy = lerpf(0.55, 1.0, day)
	var hz: Array = Core.MAP.haze
	var fogc := Color(hz[0], hz[1], hz[2])
	fogc = fogc.lerp(Color(1.0, 0.6, 0.38), warm * 0.45 * day)
	env.fog_light_color = fogc.lerp(Color(0.02, 0.025, 0.04), 1.0 - day)
	env.tonemap_exposure = lerpf(1.6, 1.05, day)
	for m in foliage_mats: m.set_shader_parameter("time_s", time_s)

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

# ---------------------------------------------------------------- rocks and vegetation
func _scatter_ok(x: float, z: float) -> bool:
	if absf(x) > Core.EDGE or absf(z) > Core.EDGE: return false
	if Core.in_pad(x, z, 1.1): return false
	var b := Core.biome_at(x, z)
	return b != 4 and b != 6

func _mm(mesh: Mesh, xforms: Array, vis_end: float, shadows: bool = true, colors: Array = []) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors.size() > 0
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		if colors.size() > 0: mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.visibility_range_end = vis_end
	mmi.visibility_range_end_margin = vis_end * 0.1
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi

func _build_rocks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var rk: Array = Core.MAP.rock
	var rmat := Mk.rock(Color(rk[0] * 1.25, rk[1] * 1.25, rk[2] * 1.25))
	var meshes := []
	for s in 4:
		var m := Mk.rock_mesh(100 + s, 1.0, 0.55 + 0.1 * s)
		m.surface_set_material(0, rmat)
		meshes.append(m)
	# rocks gathered by terrain chunk group (4x4 groups) so each group can be culled by distance
	var G := 4
	var span := Core.N * Core.CELL / G
	for gz in G:
		for gx in G:
			var lists := [[], [], [], []]
			for n in 700:
				var x := -Core.HALF + (gx + rng.randf()) * span
				var z := -Core.HALF + (gz + rng.randf()) * span
				if not _scatter_ok(x, z): continue
				var nrm := Core.normal_at(x, z)
				var steep := 1.0 - nrm.y
				if rng.randf() > 0.25 + steep * 3.0: continue
				var sc := rng.randf_range(0.25, 1.1) * (1.0 + steep * 2.5)
				if rng.randf() < 0.04: sc *= 2.4
				var y := Core.height_at(x, z) - sc * 0.15
				var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc * rng.randf_range(0.8, 1.4), sc, sc * rng.randf_range(0.8, 1.3)))
				var up := nrm.lerp(Vector3.UP, 0.5).normalized()
				b = Basis(Quaternion(Vector3.UP, up)) * b
				lists[rng.randi() % 4].append(Transform3D(b, Vector3(x, y, z)))
			for s in 4:
				if lists[s].size() > 0: _mm(meshes[s], lists[s], 650.0)

func _foliage_mat(card: bool, a: Color, b: Color, sway: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/foliage.gdshader")
	m.set_shader_parameter("card", load("res://textures/grass_card.png"))
	m.set_shader_parameter("use_card", card)
	m.set_shader_parameter("tint_a", Vector3(a.r, a.g, a.b))
	m.set_shader_parameter("tint_b", Vector3(b.r, b.g, b.b))
	m.set_shader_parameter("sway", sway)
	foliage_mats.append(m)
	return m

## A clump of lumpy blobs (shrub, canopy).
func _blob_mesh(seed: int, n: int, spread: Vector3, r: Vector2, lift: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var rr := rng.randf_range(r.x, r.y)
		var m := Mk.rock_mesh(seed * 31 + i, rr, 0.8)
		var c := Vector3(rng.randf_range(-1, 1) * spread.x, lift + rng.randf_range(0, 1) * spread.y, rng.randf_range(-1, 1) * spread.z)
		var shade := rng.randf_range(0.75, 1.15)
		st.set_color(Color(shade, shade, shade))
		st.append_from(m, 0, Transform3D(Basis.IDENTITY, c))
	st.generate_normals()
	return st.commit()

## Shrub: crossed leafy cards in a dome, a couple tilted outward.
func _shrub_mesh(seed: int, k: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 5
	for c in n:
		var a := c * PI / n + rng.randf() * 0.3
		var w := rng.randf_range(1.1, 1.5) * k
		var h := rng.randf_range(0.8, 1.1) * k
		var tilt := rng.randf_range(-0.25, 0.25)
		var dx := Vector3(cos(a), 0, sin(a)) * w * 0.5
		var up := Vector3(sin(a) * tilt, 1, -cos(a) * tilt).normalized() * h
		var p := [-dx, dx, dx + up, -dx + up]
		var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		var nrm := Vector3(-sin(a), 0.6, cos(a)).normalized()
		for q in [0, 1, 2, 0, 2, 3]:
			st.set_color(Color.WHITE)
			st.set_normal(nrm)
			st.set_uv(uv[q])
			st.add_vertex(p[q])
	return st.commit()

func _grass_card_mesh(w: float, h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var a := k * PI / 3.0
		var dx := Vector3(cos(a), 0, sin(a)) * w * 0.5
		var p := [-dx, dx, dx + Vector3(0, h, 0), -dx + Vector3(0, h, 0)]
		var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for q in [0, 1, 2, 0, 2, 3]:
			st.set_color(Color.WHITE)
			st.set_normal(Vector3.UP)
			st.set_uv(uv[q])
			st.add_vertex(p[q])
	return st.commit()

func _tree_mesh(kind: String, seed: int) -> ArrayMesh:
	var root := Node3D.new()
	var bark := Mk.mat(Color(0.25, 0.2, 0.15), 0.95)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var leaf: Material
	if kind == "jungle":
		var h := rng.randf_range(16, 28)
		bark = Mk.mat(Color(0.16, 0.13, 0.1), 0.95)
		Mk.cyl(root, 0.25, 0.55, h, bark, Vector3(0, h / 2, 0), Vector3.ZERO, 8)
		for r in 3:  # buttress roots
			var a := TAU * r / 3 + rng.randf()
			Mk.box(root, Vector3(0.12, 1.6, 1.1), bark, Vector3(cos(a) * 0.45, 0.7, sin(a) * 0.45), Vector3(0, -a, 0))
		leaf = _foliage_mat(false, Color(0.09, 0.2, 0.05), Color(0.17, 0.29, 0.07), 0.02)
		for tier in 3:
			var can := MeshInstance3D.new()
			var sc := 1.0 - tier * 0.25
			can.mesh = _blob_mesh(seed * 7 + tier, 6, Vector3(5.5, 1.6, 5.5) * sc, Vector2(2.0, 3.4) * sc, h - 4.0 + tier * 3.0)
			can.material_override = leaf
			root.add_child(can)
			if tier < 2:
				Mk.cyl(root, 0.06, 0.12, 4.5, bark, Vector3(rng.randf_range(-2, 2), h - 5.0 + tier * 3.0, rng.randf_range(-2, 2)), Vector3(rng.randf_range(-0.9, 0.9), 0, rng.randf_range(-0.9, 0.9)), 5)
	else:  # tundra larch: trunk + stacked cones
		var h := rng.randf_range(8, 15)
		Mk.cyl(root, 0.08, 0.25, h, bark, Vector3(0, h / 2, 0), Vector3.ZERO, 7)
		leaf = _foliage_mat(false, Color(0.2, 0.26, 0.14), Color(0.32, 0.3, 0.15), 0.015)
		for k in 5:
			var t := float(k) / 5.0
			var r := lerpf(2.4, 0.6, t)
			var cone := Mk.cyl(root, 0.05, r, h * 0.28, leaf, Vector3(0, h * (0.3 + t * 0.62), 0), Vector3.ZERO, 9)
	var m := Mk.merge(root)
	root.free()
	return m

func _build_vegetation() -> void:
	var veg: String = Core.MAP.veg
	if veg == "none": return
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var G := 8
	var span := Core.N * Core.CELL / G
	if veg == "desert" or veg == "tundra" or veg == "jungle":
		# shrubs
		var sh_mat: ShaderMaterial
		if veg == "desert": sh_mat = _foliage_mat(false, Color(0.5, 0.52, 0.36), Color(0.58, 0.56, 0.4), 0.06)
		elif veg == "tundra": sh_mat = _foliage_mat(false, Color(0.42, 0.36, 0.24), Color(0.5, 0.4, 0.26), 0.06)
		else: sh_mat = _foliage_mat(false, Color(0.2, 0.36, 0.1), Color(0.28, 0.42, 0.12), 0.06)
		var shrubs := []
		sh_mat.set_shader_parameter("card", load("res://textures/shrub_card.png"))
		sh_mat.set_shader_parameter("use_card", true)
		for s in 3:
			var m := _shrub_mesh(50 + s, 2.4 if veg == "jungle" else 1.0)
			m.surface_set_material(0, sh_mat)
			shrubs.append(m)
		var per: int = {"desert": 900, "tundra": 500, "jungle": 2600}[veg]
		for gz in G:
			for gx in G:
				var lists := [[], [], []]
				for n in per:
					var x := -Core.HALF + (gx + rng.randf()) * span
					var z := -Core.HALF + (gz + rng.randf()) * span
					if not _scatter_ok(x, z): continue
					var b := Core.biome_at(x, z)
					if b == 2 and veg != "jungle": continue
					if Core.normal_at(x, z).y < 0.85: continue
					var sc := rng.randf_range(0.6, 1.5)
					lists[rng.randi() % 3].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc * rng.randf_range(0.7, 1.2), sc)), Vector3(x, Core.height_at(x, z) - 0.1, z)))
				for s in 3:
					if lists[s].size() > 0: _mm(shrubs[s], lists[s], 380.0)
	if veg == "jungle" or veg == "tundra":
		var trees := []
		for s in 3: trees.append(_tree_mesh(veg, 900 + s))
		var per_t := 1500 if veg == "jungle" else 260
		for gz in G:
			for gx in G:
				var lists := [[], [], []]
				for n in per_t:
					var x := -Core.HALF + (gx + rng.randf()) * span
					var z := -Core.HALF + (gz + rng.randf()) * span
					if not _scatter_ok(x, z): continue
					if Core.biome_at(x, z) == 2: continue
					if Core.normal_at(x, z).y < 0.8: continue
					# keep the FOB-to-crash corridor open so the craft can be seen from the base
					var ax: float = Core.SITES.area[0]
					var az: float = Core.SITES.area[1]
					if Vector2(x - ax, z - az).length() < 150: continue
					var sc := rng.randf_range(0.75, 1.25)
					lists[rng.randi() % 3].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc)), Vector3(x, Core.height_at(x, z) - 0.3, z)))
				for s in 3:
					if lists[s].size() > 0: _mm(trees[s], lists[s], 750.0 if veg == "jungle" else 900.0)

# ---------------------------------------------------------------- grass near the player
var _grass_mesh: ArrayMesh
func _build_grass() -> void:
	var veg: String = Core.MAP.veg
	if veg == "none": grass_on = false; return
	var a := Color(0.62, 0.55, 0.36); var b := Color(0.5, 0.48, 0.3)
	if veg == "jungle": a = Color(0.2, 0.36, 0.1); b = Color(0.28, 0.42, 0.14)
	elif veg == "tundra": a = Color(0.48, 0.44, 0.3); b = Color(0.38, 0.4, 0.26)
	_grass_mesh = _grass_card_mesh(0.9, 0.7 if veg != "jungle" else 1.0)
	_grass_mesh.surface_set_material(0, _foliage_mat(true, a, b, 0.35))
	grass_mm = MultiMeshInstance3D.new()
	grass_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(grass_mm)

func update_grass(p: Vector3) -> void:
	if not grass_on: return
	var cell := Vector2i(floori(p.x / 24.0), floori(p.z / 24.0))
	if cell == grass_center: return
	grass_center = cell
	var xf := []
	var R := 4
	var veg: String = Core.MAP.veg
	var dens: int = {"desert": 90, "tundra": 150, "jungle": 200}[veg]
	for dz in range(-R, R + 1):
		for dx in range(-R, R + 1):
			var cx := cell.x + dx
			var cz := cell.y + dz
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(Vector2i(cx, cz))
			for n in dens:
				var x := (cx + rng.randf()) * 24.0
				var z := (cz + rng.randf()) * 24.0
				var keep := Core.fbm(x / 40.0, z / 40.0, 2)
				if rng.randf() > keep * 1.6 - 0.2: continue
				var b := Core.biome_at(x, z)
				if b == 4 or b == 6 or b == 5 or (b == 2 and veg != "jungle"): continue
				if Core.in_pad(x, z, 0.7): continue
				var sc := rng.randf_range(0.6, 1.4)
				xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc * rng.randf_range(0.7, 1.3), sc)), Vector3(x, Core.height_at(x, z) - 0.05, z)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _grass_mesh
	mm.instance_count = xf.size()
	for i in xf.size(): mm.set_instance_transform(i, xf[i])
	grass_mm.multimesh = mm
