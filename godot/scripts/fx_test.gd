class_name FxTest
## Stills of every visual effect, for before / after sheets: ./run.sh --fixed-fps 30 -- --fx <outdir> [parts] [map] [hour]
## parts: comma list of grenade, hits, crash, column, brush, dust, muzzle, tracer, pulse, screen (default all), and cost
## (frame times with each effect filling the view). Each part
## sets its effect off in the open desert and saves a few frames of its life as <part>_<milliseconds>.png. The frames in
## between run without drawing, so a part takes seconds, not minutes, on a software renderer.

static func run(main: Node, a: Array) -> void:
	var out: String = a[1] if a.size() > 1 else "/tmp/fx"
	DirAccess.make_dir_recursive_absolute(out)
	var parts: Array = Array(str(a[2]).split(",")) if a.size() > 2 and a[2] != "all" else ["grenade", "hits", "crash", "column", "brush", "dust", "muzzle", "tracer", "pulse", "screen"]
	main.map_sel = a[3] if a.size() > 3 else "desert"; main.sp_sel = "reptilian"
	await main._start_game()
	main.playing = false
	G.god = true
	var W: Node3D = G.world
	W.tod = float(a[4]) if a.size() > 4 else 15.0
	W.update_time(0.0)
	G.craft.visible = false; G.craft.set_process(false)
	var F: Vector3 = Core.LM.fob
	for tm in G.team: tm.pos = Vector3(F.x - 200, 0, F.z - 200)
	var P = G.player; var M = G.mission
	var o := Vector3(F.x + 150, 0, F.z + 380); o.y = Core.height_at(o.x, o.z)
	P.spawn_at(o, 0.0)
	W.update_grass(o, 99)
	G.hud.visible = false
	var cam := Camera3D.new(); cam.far = 5000; main.add_child(cam)
	var at := func(dist: float, h: float, fov := 60.0) -> Vector3:
		var p := o + Vector3(0, 0, -dist); p.y = Core.height_at(p.x, p.z)
		cam.fov = fov; cam.current = true
		cam.look_at_from_position(o + Vector3(0, 1.7, 0), p + Vector3(0, h, 0), Vector3.UP)
		return p
	for part: String in parts:
		seed(7)
		match part:
			"grenade":
				var p: Vector3 = at.call(16.0, 2.5)
				M.explosion(p + Vector3(0, 0.3, 0), 0.7, false)
				await _film(main, out, part, [66, 200, 500, 1200, 3000])
			"hits":
				var p: Vector3 = at.call(3.2, 0.5, 50.0)
				M.impact_fx(p + Vector3(-0.8, 0.05, 0), Vector3.UP)
				M.impact_fx(p + Vector3(0.1, 0.9, 0), Vector3(0, 0, 1), M.blood("grey"), "flesh")
				M.impact_fx(p + Vector3(1.0, 0.9, 0), Vector3(0, 0.3, 1), Color.WHITE, "hull")
				await _film(main, out, part, [66, 200, 433])
			"crash":
				var p: Vector3 = at.call(190.0, 24.0)
				var n := CrashImpact.spawn(W, p, Vector3(1, 0, 0), 21.0, 1.0, "reptilian")
				await _film(main, out, part, [100, 400, 1200, 3500, 8000])
				n.queue_free()
			"column":
				var p: Vector3 = at.call(120.0, 30.0)
				var c = G.craft
				var was: Vector3 = c.global_position
				c.visible = true; c.global_position = p
				var e = c._emitter("smoke"); var f = c._emitter("fire")
				for ch in c.get_children(): if ch is Node3D and not (ch is CPUParticles3D): ch.visible = false
				e.emitting = true; f.emitting = true
				await _film(main, out, part, [12000])
				e.queue_free(); f.queue_free(); c.global_position = was; c.visible = false
			"brush":
				var p: Vector3 = at.call(14.0, 2.0)
				var pts: Array[Vector3] = []; var hw := PackedFloat32Array()
				for i in 30: pts.append(p + Vector3(i * 4.0 - 60.0, 0, -4.0)); hw.append(4.0)
				var b := BrushFires.spawn(W, pts, hw, p + Vector3(80, 0, -60), 21.0)
				await _film(main, out, part, [7000, 14000])
				b.queue_free()
			"dust":
				var p: Vector3 = at.call(22.0, 3.0)
				CrashImpact.dust_burst(W, p, 24, 3.0, 10.0, 5.0, 5.0)
				await _film(main, out, part, [200, 1000, 2500])
			"muzzle":
				P.cam.current = true
				for i in [0, 1]:
					P.select(i); await main._step(45)
					P.ammo[i] = 30; P._fire(P.wdef())
					await main._save("%s/muzzle_%d.png" % [out, i])
					await main._step(20)
				P.muzzle_flash.visible = false
			"tracer":
				var p: Vector3 = at.call(30.0, 4.5)
				for i in 5:
					M.tracer(p + Vector3(-14, 2.0 + i * 1.5, i * 4.0), p + Vector3(40, 2.5 + i * 1.6, i * 4.0), Color(1.0, 0.75, 0.4) if i % 2 == 0 else Color(1.0, 0.42, 0.22))
				M._fx(0.012 + 0.008)
				await main._save(out + "/tracer_020.png")
				M._fx(1.0)
			"cost":
				# frame time with the view full of each effect against the same view without it (plants off: their cost swamps it)
				W.plants.visible = false; for v in G.vehicles: v.visible = false
				at.call(60.0, 14.0)
				print("cost %-14s %6.1f ms" % ["nothing", await _ms(main)])
				var p: Vector3 = at.call(60.0, 14.0)
				var n := CrashImpact.spawn(W, p, Vector3(1, 0, 0), 21.0, 1.0, "reptilian")
				for ms: int in [400, 1500, 4000]:
					await _run_to(main, n, ms / 1000.0)
					print("cost %-14s %6.1f ms" % ["crash +%d ms" % ms, await _ms(main)])
				n.free()
				p = at.call(9.0, 1.5)
				M.explosion(p, 0.7, false)
				await _run_to(main, null, 0.6)
				print("cost %-14s %6.1f ms" % ["grenade 9 m", await _ms(main)])
			"burst":
				# a second of hits from the .50 at 9 m, two a frame: ms of script per hit, nodes made, and the frame time
				W.plants.visible = false; for v in G.vehicles: v.visible = false
				var p: Vector3 = at.call(9.0, 1.0)
				print("burst nothing %6.1f ms a frame" % await _ms(main))
				var n0 := W.get_child_count(); var us := 0
				for i in 20:
					var u := Time.get_ticks_usec()
					M.impact_fx(p + Vector3(randf_range(-2, 2), 0.05, 0), Vector3.UP)
					us += Time.get_ticks_usec() - u
					if i % 2 == 1: await main.get_tree().process_frame
				print("burst %d nodes made, %.2f ms a hit" % [W.get_child_count() - n0, us / 20000.0])
				print("burst 20 hits %6.1f ms a frame" % await _ms(main))
			"pulse":
				at.call(60.0, 14.0)
				M.pulse_cd = 0.0
				var tr = null
				for v in M.parked: if v.kind == "pulse": tr = v
				if tr:
					cam.look_at_from_position(tr.pos + Vector3(40, 12, 40), tr.pos + Vector3(0, 8, 0), Vector3.UP)
					M.pulse(true)
					await _film(main, out, part, [66, 200, 600])
			"screen":
				G.hud.visible = true
				P.spawn_at(o, 0.0); P.cam.current = true; P._place_cam(1.0, 0.0)
				var mat: ShaderMaterial = G.hud.ov_mat
				G.hud.set_process(false); G.hud.overlay.visible = true
				W.update_grass(P.pos, 99)
				print("screen plain       %6.1f ms a frame" % await _ms(main))
				mat.set_shader_parameter("hurt", 0.8); await main._save(out + "/screen_hurt.png")
				mat.set_shader_parameter("hurt", 0.0); mat.set_shader_parameter("ring", 0.8); mat.set_shader_parameter("beat", 0.5)
				await main._save(out + "/screen_ring.png")
				print("screen shellshock  %6.1f ms a frame" % await _ms(main))
				mat.set_shader_parameter("ring", 0.0); mat.set_shader_parameter("beat", 0.0); mat.set_shader_parameter("nv", 1.0)
				W.tod = 23.0; W.update_time(0.0)
				await main._save(out + "/screen_nv.png")
				print("screen night vision %5.1f ms a frame" % await _ms(main))
				mat.set_shader_parameter("nv", 0.0); G.hud.overlay.visible = false; G.hud.visible = false
				W.tod = float(a[4]) if a.size() > 4 else 15.0; W.update_time(0.0)
	print("FX DONE")
	main.get_tree().quit()

## Run on to each time (ms after the effect went off), saving a still there. Needs --fixed-fps 30.
static func _film(main: Node, out: String, part: String, times: Array) -> void:
	var t := 0.0
	for ms: int in times:
		RenderingServer.render_loop_enabled = false
		while t < ms / 1000.0 - 0.12:   # the save itself draws three frames
			await main.get_tree().process_frame
			t += 1.0 / 30.0; G.mission._fx(1.0 / 30.0)
		RenderingServer.render_loop_enabled = true
		await main._save("%s/%s_%05d.png" % [out, part, ms])
		t += 0.1; G.mission._fx(0.1)
	G.mission._fx(30.0)

## Milliseconds a frame, the effect held still while it is measured.
static func _ms(main: Node) -> float:
	main.get_tree().paused = true
	for i in 2: await RenderingServer.frame_post_draw
	var t0 := Time.get_ticks_usec()
	for i in 20: await RenderingServer.frame_post_draw
	main.get_tree().paused = false
	return (Time.get_ticks_usec() - t0) / 20000.0

static func _run_to(main: Node, n: CrashImpact, secs: float) -> void:
	RenderingServer.render_loop_enabled = false
	var t := 0.0
	while (n.t if n else t) < secs:
		await main.get_tree().process_frame
		t += 1.0 / 30.0
	RenderingServer.render_loop_enabled = true
