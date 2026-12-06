extends Node3D
## The craft: four species' hulls, the summoning, flight over the working area, DEW-7 disruption, per-species evasion
## (EV_* in 05_craft.js), the fall steered into FALL_BAND, the first impact (which arms the combat rule) and the wreck.

const SUMMON_T := 15.0
const SPOT_FRAC := 0.55
const SKY_R := 260.0
const FALL_BAND := [380.0, 950.0]
const EV := {
	"grey": {"heat": 2.2, "turn": [0.7, 1.6], "dist": [180, 520], "speed": 900.0, "shed": 7.0},
	"insectoid": {"heat": 1.4, "turn": [0.6, 1.4], "dist": [200, 480], "speed": 200.0, "shed": 7.0},
	"reptilian": {"heat": 2.6, "turn": [1.2, 2.6], "dist": [220, 520], "speed": 0.0, "gone": [0.9, 1.6], "shed": 7.0},
	"nordic": {"heat": 2.0, "turn": [1.0, 2.0], "dist": [300, 600], "speed": 125.0, "shed": 15.0},
}

var species := "grey"
var S: Dictionary
var R := 21.0
var state := "flying"   # flying | falling | wrecked
var summon := SUMMON_T
var dis := 0.0           # disruption 0..100
var heat := 0.0
var beam_t := 0.0
var crashed := false
var hit_once := false
var moves := 0
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var ang_vel := Vector3.ZERO
var tgt := Vector3.ZERO
var wander_t := 0.0
var gone_t := 0.0
var fall_t := 0.0
var fall_goal := Vector3.ZERO
var settle_t := 0.0
var light_k := 1.0
var spin := 0.0
var lights: Array[StandardMaterial3D] = []
var glow: OmniLight3D
var hull: Node3D
var drones: Array = []
var hatch_p := Vector3.ZERO
var hatch_n := Vector3.ZERO
var smoke: CPUParticles3D
var fire: CPUParticles3D
var trail: CPUParticles3D
var t := 0.0

func setup(sp: String) -> void:
	species = sp
	S = Core.SPECIES[sp]
	R = S.R * Core.CRAFT_SCALE
	_build()
	var F: Vector3 = Core.LM.fob
	var a := randf() * TAU
	var sx := lerpf(F.x, Core.AREA.x, SPOT_FRAC)
	var sz := lerpf(F.z, Core.AREA.z, SPOT_FRAC)
	pos = Vector3(sx + cos(a) * 60, 0, sz + sin(a) * 60)
	pos.y = Core.height_at(pos.x, pos.z) + randf_range(S.alt[0], S.alt[1]) + 80
	tgt = pos
	position = pos
	visible = false

# ---------------------------------------------------------------- models
func _build() -> void:
	hull = Node3D.new()
	add_child(hull)
	var k: float = R / S.R
	var lc: Color = S.light
	match species:
		"grey":
			var hm := Mk.metal(Color(0.8, 0.83, 0.85), 0.12, 0.85)
			var prof := [[0, 0.95], [2.6, 0.85], [3.1, 0.7], [4.6, 0.5], [6.2, 0.2], [6.9, 0.04], [7, 0], [6.9, -0.05], [6.0, -0.3], [4.2, -0.6], [2.4, -0.82], [1.4, -0.9], [0, -0.9]]
			var p2 := []
			for p in prof: p2.append([p[0] * k, p[1] * k])
			Mk.inst(hull, Mk.lathe(p2, 72), hm)
			var dm := Mk.metal(Color(0.7, 0.76, 0.8), 0.06, 0.9)
			Mk.sphere(hull, 2.7 * k, dm, Vector3(0, 0.8 * k, 0), Vector3(1, 0.72, 1), 40)
			var tor := TorusMesh.new(); tor.inner_radius = 2.65 * k; tor.outer_radius = 2.85 * k; tor.rings = 48
			Mk.inst(hull, tor, hm, Vector3(0, 0.82 * k, 0))
			for i in 18:
				var a := TAU * i / 18
				var m := Mk.emissive(lc, 5.0); lights.append(m)
				Mk.sphere(hull, 0.16 * k, m, Vector3(cos(a) * 6.55 * k, -0.12 * k, sin(a) * 6.55 * k), Vector3.ONE, 8)
			var bm := Mk.emissive(Color(1, 1, 1), 8.0); lights.append(bm)
			Mk.cyl(hull, 1.2 * k, 1.2 * k, 0.05, bm, Vector3(0, -0.92 * k, 0), Vector3.ZERO, 32)
		"insectoid":
			var cm := Mk.mat(Color(0.12, 0.14, 0.1), 0.35, 0.3)
			var prof := [[0, 0.8], [2.0, 0.75], [4.0, 0.45], [5.6, 0.15], [6, 0], [5.6, -0.2], [3.6, -0.55], [1.5, -0.75], [0, -0.8]]
			var p2 := []
			for p in prof: p2.append([p[0] * k, p[1] * k])
			Mk.inst(hull, Mk.lathe(p2, 48), cm)
			for i in 9:
				var a := TAU * i / 9
				var rib := Mk.box(hull, Vector3(5.2 * k, 0.12 * k, 0.4 * k), cm, Vector3(cos(a) * 2.8 * k, 0.45 * k, sin(a) * 2.8 * k), Vector3(0, -a, -0.17))
			for i in 24:
				var a := TAU * i / 24
				var m := Mk.emissive(lc, 4.0); lights.append(m)
				Mk.sphere(hull, 0.12 * k, m, Vector3(cos(a) * 5.75 * k, 0.0, sin(a) * 5.75 * k), Vector3.ONE, 6)
			for d in 4:
				var dn := Node3D.new(); add_child(dn)
				var dp := []
				for p in prof: dp.append([p[0] * k * 0.28, p[1] * k * 0.28])
				Mk.inst(dn, Mk.lathe(dp, 24), cm)
				var m2 := Mk.emissive(lc, 4.0); lights.append(m2)
				Mk.cyl(dn, 1.4 * k * 0.28 * 4, 1.4 * k * 0.28 * 4, 0.1, m2, Vector3(0, -0.2, 0), Vector3.ZERO, 16)
				drones.append(dn)
		"reptilian":
			var wm := Mk.metal(Color(0.92, 0.92, 0.9), 0.22, 0.15)
			var cap := Mk.capsule(hull, 2.6 * k, 9 * k * 2, wm, Vector3.ZERO, Vector3(0, 0, PI / 2))
			var m := Mk.emissive(Color(1.0, 0.45, 0.15), 2.5); lights.append(m)
			var band := Mk.capsule(hull, 2.62 * k, 9 * k * 1.2, m, Vector3.ZERO, Vector3(0, 0, PI / 2))
			band.scale = Vector3(1, 1, 0.08)
			var aura := StandardMaterial3D.new()
			aura.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			aura.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; aura.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			aura.albedo_color = Color(1.0, 0.4, 0.12, 0.12); aura.cull_mode = BaseMaterial3D.CULL_FRONT
			var halo := Mk.capsule(hull, 3.6 * k, 9 * k * 2.3, aura, Vector3.ZERO, Vector3(0, 0, PI / 2))
			halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		"nordic":
			var gm := Mk.metal(Color(0.95, 0.82, 0.5), 0.15, 1.0)
			for s in [-1, 1]:
				var wing := Node3D.new(); hull.add_child(wing)
				wing.rotation.y = s * 0.62
				var c := Mk.capsule(wing, 1.6 * k, 9 * k, gm, Vector3(s * 3.6 * k, 0, 1.6 * k), Vector3(0, 0, PI / 2))
				c.scale = Vector3(1, 1, 1.6)
				c.scale.y = 0.35
				for i in 6:
					var m := Mk.emissive(Color(1.0, 0.85, 0.5), 3.0); lights.append(m)
					Mk.sphere(wing, 0.22 * k, m, Vector3(s * (1.5 + i * 1.1) * k, -0.4 * k, 2.6 * k), Vector3.ONE, 8)
			Mk.sphere(hull, 2.4 * k, gm, Vector3(0, 0, 0), Vector3(1.2, 0.4, 1.0), 24)
	glow = OmniLight3D.new()
	glow.light_color = lc
	glow.omni_range = R * 7.0
	glow.light_energy = 3.0
	glow.position = Vector3(0, -R * 0.2, 0)
	add_child(glow)
	for mi in find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

# ---------------------------------------------------------------- flight
func _sky_spot(from_player: Vector3, ev: Dictionary) -> Vector3:
	# a new bearing and range as seen from the player, kept on the leash round the working area
	var cur := Core.yaw_to(pos.x - from_player.x, pos.z - from_player.z)
	for i in 20:
		var turn := randf_range(ev.turn[0], ev.turn[1]) * (1 if randf() < 0.5 else -1)
		var d := randf_range(ev.dist[0], ev.dist[1])
		var a := cur + turn
		var p := from_player + Core.fwd_of(a) * d
		if Vector2(p.x - Core.AREA.x, p.z - Core.AREA.z).length() < SKY_R or i == 19:
			p.y = Core.height_at(p.x, p.z) + randf_range(S.alt[0], S.alt[1])
			return p
	return tgt

func arrive() -> void:
	summon = 0.0
	visible = true
	position = pos
	if G.mission: G.mission.on_craft_arrived(self)

func beam(dt: float) -> void:
	if state != "flying" or summon > 0 or gone_t > 0: return
	dis = minf(100.0, dis + 8.2 * dt)
	heat += dt
	beam_t = 0.4
	if dis >= 100.0: disable()
	elif heat > EV[species].heat: _evade()

func _evade() -> void:
	var ev: Dictionary = EV[species]
	heat = 0.0
	moves += 1
	dis = maxf(0.0, dis - ev.shed)
	var pp: Vector3 = G.player.pos if G.player else Core.LM.fob
	tgt = _sky_spot(pp, ev)
	if species == "grey":
		_flash(); pos = tgt; _flash()
	elif species == "reptilian":
		gone_t = randf_range(ev.gone[0], ev.gone[1]); visible = false; _flash()
	if G.mission: G.mission.on_craft_moved(self)

func _flash() -> void:
	if G.mission: G.mission.spark_burst(pos, S.light, 30)

func _process(dt: float) -> void:
	t += dt
	if summon > 0:
		summon -= dt
		if summon <= 0: arrive()
		return
	beam_t = maxf(0.0, beam_t - dt)
	if beam_t <= 0: heat = maxf(0.0, heat - dt * 0.5)
	match state:
		"flying": _fly(dt)
		"falling": _fall(dt)
		"wrecked": _wrecked(dt)
	position = pos
	# lights: steady, stutter as systems fail
	var stut := 1.0
	if state == "flying" and dis > 20.0 and randf() < dis / 300.0: stut = randf() * 0.3
	if state == "wrecked": stut = light_k * (0.6 + 0.4 * sin(t * 7.0)) if randf() > 0.05 else 0.0
	for m in lights: m.emission_energy_multiplier = (4.0 + 2.0 * sin(t * 2.5)) * stut
	glow.light_energy = 3.0 * stut

func _fly(dt: float) -> void:
	if gone_t > 0:
		gone_t -= dt
		if gone_t <= 0: pos = tgt; visible = true; _flash()
		return
	wander_t -= dt
	if wander_t <= 0:
		wander_t = randf_range(6, 12)
		var a := randf() * TAU
		var r := randf() * SKY_R * 0.7
		var cx: float = Core.AREA.x + cos(a) * r
		var cz: float = Core.AREA.z + sin(a) * r
		tgt = Vector3(cx, Core.height_at(cx, cz) + randf_range(S.alt[0], S.alt[1]), cz)
	var ev: Dictionary = EV[species]
	var to := tgt - pos
	var sp := 14.0
	if moves > 0 and to.length() > 30: sp = maxf(sp, ev.speed if ev.speed > 0 else 30.0)
	var want := to.limit_length(sp) if to.length() > 1 else Vector3.ZERO
	vel = vel.lerp(want, minf(1.0, dt * (3.0 if species == "insectoid" else 1.2)))
	pos += vel * dt
	pos.y += sin(t * 0.8) * 0.15
	spin += dt * (0.6 if species in ["grey", "insectoid"] else 0.0)
	var tilt := Vector3(vel.z, 0, -vel.x) * 0.004
	if species in ["reptilian", "nordic"]:
		var hd := Core.yaw_to(vel.x, vel.z) if Vector2(vel.x, vel.z).length() > 2 else rotation.y
		rotation = Vector3(tilt.x, lerp_angle(rotation.y, hd + PI / 2 if species == "reptilian" else hd, dt * 1.5), tilt.z)
	else:
		hull.rotation.y = spin
		rotation = Vector3(tilt.x, 0, tilt.z)
	for i in drones.size():
		var dn: Node3D = drones[i]
		var a := t * 0.9 + TAU * i / drones.size()
		dn.position = Vector3(cos(a) * R * 2.2, sin(t * 1.3 + i) * 4.0, sin(a) * R * 2.2)

# ---------------------------------------------------------------- the fall
func disable() -> void:
	if state != "flying": return
	if summon > 0: arrive()
	state = "falling"
	dis = 100.0
	fall_t = 0.0
	visible = true
	gone_t = 0
	# steer the fall so it lands in FALL_BAND metres from the FOB, toward the lake
	var F: Vector3 = Core.LM.fob
	var d := Vector2(pos.x - F.x, pos.z - F.z)
	var dist := clampf(d.length(), FALL_BAND[0], FALL_BAND[1])
	var dir := d.normalized() if d.length() > 1 else Vector2(Core.SITES.ux, Core.SITES.uz)
	fall_goal = Vector3(F.x + dir.x * dist + randf_range(-40, 40), 0, F.z + dir.y * dist + randf_range(-40, 40))
	var flat := Vector3(fall_goal.x - pos.x, 0, fall_goal.z - pos.z)
	var tfall := sqrt(2.0 * maxf(10.0, pos.y - Core.height_at(fall_goal.x, fall_goal.z)) / (9.81 * 0.82))
	vel = flat / maxf(tfall, 1.0) + Vector3(0, 4, 0)
	ang_vel = Vector3(randf_range(-0.6, 0.6), randf_range(-1, 1), randf_range(-0.6, 0.6))
	trail = _emitter("smoke" if species == "reptilian" else "glow")
	trail.emitting = true
	if G.mission: G.mission.on_craft_disabled(self)

func _fall(dt: float) -> void:
	fall_t += dt
	vel.y -= 9.81 * 0.82 * dt
	vel.x *= 1.0 - 0.12 * dt
	vel.z *= 1.0 - 0.12 * dt
	pos += vel * dt
	rotation += ang_vel * dt
	var r := R * 0.32
	var h := Core.height_at(pos.x, pos.z)
	if pos.y - r < h:
		if not crashed:
			crashed = true    # the one place hostile behaviour is enabled
			G.stats.crash_t = G.t
		var n := Core.normal_at(pos.x, pos.z)
		pos.y = h + r
		var vn := vel.dot(n)
		if vn < 0:
			var imp := -vn
			var e := 0.12 if imp > 40 else (0.28 if imp > 12 else (0.18 if imp > 4 else 0.0))
			vel -= n * (1.0 + e) * vn
			if imp > 6:
				var first := not hit_once
				hit_once = true
				var pw := clampf(imp / 40.0, 0.2, 1.5)
				var rect := Core.deform(pos.x, pos.z, R * (0.9 + pw * 0.7), (0.5 + pw * 1.7) * 1.4)
				G.world.refresh_rect(rect, pos, R * 1.4)
				pos.y = Core.height_at(pos.x, pos.z) + r
				if G.mission: G.mission.on_craft_impact(self, pw, first)
			vel *= 0.8
			ang_vel *= 0.6
		vel.x *= 1.0 - 2.5 * dt
		vel.z *= 1.0 - 2.5 * dt
		ang_vel *= 1.0 - 3.0 * dt
		settle_t += dt
		if vel.length() < 2.0 or settle_t > 6.0: _settle()

func _settle() -> void:
	state = "wrecked"
	vel = Vector3.ZERO
	if trail: trail.emitting = false
	var gd := R * 0.5
	var n := Vector3(Core.height_at(pos.x - gd, pos.z) - Core.height_at(pos.x + gd, pos.z), 2 * gd, Core.height_at(pos.x, pos.z - gd) - Core.height_at(pos.x, pos.z + gd)).normalized()
	n = (n + Vector3(randf_range(-0.14, 0.14), 0, randf_range(-0.14, 0.14))).normalized()
	var yaw := randf() * TAU
	var b := Basis(Vector3.UP, yaw)
	b = Basis(Quaternion(Vector3.UP, n)) * b
	var rect := Core.deform(pos.x, pos.z, R * 1.3, 0.7, 0.5)
	G.world.refresh_rect(rect, pos, R * 1.3)
	pos.y = Core.height_at(pos.x, pos.z) + R * 0.06
	basis = b
	rotation = basis.get_euler()
	position = pos
	light_k = 0.6 if species == "nordic" else 0.35
	smoke = _emitter("smoke")
	smoke.position = Vector3(0, R * 0.2, 0)
	smoke.emitting = true
	if species == "reptilian":
		fire = _emitter("fire"); fire.emitting = true
	# hatch: on the side facing the FOB, on the hull's rim
	var F: Vector3 = Core.LM.fob
	var to := Vector3(F.x - pos.x, 0, F.z - pos.z).normalized()
	var side := to.rotated(Vector3.UP, randf_range(-0.6, 0.6))
	var rim := R * (0.62 if species != "reptilian" else 0.45)
	hatch_p = pos + side * rim
	hatch_p.y = maxf(Core.height_at(hatch_p.x, hatch_p.z) + 1.0, pos.y + 0.3)
	hatch_n = side
	if G.mission: G.mission.on_wreck_settled(self)

func _wrecked(dt: float) -> void:
	light_k = maxf(0.08, light_k - dt * 0.004)
	glow.light_energy = 2.0 * light_k

func _emitter(kind: String) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	add_child(p)
	p.top_level = kind != "smoke" or state != "wrecked"
	p.local_coords = false
	var q := QuadMesh.new()
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _puff_tex()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	q.material = m
	p.mesh = q
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	match kind:
		"smoke":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
			p.amount = 90; p.lifetime = 14.0; p.emission_sphere_radius = R * 0.3
			p.direction = Vector3(0.2, 1, 0); p.spread = 18; p.initial_velocity_min = 2.5; p.initial_velocity_max = 5.0
			p.gravity = Vector3(0.6, 0.35, 0.2); p.scale_amount_min = R * 0.25; p.scale_amount_max = R * 0.45
			p.scale_amount_curve = _curve(0.4, 1.6)
			p.color_ramp = _ramp(Color(0.12, 0.11, 0.1, 0.0), Color(0.16, 0.15, 0.14, 0.55), Color(0.3, 0.3, 0.3, 0.0))
		"glow":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			var c: Color = S.light
			p.amount = 80; p.lifetime = 2.5; p.emission_sphere_radius = R * 0.4
			p.initial_velocity_min = 0; p.initial_velocity_max = 2; p.gravity = Vector3.ZERO
			p.scale_amount_min = R * 0.2; p.scale_amount_max = R * 0.4
			p.color_ramp = _ramp(Color(c.r * 2, c.g * 2, c.b * 2, 0.8), Color(c.r, c.g, c.b, 0.4), Color(c.r, c.g, c.b, 0.0))
		"fire":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			p.amount = 60; p.lifetime = 1.4; p.emission_sphere_radius = R * 0.35
			p.direction = Vector3.UP; p.spread = 15; p.initial_velocity_min = 3; p.initial_velocity_max = 7; p.gravity = Vector3(0, 2, 0)
			p.scale_amount_min = 2.0; p.scale_amount_max = 4.5
			p.color_ramp = _ramp(Color(2.5, 1.2, 0.4, 0.9), Color(1.8, 0.5, 0.1, 0.6), Color(0.2, 0.1, 0.05, 0.0))
	p.global_position = global_position
	return p

static var _puff: Texture2D
static func _puff_tex() -> Texture2D:
	if _puff: return _puff
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2(x - 31.5, y - 31.5).length() / 32.0
			var n := Core.vnoise(x * 0.15, y * 0.15) * 0.5 + Core.vnoise(x * 0.4, y * 0.4) * 0.5
			var a := clampf(1.0 - d, 0, 1)
			img.set_pixel(x, y, Color(1, 1, 1, clampf(a * a * (0.5 + n), 0, 1)))
	_puff = ImageTexture.create_from_image(img)
	return _puff

static func _ramp(a: Color, b: Color, c: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, a); g.set_color(1, c)
	g.add_point(0.3, b)
	return g

static func _curve(a: float, b: float) -> Curve:
	var c := Curve.new()
	c.max_value = 3.0
	c.add_point(Vector2(0, a)); c.add_point(Vector2(1, b))
	return c
