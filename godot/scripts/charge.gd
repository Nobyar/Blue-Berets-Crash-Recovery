class_name BreachCharge
extends Node3D
## The breaching charge as it sits on the hatch: a taped block of demolition explosive on a foam pad, a blasting cap
## with shock tube looped to a firing timer, the timer's red countdown and an arming light that blinks faster as the
## fuse runs down. Local frame: +Z points out of the hull (toward the player), +Y up the hull face.

var led: MeshInstance3D
var led_mat: StandardMaterial3D
var digits: Label3D
var fuse := 5.0

## Stand it on the hull at p, facing out along the surface normal n.
func mount(p: Vector3, n: Vector3) -> void:
	var z := n.normalized()
	var x := Vector3.UP.cross(z)
	if x.length() < 0.1: x = Vector3.RIGHT.cross(z)
	x = x.normalized()
	var y := z.cross(x).normalized()
	global_transform = Transform3D(Basis(x, y, z), p + z * 0.012)

func _ready() -> void:
	var olive := Mk.mat(Color(0.30, 0.33, 0.22), 0.85, 0.0, "charge_olive")
	var foam := Mk.mat(Color(0.12, 0.12, 0.12), 1.0, 0.0, "charge_foam")
	var tape := Mk.mat(Color(0.05, 0.05, 0.055), 0.55, 0.0, "charge_tape")
	var alu := Mk.metal(Color(0.72, 0.72, 0.7), 0.35, 0.9)
	var box_m := Mk.mat(Color(0.09, 0.1, 0.1), 0.5, 0.2, "charge_box")
	var tube := Mk.mat(Color(0.95, 0.62, 0.08), 0.5, 0.0, "charge_tube")
	var band := Mk.mat(Color(0.78, 0.66, 0.2), 0.8, 0.0, "charge_band")
	# foam adhesive pad and the explosive block (two stacked M112-size sticks)
	Mk.box(self, Vector3(0.36, 0.24, 0.012), foam, Vector3(0, 0, 0.006))
	Mk.box(self, Vector3(0.30, 0.083, 0.045), olive, Vector3(0, 0.043, 0.035))
	Mk.box(self, Vector3(0.30, 0.083, 0.045), olive, Vector3(0, -0.043, 0.035))
	# the block's yellow marking band and its stencil
	Mk.box(self, Vector3(0.012, 0.17, 0.047), band, Vector3(-0.1, 0, 0.0352))
	var lab := Label3D.new()
	lab.text = "CHARGE DEMOLITION\nM112  1.25 LB\nCOMP C-4"
	lab.font_size = 22; lab.pixel_size = 0.00042; lab.outline_size = 0
	lab.modulate = Color(0.85, 0.82, 0.62, 0.85)
	lab.shaded = true
	lab.position = Vector3(0.03, 0.0, 0.0585)
	add_child(lab)
	# tape: two wraps round the block, and two long strips holding it to the hull
	Mk.box(self, Vector3(0.034, 0.2, 0.052), tape, Vector3(0.11, 0, 0.035))
	Mk.box(self, Vector3(0.034, 0.2, 0.052), tape, Vector3(-0.045, 0, 0.035))
	for s in [-1.0, 1.0]:
		Mk.box(self, Vector3(0.52, 0.036, 0.004), tape, Vector3(0, s * 0.035, 0.0145), Vector3(0, 0, s * 0.42))
	# firing timer clipped on the top edge: case, red display with the countdown, arming light, toggle and key
	var tb := Vector3(0.085, 0.13, 0.05)
	Mk.box(self, Vector3(0.09, 0.055, 0.03), box_m, tb)
	var scr := Mk.box(self, Vector3(0.05, 0.022, 0.002), Mk.emissive(Color(0.25, 0.02, 0.01), 0.8), tb + Vector3(-0.01, 0.006, 0.0155))
	scr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	digits = Label3D.new()
	digits.text = "0:05"
	digits.font_size = 40; digits.pixel_size = 0.00045; digits.outline_size = 0
	digits.modulate = Color(1.0, 0.18, 0.1)
	digits.shaded = false
	digits.position = tb + Vector3(-0.01, 0.006, 0.0168)
	add_child(digits)
	led_mat = Mk.emissive(Color(1.0, 0.08, 0.04), 3.0)
	led = Mk.sphere(self, 0.0055, led_mat, tb + Vector3(0.03, 0.007, 0.016), Vector3.ONE, 8)
	Mk.box(self, Vector3(0.006, 0.014, 0.006), alu, tb + Vector3(0.03, -0.012, 0.019), Vector3(0.4, 0, 0))   # toggle
	Mk.cyl(self, 0.006, 0.006, 0.012, Mk.mat(Color(0.75, 0.6, 0.1), 0.4, 0.8, "charge_key"), tb + Vector3(-0.034, -0.014, 0.018), Vector3(PI / 2, 0, 0), 10)
	# blasting cap pushed into the block's top end, crimped to the shock tube
	var cap_p := Vector3(-0.06, 0.088, 0.035)
	Mk.cyl(self, 0.0036, 0.0036, 0.05, alu, cap_p + Vector3(0, 0.012, 0), Vector3.ZERO, 10)
	Mk.cyl(self, 0.0042, 0.0042, 0.008, alu, cap_p + Vector3(0, 0.038, 0), Vector3.ZERO, 10)
	# shock tube: a loose loop from the cap up and over into the timer's side
	var pts: Array = []
	var a := cap_p + Vector3(0, 0.042, 0)
	var b := tb + Vector3(-0.045, 0.0, 0.0)
	for i in 13:
		var k := i / 12.0
		var q := a.lerp(b, k)
		q.y += sin(k * PI) * 0.07 + 0.0
		q.x += sin(k * TAU) * 0.012
		q.z += 0.012 + sin(k * PI) * 0.02
		pts.append(q)
	for i in pts.size() - 1:
		var p0: Vector3 = pts[i]; var p1: Vector3 = pts[i + 1]
		var seg := Mk.cyl(self, 0.0022, 0.0022, p0.distance_to(p1) + 0.002, tube, (p0 + p1) * 0.5, Vector3.ZERO, 6)
		var d := (p1 - p0).normalized()
		var ax := Vector3.UP.cross(d)
		if ax.length() > 0.0001: seg.basis = Basis(ax.normalized(), Vector3.UP.angle_to(d))
	for c in get_children():
		if c is MeshInstance3D and c != scr: (c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

## Show the fuse: t seconds left.
func tick(t: float) -> void:
	fuse = t
	digits.text = "0:%02d" % ceili(maxf(t, 0.0))
	var period := lerpf(0.18, 1.0, clampf(t / 5.0, 0.0, 1.0))
	var on := fmod(t, period) > period * 0.55
	led_mat.emission_energy_multiplier = 6.0 if on else 0.15
