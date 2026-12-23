class_name Motion
extends RefCounted
## How a figure moves from one thing to the next, shared by OpRig and AlienRig. The rigs say where the 15 joint points
## belong in each pose; this keeps the body from jumping there:
##   settle()  a change of pose (kneel, stand, raise the rifle, plead) glides over EASE seconds from where the body was
##   stride()  the walk and run cycle: a foot on the ground stays put while the body passes over it
##   turn()    turning on the spot is stepped, one foot at a time; turning at a run leans into the bend
## Numbers in metres are for a 1.8 m figure and scale with height.

const EASE := 0.34         # s to go from one pose to another
const EASE_AIM := 0.2      # s to raise or lower the weapon
const TURN := {"step_at": 0.5, "settle_at": 0.1, "wait": 0.45, "time": 0.26, "lift": 0.05, "max": 1.15,   # rad, rad, s, s, m, rad
	"lean": 0.045, "lean_max": 0.075}   # sideways per (rad/s x m/s), and at most (x height)
const FOOT := 0.15         # m from the ankle to the ball of the foot, which stays down as the heel comes up

# ---------------------------------------------------------------- pose changes
var state := ""
var shown: Array = []
var off: Array = []
var t := 1.0
var span := EASE
var k := 0.0      # share of the old pose still in the body, 1 -> 0

var turned := {}  # part -> Quaternion it was last shown with
var turned0 := {}

func settle(out: Array, st: String, dt: float, secs := EASE) -> void:
	if shown.is_empty() or dt > 0.5:
		state = st; k = 0.0; t = span
		shown = out.duplicate(); off = out.duplicate(); off.fill(Vector3.ZERO)
		return
	if st != state:
		state = st; t = 0.0; span = secs; turned0 = turned.duplicate()
		for i in out.size(): off[i] = shown[i] - out[i]
	t += dt
	var u := clampf(t / span, 0.0, 1.0)
	k = 1.0 - u * u * u * (u * (u * 6.0 - 15.0) + 10.0)
	for i in out.size():
		if k > 0.0: out[i] += off[i] * k
		shown[i] = out[i]

## The same glide for how a part is turned (rifle, boots, hands, head); b without scale.
func ease_basis(part: String, b: Basis) -> Basis:
	var q := b.get_rotation_quaternion()
	if k > 0.0 and turned0.has(part): q = q.slerp(turned0[part], k)
	turned[part] = q
	return Basis(q)

## Taken over from outside (a ragdoll getting back on its feet): the next settle() glides from these points.
func from(points: Array) -> void:
	shown = points.duplicate(); off = points.duplicate(); state = "?"

# ---------------------------------------------------------------- walk and run
## Steps per second at speed sp for a figure h tall (GAIT in OpRig is for a 1.8 m man; longer legs swing slower).
static func cadence(sp: float, h: float) -> float:
	var G_: Dictionary = OpRig.GAIT
	var q := sqrt(1.8 / h)
	var s := sp * q      # the speed that feels the same to a man
	var run := Core.sstep(G_.run_at[0], G_.run_at[1], s)
	return lerpf(G_.cad_walk[0] + G_.cad_walk[1] * s, G_.cad_run[0] + G_.cad_run[1] * s, run) * minf(1.0, s / 0.3) * q

## Where one foot is at phase ph (0..TAU, down first): [forward of the hip, height, pitch: + heel up, - toe up].
static func stride(ph: float, sp: float, h: float) -> Array:
	var G_: Dictionary = OpRig.GAIT
	var s := sp * sqrt(1.8 / h)
	var run := Core.sstep(G_.run_at[0], G_.run_at[1], s)
	var mv := Core.sstep(0.05, 0.7, s)
	var cad := cadence(sp, h)
	var du := lerpf(G_.duty[0], G_.duty[1], run)
	var D := du * 2.0 * (sp / cad if cad > 1e-3 else 0.0)      # ground covered while the foot is down
	var roll := minf(G_.roll * h * (1.0 - 0.6 * run), D * 0.4)
	var a := (D - roll) / 2.0
	var heel := lerpf(G_.heel, G_.heel_run, run) * h * mv
	var clr: float = (G_.clear + G_.kick * run + G_.sprint_kick * Core.sstep(5.0, 7.5, s)) * h * mv
	var up := asin(clampf(heel / (FOOT * h / 1.8), 0.0, 0.95))
	var toe := -0.3 * mv * (1.0 - 0.75 * run)
	var u0 := ph / TAU
	if u0 < du:
		var u := u0 / du
		var rl := Core.sstep(0.5, 1.0, u)
		return [a - D * u + roll * rl, heel * rl, up * rl + toe * (1.0 - Core.sstep(0.0, 0.16, u))]
	var u := (u0 - du) / (1.0 - du)
	var su := pow(u, 1.0 + 0.35 * run)
	var s2 := su * su * (3.0 - 2.0 * su)
	return [-a + 2.0 * a * s2, heel * (1.0 - Core.sstep(0.0, 0.3, u)) + clr * sin(PI * pow(u, 0.75 + 0.25 * (1.0 - run))),
		lerpf(up * (1.0 + 0.5 * run * sin(PI * minf(u * 2.0, 1.0))), toe, Core.sstep(0.1, 0.85, u))]

## A leg only reaches so far: where a foot is out of reach the hips come down instead. L = reach.
static func sink(out: Array, L: float) -> void:
	var s := 0.0
	for e in [[13, 9], [14, 10]]:
		var q: Vector3 = out[e[1]]; var b: Vector3 = out[e[0]]
		var dh := Vector2(q.x - b.x, q.z - b.z).length()
		var dy := q.y - b.y
		if dh < L and dy > 0.0: s = maxf(s, dy - sqrt(L * L - dh * dh))
	if s > 0.0:
		for i in [0, 1, 2, 3, 4, 9, 10]: out[i].y -= s

# ---------------------------------------------------------------- turning
var foot_yaw := [0.0, 0.0]    # which way each foot points on the ground (world)
var twist := [0.0, 0.0]       # the same against the body, for placing the boots
var step_i := -1
var step_t := 0.0
var step_from := 0.0
var held := 0.0
var last_yaw := INF
var rate := 0.0

func turn(c: Char, out: Array, dt: float, mv: float) -> void:
	var h := c.height
	if last_yaw == INF or dt > 0.5:
		last_yaw = c.yaw; foot_yaw = [c.yaw, c.yaw]
	rate = lerpf(rate, clampf(angle_difference(last_yaw, c.yaw) / maxf(dt, 1e-3), -4.0, 4.0), 1.0 - exp(-dt * 7.0))
	last_yaw = c.yaw
	# into the bend
	var ln := clampf(rate * c.speed_now * float(TURN.lean) / 1.8, -float(TURN.lean_max), float(TURN.lean_max)) * h
	for i in [1, 3, 4]: out[i].x -= ln * 0.75
	out[0].x -= ln
	for i in [2, 9, 10]: out[i].x -= ln * 0.3
	var on := c.pose == "stand"
	if not on or mv > 0.6:      # walking: each step lands facing the way the body goes
		var q := 1.0 - exp(-dt * 14.0)
		for i in 2: foot_yaw[i] = lerp_angle(foot_yaw[i], c.yaw, q)
		step_i = -1; held = 0.0
	elif step_i < 0:
		var d0 := angle_difference(c.yaw, foot_yaw[0]); var d1 := angle_difference(c.yaw, foot_yaw[1])
		var w := maxf(absf(d0), absf(d1))
		held = held + dt if w > float(TURN.settle_at) and absf(rate) < 0.15 else 0.0
		if w > float(TURN.step_at) or held > float(TURN.wait):
			step_i = 0 if absf(d0) > absf(d1) + 0.02 or (absf(absf(d0) - absf(d1)) <= 0.02 and rate > 0.0) else 1
			step_t = 0.0; step_from = foot_yaw[step_i]
	if step_i >= 0:
		step_t += dt / float(TURN.time)
		var u := minf(step_t, 1.0)
		foot_yaw[step_i] = lerp_angle(step_from, c.yaw + clampf(rate * 0.12, -0.35, 0.35), u * u * (3.0 - 2.0 * u))
		out[13 + step_i].y += sin(PI * u) * float(TURN.lift) * h / 1.8
		if u >= 1.0: step_i = -1
	for i in 2:
		var d := clampf(angle_difference(c.yaw, foot_yaw[i]), -float(TURN.max), float(TURN.max))
		foot_yaw[i] = c.yaw + d
		twist[i] = d if on else 0.0
		if on: out[13 + i] = (out[13 + i] as Vector3).rotated(Vector3.UP, d)
	if on:      # the hips follow the feet half way
		var hd: float = (twist[0] + twist[1]) * 0.25
		for i in [9, 10]:
			var y: float = out[i].y
			var o: Vector3 = (out[i] - out[2]).rotated(Vector3.UP, hd) + out[2]
			out[i] = Vector3(o.x, y, o.z)
