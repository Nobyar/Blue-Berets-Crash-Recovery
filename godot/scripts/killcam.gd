extends Node
## Kill cam (port of src/068_killcam.js). Now and then a kill is shown instead of felt: time drops to a crawl, the view
## cuts to a low camera a few metres from the alien, it shrieks in its own voice as it goes down, blood hangs in the air,
## then a hard cut back to the player's eyes. Roughly one kill in three, never twice inside forty seconds, never from a
## vehicle, never when the player is about to die, and only when the camera has a clear line to the body.
## Slow motion is Engine.time_scale (everything, particles included, crawls); the cam itself runs on real time.

const CHANCE := 0.34
const COOL := 40.0
const DUR := 2.6
const SLOW := 0.17

var chance := CHANCE
var on: Dictionary = {}
var last_t := -99.0
var cam: Camera3D
var _shrieks := {}
var _sp: AudioStreamPlayer
var _cut: ColorRect

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	cam = Camera3D.new(); cam.fov = 58; cam.near = 0.05; cam.far = 9000
	add_child(cam)
	_sp = AudioStreamPlayer.new(); add_child(_sp)

func active() -> bool:
	return not on.is_empty()

func maybe(c: Char, dir: Vector3) -> void:
	var P = G.player
	if active() or P == null or P.veh != null or P.gun != null or P.dead or P.hp < 25: return
	if G.t - last_t < COOL or randf() > chance: return
	var chest := c.center()
	var eye: Vector3 = G.cam.global_position
	var d := chest.distance_to(eye)
	if d > 48 or d < 1.2: return
	# a side-on camera: perpendicular to the shot, low, close, pushed off the terrain; the shooter's side if blocked
	var to_a := Vector3(chest.x - eye.x, 0, chest.z - eye.z).normalized()
	var side := 1.0 if randf() < 0.5 else -1.0
	var perp := Vector3(-to_a.z * side, 0, to_a.x * side)
	var size := maxf(1.0, chest.y - Core.height_at(chest.x, chest.z))
	var front := Core.fwd_of(c.yaw)
	var pos := Vector3.INF
	for v in [(front * 0.75 + perp * 0.65).normalized(), (front * 0.75 - perp * 0.65).normalized(), -to_a]:
		var p: Vector3 = chest + v * randf_range(2.6, 3.4) * size
		p.y = maxf(Core.height_at(p.x, p.z) + 0.5, chest.y - randf_range(0.3, 0.7))
		if Core.terrain_los(p, chest): pos = p; break
	if pos == Vector3.INF: return
	var dolly := Vector3(chest.x - pos.x, 0, chest.z - pos.z).normalized() * 0.45
	on = {"c": c, "t": 0.0, "pos": pos, "dolly": dolly, "look": chest, "shake": randf_range(0.004, 0.009), "gore": 0.3, "dir": dir, "cry2": false, "last": false}
	last_t = G.t
	cam.global_position = pos
	cam.look_at(chest, Vector3.UP)
	cam.current = true
	Engine.time_scale = SLOW
	AudioServer.playback_speed_scale = 0.62
	if G.player.vm_root: G.player.vm_root.visible = false
	if G.hud: G.hud.visible = false
	shriek(c, 1.0)

## Real-time tick, called from main every frame while the cam is up.
func tick(raw: float) -> void:
	if not active(): return
	raw = minf(raw, 0.05)
	on.t += raw
	var c: Char = on.c
	var chest := c.center()
	# the alien keeps bleeding as it falls: small bursts at the wound, a last big one at the end
	on.gore -= raw
	if on.gore <= 0:
		on.gore = randf_range(0.25, 0.5)
		var late: bool = on.t > DUR - 0.9
		var at := chest + (Vector3(0, 0.35, 0) if late and not on.last else Vector3.ZERO)
		var col := Color(0.42, 0.62, 0.3) if c.kind == "insectoid" else (Color(0.25, 0.35, 0.5) if c.kind == "nordic" else Color(0.35, 0.05, 0.05))
		var n: Vector3 = (on.dir if on.dir != Vector3.ZERO else Vector3.UP)
		G.mission.impact_fx(at, n.normalized() + Vector3(0, 0.4, 0), col)
		if late: on.last = true
	if on.t > 0.9 and not on.cry2 and c.kind != "nordic":
		on.cry2 = true; shriek(c, 0.55)
	on.look = (on.look as Vector3).lerp(chest, 0.2)
	var e := smoothstep(0.0, 1.0, on.t / DUR)
	var p: Vector3 = on.pos + on.dolly * e
	p.x += sin(on.t * 9.3) * on.shake
	p.y += sin(on.t * 7.1 + 1.3) * on.shake
	cam.global_position = p
	cam.look_at(on.look, Vector3.UP)
	if on.t >= DUR: finish()

func finish() -> void:
	if not active(): return
	on = {}
	Engine.time_scale = 1.0
	AudioServer.playback_speed_scale = 1.0
	if G.player:
		G.player.cam.current = true
		if G.player.vm_root: G.player.vm_root.visible = true
	if G.hud: G.hud.visible = true

## Each species dies in its own voice: a short synthesised cry (tones sweeping down plus filtered noise).
func shriek(c: Char, vol: float) -> void:
	if not _shrieks.has(c.kind): _shrieks[c.kind] = _synth(c.kind)
	_sp.stream = _shrieks[c.kind]
	_sp.volume_db = linear_to_db(vol * 0.9)
	_sp.play()

static func _synth(kind: String) -> AudioStreamWAV:
	var rate := 22050
	# [f0, f1, dur, gain, wave(0 sine,1 saw,2 square)] tones; noise [dur, gain, brightness 0..1, bursts]
	var tones: Array; var noise: Array
	match kind:
		"grey": tones = [[1900, 700, 0.9, 0.22, 0], [2850, 1200, 0.7, 0.08, 0]]; noise = [0.8, 0.18, 0.8, 1]
		"insectoid": tones = [[95, 38, 1.1, 0.3, 1]]; noise = [1.0, 0.4, 0.9, 9]
		"reptilian": tones = [[170, 62, 1.3, 0.45, 1], [255, 95, 1.0, 0.2, 2]]; noise = [1.2, 0.4, 0.3, 1]
		_: tones = [[236, 182, 1.8, 0.22, 0], [354, 270, 1.6, 0.1, 0]]; noise = [1.4, 0.1, 0.5, 1]
	var n := int(rate * 1.9)
	var buf := PackedFloat32Array(); buf.resize(n)
	for tn in tones:
		var ph := 0.0
		var len_s: float = tn[2]
		for i in mini(n, int(len_s * rate)):
			var k := float(i) / (len_s * rate)
			var f: float = tn[0] * pow(tn[1] / float(tn[0]), k)
			ph += f / rate
			var w: float = sin(TAU * ph) if tn[4] == 0 else (2.0 * fposmod(ph, 1.0) - 1.0 if tn[4] == 1 else signf(sin(TAU * ph)))
			buf[i] += w * tn[3] * minf(1.0, k * 30.0) * (1.0 - k)
	var lp := 0.0
	var nl: float = noise[0]
	for i in mini(n, int(nl * rate)):
		var k := float(i) / (nl * rate)
		lp += (randf_range(-1, 1) - lp) * noise[2]
		var env := (1.0 - k)
		if noise[3] > 1: env *= 0.4 + 0.6 * float(int(k * noise[3] * 2) % 2)
		buf[i] += lp * noise[1] * env
	var b := PackedByteArray(); b.resize(n * 2)
	for i in n: b.encode_s16(i * 2, int(clampf(buf[i], -1, 1) * 30000))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS; wav.mix_rate = rate; wav.data = b
	return wav
