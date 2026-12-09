extends RefCounted
## The Nordic craft's chamber (chamber.gd builds the room and the egg; this is its look): a quiet room of polished pale
## metal, seamless, with fine lines of warm light drawn along the walls like the threads of a light-loom, and behind
## it the egg-shaped vestibule, lined in the same metal, a ring of soft gold round its opening. At its heart a pale
## disc of light on the floor, and the tech held above it.

const GOLD := Color(1.0, 0.86, 0.5)

## The vestibule's glow, slow and even, like breathing at rest.
class Calm extends OmniLight3D:
	var base := 2.0
	var t := 0.0
	func _process(dt: float) -> void:
		t += dt
		light_energy = base * (0.88 + 0.12 * sin(t * 0.9))

static func dress(ch: Chamber) -> void:
	ch.restyle(Mk.metal(Color(0.5, 0.48, 0.45), 0.22, 0.85), Mk.metal(Color(0.85, 0.83, 0.79), 0.25, 0.55), Mk.metal(Color(0.72, 0.7, 0.66), 0.2, 0.9))
	var R: Dictionary = Chamber.ROOM.nordic
	var E: Dictionary = Chamber.EGG
	var fl := ch.floor_y
	var ce := ch.ceil_y
	var zb := ch.back_z()
	var tree := Node3D.new()
	var line := Mk.emissive(GOLD, 1.8)
	var thread := Mk.emissive(GOLD, 0.9)
	var ring := Mk.emissive(GOLD, 2.4)
	var pale := Chamber.inside(Mk.metal(Color(0.86, 0.84, 0.8), 0.15, 0.95))
	# light-loom threads: a line along each wall at the ceiling and one low, and a few fine vertical threads
	var pts := ch.room_pts()
	for i in pts.size():
		var a := pts[i]; var b := pts[(i + 1) % pts.size()]
		var m := (a + b) * 0.5
		var e := (b - a)
		var n := Vector2(-e.y, e.x).normalized()
		var L := e.length()
		var yaw := atan2(e.x, e.y)
		var front := absf(a.y - ch.z_room) < 0.05 and absf(b.y - ch.z_room) < 0.05
		var back := absf(a.y - zb) < 0.05 and absf(b.y - zb) < 0.05
		Mk.box(tree, Vector3(0.025, 0.025, L), line, Vector3(m.x + n.x * 0.02, ce - 0.16, m.y + n.y * 0.02), Vector3(0, yaw, 0))
		if front or back: continue   # the doorway and the egg's opening
		Mk.box(tree, Vector3(0.025, 0.025, L), line, Vector3(m.x + n.x * 0.02, fl + 0.3, m.y + n.y * 0.02), Vector3(0, yaw, 0))
		for k in 3:
			var c2 := a.lerp(b, (k + 1) / 4.0) + n * 0.02
			Mk.box(tree, Vector3(0.012, ce - fl - 0.5, 0.012), thread, Vector3(c2.x, (fl + 0.3 + ce - 0.16) * 0.5, c2.y))
	# a gold ring round the egg's opening, following the shell's cut
	var c := Vector3(0, fl + E.cy, zb + E.cz)
	var t0 := acos(E.cz / E.rz)
	var nseg := 28
	for k in nseg:
		var f0 := TAU * k / nseg; var f1 := TAU * (k + 1) / nseg
		var p0 := c + Vector3(sin(t0) * cos(f0) * E.rx, sin(t0) * sin(f0) * E.ry, -cos(t0) * E.rz)
		var p1 := c + Vector3(sin(t0) * cos(f1) * E.rx, sin(t0) * sin(f1) * E.ry, -cos(t0) * E.rz)
		if p0.y < fl + 0.02 and p1.y < fl + 0.02: continue
		p0.y = maxf(p0.y, fl); p1.y = maxf(p1.y, fl)
		var mid := (p0 + p1) * 0.5
		var holder := Node3D.new(); tree.add_child(holder)
		holder.position = mid - Vector3(0, 0, 0.03)
		holder.look_at_from_position(holder.position, holder.position + (p1 - p0), Vector3.BACK)
		Mk.box(holder, Vector3(0.05, 0.05, p0.distance_to(p1) + 0.01), ring, Vector3.ZERO)
	# the pedestal of light at the egg's heart
	var hc := Vector3(0, fl, c.z + 0.2)
	Mk.cyl(tree, 0.55, 0.6, 0.06, pale, hc + Vector3(0, 0.03, 0), Vector3.ZERO, 32)
	Mk.cyl(tree, 0.42, 0.42, 0.02, Mk.emissive(GOLD, 2.2), hc + Vector3(0, 0.07, 0), Vector3.ZERO, 32)
	var beam := StandardMaterial3D.new()
	beam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam.albedo_color = Color(1.0, 0.9, 0.6, 0.12)
	beam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam.disable_fog = true
	Mk.cyl(tree, 0.3, 0.42, 1.0, beam, hc + Vector3(0, 0.58, 0), Vector3.ZERO, 24)
	ch.bake(tree)
	ch.blocks.append(Vector3(hc.x, hc.z, 0.45))
	# the tech, held in the light above the pedestal
	ch.tech_p = ch.to_w(hc.x, fl + 1.1, hc.z)
	ch.tech_yaw = ch.rotation.y
	# lights: a soft warm room, and the egg's glow
	ch.room_light.light_color = Color(1.0, 0.92, 0.78)
	ch.room_light.light_energy = 2.0
	ch.room_light.omni_range = 4.8
	ch.room_light.position = Vector3(0, ce - 0.35, ch.z_room + float(R.d) * 0.5)
	var g := Calm.new()
	g.light_color = GOLD; g.omni_range = 3.2; g.base = 2.2
	g.position = Vector3(0, fl + 1.6, hc.z)
	ch.props.add_child(g)
