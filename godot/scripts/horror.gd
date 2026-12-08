class_name Horror
extends Node
## The horror director (06_game.js "horror director"): dread that builds near a live wreck, a handful of scares while
## the site is secured (a light inside the hull, Bravo-Two's helmet camera dropping out, something crossing ahead,
## the viewer's whispers, a sudden silence, the body bag that moves, a look through an occupant's eyes), whispers and
## words in the player's head, false contacts on the compass and map, play-dead occupants that are gone when you look
## back, and one final event at extraction (the wreck powers up, a second craft, or every light dies).
## Off when Settings > Accessibility > "Horror events & psionic distortion" is off.

const SCARES := ["light", "cam", "cross", "whisper", "silence", "bag", "eyes"]
const JAM := {"grey": 0.5, "insectoid": 0.15, "reptilian": 0.1, "nordic": 0.75}   # SPECIES[..].jam in 05_craft.js
const HEAD_LINES := ["…", "behind you", "below", "leave it", "it remembers you"]

var v := 0.0             # dread: drives the screen distortion, compass drift and whispers
var near := 0.0
var whisper_t := 20.0
var eye_t := 0.0
var eye_src: Char = null
var eye_cam: Camera3D
var false_c: Array = []  # [{x, z, t}] contacts that aren't there
var pool: Array = []
var next_t := 0.0
var ghost: Char = null
var ghost_t := 0.0
var ghost_dir := Vector3.ZERO
var bag_src: Char = null
var bag: MeshInstance3D = null
var bag_shift := 0.0
var silence_t := 0.0
var flick := 0.0          # flashlight stutter
var lights_out := 0.0
var final_ev := ""
var power_t := 0.0        # the wreck powering up
var power := 0.0
var flyby: Node3D = null
var head_text := ""
var head_t := 0.0
var cam_t := -1.0         # helmet camera feed: seconds since it opened, -1 when closed
var cam_vp: SubViewport
var cam_cam: Camera3D
var cam_src: Char = null
var fired: Array = []     # scares run, for tests

## Build the "second" ending's craft now, hidden and idle, so it isn't built (tens of milliseconds) as it appears.
func prepare(sp: String) -> void:
	if not on(): return
	flyby = load("res://scripts/craft.gd").new()
	G.world.add_child(flyby)
	flyby.setup(sp)
	flyby.visible = false
	flyby.set_process(false)

func on() -> bool:
	return bool(G.settings.get("horror", true))

## The site is down and the team is moving in: pick 3 to 5 scares for this sortie.
func on_secure() -> void:
	pool = SCARES.duplicate()
	pool.shuffle()
	pool = pool.slice(0, 3 + randi() % 3)
	next_t = G.t + randf_range(25, 45)

func on_kill(a: Char) -> void:
	if bag_src == null and on() and a.kind != "soldier": bag_src = a

func _play(key: String, gain: float, at := Vector3.INF) -> void:
	if G.amb: G.amb.play(key, gain, at)

func say_head(t: String, dur := 5.0) -> void:
	head_text = t; head_t = dur
	_play("h_whisper", 1.6)

# ---------------------------------------------------------------- the scares
func run_scare(id: String) -> bool:
	var m = G.mission
	var c = G.craft
	if G.wreck.is_empty() or c == null: return false
	var P = G.player
	match id:
		"light":
			c.light_k = 1.2
			_play("h_light", 1.0, c.pos)
			m.later(1.5, func(): G.radio("a1", "Light just came on inside the hull. Nobody touched it. Nobody is in there."))
		"cam":
			if not _open_cam(): return false
			m.later(5.0, func():
				_play("h_drop", 1.0)
				G.radio("lead", "Bravo-Two, your feed just dropped. Bravo-Two, respond."))
			m.later(13.0, func(): G.radio("a2", "Bravo Two. I am here. Something crossed the lens. Camera is dead."))
			m.later(19.0, func(): _close_cam())
		"cross":
			var fw := Core.fwd_of(P.yaw); var rt := Core.right_of(P.yaw)
			var sd := -1.0 if randf() < 0.5 else 1.0
			ghost = Char.new()
			G.world.add_child(ghost)
			var sp: String = "grey" if G.wreck.species == "nordic" else G.wreck.species
			var gp: Vector3 = P.pos + fw * 13.0 - rt * 9.0 * sd
			ghost.setup(sp, Vector3(gp.x, Core.height_at(gp.x, gp.z), gp.z), {"beh": "ghost", "hostile": false})
			ghost_dir = rt * sd
			ghost.yaw = Core.yaw_to(ghost_dir.x, ghost_dir.z)
			ghost_t = 1.1
			_play("h_chitter", 1.0, gp)
			if not P.light_on: flick = 0.4
		"whisper":
			G.radio("viewer", G.pick(["…it's not dead.", "there's another one.", "it can hear the radio.", "don't turn around yet."]))
			_play("h_whisper", 1.4)
		"silence":
			silence_t = 2.4
			m.later(2.4, func():
				_play("h_creak", 1.0, c.pos); _play("h_sub", 1.0)
				P.shake += 0.5)
		"bag":
			if bag_src == null or not is_instance_valid(bag_src): return false
			if bag == null:
				bag = MeshInstance3D.new()
				var cm := CapsuleMesh.new(); cm.radius = 0.3; cm.height = bag_src.height * 0.8 + 0.6
				bag.mesh = cm
				var mt := StandardMaterial3D.new(); mt.albedo_color = Color(0.043, 0.043, 0.047); mt.roughness = 0.35
				bag.material_override = mt
				G.world.add_child(bag)
				bag.position = bag_src.pos + Vector3(0, 0.3, 0)
				bag.rotation = Vector3(0, bag_src.yaw, PI / 2)
				bag_src.visible = false
				G.radio("tech", "Occupant bagged. Zipping it up.")
				pool.push_front("bag")
				return true
			bag_shift = 1.2
			_play("h_bag", 1.0, bag.position)
			m.later(1.2, func(): G.radio("tech", "The bag moved. I zipped it myself and the bag just moved."))
		"eyes":
			if P.veh: return false
			var a: Char = null
			for x in G.aliens:
				if not x.dead and not x.hidden and not x.captured and not x.inside and x.visible: a = x; break
			if a == null: return false
			eye_t = 1.1; eye_src = a
			_play("h_eye", 1.0)
	fired.append(id)
	return true

## Bravo-Two's helmet camera, top right: a live feed from the soldier's head that drops out after five seconds.
func _open_cam() -> bool:
	for t in G.team:
		if t.role == "a2" and not t.dead: cam_src = t
	if cam_src == null: return false
	cam_vp = SubViewport.new()
	cam_vp.size = Vector2i(320, 180)
	cam_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	cam_cam = Camera3D.new(); cam_cam.fov = 82; cam_cam.far = 3000
	cam_vp.add_child(cam_cam)
	add_child(cam_vp)
	cam_t = 0.0
	return true

func _close_cam() -> void:
	cam_t = -1.0
	if cam_vp: cam_vp.queue_free()
	cam_vp = null; cam_cam = null

func cam_texture() -> Texture2D:
	return cam_vp.get_texture() if cam_vp else null

## Extraction: one of three endings to the site.
func final_event() -> void:
	if not on() or G.wreck.is_empty(): return
	final_ev = G.pick(["powerup", "second", "lightsout"])
	_final(final_ev)

func _final(ev: String) -> void:
	final_ev = ev
	var P = G.player
	match ev:
		"powerup":
			power_t = 0.01
			G.radio("viewer", "It's waking up. Get out. Get OUT.")
			G.radio("lead", "All elements, break contact! Move to the LZ, now!")
		"second":
			if flyby == null or not is_instance_valid(flyby):
				flyby = load("res://scripts/craft.gd").new()
				G.world.add_child(flyby)
				flyby.setup(G.wreck.species)
			flyby.set_process(true)
			var a := randf() * TAU
			flyby.pos = Vector3(P.pos.x - cos(a) * 1600, Core.height_at(P.pos.x, P.pos.z) + 70, P.pos.z - sin(a) * 1600)
			flyby.vel = Vector3(cos(a) * 120, 0, sin(a) * 120)
			flyby.state = "flyby"; flyby.visible = true
			G.radio("viewer", "There's another one. It is already here.")
			G.radio("lead", "Second contact, directly overhead! Leave the gear — LZ, go, go!")
		"lightsout":
			lights_out = 14.0; flick = 9.0; P.light_on = false
			_play("h_dead", 1.0)
			G.radio("a3", "Lights are dead. All of them. Mine too.")
			G.radio("lead", "On me, by voice! LZ! Move!")
			for x in G.aliens:
				if x.beh == "playdead": _wake(x)
	if G.amb: G.amb.hush = 0.3

func _wake(a: Char) -> void:
	a.beh = "stare" if a.kind == "grey" else "stalk"
	a.hostile = true; a.dead = false; a.pose = "stand"
	a.basis = Basis(Vector3.UP, a.yaw)

# ---------------------------------------------------------------- every frame
func tick(dt: float) -> void:
	var P = G.player
	var w: Dictionary = G.wreck
	var c = G.craft
	silence_t = maxf(0.0, silence_t - dt)
	flick = maxf(0.0, flick - dt)
	lights_out = maxf(0.0, lights_out - dt)
	head_t = maxf(0.0, head_t - dt)
	if lights_out > 0: P.light_on = false
	var alive := 0.0
	near = 0.0
	if not w.is_empty() and c:
		near = clampf(1.0 - P.pos.distance_to(w.pos) / 130.0, 0.0, 1.0)
		alive = clampf(c.light_k / 0.35, 0.0, 1.0) if c.state == "wrecked" else 0.0
	var jam: float = JAM.get(w.species, 0.5) if not w.is_empty() else 0.0
	v = lerpf(v, near * (0.35 + jam * 0.9) * alive if on() else 0.0, minf(1.0, dt * 0.8))
	# the wreck powering up: tremors, sparks, and a pulse every nine seconds
	if power_t > 0:
		power_t += dt
		power = minf(1.0, power_t / 9.0)
		P.shake = maxf(P.shake, power * near * 0.9)
		if randf() < dt * power * 6 and G.mission:
			G.mission.impact_fx(w.pos + Vector3(randf_range(-w.R, w.R), randf_range(0, 4), randf_range(-w.R, w.R)), Vector3.UP, Color(0.6, 0.85, 1.0))
		if power_t > 9.0 and on():
			P.whiteout = maxf(P.whiteout, near)
			P.shake += near * 0.7
			_play("h_sub", 1.0)
			power_t = 0.01
	if ghost:
		ghost_t -= dt
		ghost.pos += ghost_dir * 13.0 * dt
		ghost.pos.y = Core.height_at(ghost.pos.x, ghost.pos.z)
		ghost.speed_now = 9.0
		ghost.animate(dt)
		if ghost_t <= 0: ghost.queue_free(); ghost = null
	if bag and bag_shift > 0:
		bag_shift -= dt
		bag.rotation.y += sin(G.t * 40.0) * 0.03
		bag.position.y += sin(G.t * 33.0) * 0.004
	if flyby and flyby.state == "flyby":
		flyby.pos += flyby.vel * dt
		flyby.position = flyby.pos
		if flyby.pos.distance_to(P.pos) > 2200: flyby.queue_free(); flyby = null
	_cam_tick(dt)
	_eye_tick(dt)
	if not on() or w.is_empty():
		false_c.clear()
		return
	_playdead(dt)
	if pool.size() > 0 and G.t > next_t and near > 0.25 and (G.phase == "secure" or G.phase == "recover"):
		var id: String = pool.pop_front()
		next_t = G.t + (randf_range(26, 50) if run_scare(id) else 6.0)
	whisper_t -= dt * (0.3 + v * 2.0)
	if whisper_t <= 0 and v > 0.2:
		whisper_t = randf_range(12, 26)
		_play("h_whisper", randf_range(0.8, 1.4))
		if randf() < 0.3:
			var ls: Array = HEAD_LINES.duplicate()
			if w.species == "nordic": ls[3] = "beautiful, is it not"
			say_head(G.pick(ls), 2.5)
	if v > 0.35 and randf() < dt * 0.25 and false_c.size() < 4:
		false_c.append({"x": P.pos.x + randf_range(-200, 200), "z": P.pos.z + randf_range(-200, 200), "t": G.t + randf_range(3, 8)})
	false_c = false_c.filter(func(f): return f.t > G.t)

## Play-dead occupants: once you have seen one up close, look away from far off and it is gone; turn your back on it
## close up and it may get up.
func _playdead(dt: float) -> void:
	var P = G.player
	var cam: Camera3D = P.cam
	var fwd := -cam.global_basis.z
	for a in G.aliens:
		if a.beh != "playdead": continue
		var d: float = a.pos.distance_to(P.pos)
		if d < 14: a.set_meta("seen", true)
		if not a.has_meta("seen"): continue
		var look_away: bool = (a.pos - cam.global_position).normalized().dot(fwd) < 0.2
		if not look_away: continue
		if d > 30:
			a.beh = "gone"; a.hidden = true; a.visible = false; a.dead = true
			G.radio("a1", "Where is the one that was down? It was right there.")
		elif d < 5 and randf() < dt * 0.5 and G.hostile_enabled():
			_wake(a)

func _cam_tick(dt: float) -> void:
	if cam_t < 0 or cam_cam == null: return
	cam_t += dt
	if cam_src and is_instance_valid(cam_src):
		var hp: Vector3 = cam_src.head.global_position if cam_src.head else cam_src.pos + Vector3(0, 1.7, 0)
		cam_cam.global_position = hp + Core.fwd_of(cam_src.yaw) * 0.25
		var tgt: Vector3 = G.wreck.pos if not G.wreck.is_empty() else hp + Core.fwd_of(cam_src.yaw)
		var look := hp.lerp(tgt, 1.0)
		if look.distance_to(hp) > 0.5: cam_cam.look_at(look + Vector3(0, 1.0, 0), Vector3.UP)
		cam_cam.rotation.z = sin(G.t * 2.3) * 0.03

## The look through an occupant's eyes: for a moment the view is its view of you.
func _eye_tick(dt: float) -> void:
	var P = G.player
	if eye_t > 0 and eye_src and is_instance_valid(eye_src) and not eye_src.dead and P.veh == null:
		eye_t -= dt
		if eye_cam == null:
			eye_cam = Camera3D.new(); eye_cam.fov = 95; eye_cam.far = 3000
			add_child(eye_cam)
		var ep: Vector3 = eye_src.pos + Vector3(0, eye_src.height * 0.92, 0)
		eye_cam.global_position = ep
		eye_cam.look_at(P.pos + Vector3(0, 1.5, 0), Vector3.UP)
		eye_cam.current = true
	elif eye_cam:
		eye_t = 0.0
		eye_cam.queue_free(); eye_cam = null
		P.cam.current = true

## Screen distortion strength for the overlay (dread + a stare).
func distort() -> float:
	if not on(): return 0.0
	return clampf(v + (1.0 if eye_t > 0 else 0.0) * 0.8, 0.0, 1.0)
