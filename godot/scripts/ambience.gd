extends Node
class_name Ambience
## The world's sound, ported from the browser game: wind that comes in gusts (GUSTS, updateAudio in src/03_fx.js), the
## per-map ambience events (AMBGAP, ambEvent), wildlife (natureTick, src/03y_nature.js), the base camp's kit noise and
## chatter (campTick, src/03y_camp.js), footsteps per surface with a kit rattle (sfxStep, src/03z_samples.js), the DEW-7
## hum and the snowmobile's two-stroke and track (sledAudio, src/03y_sled.js). The clips themselves were rendered by the
## game's own code (tools/bake_audio.mjs); audio/amb.json keeps each clip's level factor k.

const AMBGAP := {"desert": 22.0, "ice": 14.0, "tundra": 11.0, "jungle": 3.5}
const GUSTS := {"desert": {"gap": [16.0, 40.0], "amp": 0.28}, "ice": {"gap": [7.0, 18.0], "amp": 0.75},
	"tundra": {"gap": [10.0, 26.0], "amp": 0.5}, "jungle": {"gap": [30.0, 70.0], "amp": 0.15}}
const AU := {"desert": {"wind": 0.3, "leaf": 0.35, "kind": "desert"}, "antarctic": {"wind": 0.65, "leaf": 0.0, "kind": "ice"},
	"jungle": {"wind": 0.12, "leaf": 1.0, "kind": "jungle"}, "tundra": {"wind": 0.45, "leaf": 0.5, "kind": "tundra"}}
const STEP := {"gain": 0.65, "kit": 0.16}
const CAMP := {"range": 75.0, "gap": [20.0, 40.0]}   # seconds between camp moments (was 7 to 16: too much chatter)
const CAMP_LINES := [
	[["tech", "Who moved my crate? It was right here."], ["a1", "It walked off. Probably alien."]],
	[["lead", "Check your straps. Nothing rattles on the way out."]],
	[["a2", "Anyone seen the spare batteries for the thermals?"], ["weapons", "Green box, second truck."]],
	[["weapons", "Charges are in the back. Nobody sits on them."]],
	[["a1", "The coffee is still hot, if you can call it coffee."]],
	[["a3", "Glass is clean. Zeroed it this morning."]],
	[["tech", "Hand me the torque wrench, would you?"], ["a2", "Which one?"], ["tech", "The big one."]],
	[["lead", "Radio check. Bravo, how copy?"], ["a3", "Five by five."]],
	[["a2", "I hate the waiting. The waiting is the worst part."], ["a1", "No. The part after the waiting is the worst part."]],
	[["weapons", "Who signed out the last frag? Somebody sign for it."]],
	[["tech", "If it's still in one piece, I want the whole panel. Not bits."]],
	[["a1", "Tell me again why we drive toward the glowing thing."], ["lead", "Because they pay us to."]],
	[["lead", "Five minutes. Water, ammo, then mount up."]],
	[["a3", "Wind's picking up out there."], ["a2", "Great. Grit in everything again."]],
	[["viewer", "I need it quiet in here for a while. Please."]],
]
const SLED_LOOPS := [1900, 3200, 4800, 6400, 8000, 9400]
const SLED_RPM := {"idle": 1900.0, "engage": 4300.0, "hold": 7600.0, "top": 8300.0}
const SLED_TRK := [4.0, 16.0]
const SLED_MIX := {"eng": 0.65, "track": 0.32}

var meta := {}
var _last := {}
var _streams := {}
var beds := {}            # name -> [AudioStreamPlayer, current linear gain]
var hush := 0.0           # env.hush: 1 at the crash, fades over 90 s (0.45 floor while securing / recovering)
var gust := {"next": 6.0, "t": 0.0, "a": 0.0, "r": 1.0, "h": 1.0, "f": 1.0, "v": 0.0}
var next_amb := 4.0
var nat_next := {"chorus": 8.0, "night": 4.0}
var camp_next := 6.0
var camp_busy := 0.0
var camp_said: Array = []   # camp exchanges already spoken this sortie
var played := {}          # what played, by kind (tests)
var _crashed := false
var _foot := false
var sled := {}            # snowmobile players + state
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	meta = Core.read_json("res://audio/amb.json")
	_rng.randomize()
	for b in ["wind_lo", "wind_lo2", "wind", "wind2", "wind_hi", "whistle", "whistle2", "leaf", "dew"]:
		var p := AudioStreamPlayer.new()
		p.stream = _stream(b, 0, true)
		p.volume_db = -80
		add_child(p)
		beds[b] = [p, 0.0]

func _stream(key: String, i: int, loop := false) -> AudioStream:
	var id := "%s_%d" % [key, i]
	if _streams.has(id): return _streams[id]
	var path := "res://audio/amb/%s.ogg" % id
	var s: AudioStream = load(path) if ResourceLoader.exists(path) else null
	if s is AudioStreamOggVorbis and loop: (s as AudioStreamOggVorbis).loop = true
	_streams[id] = s
	return s

func rand(a: float, b: float) -> float: return _rng.randf_range(a, b)

## One take of a clip (never the same take twice running).
func take(key: String) -> AudioStream:
	var n := int(meta.get(key, {}).get("n", 0))
	if n == 0: return null
	var i := _rng.randi() % n
	if n > 1 and i == _last.get(key, -1): i = (i + 1) % n
	_last[key] = i
	return _stream(key, i)

func _db(g: float, key: String) -> float:
	return linear_to_db(maxf(g * float(meta.get(key, {}).get("k", 1.0)) * float(G.settings.vol), 1e-5))

## Plays a clip. at = INF: flat; at = a world point: positioned there; local = true: at is an offset from the listener
## (pan / distance already folded into gain, as rbPlay does).
func play(key: String, gain: float, at: Vector3 = Vector3.INF, rate: float = 1.0, delay: float = 0.0, local := false) -> void:
	var s := take(key)
	if s == null or gain <= 0.0: return
	played[key] = int(played.get(key, 0)) + 1
	if delay > 0.0:
		get_tree().create_timer(delay, false).timeout.connect(func(): _start(s, key, gain, at, rate, local))
	else: _start(s, key, gain, at, rate, local)

func _start(s: AudioStream, key: String, gain: float, at: Vector3, rate: float, local: bool) -> void:
	if at == Vector3.INF or G.cam == null:
		var p := AudioStreamPlayer.new()
		p.stream = s; p.volume_db = _db(gain, key); p.pitch_scale = rate
		add_child(p); p.play(); p.finished.connect(p.queue_free)
		return
	var p3 := AudioStreamPlayer3D.new()
	p3.stream = s; p3.volume_db = _db(gain, key); p3.pitch_scale = rate
	p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	p3.max_distance = 4000.0
	if local:
		G.cam.add_child(p3); p3.position = at
	else:
		G.root3d.add_child(p3); p3.global_position = at
	p3.play(); p3.finished.connect(p3.queue_free)

## A spot around the listener for a sound with this pan (-1..1), a little way off (direction only matters).
func _around(pan: float) -> Vector3:
	var fz := sqrt(maxf(0.0, 1.0 - pan * pan)) * (-1.0 if _rng.randf() < 0.6 else 1.0)
	return Vector3(pan, 0.0, fz) * 6.0

# ---------------------------------------------------------------- footsteps
func surface(x: float, z: float) -> String:
	if G.world and (G.world.under_k > 0.5 or (G.world.bunker and G.world.bunker.under)): return "hard"
	var b := Core.biome_at(x, z)
	var k: String = AU.get(Core.map_id, AU.desert).kind
	if k == "ice": return "ice" if b == 2 else "snow"
	if k == "tundra": return "ice" if b == 2 else ("gravel" if b == 4 else "snow")
	if k == "jungle": return "mud" if b == 2 or b == 6 else ("gravel" if b == 4 else "litter")
	return "gravel" if b == 4 else ("soil" if b == 6 else ("hardpan" if b == 2 else ("rock" if b == 1 or b == 5 else "soil")))

## sfxStep: a footstep take for the surface, and on the heavier steps a quiet kit rattle.
func step(surf: String, power: float) -> void:
	play("step_" + surf, STEP.gain * power * rand(0.85, 1.05), Vector3.INF, rand(0.93, 1.07))
	if power > 0.35 and _rng.randf() < power * 0.8:
		play("kit", STEP.kit * power * rand(0.6, 1.0), Vector3.INF, rand(0.95, 1.05), rand(0.02, 0.06))

## Called by the player every frame on the ground: one footfall each half cycle of the bob.
func player_steps(P, b0: float) -> void:
	var spd := Vector2(P.vel.x, P.vel.z).length()
	if spd > 0.4 and floori(P.bob / PI + 0.5) != floori(b0 / PI + 0.5):
		_foot = not _foot
		var pw: float = 0.2 if P.stance == 2 else (0.3 if P.stance == 1 else (1.0 if P.sprinting else 0.42 + clampf(spd / 9.0, 0.0, 0.35)))
		step(surface(P.pos.x, P.pos.z), pw)

func landing(P, land: float) -> void:
	var sf := surface(P.pos.x, P.pos.z)
	step(sf, 0.7 + land * 0.9)
	get_tree().create_timer(0.045, false).timeout.connect(func(): step(sf, 0.5 + land * 0.6))

# ---------------------------------------------------------------- per frame
func _bed(name: String, g: float, dt: float, tc: float) -> void:
	var b: Array = beds[name]
	b[1] = lerpf(b[1], g, 1.0 - exp(-dt / maxf(tc, 0.01)))
	var p: AudioStreamPlayer = b[0]
	if b[1] > 0.0005:
		if not p.playing: p.play(randf() * 4.0)
		p.volume_db = _db(b[1], name)
	elif p.playing: p.stop()

func tick(dt: float) -> void:
	if G.player == null or G.cam == null: return
	var P = G.player
	var A: Dictionary = AU.get(Core.map_id, AU.desert)
	var kind: String = A.kind
	# env.hush: the world goes quiet when the craft comes down
	var crashed: bool = G.craft != null and is_instance_valid(G.craft) and G.craft.crashed
	if crashed and not _crashed: hush = 1.0
	_crashed = crashed
	hush = maxf(0.45 if G.phase == "secure" or G.phase == "recover" else 0.0, hush - dt / 90.0)
	var room := 0.4 if G.world.under_k > 0.5 else 1.0
	var quiet := (1.0 - hush * 0.75) * room
	var hu := 1.0 - hush
	# gusts: between them the air is still
	var GU: Dictionary = GUSTS[kind]
	var U := gust
	U.next -= dt
	if U.next < 0 and U.t <= 0:
		U.a = GU.amp * rand(0.45, 1.0) * (1.0 - hush * 0.6); U.r = rand(0.8, 2.2); U.h = rand(0.3, 1.8); U.f = rand(2.0, 4.5)
		U.t = U.r + U.h + U.f; U.next = rand(GU.gap[0], GU.gap[1]) / (0.6 + 0.15 * 0.8)
	if U.t > 0:
		U.t -= dt
		var e: float = U.r + U.h + U.f - U.t
		var x: float = e / U.r if e < U.r else (1.0 if e < U.r + U.h else clampf(U.t / U.f, 0.0, 1.0))
		U.v = U.a * x * x * (3.0 - 2.0 * x)
	else: U.v = 0.0
	var spd := 0.0
	if P.veh: spd = absf(P.veh.speed)
	var rush := clampf(spd / 28.0, 0.0, 1.0)
	var W := clampf(U.v, 0.0, 1.3)
	# each bed's cutoff moves with the wind: two baked cutoffs cross-faded (equal power)
	var flo := clampf((170.0 + 160.0 * W + rush * 160.0 - 240.0) / 320.0, 0.0, 1.0)
	var glo := (W * 0.5 + rush * 0.35) * quiet
	_bed("wind_lo", glo * cos(flo * PI / 2), dt, 0.4); _bed("wind_lo2", glo * sin(flo * PI / 2), dt, 0.4)
	var fmid := clampf((240.0 + W * 420.0 + rush * 240.0 - 380.0) / 520.0, 0.0, 1.0)
	var gmid := (W * 0.3 + rush * 0.16) * quiet
	_bed("wind", gmid * cos(fmid * PI / 2), dt, 0.3); _bed("wind2", gmid * sin(fmid * PI / 2), dt, 0.3)
	_bed("wind_hi", W * 0.03 * quiet, dt, 0.3)
	var wh := clampf(W - 0.5, 0.0, 1.0)
	var fw := clampf((560.0 + 520.0 * W - 800.0) / 500.0, 0.0, 1.0)
	_bed("whistle", wh * wh * 0.5 * quiet * cos(fw * PI / 2), dt, 0.5); _bed("whistle2", wh * wh * 0.5 * quiet * sin(fw * PI / 2), dt, 0.5)
	_bed("leaf", float(A.leaf) * 0.07 * W * W * rand(0.55, 1.0) * quiet, dt, 0.06)
	_bed("dew", 0.75 if P.beam_on else 0.0, dt, 0.05 if P.beam_on else 0.18)
	_nature(dt, kind, hu, room)
	_camp(dt)
	next_amb -= dt
	if next_amb < 0:
		next_amb = float(AMBGAP[kind]) * rand(0.5, 1.5) / (0.6 + W * 0.5)
		if hu > 0.4: amb_event(kind, W, room)

func _night() -> float:
	return 1.0 if G.world.is_night() else 0.0

## natClip: a wildlife / weather clip somewhere around the listener, dist metres off (level falls as 1 / (1 + d / 40)).
func nat(kind: String, gain: float, dist: float = -1.0, delay: float = 0.0) -> void:
	if dist < 0: dist = rand(25, 120)
	play("nat_" + kind, gain / (1.0 + dist / 40.0), _around(rand(-0.85, 0.85)), rand(0.96, 1.04), delay, true)

func _swell(key: String, gain: float, room: float) -> void:
	play(key, gain * room, _around(rand(-0.6, 0.6)), 1.0, 0.0, true)

## ambEvent: one ambience event for the map (rendered wildlife plus the shaped-noise weather and ground sounds).
func amb_event(kind: String, w: float, room: float) -> void:
	var r := _rng.randf()
	var k := room
	var day := _night() < 0.5
	var tod: float = G.world.tod
	var dawn := exp(-pow(tod - 6.5, 2) / 2.0) + exp(-pow(tod - 18.0, 2) / 2.0)
	if kind == "desert":
		if r < 0.7: nat("wisp", (0.12 + w * 0.15) * k, rand(5, 30))
	elif kind == "ice":
		if r < 0.3: nat("icetwang", 0.3 * k, rand(60, 250))
		elif r < 0.7: _swell("spindrift", 0.012 + w * 0.035, k)
		else: _swell("katabatic", 0.035 + w * 0.05, k)
	elif kind == "jungle":
		var birds := 0.72 + dawn * 0.15 if day else 0.12
		if r < birds:
			var b := _rng.randf()
			nat("piha" if b < 0.2 else ("wren" if b < 0.38 else ("tinamou" if b < 0.55 else ("trill" if b < 0.7 else ("parrot" if b < 0.86 else "toucan")))), rand(0.25, 0.45) * k)
			if _rng.randf() < 0.25: nat(G.pick(["wren", "trill"]), rand(0.12, 0.25) * k, rand(60, 150), rand(1, 4))
		elif r < birds + 0.1: _swell("drips", rand(0.012, 0.03), k)
		elif _rng.randf() < 0.3: _swell("thunder", 0.2, k)
		else: _swell("litter", 0.02, k)
	else:
		if day and r < 0.22: nat("raven", rand(0.25, 0.4) * k, rand(40, 160))
		elif day and r < 0.4: nat("twitter", rand(0.15, 0.25) * k, rand(15, 60))
		elif not day and r < 0.06: nat("wolf", 0.3 * k, rand(300, 700))
		elif r < 0.55: nat("icetwang", 0.22 * k, rand(80, 300))
		elif r < 0.75: _swell("blown", 0.01 + w * 0.035, k)
		else: _swell("larch", 0.014 + w * 0.02, k)

## natureTick: jungle cicada choruses by day, crickets / katydids / frogs at night.
func _nature(dt: float, kind: String, hu: float, room: float) -> void:
	if hu < 0.4 or kind != "jungle": return
	var q := hu * room
	nat_next.chorus -= dt; nat_next.night -= dt
	var night := _night()
	if nat_next.chorus < 0:
		nat_next.chorus = rand(25, 60) if night > 0.5 else rand(9, 28)
		if night < 0.5:
			nat("cicada", rand(0.18, 0.32) * q, rand(20, 70))
			if _rng.randf() < 0.3: nat("cicada", rand(0.1, 0.2) * q, rand(50, 110), rand(1, 3))
	if nat_next.night < 0:
		nat_next.night = rand(1.5, 5)
		if night > 0.4:
			var r := _rng.randf()
			if r < 0.5: nat("cricket", 0.16 * q, rand(8, 40))
			elif r < 0.75: nat("katydid", 0.14 * q, rand(10, 40))
			else: nat("frog", 0.14 * q, rand(15, 60))

# ---------------------------------------------------------------- base camp
func _camp_level(p: Vector3, near: float) -> float:
	var d := Vector2(p.x - G.cam.global_position.x, p.z - G.cam.global_position.z).length() + 0.5
	return 1.0 / (1.0 + d / near)

func _camp_clip(kind: String, p: Vector3, gain: float, delay := 0.0) -> void:
	var d := p.distance_to(G.cam.global_position)
	play("camp_" + kind, gain * _camp_level(p, 6.0), p, rand(0.95, 1.05), delay + d / 343.0)

## campTick: near the FOB with nothing going on, the team talks among themselves, works through kit, and the trucks get
## their doors and tailgates opened.
func _camp(dt: float) -> void:
	camp_next -= dt; camp_busy -= dt
	if camp_next > 0 or camp_busy > 0: return
	camp_next = rand(CAMP.gap[0], CAMP.gap[1])
	var F: Vector3 = Core.LM.fob
	var cam := G.cam.global_position
	var P = G.player
	if Vector2(cam.x - F.x, cam.z - F.z).length() > CAMP.range or hush > 0.4 or (P.veh and absf(P.veh.speed) > 4): return
	if G.phase != "intercept" and G.phase != "bringdown": return
	var here: Array = G.team.filter(func(c): return not c.dead and not c.hidden and c.in_vehicle == null and Vector2(c.pos.x - F.x, c.pos.z - F.z).length() < 60 and c.pos.distance_to(cam) < 45)
	var r := _rng.randf()
	if r < 0.45 and G.settings.voices and here.size() and not G._voice.playing:
		var ok: Array = CAMP_LINES.filter(func(ex): return not camp_said.has(ex) and ex.all(func(l): return here.any(func(c): return c.role == l[0]) and G.vo_dur.has(_ckey(l[0], l[1]))))
		if ok.size():
			var ex: Array = G.pick(ok)
			camp_said.append(ex)   # each exchange once a sortie
			var at := 0.2
			for l in ex:
				var c = here.filter(func(h): return h.role == l[0])[0]
				var cd := _camp_voice(l[0], l[1], c.pos + Vector3(0, 1.6, 0), at)
				G.talk_log.append({"t": G.t, "phase": G.phase, "role": l[0], "pri": 0, "dur": cd, "text": l[1], "kind": "camp"})
				at += cd + rand(0.35, 0.9)
			camp_busy = at + 2.0
			played["talk"] = int(played.get("talk", 0)) + 1
			return
	var vs: Array = G.vehicles.filter(func(v): return v != P.veh and absf(v.speed) < 0.5 and v.pos.distance_to(cam) < 50)
	if r < 0.7 and here.size():
		var c = G.pick(here)
		var p: Vector3 = c.pos + Vector3(rand(-0.6, 0.6), 0.9, rand(-0.6, 0.6))
		var k: String = G.pick(["crate", "ammocan", "velcro", "zip", "stake", "toolbox", "gun", "gun"])
		if k == "gun":
			var key: String = G.pick(["charge", "magin", "magout"])
			var lv := linear_to_db(maxf(0.5 * _camp_level(p, 6.0), 1e-5))
			G.sfx(key, p, lv, rand(0.95, 1.05), 300)
			if key == "magout": get_tree().create_timer(rand(0.6, 1.2), false).timeout.connect(func(): G.sfx("magin", p, lv, 1.0, 300))
		else: _camp_clip(k, p, 0.55 if k == "stake" else 0.7)
		played["kit_" + k] = int(played.get("kit_" + k, 0)) + 1
		return
	if vs.size():
		var v = G.pick(vs)
		var p: Vector3 = v.pos + Vector3(0, 0.8, 0)
		var q := _rng.randf()
		if q < 0.45:
			_camp_clip("door", p, 0.8)
			if _rng.randf() < 0.5: _camp_clip("door", p, 0.6, rand(1.2, 3.5))
		else: _camp_clip("tailgate", p, 0.7)
		played["veh"] = int(played.get("veh", 0)) + 1

func _voice_at(path: String, p: Vector3, lv: float) -> void:
	var p3 := AudioStreamPlayer3D.new()
	p3.stream = load(path); p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	p3.volume_db = linear_to_db(maxf(lv * float(G.settings.vol), 1e-5))
	G.root3d.add_child(p3); p3.global_position = p; p3.play(); p3.finished.connect(p3.queue_free)

static func _ckey(role: String, text: String) -> String:
	return "camp_" + role + "_" + Core.vhash(text)

func _camp_voice(role: String, text: String, p: Vector3, at: float) -> float:
	var k := _ckey(role, text)
	var path := "res://audio/vo/%s.mp3" % k
	if not ResourceLoader.exists(path): return 0.0
	var lv := 0.9 * _camp_level(p, 5.0)
	get_tree().create_timer(at + p.distance_to(G.cam.global_position) / 343.0, false).timeout.connect(_voice_at.bind(path, p, lv))
	return float(G.vo_dur.get(k, 2.0))

# ---------------------------------------------------------------- snowmobile
## sledAudio: the twin two-stroke held by the CVT (loops either side of the revs, cross-faded in log-rpm and pitched to
## the engine speed) and the track's lugs at belt speed.
func sled_tick(v: Node3D, on: bool, thr: float, dt: float) -> void:
	if sled.is_empty():
		if not on: return
		sled = {"rpm": 3600.0, "eng": [], "trk": []}
		for r in SLED_LOOPS:
			var p := AudioStreamPlayer3D.new(); p.stream = _stream("sled%d" % r, 0, true); p.unit_size = 10; p.volume_db = -80
			v.add_child(p); p.play(randf()); sled.eng.append([p, r, 0.0])
		for s in SLED_TRK:
			var p := AudioStreamPlayer3D.new(); p.stream = _stream("sledtrk%d" % int(s), 0, true); p.unit_size = 10; p.volume_db = -80
			v.add_child(p); p.play(randf()); sled.trk.append([p, s, 0.0])
	if sled.eng[0][0].get_parent() != v:
		for e in sled.eng + sled.trk: e[0].reparent(v, false); e[0].position = Vector3.ZERO
	sled.v = v
	var sp := absf(float(v.speed))
	var gas := absf(thr) if on else 0.0
	var R := SLED_RPM
	var want: float
	var by_v := sp * 285.0
	if gas > 0.05: want = maxf(lerpf(R.engage + 400.0, R.hold, pow(gas, 0.7)), minf(R.top + 400.0, by_v * (0.92 + gas * 0.08)))
	else: want = maxf(R.idle, by_v * 0.8) if by_v > R.engage else R.idle
	sled.rpm += (want - sled.rpm) * (1.0 - exp(-dt * (9.0 if want > sled.rpm else 3.5)))
	var rpm: float = sled.rpm
	var rn := clampf((rpm - R.idle) / (R.top - R.idle), 0.0, 1.2)
	var i1 := SLED_LOOPS.size() - 1
	for i in SLED_LOOPS.size():
		if SLED_LOOPS[i] >= rpm: i1 = i; break
	var i0 := maxi(0, i1 - 1)
	var x := 1.0 if i1 == i0 else clampf(log(rpm / SLED_LOOPS[i0]) / log(float(SLED_LOOPS[i1]) / SLED_LOOPS[i0]), 0.0, 1.0)
	var k := 1.0 - exp(-dt / 0.04)
	for i in sled.eng.size():
		var e: Array = sled.eng[i]
		var g := (sin(x * PI / 2) if i == i1 else (cos(x * PI / 2) if i == i0 else 0.0)) * SLED_MIX.eng * (0.5 + gas * 0.5 + rn * 0.15)
		e[2] = lerpf(e[2], g if on else 0.0, k)
		e[0].volume_db = _db(e[2], "sled%d" % e[1])
		e[0].pitch_scale = clampf(rpm / e[1], 0.5, 2.0)
	var belt := maxf(sp, gas * 2.5 * clampf(1.0 - sp / 20.0, 0.0, 1.0))
	var tk := clampf((belt - SLED_TRK[0]) / (SLED_TRK[1] - SLED_TRK[0]), 0.0, 1.0)
	for i in sled.trk.size():
		var e: Array = sled.trk[i]
		var g := (sin(tk * PI / 2) if i else cos(tk * PI / 2)) * SLED_MIX.track * clampf(belt / 3.0, 0.0, 1.0)
		e[2] = lerpf(e[2], g if on else 0.0, k)
		e[0].volume_db = _db(e[2], "sledtrk%d" % int(e[1]))
		e[0].pitch_scale = clampf(belt / e[1], 0.2, 3.0)
