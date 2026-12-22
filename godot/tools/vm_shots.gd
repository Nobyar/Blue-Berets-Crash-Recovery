extends SceneTree
## Studio stills of the first-person weapons, as the player holds them, under the desert's own daylight: hip and aimed,
## one PNG per weapon and pose, with the triangle and draw-call count of each. Runs in a few seconds (no map is built).
##   xvfb-run -a godot --rendering-driver opengl3 --path godot -s tools/vm_shots.gd -- <outdir> [ids,comma] [night] [zoom fov]
const IDS := ["carbine", "dmr", "pistol", "knife", "emitter", "designator", "rad"]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var out: String = a[0] if a.size() > 0 else "/tmp/vm"
	var ids: Array = Array(a[1].split(",")) if a.size() > 1 and a[1] != "all" else IDS
	var night: bool = a.size() > 2 and a[2] == "night"
	DirAccess.make_dir_recursive_absolute(out)
	var VM: GDScript = load("res://scripts/viewmodel.gd")
	var W: GDScript = load("res://scripts/world.gd")
	var w: Node3D = W.new()
	root.add_child(w)
	w._build_env()
	w.tod = 23.0 if night else 10.0
	w.update_time(0.0)
	var cam := Camera3D.new(); cam.fov = float(a[3]) if a.size() > 3 else 75.0; cam.near = 0.03; root.add_child(cam)
	cam.rotation = Vector3(float(a[4]) if a.size() > 4 else -0.05, 0.6, 0)
	cam.current = true
	root.msaa_3d = Viewport.MSAA_2X
	var vr := Node3D.new(); vr.scale = Vector3.ONE * 0.74; cam.add_child(vr)
	var fill := OmniLight3D.new()
	fill.light_cull_mask = 2; fill.omni_range = 1.4; fill.light_energy = 0.04; fill.light_color = Color(1.0, 0.95, 0.9)
	cam.add_child(fill); fill.position = Vector3(0.35, 0.25, 0.1)
	for id in ids:
		var g: Node3D = VM.build(id)
		vr.add_child(g)
		var tris := 0; var draws := 0
		for m in g.find_children("*", "MeshInstance3D", true, false):
			if m.mesh == null: continue
			for s in m.mesh.get_surface_count():
				draws += 1
				var ix: int = m.mesh.surface_get_array_index_len(s)
				tris += (ix if ix > 0 else m.mesh.surface_get_array_len(s)) / 3
		print("VM %s: %d triangles, %d draw calls" % [id, tris, draws])
		for ads in [false, true]:
			g.position = g.get_meta("ads") if ads else Vector3(0.2, -0.2, -0.42)
			for r in VM.parts(g, "rear"): r.visible = not ads
			for i in 4: await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s_%s.png" % [out, id, "ads" if ads else "hip"])
		g.queue_free()
	quit()
