extends Node
## Game state shared by every system (the JS game's G), plus radio, voice clips and sound effects.

const ROLES := {
	"lead": {"name": "ACTUAL", "col": Color(0.55, 0.85, 1.0)},
	"viewer": {"name": "PSIONIC ASSET", "col": Color(0.85, 0.7, 1.0)},
	"weapons": {"name": "HAMMER", "col": Color(1.0, 0.7, 0.4)},
	"a1": {"name": "BRAVO-1", "col": Color(0.7, 1.0, 0.7)},
	"a2": {"name": "BRAVO-2", "col": Color(0.7, 1.0, 0.7)},
	"a3": {"name": "BRAVO-3", "col": Color(0.7, 1.0, 0.7)},
	"tech": {"name": "SALVAGE", "col": Color(1.0, 0.95, 0.6)},
	"mind": {"name": "", "col": Color(0.8, 0.8, 0.85)},
}

var world: Node3D
var player: Node3D
var craft: Node3D
var wreck: Dictionary = {}
var hud: Control
var mission: Node
var cam: Camera3D
var root3d: Node3D
var aliens: Array = []
var team: Array = []
var vehicles: Array = []
var amb: Ambience          # world sound: wind, wildlife, camp, footsteps, DEW hum, snowmobile
var phase := "menu"
var t := 0.0
var species := "grey"
var stats := {}
var combat_log: Array = []
var god := false
var slow_t := 0.0          # slow-motion beat at the moment of impact (G.slowT): 0.3x, easing back over its last 0.3 s

var drs := 1.0             # dynamic resolution factor (main._drs_tick), 0.55 to 1
var settings := Settings.defaults()
var main: Node            # the entry scene (pause state, menus)
var controls: Controls     # controller / touch input and key bindings

var vo_dur := {}
var sfx_dur := {}
var _q: Array = []
var talk_log: Array = []   # every line put on the air (radio) or spoken at the camp: t, phase, role, pri, dur (tests: --chatter)
var _recent := {}
var _cur: Dictionary = {}
var _cur_t := 0.0
var _voice: AudioStreamPlayer
var _vo_parts: Array = []
var _sfx_cache := {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	vo_dur = Core.read_json("res://audio/voices.json").get("dur", {})
	sfx_dur = Core.read_json("res://audio/sfx.json").get("dur", {})
	_voice = AudioStreamPlayer.new()
	_voice.bus = "Master"
	add_child(_voice)
	_voice.finished.connect(_next_part)

## The combat rule: nothing from the craft can hurt anyone until it has hit the ground (set once, at first impact).
## The wreck's footprint circles, Vector3(x, z, radius) (craft.footprint); one circle round the centre if it has none.
func wreck_foot() -> Array:
	if not wreck.has("pos"): return []
	if wreck.has("foot"): return wreck.foot
	return [Vector3(wreck.pos.x, wreck.pos.z, wreck.R * 0.8)]

## Push a body of radius rad at p out of the wreck's footprint; returns p with x and z moved. A few passes, deepest
## circle first, so a body between two overlapping circles settles outside both instead of being bounced between them.
func wreck_push(p: Vector3, rad: float) -> Vector3:
	# in the opened chamber (its ramp, passage and room) its walls hold a body, not the hull's footprint
	# (on its ramp, which has no walls, the hull's mask still holds a body to the lane up to the door)
	var ch = wreck.get("chamber")
	var m = wreck.get("mask")
	if ch and ch.claims(p):
		p = ch.push(p, rad)
		if ch.walled(p) or not (m and m.ready): return p
	# the hull itself: its skin's mask (hull_mask.gd) where it is built, else the footprint circles
	var foot: Array = wreck.get("escorts", [])   # the insectoid's burning escorts round it (escorts.gd)
	if m and m.ready: p = m.push(p, rad)
	else: foot = wreck_foot() + foot
	for it in 3:
		var deep := 0.0; var fi := -1
		for i in foot.size():
			var f: Vector3 = foot[i]
			var pen := f.z + rad - Vector2(p.x - f.x, p.z - f.y).length()
			if pen > deep: deep = pen; fi = i
		if fi < 0: break
		var g: Vector3 = foot[fi]
		var d := Vector2(p.x - g.x, p.z - g.y)
		var n := d.normalized() if d.length() > 0.01 else Vector2(1, 0)
		p.x = g.x + n.x * (g.z + rad); p.z = g.y + n.y * (g.z + rad)
	return p

## Where a ray from `from` along unit `dir` first meets the wreck (spheres on the footprint, a little inside it, as
## segHitsWreck); INF if it misses or the hit is beyond max_t.
func wreck_ray(from: Vector3, dir: Vector3, max_t: float) -> float:
	if not wreck.has("pos"): return INF
	var ch = wreck.get("chamber")
	if ch and ch.claims(from): return ch.ray(from, dir, max_t)
	var cy: float = wreck.pos.y + (float(wreck.get("top", wreck.pos.y + wreck.R * 0.3)) - wreck.pos.y) * 0.25
	var best := INF
	for f: Vector3 in wreck_foot():
		var c := Vector3(f.x, cy, f.y)
		var r := f.z * 0.85
		var oc := from - c
		var b := oc.dot(dir)
		var disc := b * b - (oc.dot(oc) - r * r)
		if disc <= 0: continue
		var th := -b - sqrt(disc)
		if th > 0 and th < minf(best, max_t): best = th
	return best

## Tick profiler for test runs (--hitch): pstart() at the top of a tick, pmark(name) after each section adds the time
## since the last mark to prof[name]. Off in play, where both return at once.
var prof_on := false
var prof := {}
var _pt := 0
func pstart() -> void:
	if not prof_on: return
	prof.clear(); _pt = Time.get_ticks_usec()
func pmark(name: String) -> void:
	if not prof_on: return
	var now := Time.get_ticks_usec()
	prof[name] = int(prof.get(name, 0)) + now - _pt
	_pt = now

func hostile_enabled() -> bool:
	return craft != null and is_instance_valid(craft) and craft.crashed

func hostile_gate(type: String) -> bool:
	var ok := hostile_enabled()
	combat_log.append({"t": snappedf(t, 0.01), "type": type, "crashed": ok})
	if combat_log.size() > 500: combat_log.pop_front()
	return ok

# ---------------------------------------------------------------- radio
func vkey(role: String, text: String) -> String:
	return role + "_" + Core.vhash(text)

func has_voice(role: String, parts: Array) -> bool:
	for p in parts:
		if not vo_dur.has(vkey(role, p)): return false
	return parts.size() > 0

## Queue a radio line. o.vo = list of clip texts to play in sequence (bearing digits); o.pri = priority.
## Radio discipline. Lines queue and play one after another, so every line used to be heard however busy the net was,
## and someone was talking about half of every minute. Routine lines (priority 1: banter, colour, status) now give way:
## one is dropped if the net already carried TALK_BUDGET seconds in the last TALK_WINDOW, or if it waited in the queue
## longer than STALE_S. Orders, spotter calls and alarms (priority 2 and up) always play.
const TALK_WINDOW := 60.0
const TALK_BUDGET := 18.0
const STALE_S := 6.0
var _aired: Array = []   # [start time, seconds] of lines put on the air, for the budget

func _air_last(window: float) -> float:
	var s := 0.0
	for a in _aired: if t - a[0] < window: s += a[1]
	return s

func radio(role: String, text: String, o: Dictionary = {}) -> void:
	if text == "": return
	if _recent.has(text) and t - _recent[text] < 45.0: return
	_recent[text] = t
	var e := {"role": role, "text": text, "pri": o.get("pri", 1), "vo": o.get("vo", [text]), "at": t}
	if e.pri <= 1 and _air_last(TALK_WINDOW) >= TALK_BUDGET: return
	_q.append(e)

func clear_radio() -> void:
	_aired.clear()
	_q.clear(); _cur = {}; _voice.stop(); _vo_parts.clear()

func _process(dt: float) -> void:
	if get_tree().paused: return
	if _cur.is_empty() or (t > _cur_t and not _voice.playing and _vo_parts.is_empty()):
		if _cur.size() > 0 and hud: hud.radio_line({})
		_cur = {}
		for i in range(_q.size() - 1, -1, -1):
			if _q[i].pri <= 1 and t - float(_q[i].at) > STALE_S: _q.remove_at(i)
		if _q.size() > 0:
			var best := 0
			for i in _q.size():
				if _q[i].pri > _q[best].pri: best = i
			_cur = _q.pop_at(best)
			var dur := _start_voice(_cur.role, _cur.vo)
			if dur <= 0.0: dur = 1.2 + _cur.text.length() * 0.055
			_cur_t = t + dur + 0.5
			_aired.append([t, dur])
			if _aired.size() > 40: _aired.pop_front()
			talk_log.append({"t": t, "phase": phase, "role": _cur.role, "pri": _cur.pri, "dur": dur, "text": _cur.text, "kind": "radio"})
			if hud: hud.radio_line(_cur)

func _start_voice(role: String, parts: Array) -> float:
	if not settings.voices or not has_voice(role, parts): return 0.0
	var dur := 0.0
	_vo_parts.clear()
	for p in parts:
		var k := vkey(role, p)
		dur += float(vo_dur[k])
		_vo_parts.append(k)
	_next_part()
	return dur

func _next_part() -> void:
	if _vo_parts.is_empty(): return
	var k: String = _vo_parts.pop_front()
	var vp := "res://audio/vo/%s.mp3" % k
	var st: AudioStream = load(vp) if ResourceLoader.exists(vp) else null
	if st == null: _next_part(); return
	_voice.stream = st
	_voice.volume_db = linear_to_db(settings.vol)
	_voice.play()

# ---------------------------------------------------------------- sound effects
## Every short effect read in ahead, under the loading cover: the first shot, reload or blast of a sortie otherwise
## stopped to load its clip.
func warm_sfx() -> void:
	for f in ResourceLoader.list_directory("res://audio/sfx"):
		if f.get_extension() in ["mp3", "wav", "ogg"]: _stream(f.get_basename())

func _stream(name: String) -> AudioStream:
	if _sfx_cache.has(name): return _sfx_cache[name]
	var p := "res://audio/sfx/%s.mp3" % name
	if not ResourceLoader.exists(p): p = "res://audio/sfx/%s.wav" % name
	if not ResourceLoader.exists(p): p = "res://audio/sfx/%s.ogg" % name
	var s: AudioStream = load(p) if ResourceLoader.exists(p) else null
	_sfx_cache[name] = s
	return s

## Plays a clip at a 3D position (or flat when pos is INF). Distance delays the sound as in the JS (343 m/s) only for far events.
func sfx(name: String, pos: Vector3 = Vector3.INF, vol_db: float = 0.0, pitch: float = 1.0, max_d: float = 2000.0) -> void:
	var s := _stream(name)
	if s == null or root3d == null: return
	if pos == Vector3.INF:
		var p := AudioStreamPlayer.new()
		p.stream = s; p.volume_db = vol_db + linear_to_db(settings.vol); p.pitch_scale = pitch
		add_child(p); p.play(); p.finished.connect(p.queue_free)
	else:
		var p3 := AudioStreamPlayer3D.new()
		p3.stream = s; p3.volume_db = vol_db + linear_to_db(settings.vol); p3.pitch_scale = pitch
		p3.max_distance = max_d; p3.unit_size = 12.0
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		root3d.add_child(p3); p3.global_position = pos; p3.play(); p3.finished.connect(p3.queue_free)

func pick(a: Array):
	return a[randi() % a.size()]

## Game-time factor for this frame of the impact slow-motion beat; counts the beat down in real time.
func slow_scale(raw: float) -> float:
	if slow_t <= 0.0: return 1.0
	slow_t -= raw
	return 0.3 if slow_t > 0.3 else lerpf(1.0, 0.3, maxf(0.0, slow_t) / 0.3)
