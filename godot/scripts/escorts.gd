class_name EscortWrecks extends Node3D
## The insectoid mothership's escort craft going down with it (Raybon, Dec 9). The small saucers that circle the big
## one (craft.drones) don't stay hanging in the air when it is knocked out: they lose it, tumble after it trailing
## fire and smoke, and once the big hull has come to rest they dive in one after another and smash down in a ring
## RING metres from its centre, each left burning, engulfed in flames, for the rest of the mission.
##
## Cheap on phones, as brush_fires.gd: all the flames on the ground are one particle emitter fed from points on every
## burning escort (the smoke and embers one emitter each, the falling trails two more), at most two small lights,
## counts scaled by the quality preset, and every puff through PFX so it keeps its size.

const RING := 33.0                       # each escort wreck comes to rest this far from the main wreck's centre, m
const DRONE_R := 3.8                     # an escort's hull radius at its 0.55 scale (glb ~14 m across), m
const DIVE_DELAY := Vector2(0.15, 2.4)   # each one dives this long after the big hull stops, s
const DIVE_T := Vector2(1.4, 2.4)        # ...and takes this long to come down, s
const FOLLOW_UP := Vector2(14.0, 34.0)   # height above the big hull they tumble after it at, m
const TILT := 0.32                       # random lean off the ground slope once down, radians
const SINK := 0.45                       # metres of the escort's belly pushed into the ground
const BURN_PTS := 10                     # flame points per burning escort
const FLAME_COL := [Color(1.05, 0.5, 0.16, 0.85), Color(0.85, 0.27, 0.05, 0.7), Color(0.2, 0.06, 0.02, 0.0)]   # dimmer than brush_fires: dozens overlap on each wreck and burned out to white by day

var craft: Node3D
var esc: Array = []      # per escort: {node, phase (follow|wait|dive|down), off angle, up, delay, p0, p1, p2, T, s, spin}
var t := 0.0
var q := 1.0
var trail_fire: CPUParticles3D
var trail_smoke: CPUParticles3D
var flames: CPUParticles3D
var smoke: CPUParticles3D
var embers: CPUParticles3D
var lights: Array = []   # [OmniLight3D, escort index]
var down_n := 0
var wreck_c := Vector3.ZERO
var _smoke_ramps: Array = []   # [gradient, day colours]
var _lit := -1.0
var _next_tint := 0.0

## Take the craft's escorts off it as it starts to fall. Returns null if it has none.
static func spawn(c: Node3D) -> EscortWrecks:
	if c.drones.is_empty(): return null
	var n := EscortWrecks.new()
	n.name = "EscortWrecks"
	c.add_child(n)
	n.top_level = true             # world coordinates, but freed with the craft at the end of the mission
	n.global_transform = Transform3D.IDENTITY
	n._build(c)
	return n

func _build(c: Node3D) -> void:
	craft = c
	q = BrushFires.quality()
	var n: int = c.drones.size()
	for i in n:
		var dn: Node3D = c.drones[i]
		dn.reparent(self, true)
		var a := atan2(dn.global_position.z - c.pos.z, dn.global_position.x - c.pos.x)
		esc.append({"node": dn, "phase": "follow", "a": a, "up": randf_range(FOLLOW_UP.x, FOLLOW_UP.y), "r": c.R * randf_range(1.5, 2.3),
			"vel": c.vel, "spin": Vector3(randf_range(-1.5, 1.5), randf_range(-2.5, 2.5), randf_range(-1.5, 1.5)),
			"delay": 0.0, "T": 1.0, "s": 0.0, "p0": Vector3.ZERO, "p1": Vector3.ZERO, "p2": Vector3.ZERO})
	c.drones.clear()
	# fire and smoke trailing each one down, fed from where they are each frame
	trail_fire = _em(int(26 * n * lerpf(0.6, 1.0, minf(q, 1.0))), 0.9, true)
	trail_fire.spread = 25; trail_fire.initial_velocity_min = 0.5; trail_fire.initial_velocity_max = 3.0; trail_fire.gravity = Vector3(0, 3.0, 0)
	trail_fire.scale_amount_min = 2.2; trail_fire.scale_amount_max = 4.0; trail_fire.scale_amount_curve = CrashImpact._grow(1.0, 0.35)
	trail_fire.color_ramp = CrashImpact._ramp([Color(2.0, 1.1, 0.4, 1.0), Color(1.4, 0.5, 0.1, 0.8), Color(0.2, 0.07, 0.02, 0.0)], 0.3)
	trail_smoke = _em(int(22 * n * lerpf(0.6, 1.0, minf(q, 1.0))), 4.5, false)
	trail_smoke.spread = 30; trail_smoke.initial_velocity_min = 0.5; trail_smoke.initial_velocity_max = 2.0; trail_smoke.gravity = Vector3(0, 0.8, 0)
	trail_smoke.scale_amount_min = 2.2; trail_smoke.scale_amount_max = 3.6; trail_smoke.scale_amount_curve = CrashImpact._grow(1.0, 3.0)
	trail_smoke.color_ramp = _smoke_ramp([Color(0.1, 0.09, 0.08, 0.0), Color(0.14, 0.13, 0.12, 0.6), Color(0.34, 0.33, 0.32, 0.0)], [0.0, 0.12, 1.0])
	trail_fire.emitting = true; trail_smoke.emitting = true
	_trail_points()

## Where each escort comes down: evenly round the hull (from a random start), RING m from its centre, turned a little
## where the even spot is in the lake, off the map, or on a building.
func _slots(cen: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var n := esc.size()
	var a0 := randf() * TAU
	for i in n:
		var base := a0 + TAU * i / n + randf_range(-0.2, 0.2)
		var best := Vector3(cen.x + cos(base) * RING, 0, cen.z + sin(base) * RING)
		for k in 9:
			var a := base + (0.13 * ((k + 1) / 2) * (1 if k % 2 == 0 else -1) if k > 0 else 0.0)
			var p := Vector3(cen.x + cos(a) * RING, 0, cen.z + sin(a) * RING)
			if _ok(p): best = p; break
		best.y = Core.height_at(best.x, best.z)
		out.append(best)
	return out

func _ok(p: Vector3) -> bool:
	if absf(p.x) > Core.EDGE - 15 or absf(p.z) > Core.EDGE - 15: return false
	if Core.biome_at(p.x, p.z) == 2: return false   # the lake
	if G.world and "colliders" in G.world:
		for c in G.world.colliders:
			if c.rad < 2.0: continue
			if Vector2(p.x - c.x, p.z - c.z).length() < c.rad + DRONE_R + 3.0: return false
	return true

func _process(dt: float) -> void:
	t += dt
	if not is_instance_valid(craft): return
	var settled: bool = craft.state == "wrecked"
	if settled and wreck_c == Vector3.ZERO:
		wreck_c = craft.pos
		var sl := _slots(wreck_c)
		for i in esc.size():
			var e: Dictionary = esc[i]
			e.p2 = sl[i]
			e.delay = randf_range(DIVE_DELAY.x, DIVE_DELAY.y)
			e.phase = "wait"
	for i in esc.size():
		var e: Dictionary = esc[i]
		var dn: Node3D = e.node
		match e.phase:
			"follow", "wait":
				# tumbling down after the big hull, slower than it falls, circling in closer
				e.a += dt * 0.6
				e.r = maxf(craft.R * 1.3, e.r - dt * 2.0)
				e.up = maxf(8.0, e.up - dt * 2.5)
				var cp: Vector3 = craft.pos
				var gy := Core.height_at(cp.x, cp.z)
				var goal := Vector3(cp.x + cos(e.a) * e.r, maxf(cp.y, gy) + e.up, cp.z + sin(e.a) * e.r)
				var want: Vector3 = (goal - dn.global_position) * 1.6
				e.vel = (e.vel as Vector3).lerp(want, minf(1.0, dt * 1.5))
				dn.global_position += e.vel * dt
				dn.rotation += (e.spin as Vector3) * dt * 0.4
				if e.phase == "wait":
					e.delay -= dt
					if e.delay <= 0: _dive(e)
			"dive":
				e.s += dt / e.T
				var s := minf(1.0, e.s)
				var u := pow(s, 1.5)   # picking up speed as it comes down
				var p: Vector3 = (e.p0 as Vector3).lerp(e.p1, u).lerp((e.p1 as Vector3).lerp(e.p2, u), u)
				dn.global_position = p
				dn.rotation += (e.spin as Vector3) * dt
				if s >= 1.0: _land(i)
	if trail_fire: _trail_points()
	if t >= _next_tint: _next_tint = t + 4.0; _retint()
	for l in lights:
		var o: OmniLight3D = l[0]
		var k := clampf((t - float(esc[l[1]].get("down_t", t))) / 1.0, 0.0, 1.0)
		o.light_energy = (2.0 + sin(t * 12.0 + l[1]) * 0.35 + randf_range(-0.35, 0.35)) * k

func _dive(e: Dictionary) -> void:
	var dn: Node3D = e.node
	e.phase = "dive"
	e.p0 = dn.global_position
	var p2: Vector3 = e.p2
	e.p2 = p2 + Vector3(0, 0.6, 0)
	var flat := Vector3(p2.x - dn.global_position.x, 0, p2.z - dn.global_position.z)
	e.p1 = dn.global_position + flat * 0.55 + Vector3(0, 4.0, 0)   # a short arc out, then steeply in
	e.T = randf_range(DIVE_T.x, DIVE_T.y)
	e.s = 0.0
	e.spin = (e.spin as Vector3) * 1.4

## Down: a fireball, sparks, a boom and a dust burst, a small crater, and the escort left tilted, dug in and burning.
func _land(i: int) -> void:
	var e: Dictionary = esc[i]
	var dn: Node3D = e.node
	e.phase = "down"
	e.down_t = t
	down_n += 1
	var p: Vector3 = e.p2
	var g := Core.height_at(p.x, p.z)
	if G.mission:
		G.mission.explosion(Vector3(p.x, g + 1.0, p.z), 0.9, false)
		if G.player: G.player.shake_at(p, 1.4)
	if G.world:
		CrashImpact.dust_burst(self, Vector3(p.x, g + 0.8, p.z), int(16 * minf(q, 1.0)) + 6, DRONE_R, 10.0, 6.0, 6.0)
		var rect := Core.deform(p.x, p.z, DRONE_R * 1.2, 0.8, 0.5)
		G.world.refresh_rect(rect, Vector3(p.x, g, p.z), DRONE_R * 1.8)
	g = Core.height_at(p.x, p.z)
	var n := Core.normal_at(p.x, p.z)
	n = (n + Vector3(randf_range(-TILT, TILT), 0, randf_range(-TILT, TILT))).normalized()
	var b := Basis(Quaternion(Vector3.UP, n)) * Basis(Vector3.UP, randf() * TAU)
	dn.global_transform = Transform3D(b, Vector3(p.x, g + 0.75 - SINK, p.z))   # the model's belly sits ~0.75 m under its centre
	# out of everyone's way: the player, team, aliens and trucks are kept off it like the main hull
	if G.wreck is Dictionary:
		if not G.wreck.has("escorts"): G.wreck["escorts"] = []
		G.wreck.escorts.append(Vector3(p.x, p.z, DRONE_R * 0.9))
	Core.CLEARS.append([p.x, p.z, DRONE_R * 1.3])   # no grass or bushes growing up through it
	if down_n == esc.size() and G.world and G.world.plants and G.world.plants.has_method("refill_near"): G.world.plants.refill_near()
	_burn_points()
	var nl := 2 if q >= 0.6 else 1
	if lights.size() < nl and (i % 2 == 0 or down_n == esc.size()):
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.52, 0.2); l.omni_range = 22.0; l.omni_attenuation = 1.4; l.light_energy = 0.0
		l.shadow_enabled = false
		add_child(l)
		l.global_position = Vector3(p.x, g + 3.0, p.z)
		lights.append([l, i])

func _trail_points() -> void:
	var pts := PackedVector3Array()
	for e in esc:
		if e.phase != "down": pts.append((e.node as Node3D).global_position)
	if pts.is_empty():
		trail_fire.emitting = false; trail_smoke.emitting = false
		trail_fire.get_tree().create_timer(6.0).timeout.connect(trail_fire.queue_free)
		trail_smoke.get_tree().create_timer(6.0).timeout.connect(trail_smoke.queue_free)
		trail_fire = null; trail_smoke = null
		return
	trail_fire.emission_points = pts; trail_smoke.emission_points = pts

## Flames all over each escort that is down, smoke rising off it, embers drifting up.
func _burn_points() -> void:
	var fp := PackedVector3Array(); var sp := PackedVector3Array()
	for e in esc:
		if e.phase != "down": continue
		var c: Vector3 = (e.node as Node3D).global_position
		for k in BURN_PTS:
			var a := TAU * k / BURN_PTS + randf_range(-0.3, 0.3)
			var r := DRONE_R * sqrt(randf_range(0.05, 0.85))
			var x := c.x + cos(a) * r; var z := c.z + sin(a) * r
			fp.append(Vector3(x, maxf(Core.height_at(x, z) + 0.3, c.y + randf_range(-0.2, 1.2)), z))
		sp.append(c + Vector3(0, 2.5, 0))
	var nd := sp.size()
	if not flames:
		var n := esc.size()
		flames = _em(int(64 * n * q), 1.35, true)
		flames.spread = 12; flames.initial_velocity_min = 3.0; flames.initial_velocity_max = 6.5; flames.gravity = Vector3(0, 3.0, 0)
		flames.lifetime_randomness = 0.4
		flames.scale_amount_min = 2.6; flames.scale_amount_max = 5.0; flames.scale_amount_curve = CrashImpact._grow(1.0, 0.3)
		flames.color_ramp = CrashImpact._ramp(FLAME_COL, 0.3)
		embers = _em(int(14 * n * q), 3.0, true)
		embers.spread = 35; embers.initial_velocity_min = 2.0; embers.initial_velocity_max = 6.0; embers.gravity = Vector3(0.4, 0.5, 0.2)
		embers.lifetime_randomness = 0.5
		embers.scale_amount_min = 0.12; embers.scale_amount_max = 0.26
		embers.color_ramp = CrashImpact._ramp([Color(2.2, 1.0, 0.35, 1.0), Color(1.5, 0.5, 0.12, 0.9), Color(0.4, 0.1, 0.02, 0.0)], 0.5)
		smoke = _em(int(16 * n * lerpf(0.6, 1.0, minf(q, 1.0))), 10.0, false)
		smoke.spread = 10; smoke.initial_velocity_min = 2.0; smoke.initial_velocity_max = 3.4; smoke.gravity = Vector3(0.3, 0.35, 0.15)
		smoke.damping_min = 0.05; smoke.damping_max = 0.12; smoke.lifetime_randomness = 0.3
		smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
		smoke.scale_amount_min = 3.0; smoke.scale_amount_max = 4.6; smoke.scale_amount_curve = CrashImpact._grow(1.0, 3.6)
		smoke.color_ramp = _smoke_ramp([Color(0.08, 0.075, 0.07, 0.0), Color(0.12, 0.11, 0.1, 0.62), Color(0.36, 0.35, 0.34, 0.0)], [0.0, 0.1, 1.0])
		_retint()
	flames.emission_points = fp; embers.emission_points = fp; smoke.emission_points = sp
	flames.emitting = nd > 0; embers.emitting = nd > 0; smoke.emitting = nd > 0

func burning() -> int:
	var n := 0
	for e in esc: if e.phase == "down": n += 1
	return n

func _em(n: int, life: float, additive: bool) -> CPUParticles3D:
	var c := CPUParticles3D.new()
	add_child(c)
	c.one_shot = false; c.explosiveness = 0.0; c.amount = maxi(1, n); c.lifetime = life
	c.local_coords = false
	c.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	c.direction = Vector3.UP
	var qm := QuadMesh.new(); qm.material = PFX.puff(additive); c.mesh = qm
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.emitting = false
	return c

func _smoke_ramp(cols: Array, offs: Array) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offs)
	g.colors = PackedColorArray(cols)
	_smoke_ramps.append([g, cols])
	return g

## Unlit puffs: darken the smoke at dusk and night as the sun goes (as brush_fires.gd).
func _retint() -> void:
	var k := CrashImpact.smoke_light()
	if is_equal_approx(k, _lit): return
	_lit = k
	for e in _smoke_ramps:
		var cs := PackedColorArray()
		for c: Color in e[1]: cs.append(Color(c.r * k, c.g * k, c.b * k, c.a))
		(e[0] as Gradient).colors = cs
