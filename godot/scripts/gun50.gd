class_name Gun50
extends Node3D
## The M2 .50 cal on the 4x4's roof ring: a pintle, traverse ring, receiver, barrel with its cooling jacket, spade grips
## and the ammo can, built from primitives and hung off the truck's body so it pitches and rolls with the suspension.
## Whoever is on it (the player, or a teammate) aims it at a world direction; it fires heavy rounds with a tracer
## each, a big muzzle flash, a thump you feel and a heat gauge that stops long bursts.
## Sound: while the trigger is held a loop of rounds rendered at exactly the cyclic rate plays (tools/gen_m2_sfx.py),
## so the cadence is the real gun's whatever the frame rate; letting go fades it into the last round's tail.
## Each round throws a brass case and a belt link out of the right of the receiver, tumbling, bouncing and tinkling.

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
# iron sights (cradle frame): a peep ring on the rear leaf and a front post with guard ears, both on one line
# parallel to the bore, so what sits on the post tip is what the round hits (hitscan, no drop at these ranges)
const SIGHT_Y := 0.262
const SIGHT_REAR_Z := 0.22
const SIGHT_FRONT_Z := -0.32
const SIGHT_EYE := Vector3(0, SIGHT_Y, SIGHT_REAR_Z + 0.38)   # over the backplate, cheek on the spade grips
const ADS_ZOOM := 3.0         # field of view divided by this on the sights
const ADS_SPEED := 4.5        # per second: about a quarter second onto the sights
const ADS_SPREAD := 0.45      # spread multiplier on the sights (braced, both hands on the spades)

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
var last_dir := Vector3.ZERO  # the last round's direction, spread included (tests)
var kick := 0.0
var shots := 0
var snd: Node                 # the firing loop (flat for the player's own gun, 3D for a teammate's)
var snd_far := false
var brass: Array = []         # [{node, vel, spin, life, rest}] cases and links in flight or on the ground
var brass_i := 0
const BRASS_N := 70           # cases + links kept (a long burst leaves a scatter)
const BRASS_LIFE := 6.0
static var case_mesh: Mesh
static var link_mesh: Mesh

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
	var steel := Mk.metal(Color(0.09, 0.09, 0.09), 0.55, 0.85)   # parkerized: dull, not a mirror for the sky down the sights
	var dark := Mk.metal(Color(0.05, 0.05, 0.05), 0.8, 0.55)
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
	# rear sight: a folding leaf on its base with a peep ring centred on the sight line
	var sz := SIGHT_REAR_Z
	Mk.box(cradle, Vector3(0.06, 0.025, 0.04), dark, Vector3(0, 0.2, sz))                       # leaf base
	for sx in [-0.024, 0.024]:
		Mk.box(cradle, Vector3(0.004, 0.075, 0.005), dark, Vector3(sx, 0.245, sz))                # leaf sides
	for k in 14:
		var an := TAU * k / 14.0
		Mk.box(cradle, Vector3(0.0045, 0.0022, 0.005), dark, Vector3(cos(an) * 0.0085, SIGHT_Y + sin(an) * 0.0085, sz), Vector3(0, 0, an + PI / 2))
	Mk.box(cradle, Vector3(0.0145, 0.002, 0.004), dark, Vector3(-0.0165, SIGHT_Y, sz))            # aperture slide to the leaf
	Mk.box(cradle, Vector3(0.0145, 0.002, 0.004), dark, Vector3(0.0165, SIGHT_Y, sz))
	# front sight: a post whose flat tip sits on the sight line, between two guard ears, a fleck of luminous paint on top
	var fz := SIGHT_FRONT_Z
	Mk.box(cradle, Vector3(0.05, 0.03, 0.03), dark, Vector3(0, 0.205, fz))                         # base on the jacket
	Mk.box(cradle, Vector3(0.003, SIGHT_Y - 0.22, 0.006), dark, Vector3(0, (SIGHT_Y + 0.22) / 2.0, fz))
	for sx in [-0.017, 0.017]:
		Mk.box(cradle, Vector3(0.005, 0.05, 0.012), dark, Vector3(sx, 0.245, fz))
	var dot := StandardMaterial3D.new()
	dot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot.albedo_color = Color(0.55, 1.0, 0.6)
	Mk.box(cradle, Vector3(0.003, 0.0014, 0.004), dot, Vector3(0, SIGHT_Y - 0.0007, fz))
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
	if case_mesh == null:
		# a .50 BMG case: 99 mm of brass, 20 mm across the base, bottlenecked; a belt link is a bent steel strip
		var root := Node3D.new()
		var br := Mk.metal(Color(0.78, 0.58, 0.25), 0.3, 0.95)
		Mk.cyl(root, 0.0105, 0.0102, 0.07, br, Vector3(0, -0.012, 0), Vector3.ZERO, 10)
		Mk.cyl(root, 0.0072, 0.0102, 0.014, br, Vector3(0, 0.03, 0), Vector3.ZERO, 10)
		Mk.cyl(root, 0.0072, 0.0072, 0.016, br, Vector3(0, 0.045, 0), Vector3.ZERO, 10)
		Mk.cyl(root, 0.0108, 0.0108, 0.004, br, Vector3(0, -0.048, 0), Vector3.ZERO, 10)
		case_mesh = Mk.merge(root)
		root.free()
		var lk := Node3D.new()
		var st := Mk.metal(Color(0.12, 0.12, 0.11), 0.5, 0.8)
		Mk.box(lk, Vector3(0.026, 0.003, 0.034), st, Vector3(0, 0, 0))
		Mk.box(lk, Vector3(0.026, 0.012, 0.003), st, Vector3(0, 0.006, 0.016))
		link_mesh = Mk.merge(lk)
		lk.free()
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

## The eye behind the rear sight, on the sight line (moves back with the cradle on recoil).
func sight_eye_world() -> Vector3:
	return cradle.global_transform * SIGHT_EYE

func tick(dt: float) -> void:
	_sound_tick()
	_brass(dt)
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
const AI_HIT := 0.15          # share of bursts aimed on the target itself; the rest are near misses
var ai_tgt: Char
var burst := 0
var burst_n := 8
var pause := 0.0
var think := 0.0
var miss := Vector3.ZERO      # where this burst walks: a near miss beside, over or at the feet of the target (or on it)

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
		var was := ai_tgt
		ai_tgt = _pick()
		if ai_tgt != was: _new_miss()
	if not (fair_game(ai_tgt) and ai_tgt.pos.distance_to(v.pos) < AI_RANGE): ai_tgt = null
	var want: Vector3 = Core.fwd_of(v.yaw)
	if ai_tgt: want = (ai_tgt.center() + miss - tip.global_position).normalized()
	aim_world(want, dt, AI_SLEW)
	pause -= dt
	if ai_tgt and G.hostile_enabled() and pause <= 0.0 and barrel_dir().angle_to(want) < AI_ON:
		if trigger(tip.global_position, barrel_dir(), false):
			burst += 1
			if burst >= burst_n:
				burst = 0; burst_n = randi_range(6, 10); pause = randf_range(0.7, 1.4)
				_new_miss()

## Each burst from a teammate on the gun is mostly a near miss (the player is meant to land the kills; see
## mission TEAM_*): a metre or two beside or over the target, or into the dirt at its feet. On an alien the team
## may finish (mission.team_may_kill) every burst goes on it.
func _new_miss() -> void:
	if ai_tgt == null or randf() < (1.0 if G.mission and G.mission.team_may_kill(ai_tgt) else AI_HIT): miss = Vector3.ZERO; return
	var d: Vector3 = (ai_tgt.center() - v.pos).normalized()
	var side: Vector3 = d.cross(Vector3.UP).normalized()
	miss = side * randf_range(1.2, 2.8) * (1.0 if randf() < 0.5 else -1.0) + Vector3(0, randf_range(-1.2, 1.4), 0)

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

# ---------------------------------------------------------------- sound
func _sound_on(by_player: bool) -> void:
	var far := not by_player
	if snd == null or snd_far != far:
		if snd: snd.queue_free()
		snd_far = far
		var st = G._stream("m2_far_loop" if far else "m2_loop")
		if st == null: return
		st = st.duplicate()
		if st is AudioStreamOggVorbis: st.loop = true
		if far:
			var p3 := AudioStreamPlayer3D.new(); p3.unit_size = 14.0; p3.max_distance = 1800.0
			p3.volume_db = 4.0 + linear_to_db(G.settings.vol)
			tip.add_child(p3); snd = p3
		else:
			var p2 := AudioStreamPlayer.new(); p2.volume_db = linear_to_db(G.settings.vol)
			add_child(p2); snd = p2
		snd.stream = st
	if not snd.playing: snd.play(0.0)

## The trigger let go (no round for a cycle and a half): fade the loop into the last round's tail.
func _sound_tick() -> void:
	if snd == null or not snd.playing: return
	if G.t - last_shot > 60.0 / RPM * 1.5:
		snd.stop()
		G.sfx("m2_far_tail" if snd_far else "m2_tail", tip.global_position if snd_far else Vector3.INF, 2.0 if snd_far else -1.0, 1.0, 1800)

# ---------------------------------------------------------------- brass
func _eject() -> void:
	var cb := cradle.global_basis
	var right := cb.x.normalized()
	var up := cb.y.normalized()
	var back := cb.z.normalized()
	var at: Vector3 = cradle.global_transform * Vector3(0.1, 0.02, 0.04)
	var carry: Vector3 = Core.fwd_of(v.yaw) * v.speed   # the truck's own way
	for kind in ["case", "link"]:
		var e: Dictionary
		if brass.size() < BRASS_N:
			var mi := MeshInstance3D.new()
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			G.root3d.add_child(mi)
			e = {"node": mi}
			brass.append(e)
		else:
			e = brass[brass_i]; brass_i = (brass_i + 1) % BRASS_N
		var mi: MeshInstance3D = e.node
		mi.mesh = case_mesh if kind == "case" else link_mesh
		mi.visible = true
		var off := Vector3.ZERO if kind == "case" else -back * 0.06
		mi.global_position = at + off
		mi.global_basis = cb * Basis(Vector3.RIGHT, PI / 2)
		var sp := 1.0 if kind == "case" else 0.7
		e.vel = carry + (right * randf_range(1.6, 2.6) + up * randf_range(0.6, 1.4) + back * randf_range(0.0, 0.6)) * sp
		e.spin = Vector3(randf_range(-25, 25), randf_range(-12, 12), randf_range(-25, 25))
		e.life = BRASS_LIFE
		e.rest = false
		e.kind = kind
		e.tink = kind == "case" and randf() < 0.45

func _floor_at(p: Vector3) -> float:
	var h := Core.height_at(p.x, p.z)
	# the truck's bed and bonnet catch what falls on them
	var l: Vector3 = v.global_transform.affine_inverse() * p
	if absf(l.x) < v.half_w and absf(l.z) < v.half_l - 0.4: h = maxf(h, (v.global_transform * Vector3(l.x, 0.95, l.z)).y)
	return h

func _brass(dt: float) -> void:
	for e in brass:
		var mi: MeshInstance3D = e.node
		if not mi.visible: continue
		e.life -= dt
		if e.life <= 0.0: mi.visible = false; continue
		if e.rest:
			# one lying on the truck falls off when the truck moves out from under it
			if _floor_at(mi.global_position) < mi.global_position.y - 0.05: e.rest = false
			else: continue
		e.vel += Vector3(0, -9.8, 0) * dt
		var p: Vector3 = mi.global_position + e.vel * dt
		var fl := _floor_at(p) + 0.012
		if p.y < fl:
			p.y = fl
			if e.tink:
				e.tink = false
				G.sfx("cas" + str(1 + randi() % 3), p, -6.0, randf_range(0.72, 0.85), 60)
			if absf(e.vel.y) < 1.2: e.rest = true; e.spin = Vector3.ZERO
			e.vel = Vector3(e.vel.x * 0.45, -e.vel.y * 0.3, e.vel.z * 0.45)
			e.spin *= 0.5
		mi.global_position = p
		var s: Vector3 = e.spin * dt
		mi.global_basis = mi.global_basis * Basis.from_euler(s)
		if e.rest:
			# lie on its side
			var y := mi.global_basis.get_euler().y
			mi.global_basis = Basis(Vector3.UP, y) * Basis(Vector3.FORWARD, PI / 2)

func _exit_tree() -> void:
	for e in brass:
		if is_instance_valid(e.node): e.node.queue_free()

## Pull the trigger this frame. from/dir: the line of fire (the player's view, or the barrel). Returns true on a shot.
func trigger(from: Vector3, dir: Vector3, by_player: bool, sights := 0.0) -> bool:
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
	var spread := (SPREAD + absf(v.speed) * SPREAD_MOVE) * lerpf(1.0, ADS_SPREAD, sights)
	var b := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)
	var d := (dir + b.x * randf_range(-spread, spread) + b.y * randf_range(-spread, spread)).normalized()
	last_dir = d
	_sound_on(by_player)
	_eject()
	if by_player and G.stats: G.stats.shots = G.stats.get("shots", 0) + 1
	if by_player and G.player: G.player.last_shot = G.t
	if not by_player and G.stats: G.stats.team_shots = G.stats.get("team_shots", 0) + 1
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
		M.impact_fx(res.point, res.normal, Color.WHITE, "hull" if res.get("hull", false) else "ground")
		if shots % 2 == 0: M.impact_fx(res.point + Vector3(0, 0.2, 0), res.normal)
	return true
