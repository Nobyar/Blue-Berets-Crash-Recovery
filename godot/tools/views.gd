extends SceneTree
## Landscape stills: a fixed set of viewpoints on a map (tools/views.json), rendered in one run, with the time each
## frame took and the picture's mean brightness (0-255). BB_NOSAVE=1: timings only; BB_LIVE=1: the clock runs while it is timed, as in play.
## BB_GUST=0..1: wind strength for the weather.
##   xvfb-run godot --rendering-driver opengl3 --path godot -s tools/views.gd -- <map> <outdir> [name,name...]
## BB_PRESET=low|medium|high|ultra picks the quality preset (default high).

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var map: String = a[0]
	var out: String = a[1]
	var only: PackedStringArray = a[2].split(",") if a.size() > 2 else PackedStringArray()
	DirAccess.make_dir_recursive_absolute(out)
	var C = root.get_node("Core")
	var G = root.get_node("G")
	var S = load("res://scripts/settings.gd")
	G.settings = S.defaults()
	G.settings.preset = OS.get_environment("BB_PRESET") if OS.get_environment("BB_PRESET") != "" else "high"
	var p: Dictionary = S.PRESETS[G.settings.preset]
	G.settings.shadows = p.shadows; G.settings.bloom = p.bloom; G.settings.dens = p.dens
	var main := Node3D.new(); root.add_child(main)
	var W = load("res://scripts/world.gd").new()
	main.add_child(W)
	G.world = W; G.root3d = W
	W.build(map)
	var fob = load("res://scripts/fob.gd").new(); W.add_child(fob); fob.build()
	var q: Dictionary = S.quality()
	root.msaa_3d = Viewport.MSAA_2X if int(q.msaa) == 2 else Viewport.MSAA_DISABLED
	root.scaling_3d_scale = p.scale
	RenderingServer.directional_shadow_atlas_set_size(int(q.satlas), true)
	RenderingServer.directional_soft_shadow_filter_set_quality(int(q.sfilter))
	W.sun.shadow_enabled = p.shadows
	W.env.glow_enabled = p.bloom
	W.apply_quality(q)
	W.set_density(float(p.dens))
	var cam := Camera3D.new(); cam.fov = 70; cam.far = 9000; W.add_child(cam); cam.current = true
	var V: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tools/views.json"))
	for v in V:
		if v.maps != "all" and not (map in v.maps): continue
		if only.size() and not (v.name in only): continue
		W.tod = float(v.tod); W.update_time(0.0); fob.tick(0.0, W.is_night())
		var x := float(v.x); var z := float(v.z)
		cam.position = Vector3(x, C.height_at(x, z) + float(v.h), z)
		cam.rotation = Vector3(deg_to_rad(float(v.pitch)), deg_to_rad(float(v.yaw)), 0)
		W.update_grass(cam.position, 99)
		if W.weather and OS.get_environment("BB_GUST") != "":   # the weather in a gust of this strength (0-1), a few seconds in
			W.weather.blow = float(OS.get_environment("BB_GUST"))
			for i in 60: W.weather.tick(1.0 / 30.0, Vector3.ONE, 0.0, 0.0, [])
			W.update_time(0.0)
		for i in 3: await RenderingServer.frame_post_draw
		var t0 := Time.get_ticks_usec()
		for i in 3:
			if OS.get_environment("BB_LIVE") != "": W.update_time(1.0 / 30.0)
			await RenderingServer.frame_post_draw
		var ms := (Time.get_ticks_usec() - t0) / 3000.0
		var im := root.get_texture().get_image()
		if OS.get_environment("BB_NOSAVE") == "": im.save_jpg("%s/%s_%s.jpg" % [out, map, v.name], 0.92)
		print("VIEW %-10s %-12s %7.1f ms  mean %.0f" % [map, v.name, ms, _mean(im)])
	quit()

func _mean(a: Image) -> float:
	a.convert(Image.FORMAT_L8)
	var p := a.get_data(); var s := 0
	for i in range(0, p.size(), 7): s += p[i]
	return float(s) / (p.size() / 7)
