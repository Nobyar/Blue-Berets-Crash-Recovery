class_name BuiltShots
## Stills of the built objects: --built <map> <outdir> [view,...|all] [hour]
## The map with its camp, gas station, outbuildings, bunker and vehicles (no mission or team), shot from fixed spots.
## Also prints each view's draw calls and triangles, so a change to the models can be compared before and after.

## [name, camera (x, height above ground, z), look-at (x, height, z)]; "ltv" / "sled" views are in the vehicle's frame
const VIEWS := [
	["tents", [-872, 1.7, -652], [-884, 1.6, -682]], ["camp", [-832, 2.4, -652], [-852, 1.5, -690]], ["crates", [-826, 1.7, -664], [-820, 0.8, -678]],
	["dish", [-838, 1.7, -644], [-849, 1.8, -655]], ["shelter", [-856, 1.7, -640], [-868, 1.5, -650]],
	["gas", [-206, 1.8, 852], [-186, 2.6, 872]], ["pumps", [-196, 1.7, 860], [-190, 1.4, 868]], ["fence", [-178, 1.6, 895], [-168, 1.2, 882]],
	["site_a", [1410, 1.8, 1118], [1437, 2.0, 1145]], ["site_b", [1384, 1.8, 1201], [1376, 1.4, 1186]], ["site_c", [1439, 1.8, 1170], [1431, 6.0, 1156]],
	["site_d", [1435, 1.8, 1180], [1459, 3.0, 1208]], ["house", [-458, 1.8, -556], [-470, 1.3, -564]], ["house2", [-406, 1.8, -101], [-410, 1.2, -119]],
	["ltv_front", [-3.4, 1.7, -4.6], [0, 1.0, -0.4]], ["ltv_side", [4.8, 1.6, 0.6], [0, 1.0, 0]], ["ltv_back", [2.6, 1.7, 5.0], [0, 1.1, 0.4]],
	["ltv_close", [-1.9, 1.3, -2.6], [-0.7, 0.9, -1.6]], ["sled_side", [3.0, 1.3, 0.2], [0, 0.6, 0]], ["sled_front", [-1.7, 1.2, -2.6], [0, 0.6, 0]],
	["pulse", [6.5, 2.2, 4.8], [0, 1.4, 0]], ["ops", [2.6, 1.65, 2.9], [-3.0, 1.1, -2.0]], ["ops2", [-6.5, 1.65, 2.6], [2.0, 1.1, -2.5]], ["hall", [0.4, 1.65, 3.8], [0, 1.4, 11.0]],
]

static func run(main: Node, a: Array) -> void:
	var out: String = a[2]
	DirAccess.make_dir_recursive_absolute(out)
	var only: PackedStringArray = (a[3] if a.size() > 3 else "all").split(",")
	var world: Node3D = load("res://scripts/world.gd").new()
	main.world = world
	main.add_child(world)
	G.world = world; G.root3d = world
	world.build(a[1])
	var fob = load("res://scripts/fob.gd").new()
	world.add_child(fob)
	var t0 := Time.get_ticks_msec()
	fob.build()
	print("fob build ms ", Time.get_ticks_msec() - t0)
	world.tod = float(a[4]) if a.size() > 4 else 15.5
	world.update_time(0.0)
	fob.tick(0.0, world.is_night())
	var cam := Camera3D.new(); cam.fov = 55; cam.far = 9000; cam.near = 0.05; main.add_child(cam); cam.current = true
	var F: Vector3 = fob.center
	var vehs := {}
	var i := 0
	for k in ["ltv", "sled", "pulse"]:
		var v = load("res://scripts/vehicle.gd").new()
		world.add_child(v)
		t0 = Time.get_ticks_msec()
		var s: Array = fob.truck_spots[i] if k != "sled" else [fob.truck_spots[1][0] + Vector3(-9, 0, 9), 2.6]
		v.setup(s[0], s[1], Color.WHITE, k)
		print("%s build ms %d" % [k, Time.get_ticks_msec() - t0])
		vehs[k] = v
		if k != "sled": i = 2
	var rid := main.get_viewport().get_viewport_rid()
	var views: Array = VIEWS
	if OS.get_environment("BB_VIEWS"):   # extra spots: name:x,h,z:x,h,z;...
		views = []
		for w in OS.get_environment("BB_VIEWS").split(";"): views.append([w.get_slice(":", 0), w.get_slice(":", 1).split_floats(","), w.get_slice(":", 2).split_floats(",")])
		only = PackedStringArray(["all"])
	for v in views:
		var nm: String = v[0]
		if not (only.has("all") or only.has(nm) or only.has(nm.get_slice("_", 0))): continue
		var p := Vector3(v[1][0], v[1][1], v[1][2]); var q := Vector3(v[2][0], v[2][1], v[2][2])
		var kind := nm.get_slice("_", 0)
		if vehs.has(kind):
			p = vehs[kind].body.global_transform * p; q = vehs[kind].body.global_transform * q
		elif kind in ["ops", "ops2", "hall"]:
			var o := Vector3(world.bunker.BK.x, world.bunker.BK.fy, world.bunker.BK.z)
			p += o; q += o
		else:
			p.y += Core.height_at(p.x, p.z); q.y += Core.height_at(q.x, q.z)
		cam.global_position = p
		cam.look_at(q, Vector3.UP)
		world.bunker.under = kind in ["ops", "ops2", "hall"]
		world.bunker.show_rooms(p)
		world.update_grass(p, 99)
		await main._save("%s/%s.png" % [out, nm])
		var t1 := Time.get_ticks_usec()
		for k in 12: await main.get_tree().process_frame
		var ms := (Time.get_ticks_usec() - t1) / 12000.0
		var R := RenderingServer
		print("built %-10s draws %4d tris %7d  shadow draws %4d tris %7d  %.0f ms a frame" % [nm,
			R.viewport_get_render_info(rid, R.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, R.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			R.viewport_get_render_info(rid, R.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, R.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
			R.viewport_get_render_info(rid, R.VIEWPORT_RENDER_INFO_TYPE_SHADOW, R.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			R.viewport_get_render_info(rid, R.VIEWPORT_RENDER_INFO_TYPE_SHADOW, R.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME), ms])
	print("BUILT DONE")
	main.get_tree().quit()
