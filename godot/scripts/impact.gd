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

## The map's dust colour, dimmed at night (the puffs are unlit).
static func dust_col() -> Color:
	var c: Color = DUST.get(Core.map_id, DUST.desert)
	if G.world and G.world.has_method("is_night") and G.world.is_night(): c = c * 0.22
	return c

var t := 0.0
var flash: OmniLight3D
var column: CPUParticles3D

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
		_fireball(at, size, f2, i * 0.06)
	# burning spray thrown down-range, falling under gravity
	var sp := _parts(70, 2.2, true, Vector3(0, 1, 0), 0.6)
	sp.direction = (hv + Vector3(0, 0.45, 0)).normalized(); sp.spread = 52
	sp.initial_velocity_min = 20.0 * pw; sp.initial_velocity_max = 75.0 * pw; sp.gravity = Vector3(0, -9.8, 0)
	sp.lifetime_randomness = 0.6
	sp.scale_amount_min = 0.8; sp.scale_amount_max = 1.6
	sp.color_ramp = _ramp([Color(fc.r + 0.5, fc.g + 0.4, fc.b + 0.1, 1.0), Color(fc.r * 0.6, fc.g * 0.35, fc.b * 0.15, 0.8), Color(0.1, 0.05, 0.02, 0.0)])
	# sparks in all directions
	var sk := _parts(int(90 * pw) + 10, 1.6, true, Vector3(0, 1.5, 0), 1.0)
	sk.spread = 180; sk.initial_velocity_min = 12; sk.initial_velocity_max = 38; sk.gravity = Vector3(0, -9.8, 0)
	sk.scale_amount_min = 0.25; sk.scale_amount_max = 0.6
	sk.color = Color(fc.r * 1.5, fc.g * 1.5, fc.b * 1.5, 1)
	# the smoke column: keeps feeding for 5 s, rises and spreads for long after
	column = _parts(130, 9.0, false, Vector3(0, 2, 0), 0.0)
	column.one_shot = false; column.explosiveness = 0.0
	column.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; column.emission_sphere_radius = R * 0.35
	column.direction = Vector3.UP; column.spread = 14; column.initial_velocity_min = 2.4; column.initial_velocity_max = 4.5
	column.gravity = Vector3(0, 0.9, 0); column.damping_min = 0.1; column.damping_max = 0.3
	column.scale_amount_min = 4.0 * 1.3; column.scale_amount_max = 7.0 * 1.3
	column.scale_amount_curve = _grow(1.0, 3.0)
	column.color_ramp = _ramp([Color(0.16, 0.13, 0.11, 0.0), Color(0.14, 0.13, 0.12, 0.7), Color(0.34, 0.33, 0.32, 0.0)], 0.12)
	_soil(hv, R, pw)

## The ground opens (impactFx): 160 clods of soil thrown straight up and down-range, heavy, landing over the next
## 1.5-3 s; 40 stones; a ring of 48 dust puffs rolling outward at 60 m/s x strength and spreading to 30+ m; and a
## low dust cloud over 1.5 hull widths that hangs for ~12 s.
func _soil(hv: Vector3, R: float, pw: float) -> void:
	var d := dust_col()
	var dk := Color(d.r * 0.5, d.g * 0.5, d.b * 0.5)
	var geo := _parts(160, 2.4, false, Vector3(0, 0.5, 0), 0.0)
	geo.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; geo.emission_box_extents = Vector3(R * 0.6, 0.4, R * 0.6)
	geo.direction = (Vector3.UP * 1.6 + hv * 0.55).normalized(); geo.spread = 30
	geo.initial_velocity_min = 9.0 * pw; geo.initial_velocity_max = 32.0 * pw; geo.gravity = Vector3(0, -9.8, 0)
	geo.lifetime_randomness = 0.45
	geo.scale_amount_min = 1.0; geo.scale_amount_max = 2.6
	geo.scale_amount_curve = _grow(0.6, 1.6)
	geo.color_ramp = _ramp([Color(dk.r, dk.g, dk.b, 0.95), Color(dk.r * 1.1, dk.g * 1.1, dk.b * 1.1, 0.9), Color(d.r * 0.8, d.g * 0.8, d.b * 0.8, 0.0)], 0.7)
	var st := _parts(40, 2.6, false, Vector3(0, 1.0, 0), 0.0)
	st.direction = (Vector3.UP + hv * 0.4).normalized(); st.spread = 45
	st.initial_velocity_min = 12.0; st.initial_velocity_max = 30.0; st.gravity = Vector3(0, -9.8, 0)
	st.lifetime_randomness = 0.3
	st.scale_amount_min = 0.25; st.scale_amount_max = 0.6
	st.color = Color(0.08, 0.07, 0.06, 1.0)
	var ring := _parts(48, 6.0, false, Vector3(0, 1.0, 0), 0.0)
	ring.direction = Vector3.RIGHT; ring.spread = 180; ring.flatness = 1.0
	ring.initial_velocity_min = 55.0 * pw; ring.initial_velocity_max = 62.0 * pw; ring.gravity = Vector3(0, 0.4, 0)
	ring.damping_min = 14.0 * pw; ring.damping_max = 18.0 * pw
	ring.lifetime_randomness = 0.35
	ring.scale_amount_min = 5.0; ring.scale_amount_max = 6.0
	ring.scale_amount_curve = _grow(1.0, 6.0)
	ring.color_ramp = _ramp([Color(d.r, d.g, d.b, 0.0), Color(d.r, d.g, d.b, 0.55), Color(d.r, d.g, d.b, 0.0)], 0.15)
	dust_burst(self, Vector3.ZERO, int(70 * pw) + 10, R * 1.5, 26.0 * pw, 16.0 * pw, 12.0)

## fxDust(): n puffs of ground dust over a spread, kicked out at up to speed, sized size to ~2x, living ~life s.
static func dust_burst(parent: Node3D, at: Vector3, n: int, spread: float, speed: float, size: float, life: float) -> void:
	var d := dust_col()
	var c := CPUParticles3D.new()
	parent.add_child(c)
	c.position = at
	c.one_shot = true; c.explosiveness = 0.9; c.amount = maxi(1, n); c.lifetime = life
	c.local_coords = false
	var q := QuadMesh.new(); q.material = PFX.puff(false); c.mesh = q
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; c.emission_box_extents = Vector3(spread, spread * 0.2, spread)
	c.direction = Vector3.UP; c.spread = 80; c.initial_velocity_min = speed * 0.2; c.initial_velocity_max = speed
	c.gravity = Vector3(0, 0.3, 0); c.damping_min = speed * 0.25; c.damping_max = speed * 0.45
	c.lifetime_randomness = 0.4
	c.scale_amount_min = size * 0.4; c.scale_amount_max = size
	c.scale_amount_curve = _grow(1.0, 2.2)
	c.color_ramp = _ramp([Color(d.r, d.g, d.b, 0.0), Color(d.r, d.g, d.b, 0.45), Color(d.r, d.g, d.b, 0.0)], 0.12)
	c.emitting = true
	if not parent is CrashImpact:
		parent.get_tree().create_timer(life * 1.5).timeout.connect(c.queue_free)

func _fireball(at: Vector3, size: float, col: Color, delay: float) -> void:
	# fire: 40 over-bright puffs bursting out and up, growing from half to 1.6x the size
	var fl := _parts(40, 1.6, true, at, 0.0)
	fl.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; fl.emission_box_extents = Vector3(size * 0.3, size * 0.2, size * 0.3)
	fl.spread = 75; fl.direction = Vector3.UP; fl.initial_velocity_min = size * 0.2; fl.initial_velocity_max = size * 1.4
	fl.gravity = Vector3(0, 1.0, 0); fl.damping_min = size * 0.5; fl.damping_max = size * 0.9
	fl.lifetime_randomness = 0.6
	fl.scale_amount_min = size * 0.5; fl.scale_amount_max = size * 0.7
	fl.scale_amount_curve = _grow(1.0, 3.2)
	fl.color_ramp = _ramp([Color(col.r * 1.7 + 0.3, col.g * 1.5 + 0.15, col.b * 1.3 + 0.05, 1.0), Color(col.r * 1.1, col.g * 0.7, col.b * 0.45, 0.8), Color(0.2, 0.08, 0.03, 0.0)], 0.3)
	fl.preprocess = 0.0
	if delay > 0: fl.emitting = false; get_tree().create_timer(delay).timeout.connect(func(): if is_instance_valid(fl): fl.emitting = true)
	# its smoke: 30 dark puffs rolling up out of it and spreading to 3x
	var sm := _parts(30, 8.0, false, at + Vector3(0, size * 0.3, 0), 0.0)
	sm.spread = 60; sm.direction = Vector3.UP; sm.initial_velocity_min = size * 0.3; sm.initial_velocity_max = size * 0.9
	sm.gravity = Vector3(0, 0.6, 0); sm.damping_min = size * 0.1; sm.damping_max = size * 0.2
	sm.lifetime_randomness = 0.6
	sm.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; sm.emission_sphere_radius = size * 0.4
	sm.scale_amount_min = size * 0.8; sm.scale_amount_max = size * 1.1
	sm.scale_amount_curve = _grow(1.0, 3.0)
	sm.color_ramp = _ramp([Color(0.12, 0.1, 0.09, 0.0), Color(0.17, 0.15, 0.13, 0.62), Color(0.36, 0.34, 0.32, 0.0)], 0.12)

func _parts(n: int, life: float, additive: bool, at: Vector3, _unused: float) -> CPUParticles3D:
	var c := CPUParticles3D.new()
	add_child(c)
	c.position = at
	c.one_shot = true; c.explosiveness = 0.95; c.amount = maxi(1, n); c.lifetime = life
	c.local_coords = false
	var q := QuadMesh.new()
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true; m.albedo_texture = load("res://scripts/craft.gd")._puff_tex()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if additive: m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.disable_receive_shadows = true
	q.material = PFX.puff(additive); c.mesh = q
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.emitting = true
	return c

static func _ramp(cols: Array, mid := 0.3) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, cols[0]); g.set_color(1, cols[2])
	g.add_point(mid, cols[1])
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
	if t > LIFE: queue_free()
