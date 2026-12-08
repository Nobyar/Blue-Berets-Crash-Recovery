class_name Gun50
extends Node3D
## The M2 .50 cal on the 4x4's roof ring: a pintle, traverse ring, receiver, barrel with its cooling jacket, spade grips
## and the ammo can, built from primitives and hung off the truck's body so it pitches and rolls with the suspension.
## Whoever is on it (the player, or a teammate later) aims it at a world direction; it fires heavy rounds with a tracer
## each, a big muzzle flash, a thump you feel and a heat gauge that stops long bursts.

const RPM := 550.0           # M2 cyclic rate
const DMG := 120.0           # per round on the body (head x2, legs x0.7, as the rifles)
const SPREAD := 0.0035       # radians, standing still
const SPREAD_MOVE := 0.0012  # extra spread per m/s of truck speed
const RANGE := 1500.0
const HEAT_SHOT := 0.028     # a burst of ~35 rounds heats it to the stop
const HEAT_COOL := 0.24      # per second once the trigger is let go
const HEAT_OK := 0.4         # overheated: cools to this before it fires again
const PITCH_MIN := -0.85     # steep enough to hit a swarm drone at the truck's side
const PITCH_MAX := 0.8
const EYE := Vector3(-0.13, 0.9, 0.95)    # the gunner's eye, on the traverse ring, above and behind the grips

var v: Node3D                 # the truck
var top := 1.9                # roof height in the truck's frame
var ring: Node3D              # traverse (yaw, truck frame)
var cradle: Node3D            # elevation (pitch)
var tip: Node3D               # muzzle end of the barrel
var flash: MuzzleFlash
var light: OmniLight3D
var crew: Variant = null      # "player", or a teammate later
var heat := 0.0
var hot := false
var cd := 0.0
var last_shot := -9.0
var kick := 0.0
var shots := 0

static func mount_on(truck: Node3D) -> Gun50:
	var g := Gun50.new()
	g.v = truck
	truck.body.add_child(g)
	g._build()
	return g

func _build() -> void:
	# the roof: highest point of the truck model in its body frame
	var hi := 1.7
	for mi in v.body.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.get_parent() == self or not m.visible: continue
		var ab: AABB = (v.body.global_transform.affine_inverse() * m.global_transform) * m.mesh.get_aabb()
		if ab.size.x > 0.8: hi = maxf(hi, ab.end.y)   # the roll cage, not the whip aerial
	top = hi
	position = Vector3(0, top, 0.35)
	var olive := Mk.metal(Color(0.21, 0.22, 0.17), 0.6, 0.5)
	var steel := Mk.metal(Color(0.09, 0.09, 0.09), 0.38, 0.9)
	var dark := Mk.metal(Color(0.05, 0.05, 0.05), 0.5, 0.7)
	# the ring mount on the roof
	Mk.cyl(self, 0.3, 0.34, 0.07, olive, Vector3(0, 0.035, 0), Vector3.ZERO, 20)
	ring = Node3D.new(); add_child(ring)
	Mk.cyl(ring, 0.05, 0.065, 0.42, olive, Vector3(0, 0.25, 0))           # pintle post
	cradle = Node3D.new(); cradle.position = Vector3(0, 0.5, 0); ring.add_child(cradle)
	Mk.box(cradle, Vector3(0.2, 0.06, 0.34), olive, Vector3(0, -0.06, -0.02))   # cradle
	# receiver, feed cover, backplate and spade grips
	Mk.box(cradle, Vector3(0.18, 0.2, 0.68), steel, Vector3(0, 0.07, 0.0))
	Mk.box(cradle, Vector3(0.17, 0.05, 0.36), dark, Vector3(0, 0.195, 0.05))
	Mk.box(cradle, Vector3(0.2, 0.18, 0.05), steel, Vector3(0, 0.07, 0.36))
	for sx in [-0.075, 0.075]:
		Mk.cyl(cradle, 0.018, 0.018, 0.17, dark, Vector3(sx, 0.07, 0.43), Vector3(PI / 2, 0, 0), 8)
		Mk.cyl(cradle, 0.017, 0.017, 0.1, dark, Vector3(sx, 0.07, 0.52), Vector3.ZERO, 10)
	Mk.box(cradle, Vector3(0.07, 0.035, 0.04), dark, Vector3(0, 0.08, 0.44))    # butterfly trigger
	# rear sight leaf and front post
	Mk.box(cradle, Vector3(0.05, 0.07, 0.012), dark, Vector3(0, 0.25, 0.22))
	Mk.box(cradle, Vector3(0.012, 0.06, 0.012), dark, Vector3(0, 0.205, -0.32))
	# barrel: the perforated jacket at the receiver, the long barrel, the flash hider
	Mk.cyl(cradle, 0.052, 0.052, 0.28, steel, Vector3(0, 0.08, -0.48), Vector3(PI / 2, 0, 0), 14)
	for k in 5:
		Mk.cyl(cradle, 0.056, 0.056, 0.012, dark, Vector3(0, 0.08, -0.37 - k * 0.055), Vector3(PI / 2, 0, 0), 14)
	Mk.cyl(cradle, 0.027, 0.03, 1.0, steel, Vector3(0, 0.08, -1.1), Vector3(PI / 2, 0, 0), 12)
	Mk.cyl(cradle, 0.034, 0.03, 0.1, dark, Vector3(0, 0.08, -1.64), Vector3(PI / 2, 0, 0), 12)
	Mk.box(cradle, Vector3(0.12, 0.03, 0.05), dark, Vector3(0, 0.05, -0.95))   # carrying handle
	# ammo can on the left and the belt into the feed tray
	Mk.box(cradle, Vector3(0.13, 0.2, 0.3), olive, Vector3(-0.2, -0.02, 0.03))
	Mk.box(cradle, Vector3(0.1, 0.025, 0.08), Mk.metal(Color(0.45, 0.36, 0.16), 0.4, 0.9), Vector3(-0.12, 0.13, 0.02), Vector3(0, 0, -0.5))
	for mi in find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	tip = Node3D.new(); tip.position = Vector3(0, 0.08, -1.72); cradle.add_child(tip)
	flash = MuzzleFlash.new(); tip.add_child(flash)
	light = OmniLight3D.new(); light.light_color = Color(1.0, 0.7, 0.35); light.omni_range = 9.0; light.light_energy = 0.0
	tip.add_child(light)

## Turn the gun to a world direction: at once for the player (the view is the aim), or slewed at max_rate rad/s.
func aim_world(dir: Vector3, dt: float = 0.0, max_rate: float = INF) -> void:
	var loc: Vector3 = global_basis.orthonormalized().inverse() * dir.normalized()
	var want_y := atan2(-loc.x, -loc.z)
	var want_p := clampf(asin(clampf(loc.y, -1, 1)), PITCH_MIN, PITCH_MAX)
	if max_rate == INF:
		ring.rotation.y = want_y; cradle.rotation.x = want_p
	else:
		ring.rotation.y += clampf(Core.ang_diff(want_y, ring.rotation.y), -max_rate * dt, max_rate * dt)
		cradle.rotation.x += clampf(want_p - cradle.rotation.x, -max_rate * dt, max_rate * dt)

func barrel_dir() -> Vector3:
	return -tip.global_basis.z.normalized()

func eye_world() -> Vector3:
	return ring.global_transform * EYE

func tick(dt: float) -> void:
	cd -= dt
	if G.t - last_shot > 0.5: heat = maxf(0.0, heat - HEAT_COOL * dt)
	if hot and heat <= HEAT_OK: hot = false
	kick = maxf(0.0, kick - dt * 10.0)
	cradle.position.z = kick * 0.04
	light.light_energy = maxf(0.0, light.light_energy - dt * 90.0)
	flash.tick(dt)

## A teammate on the gun while the player drives: picks the nearest hostile occupant in sight within AI_RANGE,
## slews onto it at AI_SLEW and fires bursts of 6-10 once the barrel is on it. Never before the crash (the craft must
## be down) and never at anything that is not hostile; with nothing to shoot the gun swings back over the bonnet.
const AI_RANGE := 260.0
const AI_SLEW := 1.3          # rad/s
const AI_ON := 0.035          # rad: on target, fire
var ai_tgt: Char
var burst := 0
var burst_n := 8
var pause := 0.0
var think := 0.0

static func fair_game(a: Char) -> bool:
	return a != null and is_instance_valid(a) and not a.dead and a.hostile and not a.hidden and not a.inside and not a.captured

func crew_tick(c: Char, dt: float) -> void:
	# the gunner stands in the bed behind the gun, head and shoulders over the roll cage, turning with it
	var bd := barrel_dir()
	c.pos = ring.global_transform * Vector3(EYE.x + 0.13, EYE.y - 1.62, EYE.z)
	c.yaw = Core.yaw_to(bd.x, bd.z)
	c.pose = "stand"; c.speed_now = 0.0; c.aim = 1.0
	c.animate(dt)
	think -= dt
	if think <= 0.0:
		think = 0.4
		ai_tgt = _pick()
	if not (fair_game(ai_tgt) and ai_tgt.pos.distance_to(v.pos) < AI_RANGE): ai_tgt = null
	var want: Vector3 = Core.fwd_of(v.yaw)
	if ai_tgt: want = (ai_tgt.center() - tip.global_position).normalized()
	aim_world(want, dt, AI_SLEW)
	pause -= dt
	if ai_tgt and G.hostile_enabled() and pause <= 0.0 and barrel_dir().angle_to(want) < AI_ON:
		if trigger(tip.global_position, barrel_dir(), false):
			burst += 1
			if burst >= burst_n:
				burst = 0; burst_n = randi_range(6, 10); pause = randf_range(0.7, 1.4)

func _pick() -> Char:
	if not G.hostile_enabled(): return null
	var best: Char = null
	var bd := AI_RANGE
	var from: Vector3 = tip.global_position
	for a in G.aliens:
		if not fair_game(a): continue
		var d: float = a.pos.distance_to(v.pos)
		if d < bd and Core.terrain_los(from, a.center()): bd = d; best = a
	return best

## Pull the trigger this frame. from/dir: the line of fire (the player's view, or the barrel). Returns true on a shot.
func trigger(from: Vector3, dir: Vector3, by_player: bool) -> bool:
	if cd > 0 or hot: return false
	cd += 60.0 / RPM
	if cd < 0: cd = 0.0
	last_shot = G.t
	shots += 1
	heat += HEAT_SHOT
	if heat >= 1.0: heat = 1.0; hot = true; G.sfx("slide", tip.global_position, -6, 0.6)
	kick = 1.0
	flash.fire(3.2)
	light.light_energy = 9.0
	var spread := SPREAD + absf(v.speed) * SPREAD_MOVE
	var b := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)
	var d := (dir + b.x * randf_range(-spread, spread) + b.y * randf_range(-spread, spread)).normalized()
	G.sfx("dmr" + str(1 + randi() % 3), Vector3.INF if by_player else tip.global_position, 0.0 if by_player else 2.0, randf_range(0.58, 0.64), 1800)
	if by_player and G.stats: G.stats.shots = G.stats.get("shots", 0) + 1
	var res: Dictionary = G.player.shoot_ray(from, d, RANGE)
	var M = G.mission
	if M == null: return true
	var mz: Vector3 = tip.global_position
	if res.point.distance_to(mz) > 3.0: M.tracer(mz + d * 1.0, res.point, Color(1.0, 0.42, 0.22))
	if res.has("char"):
		var ch: Char = res.char
		var dmg: float = DMG * (2.0 if res.part == "head" else (0.7 if res.part == "legs" else 1.0))
		if by_player: G.stats.hits = G.stats.get("hits", 0) + 1
		# a teammate's burst only counts on what it was meant for: a hostile (the ray can pass a pleading one)
		if by_player or fair_game(ch): M.damage_char(ch, dmg, d, "player" if by_player else "team")
	elif res.has("ground"):
		M.impact_fx(res.point, res.normal)
		if shots % 2 == 0: M.impact_fx(res.point + Vector3(0, 0.2, 0), res.normal, Color(0.5, 0.45, 0.38))
	return true
