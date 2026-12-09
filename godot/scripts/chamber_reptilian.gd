extends RefCounted
## The reptilian gunship's chamber (chamber.gd builds the room; this is its look): a cold steel drive hall. Ribbed
## walls and ceiling beams, a deck of grating, conduits along the walls, hard white strip lights, the ship's amber
## running band at waist height, and at the far end the warp drive: a field ring in its cradle, broken open in the crash,
## its core still guttering and spitting sparks. The tech lies on the cradle's deck plate in front of the core.

const AMBER := Color(1.0, 0.45, 0.12)
const CORE := Color(1.0, 0.42, 0.2)

## A light that gutters like a failing core.
class Gutter extends OmniLight3D:
	var base := 2.0
	var t := 0.0
	func _process(dt: float) -> void:
		t += dt
		var k := 0.55 + 0.25 * sin(t * 7.0) + 0.2 * sin(t * 23.0 + 1.3)
		if fmod(t, 3.7) < 0.12: k = 1.6   # a surge
		light_energy = base * maxf(0.15, k)

static func dress(ch: Chamber) -> void:
	ch.restyle(Mk.metal(Color(0.13, 0.14, 0.15), 0.55, 0.75), Mk.metal(Color(0.34, 0.37, 0.41), 0.42, 0.85), Mk.metal(Color(0.24, 0.26, 0.29), 0.5, 0.8))
	var R: Dictionary = Chamber.ROOM.reptilian
	var fl := ch.floor_y
	var ce := ch.ceil_y
	var w: float = R.w * 0.5
	var z0 := ch.z_room
	var zb := ch.back_z()
	var tree := Node3D.new()
	var steel := Chamber.inside(Mk.metal(Color(0.28, 0.3, 0.33), 0.4, 0.9))
	var dark := Chamber.inside(Mk.metal(Color(0.1, 0.11, 0.12), 0.5, 0.8))
	var cold := Mk.emissive(Color(0.78, 0.9, 1.0), 2.4)
	var amber := Mk.emissive(AMBER, 2.0)
	# ribs up the side walls and beams across the ceiling
	var z := z0 + 1.2
	while z < zb - 0.9:
		for sx in [-1.0, 1.0]:
			Mk.box(tree, Vector3(0.22, ce - fl, 0.16), steel, Vector3(sx * (w - 0.11), (fl + ce) * 0.5, z))
		Mk.box(tree, Vector3(w * 2.0 - 0.2, 0.18, 0.14), steel, Vector3(0, ce - 0.09, z))
		z += 1.3
	# grating: long bars along the deck, a step off the floor
	for i in 13:
		var x := -w + 0.9 + i * (w * 2.0 - 1.8) / 12.0
		Mk.box(tree, Vector3(0.04, 0.03, zb - z0 - 0.4), dark, Vector3(x, fl + 0.015, (z0 + zb) * 0.5))
	# conduits and the running band along each side wall, hard white strips along the ceiling edges
	for sx in [-1.0, 1.0]:
		for k in 2:
			Mk.cyl(tree, 0.06, 0.06, zb - z0 - 1.9, steel, Vector3(sx * (w - 0.28), ce - 0.55 - k * 0.18, (z0 + zb) * 0.5), Vector3(PI / 2, 0, 0), 8)
		Mk.box(tree, Vector3(0.03, 0.05, zb - z0 - 1.9), amber, Vector3(sx * (w - 0.02), fl + 1.05, (z0 + zb) * 0.5))
		Mk.box(tree, Vector3(0.12, 0.03, zb - z0 - 1.9), cold, Vector3(sx * (w - 0.5), ce - 0.02, (z0 + zb) * 0.5))
	# the warp drive: a cradle, two pylons, the field ring (broken: three segments gone, two lying on the deck)
	var dc := Vector3(0, fl, zb - 1.35)
	var ring_r := 1.05
	var ring_y := fl + 0.25 + ring_r + 0.2
	Mk.box(tree, Vector3(3.0, 0.3, 1.5), dark, dc + Vector3(0, 0.15, 0))
	Mk.box(tree, Vector3(2.6, 0.05, 1.3), steel, dc + Vector3(0, 0.32, 0))
	for sx in [-1.0, 1.0]:
		Mk.box(tree, Vector3(0.28, ring_y - fl + 0.2, 0.5), steel, Vector3(sx * (ring_r + 0.32), (fl + ring_y + 0.2) * 0.5 + 0.15, dc.z))
		Mk.box(tree, Vector3(0.5, 0.12, 0.12), dark, Vector3(sx * (ring_r + 0.12), ring_y, dc.z))
	var seg := 18
	var coil := Mk.emissive(CORE, 0.6)
	for i in seg:
		if i >= 3 and i <= 5: continue   # torn out
		var a := TAU * i / seg
		var p := Vector3(cos(a) * ring_r, ring_y + sin(a) * ring_r, dc.z)
		var piece := Mk.box(tree, Vector3(0.36, 0.26, 0.42), steel, p, Vector3(0, 0, a + PI / 2))
		if i == 2 or i == 6: piece.rotation.z += 0.35   # bent where it tore
		if i % 2 == 0: Mk.box(tree, Vector3(0.38, 0.06, 0.3), coil, p - Vector3(cos(a), sin(a), 0) * 0.15, Vector3(0, 0, a + PI / 2))
	# the torn segments on the deck, and a sheared housing plate leaning on the cradle
	Mk.box(tree, Vector3(0.36, 0.26, 0.42), steel, Vector3(1.3, fl + 0.13, dc.z - 1.0), Vector3(0.2, 0.8, 0.3))
	Mk.box(tree, Vector3(0.36, 0.26, 0.42), steel, Vector3(1.7, fl + 0.13, dc.z - 0.4), Vector3(-0.1, 2.1, 1.4))
	Mk.box(tree, Vector3(1.2, 0.05, 0.8), dark, Vector3(-1.5, fl + 0.45, dc.z - 0.9), Vector3(0.5, 0.4, 1.1))
	# the core, cracked, in the middle of the ring
	Mk.sphere(tree, 0.36, Mk.emissive(CORE, 3.0), Vector3(0, ring_y, dc.z), Vector3.ONE, 16)
	Mk.cyl(tree, 0.42, 0.42, 0.12, dark, Vector3(0, ring_y, dc.z), Vector3(PI / 2, 0, 0.0), 16)
	for k in 5:
		var a := TAU * k / 5.0 + 0.4
		Mk.box(tree, Vector3(0.05, 0.62, 0.05), dark, Vector3(cos(a) * 0.62, ring_y + sin(a) * 0.62, dc.z), Vector3(0, 0, a + PI / 2))
	ch.blocks.append(Vector3(-0.8, dc.z, 0.8)); ch.blocks.append(Vector3(0.8, dc.z, 0.8))   # the cradle
	ch.blocks.append(Vector3(-1.5, dc.z - 0.9, 0.45))   # the fallen plate
	ch.bake(tree)
	# the tech: on the deck plate in front of the core
	ch.tech_p = ch.to_w(0.0, fl + 0.42, dc.z - 0.5)
	ch.tech_yaw = ch.rotation.y + 0.4
	# lights: hard and cold overhead, the core guttering orange at the back, sparks from the torn segments
	ch.room_light.light_color = Color(0.72, 0.85, 1.0)
	ch.room_light.light_energy = 1.4
	ch.room_light.omni_range = 6.5
	ch.room_light.position = Vector3(0, ce - 0.4, (z0 + zb) * 0.5 - 0.6)
	var g := Gutter.new()
	g.light_color = CORE; g.omni_range = 4.5; g.base = 2.2
	g.position = Vector3(0, ring_y, dc.z - 0.7)
	ch.props.add_child(g)
	var sp := CPUParticles3D.new()
	sp.amount = 14; sp.lifetime = 0.7; sp.explosiveness = 0.6; sp.one_shot = false
	sp.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; sp.emission_sphere_radius = 0.12
	sp.direction = Vector3(0, -0.3, -1); sp.spread = 50; sp.initial_velocity_min = 1.0; sp.initial_velocity_max = 2.6
	sp.gravity = Vector3(0, -6, 0)
	sp.scale_amount_min = 0.5; sp.scale_amount_max = 1.0
	var q := QuadMesh.new(); q.size = Vector2(0.03, 0.03)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; sm.albedo_color = Color(1.0, 0.75, 0.35)
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = sm
	sp.mesh = q
	sp.position = Vector3(cos(TAU * 4 / seg) * ring_r, ring_y + sin(TAU * 4 / seg) * ring_r, dc.z)
	ch.props.add_child(sp)
