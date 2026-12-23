class_name VmMotion
## How the weapon in hand moves: damped springs for recoil, look lag, strafe and landing, the raise after a change, the
## left hand's work through a magazine change or a grenade throw, and the gun's own parts (bolt, slide, trigger).
## Player feeds it with step() and kick() and lays pos() / rot() over its hip, aim and carry poses. It only draws:
## nothing here decides when a shot or a reload happens.

## Recoil per shot, as impulses: [back m/s, muzzle rise rad/s, roll rad/s, side rad/s]. Aiming takes ADS_KICK of the turn.
const KICK := {"carbine": [0.85, 1.35, 1.0, 0.7], "dmr": [1.5, 2.6, 1.6, 0.9], "pistol": [0.7, 3.4, 1.2, 0.8]}
const ADS_KICK := 0.3
const RAISE_T := 0.42
const THROW_T := 0.55
## Magazine change, as shares of the reload time: the hand is on the magazine, it is out, out of sight until, seated,
## the bolt or slide goes home, the hand is back.
const R_GRAB := 0.15
const R_OUT := 0.33
const R_BACK := 0.45
const R_SEAT := 0.70
const R_BOLT := 0.84
## Left-hand offsets from its place on the gun: under the magazine, away for the fresh one, and at the bolt catch;
## and how far the bolt (or slide) runs back.
const HAND := {
	"carbine": {"mag": Vector3(0.012, -0.165, 0.135), "away": Vector3(-0.13, -0.26, 0.10), "catch": Vector3(0.0, 0.012, 0.175), "run": 0.045},
	"dmr": {"mag": Vector3(0.012, -0.115, 0.105), "away": Vector3(-0.13, -0.26, 0.10), "catch": Vector3(0.0, 0.004, 0.165), "run": 0.05},
	"pistol": {"mag": Vector3(0.0, -0.075, -0.03), "away": Vector3(-0.10, -0.24, 0.06), "catch": Vector3(-0.004, 0.05, -0.02), "run": 0.036},
}

## A damped spring on a vector, stepped in slices of at most 1/120 s so a slow frame moves it the same way.
class Spring:
	var x := Vector3.ZERO
	var v := Vector3.ZERO
	var k: float
	var c: float
	func _init(stiff: float, damp: float) -> void: k = stiff; c = damp
	func step(dt: float, to := Vector3.ZERO) -> void:
		var n := clampi(ceili(dt * 120.0), 1, 24)
		var h := minf(dt, 0.2) / n
		for i in n:
			v += ((to - x) * k - v * c) * h
			x += v * h

var back := Spring.new(420.0, 27.0)     # recoil: x side, y up, z back
var turn := Spring.new(300.0, 19.0)     # recoil: pitch, yaw, roll
var look := Spring.new(150.0, 15.0)     # lag behind the view, a little past it when the view stops
var lean := Spring.new(70.0, 13.0)      # strafing and starting / stopping
var drop := Spring.new(170.0, 15.0)     # landing
var raise_t := 0.0
var throw_t := 9.0
var cycle := 9.0                        # since the last shot: the bolt or slide running back and forth
var clock := 0.0
var shake := Vector3.ZERO

func raise() -> void:
	raise_t = RAISE_T; throw_t = 9.0; cycle = 9.0

func throw() -> void:
	throw_t = 0.0

func kick(id: String, ads: float) -> void:
	var r: Array = KICK.get(id, KICK.carbine)
	var t := lerpf(1.0, ADS_KICK, ads)
	back.v += Vector3(0, 0, r[0] * lerpf(1.0, 0.8, ads))
	turn.v += Vector3(r[1] * t, randf_range(-1.0, 1.0) * r[3] * t, randf_range(-1.0, 1.0) * r[2] * t)
	cycle = 0.0

## vel is the ground speed in the view's own axes (x right, z back), hit how hard the feet have just landed (0..1).
func step(dt: float, sway: Vector2, vel: Vector3, hit: float, hum: bool) -> void:
	clock += dt
	raise_t = maxf(0.0, raise_t - dt); throw_t += dt; cycle += dt
	back.step(dt); turn.step(dt)
	look.step(dt, Vector3(sway.y, sway.x, 0.0))
	lean.step(dt, vel)
	if hit > 0.0: drop.v.y -= hit * 1.3
	drop.step(dt)
	shake = Vector3(sin(clock * 71.0), sin(clock * 83.0 + 1.0), sin(clock * 97.0 + 2.0)) if hum else Vector3.ZERO

func pos(a: float) -> Vector3:
	var free := 1.0 - a
	var up := pow(raise_t / RAISE_T, 3.0)
	return Vector3(-lean.x.x * 0.0035 * free, -up * 0.26 + drop.x.y * lerpf(0.55, 0.12, a) - absf(lean.x.x) * 0.0012 * free, back.x.z * lerpf(1.0, 0.7, a) + lean.x.z * 0.003 * free) \
		+ Vector3(sin(clock * 0.8) * 0.0016, sin(clock * 1.6 + 0.6) * 0.0022, 0.0) * lerpf(1.0, 0.12, a) + shake * 0.0007

func rot(a: float) -> Vector3:
	var free := 1.0 - a
	var up := pow(raise_t / RAISE_T, 3.0)
	return Vector3(turn.x.x - up * 0.75 + drop.x.y * 0.5 * free + sin(clock * 1.6) * 0.005 * free,
		turn.x.y + up * 0.25 + sin(clock * 0.8 + 0.9) * 0.004 * free,
		turn.x.z - lean.x.x * 0.011 * free + up * 0.35)

static func ease01(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)
static func span(a: float, b: float, x: float) -> float:
	return ease01((x - a) / (b - a))

## How far the gun is turned up and over for the magazine change: quickly in, held, and out as the hand goes back.
static func cant(ru: float) -> float:
	return 0.0 if ru < 0.0 else span(0.0, 0.2, ru) * (1.0 - span(0.78, 1.0, ru))

## The gun's jolt as the magazine is slapped home (at R_SEAT) and as the bolt goes forward.
static func seat(ru: float, dry: bool) -> float:
	var s := maxf(0.0, 1.0 - absf(ru - R_SEAT - 0.02) / 0.05) if ru > 0.0 else 0.0
	if dry: s += 0.6 * maxf(0.0, 1.0 - absf(ru - R_BOLT - 0.02) / 0.04)
	return s

## Poses the moving parts and the left hand of gun g. ru runs 0..1 through a reload (-1: none); dry: it was run empty
## and the bolt is locked back; trig 0..1 is the finger.
func parts(g: Node3D, id: String, ru: float, dry: bool, trig: float) -> void:
	var home := _home(g)
	var h: Dictionary = HAND.get(id, {})
	var tr := home.get("trigger", []) as Array
	if tr: tr[0].transform = Transform3D(Basis(Vector3.RIGHT, -0.3 * trig) * tr[1].basis, tr[1].origin)
	var off := Vector3.ZERO     # the left hand
	var tw := Vector3.ZERO
	var m := Vector3.ZERO       # the magazine
	var gone := false
	if ru >= 0.0 and not h.is_empty():
		var out := span(R_GRAB, R_OUT, ru) * (1.0 - span(R_BACK, R_SEAT - 0.03, ru))
		# the last centimetre is a slap: it waits just short of home, then goes in
		var short := 0.014 * (1.0 - clampf((ru - R_SEAT) / 0.025, 0.0, 1.0)) if ru > R_BACK else 0.0
		m = h.away * out + Vector3(0, -short, 0)
		m.y -= 0.05 * sin(clampf((ru - R_GRAB) / 0.12, 0.0, 1.0) * PI) * float(ru < R_OUT)   # straight down first, then away
		gone = ru > R_OUT and ru < R_BACK
		var on := span(0.0, R_GRAB, ru) * (1.0 - span(R_SEAT + 0.04, (R_BOLT - 0.02) if dry else 0.97, ru))
		off = h.mag * on + m
		tw = Vector3(0.18, -0.12, 0.1) * on
		if dry and id != "pistol":
			var c := span(R_SEAT + 0.04, R_BOLT - 0.02, ru) * (1.0 - span(R_BOLT + 0.02, 1.0, ru))
			off += h.catch * c + Vector3(-0.045, 0, 0) * sin(c * PI)      # out round the receiver, then in
			off.x += 0.012 * maxf(0.0, 1.0 - absf(ru - R_BOLT) / 0.02)
			tw += Vector3(0, -0.25, 0.35) * c
	elif throw_t < THROW_T:
		var u := throw_t / THROW_T
		var wind := span(0.0, 0.28, u) * (1.0 - span(0.28, 0.5, u))
		var fling := span(0.28, 0.5, u) * (1.0 - span(0.55, 1.0, u))
		off = Vector3(-0.16, -0.05, 0.22) * wind + Vector3(-0.05, 0.11, -0.13) * fling
		tw = Vector3(0.35, 0.25, 0.2) * wind + Vector3(0.45, -0.25, -0.25) * fling
	var hl := home.get("hand_l", []) as Array
	if hl: hl[0].transform = Transform3D(Basis.from_euler(tw) * hl[1].basis, hl[1].origin + off)
	var mg := home.get("mag", []) as Array
	if mg:
		mg[0].visible = not gone
		mg[0].position = mg[1].origin + m
	# bolt or slide: back and forth in a shot, held back on an empty magazine until the catch is let go
	var run: float = h.get("run", 0.0)
	var b := 0.0
	if cycle < 0.028: b = cycle / 0.028
	elif cycle < 0.075: b = 1.0 - (cycle - 0.028) / 0.047
	if dry and (ru < 0.0 or ru < R_BOLT) and cycle > 0.028: b = 1.0
	for k in ["bolt", "slide"]:
		var n := home.get(k, []) as Array
		if n: n[0].position = n[1].origin + Vector3(0, 0, run * b)

## The parts at rest, looked up once per gun: name -> [node, transform].
func _home(g: Node3D) -> Dictionary:
	if g.has_meta("home"): return g.get_meta("home")
	var d := {}
	for k in ["hand_l", "mag", "bolt", "slide", "trigger"]:
		var n := Viewmodel.part(g, k)
		if n: d[k] = [n, n.transform]
	g.set_meta("home", d)
	return d
