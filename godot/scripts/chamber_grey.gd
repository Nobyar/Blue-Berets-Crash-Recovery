extends RefCounted
## The grey saucer's chamber (chamber.gd builds the room; this is its look): a tiny round room of seamless pale metal,
## a cold blue ring of light round the floor and the ceiling, and four circular containers on the floor, set in an arc
## round the back. Three are sealed under misted glass domes (one holds a small grey shape that is better not looked at
## for long); the fourth was cracked open in the crash, and the tech lies on its rim.

const RING := Color(0.55, 0.8, 1.0)

static func dress(ch: Chamber) -> void:
	ch.restyle(Mk.metal(Color(0.42, 0.45, 0.48), 0.35, 0.55), Mk.metal(Color(0.6, 0.63, 0.68), 0.28, 0.6), Mk.metal(Color(0.52, 0.55, 0.6), 0.3, 0.6))
	var fl := ch.floor_y
	var ce := ch.ceil_y
	var r: float = Chamber.ROOM.grey.r
	var zc := ch.z_room + r - 0.32   # the round room's centre (chamber._room_pts)
	var tree := Node3D.new()
	var glow := Mk.emissive(RING, 2.2)
	var dark := Chamber.inside(Mk.metal(Color(0.22, 0.24, 0.27), 0.4, 0.7))
	var pale := Chamber.inside(Mk.metal(Color(0.7, 0.73, 0.78), 0.25, 0.6))
	# light rings at the foot of the wall and round the ceiling, left open across the doorway
	var pts := ch.room_pts()
	for i in pts.size():
		var a := pts[i]; var b := pts[(i + 1) % pts.size()]
		if absf(a.y - ch.z_room) < 0.05 and absf(b.y - ch.z_room) < 0.05: continue   # the flat front, where the passage comes in
		var m := (a + b) * 0.5
		var n := Vector2(-(b - a).y, (b - a).x).normalized()   # inward
		var L := a.distance_to(b)
		var yaw := atan2(b.x - a.x, b.y - a.y)
		Mk.box(tree, Vector3(0.05, 0.04, L), glow, Vector3(m.x + n.x * 0.03, fl + 0.14, m.y + n.y * 0.03), Vector3(0, yaw, 0))
		Mk.box(tree, Vector3(0.05, 0.04, L), glow, Vector3(m.x + n.x * 0.03, ce - 0.1, m.y + n.y * 0.03), Vector3(0, yaw, 0))
	# the ceiling: a shallow round lamp in the middle
	Mk.cyl(tree, 0.55, 0.62, 0.06, pale, Vector3(0, ce - 0.03, zc), Vector3.ZERO, 24)
	Mk.cyl(tree, 0.45, 0.45, 0.02, Mk.emissive(Color(0.75, 0.88, 1.0), 1.4), Vector3(0, ce - 0.07, zc), Vector3.ZERO, 24)
	# four containers in an arc round the back half of the room
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.6, 0.8, 0.95, 0.28)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.08; glass.metallic = 0.2
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var fluid := Mk.emissive(Color(0.35, 0.75, 0.85), 0.9)
	var angs := [20.0, 66.0, 114.0, 160.0]
	var open_i := 1
	for i in 4:
		var a := deg_to_rad(angs[i])
		var p := Vector3(cos(a) * 1.22, fl, zc + sin(a) * 1.22)
		ch.blocks.append(Vector3(p.x, p.z, 0.4))
		Mk.cyl(tree, 0.36, 0.4, 0.38, dark, p + Vector3(0, 0.19, 0), Vector3.ZERO, 20)           # base
		Mk.cyl(tree, 0.37, 0.37, 0.04, glow, p + Vector3(0, 0.36, 0), Vector3.ZERO, 20)          # lit rim
		Mk.cyl(tree, 0.31, 0.31, 0.02, fluid if i != open_i else dark, p + Vector3(0, 0.37, 0), Vector3.ZERO, 20)
		if i == open_i:
			# cracked open: the dome lies on the floor beside it, tipped over
			var off := Vector3(cos(a + 0.9), 0, sin(a + 0.9)) * 0.62
			Mk.sphere(tree, 0.33, glass, p + off + Vector3(0, 0.12, 0), Vector3(1, 0.55, 1), 16).rotation = Vector3(1.1, a, 0.3)
		else:
			Mk.sphere(tree, 0.33, glass, p + Vector3(0, 0.4, 0), Vector3(1, 0.7, 1), 16)
			if i == 2:   # something small and grey, curled up in the mist
				Mk.sphere(tree, 0.13, Chamber.inside(Mk.mat(Color(0.5, 0.52, 0.5), 0.6)), p + Vector3(0, 0.47, 0), Vector3(1.3, 0.8, 1.0), 10)
	var a1 := deg_to_rad(angs[open_i])
	var pc := Vector3(cos(a1) * 1.22, fl, zc + sin(a1) * 1.22)
	ch.tech_p = ch.to_w(pc.x, fl + 0.46, pc.z)
	ch.tech_yaw = ch.rotation.y + a1
	ch.bake(tree)
	# lights: the room's cold blue, and a low glow off the containers' fluid
	ch.room_light.light_color = Color(0.7, 0.85, 1.0)
	ch.room_light.light_energy = 1.5
	ch.room_light.position = Vector3(0, ce - 0.3, zc)
	ch.room_light.omni_range = 3.6
	var low := OmniLight3D.new()
	low.light_color = Color(0.4, 0.85, 0.95); low.light_energy = 0.8; low.omni_range = 2.6
	low.position = Vector3(0, fl + 0.6, zc + 0.9)
	ch.props.add_child(low)
