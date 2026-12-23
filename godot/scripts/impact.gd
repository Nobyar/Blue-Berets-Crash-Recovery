class_name CrashImpact extends Node3D
## The craft's first contact with the ground (impactFx in 05_craft.js): a flash in the species' colour, five fireballs
## rolling forward along the line it came in on, a spray of burning skin thrown down-range, sparks, and a column of
## smoke that keeps rising for five seconds; and the ground giving way: a geyser of soil and stones thrown up and
## down-range that falls back over the next seconds, a ring of dust rolling outward and a cloud hanging over the site.
## Frees itself when everything has burnt out and settled.

## Fire colour per species (FIRECOL in 03_fx.js), over 1 for an over-bright core.
const FIRECOL := {"grey": Color(0.7, 1.3, 2.6), "insectoid": Color(0.5, 2.4, 0.7), "reptilian": Color(2.6, 1.0, 0.22), "nordic": Color(2.5, 2.0, 1.1)}
const FLASHCOL := {"grey": Color(0.85, 0.94, 1.0), "insectoid": Color(0.38, 1.0, 0.56), "reptilian": Color(1.0, 0.44, 0.13), "nordic": Color(1.0, 0.94, 0.75)}
const LIFE := 16.0
## Ground dust colour per map (MAPS[..].dust in 01_core.js).
const DUST := {"desert": Color(0.72, 0.6, 0.45), "antarctic": Color(0.93, 0.96, 1.0), "jungle": Color(0.4, 0.33, 0.22), "tundra": Color(0.8, 0.83, 0.86)}

## How lit the unlit smoke puffs should look under the sun now: 1 by day, down to 0.05 at night, so smoke shows as dark
## shapes against the stars instead of glowing grey.
static func smoke_light() -> float:
	if G.world and G.world.has_method("sun_dir_for"):
		return clampf((G.world.sun_dir_for(G.world.tod).y + 0.08) / 0.25, 0.05, 1.0)
	return 1.0

## Smoke ramp colours darkened for the light now.
static func _smoke(cols: Array) -> Array:
	var k := smoke_light()
	var out := []
	for c: Color in cols: out.append(Color(c.r * k, c.g * k, c.b * k, c.a))
	return out

## The map's dust colour, dimmed at night (the puffs are unlit).
static func dust_col() -> Color:
	var c: Color = DUST.get(Core.map_id, DUST.desert)
	if G.world and G.world.has_method("is_night") and G.world.is_night(): c = c * 0.22
	return c

var t := 0.0
var flash: OmniLight3D
var glow: OmniLight3D      # the fireballs lighting their own smoke and the ground, dying over ~3 s
var fires: OmniLight3D     # the burning wreckage scattered around the site, flickering for FIRE_T
var column: CPUParticles3D
var debris: Array = []     # [node, velocity, spin axis, trail, fire] per burning chunk in flight
var _fire_emitters: Array[CPUParticles3D] = []
var _later: Array = []      # [at t, emitter] bursts waiting to go off, in the next frame or a set moment later
const FIRE_T := 28.0

## p: impact point; hv: horizontal direction of travel; R: craft radius; pw: impact strength (0.2 to 1.5).
static func spawn(parent: Node3D, p: Vector3, hv: Vector3, R: float, pw: float, species: String) -> CrashImpact:
	var n := CrashImpact.new()
	parent.add_child(n)
	n.global_position = p
	n._build(hv if hv.length() > 0.1 else Vector3.FORWARD, R, pw, species)
	return n

func _build(hv: Vector3, R: float, pw: float, species: String) -> void:
	var fc: Color = FIRECOL.get(species, FIRECOL.reptilian)
	flash = OmniLight3D.new()
	flash.light_color = FLASHCOL.get(species, Color(1, 0.9, 0.7)); flash.omni_range = 420.0; flash.omni_attenuation = 1.2
	flash.light_energy = 40.0; flash.position = Vector3(0, 12, 0)
	add_child(flash)
	# fireballs: each one smaller and higher than the last, strung out ahead of the impact
	var f2 := Color(fc.r / 2.2, fc.g / 2.2, fc.b / 2.2)
	for i in 5:
		var size := (10.0 - i * 1.3) * (0.7 + pw * 0.4)
		var at := hv * (i * R * 0.9) + Vector3(0, 1.0 + i * 1.5, 0)
		_fireball(at, size, f2, i * 0.11)
	# burning spray thrown down-range, falling under gravity
	var sp := _parts(70, 2.2, PFX.spark(16.0), Vector3(0, 1, 0))
	sp.direction = (hv + Vector3(0, 0.45, 0)).normalized(); sp.spread = 52
	sp.initial_velocity_min = 20.0 * pw; sp.initial_velocity_max = 75.0 * pw; sp.gravity = Vector3(0, -9.8, 0)
	sp.lifetime_randomness = 0.6
	sp.scale_amount_min = 0.12; sp.scale_amount_max = 0.34
	sp.color_ramp = _ramp([Color(fc.r + 0.5, fc.g + 0.4, fc.b + 0.1, 1.0), Color(fc.r * 0.6, fc.g * 0.35, fc.b * 0.15, 0.8), Color(0.1, 0.05, 0.02, 0.0)])
	# sparks in all directions
	var sk := _parts(int(90 * pw) + 10, 1.6, PFX.spark(16.0), Vector3(0, 1.5, 0))
	sk.spread = 180; sk.initial_velocity_min = 12; sk.initial_velocity_max = 38; sk.gravity = Vector3(0, -9.8, 0)
	sk.scale_amount_min = 0.05; sk.scale_amount_max = 0.16
	sk.lifetime_randomness = 0.6
	sk.color_ramp = _ramp([Color(fc.r * 1.5, fc.g * 1.5, fc.b * 1.5, 1.0), Color(fc.r * 1.3, fc.g, fc.b * 0.8, 1.0), Color(fc.r * 0.5, fc.g * 0.2, fc.b * 0.1, 0.0)], 0.4)
	# the smoke column: keeps feeding for 5 s, rises and spreads for long after
	column = _parts(66, 9.0, PFX.smoke(), Vector3(0, 2, 0))
	column.one_shot = false; column.explosiveness = 0.0
	column.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; column.emission_sphere_radius = R * 0.35
	column.direction = Vector3.UP; column.spread = 14; column.initial_velocity_min = 2.4; column.initial_velocity_max = 4.5
	column.gravity = Vector3(0, 0.9, 0); column.damping_min = 0.1; column.damping_max = 0.3
	column.scale_amount_min = 9.0; column.scale_amount_max = 14.0
	column.scale_amount_curve = _grow(1.0, 3.0)
	column.color_ramp = _ramp(_smoke([Color(0.16, 0.13, 0.11, 0.0), Color(0.15, 0.14, 0.13, 0.85), Color(0.36, 0.35, 0.34, 0.0)]), 0.12)
	_soil(hv, R, pw)
	glow = OmniLight3D.new(); glow.light_color = Color(1.0, 0.55, 0.22); glow.omni_range = 160.0; glow.light_energy = 14.0
	glow.position = Vector3(0, 10, 0); add_child(glow)
	_debris(hv, R, pw, fc)
	_site_fires(hv, R, fc)

## Burning chunks of hull thrown out of the fireball, each trailing smoke and flame, arcing down-range and landing in
## puffs of dust up to ~150 m away.
func _debris(hv: Vector3, R: float, pw: float, fc: Color) -> void:
	var hot := StandardMaterial3D.new()
	hot.albedo_color = Color(0.08, 0.07, 0.07); hot.emission_enabled = true
	hot.emission = Color(minf(fc.r, 1.0), minf(fc.g, 1.0) * 0.6, minf(fc.b, 1.0) * 0.3).lerp(Color(1.0, 0.5, 0.15), 0.6); hot.emission_energy_multiplier = 3.0
	var d := dust_col()
	for i in int(8 + 6 * pw):
		var b := MeshInstance3D.new(); var m := BoxMesh.new()
		m.size = Vector3(randf_range(0.5, 1.6), randf_range(0.2, 0.6), randf_range(0.5, 1.4)); b.mesh = m
		b.material_override = hot; add_child(b)
		b.position = Vector3(randf_range(-1, 1) * R * 0.4, 2.0, randf_range(-1, 1) * R * 0.4)
		var a := randf() * TAU
		var out := (hv * 0.8 + Vector3(cos(a), 0, sin(a))).normalized()
		var v := out * randf_range(14, 34) * (0.7 + pw * 0.4) + Vector3.UP * randf_range(16, 34)
		var tr := _parts(34, 2.6, PFX.smoke(), Vector3.ZERO)
		tr.amount = 34      # on every preset: thinner, and the trail breaks up into beads (it covers little of the screen)
		tr.one_shot = false; tr.explosiveness = 0.0; tr.emitting = true
		tr.spread = 20; tr.initial_velocity_min = 0.5; tr.initial_velocity_max = 2.0; tr.gravity = Vector3(0, 1.2, 0)
		tr.scale_amount_min = 2.6; tr.scale_amount_max = 4.0; tr.scale_amount_curve = _grow(1.0, 2.6)
		tr.color_ramp = _ramp(_smoke([Color(0.18, 0.15, 0.13, 0.0), Color(0.16, 0.14, 0.12, 0.55), Color(0.4, 0.38, 0.36, 0.0)]), 0.1)
		var fi := _parts(18, 0.5, PFX.blast(), Vector3.ZERO)
		fi.one_shot = false; fi.explosiveness = 0.0; fi.emitting = true
		fi.spread = 30; fi.initial_velocity_min = 0.2; fi.initial_velocity_max = 1.0; fi.gravity = Vector3.ZERO
		fi.scale_amount_min = 2.4; fi.scale_amount_max = 3.8; fi.scale_amount_curve = _grow(1.0, 0.45)
		fi.color_ramp = _ramp([Color(1.9, 1.0, 0.4, 1.0), Color(1.6, 0.7, 0.2, 0.9), Color(1.0, 0.4, 0.1, 0.0)], 0.4)
		debris.append([b, v, Vector3(randf(), randf(), randf()).normalized(), tr, fi, d])

func _debris_tick(dt: float) -> void:
	for k in range(debris.size() - 1, -1, -1):
		var e: Array = debris[k]
		var b: MeshInstance3D = e[0]
		e[1] += Vector3(0, -9.8, 0) * dt
		b.position += e[1] * dt
		b.rotate(e[2], dt * 6.0)
		(e[3] as CPUParticles3D).position = b.position
		(e[4] as CPUParticles3D).position = b.position
		var gp := b.global_position
		var gy := Core.height_at(gp.x, gp.z)
		if gp.y <= gy + 0.3 and e[1].y < 0:
			b.global_position.y = gy + 0.2
			(e[3] as CPUParticles3D).emitting = false
			(e[4] as CPUParticles3D).emitting = false
			dust_burst(self, b.position, 6, 1.5, 6.0, 3.0, 4.0)
			debris.remove_at(k)

## Wreckage burning around the crater for FIRE_T seconds: a few low fires and one flickering light for them all.
func _site_fires(hv: Vector3, R: float, fc: Color) -> void:
	for i in 5:
		var a := randf() * TAU
		var at := Vector3(cos(a), 0, sin(a)) * randf_range(R * 0.6, R * 1.5) + hv * randf_range(0.0, R)
		at.y = Core.height_at(global_position.x + at.x, global_position.z + at.z) - global_position.y + 0.3
		var f := _parts(9, 1.3, PFX.flame(1.3), at)
		f.one_shot = false; f.explosiveness = 0.0; f.emitting = true
		f.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; f.emission_sphere_radius = 1.2
		f.direction = Vector3.UP; f.spread = 15; f.initial_velocity_min = 0.0; f.initial_velocity_max = 0.6; f.gravity = Vector3.ZERO
		f.lifetime_randomness = 0.4
		f.scale_amount_min = 2.4; f.scale_amount_max = 4.8; f.scale_amount_curve = _grow(0.7, 1.0)
		f.color_ramp = flame_ramp()
		_fire_emitters.append(f)
		var sm := _parts(14, 6.0, PFX.smoke(), at + Vector3(0, 2.5, 0))
		sm.one_shot = false; sm.explosiveness = 0.0; sm.emitting = true
		sm.direction = Vector3.UP; sm.spread = 12; sm.initial_velocity_min = 1.5; sm.initial_velocity_max = 3.0; sm.gravity = Vector3(0, 0.6, 0)
		sm.scale_amount_min = 2.0; sm.scale_amount_max = 3.5; sm.scale_amount_curve = _grow(1.0, 3.0)
		sm.color_ramp = _ramp(_smoke([Color(0.12, 0.1, 0.09, 0.0), Color(0.13, 0.12, 0.11, 0.5), Color(0.3, 0.29, 0.28, 0.0)]), 0.12)
		_fire_emitters.append(sm)
	fires = OmniLight3D.new(); fires.light_color = Color(1.0, 0.5, 0.18); fires.omni_range = 45.0; fires.light_energy = 0.0
	fires.position = hv * R * 0.5 + Vector3(0, 3, 0); add_child(fires)

## The ground opens (impactFx): 80 gouts of soil thrown straight up and down-range, heavy, landing over the next
## 1.5-3 s; 90 clods; a ring of 38 dust puffs rolling outward at 60 m/s x strength and spreading to 30+ m; and a
## low dust cloud over 1.5 hull widths that hangs for ~12 s.
func _soil(hv: Vector3, R: float, pw: float) -> void:
	var d := dust_col()
	var dk := Color(d.r * 0.5, d.g * 0.5, d.b * 0.5)
	var geo := _parts(80, 2.4, PFX.smoke(), Vector3(0, 0.5, 0))
	geo.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; geo.emission_box_extents = Vector3(R * 0.6, 0.4, R * 0.6)
	geo.direction = (Vector3.UP * 1.6 + hv * 0.55).normalized(); geo.spread = 30
	geo.initial_velocity_min = 9.0 * pw; geo.initial_velocity_max = 32.0 * pw; geo.gravity = Vector3(0, -9.8, 0)
	geo.lifetime_randomness = 0.45
	geo.scale_amount_min = 2.2; geo.scale_amount_max = 5.0
	geo.scale_amount_curve = _grow(0.6, 1.8)
	geo.color_ramp = _ramp([Color(dk.r, dk.g, dk.b, 0.95), Color(dk.r * 1.1, dk.g * 1.1, dk.b * 1.1, 0.9), Color(d.r * 0.8, d.g * 0.8, d.b * 0.8, 0.0)], 0.7)
	var st := _parts(90, 2.6, PFX.smoke(), Vector3(0, 1.0, 0))
	st.direction = (Vector3.UP + hv * 0.4).normalized(); st.spread = 45
	st.initial_velocity_min = 12.0; st.initial_velocity_max = 32.0; st.gravity = Vector3(0, -9.8, 0)
	st.lifetime_randomness = 0.3
	st.scale_amount_min = 0.3; st.scale_amount_max = 1.0
	st.color_ramp = _ramp([Color(dk.r * 0.5, dk.g * 0.5, dk.b * 0.5, 1.0), Color(dk.r * 0.6, dk.g * 0.6, dk.b * 0.6, 1.0), Color(dk.r, dk.g, dk.b, 0.0)], 0.8)
	var ring := _parts(38, 6.0, PFX.smoke(), Vector3(0, 1.0, 0))
	ring.direction = Vector3.RIGHT; ring.spread = 180; ring.flatness = 1.0
	ring.initial_velocity_min = 55.0 * pw; ring.initial_velocity_max = 62.0 * pw; ring.gravity = Vector3(0, 0.4, 0)
	ring.damping_min = 14.0 * pw; ring.damping_max = 18.0 * pw
	ring.lifetime_randomness = 0.35
	ring.scale_amount_min = 5.0; ring.scale_amount_max = 6.0
	ring.scale_amount_curve = _grow(1.0, 6.0)
	ring.color_ramp = _ramp([Color(d.r, d.g, d.b, 0.0), Color(d.r, d.g, d.b, 0.55), Color(d.r, d.g, d.b, 0.0)], 0.15)
	dust_burst(self, Vector3.ZERO, int(48 * pw) + 8, R * 1.5, 26.0 * pw, 16.0 * pw, 12.0)

## fxDust(): n puffs of ground dust over a spread, kicked out at up to speed, sized size to ~2x, living ~life s.
static func dust_burst(parent: Node3D, at: Vector3, n: int, spread: float, speed: float, size: float, life: float) -> void:
	var d := dust_col()
	var c := CPUParticles3D.new()
	parent.add_child(c)
	c.position = at
	c.one_shot = true; c.explosiveness = 0.9; c.amount = share(n, PFX.smoke()); c.lifetime = life
	c.local_coords = false
	PFX.dress(c, PFX.smoke())
	c.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; c.emission_box_extents = Vector3(spread, spread * 0.2, spread)
	c.direction = Vector3.UP; c.spread = 80; c.initial_velocity_min = speed * 0.2; c.initial_velocity_max = speed
	c.gravity = Vector3(0, 0.3, 0); c.damping_min = speed * 0.25; c.damping_max = speed * 0.45
	c.lifetime_randomness = 0.4
	c.scale_amount_min = size * 0.4; c.scale_amount_max = size
	c.scale_amount_curve = _grow(1.0, 2.2)
	c.color_ramp = _ramp([Color(d.r, d.g, d.b, 0.0), Color(d.r, d.g, d.b, 0.6), Color(d.r, d.g, d.b, 0.0)], 0.12)
	PFX.burst(c)
	if not parent is CrashImpact:
		parent.get_tree().create_timer(life * 1.5).timeout.connect(c.queue_free)

func _fireball(at: Vector3, size: float, col: Color, delay: float) -> void:
	# fire: 11 rolling fireballs bursting out and up, each cooling into soot as it swells
	var fl := _parts(11, 2.6, PFX.blast(), at, delay)
	fl.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; fl.emission_box_extents = Vector3(size * 0.8, size * 0.35, size * 0.8)
	fl.spread = 75; fl.direction = Vector3.UP; fl.initial_velocity_min = size * 0.2; fl.initial_velocity_max = size * 1.4
	fl.gravity = Vector3(0, 1.0, 0); fl.damping_min = size * 0.5; fl.damping_max = size * 0.9
	fl.lifetime_randomness = 0.45
	fl.scale_amount_min = size * 1.5; fl.scale_amount_max = size * 2.5
	fl.scale_amount_curve = _grow(0.35, 1.25)
	fl.color_ramp = _ramp([Color(col.r * 1.7 + 0.2, col.g * 1.7 + 0.1, col.b * 1.6, 1.0), Color(col.r * 1.6, col.g * 1.35, col.b * 1.2, 1.0), Color(col.r, col.g * 0.6, col.b * 0.5, 0.0)], 0.7)
	fl.preprocess = 0.0
	# its smoke, a beat behind the fire: 20 dark puffs rolling up out of it and spreading to 3x
	var sm := _parts(20, 8.0, PFX.smoke(), at + Vector3(0, size * 0.3, 0), delay + 0.15)
	sm.spread = 60; sm.direction = Vector3.UP; sm.initial_velocity_min = size * 0.3; sm.initial_velocity_max = size * 0.9
	sm.gravity = Vector3(0, 0.6, 0); sm.damping_min = size * 0.1; sm.damping_max = size * 0.2
	sm.lifetime_randomness = 0.6
	sm.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; sm.emission_sphere_radius = size * 0.4
	sm.scale_amount_min = size * 0.9; sm.scale_amount_max = size * 1.4
	sm.scale_amount_curve = _grow(1.0, 3.0)
	sm.color_ramp = _ramp(_smoke([Color(0.12, 0.1, 0.09, 0.0), Color(0.16, 0.14, 0.125, 0.85), Color(0.38, 0.36, 0.34, 0.0)]), 0.12)

## A one-shot burst of n, set off from _process once the caller has shaped it (its first step runs at once, so anything
## set after that is missed) and delay s have passed.
func _parts(n: int, life: float, look: ShaderMaterial, at: Vector3, delay := 0.0) -> CPUParticles3D:
	var c := CPUParticles3D.new()
	add_child(c)
	c.position = at
	c.one_shot = true; c.explosiveness = 0.95; c.amount = share(n, look); c.lifetime = life
	c.local_coords = false
	PFX.dress(c, look)
	c.emitting = false
	_later.append([t + delay, c])
	return c

## How many of n puffs this quality preset gets: smoke is what fills the screen, so Medium draws ~3/4 of it and Low
## ~60%, a little bigger gaps rather than a slower frame at the moment of the crash.
static func share(n: int, look: ShaderMaterial) -> int:
	if look != PFX.smoke(): return maxi(1, n)
	return maxi(1, roundi(n * lerpf(0.6, 1.0, clampf((BrushFires.quality() - 0.35) / 0.65, 0.0, 1.0))))

static func _ramp(cols: Array, mid := 0.3) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, cols[0]); g.set_color(1, cols[2])
	g.add_point(mid, cols[1])
	return g

## A wood or fuel flame's colour over one lick: catches, burns, dies back.
static func flame_ramp(k := 1.0) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.65, 1.0])
	g.colors = PackedColorArray([Color(1.8 * k, 0.9 * k, 0.3 * k, 0.0), Color(1.8 * k, 0.95 * k, 0.34 * k, 1.0), Color(1.7 * k, 0.8 * k, 0.24 * k, 0.9), Color(1.4 * k, 0.5 * k, 0.1 * k, 0.0)])
	return g

static func _grow(a: float, b: float) -> Curve:
	var c := Curve.new()
	c.max_value = maxf(a, b)
	c.add_point(Vector2(0, a)); c.add_point(Vector2(0.35, lerpf(a, b, 0.7))); c.add_point(Vector2(1, b))
	return c

func _process(dt: float) -> void:
	t += dt
	if flash:
		flash.light_energy = 40.0 * exp(-t / 0.12)
		if t > 0.8: flash.queue_free(); flash = null
	if column and column.emitting and t > 5.0: column.emitting = false
	if glow:
		glow.light_energy = 14.0 * exp(-t / 1.2) * randf_range(0.85, 1.15)
		if t > 6.0: glow.queue_free(); glow = null
	if fires:
		fires.light_energy = (2.2 + sin(t * 13.0) * 0.4 + randf_range(-0.4, 0.4)) * clampf(t / 1.5, 0.0, 1.0) * clampf((FIRE_T - t) / 4.0, 0.0, 1.0)
	if t > FIRE_T - 3.0:
		for f in _fire_emitters: if is_instance_valid(f): f.emitting = false
	_debris_tick(dt)
	for k in range(_later.size() - 1, -1, -1):
		if t >= _later[k][0]:
			if is_instance_valid(_later[k][1]) and _later[k][1].one_shot: PFX.burst(_later[k][1])
			_later.remove_at(k)
	if t > maxf(LIFE, FIRE_T + 6.0): queue_free()
