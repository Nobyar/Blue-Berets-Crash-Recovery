extends Node
## Mission flow (intercept → bring it down → secure → recover → extract), radio beats, team and occupant AI,
## projectiles and effects. Line texts are copied verbatim from 055_lines.js / 06_game.js so the voice pack plays them.

# the summoning: the Psionic Asset opens the session and calls the craft in (the team's acknowledgements and the "pulling"
# beat were cut, Raybon: too much chatter); then two spotter calls with a fix, not three
const SUMMON_BEATS := [[2.5, "open"], [10.0, "near"]]
const SPOT_BEATS := [0.0, 12.0]
const PING_QUIET_M := 150.0   # a ping nearer than this to its target only moves the marker
const SUMMON := {
	"open": ["Session is open. All three of us are on it. We are reaching out past the weather.", "We have a mind out there. Very far. We are reaching for it now.", "Eyes closed, hands on the table. We are calling it in.", "We have a thread to it. Thin. We are pulling on it."],
	"ack": {"lead": ["Copy, Psionic Asset. All elements, eyes on the sky. Nobody fires until it is here.", "Copy. Bring it to us, Psionic Asset. Everyone else, quiet on the net."],
		"a1": ["Bravo One copies. Eyes up on the ridgeline.", "Bravo One, scanning north to east. Nothing yet."],
		"weapons": ["Hammer is up. Emitter is warm. Waiting on the tent.", "Hammer copies. Array is charged. Give me something to shoot."]},
	"pull": ["It hears us. It does not want to come. We are pulling.", "It is resisting. Hold the picture. Hold it.", "We have its attention. It is turning toward the valley.", "It is fighting the thread. Two of us are holding, one is pulling.", "It is heavy. Like dragging a boat ashore with our minds."],
	"near": ["It is close. It is coming through. Any second.", "Almost here. Watch the sky over the camp.", "Here it comes. It is crossing over now.", "It is slipping through. Eyes up, all of you."],
	"ping": ["Not yet. We are still pulling it in.", "It is not here yet. Give us a few seconds.", "We are holding the thread. It is on its way.", "Wait. The session is working. It is coming."],
	"arrive": ["That is the one we called.", "It came through. That is our contact.", "There. That is the mind we were holding."],
	"spot": {"a1": ["Contact, contact!", "Eyes on! Bravo One has it.", "Still on it. Tracking."], "a2": ["Contact! I have it!", "Bravo Two, eyes on.", "Moving. Updating."],
		"a3": ["Contact! There, there!", "Bravo Three has the craft.", "It is moving. New fix."], "weapons": ["Hammer has it.", "Hammer, eyes on. Tracking.", "Hammer, still on it."]},
	"tok": ["Bearing", "Range", "meters.", "Low on the horizon.", "High.", "Almost overhead."],
}
const BRIEF := {"grey": "a classic saucer. Silver disc, domed top. One white light underneath, pulsing slow.", "insectoid": "a cluster of saucers — one large, several small, ribbed like shell. Green light along the rim.", "reptilian": "white, smooth, oblong — a tic tac. No wings, no exhaust. A dull orange glow around it. It will come in low.", "nordic": "a boomerang. Wide, silent, a yellow sheen on it. It… it is aware of us."}
const FORM := {"lead": [-2.5, 3.5], "a1": [3.0, 2.5], "a2": [-5.0, 6.0], "a3": [5.5, 6.5], "tech": [0.5, 8.5]}
const WRECK_HOLD := 33.0
const CONVOY_GAP := 70.0   # metres the team's 4x4 keeps behind the player's truck along its track
const PARK_GAP := 28.0     # once the player is out: stop this far short along the track (within ~33 m of the truck)
const PARK_R := 34.0       # and dismount once stopped within this of it
## The team opens up the moment a fight starts and keeps it loud, but leaves the kills to the player (Raybon, Dec 9:
## the player should land 80-85% of them). Most rounds crack past a metre or two wide or kick dirt at the feet; the
## few that land wound but stop short of killing, except on the odd alien the team is allowed to finish (TEAM_KILL_P)
## or one the player has left alone for a long while (a safety net so the team can't be overrun by a sleeping player).
const TEAM_RANGE := 150.0                 # m: teammates open fire on any hostile in sight this close (was 90)
const TEAM_HIT := 0.12                    # share of rifle rounds put on the body
const TEAM_HIT_OWN := 0.35                # on an alien the team may finish (TEAM_KILL_P): the old, true rate
const TEAM_MISS := Vector2(0.8, 2.2)      # m: how wide of the target a near miss passes
const TEAM_KILL_P := 0.18                 # share of hostiles the team may finish off themselves (dealt out evenly, not by dice)
const TEAM_WOUND := 0.35                  # otherwise team hits leave at least this share of its health
const TEAM_TAKEOVER := 25.0               # s an alien has been in the fight with the player not firing (TEAM_IDLE) before the team finishes it
const TEAM_IDLE := 8.0
const TEAM_TAKEOVER_DRIVE := 8.0          # s, instead, while the player is at the wheel (a teammate on the .50 can't wait on him)
var team_quota := randf()                 # running tally for TEAM_KILL_P: each hostile adds it, a whole one is the team's

var world: Node3D
var fob: Node3D
var killcam: Node
var player: Node3D
var craft: Node3D
var trucks: Array = []
var parked: Array = []   # vehicles parked at the FOB for the player: pulse-array truck, Antarctic snowmobiles
var bolts: Array = []
var fx: Array = []
var summon_s := {}
var spot_s := {}
var last_b := 0
var objective := ""
var objsub := ""
var fix := Vector3.INF      # compass fix from the psionic assets / spotters
var fix_label := ""
var hatch_dist := -1.0    # metres to the hatch by way of the compass point (HATCH fix), for the compass label
var hatch_round := false   # the HATCH fix is leading round the hull, not straight at the hatch
var hatch_reach := false   # close enough to place the charge
var ping_cd := 0.0
var lz := Vector3.INF
var lz_node: Node3D
var item: Node3D
var chamber: Chamber   # the room behind the hatch (chamber.gd): built while the team drives in, opened by the breach
var hatch_mark: Node3D
var hatch: CraftHatch     # the species' hatch model on the wreck (craft_hatch.gd)
var charge_t := -1.0
var timers: Array = []
var team_mounted := false
var convoy: Node3D = null      # the 4x4 the team rides in behind the player
var last_lead: Node3D = null   # the truck the player last drove or rode the gun of
var arrived := false
var visited := false
var hatch_open := false
var _hole: Node3D       # the dark stand-in opening a breach leaves when the hatch model isn't up yet
var tagged := false
var wreck_t := 0.0
var finished := false
var horror: Horror

func later(sec: float, f: Callable) -> void:
	timers.append([G.t + sec, f])

func digits3(n: float) -> String:
	return str(roundi(n) % 360).pad_zeros(3)

func spell(s: String) -> Array:
	var o := []
	for ch in s: o.append(ch)
	return o

func rng_str(p: Vector3, step: int) -> String:
	return str(maxi(step, roundi(Vector2(p.x - player.pos.x, p.z - player.pos.z).length() / step) * step))

func elev_idx(p: Vector3) -> int:
	var el := rad_to_deg(atan2(p.y - (player.pos.y + 1.6), Vector2(p.x - player.pos.x, p.z - player.pos.z).length()))
	return 2 if el > 55 else (1 if el > 16 else 0)

func set_objective(a: String, b: String) -> void:
	objective = a; objsub = b

# ---------------------------------------------------------------- start
func start(w: Node3D, sp: String) -> void:
	world = w
	G.mission = self
	G.species = sp
	G.stats = {"species": sp, "start": G.t, "shots": 0, "hits": 0, "killed": 0, "captured": 0, "casualties": 0, "escaped": 0, "deaths": 0}
	killcam = load("res://scripts/killcam.gd").new()
	add_child(killcam)
	fob = load("res://scripts/fob.gd").new()
	world.add_child(fob)
	fob.build()
	var tc := {"desert": Color(0.62, 0.55, 0.42), "antarctic": Color(0.85, 0.86, 0.86), "jungle": Color(0.3, 0.34, 0.24), "tundra": Color(0.4, 0.42, 0.36)}
	for i in 2:
		var v = load("res://scripts/vehicle.gd").new()
		world.add_child(v)
		var s: Array = fob.truck_spots[i]
		v.setup(s[0], s[1], tc.get(Core.map_id, Color(0.5, 0.5, 0.45)))
		trucks.append(v)
	trucks[1].ai = false
	G.vehicles = trucks.duplicate()
	# the pulse-array truck parks beside them (drivable)
	if fob.truck_spots.size() > 2:
		var pv = load("res://scripts/vehicle.gd").new()
		world.add_child(pv)
		pv.setup(fob.truck_spots[2][0], fob.truck_spots[2][1], Color.WHITE, "pulse")
		parked.append(pv)
		G.vehicles.append(pv)
	# two snowmobiles parked beside the 4x4 line on the Antarctic map, as SLED_PARK in 05b_sled.js
	if Core.map_id == "antarctic":
		var F: Vector3 = Core.LM.fob
		for sp_ in [[19.0, 21.0, 2.6], [22.5, 18.5, 2.6]]:
			var sv = load("res://scripts/vehicle.gd").new()
			world.add_child(sv)
			sv.setup(Vector3(F.x + sp_[0], 0, F.z + sp_[1]), sp_[2], Color.WHITE, "sled")
			parked.append(sv)
			G.vehicles.append(sv)
	player = load("res://scripts/player.gd").new()
	G.player = player
	world.add_child(player)
	if world.bunker and not world.bunker.BK.is_empty():
		var sp_: Array = world.bunker.spawn_point()
		world.bunker.reset_door()
		player.spawn_at(sp_[0], sp_[1])
	else:
		player.spawn_at(fob.spawn, fob.face)
	_build_team()
	horror = Horror.new()
	add_child(horror)
	craft = load("res://scripts/craft.gd").new()
	world.add_child(craft)
	craft.setup(sp)
	G.craft = craft
	# build now, under the loading cover, what would otherwise be built mid-mission: the occupants' rigs (they come out
	# at the crash), the horror ghost's, and the second craft of the "second" ending
	AlienRig.warm([sp, "grey"] if sp == "nordic" else ([sp, "reptilian_brute"] if sp == "reptilian" else [sp]))
	horror.prepare(sp)
	craft.prep_wreck()   # the dented hull for after the crash, built now under the loading cover
	craft.skin_ray(Vector3.ZERO, Vector3.UP)   # and the skin the DEW strike sits on, so the first hit doesn't hitch
	G.phase = "intercept"
	set_objective("INTERCEPT", "Get eyes on the craft: follow the bearing on the compass")
	G.radio("lead", "All stations, this is Actual. Psionic assets have a lock. This is not a drill. Mount up.")
	summon_s = {"t0": G.t, "i": 0}

func _build_team() -> void:
	var roles := ["lead", "a1", "a2", "a3", "tech"]
	for i in roles.size():
		var a := TAU * i / roles.size()
		var p: Vector3 = fob.dish_slots.get(roles[i], fob.dish_spot + Vector3(cos(a) * 2.2, 0, sin(a) * 2.2))
		var c := Char.new()
		world.add_child(c)
		c.setup("soldier", p, {"role": roles[i], "hp": 150.0})
		c.yaw = Core.yaw_to(fob.dish_spot.x - p.x, fob.dish_spot.z - p.z)
		if roles[i] == "tech": c.pose = "kneel"
		G.team.append(c)

# ---------------------------------------------------------------- per frame
func tick(dt: float) -> void:
	_blast_tick()
	for i in range(timers.size() - 1, -1, -1):
		if G.t >= timers[i][0]:
			var f: Callable = timers[i][1]
			timers.remove_at(i)
			f.call()
	ping_cd -= dt
	pulse_cd = maxf(0.0, pulse_cd - dt)
	_summon()
	_phase(dt)
	G.pmark("story")
	if player.veh:
		player.veh.tick(dt)
		player.pos = player.veh.pos
		player.position = player.veh.position
		player.veh.chase_cam(player.cam, player.vyaw, player.pitch, dt)
	for tr in trucks + parked:
		if tr != player.veh and tr.ai: tr.tick(dt)
		elif tr != player.veh: tr._place(dt)
	for tr in trucks:
		if tr.gun50: tr.gun50.tick(dt)
	if player.gun: player.gun_cam(dt)
	G.pmark("vehicles")
	_team(dt)
	G.pmark("team")
	_aliens(dt)
	G.pmark("aliens")
	_bolts(dt)
	_fx(dt)
	G.pmark("fx")
	if horror: horror.tick(dt)
	G.pmark("horror")
	fob.tick(dt, world.is_night())
	G.pmark("camp")
	if world.bunker:
		world.bunker.tick(dt)
		world.bunker.ground_for(player.pos.x, player.pos.z, player.pos.y + 0.1)  # refresh .under for the player
		if player.cam: world.bunker.show_rooms(player.cam.global_position)
	world.under_k = lerpf(world.under_k, 1.0 if world.bunker and world.bunker.under else 0.0, minf(1.0, dt * 2.5))
	if G.phase == "intercept" and objective == "INTERCEPT":
		var want := "Take the stairs up and open the blast door" if world.bunker and world.bunker.under else "Get eyes on the craft: follow the bearing on the compass"
		if objsub != want and (objsub.begins_with("Take the stairs") or objsub.begins_with("Get eyes")): objsub = want
	G.pmark("bunker")
	world.update_grass(player.pos)
	G.pmark("plants")
	if lz_node: lz_node.get_child(0).material_override.albedo_color.a = 0.25 + 0.15 * sin(G.t * 4.0)
	if hatch_mark: hatch_mark.visible = not hatch_open and arrived

func _summon() -> void:
	if summon_s.size() > 0 and craft.summon > 0:
		var i: int = summon_s.i
		if i < SUMMON_BEATS.size() and G.t - summon_s.t0 >= SUMMON_BEATS[i][0]:
			summon_s.i += 1
			var b: String = SUMMON_BEATS[i][1]
			if b == "ack":
				var r: String = G.pick(SUMMON.ack.keys())
				G.radio(r, G.pick(SUMMON.ack[r]))
			else:
				G.radio("viewer", G.pick(SUMMON[b]), {"pri": 2})
	if spot_s.size() > 0 and craft.state == "flying":
		var k: int = spot_s.i + 1
		if k >= SPOT_BEATS.size(): spot_s = {}
		elif G.t - spot_s.t0 >= SPOT_BEATS[k]:
			spot_s.i = k
			if craft.visible: spot_call(spot_s.who[k], k)

func on_craft_arrived(c: Node3D) -> void:
	summon_s = {}
	fix = c.pos; fix_label = "CONTACT"
	var who := ["a1", "a2", "a3", "weapons"]
	who.shuffle()
	spot_s = {"t0": G.t, "i": 0, "who": who}
	spot_call(who[0], 0)
	var ar: String = G.pick(SUMMON.arrive)
	G.radio("viewer", ar + " " + BRIEF[c.species], {"vo": [ar, BRIEF[c.species]], "pri": 2})
	G.radio("lead", "Six, take the emitter and get eyes on it. Call the psionic assets if you lose it. Bring it down close.", {"pri": 2})
	spark_burst(c.pos, c.S.light, 40)

func spot_call(role: String, k: int) -> void:
	var head: String = SUMMON.spot[role][k]
	var b := digits3(Core.bearing_deg(craft.pos.x - player.pos.x, craft.pos.z - player.pos.z))
	var r := rng_str(craft.pos, 50)
	var el: String = SUMMON.tok[3 + elev_idx(craft.pos)]
	fix = craft.pos; fix_label = "CONTACT"
	var vo := [head, "Bearing"] + spell(b) + ["Range"] + spell(r) + ["meters.", el]
	G.radio(role, "%s Bearing %s. Range %s meters. %s" % [head, "-".join(spell(b)), r, el], {"vo": vo, "pri": 2})

func on_craft_moved(c: Node3D) -> void:
	fix = c.tgt

func _phase(dt: float) -> void:
	var c := craft
	if G.phase == "intercept" and c.summon <= 0:
		if c.dis > 1 or (c.pos.distance_to(player.pos) < 1500 and Core.terrain_los(player.cam.global_position, c.pos)):
			G.phase = "bringdown"
			set_objective("BRING IT DOWN", "Slot 5: hold the emitter on the craft until its systems fail")
			G.radio("lead", "Six, Actual. You have visual. Weapons free. Bring it down.")
	elif G.phase == "bringdown" and c.state == "flying":
		var b := int(c.dis / 25.0)
		if b > last_b:
			last_b = b
			var lines := ["", "Effect on target. Lights are stuttering.", "Half its systems are gone. Stay on it.", "Hull is failing. Stay on it!"]
			if b < lines.size(): G.radio("weapons", lines[b])
	elif G.phase == "secure" and G.wreck.has("pos"):
		wreck_t += dt
		var wp: Vector3 = G.wreck.pos
		var d := Vector2(player.pos.x - wp.x, player.pos.z - wp.z).length()
		if d < 70: visited = true
		if d < 150 and not arrived:
			arrived = true
			fix = c.hatch_p; fix_label = "HATCH"
			G.radio("lead", G.pick(["Visual on the wreck. It is burning.", "Eyes on the wreck. Still burning. Nobody touch anything that glows."]))
			G.radio("a1", "Popping flares. Marking the perimeter.")
			G.radio("viewer", "I can feel the heat from here. It is not all fire.")
			_flares()
		if arrived and not hatch_open:
			var rs: Array = c._route_step(player.pos)
			fix = rs[0]; fix_label = "HATCH"
			hatch_round = fix != c.hatch_p
			hatch_dist = rs[1]
			hatch_reach = c.near_hatch(player.pos)
		elif hatch_open and fix_label == "HATCH":
			fix = c.hatch_p; hatch_round = false; hatch_reach = false
		var live := live_aliens()
		if not visited: objsub = "Wreck %d m" % d
		elif not hatch_open: objsub = ("BREACH IN %d — GET CLEAR" % ceili(charge_t)) if charge_t > 0 else "Follow HATCH on the compass to the breach point, then place a charge (F)"
		else: objsub = "Occupants unresolved: %d" % live.size()
		if hatch_open and wreck_t > 6 and live.is_empty() and _all_released():
			G.phase = "recover"
			set_objective("RECOVER THE TECH", "One piece worth taking, in the chamber past the hatch. Find it and tag it (F)")
			G.radio("lead", "Site is secure. Salvage, you are up. Six, tag anything that matters. Clock is running.")
			later(6.0, func(): G.radio("tech", "Kit is down. Work light on the hull. Bring me what you tag."))
			_place_item()
	elif G.phase == "recover":
		objsub = "Go in through the hatch, find the tech and tag it"
	elif G.phase == "extract":
		var d := Vector2(player.pos.x - lz.x, player.pos.z - lz.z).length()
		objsub = "LZ %d m" % d
		if d < 9 and not finished: finish()
	if charge_t > 0:
		charge_t -= dt
		if charge_t <= 0: _breach()

func live_aliens() -> Array:
	var o := []
	for a in G.aliens:
		if not (a.dead or a.captured or a.beh == "gone" or (a.beh == "playdead" and a.hostile == false and a.kind == "grey")): o.append(a)
	return o

func _all_released() -> bool:
	for a in G.aliens:
		if a.inside: return false
	return true

# ---------------------------------------------------------------- craft events
func on_craft_disabled(c: Node3D) -> void:
	G.radio("weapons", G.pick(["Systems failure! It is coming down!", "Target is dead in the air. Falling!"]))
	G.radio("viewer", "It is falling. We are tracking the impact.")
	fix = c.fall_goal; fix_label = "IMPACT"
	spark_burst(c.pos, c.S.light, 60)

func on_craft_impact(c: Node3D, pw: float, first: bool) -> void:
	explosion(c.pos, 1.0 + pw, first)
	player.shake_at(c.pos, (9.0 if first else 2.5) * pw)
	if first:
		CrashImpact.spawn(world, c.pos, c.in_dir, c.R, pw, c.species)
		ShockFront.spawn(world, Vector3(c.pos.x, Core.height_at(c.pos.x, c.pos.z), c.pos.z), pw, CrashImpact.FLASHCOL.get(c.species, Color.WHITE))
		_shellshock(c)
		later(2.5, func():
			var bd := digits3(Core.bearing_deg(c.pos.x - player.pos.x, c.pos.z - player.pos.z))
			var rg := str(roundi(c.pos.distance_to(player.pos) / 50.0) * 50)
			G.radio("viewer", "Impact. Bearing %s, range %s meters." % ["-".join(spell(bd)), rg], {"vo": ["Impact. Bearing"] + spell(bd) + ["Range"] + spell(rg) + ["meters."], "pri": 2}))

## The first impact as the player lives it (impactFx + updateShock in 05_craft.js): in sight, a white flash and a
## slow-motion beat; then the pressure wave arrives at the speed of sound and throws the view, rings the ears,
## muffles the world and shoves the player away from the blast. Strength falls off from 1.3 near the impact to
## nothing past 1.2 km.
var blast := {}
func _shellshock(c: Node3D) -> void:
	var d: float = c.pos.distance_to(player.pos)
	var top: Vector3 = c.pos + Vector3(0, 20, 0)
	if Core.terrain_los(player.cam.global_position, top):
		player.whiteout = maxf(player.whiteout, clampf(0.5 - d / 900.0, 0.0, 0.3))
		if d < 1400.0: G.slow_t = 1.1
	var bp := clampf(1.5 - d / 800.0, 0.0, 1.3)
	var dir := Vector3(player.pos.x - c.pos.x, 0, player.pos.z - c.pos.z).normalized()
	# the boom travels at the speed of sound whatever the distance; the shove and the ringing only come close in
	blast = {"t": G.t + d / 343.0, "pw": bp, "dir": dir, "d": d}

## The boom as it reaches the player (crash_boom: a crack, a falling sub thump, a long rolling rumble), the same boom
## coming back off the hills a second or two later (crash_echo), and, close enough, the pressure wave itself.
const BOOM_FAR := 2600.0   # metres at which the boom has faded to its floor
func _blast_tick() -> void:
	if blast.is_empty() or G.t < blast.t: return
	var b := blast
	blast = {}
	var d: float = b.get("d", 0.0)
	var g := clampf(1.15 - d / BOOM_FAR, 0.25, 1.0)
	if G.amb:
		G.amb.play("crash_boom", g)
		G.amb.play("crash_echo", g * 0.55, Vector3.INF, 1.0, 1.1 + d / 1800.0)
	if player.dead or b.pw <= 0.05: return
	player.shake = minf(2.5, player.shake + 1.6 * b.pw)
	player.concussion(clampf(b.pw * 0.8, 0.0, 1.0))
	if player.veh == null: player.vel += b.dir * 3.5 * b.pw
	_gust(b.dir, b.pw)

## The pressure wave going past the player: a roaring rush of air, grit and dust streaming by along the blast, and every
## plant around whipped over and back for a few seconds.
func _gust(dir: Vector3, pw: float) -> void:
	if G.amb: G.amb.play("blast_rush", clampf(0.45 + pw * 0.45, 0.0, 1.0))
	if world.plants and world.plants.has_method("gust"): world.plants.gust(Vector2(dir.x, dir.z), pw)
	var c := CPUParticles3D.new()
	world.add_child(c)
	c.global_position = player.pos - dir * 26.0 + Vector3(0, 1.5, 0)
	c.one_shot = true; c.explosiveness = 0.6; c.amount = int(60 + 70 * pw); c.lifetime = 2.4
	c.local_coords = false
	PFX.dress(c, PFX.smoke())
	c.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; c.emission_box_extents = Vector3(14, 2.5, 14)
	c.direction = (dir + Vector3(0, 0.12, 0)).normalized(); c.spread = 12
	c.initial_velocity_min = 22.0 * pw + 8.0; c.initial_velocity_max = 40.0 * pw + 12.0
	c.gravity = Vector3(0, -1.0, 0); c.damping_min = 6.0; c.damping_max = 12.0
	c.lifetime_randomness = 0.4
	c.scale_amount_min = 1.2; c.scale_amount_max = 3.2
	c.scale_amount_curve = CrashImpact._grow(1.0, 2.5)
	var d: Color = CrashImpact.dust_col()
	c.color_ramp = CrashImpact._ramp([Color(d.r, d.g, d.b, 0.0), Color(d.r, d.g, d.b, 0.5), Color(d.r, d.g, d.b, 0.0)], 0.15)
	PFX.burst(c)
	fx.append({"kind": "once", "node": c, "t": 0.0, "life": 3.0})

func on_wreck_settled(c: Node3D, staged := false) -> void:
	var esc: Array = G.wreck.get("escorts", [])   # escorts that came down first (escorts.gd) stay solid
	G.wreck = {"pos": c.pos, "R": c.R, "species": c.species, "foot": c.footprint(), "top": c.pos.y + float(c.FOOT_TOP.get(c.species, 2.5)) * Core.CRAFT_SCALE, "mask": c.mask}
	if not esc.is_empty(): G.wreck["escorts"] = esc
	G.phase = "secure"
	fix = c.pos; fix_label = "WRECK"
	set_objective("SECURE THE SITE", "Drive to the wreck. Clear or capture the occupants")
	G.radio("lead", G.pick(["Impact. All elements, sound off, then move to the site.", "Quiet on the net. All elements, converge on the crash. Slow."]))
	later(9.0, func(): G.radio("a2", G.pick(["No wind. No insects. Nothing.", "Nobody trained us for what is in there."])))
	_spawn_occupants(c)
	if horror: horror.on_secure()
	# LZ 230 m from the wreck toward the FOB
	var F: Vector3 = Core.LM.fob
	var dv := Vector2(F.x - c.pos.x, F.z - c.pos.z).normalized()
	lz = Vector3(clampf(c.pos.x + dv.x * 230, -Core.EDGE + 50, Core.EDGE - 50), 0, clampf(c.pos.z + dv.y * 230, -Core.EDGE + 50, Core.EDGE - 50))
	lz.y = Core.height_at(lz.x, lz.z)
	# the species' hatch on the hull (craft_hatch.gd), and the team's marking on it: a thin paint line and a
	# chemlight, only noticeable up close (hatch_mark.gd)
	if hatch: hatch.queue_free()
	if chamber and is_instance_valid(chamber): chamber.queue_free()
	chamber = null
	if staged: _hatch_staged(c); return
	hatch = CraftHatch.build(world, c)
	hatch_mark = HatchMark.build(world, c, hatch)
	_prepare_chamber(c)

## The room behind the hatch, fitted to the hatch's opening over the next frames (chamber.gd). If the hatch was
## already blown (the charge went on before the hatch model was up), the door is thrown and the room opens at once,
## so the way in and the tech's place inside always exist.
func _prepare_chamber(c: Node3D) -> void:
	if chamber and is_instance_valid(chamber): chamber.queue_free()
	chamber = Chamber.new()
	world.add_child(chamber)
	chamber.prepare(c, hatch)
	if hatch_open: _open_chamber()

## Open the room behind the blown hatch (once): the door off, the doorway cut, the stand-in hole gone.
func _open_chamber() -> void:
	if chamber == null or not is_instance_valid(chamber) or chamber.opened: return
	chamber.open()
	# the door is thrown once the room is laid out, so it lands clear of the room's ramp and the walk out (blow)
	if hatch and is_instance_valid(hatch): hatch.blow(craft.hatch_stand_p, chamber)
	if _hole and is_instance_valid(_hole): _hole.queue_free()
	_hole = null

## The hatch model a step a frame (CraftHatch.build_staged); until it is up, the charge goes on craft.hatch_p.
func _hatch_staged(c: Node3D) -> void:
	hatch = null
	var h: CraftHatch = await CraftHatch.build_staged(world, c)
	if not is_instance_valid(h): return
	if c != craft or not is_inside_tree(): h.queue_free(); return
	hatch = h
	hatch_mark = HatchMark.build(world, c, hatch)
	_prepare_chamber(c)

func _flares() -> void:
	var wp: Vector3 = G.wreck.pos
	var base := atan2(player.pos.z - wp.z, player.pos.x - wp.x)
	for i in 4:
		var o: float = [-0.9, 0.0, 0.9, PI][i]
		later(2.5 + i * 1.8, func():
			var a := base + o
			var r: float = G.wreck.R + randf_range(20, 28)
			var p := Vector3(wp.x + cos(a) * r, 0, wp.z + sin(a) * r)
			p.y = Core.height_at(p.x, p.z)
			var fl := OmniLight3D.new(); fl.light_color = Color(1.0, 0.18, 0.08); fl.omni_range = 28; fl.light_energy = 3.0
			world.add_child(fl); fl.global_position = p + Vector3(0, 0.6, 0)
			fl.set_meta("flare", true)
			var m := Mk.cyl(world, 0.025, 0.025, 0.3, Mk.emissive(Color(1, 0.12, 0.05), 6.0), p + Vector3(0, 0.08, 0), Vector3(0, 0, 1.4), 6)
			fx.append({"kind": "flare", "light": fl, "t": 0.0}))

# ---------------------------------------------------------------- occupants
## Occupants per craft (Raybon, Dec 9): greys 4, insectoids 7, reptilians 5, Nordics 3. INSIDE of them stay in the
## hull and come out after the breach; the rest are already out round the wreck when the team arrives. Nordics are
## the exception: all of them stay in and step out of the blown hatch (_emerge_start).
const OCCUPANTS := {"grey": 4, "insectoid": 7, "reptilian": 5, "nordic": 3}
const INSIDE := {"grey": 1, "insectoid": 3, "reptilian": 2, "nordic": 1}
## Reptilian craft also carry one brute (ReptBody.BRUTE), on top of OCCUPANTS: he comes out of the hatch this many
## seconds after the last of the others, bent double under the 2.7 m door frame, and straightens up BRUTE_RISE seconds
## later as he steps clear of the hull.
const BRUTE_AFTER := 3.5
const BRUTE_RISE := 1.6

func _spawn_occupants(c: Node3D) -> void:
	var sp: String = c.species
	var wp: Vector3 = c.pos
	var base := atan2(player.pos.z - wp.z, player.pos.x - wp.x)
	var slot := [0]
	var mk := func(beh: String, o: Dictionary) -> Char:
		var a := Char.new()
		world.add_child(a)
		var d := {"beh": beh, "hidden": true, "inside": true, "hostile": false}
		d.merge(o, true)
		a.setup(sp, wp + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2)), d)
		a.visible = not a.hidden
		G.aliens.append(a)
		return a
	var out := func(beh: String, o: Dictionary) -> Char:
		o.merge({"inside": false, "hidden": false}, true)
		var a: Char = mk.call(beh, o)
		var s: int = slot[0]
		var ang := base + PI + (1 if s % 2 else -1) * (0.5 + 0.55 * (s >> 1)) + randf_range(-0.15, 0.15)
		slot[0] += 1
		var d: float = c.R * 0.9 + randf_range(2.5, 6)
		a.pos = Vector3(wp.x + cos(ang) * d, 0, wp.z + sin(ang) * d)
		a.pos.y = Core.height_at(a.pos.x, a.pos.z)
		a.yaw = Core.yaw_to(player.pos.x - a.pos.x, player.pos.z - a.pos.z)
		a.visible = true
		return a
	# OCCUPANTS aboard in all; INSIDE of them stay in the hull until the breach, the rest are out round the wreck
	var n_out: int = OCCUPANTS[sp] - INSIDE[sp]
	match sp:
		"grey":
			# two starers and one playing dead outside; the runner bolts from the hatch
			for i in n_out - 1: out.call("stare", {"hostile": true})
			mk.call("flee", {})
			var d: Char = out.call("playdead", {}); d.pose = "down"; d.fall_over(Vector3.RIGHT)
		"insectoid":
			for i in n_out: out.call("swarm", {"hostile": true, "life": randf_range(20, 34)})
			for i in INSIDE[sp]: mk.call("swarm", {"hostile": true, "delay": i * randf_range(0.5, 1.4), "life": randf_range(16, 30)})
		"reptilian":
			for i in n_out - 1: out.call("stalk", {"hostile": true})
			var last := 0.0
			for i in INSIDE[sp]:
				last = 1.0 + i * randf_range(1.6, 2.6)
				mk.call("stalk", {"hostile": true, "delay": last})
			# and the brute: 12 ft, ten times the rounds to put down, the last one out of the hatch
			mk.call("stalk", {"hostile": true, "brute": true, "delay": last + BRUTE_AFTER})
			var d: Char = out.call("playdead", {"hostile": false}); d.pose = "down"; d.fall_over(Vector3.FORWARD)
		"nordic":
			# all of them wait in the dark behind the hatch and step out one after another once it is blown
			for i in OCCUPANTS[sp]: mk.call("plead", {"delay": i * NORDIC_GAP})

func _release_occupants() -> void:
	var i := 0
	for a in G.aliens:
		if a.inside:
			a.inside = false
			a.delay = maxf(0.05, a.delay)
			# each waits at its own spot in the dark of the chamber, then walks out (_alien_ai)
			# (not the brute: too tall for the room, he waits out of sight and comes out crouched)
			if chamber and chamber.spots.size() > 0 and not a.brute:
				a.pos = chamber.spots[i % chamber.spots.size()]
				a.yaw = Core.yaw_to(-chamber.transform.basis.z.x, -chamber.transform.basis.z.z)
				a.visible = true
				a.exit_lane = (-1.0 if i % 2 else 1.0) * (0.5 + 0.5 * (i >> 1))
			i += 1

## An occupant leaving the chamber: walks its exit path (out of the room, up the passage, over the sill and down the
## ramp), on the chamber's floor, then goes about its behaviour. A stun stops it where it is.
func _walk_out(a: Char, dt: float) -> void:
	if a.stun > 0:
		a.stun -= dt; a.vel = Vector3.ZERO; a.speed_now = 0.0
		return
	var goal: Vector3 = a.exit_path[0]
	var d := Vector3(goal.x - a.pos.x, 0, goal.z - a.pos.z)
	var sp: float = 1.1 if a.beh == "plead" else (2.6 if a.beh == "swarm" else 1.7)
	if d.length() < 0.25:
		a.exit_path.pop_front()
		if a.exit_path.is_empty(): a.vel = Vector3.ZERO
		return
	a.vel = a.vel.lerp(d.normalized() * sp, minf(1.0, dt * 5.0))
	a.pos += a.vel * dt
	var g := chamber.ground(a.pos.x, a.pos.z) if chamber else NAN
	a.pos.y = g if not is_nan(g) else Core.height_at(a.pos.x, a.pos.z)
	a.speed_now = Vector2(a.vel.x, a.vel.z).length()
	a.yaw = lerp_angle(a.yaw, Core.yaw_to(a.vel.x, a.vel.z), minf(1.0, dt * 8.0))

func _alien_ai(a: Char, dt: float) -> void:
	if a.dead or a.captured: a.emerge = {}; return
	if a.inside: return
	if not a.emerge.is_empty(): _emerge_tick(a, dt); return
	if a.delay > 0:
		a.delay -= dt
		if a.delay <= 0 and a.kind == "nordic":
			_emerge_start(a)
			return
		if a.delay <= 0:
			a.hidden = false; a.visible = true
			var hp_: Vector3 = craft.hatch_p
			if a.brute:
				# too tall for the door: he comes out crouched, right at the opening
				a.pos = Vector3(hp_.x, 0, hp_.z) + craft.hatch_n * 0.8
				a.pose = "crouch"
				a.yaw = Core.yaw_to(craft.hatch_n.x, craft.hatch_n.z)
				a.set_meta("rise", BRUTE_RISE)
				G.radio("a1", "Hatch! Something big coming out. Big! Twelve feet!")
				a.pos.y = Core.height_at(a.pos.x, a.pos.z)
			elif chamber and chamber.opened: a.exit_path = chamber.exit_path(a.pos, a.exit_lane)
			else:
				a.pos = Vector3(hp_.x, 0, hp_.z) + craft.hatch_n * 2.0
				a.pos.y = Core.height_at(a.pos.x, a.pos.z)
		return
	if not a.exit_path.is_empty():
		_walk_out(a, dt)
		return
	if a.has_meta("rise"):
		# stepping out of the hull, then standing up to his full height
		var r: float = a.get_meta("rise") - dt
		var out := Vector3(craft.hatch_n.x, 0, craft.hatch_n.z).normalized()
		a.pos += out * 1.2 * dt
		a.pos.y = Core.height_at(a.pos.x, a.pos.z)
		if r <= BRUTE_RISE * 0.45: a.pose = "stand"
		if r <= 0: a.remove_meta("rise")
		else: a.set_meta("rise", r)
		return
	if a.stun > 0:  # flashbanged: stands dazed, no moving or shooting
		a.stun -= dt
		a.vel = Vector3.ZERO
		return
	var tgt := _nearest_human(a.pos)
	var tp: Vector3 = tgt[1]
	var td: float = tgt[2]
	var on_gunner: bool = tgt[0] == player and player.gun != null and player.gun.run != null and G.hostile_enabled()
	a.fire_cd -= dt
	match a.beh:
		"stare":
			if td > 22: a.move_toward(tp, 1.6, dt, 20.0)
			else: a.move_toward(a.pos, 0.0, dt); a.face(tp, dt)
			a.aim = 1.0 if td < 60 else 0.0
			if a.fire_cd <= 0 and td < 70 and _los(a.center(), tp + Vector3(0, 1.4, 0)):
				a.fire_cd = randf_range(2.5, 4.0)
				_alien_shoot(a, tp + Vector3(0, 1.3, 0), 12.0, Color(0.6, 0.85, 1.0), 38.0)
				if on_gunner: player.gun.run.attacked_by(a)
		"swarm":
			a.hostile = true
			a.move_toward(tp, 5.5, dt, 1.2)
			if a.life > 0:
				a.life -= dt
				if a.life <= 0: _kill(a, Vector3.UP, "burnout"); return
			# a drone at the gun truck leaps for the gunner up on the roof: measured on the flat there
			var reach: float = Vector2(tp.x - a.pos.x, tp.z - a.pos.z).length() if on_gunner else td
			if reach < (3.6 if on_gunner else 1.8) and a.fire_cd <= 0:
				a.fire_cd = 0.8
				if G.hostile_gate("claw"): _hurt_human(tgt[0], 9.0)
				if on_gunner: player.gun.run.attacked_by(a)
		"stalk":
			if a.target_pos == Vector3.INF or a.pos.distance_to(a.target_pos) < 2.0 or randf() < dt * 0.15:
				var ang := randf() * TAU
				a.target_pos = tp + Vector3(cos(ang), 0, sin(ang)) * randf_range(22, 36)
			a.move_toward(a.target_pos, 3.4, dt, 1.0)
			if td < 50: a.face(tp, dt * 0.5); a.aim = 1.0
			if a.fire_cd <= 0 and td < 80 and _los(a.center(), tp + Vector3(0, 1.4, 0)):
				a.fire_cd = randf_range(3.0, 5.0)
				for k in 3:
					later(k * 0.18, func(): if not a.dead: _alien_shoot(a, tp + Vector3(0, 1.3, 0), 14.0, Color(1.0, 0.45, 0.12), 70.0))
				if on_gunner: player.gun.run.attacked_by(a)
		"plead":
			a.pose = "plead"
			a.move_toward(a.pos, 0, dt)
			a.face(player.pos, dt)
		"flee":
			var away := (a.pos - tp).normalized()
			a.move_toward(a.pos + away * 20.0, 4.2, dt, 0.5)
			if a.pos.distance_to(G.wreck.pos) > 160:
				a.beh = "gone"; a.visible = false; a.dead = true; G.stats.escaped += 1
		"playdead":
			if a.kind == "reptilian" and player.pos.distance_to(a.pos) < 4.0 and G.hostile_enabled():
				a.beh = "stalk"; a.hostile = true; a.dead = false; a.pose = "stand"
				a.basis = Basis(Vector3.UP, a.yaw)
				G.radio("a1", "Contact! The dead one is up!")

# ---------------------------------------------------------------- Nordics stepping out of the blown hatch
const NORDIC_GAP := 2.2        # seconds between one Nordic and the next stepping out
const EMERGE_DEPTH := 2.4      # metres inside the hull each one starts, in the dark behind the opening
const EMERGE_SPEED := 0.85     # m/s: an unhurried, deliberate walk
const EMERGE_OUT := 3.8        # metres out from the hatch where each one stops and stands
const EMERGE_SPREAD := 1.7     # metres between them, side by side, facing the player
const DOOR_CLEAR := 1.8       # metres kept between a Nordic and the middle of the blown-off door on the ground
const STEP_DOWN := 0.35       # a sill higher than this over the ground is stepped off, not walked down
const DOOR_H := 2.0            # opening height when the hatch has no CraftHatch.OPEN size
const SCOLD := ["You reached into the sky and tore us out of it.", "We came only to watch. We meant you no harm.", "You burned us for looking at you.", "Is this how your kind greets a guest?", "You have broken something you cannot understand.", "We will remember this. We will remember you."]

var scolded := false
var emerge_spots: Array[Vector3] = []   # where the Nordics out so far have stopped

## Builds the walk out for one Nordic: from the dark inside the hull, through the middle of the opening, down to the
## ground, then out to its own spot. Inside the hull it walks on the floor level of the opening's sill; past the hatch
## it walks on the ground (Core.height_at), and the step from the sill to the ground is eased over a metre.
func _emerge_start(a: Char) -> void:
	var n: Vector3 = craft.hatch_n
	var hp_: Vector3 = craft.hatch_p
	var side := Vector3.UP.cross(n).normalized()
	var oh := DOOR_H
	var open_v: Variant = _hatch_open_size()
	if open_v is Vector2: oh = (open_v as Vector2).y
	var sill: float = hp_.y - oh * 0.5
	if hatch and is_instance_valid(hatch) and hatch.has_method("sill_top"): sill = hatch.sill_top() + 0.02
	var g_door := Core.height_at(hp_.x + n.x * 0.6, hp_.z + n.z * 0.6)
	sill = maxf(sill, g_door)   # a sill sunk below the ground outside just means they walk out level
	var idx := 0
	for o in G.aliens:
		if o == a: break
		if o.kind == "nordic" and (not o.emerge.is_empty() or (not o.hidden and not o.inside)): idx += 1
	var lane: float = [0.0, -1.0, 1.0, -2.0, 2.0][idx % 5] * EMERGE_SPREAD
	var stand := Vector3(hp_.x, 0, hp_.z) + n * EMERGE_OUT + side * lane
	var mid := Vector3(hp_.x, 0, hp_.z) + n * 1.6 + side * lane * 0.4
	# a walkable chamber behind the hatch (when there is one) gives the route from its room, up the passage, over the
	# sill and down its ramp; they stop a little past the ramp's foot instead
	var ch: Variant = get("chamber")
	var cp: Array = []
	if ch != null and is_instance_valid(ch) and ch.get("opened") and ch.has_method("exit_path") and ch.has_method("ground") and ch.has_method("claims"):
		var from0: Vector3 = a.pos if ch.claims(a.pos) else Vector3(hp_.x, sill, hp_.z) - n * EMERGE_DEPTH
		cp = ch.exit_path(from0, float(a.exit_lane))
		if cp.size() >= 2:
			cp.push_front(from0)
			var foot: Vector3 = cp[-1]
			if (foot - hp_).dot(n) + 1.0 > EMERGE_OUT: stand = Vector3(foot.x, 0, foot.z) + n * 1.0 + side * lane * 0.5
		else: cp = []
	# the blown door lies on the ground in front of the hatch: stand clear of it, and walk round it, not through it
	var door: Variant = hatch.door if hatch and "door" in hatch and is_instance_valid(hatch.door) else null
	if door != null:
		var dp: Vector3 = (door as Node3D).global_position
		for k in 2:
			var q: Vector3 = stand if k == 0 else mid
			var dv := Vector2(q.x - dp.x, q.z - dp.z)
			if dv.length() < DOOR_CLEAR:
				var away := dv.normalized() if dv.length() > 0.05 else Vector2(side.x, side.z) * (1.0 if lane >= 0 else -1.0)
				q.x = dp.x + away.x * DOOR_CLEAR; q.z = dp.z + away.y * DOOR_CLEAR
			if k == 0: stand = q
			else: mid = q
	# never on top of one already standing out there (the door push can bring two lanes together)
	var dir := Vector2(side.x, side.z) * (1.0 if lane >= 0 else -1.0)
	for tries in 6:
		var clash := false
		for o: Vector3 in emerge_spots:
			if Vector2(stand.x - o.x, stand.z - o.z).length() < EMERGE_SPREAD * 0.85: clash = true; break
		if door != null and Vector2(stand.x - (door as Node3D).global_position.x, stand.z - (door as Node3D).global_position.z).length() < DOOR_CLEAR: clash = true
		if not clash: break
		stand.x += dir.x * EMERGE_SPREAD * 0.8; stand.z += dir.y * EMERGE_SPREAD * 0.8
	if G.has_method("wreck_push"): stand = G.wreck_push(stand, 0.6)
	stand.y = Core.height_at(stand.x, stand.z)
	emerge_spots.append(stand)
	var path: Array[Vector3] = [
		Vector3(hp_.x, sill, hp_.z) - n * EMERGE_DEPTH,
		Vector3(hp_.x, sill, hp_.z) + n * 0.4,
		mid,
		stand]
	if not cp.is_empty():
		path.assign(cp); path.append(stand)
	a.emerge = {"path": path, "i": 1, "sill": sill, "hp": hp_, "n": n}
	if not cp.is_empty(): a.emerge.ch = ch
	a.hidden = false; a.visible = true
	a.pose = "stand"
	a.pos = path[0]
	a.yaw = Core.yaw_to(n.x, n.z)
	a.position = a.pos

func _hatch_open_size() -> Variant:
	if hatch and is_instance_valid(hatch) and hatch.has_method("open_size"): return hatch.open_size()
	var cls: Variant = load("res://scripts/craft_hatch.gd") if ResourceLoader.exists("res://scripts/craft_hatch.gd") else null
	if cls != null and "OPEN" in cls:
		var o: Dictionary = cls.OPEN
		if o.has(craft.species): return o[craft.species]
	return null

## Ground under a Nordic on its way out: the sill level while it is still inside the hatch plane, the ground past it,
## with the step down eased over the first metre outside.
## A sill well above the ground (the Nordic door sits 0.4-1.8 m up the hull) is stepped off: it falls under gravity
## while still walking forward, instead of gliding down.
func _emerge_y(a: Char, p: Vector3, dt: float) -> float:
	var e: Dictionary = a.emerge
	var out_d: float = (p - (e.hp as Vector3)).dot(e.n as Vector3)
	var g := Core.height_at(p.x, p.z)
	if e.has("ch"):   # the chamber's own floor, stairs and ramp inside it, the ground outside
		var ch = e.ch
		return ch.ground(p.x, p.z) if is_instance_valid(ch) and ch.claims(p) else g
	if e.has("fall_t"):
		e.fall_t += dt
		return maxf(g, float(e.sill) - 0.5 * 9.81 * float(e.fall_t) * float(e.fall_t))
	if out_d <= 0.0: return e.sill
	if float(e.sill) - g > STEP_DOWN:
		if out_d < 0.45: return e.sill
		e.fall_t = 0.0
		return e.sill
	return lerpf(e.sill, g, Core.sstep(0.0, 1.0, out_d))

func _emerge_tick(a: Char, dt: float) -> void:
	var e: Dictionary = a.emerge
	var path: Array[Vector3] = e.path
	var i: int = e.i
	var goal: Vector3 = path[i]
	var d := Vector2(goal.x - a.pos.x, goal.z - a.pos.z)
	var step := EMERGE_SPEED * dt
	if d.length() <= step:
		a.pos.x = goal.x; a.pos.z = goal.z
		e.i = i + 1
		if e.i >= path.size():
			# out: stand in the open facing the soldiers, arms as they hold them, and speak into their heads
			a.emerge = {}
			a.stoop = 0.0
			a.pos.y = Core.height_at(a.pos.x, a.pos.z)
			a.vel = Vector3.ZERO; a.speed_now = 0.0
			a.face(player.pos, 1.0)
			_scold(a)
			return
	else:
		var v := d.normalized() * EMERGE_SPEED
		a.pos.x += v.x * dt; a.pos.z += v.y * dt
		a.vel = Vector3(v.x, 0, v.y)
		a.yaw = lerp_angle(a.yaw, Core.yaw_to(v.x, v.y), minf(1.0, dt * 4.0))
	a.speed_now = EMERGE_SPEED
	a.pos.y = _emerge_y(a, a.pos, dt)
	a.stoop = move_toward(a.stoop, _stoop_want(a), dt * 1.6)

## How far a Nordic on its way out ducks (Char.stoop, 0..1): where the doorway is lower than it is tall, from a little
## before the passage to a step past the mouth. STOOP_DROP is how much lower a full duck puts the top of its head; the
## arch's point is narrow, so the head wants STOOP_HEAD under it.
const STOOP_DROP := 0.4       # of its height
const STOOP_HEAD := 0.15      # metres
func _stoop_want(a: Char) -> float:
	var e: Dictionary = a.emerge
	var ch = e.get("ch")
	if ch == null or not is_instance_valid(ch): return 0.0
	var top: float = float(ch.door_top)
	if hatch and is_instance_valid(hatch) and hatch.has_method("open_top"): top = minf(top, float(hatch.open_top()))
	var room: float = top - float(ch.sill_y) - STOOP_HEAD
	var need := clampf((a.height - room) / (a.height * STOOP_DROP), 0.0, 1.0)
	if need <= 0.0: return 0.0
	var q: Vector3 = ch.to_l(a.pos)
	var lo: float = float(ch.mouth) - 0.9; var hi: float = float(ch.z_room) + 0.4   # outside the mouth .. the room's front
	var k := minf(Core.sstep(lo - 0.7, lo, q.z), 1.0 - Core.sstep(hi, hi + 0.7, q.z))
	return need * k

## The first Nordic out speaks into every head at the site: it scolds them for shooting its ship down. Mind lines
## (role "mind") are spoken in the Nordic's own voice (tools/gen_vo_nordic.py renders the SCOLD lines and Bravo-One's reply;
## re-run it after changing any of them, or the changed line falls back to a subtitle).
func _scold(a: Char) -> void:
	if scolded: return
	scolded = true
	var lines: Array = SCOLD.slice(0, SCOLD.size() - 1)
	lines.shuffle()
	var pick: Array = [lines[0], lines[1], SCOLD[-1]]   # two of the reproaches, then always the warning last
	if G.amb: G.amb.play("h_whisper", 1.4)
	for k in pick.size():
		later(0.3 + k * 0.2, func(): if not a.dead: G.radio("mind", pick[k], {"pri": 3}))
	later(9.0, func(): G.radio("a1", "Did everybody hear that? In my head. It spoke in my head.", {"pri": 2}))

func _nearest_human(p: Vector3) -> Array:
	var best: Variant = null
	var bp := p
	var bd := 1e9
	if not player.dead:
		best = player; bp = player.pos; bd = p.distance_to(player.pos)
	for c in G.team:
		if c.dead or c.in_vehicle: continue
		var d := p.distance_to(c.pos)
		if d < bd: bd = d; best = c; bp = c.pos
	return [best, bp, bd]

func _los(a: Vector3, b: Vector3) -> bool:
	return Core.terrain_los(a, b)

func _alien_shoot(a: Char, tp: Vector3, dmg: float, col: Color, speed: float) -> void:
	if not G.hostile_gate("projectile_spawn"): return
	var o := a.center() + Vector3(0, a.height * 0.15, 0)
	var dir := (tp - o).normalized()
	dir += Vector3(randf_range(-0.03, 0.03), randf_range(-0.02, 0.02), randf_range(-0.03, 0.03))
	var m := Mk.sphere(world, 0.12, Mk.emissive(col, 8.0), o, Vector3(1, 1, 3), 8)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var l := OmniLight3D.new(); l.light_color = col; l.omni_range = 6; l.light_energy = 1.5; m.add_child(l)
	bolts.append({"p": o, "v": dir.normalized() * speed, "life": 4.0, "dmg": dmg, "m": m})
	G.sfx("sup1", o, -10, 1.6)

func _bolts(dt: float) -> void:
	for i in range(bolts.size() - 1, -1, -1):
		var b: Dictionary = bolts[i]
		var p0: Vector3 = b.p
		b.p = p0 + b.v * dt
		b.life -= dt
		var m: MeshInstance3D = b.m
		m.global_position = b.p
		m.look_at(b.p + b.v, Vector3.UP)
		var done: bool = b.life <= 0 or Core.height_at(b.p.x, b.p.z) > b.p.y
		# hits on the player and the team
		var eye: Vector3 = player.pos + Vector3(0, 1.2, 0)
		if not done and _seg_near(p0, b.p, eye, 0.7):
			if G.hostile_enabled(): player.hurt(b.dmg, "bolt", b.p - b.v.normalized() * 20.0)
			done = true
		for c in G.team:
			if done or c.dead or c.in_vehicle: continue
			if _seg_near(p0, b.p, c.center(), 0.55):
				if G.hostile_enabled(): _hurt_human(c, b.dmg)
				done = true
		if done:
			impact_fx(b.p, Vector3.UP, Color(1, 0.6, 0.3), "bolt")
			m.queue_free()
			bolts.remove_at(i)

func _seg_near(a: Vector3, b: Vector3, p: Vector3, r: float) -> bool:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0, 1)
	return (a + ab * t).distance_to(p) < r

func _hurt_human(h: Variant, dmg: float) -> void:
	if h == null: return
	if G.phase == "done": return   # wheels up: the debrief is on screen and the sortie is already recorded
	if h == player: player.hurt(dmg, "alien"); return
	var c: Char = h
	c.hp -= dmg
	if c.hp <= 0 and not c.dead:
		c.fall_over(Core.fwd_of(c.yaw) * -1)
		G.stats.casualties += 1
		G.radio("lead", "Man down! Man down!")

func damage_char(a: Char, dmg: float, dir: Vector3, _src: String) -> void:
	if a.dead: return
	if _src == "team" and not team_may_kill(a): dmg = minf(dmg, maxf(0.0, a.hp - a.hp_max * TEAM_WOUND))
	a.hp -= dmg
	impact_fx(a.center(), -dir, blood(a.kind), "flesh")
	if a.beh == "plead": a.beh = "flee"; a.pose = "stand"
	if a.beh == "playdead": a.hp = 0
	if _src == "player" and G.hud: G.hud.hit(a.hp <= 0)
	if a.hp <= 0:
		_kill(a, dir, "shot", _src)
		if _src == "player" and killcam: killcam.maybe(a, dir)

func _kill(a: Char, dir: Vector3, _how: String, by := "") -> void:
	a.fall_over(dir)
	a.hostile = false
	if horror: horror.on_kill(a)
	G.stats.killed += 1
	var k: String = by if by in ["player", "team"] else "other"
	G.stats["kills_" + k] = G.stats.get("kills_" + k, 0) + 1

## May a teammate's round (rifle or .50) finish this hostile? See TEAM_*. The first ask (a teammate opening up on it)
## deals it its share of the quota and starts its TEAM_TAKEOVER clock.
func team_may_kill(a: Char) -> bool:
	if not a.has_meta("team_kill"):
		team_quota += TEAM_KILL_P
		a.set_meta("team_kill", team_quota >= 1.0)
		if team_quota >= 1.0: team_quota -= 1.0
		a.set_meta("fight_t", G.t)
	if a.get_meta("team_kill"): return true
	if player.dead: return true
	var wait: float = TEAM_TAKEOVER_DRIVE if player.veh else TEAM_TAKEOVER
	return G.t - float(a.get_meta("fight_t")) > wait and G.t - player.last_shot > TEAM_IDLE

func _aliens(dt: float) -> void:
	for a in G.aliens:
		if a.dead and a.beh != "playdead": continue
		_alien_ai(a, dt)
		if not a.dead: a.animate(dt)

# ---------------------------------------------------------------- team
func _team(dt: float) -> void:
	if player.gun and player.gun.run == null and G.wreck.has("pos") and not player.dead: _gun_run(player.gun)
	if player.gun and player.gun.run and player.gun.run.state in ["approach", "hold", "lap"] and extract_ready(): _gun_extract(player.gun)
	for v in trucks:
		if v.run: _gun_crew(v, dt)
		if v.gun_crew: _crew_gun(v, dt)
	var L := lead_truck()
	if L: last_lead = L
	# boarding: once the player drives a truck or gets on its .50, everyone not driving or gunning it takes the other
	if L and not team_mounted:
		var other: Node3D = trucks[0] if L == trucks[1] else trucks[1]
		var all_in := true
		for c in G.team:
			if c.dead or c.in_vehicle or _drives_gun(c): continue
			var door: Vector3 = other.pos + Core.right_of(other.yaw) * 1.8
			c.pose = "stand"
			c.move_toward(door, 4.4, dt, 0.8)
			c.animate(dt)
			if c.pos.distance_to(door) < 2.0 or L.pos.distance_to(other.pos) > 120: c.in_vehicle = other; c.visible = false
			else: all_in = false
		if all_in:
			team_mounted = true
			convoy = other
			other.ai = true
			other.enter(false)
			# follow the track from here on
			L.crumbs = [L.pos]
			other.trail_i = L.crumb_base
			G.radio("lead", "Bravo is mounted. Right behind you, Six.")
		return
	if team_mounted:
		if convoy == null:
			for t in trucks:
				if G.team.any(func(c): return c.in_vehicle == t): convoy = t
		# the player is on foot: the team's truck pulls up near the parked one, and they get out and come to him
		if L == null and convoy and absf(convoy.speed) < 0.5:
			var ref: Node3D = last_lead if last_lead else convoy
			var near: bool = ref == convoy or Vector2(convoy.pos.x - ref.pos.x, convoy.pos.z - ref.pos.z).length() < PARK_R
			if near or convoy.pos.distance_to(player.pos) < PARK_R:
				_dismount_team(convoy)
				convoy = null
				G.radio("lead", "Bravo dismounting. Moving to you, Six.", {"pri": 1})
		return
	var at_camp: bool = G.phase in ["intercept", "bringdown"] and player.pos.distance_to(fob.dish_spot) < 60.0 and craft.state == "flying"
	var hostiles := []
	for a in G.aliens:
		if not a.dead and not a.hidden and not a.inside and a.hostile: hostiles.append(a)
	for c in G.team:
		if c.dead or c.in_vehicle or _drives_gun(c): continue
		if at_camp and c.role != "":
			c.animate(dt)
			continue
		c.pose = "stand"
		var goal: Vector3
		if player.gun and c.has_meta("hold"):
			goal = c.get_meta("hold")   # the gun truck is working the wreck: hold where they were, out of its line of fire
		elif G.wreck.has("pos") and not hatch_open and visited:
			var wp: Vector3 = G.wreck.pos
			var base := atan2(player.pos.z - wp.z, player.pos.x - wp.x)
			var o: float = {"lead": 0.3, "a1": -0.3, "a2": 0.7, "a3": -0.7, "tech": 0.0}.get(c.role, 0.0)
			var r: float = G.wreck.R + WRECK_HOLD * 0.5 + (8.0 if c.role == "tech" else 0.0)
			goal = Vector3(wp.x + cos(base + o) * r, 0, wp.z + sin(base + o) * r)
		else:
			var f: Array = FORM.get(c.role, [0, 6])
			goal = player.pos + Core.right_of(player.yaw) * f[0] - Core.fwd_of(player.yaw) * f[1]
		var dist = c.pos.distance_to(goal)
		var sp := 1.4 if dist < 4 else (4.4 if dist < 15 else 6.8)
		# engage
		var tgt: Char = null
		var bd := TEAM_RANGE
		for a in hostiles:
			var d = c.pos.distance_to(a.pos)
			if d < bd and Core.terrain_los(c.center(), a.center()): bd = d; tgt = a
		c.aim = lerpf(c.aim, 1.0 if tgt else 0.0, dt * 4.0)
		if tgt:
			c.move_toward(goal, minf(sp, 2.2), dt, 1.5)
			c.face(tgt.pos, dt * 2.0)
			c.fire_cd -= dt
			if c.fire_cd <= 0:
				c.fire_cd = randf_range(0.15, 0.25)
				if randf() < 0.18: c.fire_cd = randf_range(0.8, 1.6)
				var from = c.center() + Vector3(0, 0.3, 0)
				G.stats.team_shots = G.stats.get("team_shots", 0) + 1
				var hit := randf() < (TEAM_HIT_OWN if team_may_kill(tgt) else TEAM_HIT)
				var to: Vector3 = tgt.center() + Vector3(randf_range(-0.3, 0.3), randf_range(-0.3, 0.3), randf_range(-0.3, 0.3))
				if not hit: to = near_miss(from, tgt)
				tracer(from + Core.fwd_of(c.yaw) * 0.7, to, Color(1.0, 0.75, 0.4))
				G.sfx("car" + str(1 + randi() % 3), from, -8, randf_range(0.95, 1.05), 600)
				if hit: damage_char(tgt, 20.0, (to - from).normalized(), "team")
		else:
			c.move_toward(goal, sp, dt, 1.2)
		c.animate(dt)

## Where a teammate's near miss ends: a metre or two to the side of / over the target, or in the dirt at its feet,
## carried on past it, with a puff where it lands in the ground.
func near_miss(from: Vector3, a: Char) -> Vector3:
	var c: Vector3 = a.center()
	var d: Vector3 = (c - from).normalized()
	var side: Vector3 = d.cross(Vector3.UP).normalized()
	if side == Vector3.ZERO: side = Vector3.RIGHT
	var w: float = randf_range(TEAM_MISS.x, TEAM_MISS.y) * (1.0 if randf() < 0.5 else -1.0)
	var p: Vector3 = c + side * w + Vector3(0, randf_range(-1.4, 1.0), 0)
	var e: Vector3 = p + (p - from).normalized() * randf_range(2.0, 14.0)
	var gy: float = Core.height_at(e.x, e.z)
	if p.y < Core.height_at(p.x, p.z) + 0.05:
		p.y = Core.height_at(p.x, p.z) + 0.02; e = p
		impact_fx(p, Vector3.UP)
	elif e.y < gy + 0.05:
		e.y = gy + 0.02
		impact_fx(e, Vector3.UP)
	return e

## The truck the player is driving or riding the gun of, if any.
func lead_truck() -> Node3D:
	if player.veh: return player.veh
	return player.gun

func _dismount_team(drv: Node3D) -> void:
	# dismount next to the truck
	for i in G.team.size():
		var c: Char = G.team[i]
		if c.dead or c.in_vehicle != drv: continue   # only those riding in it (not a gunner who just climbed down)
		c.in_vehicle = null; c.visible = true
		c.pos = drv.pos + Core.right_of(drv.yaw) * (1.8 if i % 2 else -1.8) + Core.fwd_of(drv.yaw) * (i - 2)
		c.pos.y = Core.height_at(c.pos.x, c.pos.z)
	team_mounted = false
	drv.ai = false

# ---------------------------------------------------------------- .50 cal gun runs
func _drives_gun(c: Char) -> bool:
	for v in trucks:
		if v.run and v.run.driver == c: return true
	return false

## The player can take the .50 on any 4x4 standing still with nobody on its gun: before the crash as well as after
## (it was wreck-only, and only on the player's own truck, so behind the team's truck or at the FOB nothing showed).
func gun_free(v: Node3D) -> bool:
	return v.gun50 != null and v.run == null and v.gun_crew == null and absf(v.speed) < 0.5 and not v.driver

func can_gun(v: Node3D) -> bool:
	return gun_free(v) and not player.dead and G.phase != "done" and player.veh == null and player.gun == null and at_tailgate(v)

## Standing behind the 4x4: within GUN_REACH of the tailgate step and not beside the cab (where F drives).
const GUN_REACH := 3.0
func at_tailgate(v: Node3D) -> bool:
	var d: Vector3 = player.pos - v.pos
	var along: float = d.dot(Core.fwd_of(v.yaw))
	return player.pos.distance_to(v.rear_step()) < GUN_REACH and along < -(v.half_l - 0.4)

func gun_on(v: Node3D) -> void:
	# the team's own truck: whoever rides in it climbs out first, and it stops following the player
	if v.ai:
		if team_mounted and G.team.any(func(c): return c.in_vehicle == v): _dismount_team(v)
		v.ai = false
	player.gun = v
	player.vel = Vector3.ZERO; player.stance = 0
	player.yaw = v.yaw; player.pitch = 0.0
	v.gun50.crew = "player"
	if G.wreck.has("pos"): _gun_run(v)
	else: G.radio("lead", "Six is on the fifty. We roll the moment that thing is down.", {"pri": 2})

## A teammate takes the wheel for the gun run (at once if there is a wreck, else as soon as the craft is down).
func _gun_run(v: Node3D) -> void:
	v.run = GunRun.new(v)
	var best: Char = null
	var bd := INF
	for c in G.team:
		if c.dead or c.in_vehicle: continue
		c.set_meta("hold", c.pos)
		var d: float = c.pos.distance_to(v.driver_door())
		if d < bd: bd = d; best = c
	if best == null:
		# everyone is aboard the team's truck: one climbs out of it to drive
		for c in G.team:
			if not c.dead and c.in_vehicle and c.in_vehicle != v and c.in_vehicle.gun_crew != c:
				best = c
				var t: Node3D = c.in_vehicle
				c.in_vehicle = null; c.visible = true
				c.pos = t.pos + Core.right_of(t.yaw) * 1.8; c.pos.y = Core.height_at(c.pos.x, c.pos.z)
				break
	v.run.driver = best
	if best: G.radio(best.role, "I have the wheel. Get on that gun, Six.", {"pri": 2})
	else: _gun_go(v)

func _gun_go(v: Node3D) -> void:
	v.ai = true
	v.enter(false)
	if extract_ready(): _gun_extract(v); return
	v.run.go()
	G.radio(v.run.driver.role if v.run.driver else "lead", "Moving. Fifty meters off the hull.", {"pri": 2})

## Time to leave: the tech is in hand (extract phase) and no hostile occupant is left on its feet outside the hull.
func extract_ready() -> bool:
	if G.phase != "extract" or lz == Vector3.INF: return false
	for a in live_aliens():
		if a.hostile and not a.inside: return false
	return true

## The driver takes the gunner to the LZ.
func _gun_extract(v: Node3D) -> void:
	v.run.go_extract(lz)
	G.radio(v.run.driver.role if v.run.driver else "lead", "Tech's secure and they're down. Hang on, Six, we're going to the LZ!", {"pri": 2})

func _gun_crew(v: Node3D, dt: float) -> void:
	var r: GunRun = v.run
	var d: Char = r.driver
	if r.state == "board":
		if d == null or d.dead: _gun_go(v); return
		var door: Vector3 = v.driver_door()
		d.pose = "stand"
		d.move_toward(door, 4.4, dt, 0.4)
		d.animate(dt)
		if d.pos.distance_to(door) < 1.3:
			d.in_vehicle = v; d.visible = false
			_gun_go(v)
	elif r.state == "stop" and absf(v.speed) < 0.3:
		if d and not d.dead:
			d.in_vehicle = null; d.visible = true
			d.pos = v.driver_door(); d.pos.y = Core.height_at(d.pos.x, d.pos.z)
		v.ai = false
		v.run = null

## The player takes the wheel of a 4x4: the nearest teammate runs to the tailgate and gets on the .50.
func _crew_up(v: Node3D) -> void:
	var best: Char = null
	var bd := 60.0
	for c in G.team:
		if c.dead or c.in_vehicle: continue
		var d: float = c.pos.distance_to(v.rear_step())
		if d < bd: bd = d; best = c
	if best == null: return
	best.in_vehicle = v   # spoken for: the others board the other truck
	best.set_meta("boarding", true)
	v.gun_crew = best
	G.radio(best.role, "I am on the fifty. You drive, Six.", {"pri": 2})

func _crew_gun(v: Node3D, dt: float) -> void:
	var c: Char = v.gun_crew
	if c.dead: v.gun_crew = null; v.gun50.crew = null; return
	if c.get_meta("boarding", false):
		var rs: Vector3 = v.rear_step()
		c.visible = true; c.pose = "stand"
		if absf(v.speed) > 2.5 and c.pos.distance_to(rs) > 3.0:
			# left behind: he goes with the others
			c.in_vehicle = null; c.remove_meta("boarding"); v.gun_crew = null
			return
		c.move_toward(rs, 4.6, dt, 0.3)
		c.animate(dt)
		if c.pos.distance_to(rs) < 1.2:
			c.remove_meta("boarding")
			v.gun50.crew = c
		return
	v.gun50.crew_tick(c, dt)

func _crew_down(v: Node3D) -> void:
	var c: Char = v.gun_crew
	v.gun_crew = null
	v.gun50.crew = null
	if c == null or c.dead: return
	c.remove_meta("boarding")
	c.in_vehicle = null; c.visible = true
	c.pos = v.rear_step(); c.pos.y = Core.height_at(c.pos.x, c.pos.z)
	c.aim = 0.0

func gun_off() -> void:
	var v: Node3D = player.gun
	if v == null: return
	player.gun = null
	v.gun50.crew = null
	if v.run: v.run.set_state("stop")
	var rs: Vector3 = v.rear_step()
	player.step_off(rs, player.yaw)

# ---------------------------------------------------------------- player actions
func interact() -> void:
	if world.bunker and world.bunker.can_open(player.pos):
		world.bunker.open_door()
		return
	for v in trucks:
		if can_gun(v):
			gun_on(v)
			return
	# vehicles
	for v in trucks + parked:
		if v.ai: continue
		if player.pos.distance_to(v.driver_door()) < 3.0 or player.pos.distance_to(v.pos) < 3.2:
			player.veh = v
			player.vyaw = 0.0
			v.cam_yaw = v.yaw
			v.enter(true)
			if v.gun50 and v.gun_crew == null: _crew_up(v)
			return
	if G.wreck.has("pos"):
		# breaching charge on the marked hatch
		if not hatch_open and charge_t < 0 and craft.near_hatch(player.pos):
			charge_t = 5.0
			var pack := BreachCharge.new()
			pack.name = "charge"
			world.add_child(pack)
			var ca: Array = hatch.charge_at() if hatch else [craft.hatch_p, craft.hatch_n]
			pack.mount(ca[0], ca[1])
			pack.tick(charge_t)
			fx.append({"kind": "charge", "node": pack, "t": 0.0})
			G.radio("lead", "Charge is on the hatch. Everybody back.", {"pri": 3})
			later(2.6, func(): if charge_t > 0: G.radio("a1", "Fire in the hole!", {"pri": 3}))
			return
		# restrain a pleading / downed occupant
		for a in G.aliens:
			if a.dead or a.captured or a.hidden: continue
			if player.pos.distance_to(a.pos) < 2.5 and (a.beh == "plead" or a.beh == "playdead" or a.hp < a.hp_max * 0.35):
				a.captured = true
				a.pose = "kneel"
				a.beh = "captured"
				G.stats.captured += 1
				G.radio("a2", "Restrained. Keep its head down.")
				return
		# tag the tech
		if G.phase == "recover" and item and player.pos.distance_to(item.global_position) < 3.0:
			tagged = true
			item.visible = false
			G.phase = "extract"
			set_objective("EXTRACT", "Get to the green LZ beacon — move!")
			later(9.0, func(): G.radio("a1", "Bravo set for extract. Moving."))
			_build_lz()
			fix = lz; fix_label = "LZ"
			if horror: horror.final_event()

func _breach() -> void:
	hatch_open = true
	var p: Vector3 = craft.hatch_p
	explosion(p, 1.2, false)
	var d := p.distance_to(player.pos)
	if d < 6.5: player.hurt(60.0 * (1.0 - d / 6.5), "blast", p)
	for f in fx:
		if f.kind == "charge": f.node.queue_free(); f.kind = "done"
	if hatch:   # the door is thrown off, clear of the way in; the dark behind it shows in the frame
		if not (chamber and is_instance_valid(chamber)): hatch.blow(craft.hatch_stand_p)   # (with a room, _open_chamber throws it)
	else:
		var hole := Mk.sphere(world, 1.1, Mk.mat(Color(0.01, 0.01, 0.01), 1.0), p - craft.hatch_n * 0.3, Vector3(1, 1, 0.3), 16)
		hole.look_at_from_position(hole.position, p + craft.hatch_n, Vector3.UP)
		_hole = hole
	var ember := OmniLight3D.new(); ember.light_color = Color(1.0, 0.45, 0.1); ember.omni_range = 8; ember.light_energy = 2.0
	world.add_child(ember); ember.global_position = p + craft.hatch_n
	if chamber: _open_chamber()
	_release_occupants()
	G.radio("lead", "Hatch is open. Move in. Watch the dark.")

func _place_item() -> void:
	var sp: String = craft.species
	var name_: String = G.pick(Core.SPECIES[sp].keys)
	item = Node3D.new()
	world.add_child(item)
	# always in the chamber behind the hatch, where the species' look sets it out: a room the breach didn't get to open
	# (blown before it was built) is built and opened now, so the tech is never left on the ground outside
	if chamber == null or not is_instance_valid(chamber): _prepare_chamber(craft)
	if not chamber.opened: _open_chamber()
	var p: Vector3 = chamber.tech_p
	item.rotation.y = chamber.tech_yaw
	item.global_position = p
	var col: Color = craft.S.light
	Mk.box(item, Vector3(0.5, 0.12, 0.35), Mk.metal(Color(0.7, 0.72, 0.75), 0.15, 1.0), Vector3.ZERO, Vector3(0.2, 0.7, 0.1))
	Mk.sphere(item, 0.09, Mk.emissive(col, 6.0), Vector3(0.1, 0.1, 0))
	var l := OmniLight3D.new(); l.light_color = col; l.omni_range = 5; l.light_energy = 1.5; item.add_child(l); l.position = Vector3(0, 0.6, 0)
	item.set_meta("name", name_)
	fix = p; fix_label = name_.to_upper()

func _build_lz() -> void:
	lz_node = Node3D.new()
	world.add_child(lz_node)
	lz_node.global_position = lz
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(0.25, 1.0, 0.5, 0.3); m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var c := CylinderMesh.new(); c.top_radius = 7; c.bottom_radius = 7; c.height = 0.4; c.cap_top = false; c.cap_bottom = false
	Mk.inst(lz_node, c, m, Vector3(0, 0.3, 0))
	var beam := CylinderMesh.new(); beam.top_radius = 0.25; beam.bottom_radius = 0.4; beam.height = 400
	var bm := m.duplicate(); bm.albedo_color = Color(0.3, 1.0, 0.5, 0.25)
	Mk.inst(lz_node, beam, bm, Vector3(0, 200, 0))
	var l := OmniLight3D.new(); l.light_color = Color(0.3, 1.0, 0.5); l.omni_range = 20; l.light_energy = 2; lz_node.add_child(l); l.position.y = 2

func ping() -> void:
	if ping_cd > 0: return
	ping_cd = 12.0
	var c := craft
	if c.summon > 0: G.radio("viewer", G.pick(SUMMON.ping), {"pri": 2}); return
	var target := Vector3.INF
	var lead_txt := ""
	if G.phase == "extract": target = lz; lead_txt = "LZ"
	elif c.state == "flying": target = c.pos; lead_txt = "CONTACT"
	elif c.state == "falling": target = c.fall_goal; lead_txt = "IMPACT"
	elif G.wreck.has("pos"): target = c.pos; lead_txt = "WRECK"
	if target == Vector3.INF: return
	fix = target; fix_label = lead_txt
	# close in (or with the sortie over) the marker updates without the Psionic Asset reading out a fix the player can see
	if G.phase == "done" or Vector2(target.x - player.pos.x, target.z - player.pos.z).length() < PING_QUIET_M: return
	var b := digits3(Core.bearing_deg(target.x - player.pos.x, target.z - player.pos.z))
	var r := rng_str(target, 50)
	G.radio("viewer", "Bearing %s. Range %s meters." % ["-".join(spell(b)), r], {"vo": ["Bearing"] + spell(b) + ["Range"] + spell(r) + ["meters."], "pri": 2})

## Pulse array (T, LB+RB, touch PULSE; or fire while driving the truck), as the pulse-array block in 05_craft.js:
## an 18 s recharge, a ring of light off the truck, and up to 32 disruption on a craft within 1500 m of it.
var pulse_cd := 0.0
func pulse(manual: bool) -> void:
	var tr = null
	for v in parked: if v.kind == "pulse": tr = v
	if tr == null: return
	if pulse_cd > 0:
		if not manual: G.radio("weapons", "Array recharging — %d seconds." % ceili(pulse_cd), {"vo": ["Array recharging."]})
		return
	pulse_cd = 18.0
	var c := craft
	var fl: bool = c != null and c.state == "flying" and c.summon <= 0 and c.visible
	var at: Vector3 = tr.pos + Vector3(0, 4, 0)
	var ring := CPUParticles3D.new()
	world.add_child(ring); ring.global_position = at
	ring.one_shot = true; ring.explosiveness = 1.0; ring.amount = 64; ring.lifetime = 2.2; ring.scale_amount_min = 6.0; ring.scale_amount_max = 6.0
	PFX.dress(ring, PFX.puff(true))
	ring.direction = Vector3(1, 0.25, 0); ring.spread = 180; ring.flatness = 0.92; ring.initial_velocity_min = 150; ring.initial_velocity_max = 165
	ring.gravity = Vector3.ZERO; ring.color = Color(0.5, 0.8, 2.4, 1)
	PFX.burst(ring)
	fx.append({"kind": "once", "node": ring, "t": 0.0, "life": 2.6})
	var l := OmniLight3D.new(); l.light_color = Color(0.38, 0.63, 1.0); l.omni_range = 600; l.light_energy = 8
	world.add_child(l); l.global_position = at + Vector3(0, 1, 0)
	fx.append({"kind": "flash", "node": l, "t": 0.0})
	G.sfx("exp1", tr.pos, -4.0, 0.7, 4000)
	if G.controls: G.controls.rumble(0.6, 0.4, 0.4)
	var dd: float = c.pos.distance_to(tr.pos) if fl else 1e9
	if dd < 1500.0:
		c.dis = minf(100.0, c.dis + 32.0 * (1.0 - dd / 2600.0)); c.beam_t = 1.2
		if c.dis >= 100.0: c.disable()
		G.radio("weapons", "Pulse away — good effect on target.")
	else:
		G.radio("weapons", "Pulse away. No effect — target outside fifteen hundred meters of the truck." if fl else "Pulse away. Nothing up there to hit.")

func on_exit_vehicle(v: Node3D) -> void:
	if v.get("gun_crew"): _crew_down(v)

func on_player_dead() -> void:
	if player.gun: gun_off()
	G.stats.deaths = G.stats.get("deaths", 0) + 1
	if killcam: killcam.finish()
	G.radio("lead", "Six is down! Six is down!", {"pri": 3})

func respawn() -> void:
	var p: Vector3 = fob.spawn
	if world.bunker and not world.bunker.BK.is_empty(): p = world.bunker.spawn_point()[0]
	if G.wreck.has("pos"): p = lz if lz != Vector3.INF else p
	player.spawn_at(p, player.yaw)
	player.eye = 1.68

func finish() -> void:
	finished = true
	G.phase = "done"
	G.radio("lead", "Solid copy, all elements. Good work. Wheels up in two. " + Core.MAP.outro, {"vo": ["Solid copy, all elements. Good work. Wheels up in two.", Core.MAP.outro]})
	if G.hud: G.hud.debrief()

# ---------------------------------------------------------------- effects
func tracer(a: Vector3, b: Vector3, col: Color) -> void:
	var L := a.distance_to(b)
	# a streak a few metres long whose TAIL rides the bullet's path from a to b. (The box used to be centred on its
	# node, so half of an 18 m bar stuck out behind the start: from the player's own gun it swept past the eye as a
	# white slab across the view.)
	var sl := minf(L, 7.0)
	var mi := MeshInstance3D.new()
	world.add_child(mi)
	mi.mesh = PFX.card(PFX.tracer(col), true)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.extra_cull_margin = 2.0
	var dir := (b - a).normalized() if L > 0.01 else Vector3.FORWARD
	# a flat streak whose Y runs down the bullet's path; the shader turns it to the eye and keeps it at least a pixel wide
	mi.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, dir) if dir.y > -0.999 else Quaternion(Vector3.RIGHT, PI)) * Basis.from_scale(Vector3(0.05, sl, 0.05)), a + dir * sl * 0.5)
	fx.append({"kind": "tracer", "node": mi, "a": a, "b": b, "t": 0.0, "L": L, "sl": sl, "dir": dir})

## A bullet or bolt striking home. what: "ground" kicks up a jet of the map's own dust with clods in it; "hull" throws
## sparks off metal; "flesh" is a fine mist and drops in the colour col; "bolt" is an energy bolt bursting in colour col.
## Burst each emitter last: the first step runs at once, so anything set after it is missed by every particle.
## The emitters are kept and set off again round-robin, so a long burst from the .50 makes no new nodes.
const HIT_POOL := 8
var _hits := {}
func _hit(key: String, look: ShaderMaterial, n: int, life: float, p: Vector3, n_dir: Vector3) -> CPUParticles3D:
	if not _hits.has(key): _hits[key] = [0, []]
	var e: Array = _hits[key]
	var pool: Array = e[1]
	var c: CPUParticles3D
	if pool.size() < HIT_POOL:
		c = CPUParticles3D.new(); world.add_child(c); pool.append(c)
		PFX.dress(c, look)
		c.one_shot = true; c.explosiveness = 0.95; c.amount = n; c.lifetime = life; c.lifetime_randomness = 0.4
		c.local_coords = false
	else:
		c = pool[e[0] % HIT_POOL]; e[0] += 1
	c.global_position = p
	c.direction = n_dir
	return c

func impact_fx(p: Vector3, n: Vector3, col: Color = Color(0.6, 0.5, 0.4), what := "ground") -> void:
	n = n.normalized()
	var lit := CrashImpact.smoke_light()
	match what:
		"ground":
			var d := CrashImpact.dust_col()
			var j := _hit("jet", PFX.smoke(), 9, 0.9, p, (n + Vector3.UP * 0.6).normalized())
			j.spread = 16; j.initial_velocity_min = 0.8; j.initial_velocity_max = 5.0; j.gravity = Vector3(0, -1.5, 0)
			j.damping_min = 3.0; j.damping_max = 7.0
			j.scale_amount_min = 0.22; j.scale_amount_max = 0.42; j.scale_amount_curve = CrashImpact._grow(0.5, 2.6)
			j.color_ramp = CrashImpact._ramp([Color(d.r * 0.8, d.g * 0.8, d.b * 0.8, 0.8), Color(d.r * 0.95, d.g * 0.95, d.b * 0.95, 0.55), Color(d.r, d.g, d.b, 0.0)], 0.3)
			PFX.burst(j)
			var k := _hit("clods", PFX.smoke(), 10, 0.8, p, (n + Vector3.UP * 0.4).normalized())
			k.spread = 38; k.initial_velocity_min = 1.5; k.initial_velocity_max = 5.5; k.gravity = Vector3(0, -9.8, 0)
			k.scale_amount_min = 0.02; k.scale_amount_max = 0.07
			k.color = Color(d.r * 0.32, d.g * 0.32, d.b * 0.32, 1.0)
			PFX.burst(k)
		"hull":
			var s := _hit("sparks", PFX.spark(16.0), 16, 0.5, p, n)
			s.spread = 55; s.initial_velocity_min = 3.0; s.initial_velocity_max = 14.0; s.gravity = Vector3(0, -9.8, 0)
			s.scale_amount_min = 0.004; s.scale_amount_max = 0.011
			s.color_ramp = CrashImpact._ramp([Color(3.0, 2.6, 1.8, 1.0), Color(2.4, 1.3, 0.4, 1.0), Color(1.0, 0.25, 0.05, 0.0)], 0.3)
			PFX.burst(s)
			var g := _hit("chip", PFX.smoke(), 4, 0.8, p + n * 0.05, n)
			g.spread = 25; g.initial_velocity_min = 0.3; g.initial_velocity_max = 1.4; g.gravity = Vector3(0, 0.3, 0)
			g.scale_amount_min = 0.12; g.scale_amount_max = 0.22; g.scale_amount_curve = CrashImpact._grow(0.6, 2.4)
			g.color_ramp = CrashImpact._ramp([Color(0.3 * lit, 0.3 * lit, 0.31 * lit, 0.5), Color(0.4 * lit, 0.4 * lit, 0.41 * lit, 0.3), Color(0.5 * lit, 0.5 * lit, 0.5 * lit, 0.0)], 0.3)
			PFX.burst(g)
		"flesh":
			lit = maxf(lit, 0.25)
			var c := Color(col.r * lit, col.g * lit, col.b * lit)
			var m := _hit("mist", PFX.smoke(), 7, 0.55, p, n)
			m.spread = 28; m.initial_velocity_min = 0.6; m.initial_velocity_max = 3.0; m.gravity = Vector3(0, -2.0, 0)
			m.damping_min = 3.0; m.damping_max = 6.0
			m.scale_amount_min = 0.09; m.scale_amount_max = 0.2; m.scale_amount_curve = CrashImpact._grow(0.6, 2.4)
			m.color_ramp = CrashImpact._ramp([Color(c.r, c.g, c.b, 0.6), Color(c.r, c.g, c.b, 0.35), Color(c.r, c.g, c.b, 0.0)], 0.3)
			PFX.burst(m)
			var dr := _hit("drops", PFX.smoke(), 12, 0.7, p, (n + Vector3.UP * 0.4).normalized())
			dr.spread = 40; dr.initial_velocity_min = 1.0; dr.initial_velocity_max = 4.0; dr.gravity = Vector3(0, -9.8, 0)
			dr.scale_amount_min = 0.015; dr.scale_amount_max = 0.05
			dr.color = Color(c.r * 0.6, c.g * 0.6, c.b * 0.6, 1.0)
			PFX.burst(dr)
		"bolt":
			var s := _hit("bolt", PFX.spark(12.0), 18, 0.6, p, n)
			s.spread = 80; s.initial_velocity_min = 2.0; s.initial_velocity_max = 9.0; s.gravity = Vector3(0, -5.0, 0)
			s.scale_amount_min = 0.006; s.scale_amount_max = 0.018
			s.color_ramp = CrashImpact._ramp([Color(col.r * 3, col.g * 3, col.b * 3, 1.0), Color(col.r * 2, col.g * 2, col.b * 2, 1.0), Color(col.r, col.g, col.b, 0.0)], 0.35)
			PFX.burst(s)
			var g := _hit("bloom", PFX.glow(), 2, 0.22, p + n * 0.1, n)
			g.spread = 10; g.initial_velocity_max = 0.2; g.gravity = Vector3.ZERO
			g.scale_amount_min = 1.0; g.scale_amount_max = 1.6
			g.color_ramp = CrashImpact._ramp([Color(col.r * 1.5, col.g * 1.5, col.b * 1.5, 1.0), Color(col.r, col.g, col.b, 0.6), Color(col.r, col.g, col.b, 0.0)], 0.3)
			PFX.burst(g)

## What each species bleeds (the kill camera's colours).
static func blood(kind: String) -> Color:
	return {"insectoid": Color(0.42, 0.62, 0.3), "nordic": Color(0.25, 0.35, 0.5)}.get(kind, Color(0.35, 0.05, 0.05))

func spark_burst(p: Vector3, col: Color, n: int) -> void:
	var c := CPUParticles3D.new()
	world.add_child(c)
	c.global_position = p
	c.one_shot = true; c.explosiveness = 0.95; c.amount = n; c.lifetime = 1.6; c.lifetime_randomness = 0.6
	PFX.dress(c, PFX.spark(14.0))
	c.spread = 180; c.initial_velocity_min = 8; c.initial_velocity_max = 40; c.gravity = Vector3(0, -9, 0)
	c.damping_min = 2.0; c.damping_max = 8.0
	c.scale_amount_min = 0.015; c.scale_amount_max = 0.05
	c.color_ramp = CrashImpact._ramp([Color(col.r * 3 + 0.6, col.g * 3 + 0.6, col.b * 3 + 0.6, 1), Color(col.r * 2.5, col.g * 2.2, col.b * 2.2, 1), Color(col.r, col.g * 0.4, col.b * 0.4, 0)], 0.35)
	PFX.burst(c)
	fx.append({"kind": "once", "node": c, "t": 0.0, "life": 2.0})

## One burst of particles that frees itself: n of them from a ball of radius r at p, thrown up and out.
func _burst(p: Vector3, look: ShaderMaterial, n: int, life: float, r: float, size: Vector2, speed: Vector2, spread: float, grav: float) -> CPUParticles3D:
	var c := CPUParticles3D.new()
	world.add_child(c)
	c.global_position = p
	c.one_shot = true; c.explosiveness = 0.95; c.amount = CrashImpact.share(n, look); c.lifetime = life; c.lifetime_randomness = 0.4
	c.local_coords = false
	PFX.dress(c, look)
	c.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; c.emission_sphere_radius = r
	c.direction = Vector3.UP; c.spread = spread; c.gravity = Vector3(0, grav, 0)
	c.initial_velocity_min = speed.x; c.initial_velocity_max = speed.y
	c.scale_amount_min = size.x; c.scale_amount_max = size.y
	fx.append({"kind": "once", "node": c, "t": 0.0, "life": life * 1.2})
	return c

## A grenade, charge or falling escort going off, k its size (a frag is 0.7): a flash, fireballs that boil over into
## soot, a fan of dirt and clods thrown up and falling back, sparks, a skirt of dust running out along the ground, and
## the smoke that hangs over it all.
func explosion(p: Vector3, k: float, big: bool) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.7, 0.4); l.omni_range = 60 * k; l.light_energy = 12
	world.add_child(l); l.global_position = p + Vector3(0, 3, 0)
	fx.append({"kind": "flash", "node": l, "t": 0.0})
	spark_burst(p, Color(1.0, 0.6, 0.25), int(50 * k))
	var d0 := CrashImpact.dust_col()
	var dk := Color(d0.r * 0.42, d0.g * 0.42, d0.b * 0.42)
	var fire := _burst(p + Vector3(0, 0.6 * k, 0), PFX.blast(), int(6 * k) + 2, 0.75, 0.8 * k, Vector2(2.4, 4.0) * k, Vector2(2.0, 8.0) * k, 80, 2.0)
	fire.damping_min = 6.0; fire.damping_max = 10.0
	fire.scale_amount_curve = CrashImpact._grow(0.35, 1.3)
	fire.color_ramp = CrashImpact._ramp([Color(2.1, 1.25, 0.55, 1.0), Color(1.8, 0.85, 0.28, 1.0), Color(1.0, 0.4, 0.1, 0.0)], 0.6)
	PFX.burst(fire)
	var dirt := _burst(p, PFX.smoke(), int(26 * k) + 4, 1.5, 0.5 * k, Vector2(0.9, 2.2) * k, Vector2(5.0, 17.0) * k, 38, -13.0)
	dirt.scale_amount_curve = CrashImpact._grow(0.5, 2.0)
	dirt.color_ramp = CrashImpact._ramp([Color(dk.r, dk.g, dk.b, 0.0), Color(dk.r * 1.2, dk.g * 1.2, dk.b * 1.2, 0.9), Color(d0.r * 0.8, d0.g * 0.8, d0.b * 0.8, 0.0)], 0.3)
	PFX.burst(dirt)
	var clods := _burst(p, PFX.smoke(), int(44 * k), 1.7, 0.4 * k, Vector2(0.07, 0.26) * k, Vector2(6.0, 19.0) * k, 50, -13.0)
	clods.color_ramp = CrashImpact._ramp([Color(dk.r * 0.6, dk.g * 0.6, dk.b * 0.6, 1.0), Color(dk.r * 0.7, dk.g * 0.7, dk.b * 0.7, 1.0), Color(dk.r, dk.g, dk.b, 0.0)], 0.85)
	PFX.burst(clods)
	var skirt := _burst(p + Vector3(0, 0.5 * k, 0), PFX.smoke(), int(20 * k) + 2, 2.6, 0.6 * k, Vector2(1.6, 2.6) * k, Vector2(9.0, 15.0) * k, 180, 0.2)
	skirt.direction = Vector3.RIGHT; skirt.flatness = 1.0; skirt.damping_min = 9.0 * k; skirt.damping_max = 14.0 * k
	skirt.scale_amount_curve = CrashImpact._grow(0.8, 3.0)
	skirt.color_ramp = CrashImpact._ramp([Color(d0.r, d0.g, d0.b, 0.0), Color(d0.r, d0.g, d0.b, 0.55), Color(d0.r, d0.g, d0.b, 0.0)], 0.12)
	PFX.burst(skirt)
	var pall := _burst(p + Vector3(0, 1.2 * k, 0), PFX.smoke(), int(16 * k) + 3, 6.0, 1.2 * k, Vector2(2.6, 4.4) * k, Vector2(1.5, 7.0) * k, 55, 0.35)
	pall.damping_min = 1.5; pall.damping_max = 3.0
	pall.scale_amount_curve = CrashImpact._grow(0.6, 2.4)
	pall.color_ramp = CrashImpact._ramp(CrashImpact._smoke([Color(0.2, 0.17, 0.15, 0.0), Color(0.24, 0.21, 0.19, 0.75), Color(0.45, 0.43, 0.4, 0.0)]), 0.14)
	PFX.burst(pall)
	var d := p.distance_to(player.pos)
	get_tree().create_timer(d / 343.0).timeout.connect(func():
		G.sfx("exp" + str(1 + randi() % 2), p, 6.0 if big else 0.0, 0.8 if big else 1.0, 4000)
		player.shake = maxf(player.shake, clampf(3.0 * k / (1.0 + d / 60.0), 0, 2.0)))

func _fx(dt: float) -> void:
	for i in range(fx.size() - 1, -1, -1):
		var f: Dictionary = fx[i]
		f.t += dt
		match f.kind:
			"tracer":
				var n: MeshInstance3D = f.node
				var sp := 900.0
				var tt: float = f.t * sp
				if tt > f.L: n.queue_free(); fx.remove_at(i); continue
				n.global_position = (f.a as Vector3).lerp(f.b, minf(1.0, tt / f.L)) + (f.dir as Vector3) * minf(f.sl * 0.5, (f.L - tt) * 0.5)
			"once":
				if f.t > f.life: f.node.queue_free(); fx.remove_at(i)
			"flash":
				var l: OmniLight3D = f.node
				l.light_energy = 12.0 * exp(-f.t * 5.0)
				if f.t > 1.2: l.queue_free(); fx.remove_at(i)
			"flare":
				f.light.light_energy = 2.4 + randf() * 1.2
			"charge":
				(f.node as BreachCharge).tick(charge_t)
			"done":
				fx.remove_at(i)

# ---------------------------------------------------------------- combat rule test (as BB.combatRuleTest)
## Puts hostile occupants of each species next to the player and team while the craft is still flying and checks
## nothing can hurt anyone; then crashes the craft and checks that they can. Returns [passed, total, notes].
func combat_rule_test() -> Array:
	var passed := 0
	var total := 0
	var notes := []
	# put everything back afterwards: F1 runs this in the middle of a real sortie
	var keep := {"wreck": G.wreck, "crashed": craft.crashed, "pos": player.pos, "yaw": player.yaw, "hp": player.hp, "t": G.t}
	var team_pos := {}
	for tm_ in G.team: team_pos[tm_] = tm_.pos
	# out in the open by the FOB (the sortie starts down in the bunker, where nothing outside can reach the player)
	var F: Vector3 = Core.LM.fob
	player.spawn_at(Vector3(F.x + 120, 0, F.z + 120), 0.0)
	for tm_ in G.team: tm_.pos = Vector3(F.x - 200, 0, F.z - 200); tm_.pos.y = Core.height_at(tm_.pos.x, tm_.pos.z)
	for sp in ["grey", "insectoid", "reptilian", "nordic"]:
		for crashed in [false, true]:
			total += 1
			craft.crashed = crashed
			player.hp = 100.0
			player.dead = false
			var hp0: float = player.hp
			var thp := {}
			for tm_ in G.team: thp[tm_] = tm_.hp
			var a := Char.new()
			world.add_child(a)
			var beh: String = {"grey": "stare", "insectoid": "swarm", "reptilian": "stalk", "nordic": "stare"}[sp]
			a.setup(sp, player.pos + Core.fwd_of(player.yaw) * 1.2, {"beh": beh, "hostile": true, "hidden": false, "inside": false, "life": 99.0})
			G.aliens.append(a)
			if not G.wreck.has("pos"): G.wreck = {"pos": player.pos + Vector3(500, 0, 0), "R": 1.0, "species": sp}
			for k in 240:
				a.fire_cd = minf(a.fire_cd, 0.0)
				_alien_ai(a, 1.0 / 30.0)
				_bolts(1.0 / 30.0)
				G.t += 1.0 / 30.0
				for tm in timers.duplicate():
					if G.t >= tm[0]: timers.erase(tm); (tm[1] as Callable).call()
			# anyone hurt counts: the occupant goes for the nearest human, which may be a teammate
			var hurt = player.hp < hp0
			for tm_ in G.team:
				if tm_.hp < thp[tm_]: hurt = true
				tm_.hp = thp[tm_]; if tm_.dead and thp[tm_] > 0: tm_.dead = false
			var ok = (not hurt) if not crashed else hurt
			if ok: passed += 1
			else: notes.append("%s crashed=%s hurt=%s" % [sp, crashed, hurt])
			for b in bolts: b.m.queue_free()
			bolts.clear()
			G.aliens.erase(a)
			a.queue_free()
	craft.crashed = keep.crashed
	G.wreck = keep.wreck
	G.t = keep.t
	player.spawn_at(keep.pos, keep.yaw)
	player.hp = keep.hp
	for tm_ in team_pos: tm_.pos = team_pos[tm_]
	return [passed, total, notes]
