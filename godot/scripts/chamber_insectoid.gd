extends RefCounted
## The insectoid saucer's chamber (chamber.gd builds the room; this is its look): a hexagonal cell of dark glossy resin,
## its walls set with honeycomb ribs, and strange crystalline geometry growing out of the corners and the ceiling:
## clusters of six-sided prisms that catch the light. In the alcove in the back wall, otherworldly purple energy tubes
## run floor to ceiling and the tech hangs between them, held in their field.

const PURPLE := Color(0.72, 0.3, 1.0)
const BIO := Color(0.38, 1.0, 0.56)

## The tubes' light: a slow breathing pulse.
class Pulse extends OmniLight3D:
	var base := 2.5
	var t := 0.0
	func _process(dt: float) -> void:
		t += dt
		light_energy = base * (0.8 + 0.2 * sin(t * 2.1) + 0.06 * sin(t * 13.0))

static func dress(ch: Chamber) -> void:
	ch.restyle(Mk.metal(Color(0.09, 0.08, 0.11), 0.3, 0.35), Mk.metal(Color(0.3, 0.24, 0.36), 0.25, 0.35), Mk.metal(Color(0.13, 0.11, 0.16), 0.3, 0.4))
	var R: Dictionary = Chamber.ROOM.insectoid
	var fl := ch.floor_y
	var ce := ch.ceil_y
	var r: float = R.r
	var zc := ch.z_room + r * 0.866   # the hexagon's centre (chamber._room_pts)
	var zb := ch.back_z()
	var al: Array = R.alcove
	var tree := Node3D.new()
	var resin := Chamber.inside(Mk.metal(Color(0.34, 0.26, 0.42), 0.2, 0.4))
	var crystal := StandardMaterial3D.new()
	crystal.albedo_color = Color(0.55, 0.35, 0.85, 0.55)
	crystal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	crystal.emission_enabled = true; crystal.emission = Color(0.45, 0.2, 0.8); crystal.emission_energy_multiplier = 0.9
	crystal.roughness = 0.05; crystal.metallic = 0.3
	crystal.disable_ambient_light = true
	var teal := StandardMaterial3D.new()
	teal.albedo_color = Color(0.3, 0.75, 0.8, 0.5)
	teal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	teal.emission_enabled = true; teal.emission = Color(0.2, 0.7, 0.75); teal.emission_energy_multiplier = 0.7
	teal.roughness = 0.05
	teal.disable_ambient_light = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 + int(absf(ch.global_position.x * 13.0))
	# honeycomb ribs on the four slanted walls: rings of six bars
	var pts := ch.room_pts()
	for i in pts.size():
		var a := pts[i]; var b := pts[(i + 1) % pts.size()]
		if absf(a.y - b.y) < 0.05: continue   # the flat front and back (doorway, alcove)
		var e := (b - a).normalized()
		var n := Vector2(-e.y, e.x)
		var L := a.distance_to(b)
		var yaw := atan2(e.x, e.y)
		for k in 3:
			for row in 2:
				var t := (k + 0.5 + 0.5 * (row % 2)) / 3.5
				var c2 := a.lerp(b, t) + n * 0.05
				var cy := fl + 0.95 + row * 0.95
				_hex_ring(tree, Vector3(c2.x, cy, c2.y), yaw, 0.42, resin)
		# a crystal cluster where this wall meets the next
		_cluster(tree, Vector3(b.x, fl, b.y), Vector3(0, zc, 0), rng, crystal if i % 2 else teal, fl, ce, true)
		var inw := Vector2(-b.x, zc - b.y).normalized() * 0.45
		ch.blocks.append(Vector3(b.x + inw.x, b.y + inw.y, 0.42))
	# crystals hanging from the ceiling, off the walking line
	for k in 3:
		var ang := rng.randf_range(0, TAU)
		var p := Vector3(cos(ang) * r * 0.55, ce, zc + sin(ang) * r * 0.45)
		if absf(p.x) < 0.7: p.x = 0.7 * signf(p.x if p.x != 0 else 1.0) + p.x * 0.2
		_cluster(tree, p, Vector3(0, zc, 0), rng, crystal, fl, ce, false)
	# the alcove: a lit frame, five purple energy tubes floor to ceiling, a glowing well under the tech
	var aw: float = al[0] * 0.5
	var ad: float = al[1]
	var ah: float = al[2]
	var tube := Mk.emissive(PURPLE, 3.2)
	var cap := Chamber.inside(Mk.metal(Color(0.25, 0.2, 0.3), 0.3, 0.8))
	for k in 5:
		var x := -aw + 0.18 + k * (aw * 2.0 - 0.36) / 4.0
		var zt := zb + ad - 0.18 - 0.12 * absf(k - 2)   # bowed round the tech
		Mk.cyl(tree, 0.055, 0.055, ah - 0.3, tube, Vector3(x, fl + ah * 0.5, zt), Vector3.ZERO, 10)
		Mk.cyl(tree, 0.1, 0.12, 0.14, cap, Vector3(x, fl + 0.08, zt), Vector3.ZERO, 8)
		Mk.cyl(tree, 0.12, 0.1, 0.14, cap, Vector3(x, fl + ah - 0.08, zt), Vector3.ZERO, 8)
	for sx in [-1.0, 1.0]:   # the alcove's frame, faceted
		Mk.box(tree, Vector3(0.14, ah, 0.2), resin, Vector3(sx * (aw + 0.04), fl + ah * 0.5, zb - 0.04))
	Mk.box(tree, Vector3(aw * 2.0 + 0.36, 0.16, 0.2), resin, Vector3(0, fl + ah + 0.02, zb - 0.04))
	Mk.cyl(tree, 0.42, 0.5, 0.06, Mk.emissive(PURPLE, 1.6), Vector3(0, fl + 0.03, zb + ad * 0.45), Vector3.ZERO, 6)
	# bioluminescent nodes along the floor's edge (the craft's own green)
	var bio := Mk.emissive(BIO, 2.0)
	for i in pts.size():
		var a := pts[i]; var b := pts[(i + 1) % pts.size()]
		if absf(a.y - b.y) < 0.05: continue
		for k in 3:
			var c2 := a.lerp(b, (k + 0.5) / 3.0)
			Mk.sphere(tree, 0.05, bio, Vector3(c2.x, fl + 0.12, c2.y), Vector3(1, 0.6, 1), 6)
	ch.bake(tree)
	# the tech, held in the tubes' field
	ch.tech_p = ch.to_w(0.0, fl + 1.15, zb + ad * 0.45)
	ch.tech_yaw = ch.rotation.y + 0.6
	# lights: violet in the alcove (breathing), a dim violet room light
	ch.room_light.light_color = Color(0.6, 0.45, 0.85)
	ch.room_light.light_energy = 2.0
	ch.room_light.omni_range = 5.0
	ch.room_light.position = Vector3(0, ce - 0.5, zc)
	var pl := Pulse.new()
	pl.light_color = PURPLE; pl.omni_range = 4.2; pl.base = 2.6
	pl.position = Vector3(0, fl + 1.3, zb + 0.1)
	ch.props.add_child(pl)

## A ring of six bars standing on a wall (centre c, turned to the wall's heading).
static func _hex_ring(tree: Node3D, c: Vector3, yaw: float, rad: float, m: Material) -> void:
	var holder := Node3D.new()
	tree.add_child(holder)
	holder.position = c
	holder.rotation = Vector3(0, yaw, 0)
	for k in 6:
		var a := TAU * k / 6.0 + PI / 6.0
		var p := Vector3(0, sin(a), cos(a)) * rad * 0.866
		Mk.box(holder, Vector3(0.05, 0.06, rad), m, p, Vector3(-a + PI / 2, 0, 0))

## A cluster of six-sided crystal prisms from a corner of the floor (or the ceiling), leaning in toward the room's middle.
static func _cluster(tree: Node3D, at: Vector3, ctr: Vector3, rng: RandomNumberGenerator, m: Material, fl: float, ce: float, from_floor: bool) -> void:
	var inward := Vector3(ctr.x - at.x, 0, ctr.z - at.z).normalized() * 0.45
	var base := Vector3(at.x, fl if from_floor else ce, at.z) + inward
	for k in 5:
		var h := rng.randf_range(0.5, 1.5) * (1.0 if from_floor else 0.6)
		var rr := rng.randf_range(0.07, 0.17)
		var tilt := Vector3(rng.randf_range(-0.45, 0.45), 0, rng.randf_range(-0.45, 0.45)) + inward * 0.6
		var dir := (Vector3.UP + tilt).normalized() * (1.0 if from_floor else -1.0)
		var o := base + Vector3(rng.randf_range(-0.25, 0.25), 0, rng.randf_range(-0.25, 0.25))
		var holder := Node3D.new()
		tree.add_child(holder)
		holder.position = o + dir * h * 0.5
		holder.basis = Basis(Quaternion(Vector3.UP, dir)) * Basis(Vector3.UP, rng.randf() * TAU)
		Mk.cyl(holder, rr * 0.25, rr, h, m, Vector3.ZERO, Vector3.ZERO, 6)
