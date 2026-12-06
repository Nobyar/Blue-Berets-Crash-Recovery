extends Node
## Entry point: menu (live 3D backdrop of the chosen site), typed briefing, the game loop, pause, and test modes.
##   -- --check                         compile every script
##   -- --shot <map> <x> <z> <yaw> <pitch> <h> <tod> <out.png> [species]   one still
##   -- --scene <map> <species> <outdir>  scripted run: summon, bring-down, crash, breach, fight, extract; stills + timeline
##   -- --combat                        combat-rule test (nothing from the craft hurts anyone before it crashes)

const INTRO := [
	["This briefing does not exist.", 3.3],
	["Since nineteen forty-seven, craft of non-human origin have entered our airspace at will. For most of that time, all we could do was watch.", 10.0],
	["That changed when we learned to bring them down. Directed energy against the hull. Pulse arrays. And the psionic assets, who see them long before any radar does.", 11.1],
	["Every craft we have recovered came down because we put it there. Roswell was the first. It was not the last.", 8.1],
	["You are Blue Berets. Your job is simple. Bring it down. Secure the site. Breach the hull. Recover what matters. Leave nothing behind.", 10.7],
	["Nothing you see tonight leaves this room. Mount up.", 4.5],
]

var world: Node3D
var hud: Control
var layer: CanvasLayer
var menu: Control
var brief: Control
var brief_label: Label
var brief_i := -1
var brief_t := 0.0
var brief_dur := 0.0
var map_sel := "desert"
var sp_sel := "grey"
var menu_cam: Camera3D
var menu_t := 0.0
var playing := false
var paused := false

func _ready() -> void:
	G.root3d = null
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and args[0] == "--check":
		var bad := 0
		for f in DirAccess.get_files_at("res://scripts"):
			if f.ends_with(".gd"):
				var sc = load("res://scripts/" + f)
				if sc == null or not sc.can_instantiate(): bad += 1; print("BAD ", f)
		print("check done, bad=", bad)
		get_tree().quit(bad)
		return
	layer = CanvasLayer.new()
	add_child(layer)
	if args.size() > 0 and args[0] == "--shot": await _shot(args); return
	if args.size() > 0 and args[0] == "--scene": await _scene(args); return
	if args.size() > 0 and args[0] == "--combat": await _combat(); return
	_build_menu()
	_load_world(map_sel)

# ---------------------------------------------------------------- world
func _load_world(id: String) -> void:
	if world: world.queue_free(); await get_tree().process_frame
	G.aliens.clear(); G.team.clear(); G.vehicles.clear(); G.wreck = {}; G.craft = null; G.player = null; G.mission = null
	world = load("res://scripts/world.gd").new()
	add_child(world)
	G.world = world
	G.root3d = world
	world.build(id)
	var fob = load("res://scripts/fob.gd").new()
	world.add_child(fob)
	fob.build()
	world.set_meta("menu_fob", fob)
	menu_cam = Camera3D.new()
	menu_cam.far = 9000
	world.add_child(menu_cam)
	menu_cam.current = true

func _start_game() -> void:
	G.phase = "loading"
	if world: world.queue_free(); await get_tree().process_frame
	G.aliens.clear(); G.team.clear(); G.vehicles.clear(); G.wreck = {}
	world = load("res://scripts/world.gd").new()
	add_child(world)
	G.world = world
	G.root3d = world
	world.build(map_sel)
	var m = load("res://scripts/mission.gd").new()
	add_child(m)
	m.start(world, sp_sel)
	hud = load("res://scripts/hud.gd").new()
	layer.add_child(hud)
	playing = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# ---------------------------------------------------------------- menu
func _btn(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 36)
	b.add_theme_font_size_override("font_size", 15)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _build_menu() -> void:
	G.phase = "menu"
	menu = Control.new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(menu)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.35)
	shade.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	shade.custom_minimum_size = Vector2(460, 0)
	shade.size = Vector2(460, 2000)
	menu.add_child(shade)
	var v := VBoxContainer.new()
	v.position = Vector2(40, 40)
	v.custom_minimum_size = Vector2(380, 0)
	v.add_theme_constant_override("separation", 8)
	menu.add_child(v)
	var t := Label.new(); t.text = "BLUE BERETS"; t.add_theme_font_size_override("font_size", 44); t.add_theme_color_override("font_color", Color(0.85, 0.92, 1.0)); v.add_child(t)
	var t2 := Label.new(); t2.text = "CRASH RECOVERY"; t2.add_theme_font_size_override("font_size", 20); t2.add_theme_color_override("font_color", Color(0.27, 0.96, 0.6)); v.add_child(t2)
	var sp := Control.new(); sp.custom_minimum_size = Vector2(0, 16); v.add_child(sp)
	var l1 := Label.new(); l1.text = "SITE"; l1.add_theme_color_override("font_color", Color(0.6, 0.65, 0.7)); v.add_child(l1)
	var info := Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(380, 60)
	info.add_theme_font_size_override("font_size", 13)
	for id in Core.MAPS:
		var mid: String = id
		_btn(v, Core.MAPS[id].name, func():
			map_sel = mid
			info.text = "%s · %s\n%s" % [Core.MAPS[mid].site, Core.MAPS[mid].cond, Core.MAPS[mid].blurb]
			_load_world(mid))
	info.text = "%s · %s\n%s" % [Core.MAPS[map_sel].site, Core.MAPS[map_sel].cond, Core.MAPS[map_sel].blurb]
	v.add_child(info)
	var l2 := Label.new(); l2.text = "CONTACT"; l2.add_theme_color_override("font_color", Color(0.6, 0.65, 0.7)); v.add_child(l2)
	var h := HBoxContainer.new(); v.add_child(h)
	var sl := Label.new(); sl.add_theme_font_size_override("font_size", 13)
	for id in Core.SPECIES:
		var sid: String = id
		var b := _btn(h, Core.SPECIES[id].name, func(): sp_sel = sid; sl.text = "Expect: " + Core.SPECIES[sid].craft)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.text = "Expect: " + Core.SPECIES[sp_sel].craft
	v.add_child(sl)
	var sp2 := Control.new(); sp2.custom_minimum_size = Vector2(0, 12); v.add_child(sp2)
	var go := _btn(v, "DEPLOY", _brief_start)
	go.custom_minimum_size = Vector2(0, 50)
	go.add_theme_font_size_override("font_size", 20)
	var help := Label.new()
	help.add_theme_font_size_override("font_size", 12)
	help.add_theme_color_override("font_color", Color(0.7, 0.72, 0.75))
	help.text = "WASD move · Shift sprint · Space jump · C/Z crouch/prone · Q/E lean\nLMB fire · RMB aim · R reload · 1-5 weapons (5 = DEW-7 emitter)\nF interact / drive · X psionic assets · N night vision · L light · Esc pause"
	v.add_child(help)

func _brief_start() -> void:
	menu.visible = false
	brief = ColorRect.new()
	(brief as ColorRect).color = Color(0.012, 0.02, 0.04)
	brief.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(brief)
	brief_label = Label.new()
	brief_label.set_anchors_preset(Control.PRESET_CENTER)
	brief_label.custom_minimum_size = Vector2(760, 300)
	brief_label.position = Vector2(-380, -150)
	brief_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	brief_label.add_theme_font_size_override("font_size", 22)
	brief_label.add_theme_color_override("font_color", Color(0.93, 0.9, 0.84))
	brief.add_child(brief_label)
	var skip := Label.new(); skip.text = "Enter: skip briefing"; skip.position = Vector2(24, 20)
	skip.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5)); brief.add_child(skip)
	brief_i = -1
	_brief_next()

func _brief_next() -> void:
	brief_i += 1
	if brief_i >= INTRO.size():
		_brief_end(); return
	var line: String = INTRO[brief_i][0]
	brief_t = 0.0
	var d := G.play_brief(line)
	brief_dur = (d + 0.9) if d > 0 else INTRO[brief_i][1]
	brief_label.text = ""

func _brief_end() -> void:
	if brief: brief.queue_free(); brief = null
	G.clear_radio()
	G._voice.stop()
	_start_game()

# ---------------------------------------------------------------- loop
func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	if brief:
		brief_t += dt
		var line: String = INTRO[brief_i][0]
		brief_label.text = line.substr(0, int(brief_t * 38.0))
		if brief_t > brief_dur: _brief_next()
		return
	if G.phase == "menu" and menu_cam and world:
		menu_t += dt
		var fob = world.get_meta("menu_fob")
		var a := menu_t * 0.025 + 3.6
		var c: Vector3 = fob.center - fob.fwd * 22.0
		c.y = Core.height_at(c.x, c.z)
		var p := c + Vector3(cos(a) * 62, 0, sin(a) * 62)
		p.y = Core.height_at(p.x, p.z) + 11
		menu_cam.global_position = p
		var side := (c - p).cross(Vector3.UP).normalized()
		menu_cam.look_at(c + Vector3(0, 3, 0) + side * 22.0, Vector3.UP)
		world.update_time(dt)
		world.update_grass(p)
		fob.tick(dt, world.is_night())
		return
	if not playing or paused: return
	G.t += dt
	world.update_time(dt)
	G.player.tick(dt)
	G.mission.tick(dt)

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if brief and (e.physical_keycode == KEY_ENTER or e.physical_keycode == KEY_ESCAPE or e.physical_keycode == KEY_SPACE):
			_brief_end(); return
		if not playing: return
		if G.phase == "done" and e.physical_keycode == KEY_ENTER:
			get_tree().reload_current_scene(); G.phase = "menu"; G.clear_radio(); return
		if e.physical_keycode == KEY_ESCAPE or e.physical_keycode == KEY_P:
			paused = not paused
			if paused:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				hud.show_panel("[center][font_size=24]PAUSED[/font_size][/center]\n\nWASD move · Shift sprint · Space jump · C crouch · Z prone · Q/E lean\nLMB fire · RMB aim · R reload · 1 carbine · 2 marksman · 3 sidearm · 4 knife · 5 DEW-7 · 6 designator · 7 RAD-7 · G frag · B flashbang\nF interact / drive / breach / tag / restrain · X psionic assets\nN night vision · L flashlight · F1 debug (god mode + combat-rule test)\n\n[center]Esc to resume[/center]")
			else:
				hud.hide_panel(); Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if e.physical_keycode == KEY_F1:
			G.god = not G.god
			var r: Array = G.mission.combat_rule_test()
			hud.debug_txt = "god mode %s · combat rule %d/%d %s" % ["ON" if G.god else "off", r[0], r[1], " ".join(r[2])]

# ---------------------------------------------------------------- tests
func _shot(a: Array) -> void:
	world = load("res://scripts/world.gd").new()
	add_child(world)
	G.world = world; G.root3d = world
	var t0 := Time.get_ticks_msec()
	world.build(a[1])
	var fob = load("res://scripts/fob.gd").new()
	world.add_child(fob); fob.build()
	print("build ms ", Time.get_ticks_msec() - t0)
	world.tod = float(a[7]); world.update_time(0.0)
	fob.tick(0.0, world.is_night())
	var cam := Camera3D.new(); cam.fov = 70; cam.far = 9000; add_child(cam)
	var x := float(a[2]); var z := float(a[3])
	cam.position = Vector3(x, Core.height_at(x, z) + float(a[6]), z)
	cam.rotation = Vector3(deg_to_rad(float(a[5])), deg_to_rad(float(a[4])), 0)
	cam.current = true
	world.update_grass(cam.position, 99)
	if a.size() > 9:  # optional weapon model at the hip (or aimed with a 10th arg "ads"), as in play
		var vr := Node3D.new(); vr.scale = Vector3.ONE * 0.74; cam.add_child(vr)
		var g := Viewmodel.build(a[9]); vr.add_child(g)
		var ad: Vector3 = g.get_meta("ads")
		g.position = ad if a.size() > 10 and a[10] == "ads" else Vector3(0.2, -0.2, -0.42)
		cam.near = 0.03
	await _save(a[8])
	get_tree().quit()

func _save(path: String) -> void:
	for i in 3: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)

func _step(n: int, dt: float = 1.0 / 30.0) -> void:
	for i in n:
		G.t += dt
		world.update_time(dt)
		G.player.tick(dt)
		G.mission.tick(dt)
		if i % 15 == 0: await get_tree().process_frame

## Scripted run for screenshots and a headless sanity check of the whole loop.
func _scene(a: Array) -> void:
	map_sel = a[1]; sp_sel = a[2]
	var out: String = a[3]
	DirAccess.make_dir_recursive_absolute(out)
	await _start_game()
	G.god = true
	var P = G.player
	var M = G.mission
	print("t=%.1f phase=%s player=%s" % [G.t, G.phase, P.pos])
	P.pitch = -0.05
	await _step(10)
	await _save(out + "/01_bunker.png")
	# walk out of the bunker: up the stairs, open the blast door, out onto the surface
	var B = G.world.bunker
	if B and not B.BK.is_empty():
		var bx: float = B.BK.x
		var bz: float = B.BK.z
		var goal := Vector3(bx, 0, bz + float(B.BK.s1) - 0.6)
		var ks := 0
		P.held[KEY_W] = true
		while ks < 900 and Vector2(P.pos.x - goal.x, P.pos.z - goal.z).length() > 0.8:
			var tgt_ := goal
			if P.pos.z - bz < float(B.BK.hc) - 1.0: tgt_ = Vector3(bx, 0, bz + float(B.BK.hc))  # through the hall to the stair foot first
			P.yaw = Core.yaw_to(tgt_.x - P.pos.x, tgt_.z - P.pos.z)
			await _step(1); ks += 1
			if ks == 150: await _save(out + "/01b_stairs.png")
		P.held[KEY_W] = false
		print("t=%.1f stairs: reached=%s steps=%d pos=%s under=%s can_open=%s" % [G.t, Vector2(P.pos.x - goal.x, P.pos.z - goal.z).length() <= 0.8, ks, P.pos, B.under, B.can_open(P.pos)])
		M.interact()
		await _step(int(2.2 * 30))
		P.held[KEY_W] = true
		for i in 90:
			P.yaw = Core.yaw_to(0, 1)
			await _step(1)
		P.held[KEY_W] = false
		print("t=%.1f out: pos=%s under=%s door_open=%s ground=%.2f terrain=%.2f" % [G.t, P.pos, B.under, B.door_open, P.pos.y, Core.height_at(P.pos.x, P.pos.z)])
		P.yaw = Core.yaw_to(0, -1); P.pitch = -0.1
		await _step(5)
		await _save(out + "/01c_headhouse.png")
	# Antarctic: ride a snowmobile for a few seconds
	var sl_: Array = M.parked.filter(func(v): return v.kind == "sled")
	if sl_.size() > 0:
		var sv = sl_[0]
		P.spawn_at(sv.driver_door(), sv.yaw)
		M.interact()
		print("sled: in=%s" % [P.veh == sv])
		P.held[KEY_W] = true; P.held[KEY_A] = true
		await _step(int(4 * 30))
		await _save(out + "/01d_sled.png")
		P.held[KEY_A] = false
		await _step(int(2 * 30))
		P.held[KEY_W] = false
		print("sled: speed=%.1f m/s moved=%.0f m" % [sv.speed, Vector2(sv.pos.x - Core.LM.fob.x - 19, sv.pos.z - Core.LM.fob.z - 21).length()])
		sv.exit_vehicle()
		print("sled: out=%s" % [P.veh == null])
	P.pitch = -0.05
	await _save(out + "/01_fob.png")
	# walk out to the team at the dish
	P.yaw = Core.yaw_to(M.fob.dish_spot.x - P.pos.x, M.fob.dish_spot.z - P.pos.z)
	await _step(30)
	await _save(out + "/02_team.png")
	# summoning
	await _step(int(16 * 30))
	print("t=%.1f phase=%s craft summon=%.1f visible=%s" % [G.t, G.phase, G.craft.summon, G.craft.visible])
	var c = G.craft
	P.yaw = Core.yaw_to(c.pos.x - P.pos.x, c.pos.z - P.pos.z)
	P.pitch = atan2(c.pos.y - P.pos.y - 1.6, Vector2(c.pos.x - P.pos.x, c.pos.z - P.pos.z).length())
	P.select(4)
	await _step(12)
	await _save(out + "/03_contact.png")
	# paint it with the LD-3 designator until the off-map array fires (3 s paint + 2.4 s)
	P.select(5)
	await _step(20)
	var dis0: float = c.dis
	var kd := 0
	while c.state == "flying" and kd < 300 and P.des_cool <= 0:
		P._lmb = true; P._rmb = true
		P.yaw = Core.yaw_to(c.pos.x - P.pos.x, c.pos.z - P.pos.z)
		P.pitch = atan2(c.pos.y - P.pos.y - 1.6, Vector2(c.pos.x - P.pos.x, c.pos.z - P.pos.z).length())
		await _step(1); kd += 1
		if kd == 45: await _save(out + "/03b_designator.png")
	P._lmb = false; P._rmb = false
	await _step(int(2.6 * 30))
	print("t=%.1f designator: cooldown=%.0f dis %.0f -> %.0f" % [G.t, P.des_cool, dis0, c.dis])
	P.select(4)
	await _step(12)
	# hold the DEW-7 on it (aim assist: track the craft)
	var k := 0
	while c.state == "flying" and k < 2400:
		P._lmb = true
		P.yaw = Core.yaw_to(c.pos.x - P.pos.x, c.pos.z - P.pos.z)
		P.pitch = atan2(c.pos.y - P.pos.y - 1.6, Vector2(c.pos.x - P.pos.x, c.pos.z - P.pos.z).length())
		await _step(1)
		k += 1
		if k == 60: await _save(out + "/04_beam.png")
	P._lmb = false
	print("t=%.1f craft state=%s dis=%.0f moves=%d" % [G.t, c.state, c.dis, c.moves])
	await _step(20)
	await _save(out + "/05_falling.png")
	k = 0
	while c.state != "wrecked" and k < 1800:
		await _step(1); k += 1
	print("t=%.1f craft state=%s crashed=%s wreck=%s dist from FOB=%.0f" % [G.t, c.state, c.crashed, c.pos, Vector2(c.pos.x - Core.LM.fob.x, c.pos.z - Core.LM.fob.z).length()])
	# go to the wreck (teleport near it, team follows)
	var wp: Vector3 = c.pos
	var dv := Vector2(P.pos.x - wp.x, P.pos.z - wp.z).normalized()
	var stand := Vector3(wp.x + dv.x * (c.R + 40), 0, wp.z + dv.y * (c.R + 40))
	P.spawn_at(stand, Core.yaw_to(wp.x - stand.x, wp.z - stand.z))
	for t_ in G.team:
		t_.pos = stand + Vector3(randf_range(-6, 6), 0, randf_range(-6, 6)); t_.pos.y = Core.height_at(t_.pos.x, t_.pos.z)
	P.pitch = -0.08
	await _step(int(8 * 30))
	await _save(out + "/06_wreck.png")
	# breach
	var hp: Vector3 = c.hatch_p
	var hs: Vector3 = hp + c.hatch_n * 3.0
	P.spawn_at(hs, Core.yaw_to(hp.x - hs.x, hp.z - hs.z))
	M.interact()
	print("t=%.1f charge=%.1f" % [G.t, M.charge_t])
	var back: Vector3 = hp + c.hatch_n * 20.0
	P.spawn_at(back, Core.yaw_to(hp.x - back.x, hp.z - back.z))
	P.pitch = atan2(hp.y - back.y - 1.6, 20.0)
	await _step(int(4.6 * 30))
	await _save(out + "/07_breach.png")
	await _step(int(2 * 30))
	print("t=%.1f hatch=%s aliens=%d live=%d" % [G.t, M.hatch_open, G.aliens.size(), M.live_aliens().size()])
	P.select(0)
	await _step(int(3 * 30))
	await _save(out + "/08_occupants.png")
	# a flashbang and a frag into the occupants
	var la: Array = M.live_aliens().filter(func(x): return not x.hidden and not x.inside)
	if la.size() > 0:
		var tg: Vector3 = la[0].pos
		var from: Vector3 = tg + (P.pos - tg).normalized() * 18.0
		P.spawn_at(from, Core.yaw_to(tg.x - from.x, tg.z - from.z))
		P.pitch = 0.12
		P._throw("flash")
		await _step(int(2.4 * 30))
		print("flashbang: stunned=%d" % M.live_aliens().filter(func(x): return x.stun > 0).size())
		var k0: int = G.stats.killed
		P._throw("frag")
		await _step(int(3.6 * 30))
		print("frag: killed %d, player hp %.0f" % [G.stats.killed - k0, P.hp])
	# clear the site: shoot each live occupant / restrain the pleading
	k = 0
	while M.live_aliens().size() > 0 and k < 900:
		for al in M.live_aliens():
			if al.hidden or al.inside: continue
			if al.beh == "plead":
				P.spawn_at(al.pos + Vector3(1.5, 0, 0), 0); M.interact()
			else:
				M.damage_char(al, 40, Vector3.FORWARD, "test")
		await _step(3); k += 1
	await _step(int(7 * 30))
	print("t=%.1f phase=%s killed=%d captured=%d" % [G.t, G.phase, G.stats.killed, G.stats.captured])
	if M.item:
		var ip: Vector3 = M.item.global_position
		# find it with the RAD-7 from 30 m off
		P.select(6)
		var rs: Vector3 = ip + Vector3(30, 0, 0)
		P.spawn_at(rs, Core.yaw_to(-30, 8))
		P.pitch = -0.1
		await _step(45)
		print("rad: v=%.2f tgt=%s td=%.0f dir=%.2f" % [P.radm.v, P.radm.tgt, P.radm.td, P.radm.dir])
		await _save(out + "/09a_rad.png")
		P.spawn_at(ip + Vector3(2.5, 0, 0), Core.yaw_to(-2.5, 0))
		P.pitch = -0.5
		await _step(5)
		await _save(out + "/09_tech.png")
		M.interact()
	print("t=%.1f phase=%s lz=%s" % [G.t, G.phase, M.lz])
	if M.lz != Vector3.INF:
		P.spawn_at(M.lz + Vector3(20, 0, 0), Core.yaw_to(-20, 0))
		await _step(30)
		await _save(out + "/10_lz.png")
		P.spawn_at(M.lz, 0)
		await _step(10)
	print("t=%.1f phase=%s finished=%s" % [G.t, G.phase, M.finished])
	print("SCENE DONE ", "PASS" if M.finished else "FAIL")
	get_tree().quit()

func _combat() -> void:
	map_sel = "desert"
	await _start_game()
	var r: Array = G.mission.combat_rule_test()
	print("COMBAT RULE %d/%d %s" % [r[0], r[1], r[2]])
	get_tree().quit(0 if r[0] == r[1] else 1)
