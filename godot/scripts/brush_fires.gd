class_name BrushFires extends Node3D
## Small brush fires left burning along the furrow the craft ploughed coming in (lit by burning skin and fuel thrown
## out as it slid), each with a wisp of low smoke, and tall plumes of smoke rising high above the site: one over the
## wreck and one or two over the worst of the trail, leaning with the wind. Patches catch one after another over the
## first seconds and burn out one by one over two or three minutes; the plumes thin out after that.
##
## Cheap on phones: all the flames are one particle emitter that picks among the burning patches' points (rebuilt as
## patches catch and go out), the low smoke and embers one emitter each, at most 3 plumes and 3 small lights, all
## scaled by the plant-density setting (the quality preset), and everything through PFX so puffs keep their size.

## Fuel along the furrow per map (0 to 1): how many of the stations along it have a fire.
const FUEL := {"jungle": 1.0, "tundra": 0.75, "desert": 0.7, "antarctic": 0.35}
## Ground kind (Core.BIO) -> how readily it burns: open ground, rock/mesa, lake, dunes, road, canyon floor.
const BIO_BURN := [1.0, 0.3, 0.0, 0.35, 0.2, 0.5]
const MAX_PATCHES := 26      # at density 1 (high); low ~9, ultra ~36
const BURN_T := Vector2(70.0, 170.0)     # how long one patch burns, s
const CATCH_T := Vector2(0.3, 5.0)       # when it catches after the craft comes to rest, s
const PLUME_T := 200.0       # the plumes keep feeding this long, s (the wreck's own lasts 1.5x)
const PLUME_LIFE := 34.0     # one plume puff's life, s: rises ~160 m, spreading to ~35 m across
const FLAME_COL := [Color(1.6, 0.8, 0.28, 1.0), Color(1.25, 0.42, 0.08, 0.85), Color(0.25, 0.08, 0.02, 0.0)]

var t := 0.0
var patches: Array = []      # [centre, points (PackedVector3Array), catch t, out t]
var flames: CPUParticles3D
var embers: CPUParticles3D
var smoke: CPUParticles3D
var plumes: Array[CPUParticles3D] = []
var lights: Array = []       # [OmniLight3D, patch index]
var wind := Vector3.ZERO
var _smoke_ramps: Array[Gradient] = []   # [gradient, day colours] retinted as the light changes
var _smoke_base: Array = []
var _next_pts := 0.0
var _next_tint := 0.0
var _lit := -1.0

## pts: the furrow's centre line, from where it first touched down to the wreck; hws: its half-width at each point;
## wreck: where the craft came to rest; R: craft radius. Returns null if nothing along it will burn.
static func spawn(parent: Node3D, pts: Array[Vector3], hws: PackedFloat32Array, wreck: Vector3, R: float) -> BrushFires:
	var n := BrushFires.new()
	n.name = "BrushFires"
	parent.add_child(n)
	n._build(pts, hws, wreck, R)
	return n

static func quality() -> float:
	var d := 1.0
	if G.settings is Dictionary and G.settings.has("dens"): d = float(G.settings.dens)
	return clampf(d, 0.35, 1.4)

func _build(pts: Array[Vector3], hws: PackedFloat32Array, wreck: Vector3, R: float) -> void:
	var q := quality()
	var fuel: float = FUEL.get(Core.map_id, 0.7)
	var a0 := randf() * TAU
	wind = Vector3(cos(a0), 0, sin(a0)) * (1.6 if Core.map_id == "antarctic" else 1.0)
	# stations along the furrow, every 6-10 m, from just after touchdown to short of the wreck (its own fires burn there)
	var np := pts.size()
	var lens := PackedFloat32Array(); lens.resize(np)
	var tot := 0.0
	for i in np:
		if i > 0: tot += pts[i].distance_to(pts[i - 1])
		lens[i] = tot
	var step := clampf(R * 0.4, 6.0, 10.0)
	var want := int(round(MAX_PATCHES * q))
	var cand: Array = []
	var next := tot * 0.06
	for i in np:
		if lens[i] < next: continue
		next = lens[i] + step * randf_range(0.7, 1.3)
		var c := pts[i]
		if Vector2(c.x - wreck.x, c.z - wreck.z).length() < R * 1.25: continue
		var dv: Vector3 = pts[mini(np - 1, i + 1)] - pts[maxi(0, i - 1)]
		var sd := Vector2(-dv.z, dv.x).normalized()
		var hw: float = hws[i]
		# mostly on the banks and the torn ground either side of the furrow, now and then a scrap burning in the bed
		for sg: float in [-1.0, 1.0, 0.0]:
			var o: float = randf_range(0.75, 1.3) * hw * sg if sg != 0.0 else randf_range(-0.45, 0.45) * hw
			if sg == 0.0 and randf() > 0.3: continue
			var x := c.x + sd.x * o
			var z := c.z + sd.y * o
			if absf(x) > Core.EDGE - 10 or absf(z) > Core.EDGE - 10: continue
			var bw: float = BIO_BURN[clampi(Core.biome_at(x, z), 0, BIO_BURN.size() - 1)]
			if randf() > fuel * bw * 0.8: continue
			cand.append([Vector3(x, 0, z), lens[i] / maxf(tot, 1.0)])
	cand.shuffle()
	cand = cand.slice(0, want)
	for cd in cand:
		var c: Vector3 = cd[0]
		var pp := PackedVector3Array()
		var r := randf_range(0.8, 2.2)   # a patch a couple of metres across
		for k in randi_range(3, 6):
			var a := randf() * TAU
			var x := c.x + cos(a) * r * sqrt(randf()); var z := c.z + sin(a) * r * sqrt(randf())
			pp.append(Vector3(x, Core.height_at(x, z) + 0.25, z))
		c.y = Core.height_at(c.x, c.z)
		# fires nearer where it first touched down caught first, and have had the longest to burn down
		var at := randf_range(CATCH_T.x, CATCH_T.y)
		if Vector2(c.x - wreck.x, c.z - wreck.z).length() < R * 1.25: continue   # a patch shoved into the wreck's own fires
		patches.append([c, pp, at, at + randf_range(BURN_T.x, BURN_T.y) * lerpf(0.75, 1.1, cd[1]), r])
	print("brush fires: %d patches along %.0f m (fuel %.2f, quality %.2f)" % [patches.size(), tot, fuel, q])
	var n := patches.size()
	if n > 0:
		flames = _em(mini(300, n * 11), 1.1, true)
		flames.direction = Vector3.UP; flames.spread = 10
		flames.initial_velocity_min = 1.8; flames.initial_velocity_max = 3.8; flames.gravity = Vector3(wind.x * 0.4, 2.2, wind.z * 0.4)
		flames.lifetime_randomness = 0.45
		flames.scale_amount_min = 1.1; flames.scale_amount_max = 2.2; flames.scale_amount_curve = CrashImpact._grow(1.0, 0.2)
		flames.color_ramp = CrashImpact._ramp(FLAME_COL, 0.3)
		embers = _em(mini(70, n * 3), 3.0, true)
		embers.direction = Vector3.UP; embers.spread = 30
		embers.initial_velocity_min = 1.5; embers.initial_velocity_max = 5.0; embers.gravity = Vector3(wind.x * 0.6, 0.4, wind.z * 0.6)
		embers.lifetime_randomness = 0.5
		embers.scale_amount_min = 0.1; embers.scale_amount_max = 0.22
		embers.color_ramp = CrashImpact._ramp([Color(2.2, 1.0, 0.35, 1.0), Color(1.5, 0.5, 0.12, 0.9), Color(0.4, 0.1, 0.02, 0.0)], 0.5)
		smoke = _em(mini(90, n * 4), 8.0, false)
		smoke.direction = Vector3.UP; smoke.spread = 10
		smoke.initial_velocity_min = 1.2; smoke.initial_velocity_max = 2.4; smoke.gravity = Vector3(wind.x * 0.35, 0.3, wind.z * 0.35)
		smoke.damping_min = 0.05; smoke.damping_max = 0.15
		smoke.lifetime_randomness = 0.35
		smoke.scale_amount_min = 1.4; smoke.scale_amount_max = 2.4; smoke.scale_amount_curve = CrashImpact._grow(1.0, 3.2)
		smoke.color_ramp = _smoke_ramp([Color(0.2, 0.18, 0.16, 0.0), Color(0.24, 0.22, 0.2, 0.38), Color(0.42, 0.41, 0.4, 0.0)], [0.0, 0.15, 1.0])
	# plumes: over the wreck, and over the biggest fires along the trail (as far apart as possible)
	var spots: Array[Vector3] = [Vector3(wreck.x, Core.height_at(wreck.x, wreck.z), wreck.z)]
	var np_trail := 2 if q >= 0.6 else 1
	var picks := patches.duplicate()
	picks.sort_custom(func(a, b): return a[4] > b[4])
	for p in picks:
		if spots.size() > np_trail: break
		var far := true
		for s in spots: if Vector2(s.x - p[0].x, s.z - p[0].z).length() < 40.0: far = false
		if far: spots.append(p[0])
	for i in spots.size():
		plumes.append(_plume(spots[i], R if i == 0 else R * 0.35, i == 0, q))
	# a few flickering lights on the fires (they show at dusk and night; GL Compatibility caps lights per mesh)
	var nl := 3 if q >= 0.6 else 1
	var lp := picks.slice(0, nl)
	for p in lp:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.52, 0.2); l.omni_range = 18.0; l.omni_attenuation = 1.4; l.light_energy = 0.0
		l.shadow_enabled = false
		add_child(l)
		l.global_position = p[0] + Vector3(0, 1.6, 0)
		lights.append([l, patches.find(p)])
	_retint()
	_refresh_points()

## A tall column: puffs fed from just above the fire, rising ~5 m/s and slowing, leaning down-wind, growing from
## ~8 m to ~40 m across; dark and dense low down, thinning to pale grey high up.
func _plume(at: Vector3, r: float, big: bool, q: float) -> CPUParticles3D:
	var p := _em(int((120 if big else 75) * lerpf(0.6, 1.0, clampf(q, 0.0, 1.0))), PLUME_LIFE * (1.0 if big else 0.8), false)
	p.global_position = at + Vector3(0, 3.0 if big else 1.5, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; p.emission_sphere_radius = clampf(r * 0.35, 1.5, 7.0)
	p.direction = Vector3.UP; p.spread = 5
	p.initial_velocity_min = 5.0 if big else 3.8; p.initial_velocity_max = 7.0 if big else 5.2
	p.damping_min = 0.08; p.damping_max = 0.14
	p.gravity = Vector3(wind.x * 0.14, 0.25, wind.z * 0.14)
	p.lifetime_randomness = 0.25
	var s0 := 8.0 if big else 5.0
	p.scale_amount_min = s0 * 0.85; p.scale_amount_max = s0 * 1.2
	p.scale_amount_curve = CrashImpact._grow(1.0, 5.0)
	p.angle_min = 0.0; p.angle_max = 360.0
	p.preprocess = 0.0
	var d := 0.62 if big else 0.5
	# dense low down, still holding together well up the column, then thinning away at the top
	p.color_ramp = _smoke_ramp([Color(0.09, 0.08, 0.075, 0.0), Color(0.13, 0.12, 0.11, d), Color(0.3, 0.29, 0.28, d * 0.7), Color(0.5, 0.49, 0.48, 0.0)], [0.0, 0.08, 0.55, 1.0])
	return p

func _em(n: int, life: float, additive: bool) -> CPUParticles3D:
	var c := CPUParticles3D.new()
	add_child(c)
	c.one_shot = false; c.explosiveness = 0.0; c.amount = maxi(1, n); c.lifetime = life
	c.local_coords = false
	c.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	var qm := QuadMesh.new(); qm.material = PFX.puff(additive); c.mesh = qm
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.emitting = false
	return c

func _smoke_ramp(cols: Array, offs: Array) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offs)
	g.colors = PackedColorArray(cols)
	_smoke_ramps.append(g); _smoke_base.append(cols)
	return g

## The puffs are unlit: darken the smoke at dusk and night (and brighten it back by day) as the sun moves.
func _retint() -> void:
	var k := 1.0
	if G.world and G.world.has_method("sun_dir_for"):
		k = clampf((G.world.sun_dir_for(G.world.tod).y + 0.08) / 0.25, 0.05, 1.0)   # at night: dark shapes hiding the stars
	if is_equal_approx(k, _lit): return
	_lit = k
	for i in _smoke_ramps.size():
		var g: Gradient = _smoke_ramps[i]; var b: Array = _smoke_base[i]
		var cs := PackedColorArray()
		for c: Color in b: cs.append(Color(c.r * k, c.g * k, c.b * k, c.a))
		g.colors = cs

## Point the shared emitters at the patches burning now.
func _refresh_points() -> void:
	if not flames: return
	var fp := PackedVector3Array(); var sp := PackedVector3Array()
	for p in patches:
		if t >= p[2] and t < p[3]:
			fp.append_array(p[1])
			sp.append(p[0] + Vector3(0, 1.2, 0))
	var on := fp.size() > 0
	if on:
		flames.emission_points = fp; embers.emission_points = fp; smoke.emission_points = sp
	flames.emitting = on; embers.emitting = on; smoke.emitting = on

func burning() -> int:
	var n := 0
	for p in patches: if t >= p[2] and t < p[3]: n += 1
	return n

func _process(dt: float) -> void:
	t += dt
	if t >= _next_pts: _next_pts = t + 0.5; _refresh_points()
	if t >= _next_tint: _next_tint = t + 4.0; _retint()
	for i in plumes.size():
		var p := plumes[i]
		if not is_instance_valid(p): continue
		var end := PLUME_T * (1.5 if i == 0 else 1.0)
		p.emitting = t > 0.6 and t < end
	for e in lights:
		var l: OmniLight3D = e[0]; var pt: Array = patches[e[1]]
		var k := clampf((t - pt[2]) / 1.5, 0.0, 1.0) * clampf((pt[3] - t) / 6.0, 0.0, 1.0)
		l.light_energy = (1.5 + sin(t * 11.0 + e[1]) * 0.3 + randf_range(-0.3, 0.3)) * k
		l.visible = k > 0.0
	if t > PLUME_T * 1.5 + PLUME_LIFE + 5.0 and burning() == 0: queue_free()
