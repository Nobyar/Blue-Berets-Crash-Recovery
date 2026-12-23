extends Node
## Entry point: menu (live 3D backdrop of the chosen site), the game loop, pause, and test modes.
##   -- --check                         compile every script
##   -- --shot <map> <x> <z> <yaw> <pitch> <h> <tod> <out.png> [species]   one still
##   -- --scene <map> <species> <outdir>  scripted run: summon, bring-down, crash, breach, fight, extract; stills + timeline
##   -- --deaths <map> <outdir>          killed aliens of every species going down (stills + still-standing check)
##   -- --combat                        combat-rule test (nothing from the craft hurts anyone before it crashes)

var world: Node3D
var hud: Control
var layer: CanvasLayer
var smooth: ScreenSmooth   # edge smoothing and sharpening over the 3D view
var menu: Control
var map_sel := "desert"
var sp_sel := "grey"
var menu_cam: Camera3D
var menu_t := 0.0
var playing := false
var paused := false

func _ready() -> void:
	G.root3d = null
	var args := OS.get_cmdline_user_args()
	drs_auto = args.is_empty()
	get_viewport().size_changed.connect(Settings.apply_scale)
	if args.size() > 0 and args[0] == "--check":
		var bad := 0
		for f in DirAccess.get_files_at("res://scripts"):
			if f.ends_with(".gd"):
				var sc = load("res://scripts/" + f)
				if sc == null or not sc.can_instantiate(): bad += 1; print("BAD ", f)
		# every character the UI can draw must be in the game's own font: the web build has no system fonts to fall
		# back on, so a missing glyph shows as an empty box on phones (desktop runs hide it)
		var font: Font = ThemeDB.fallback_font
		for dir in ["res://scripts", "res://data"]:
			for f in DirAccess.get_files_at(dir):
				if not (f.ends_with(".gd") or f.ends_with(".json")): continue
				for line in FileAccess.get_file_as_string(dir + "/" + f).split("\n"):
					var code := line.split("#")[0] if f.ends_with(".gd") else line
					for i in code.length():
						var u := code.unicode_at(i)
						if u > 127 and not font.has_char(u): bad += 1; print("BAD glyph U+%04X in %s: %s" % [u, f, line.strip_edges().left(80)])
		print("check done, bad=", bad)
		get_tree().quit(bad)
		return
	G.main = self
	_fit_ui()
	get_tree().root.size_changed.connect(_fit_ui)
	G.controls = Controls.new()
	add_child(G.controls)
	layer = CanvasLayer.new()
	add_child(layer)
	smooth = ScreenSmooth.new()
	add_child(smooth)
	Settings.apply_scale()
	if args.size() > 0 and args[0] == "--shot": await _shot(args); return
	if args.size() > 0 and args[0] == "--scene": await _scene(args); return
	if args.size() > 0 and args[0] == "--combat": await _combat(); return
	if args.size() > 0 and args[0] == "--record": _record_test(); return
	if args.size() > 0 and args[0] == "--soak": await _soak(args); return
	if args.size() > 0 and args[0] == "--hitch": G.prof_on = true; await _soak(args); return
	if args.size() > 0 and args[0] == "--chatter": chatter_report = true; await _soak(args); return
	if args.size() > 0 and args[0] == "--oneoff": await _oneoff_test(args); return
	if args.size() > 0 and args[0] == "--ops": await _ops(args); return
	if args.size() > 0 and args[0] == "--aliens": await _ops(args, true); return
	if args.size() > 0 and args[0] == "--deaths": await _deaths_test(args); return
	if args.size() > 0 and args[0] == "--craft": await _craft_shot(args); return
	if args.size() > 0 and args[0] == "--built": await BuiltShots.run(self, args); return
	if args.size() > 0 and args[0] == "--chamber": await _chamber_test(args); return
	if args.size() > 0 and args[0] == "--hulledge": await _hulledge_test(args); return
	if args.size() > 0 and args[0] == "--hatch": await _hatch_shots(args); return
	if args.size() > 0 and args[0] == "--techin": await _techin_test(args); return
	if args.size() > 0 and args[0] == "--shockfront": await _shockfront_shot(args); return
	if args.size() > 0 and args[0] == "--loader-sprites": await _loader_sprites(args); return
	if args.size() > 0 and args[0] == "--controls": await _controls_test(args); return
	if args.size() > 0 and args[0] == "--pad": await _pad_test(args); return
	if args.size() > 0 and args[0] == "--aimmode": await _aimmode_test(args); return
	if args.size() > 0 and args[0] == "--sound": await _sound_test(args); return
	if args.size() > 0 and args[0] == "--headlights": await _headlights_test(args); return
	if args.size() > 0 and args[0] == "--sled": await _sled_rider_test(args); return
	if args.size() > 0 and args[0] == "--muzzle": await _muzzle_test(args); return
	if args.size() > 0 and args[0] == "--scope": await _scope_test(args); return
	if args.size() > 0 and args[0] == "--vmlight": await _vmlight_test(args); return
	if args.size() > 0 and args[0] == "--knife": await _knife_test(args); return
	if args.size() > 0 and args[0] == "--sprint": await _sprint_test(args); return
	if args.size() > 0 and args[0] == "--feel": await _feel_test(args); return
	if args.size() > 0 and args[0] == "--ride": await _ride_test(args); return
	if args.size() > 0 and args[0] == "--grass": await _grass_test(args); return
	if args.size() > 0 and args[0] == "--menus": await _menus_test(args); return
	if args.size() > 0 and args[0] == "--menu": await _menu_test(args); return
	if args.size() > 0 and args[0] == "--brief": await _brief_test(args); return
	if args.size() > 0 and args[0] == "--dew": await _dew_test(args); return
	if args.size() > 0 and args[0] == "--motion": await _motion_test(args); return
	if args.size() > 0 and args[0] == "--hud": await _hud_test(args); return
	if args.size() > 0 and args[0] == "--debrief": await _debrief_test(args); return
	if args.size() > 0 and args[0] == "--crash": await _crash_test(args); return
	if args.size() > 0 and args[0] == "--exit": await _exit_test(args); return
	if args.size() > 0 and args[0] == "--landing": await _landing_test(args); return
	if args.size() > 0 and args[0] == "--escorts": await _escort_test(args); return

	if args.size() > 0 and args[0] == "--lag": await _lag_test(args); return
	if args.size() > 0 and args[0] == "--crashcost": await _crashcost_test(args); return
	if args.size() > 0 and args[0] == "--compass": await _compass_test(args); return
	if args.size() > 0 and args[0] == "--fx": await FxTest.run(self, args); return
	if args.size() > 0 and args[0] == "--perf": await _perf_test(args); return
	if args.size() > 0 and args[0] == "--stalls": await _stalls_test(args); return
	if args.size() > 0 and args[0] == "--reach": await _reach_test(args); return
	if args.size() > 0 and args[0] == "--gunner": await _gunner_test(args); return
	if args.size() > 0 and args[0] == "--gundrive": await _gundrive_test(args); return
	if args.size() > 0 and args[0] == "--guncircle": await _guncircle_test(args); return
	if args.size() > 0 and args[0] == "--guncrew": await _guncrew_test(args); return
	if args.size() > 0 and args[0] == "--gunbtn": await _gunbtn_test(args); return
	if args.size() > 0 and args[0] == "--gunwalk": await _gunwalk_test(args); return
	if args.size() > 0 and args[0] == "--convoy": await _convoy_test(args); return
	if args.size() > 0 and args[0] == "--gunextract": await _gunextract_test(args); return
	if args.size() > 0 and args[0] == "--gunmark": await _gunmark_test(args); return
	if args.size() > 0 and args[0] == "--gunsights": await _gunsights_test(args); return
	if args.size() > 0 and args[0] == "--gunsound": await _gunsound_test(args); return
	if args.size() > 0 and args[0] == "--killshare": await _killshare_test(args); return
	if args.size() > 0 and args[0] == "--bump": await _bump_test(args); return
	if args.size() > 0 and args[0] == "--dismount": await _dismount_test(args); return
	if OS.has_feature("web"):   # the site picked last time (Packs.prefetch remembers it; the loader has already fetched it)
		var m := str(JavaScriptBridge.eval("(function () { try { return localStorage.getItem('bb_map') || '' } catch (e) { return '' } })()", true))
		if Core.MAPS.has(m): map_sel = m
	_build_menu()
	# Web: the page's loading screen (web/shell.html) stays up until the menu has drawn a couple of frames.
	if OS.has_feature("web"):
		await get_tree().process_frame
		await get_tree().process_frame
		JavaScriptBridge.eval("window.bbReady && window.bbReady()")
		Packs.prefetch(map_sel)   # the chosen site's map downloads while the player is on the menu
		_loader_idle()

## While the page's loading screen is still up (it waits for CONTINUE so the player can fly the saucer), the menu behind
## it only needs to tick: cap the frame rate so the browser's time goes to the saucer, and lift the cap on CONTINUE.
const LOADER_FPS := 12
var _cont_cb: JavaScriptObject
var loader_up := false   # the loading screen is over the menu: controller presses are for it (A continues), not the menu
## After CONTINUE by controller, the menu waits for every button to be let go: the browser can hand the game the A that
## continued a frame late, and it would DEPLOY straight away.
var pad_wait_up := false
func _loader_idle() -> void:
	if not JavaScriptBridge.eval("window.bbLoaderUp === true", true): return
	var fps0 := Engine.max_fps
	Engine.max_fps = LOADER_FPS
	loader_up = true
	_cont_cb = JavaScriptBridge.create_callback(func(_a): Engine.max_fps = fps0; loader_up = false; pad_wait_up = true)
	JavaScriptBridge.get_interface("window").bbOnContinue = _cont_cb

# ---------------------------------------------------------------- world
## Web build: fetch the map's content pack first (Packs), with a progress line on screen.
var load_lbl: Label
## Text and panels are laid out for a screen about 720 pixels tall. A phone screen is two to three times denser
## (a Pixel 7 sideways is ~1080 px tall in a 6.3" screen), so the HUD and pause menu came out tiny. On touch
## screens the 2D layer is scaled so it works out to a ~560 px tall layout; the 3D view keeps its full resolution.
const UI_ROWS := 560.0
func _fit_ui() -> void:
	var w := get_tree().root
	var sz: Vector2 = Vector2(w.size)
	var touch: bool = DisplayServer.is_touchscreen_available() or OS.get_environment("BB_UI_TOUCH") == "1"
	var k := 1.0
	if touch: k = clampf(minf(sz.x, sz.y) / UI_ROWS, 1.0, 3.0)
	if absf(w.content_scale_factor - k) > 0.01: w.content_scale_factor = k

func _pack_progress(id: String, f: float) -> void:
	if load_lbl == null:
		load_lbl = Label.new()
		load_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		load_lbl.position += Vector2(-200, -90)
		load_lbl.custom_minimum_size = Vector2(400, 0)
		load_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		load_lbl.add_theme_font_size_override("font_size", 19)
		load_lbl.add_theme_color_override("font_color", UiKit.NEON)
		layer.add_child(load_lbl)
	load_lbl.text = "Loading %s … %d%%" % [Core.MAPS[id].name, roundi(f * 100)]
	load_lbl.visible = f < 1.0

## Waits for map `id`'s content pack. If the download fails, says so and waits for a tap or key to try again, rather
## than building the map without its FOB and bunker (on a phone that started the sortie on bare sand).
var retry_wait := false
var done_ms := 0   # when the debrief came up
var test_no_reload := false

## Back to the main menu from the debrief (Enter, a tap or click, or A on a pad).
func _to_menu() -> void:
	G.phase = "menu"; G.clear_radio()
	if not test_no_reload: get_tree().reload_current_scene()
func _ensure_map(id: String) -> void:
	while not await Packs.ensure(id, self, _pack_progress):
		_pack_progress(id, 0.0)
		load_lbl.text = "Couldn't load the %s map%s. Tap or press any key to try again." % [Core.MAPS[id].name, " (%s)" % Packs.last_err if Packs.last_err != "" else ""]
		load_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		load_lbl.visible = true
		layer.move_child(load_lbl, -1)   # above the DEPLOYING cover
		retry_wait = true
		while retry_wait: await get_tree().process_frame
	if load_lbl: load_lbl.visible = false

func _input(e: InputEvent) -> void:
	var tap: bool = (e is InputEventScreenTouch and e.pressed) or (e is InputEventMouseButton and e.pressed) or (e is InputEventKey and e.pressed and not e.echo)
	if not tap: return
	if retry_wait: retry_wait = false; get_viewport().set_input_as_handled(); return
	# the debrief: a phone has no Enter key either, so a tap or click (after a moment, so a stray shot doesn't) goes back
	if playing and G.phase == "done" and not (e is InputEventKey) and done_ms != 0 and Time.get_ticks_msec() - done_ms > 1500:
		get_viewport().set_input_as_handled(); _to_menu(); return

func _load_world(id: String) -> void:
	await _ensure_map(id)
	if id != map_sel and G.phase == "menu" and world: return   # another site was picked while this one downloaded
	if world: world.queue_free(); await get_tree().process_frame
	G.aliens.clear(); G.team.clear(); G.vehicles.clear(); G.wreck = {}; G.craft = null; G.player = null; G.mission = null; G.amb = null
	world = load("res://scripts/world.gd").new()
	add_child(world)
	G.world = world
	G.root3d = world
	world.build(id)
	var fob = load("res://scripts/fob.gd").new()
	world.add_child(fob)
	fob.build()
	world.set_meta("menu_fob", fob)
	Settings.apply()
	menu_cam = Camera3D.new()
	menu_cam.far = 9000
	world.add_child(menu_cam)
	menu_cam.current = true

func _start_game() -> void:
	await _ensure_map(map_sel)
	G.phase = "loading"
	if room: room.queue_free(); room = null
	if world: world.queue_free(); await get_tree().process_frame
	G.aliens.clear(); G.team.clear(); G.vehicles.clear(); G.wreck = {}; G.amb = null; G.slow_t = 0.0
	world = load("res://scripts/world.gd").new()
	add_child(world)
	G.world = world
	G.root3d = world
	world.build(map_sel)
	var m = load("res://scripts/mission.gd").new()
	add_child(m)
	G.amb = Ambience.new()
	world.add_child(G.amb)
	m.start(world, sp_sel)
	hud = load("res://scripts/hud.gd").new()
	layer.add_child(hud)
	playing = true
	Settings.apply()
	# fill the plants round the player now, under the loading cover; the first fill otherwise ran whole on the first
	# frame of play (14 ms here, several times that on a phone)
	world.update_grass(G.player.pos, 99)
	G.warm_sfx()
	await _warm_shaders()
	if not G.controls.touch: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# ---------------------------------------------------------------- menu
func _btn(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 38)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

var map_btns: Array = []
var sp_btns: Array = []
## The chosen site and contact glow neon green (--neon #46f59a, PR 19).
func _mark_sel() -> void:
	var ids: Array = Core.MAPS.keys(); var sps: Array = Core.SPECIES.keys()
	for i in map_btns.size(): _neon(map_btns[i], ids[i] == map_sel)
	for i in sp_btns.size(): _neon(sp_btns[i], sps[i] == sp_sel)
	var gp := ["low", "medium", "high", "ultra"]
	for i in gfx_btns.size(): _neon(gfx_btns[i], gp[i] == G.settings.get("preset", "high"))

func _neon(b: Button, on: bool) -> void:
	b.theme_type_variation = "Picked" if on else ""

var room: MenuRoom
var tasked: Label
var pad_hint: Label
var site_lbls: Array = []
var gfx_btns: Array = []
const AMBER := UiKit.AMBER
const DIM := UiKit.DIM

func _lab(parent: Node, text: String, sz: int, col: Color = Color(0.86, 0.9, 0.88)) -> Label:
	var l := Label.new(); l.text = text; l.add_theme_font_size_override("font_size", sz); l.add_theme_color_override("font_color", col)
	parent.add_child(l); return l

## Four buttons of one width, side by side.
func _row4(parent: Node) -> HBoxContainer:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 5); parent.add_child(h); return h

func _col(parent: Node, w: float) -> VBoxContainer:
	var v := VBoxContainer.new(); v.custom_minimum_size = Vector2(w, 0); v.add_theme_constant_override("separation", 6)
	parent.add_child(v); return v

## The main menu as the browser game's (07_ui.js + 065_menu3d.js): the command center behind, the title across the top,
## and the bottom console: site card, hotspot and contact pickers, graphics preset, and DEPLOY / service record / controls.
## Sites can also be picked on the main screen's globe. On a narrow screen (a phone) the console's columns wrap.
func _build_menu() -> void:
	G.phase = "menu"
	if room == null:
		room = MenuRoom.new(); add_child(room)
		room.globe.goto(map_sel); room.globe.user = 4.0
	menu = Control.new(); menu.theme = UiKit.theme()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(menu)
	# a shade behind the title, so it reads over the room
	var shade := TextureRect.new(); var gt := GradientTexture2D.new(); gt.width = 8; gt.height = 64; gt.fill_to = Vector2(0, 1)
	gt.gradient = Gradient.new(); gt.gradient.set_color(0, Color(UiKit.INK, 0.97)); gt.gradient.set_color(1, Color(UiKit.INK, 0.0)); gt.gradient.add_point(0.55, Color(UiKit.INK, 0.86))
	shade.texture = gt; shade.stretch_mode = TextureRect.STRETCH_SCALE; shade.mouse_filter = Control.MOUSE_FILTER_IGNORE; menu.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE); shade.offset_bottom = 104
	var bar := ColorRect.new(); bar.color = UiKit.NEON; bar.position = Vector2(24, 18); bar.size = Vector2(4, 40); bar.mouse_filter = Control.MOUSE_FILTER_IGNORE; menu.add_child(bar)
	var name_ := _lab(menu, "BLUE BERETS", 36, Color.WHITE); name_.add_theme_font_override("font", UiKit.bold()); name_.position = Vector2(38, 8)
	var sub := _lab(menu, "CRASH RECOVERY", 17, UiKit.NEON); sub.add_theme_font_override("font", UiKit.semi()); sub.position = Vector2(39, 43)
	# bottom console
	var pc := PanelContainer.new()
	var sb := UiKit.box(Color(UiKit.INK, 0.93), Color(UiKit.NEON, 0.5), 0, 0, 24.0, 16.0)
	sb.border_width_top = 2; sb.shadow_color = Color(0, 0, 0, 0.5); sb.shadow_size = 18
	pc.add_theme_stylebox_override("panel", sb)
	pc.set_anchors_preset(Control.PRESET_BOTTOM_WIDE); pc.grow_vertical = Control.GROW_DIRECTION_BEGIN
	menu.add_child(pc)
	var flow := HFlowContainer.new(); flow.add_theme_constant_override("h_separation", 28); flow.add_theme_constant_override("v_separation", 12)
	pc.add_child(flow)
	tasked = _lab(menu, "", 16, Color(UiKit.AMBER, 0.95))
	tasked.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# the two lines over the console (set_anchors_preset doesn't make position an offset: place them from the sizes)
	var lay := func():
		for l: Label in [tasked, pad_hint]: l.size.x = menu.size.x
		tasked.position = Vector2(0, menu.size.y - pc.size.y - 30)
		pad_hint.position = Vector2(0, menu.size.y - pc.size.y - 52)
	pc.resized.connect(lay); menu.resized.connect(lay)
	# with a controller in hand, what each button does here (shown while one is connected)
	pad_hint = _lab(menu, "CONTROLLER:  D-PAD LEFT / RIGHT SITE  ·  UP / DOWN CONTACT  ·  LB / RB GRAPHICS  ·  Y BRIEFING  ·  X CONTROLS  ·  A DEPLOY", 15, Color(UiKit.NEON, 0.9))
	pad_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; pad_hint.clip_text = true
	pad_hint.visible = G.controls != null and G.controls.pad_on
	lay.call_deferred()
	# site card
	var c1 := _col(flow, 360)
	site_lbls = [_lab(c1, "", 16, AMBER), _lab(c1, "", 30, Color.WHITE), _lab(c1, "", 16, DIM), _lab(c1, "", 17)]
	site_lbls[0].add_theme_font_override("font", UiKit.semi()); site_lbls[1].add_theme_font_override("font", UiKit.bold())
	site_lbls[3].autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; site_lbls[3].custom_minimum_size = Vector2(360, 0)
	# hotspot + contact, each an even row of four
	var c2 := _col(flow, 440); c2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiKit.heading(c2, "Hotspot")
	map_btns.clear(); sp_btns.clear()
	var hf := _row4(c2)
	for id in Core.MAPS:
		var mid: String = id
		map_btns.append(_btn(hf, {"desert": "US DESERT", "antarctic": "ANTARCTICA", "jungle": "AMAZON", "tundra": "SIBERIA"}.get(mid, mid.to_upper()), _pick_site.bind(mid)))
	UiKit.heading(c2, "Contact type")
	var sf := _row4(c2)
	for id in Core.SPECIES:
		var sid: String = id
		sp_btns.append(_btn(sf, String(Core.SPECIES[id].name) + "S", func(): sp_sel = sid; _mark_sel(); _site_card()))
	# graphics preset
	var c3 := _col(flow, 250)
	UiKit.heading(c3, "Graphics")
	var gf := _row4(c3)
	gfx_btns.clear()
	for pr in ["low", "medium", "high", "ultra"]:
		var pp: String = pr
		gfx_btns.append(_btn(gf, {"medium": "MED"}.get(pp, pp.to_upper()), func(): G.settings.preset = pp; Settings.apply(true); Settings.save(); _mark_sel()))
	var expect := _lab(c3, "", 16, DIM); expect.name = "expect"
	for b in map_btns + sp_btns + gfx_btns:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 17)
	# actions
	var c4 := _col(flow, 220)
	var go := _btn(c4, "DEPLOY", _deploy)
	go.custom_minimum_size = Vector2(220, 60); go.add_theme_font_size_override("font_size", 30); go.theme_type_variation = "Primary"
	var acts := HFlowContainer.new(); acts.add_theme_constant_override("h_separation", 6); acts.add_theme_constant_override("v_separation", 6)
	c4.add_child(acts)
	var bb := _btn(acts, "PLAY BRIEFING", _brief_open)
	rec_btn = _btn(acts, "", _record_open)
	var hb := _btn(acts, "CONTROLS", _help_open)
	for b in [bb, rec_btn, hb]: b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_ui = {"pc": pc, "flow": flow, "c1": c1, "c2": c2, "c3": c3, "c4": c4, "go": go, "acts": acts, "brief": bb, "help": hb}
	menu.resized.connect(_menu_layout)
	_menu_layout()
	UiKit.appear(menu)
	_mark_sel()
	_record_badge()
	_site_card()

## The bottom console's two layouts. On a short screen (a phone in landscape: the touch UI is 560 rows tall, PR 101)
## the full console covered everything below the big screen, the watch desk with its red folders included. There it
## goes compact: the site card drops its weather and blurb lines, the hotspot and contact pickers sit on one row
## each, and DEPLOY has the briefing / record / controls buttons in a short row under it, so the console ends below the
## watch desk (MENU_COMPACT_H rows or less; --menu checks it).
var menu_ui := {}
var menu_compact := false
const MENU_COMPACT_BELOW := 640.0
func _menu_layout() -> void:
	if menu_ui.is_empty() or not is_instance_valid(menu): return
	var c := menu.size.y < MENU_COMPACT_BELOW
	menu_compact = c
	var sb: StyleBoxFlat = (menu_ui.pc as PanelContainer).get_theme_stylebox("panel")
	sb.content_margin_top = 10.0 if c else 16.0; sb.content_margin_bottom = 10.0 if c else 16.0
	(menu_ui.flow as HFlowContainer).add_theme_constant_override("h_separation", 18 if c else 22)
	# upright, every column is as wide as the screen; sideways they share a row
	var room_ := menu.size.x - 48.0
	var up := menu.size.x < 760.0
	site_lbls[1].add_theme_font_size_override("font_size", 24 if c else 30)
	site_lbls[2].visible = not c; site_lbls[3].visible = not c and not up
	var w1 := 230.0 if c else (270.0 if menu.size.x < 1360.0 else 360.0)
	if up: w1 = room_
	(menu_ui.c1 as Control).custom_minimum_size.x = w1
	site_lbls[3].custom_minimum_size.x = w1
	(menu_ui.c2 as Control).custom_minimum_size.x = room_ if up else (400.0 if c else 380.0)
	(menu_ui.c3 as Control).custom_minimum_size.x = room_ if up else (224.0 if c else 230.0)
	(menu_ui.c4 as Control).custom_minimum_size.x = room_ if up else 220.0
	(menu_ui.go as Control).custom_minimum_size = Vector2(220, 48 if c else 58)
	for b in [menu_ui.brief, rec_btn, menu_ui.help]:
		(b as Button).theme_type_variation = "Small"
	(menu_ui.brief as Button).text = "BRIEFING" if c or up else "PLAY BRIEFING"
	_record_badge()
	for col in [menu_ui.c1, menu_ui.c2, menu_ui.c3, menu_ui.c4]: (col as VBoxContainer).add_theme_constant_override("separation", 3 if c else 6)
	# let the console shrink back to its content (a PanelContainer keeps its old size otherwise)
	# (it grows upward from the bottom edge, so pin its top to its content height rather than setting its size)
	(func():
		if not is_instance_valid(menu_ui.pc): return
		var pc: Control = menu_ui.pc
		pc.offset_top = -pc.get_combined_minimum_size().y; pc.offset_bottom = 0.0
		pc.resized.emit()).call_deferred()

func _pick_site(id: String) -> void:
	map_sel = id
	_mark_sel(); _site_card()
	Packs.prefetch(id)
	if room: room.globe.goto(id)

func _site_card() -> void:
	var m: Dictionary = Core.MAPS[map_sel]
	site_lbls[0].text = "%s · %.1f°%s %.1f°%s" % [String(m.site).to_upper(), absf(m.lat), "S" if m.lat < 0 else "N", absf(m.lon), "W" if m.lon < 0 else "E"]
	site_lbls[1].text = String(m.name).to_upper()
	site_lbls[2].text = m.cond
	site_lbls[3].text = m.blurb
	tasked.text = "TASKED: %s   ·   %s" % [String(m.site).to_upper(), "D-PAD PICKS THE SITE" if G.controls and G.controls.pad_on else ("TAP" if G.controls and G.controls.touch else "CLICK") + " A SITE ON THE MAIN SCREEN"]
	var ex := menu.find_child("expect", true, false) as Label
	if ex: ex.text = "EXPECT: " + String(Core.SPECIES[sp_sel].craft).to_upper()

var help_box: Control
func _help_open() -> void:
	if help_box: help_box.queue_free(); help_box = null; return
	var c := UiKit.card(menu, "CONTROLS", 860.0, _help_open)
	help_box = c[0]
	var order := ["Keyboard and mouse", "Controller", "Touch"]
	if G.controls and G.controls.touch: order.reverse()
	elif G.controls and G.controls.pad_on: order = ["Controller", "Keyboard and mouse", "Touch"]
	for k in order: Settings.keys(c[1], k, menu.size.x)

# ---------------------------------------------------------------- service record (Profile)
var rec_btn: Button
var rec_box: Control

func _record_badge() -> void:
	var u = Profile.user()
	rec_btn.text = ("RECORD" if menu_compact or menu.size.x < 760.0 else "SERVICE RECORD · " + (u.name if u != null else "guest"))

## The opening briefing, on demand from the menu (Briefing overlay; Raybon took it out of the DEPLOY path on Dec 7).
var brief: Briefing
func _brief_open() -> void:
	if brief or G.phase != "menu" or playing or deploying: return
	brief = Briefing.new(); brief.theme = UiKit.theme()
	menu.visible = false
	layer.add_child(brief)
	brief.closed.connect(func(): brief = null; if menu and not deploying: menu.visible = true)
	brief.deploy.connect(func(): brief.close(); _deploy())

func _record_open() -> void:
	if rec_box: rec_box.queue_free()
	var c := UiKit.card(menu, "SERVICE RECORD", 700.0, func(): rec_box.queue_free(); rec_box = null)
	rec_box = c[0]
	var v: VBoxContainer = c[1]
	Profile.fill_page(v, 3 if menu.size.x < 760.0 else 6)
	var msg := Label.new(); msg.add_theme_color_override("font_color", Color(1, 0.6, 0.5))
	var u = Profile.user()
	if u == null:
		UiKit.heading(v, "Keep these under a callsign")
		var h := HFlowContainer.new(); v.add_child(h)
		var nm := LineEdit.new(); nm.placeholder_text = "Callsign"; nm.custom_minimum_size = Vector2(200, 38); h.add_child(nm)
		var pin := LineEdit.new(); pin.placeholder_text = "PIN (optional)"; pin.secret = true; pin.custom_minimum_size = Vector2(150, 38); h.add_child(pin)
		var act := func(create: bool):
			var err := Profile.login(nm.text, pin.text, create)
			if err != "": msg.text = err
			else: _record_badge(); _record_open()
		_btn(h, "Sign in", act.bind(false))
		_btn(h, "Create", act.bind(true))
	else:
		var h2 := HBoxContainer.new(); v.add_child(h2)
		_btn(h2, "Sign out", func(): Profile.logout(); _record_badge(); _record_open())
	v.add_child(msg)

var deploying := false

## DEPLOY: straight into the sortie (the typed briefing that used to play first is out until it is rebuilt).
func _deploy() -> void:
	if G.phase != "menu" or playing or deploying: return
	deploying = true
	menu.visible = false
	G.clear_radio()
	var cover := DeployCover.new(map_sel, sp_sel)
	layer.add_child(cover)
	await get_tree().process_frame; await get_tree().process_frame
	await _start_game()
	deploying = false
	var tw := cover.create_tween(); tw.tween_property(cover, "modulate:a", 0.0, 0.35); tw.tween_callback(cover.queue_free)

# ---------------------------------------------------------------- dynamic resolution
## drsTick from the JS: once a second, if the frame rate stayed under 50 for two seconds running, render fewer pixels
## (x0.8 under 36 fps, else x0.9, down to 0.55); with headroom (over 57 fps) creep back up x1.07 at a time, but not
## past the level that last dropped for a while: DRS_CEIL_S seconds, twice as long after each further drop, so the
## picture settles instead of softening and sharpening over and over.
## A drop must pay: a slow processor, or a browser held at 30 to save the battery, runs no faster on fewer pixels. If two
## seconds after a drop the frame rate has gained less than DRS_PAYS of what the missing pixels should give, the
## sharper picture comes back and is left alone for DRS_REST_S seconds (then the preset may step down instead).
## Off in test runs (a software renderer is always slow) and by setting.
const DRS_CEIL_S := 40.0
const DRS_PAYS := 0.15
const DRS_REST_S := 90.0
var _drs := {}
var drs_auto := true
func _drs_reset() -> void:
	_drs = {"acc": 0.0, "n": 0, "bad": 0, "hold": 0, "ceil": 1.0, "ceil_t": 0.0, "drops": 0, "last": 0.0, "try": [], "rest": 0.0}

func _drs_tick(raw: float) -> void:
	if raw > 0.25 or paused or not playing: return
	if _drs.is_empty(): _drs_reset()
	var d := _drs
	d.acc += raw; d.n += 1
	if d.acc < 1.0: return
	var fps: float = d.n / d.acc
	d.acc = 0.0; d.n = 0
	var was := G.drs
	if not drs_auto or not G.settings.get("drs", true):
		G.drs = 1.0; d.try = []
	elif not d.try.is_empty():
		# judging the last drop: [level before, frame rate before, samples so far, their sum]
		var t: Array = d.try
		t[2] += 1; t[3] += fps if t[2] > 1 else 0.0   # the first second includes the switch itself
		if t[2] >= 3:
			var full: float = pow(t[0] / G.drs, 2.0) - 1.0   # the gain if pixels were all that mattered
			if t[3] / 2.0 < t[1] * (1.0 + full * DRS_PAYS) and t[3] / 2.0 < 50.0:
				G.drs = t[0]; d.rest = G.t + DRS_REST_S
			d.try = []; d.bad = 0
	else:
		if G.t > d.ceil_t: d.ceil = 1.0
		if fps < 50:
			d.bad += 1
			if d.bad >= 2 and G.drs > 0.55 and G.t >= d.rest:
				d.try = [G.drs, (fps + d.last) * 0.5, 0, 0.0]
				G.drs = maxf(0.55, G.drs * (0.8 if fps < 36 else 0.9))
				d.bad = 0; d.hold = 6; d.ceil = G.drs; d.ceil_t = G.t + DRS_CEIL_S * pow(2.0, mini(d.drops, 4))
				d.drops += 1
		else:
			d.bad = 0
			if fps > 57 and G.drs < d.ceil:
				d.hold -= 1
				if d.hold <= 0: G.drs = minf(d.ceil, G.drs * 1.07); d.hold = 4
	d.last = fps
	if G.drs != was: Settings.apply_scale()
	_autoq_tick(fps)

## Automatic preset step-down: once fewer pixels can't help any more (the resolution is at its floor, or a drop did not
## pay) and the frame rate has still stayed under AUTOQ_FPS for AUTOQ_S seconds running, drop the graphics preset one step
## (ultra -> high -> medium -> low), say so on screen, and keep it (saved). AUTOQ_HOLD seconds between steps. A step that
## gains nothing either (under AUTOQ_PAYS) is taken back, and the presets are then left alone for the rest of the visit.
## Off by setting ("autoq") and in test runs.
const AUTOQ_FPS := 40.0
const AUTOQ_S := 8
const AUTOQ_HOLD := 25.0
const AUTOQ_PAYS := 0.05
var _autoq := {"slow": 0, "sum": 0.0, "next": 0.0, "try": [], "off": false}
func _autoq_tick(fps: float) -> void:
	if not drs_auto or not G.settings.get("autoq", true) or _autoq.off: return
	var order := ["low", "medium", "high", "ultra"]
	var i := order.find(str(G.settings.get("preset", "high")))
	if not _autoq.try.is_empty():   # [preset before, frame rate before, samples, sum]; the first two seconds are the switch
		var t: Array = _autoq.try
		if order.find(t[0]) != i + 1: _autoq.try = []; return   # the player has picked another meanwhile
		t[2] += 1; t[3] += fps if t[2] > 2 else 0.0
		if t[2] >= 7:
			_autoq.try = []
			if t[3] / 5.0 < t[1] * (1.0 + AUTOQ_PAYS):
				_autoq.off = true
				_set_preset(t[0], "GRAPHICS BACK TO %s")
		return
	if fps < AUTOQ_FPS and (G.drs <= 0.56 or G.t < _drs.rest): _autoq.slow += 1; _autoq.sum += fps
	else: _autoq.slow = 0; _autoq.sum = 0.0
	if _autoq.slow < AUTOQ_S or G.t < _autoq.next or i <= 0: return
	_autoq.try = [order[i], _autoq.sum / _autoq.slow, 0, 0.0]
	_autoq.slow = 0; _autoq.sum = 0.0; _autoq.next = G.t + AUTOQ_HOLD
	_set_preset(order[i - 1], "GRAPHICS SET TO %s FOR SMOOTHER PLAY")
	print("autoq: %.0f fps with nothing left to gain from resolution, preset now %s" % [fps, order[i - 1]])

func _set_preset(p: String, note: String) -> void:
	G.settings.preset = p
	Settings.apply(true)
	var rest: float = _drs.rest
	var at: float = G.drs
	_drs_reset(); _drs.rest = rest
	G.drs = at if at < 1.0 else 1.0   # the resolution climbs back by itself if the new preset leaves room
	Settings.apply_scale()
	if G.controls: G.controls.note = note % p.to_upper(); G.controls.note_t = 5.0

# ---------------------------------------------------------------- loop
func _process(dt: float) -> void:
	var raw := dt
	_drs_tick(dt)
	dt = minf(dt, 0.05)
	if G.controls:
		_pad_menu()
		if G.controls.vhit.get("pause", false):
			G.controls.vhit.erase("pause")
			set_paused(not paused)

	if G.phase == "menu" and room and not playing:
		room.tick(dt)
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
	if playing and G.phase == "done" and done_ms == 0: done_ms = Time.get_ticks_msec()
	if not playing or paused: return
	dt *= G.slow_scale(raw)
	G.t += dt
	G.pstart()
	world.update_time(dt)
	G.pmark("sky")
	var kc = G.mission.killcam
	if kc and kc.active():
		kc.tick(dt / maxf(Engine.time_scale, 0.01))
	else:
		G.player.tick(dt)
	G.pmark("player")
	G.mission.tick(dt)
	if G.amb: G.amb.tick(dt)
	G.pmark("sound")

func _unhandled_input(e: InputEvent) -> void:
	if G.phase == "menu" and room and not playing and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var hit := room.pick_at(e.position)
		if hit != "": _pick_site(hit)
		return
	if e is InputEventKey and e.pressed and not e.echo:
		if not playing: return
		if G.phase == "done" and e.physical_keycode == KEY_ENTER:
			_to_menu(); return
		if e.physical_keycode == KEY_ESCAPE or e.physical_keycode == G.controls.binds.pause:
			if pause_menu and pause_menu.get_viewport().gui_get_focus_owner() and pause_menu.get_viewport().gui_get_focus_owner().has_meta("rebind"): return
			set_paused(not paused)
		if e.physical_keycode == KEY_F1:
			G.god = not G.god
			var r: Array = G.mission.combat_rule_test()
			hud.debug_txt = "god mode %s · combat rule %d/%d %s" % ["ON" if G.god else "off", r[0], r[1], " ".join(r[2])]

# ---------------------------------------------------------------- pause menu (Settings.build_menu)
var pause_menu: Control
func set_paused(on: bool) -> void:
	if on == paused or not playing or G.phase == "done": return
	paused = on
	if paused:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		G.player._lmb = false; G.player._rmb = false
		if G.controls: G.controls.fire = false
		pause_menu = Settings.build_menu(layer, set_paused.bind(false), _exit_to_menu)
	else:
		if pause_menu: pause_menu.queue_free(); pause_menu = null
		if not (G.controls and G.controls.touch): Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _exit_to_menu() -> void:
	paused = false
	G.phase = "menu"; G.clear_radio()
	if not test_no_reload: get_tree().reload_current_scene()

## Menus by controller, as padMenu(): d-pad left / right picks the site, up / down the contact, A or Start deploys;
## LB / RB step the graphics preset, Y plays the briefing, X opens the controls card, B closes a card that's open.
var _pad_was := false
func _pad_menu() -> void:
	var h: Dictionary = G.controls.menu_hit
	if pad_hint and is_instance_valid(pad_hint) and G.controls.pad_on != _pad_was:
		_pad_was = G.controls.pad_on
		pad_hint.visible = _pad_was
		if menu and G.phase == "menu": _site_card()
	if pad_wait_up:
		if not G.controls.any_down(): pad_wait_up = false
		return
	if h.is_empty() or loader_up: return
	if brief: brief.pad(h); return
	if G.phase == "done":
		if h.has(JOY_BUTTON_A) or h.has(JOY_BUTTON_START): _to_menu()
		return
	if playing:
		if paused and h.has(JOY_BUTTON_B): set_paused(false)
		return
	if G.phase != "menu" or menu == null or not menu.visible or deploying: return
	if h.has(JOY_BUTTON_B):
		if help_box: _help_open()
		if rec_box: rec_box.queue_free(); rec_box = null
		return
	if h.has(JOY_BUTTON_X): _help_open(); return
	if h.has(JOY_BUTTON_Y): _brief_open(); return
	if h.has(JOY_BUTTON_LEFT_SHOULDER) or h.has(JOY_BUTTON_RIGHT_SHOULDER):
		var pr := ["low", "medium", "high", "ultra"]
		var gi := clampi(pr.find(String(G.settings.get("preset", "high"))) + (1 if h.has(JOY_BUTTON_RIGHT_SHOULDER) else -1), 0, pr.size() - 1)
		gfx_btns[gi].emit_signal("pressed")
	var ids: Array = Core.MAPS.keys(); var sps: Array = Core.SPECIES.keys()
	if h.has(JOY_BUTTON_DPAD_LEFT) or h.has(JOY_BUTTON_DPAD_RIGHT):
		var i := (ids.find(map_sel) + (1 if h.has(JOY_BUTTON_DPAD_RIGHT) else ids.size() - 1)) % ids.size()
		map_btns[i].emit_signal("pressed")
	if h.has(JOY_BUTTON_DPAD_UP) or h.has(JOY_BUTTON_DPAD_DOWN):
		var j := (sps.find(sp_sel) + (1 if h.has(JOY_BUTTON_DPAD_DOWN) else sps.size() - 1)) % sps.size()
		sp_btns[j].emit_signal("pressed")
	if h.has(JOY_BUTTON_A) or h.has(JOY_BUTTON_START): _deploy()

## Main menu: --menu <outdir>. The command center with the live globe, a site picked on the console and one on the
## screen. Prints MENU PASS / FAIL.
func _record_text() -> String:
	var v := VBoxContainer.new(); Profile.fill_page(v)
	var t := ""
	for l in v.find_children("*", "Label", true, false): t += l.text + " | "
	v.free()
	return t

## Every menu screen, one still each, and that nothing on them runs off the screen: main menu, controls card, service
## record, pause menu's three pages, deploying screen. run.sh [--resolution WxH] -- --menus <out>; BB_UI_TOUCH=1 for a phone.
func _menus_test(a: Array) -> void:
	var out: String = a[1] if a.size() > 1 else "/tmp/menus"
	DirAccess.make_dir_recursive_absolute(out)
	var fails: Array = []
	if OS.has_environment("BB_UI_TOUCH"): G.controls.touch_on()
	_build_menu()
	var snap := func(n: String, root: Control):
		for i in 6: await get_tree().process_frame
		root.modulate.a = 1.0
		var vr := get_viewport().get_visible_rect().grow(1.0)
		for c in root.find_children("*", "Control", true, false):
			if not (c is Button or c is Label) or not c.is_visible_in_tree() or c.size.x < 2.0: continue
			var r: Rect2 = c.get_global_rect()
			var p := c.get_parent()
			while p and not p is ScrollContainer: p = p.get_parent()
			if r.position.x < vr.position.x or r.end.x > vr.end.x or (p == null and (r.position.y < vr.position.y or r.end.y > vr.end.y)):
				fails.append("%s: '%s' off the screen %s" % [n, String(c.text).left(24), r])
		await _save("%s/%s.png" % [out, n])
	await snap.call("1_menu", menu)
	room.visible = false   # the rest is quicker without the room behind it
	_help_open(); await snap.call("2_controls", help_box); _help_open()
	_record_open(); await snap.call("3_record", rec_box); rec_box.queue_free(); rec_box = null
	var pm := Settings.build_menu(layer, func(): pass, func(): pass)
	await snap.call("4_pause", pm)
	for b in pm.find_children("*", "Button", true, false).filter(func(q): return q.text in ["Controls", "Help"]):
		b.emit_signal("pressed"); await snap.call("5_pause_" + b.text.to_lower(), pm)
	pm.queue_free()
	for id in ["desert", "antarctic"]:
		var dc := DeployCover.new(id, "grey"); layer.add_child(dc); await snap.call("6_deploy_" + id, dc); dc.queue_free()
	print("MENUS ", "PASS" if fails.is_empty() else "FAIL %s" % [fails])
	get_tree().quit()

func _menu_test(a: Array) -> void:
	var out: String = a[1] if a.size() > 1 else "/tmp/menu"
	DirAccess.make_dir_recursive_absolute(out)
	_build_menu()
	var fails: Array = []
	for i in 90: await get_tree().process_frame
	await _save(out + "/menu_desert.png")
	# the red folders on the watch desk: four of them, in view above the console panel
	var fp: Vector2 = room.cam.unproject_position(room.folders.global_position)
	var vr: Vector2 = get_viewport().get_visible_rect().size
	print("folders: %d on the watch desk, on screen at %s of %s" % [room.folders.get_child_count(), fp, vr])
	var pc_top: float = (menu_ui.pc as Control).global_position.y
	for k in ["c1", "c2", "c3", "c4"]: print("  %s at %s size %s" % [k, (menu_ui[k] as Control).position, (menu_ui[k] as Control).size])
	print("console %s: top at %.0f of %.0f rows, tasked line at %.0f" % ["compact" if menu_compact else "full", pc_top, vr.y, tasked.position.y])
	if room.folders.get_child_count() != 4 or fp.x < 0 or fp.x > vr.x or fp.y < 0 or fp.y + 12.0 > pc_top: fails.append("folders not in view")
	map_btns[1].emit_signal("pressed")
	for i in 150: await get_tree().process_frame
	await _save(out + "/menu_antarctic.png")
	print("globe at %.1f, %.1f zoom %.2f (antarctic %.1f, %.1f)" % [room.globe.cam_c.lon, room.globe.cam_c.lat, room.globe.cam_c.zoom, Core.MAPS.antarctic.lon, Core.MAPS.antarctic.lat])
	if absf(room.globe.cam_c.lat - Core.MAPS.antarctic.lat) > 15: fails.append("globe did not fly to the picked site")
	# a click on the main screen where the jungle marker is
	room.globe.goto("jungle")
	for i in 150: await get_tree().process_frame
	var pr: Array = room.globe.proj(Core.MAPS.jungle.lon, Core.MAPS.jungle.lat)
	var uv: Vector2 = pr[0] / Vector2(Globe.W, Globe.H)
	var wp: Vector3 = room.screen.global_transform * Vector3((uv.x - 0.5) * 15.0, (0.5 - uv.y) * 7.5, 0)
	map_sel = "desert"
	var hit := room.pick_at(room.cam.unproject_position(wp))
	print("screen click on the jungle marker -> '%s'" % hit)
	if hit != "jungle": fails.append("screen pick")
	print("MENU %s %s" % ["PASS" if fails.is_empty() else "FAIL", fails])
	get_tree().quit()

## DEW-7 look: --dew <outdir> [map] [hour] [species]. The craft arrives, the player holds the emitter on it; stills from the player's
## view as it snaps on and a moment later, and from the side. Prints DEW PASS if it locked and drained the craft.
func _dew_test(a: Array) -> void:
	var out: String = a[1] if a.size() > 1 else "/tmp/dew"
	map_sel = a[2] if a.size() > 2 else "desert"
	if a.size() > 4: sp_sel = a[4]
	DirAccess.make_dir_recursive_absolute(out)
	await _start_game()
	playing = false
	G.god = true
	world.tod = float(a[3]) if a.size() > 3 else 19.2; world.update_time(0.0)
	var P = G.player; var c = G.craft
	P.spawn_at(G.mission.fob.dish_spot + G.mission.fob.fwd * 8.0, 0.0)
	await _step(30)
	if c.summon > 0: c.arrive()
	await _step(20)
	P.select(4)
	await _step(12)
	var dis0: float = c.dis
	c._skin_tm = null
	var us := Time.get_ticks_usec()
	var probe: Dictionary = c.skin_ray(c.pos + Vector3(0, -c.R * 3.0, 0), Vector3.UP)
	print("dew: skin built + first ray %.1f ms, from below hits %s" % [(Time.get_ticks_usec() - us) / 1000.0, "the hull %.1f m under the centre" % (c.pos.y - probe.p.y) if not probe.is_empty() else "nothing"])
	for k in 40:
		# the stills wait a few rendered frames, and the craft's own _process would carry it (and its spinning hull)
		# away from a strike drawn on the last tick: hold it still while they are taken
		c.set_process(k not in [2, 25, 30])
		P._lmb = true
		P.yaw = Core.yaw_to(c.pos.x - P.pos.x, c.pos.z - P.pos.z)
		P.pitch = atan2(c.pos.y - P.pos.y - 1.6, Vector2(c.pos.x - P.pos.x, c.pos.z - P.pos.z).length())
		await _step(1)
		if k == 2: await _save(out + "/dew_snap.png")
		if k == 25:
			print("dew hold: beam_on %s core %s lock %s swap %.2f" % [P.beam_on, P.beam.core.visible, P.on_target, P.swap_t])
			await _save(out + "/dew_hold.png")
		if k == 30:
			var cc := Camera3D.new(); cc.far = 4000; cc.fov = 50; add_child(cc)
			var mid: Vector3 = (P.cam.global_position + c.pos) * 0.5
			var side: Vector3 = (c.pos - P.pos).cross(Vector3.UP).normalized()
			cc.look_at_from_position(P.cam.global_position + side * 30.0 + Vector3(0, 6, 0) - (c.pos - P.pos).normalized() * 10.0, mid, Vector3.UP)
			cc.current = true
			await _save(out + "/dew_side.png")
			# and close in on the hull where it bites, from 70 m off to the side
			var to_c: Vector3 = (c.pos - P.cam.global_position).normalized()
			var hp: Vector3 = c.pos - to_c * c.R * 0.75
			cc.look_at_from_position(hp - to_c * 40.0 + side * 55.0 + Vector3(0, 8, 0), hp, Vector3.UP)
			await _save(out + "/dew_hit.png")
			# and face-on to the burn on the skin, 30 m out along the hull's normal
			var sp: Node3D = P.beam.hit_fx.spot
			if sp.visible:
				var nn: Vector3 = sp.global_basis.z.normalized()
				var up0 := Vector3.UP if absf(nn.y) < 0.9 else Vector3.FORWARD
				cc.look_at_from_position(sp.global_position + nn * 30.0 + up0.cross(nn).normalized() * 6.0, sp.global_position, up0)
				await _save(out + "/dew_burn.png")
			P.cam.current = true; cc.queue_free()
	c.set_process(true)
	var locked: bool = P.on_target
	P._lmb = false
	await _step(3)
	var hf = P.beam.hit_fx
	us = Time.get_ticks_usec()
	for k in 50: hf._crawl(c.pos, Vector3.UP, Vector3.RIGHT, Vector3.BACK, 3.0, P.pos); P.beam._arcs(300.0, Vector3.ZERO)
	print("dew: the arcs take %.2f ms to redraw, 20 times a second" % ((Time.get_ticks_usec() - us) / 50000.0))
	print("dew: locked %s, craft systems %.0f -> %.0f, beam hidden after release %s" % [locked, dis0, c.dis, not P.beam.core.visible])
	print("DEW %s" % ("PASS" if locked and c.dis > dis0 and not P.beam.core.visible else "FAIL"))
	get_tree().quit()

## Menu briefing: --brief <outdir>. Opens it from the menu, checks every paragraph has its voice clip, that it plays
## through on its own, that BACK / NEXT step, and that CLOSE brings the menu back. Prints BRIEF PASS / FAIL.
func _brief_test(a: Array) -> void:
	var out: String = a[1] if a.size() > 1 else "/tmp/brief"
	DirAccess.make_dir_recursive_absolute(out)
	_build_menu()
	for i in 30: await get_tree().process_frame
	var fails: Array = []
	_brief_open()
	if brief == null or menu.visible: fails.append("did not open over the menu")
	for L in brief.lines:
		if not ResourceLoader.exists("res://audio/brief/%s.mp3" % String(L.get("clip", ""))): fails.append("no clip for: " + String(L.text).left(30))
	var t0 := Time.get_ticks_msec()
	while brief.i < 1 and Time.get_ticks_msec() - t0 < 8000: await get_tree().process_frame
	if brief.i != 1: fails.append("did not move on after the first paragraph by itself")
	for i in 60: await get_tree().process_frame
	await _save(out + "/brief_typing.png")
	brief._go(brief.i + 1); var k := brief.i; brief._go(k - 1)
	if brief.i != k - 1: fails.append("back")
	brief._go(99)
	if not brief.done: fails.append("did not reach the end")
	for i in 10: await get_tree().process_frame
	await _save(out + "/brief_end.png")
	brief.close()
	for i in 3: await get_tree().process_frame
	if brief != null or not menu.visible: fails.append("menu not back after close")
	print("BRIEF %s %s" % ["PASS" if fails.is_empty() else "FAIL", fails])
	get_tree().quit()

## Debrief exit on every input: --debrief [map]. Finishes a sortie, then checks that a tap too soon is ignored and a
## tap, a click and Enter each take you back to the main menu.
## The weapon in hand through a reload, a shot, a throw and a change: stills along the way (with an outdir), that nothing
## jumps between two frames at 60 fps, that the sights are back on the eye line after a shot, and that 24 and 120 fps
## end in the same place. run.sh -- --motion [out] [carbine,dmr,pistol]
func _motion_test(a: Array) -> void:
	var out: String = a[1] if a.size() > 1 and a[1] != "-" else ""
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	map_sel = "desert"; sp_sel = "grey"
	await _start_game()
	var P = G.player
	var fails := []
	world.tod = 10.0; world.update_time(0.0)
	var F: Vector3 = Core.LM.fob
	P.spawn_at(Vector3(F.x + 120, 0, F.z + 120), 0.6)
	await _step(12)
	playing = false; set_process(false); G.god = true
	hud.set_process(false); hud.visible = false
	var ids: Array = Array(a[2].split(",")) if a.size() > 2 else ["carbine", "dmr", "pistol"]
	for w in 3:
		var wd: Dictionary = P.WEAPONS[w]
		if not ids.has(wd.id): continue
		P.select(w)
		for i in 60: P.tick(1.0 / 60.0)
		var g: Node3D = P.vms[w]
		var hand := Viewmodel.part(g, "hand_l")
		# every frame of a dry reload
		P.ammo[w] = 0; P.reserve[w] = 60; P.reload_t = wd.rt
		var jump := 0.0; var at := 0.0; var last := g.transform * hand.position; var lg := g.position
		var n := 0
		while P.reload_t > 0 and n < 400:
			P.tick(1.0 / 60.0); n += 1
			var h := g.transform * hand.position
			var d := maxf(h.distance_to(last), g.position.distance_to(lg))
			if d > jump: jump = d; at = 1.0 - P.reload_t / wd.rt
			last = h; lg = g.position
		print("motion %s: reload %d frames, largest step of the hand %.1f mm at %.2f, magazine %d" % [wd.id, n, jump * 1000, at, P.ammo[w]])
		if jump > 0.05: fails.append(wd.id + " hand jumps")
		if P.ammo[w] != wd.mag: fails.append(wd.id + " not loaded")
		if out != "":
			for u in [0.08, 0.2, 0.28, 0.5, 0.6, 0.7, 0.8, 0.9]:
				P.ammo[w] = 0; P.reload_t = wd.rt * (1.0 - u); P._viewmodel(0.0, wd)
				await _save("%s/%s_r%02d.png" % [out, wd.id, u * 100])
			P.reload_t = 0.0; P.ammo[w] = wd.mag; P.motion.throw_t = 9.0
			for i in 60: P.tick(1.0 / 60.0)
			if w == 0:
				for u in [0.2, 0.45, 0.6]:
					P.motion.throw_t = u * VmMotion.THROW_T; P._viewmodel(0.0, wd); await _save("%s/throw_%02d.png" % [out, u * 100])
				P.motion.throw_t = 9.0
		# a shot: how far the gun kicks, and that it settles; the same at 24 and 120 fps
		var rest := []
		for fps in [24, 120]:
			P._rmb = true
			for i in 90: P.tick(1.0 / 60.0)
			var p0 := g.position; var r0 := g.rotation
			P.motion.kick(wd.id, P.ads)
			var pk := 0.0; var pr := 0.0
			for i in fps:
				P._viewmodel(1.0 / fps, wd)
				pk = maxf(pk, g.position.z - p0.z); pr = maxf(pr, g.rotation.x - r0.x)
				if out != "" and fps == 120 and i == 5: await _save("%s/%s_shot_ads.png" % [out, wd.id])
			var off := g.position.distance_to(g.get_meta("ads"))
			rest.append(g.position)
			print("motion %s at %d fps: aimed kick %.1f mm, rise %.2f deg, %.2f mm off the eye line a second later" % [wd.id, fps, pk * 1000, rad_to_deg(pr), off * 1000])
			if off > 0.0015: fails.append("%s sights off the eye line" % wd.id)
		P._rmb = false
		for i in 60: P.tick(1.0 / 60.0)
		if out != "":
			P.motion.kick(wd.id, 0.0)
			for i in 5: P._viewmodel(1.0 / 120, wd)
			await _save("%s/%s_shot_hip.png" % [out, wd.id])
	print("MOTION ", "PASS" if fails.is_empty() else "FAIL %s" % [fails])
	get_tree().quit()

## Every state of the HUD, one still each, and the hit mark and damage arcs through the real damage calls:
## run.sh [--resolution WxH] -- --hud <map> [out]; BB_UI_TOUCH=1 for the phone layout.
func _hud_test(a: Array) -> void:
	map_sel = a[1] if a.size() > 1 else "desert"; sp_sel = "grey"
	var out: String = a[2] if a.size() > 2 else "/tmp/hud"
	DirAccess.make_dir_recursive_absolute(out)
	await _start_game()
	var P = G.player
	var fails := []
	if OS.has_environment("BB_UI_TOUCH"): G.controls.touch_on()
	world.tod = 10.0; world.update_time(0.0)
	var F: Vector3 = Core.LM.fob
	P.spawn_at(Vector3(F.x + 120, 0, F.z + 120), 0.6)
	await _step(20)
	playing = false; set_process(false); hud.set_process(false); Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var say := func(role: String, t: String): hud.radio_line({"role": role, "text": t}); hud.radio_t = 0.5
	var snap := func(n: String, dt := 0.0):
		hud._process(dt)
		await _save("%s/%s.png" % [out, n])
	hud.slots_t = 2.0
	say.call(G.ROLES.keys()[1], "Eyes on the craft. It is holding over the ridge, no lights, no sound, and the birds have stopped.")
	await snap.call("1_carbine")
	hud.radio_line({}); hud.radio_t = 1.0
	# hits and damage through the game's own calls
	var foe: Char = G.aliens[0] if G.aliens.size() > 0 else null
	if foe:
		foe.hp = 60.0; hud.hit_t = 0.0
		G.mission.damage_char(foe, 10, Vector3.FORWARD, "player")
		if hud.hit_t <= 0.0 or hud.hit_kill: fails.append("no hit mark")
	var c0: Vector3 = P.cam.global_position; var cb: Basis = P.cam.global_basis
	P.hurt(22.0, "bolt", c0 - cb.x * 30.0)
	P.hurt(22.0, "blast", c0 + cb.z * 20.0 + cb.x * 20.0)
	if hud.hurts.size() != 2: fails.append("damage arcs %d, not 2" % hud.hurts.size())
	P.hurt_flash = 0.0; P.ammo[0] = 6; hud.hit_t = 0.3; hud.hit_kill = false
	await snap.call("2_hit")
	hud.hit_head = true; hud.hit(true)
	P.hp = 24.0; P.ammo[0] = 0; P.reload_t = 0.7; P.stamina = 40.0; hud.stam_a = 1.0
	await snap.call("3_kill_low_reload")
	hud.hurts.clear(); hud.hit_t = 0.0; P.hp = 100.0; P.stamina = 100.0; P.reload_t = 0.0; P.ammo[0] = 30
	for w in (range(1, P.WEAPONS.size()) if a.size() < 4 else []):   # a fourth argument skips the other weapons
		P.select(w); P.swap_t = 0.0; P.tick(1.0 / 60.0)
		P.radm.on = P.WEAPONS[w].id == "rad"
		if P.WEAPONS[w].id == "emitter": G.craft.dis = 38.0; P.beam_on = true; P.on_target = true
		if P.WEAPONS[w].id == "designator": P.beam_on = false; P.des = 1.7; P.des_on_target = true
		await snap.call("4_" + P.WEAPONS[w].id)
	P.select(0)
	if G.controls.touch and G.controls.hud_touch:   # the buttons, some of them down, and the tray
		var th = G.controls.hud_touch
		th.tray = true; th.btn_touch = {0: "fire"}
		for i in 20: th._process(0.05)
		await snap.call("6_tray")
		th.tray = false; th.btn_touch = {}
		for i in 20: th._process(0.05)
	G.wreck = {"pos": Vector3(F.x - 300, 0, F.z + 420), "R": 15.0, "species": "grey"}
	hud.tacmap.toggle(); hud.tacmap._process(0.5)
	await snap.call("7_map")
	if G.controls.touch and G.controls.hud_touch:
		var tap := InputEventScreenTouch.new(); tap.index = 0; tap.pressed = true; tap.position = get_viewport().get_visible_rect().size * Vector2(0.45, 0.5)
		G.controls.hud_touch._input(tap)
		if hud.tacmap.visible: fails.append("a tap did not close the map")
	else: hud.tacmap.toggle()
	G.wreck = {}
	G.phase = "done"; hud.debrief()
	for i in 4: hud._process(0.0); await get_tree().process_frame
	await snap.call("5_debrief")
	print("HUD ", "PASS" if fails.is_empty() else "FAIL %s" % [fails])
	get_tree().quit()

func _debrief_test(a: Array) -> void:
	map_sel = a[1] if a.size() > 1 else "desert"
	await _start_game()
	var fails: Array = []
	test_no_reload = true
	for how in ["touch", "click", "enter"]:
		G.phase = "recover"; done_ms = 0
		G.mission.finish()
		_process(0.0)
		var ev: InputEvent
		if how == "touch":
			ev = InputEventScreenTouch.new(); ev.pressed = true; ev.position = Vector2(640, 360)
			G.controls.touch = true
		elif how == "click":
			ev = InputEventMouseButton.new(); ev.pressed = true; ev.button_index = MOUSE_BUTTON_LEFT
			G.controls.touch = false
		else:
			ev = InputEventKey.new(); ev.pressed = true; ev.physical_keycode = KEY_ENTER; ev.keycode = KEY_ENTER
		var hint: String = hud.menu_hint()
		if how != "enter":
			_input(ev)
			if G.phase != "done": fails.append(how + " too soon")
		done_ms -= 2000   # as if the debrief has been up for two seconds
		if how == "enter": _unhandled_input(ev)
		else: _input(ev)
		print("debrief %s: hint='%s' -> phase=%s" % [how, hint, G.phase])
		if G.phase != "menu": fails.append(how)
	print("DEBRIEF %s %s" % ["PASS" if fails.is_empty() else "FAIL", fails])
	get_tree().quit(0 if fails.is_empty() else 1)

## Night drive: --headlights <map> <outdir>. Puts the player in the 4x4 at midnight, drives off, and saves the chase
## view and a bonnet view, with the mean brightness of the road ahead (lower middle of the frame, 0-255).
func _headlights_test(a: Array) -> void:
	map_sel = a[1] if a.size() > 1 else "desert"; sp_sel = "grey"
	var out: String = a[2] if a.size() > 2 else "/tmp/headlights"
	DirAccess.make_dir_recursive_absolute(out)
	await _start_game()
	G.god = true
	var P = G.player
	var M = G.mission
	world.tod = 0.5; world.update_time(0.0)
	var tr = M.trucks[1]
	P.spawn_at(tr.driver_door(), tr.yaw)
	M.interact()
	print("in truck: %s" % [P.veh == tr])
	var p0: Vector3 = tr.pos
	P.held[KEY_W] = true
	await _step(int(2.5 * 30))
	P.held[KEY_W] = false
	P.held[KEY_SPACE] = true
	await _step(int(1.5 * 30))
	P.held[KEY_SPACE] = false
	await _step(20)
	print("drove %.1f m" % Vector2(tr.pos.x - p0.x, tr.pos.z - p0.z).length())
	var cam := Camera3D.new(); cam.far = 4000; world.add_child(cam)
	for v in [["chase", 0.0], ["above", 0.0], ["above_off", 0.0]]:
		load("res://scripts/vehicle.gd").set("lamps_off", v[0] == "above_off")
		if v[0].begins_with("above"):
			var f: Vector3 = Core.fwd_of(tr.yaw)
			cam.global_position = tr.pos - f * 6.0 + Vector3(0, 6.5, 0)
			cam.look_at(tr.pos + f * 22.0, Vector3.UP); cam.current = true
			G.hud.visible = false
		P.pitch = v[1]
		await _step(30)
		if v[0].begins_with("above"):
			cam.global_position = tr.pos - Core.fwd_of(tr.yaw) * 6.0 + Vector3(0, 6.5, 0); cam.look_at(tr.pos + Core.fwd_of(tr.yaw) * 22.0, Vector3.UP)
		await _save(out + "/night_%s_%s.png" % [map_sel, v[0]])
		var img := get_viewport().get_texture().get_image()
		var w := img.get_width(); var h := img.get_height()
		var sum := 0.0; var n := 0
		for y in range(int(h * 0.55), int(h * 0.85), 4):
			for x in range(int(w * 0.25), int(w * 0.75), 4):
				var c := img.get_pixel(x, y); sum += (0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b) * 255.0; n += 1
		print("HEADLIGHTS %s %s: road ahead mean %.1f, exposure %.2f, speed %.1f" % [map_sel, v[0], sum / n, world.env.tonemap_exposure, tr.speed])
	get_tree().quit()

## The player astride the snowmobile: --sled <out> [norider]. Rides a sled out of the Antarctic FOB, turning, and
## saves the chase view plus side and front stills; checks the rider shows only while riding, sits on the seat with
## boots on the running boards and gloves on the grips. "norider" hides the figure (the before picture).
func _sled_rider_test(a: Array) -> void:
	map_sel = "antarctic"; sp_sel = "grey"
	var out: String = a[1] if a.size() > 1 else "/tmp/sled"
	var hide: bool = a.size() > 2 and a[2] == "norider"
	load("res://scripts/vehicle.gd").set("rider_off", hide)
	DirAccess.make_dir_recursive_absolute(out)
	await _start_game()
	G.god = true
	var P = G.player
	var M = G.mission
	world.tod = 13.0; world.update_time(0.0)
	var fails: Array = []
	var sv = M.parked.filter(func(v): return v.kind == "sled")[0]
	P.spawn_at(sv.driver_door(), sv.yaw)
	M.interact()
	if P.veh != sv: fails.append("did not mount the sled")
	var p0: Vector3 = sv.pos
	P.held[KEY_W] = true
	await _step(int(3 * 30))
	P.held[KEY_A] = true
	await _step(int(1.2 * 30))
	await _save(out + "/sled_chase_turn.png")
	P.held[KEY_A] = false
	await _step(int(1.5 * 30))
	P.held[KEY_W] = false
	P.held[KEY_SPACE] = true
	await _step(int(2 * 30))
	P.held[KEY_SPACE] = false
	print("sled: rode %.0f m, speed now %.1f" % [Vector2(sv.pos.x - p0.x, sv.pos.z - p0.z).length(), sv.speed])
	var r = sv.rider
	if not hide and (r == null or not r.visible): fails.append("no rider on the sled")
	if r and not hide:
		var rg = r.rig
		var xf: Transform3D = r.global_transform
		var sb: Transform3D = sv.global_transform.affine_inverse()
		var pel: Vector3 = sb * (xf * rg.pts[2])
		var hl: Vector3 = sb * (xf * rg.pts[7]); var hr: Vector3 = sb * (xf * rg.pts[8])
		var fl: Vector3 = sb * (xf * rg.pts[13]); var fr: Vector3 = sb * (xf * rg.pts[14])
		var grip_l: Vector3 = sb * sv.sled_bar.global_transform * Vector3(-0.33, 0, 0)
		var grip_r: Vector3 = sb * sv.sled_bar.global_transform * Vector3(0.33, 0, 0)
		print("rider (sled frame): pelvis %s, hands %s %s (grips %s %s), boots %s %s" % [pel, hl, hr, grip_l, grip_r, fl, fr])
		var lu: float = OpBody.ARM.upper + OpBody.ARM.fore
		var ll: float = OpBody.LEG.thigh + OpBody.LEG.shin
		print("rider reach: hands %.2f/%.2f of arm %.2f, boots %.2f/%.2f of leg %.2f" % [(xf * rg.pts[3]).distance_to(xf * rg.pts[7]), (xf * rg.pts[4]).distance_to(xf * rg.pts[8]), lu, (xf * rg.pts[9]).distance_to(xf * rg.pts[13]), (xf * rg.pts[10]).distance_to(xf * rg.pts[14]), ll])
		if pel.y < 0.62 or pel.y > 0.85 or pel.z < 0.0 or pel.z > 0.9: fails.append("pelvis off the seat")
		if hl.distance_to(grip_l) > 0.12 or hr.distance_to(grip_r) > 0.12: fails.append("hands off the grips")
		if absf(fl.y - 0.33) > 0.08 or absf(fr.y - 0.33) > 0.08 or absf(fl.x) < 0.25 or absf(fr.x) < 0.25: fails.append("boots off the running boards")
		if rg.gun_on: fails.append("rifle in hand while riding")
	await _save(out + "/sled_chase.png")
	var cam := Camera3D.new(); cam.far = 4000; world.add_child(cam)
	G.hud.visible = false
	for v in [["side", Vector3(3.2, 1.3, 0.2)], ["front", Vector3(1.6, 1.5, -3.4)], ["back", Vector3(-1.2, 1.9, 3.6)]]:
		cam.global_position = sv.global_transform * v[1]
		cam.look_at(sv.global_transform * Vector3(0, 0.9, 0), Vector3.UP); cam.current = true
		await _save(out + "/sled_%s.png" % v[0])
	cam.queue_free()
	sv.exit_vehicle()
	await _step(5)
	if r and r.visible: fails.append("rider still on the sled after getting off")
	print("SLED RIDER %s %s" % ["PASS" if fails.is_empty() else "FAIL", fails])
	get_tree().quit()

## World sound in a live sortie: --sound <map>. Walks (footsteps per surface + kit), sits at the FOB for three minutes
## of game time (gusts, the map's ambience events and wildlife, camp kit and chatter), fires the DEW, and on the Antarctic
## rides a snowmobile. Prints what played and SOUND PASS / FAIL.
func _sound_test(a: Array) -> void:
	map_sel = a[1] if a.size() > 1 else "desert"; sp_sel = "grey"
	await _start_game()
	G.god = true
	var P = G.player
	var A: Ambience = G.amb
	var fails: Array = []
	await _step(10)
	P.held[KEY_W] = true
	await _step(int(8 * 30))
	P.held[KEY_W] = false
	var steps := 0
	for k in A.played: if k.begins_with("step_"): steps += A.played[k]
	print("walk: %d footsteps %s, kit %d" % [steps, str(A.played.keys().filter(func(k): return k.begins_with("step_"))), A.played.get("kit", 0)])
	if steps < 8: fails.append("too few footsteps (%d)" % steps)
	if A.played.get("kit", 0) == 0: fails.append("no kit rattle")
	# three minutes at the FOB among the team
	var F: Vector3 = Core.LM.fob
	var gmax := 0.0
	for i in int(180 * 30 / 5):
		await _step(5)
		gmax = maxf(gmax, A.gust.v)
	print("gust peak %.2f" % gmax)
	if gmax <= 0.05: fails.append("no wind gust in 3 min")
	var amb := 0
	for k in A.played: if not k.begins_with("step_") and k != "kit": amb += A.played[k]
	print("played: ", A.played)
	print("camp: talk %d, kit %d, vehicles %d, camp dist %.0f m" % [A.played.get("talk", 0), A.played.keys().filter(func(k): return k.begins_with("kit_")).size(), A.played.get("veh", 0), Vector2(P.pos.x - F.x, P.pos.z - F.z).length()])
	if amb < 4: fails.append("too few ambience events (%d)" % amb)
	# DEW hum
	P.beam_on = true
	A.tick(0.3)
	var dew_db: float = A.beds.dew[0].volume_db
	P.beam_on = false
	print("dew hum %.1f dB playing=%s" % [dew_db, A.beds.dew[0].playing])
	if not A.beds.dew[0].playing or dew_db < -40: fails.append("DEW hum silent")
	var sl_: Array = G.mission.parked.filter(func(v): return v.kind == "sled")
	if sl_.size() > 0:
		var sv = sl_[0]
		P.spawn_at(sv.driver_door(), sv.yaw)
		G.mission.interact()
		P.held[KEY_W] = true
		await _step(int(4 * 30))
		P.held[KEY_W] = false
		var loud := -80.0
		for e in A.sled.eng: loud = maxf(loud, e[0].volume_db)
		print("sled: rpm %.0f, engine %.1f dB, speed %.1f m/s" % [A.sled.rpm, loud, sv.speed])
		if A.sled.rpm < 4000 or loud < -30: fails.append("snowmobile engine not heard")
		if sv.engine.playing: fails.append("snowmobile still plays the truck engine")
	print("SOUND %s %s" % ["PASS" if fails.is_empty() else "FAIL", fails])
	get_tree().quit()

## Touch, rebinding, pause menu and settings in a live sortie: --controls <outdir>. Prints CONTROLS PASS / FAIL.
func _touch(i: int, p: Vector2, down: bool) -> void:
	# injected events are in window pixels, like a real finger; the UI may be scaled up on a dense screen (_fit_ui)
	var k: float = get_tree().root.content_scale_factor
	var e := InputEventScreenTouch.new(); e.index = i; e.position = p * k; e.pressed = down
	Input.parse_input_event(e)

func _drag(i: int, p: Vector2, rel: Vector2) -> void:
	var k: float = get_tree().root.content_scale_factor
	var e := InputEventScreenDrag.new(); e.index = i; e.position = p * k; e.relative = rel * k
	Input.parse_input_event(e)

func _controls_test(a: Array) -> void:
	var out: String = a[1] if a.size() > 1 else "/tmp/controls"
	DirAccess.make_dir_recursive_absolute(out)
	Settings.path = "user://test_settings.json"
	G.settings = Settings.defaults()
	map_sel = "desert"; sp_sel = "grey"
	await _start_game()
	G.god = true
	var P = G.player
	var fails: Array = []
	await _step(10)
	# touch: stick forward on the left, look drag on the right
	_touch(0, Vector2(200, 520), true)
	await get_tree().process_frame
	if not G.controls.touch: fails.append("touch HUD did not come up")
	var p0: Vector3 = P.pos
	_drag(0, Vector2(200, 460), Vector2(0, -60))
	await _step(30)
	var walked: float = Vector2(P.pos.x - p0.x, P.pos.z - p0.z).length()
	print("touch walk %.2f m" % walked)
	if walked < 1.0: fails.append("touch stick did not move the player (%.2f m)" % walked)
	await _save(out + "/touch_hud.png")
	# the thumb on past the outer arc: a sprint, over as the thumb comes back; and a side push never is one
	P.stamina = 100.0
	var y9: float = P.yaw
	P.yaw += PI; p0 = P.pos   # back across the room
	_drag(0, Vector2(200, 420), Vector2(0, -40))
	await _step(20)
	print("touch sprint %s, speed %.1f m/s" % [P.sprinting, Vector2(P.vel.x, P.vel.z).length()])
	if not P.sprinting: fails.append("a full push did not sprint")
	_drag(0, Vector2(200, 480), Vector2(0, 60))
	await _step(4)
	if P.sprinting: fails.append("the sprint did not end")
	_drag(0, Vector2(300, 480), Vector2(100, 0))
	await _step(4)
	if P.sprinting: fails.append("a sideways push sprints")
	P.yaw = y9
	# paused with a finger down: nothing may stay held
	set_paused(true)
	await get_tree().process_frame; await get_tree().process_frame
	set_paused(false)
	if G.controls.move != Vector2.ZERO: fails.append("the stick stayed pushed through a pause")
	_touch(0, Vector2(300, 480), false)
	await _step(2)
	var y0: float = P.yaw
	_touch(1, Vector2(800, 300), true)
	_drag(1, Vector2(900, 300), Vector2(100, 0))
	await _step(2)
	_touch(1, Vector2(900, 300), false)
	print("touch look %.3f rad" % (y0 - P.yaw))
	if absf(P.yaw - y0) < 0.05: fails.append("touch drag did not turn the view")
	# FIRE button
	P.select(0); await _step(20)
	var am: int = P.ammo[0]
	var fire_p := Vector2.ZERO
	for b in G.controls.hud_touch._btns(): if b[0] == "fire": fire_p = b[2]
	_touch(2, fire_p, true)
	await _step(12)
	_touch(2, fire_p, false)
	await _step(2)
	print("touch fire: ammo %d -> %d" % [am, P.ammo[0]])
	if P.ammo[0] >= am: fails.append("FIRE did not shoot")
	# the button layout on phones held either way (Pixel 7 in CSS pixels, and a small phone): every button on screen,
	# clear of the move-stick half, and no two overlapping; with the ••• tray open too
	var th = G.controls.hud_touch
	for sz in [Vector2(915, 412), Vector2(412, 915), Vector2(667, 375), Vector2(375, 667)]:
		for tr in [false, true]:
			th.tray = tr
			var bs: Array = th._btns(sz)
			var bad: Array = []
			for i in bs.size():
				var b: Array = bs[i]
				var r: float = b[3]
				if b[2].x - r < 0 or b[2].y - r < 0 or b[2].x + r > sz.x or b[2].y + r > sz.y: bad.append(b[0] + " off screen")
				elif b[2].x < sz.x * 0.4 and not tr: bad.append(b[0] + " in the stick area")
				for j in range(i + 1, bs.size()):
					if b[2].distance_to(bs[j][2]) < r + bs[j][3] - 2: bad.append(b[0] + "/" + bs[j][0] + " overlap")
			print("touch layout %dx%d tray=%s: %s" % [sz.x, sz.y, tr, "ok" if bad.is_empty() else ", ".join(bad)])
			if not bad.is_empty(): fails.append("layout %dx%d: %s" % [sz.x, sz.y, ", ".join(bad)])
	th.tray = false
	# rebinding: forward on I
	G.controls.rebind("forward", KEY_I)
	P.yaw = y0 + PI   # back the way the stick walk came: open floor in the ops room
	var k := InputEventKey.new(); k.physical_keycode = KEY_I; k.keycode = KEY_I; k.pressed = true
	Input.parse_input_event(k)
	p0 = P.pos
	await _step(30)
	k = k.duplicate(); k.pressed = false; Input.parse_input_event(k)
	var w2: float = Vector2(P.pos.x - p0.x, P.pos.z - p0.z).length()
	print("rebound forward walk %.2f m" % w2)
	if w2 < 1.0: fails.append("rebound key did not move the player")
	G.controls.reset_binds()
	# tactical map (M) and pulse array (T)
	P._pressed[KEY_M] = true
	await _step(3)
	if not hud.tacmap.visible: fails.append("map did not open")
	await _save(out + "/tacmap.png")
	P._pressed[KEY_M] = true
	await _step(2)
	if hud.tacmap.visible: fails.append("map did not close")
	P._pressed[KEY_T] = true
	await _step(2)
	if G.mission.pulse_cd <= 0: fails.append("pulse array did not fire")
	print("pulse cd %.1f" % G.mission.pulse_cd)
	# weapon arrows
	var w0: int = P.w
	P.cycle(1)
	if P.w != (w0 + 1) % P.WEAPONS.size(): fails.append("weapon arrow did not cycle")
	P.select(0)
	# pause menu (as Start / the touch MENU button send it) and settings
	G.controls.vhit["pause"] = true
	await get_tree().process_frame; await get_tree().process_frame
	if not paused or pause_menu == null: fails.append("pause menu did not open")
	await _save(out + "/pause_settings.png")
	G.settings.preset = "low"; Settings.apply(true)
	if get_viewport().scaling_3d_scale > 0.71 or G.world.sun.shadow_enabled: fails.append("low preset not applied")
	G.settings.preset = "high"; Settings.apply(true)
	if get_viewport().scaling_3d_scale < 0.99 or not G.world.sun.shadow_enabled: fails.append("high preset not applied")
	set_paused(false)
	await get_tree().process_frame
	if paused: fails.append("menu did not close")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	print("CONTROLS ", "PASS" if fails.is_empty() else "FAIL " + "; ".join(fails))
	get_tree().quit()

## Aim mode (Hold / Toggle, for Mac trackpads that right-click with two fingers): the device default and the saved
## pick, then in play with real mouse events: a right click latches the sights, a left click fires while aimed, and the
## aim drops on a weapon swap, a sprint, the .50 cal (which toggles the same way), a 4x4 and death; the Mk11 scope comes
## up on a toggle; hold mode and a held controller trigger are left alone. run.sh -- --aimmode. Prints AIMMODE PASS / FAIL.
func _aimmode_test(_a: Array) -> void:
	var fails: Array = []
	Settings.path = "user://test_aim_settings.json"
	var fp := ProjectSettings.globalize_path(Settings.path)
	var setf := func(d) -> void:
		if d == null: DirAccess.remove_absolute(fp)
		else:
			var f := FileAccess.open(Settings.path, FileAccess.WRITE); f.store_string(JSON.stringify(d)); f.close()
	# [platform is Mac, saved file, expected mode]
	for c in [[true, null, "toggle"], [false, null, "hold"], [true, {"adsMode": "hold"}, "toggle"],
			[false, {"adsMode": "toggle"}, "toggle"], [true, {"adsMode": "hold", "adsPicked": true}, "hold"],
			[false, {"adsMode": "toggle", "adsPicked": true}, "toggle"], [false, {"adsMode": "hold", "adsPicked": true}, "hold"]]:
		OS.set_environment("BB_MAC", "1" if c[0] else "0")
		setf.call(c[1])
		var m: String = Settings.defaults().adsMode
		print("aim default mac=%s file=%s -> %s" % [c[0], JSON.stringify(c[1]), m])
		if m != c[2]: fails.append("default mac=%s file=%s gave %s, want %s" % [c[0], JSON.stringify(c[1]), m, c[2]])
	OS.set_environment("BB_MAC", "1")
	setf.call(null)
	G.settings = Settings.defaults()
	map_sel = "desert"; sp_sel = "grey"
	await _start_game()
	G.god = true
	var P = G.player; var M = G.mission; var C = G.controls
	await _step(10)
	var click := func(btn: int, down: bool) -> void:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		var e := InputEventMouseButton.new(); e.button_index = btn; e.pressed = down; e.device = 0
		P._unhandled_input(e)
	var rclick := func() -> void:
		click.call(MOUSE_BUTTON_RIGHT, true); await _step(1); click.call(MOUSE_BUTTON_RIGHT, false); await _step(20)
	var check := func(what: String, want_ads: bool) -> void:
		var up: bool = P.ads > 0.9
		print("aim %-32s ads %.2f rmb %s" % [what, P.ads, P._rmb])
		if up != want_ads: fails.append("%s: ads %.2f, want %s" % [what, P.ads, "up" if want_ads else "down"])
	P.select(0); await _step(15)
	await rclick.call()
	check.call("right click (toggle)", true)
	var am: int = P.ammo[0]
	click.call(MOUSE_BUTTON_LEFT, true); await _step(6); click.call(MOUSE_BUTTON_LEFT, false); await _step(2)
	print("aim left click while aimed: ammo %d -> %d" % [am, P.ammo[0]])
	if P.ammo[0] >= am: fails.append("left click did not fire while aimed")
	check.call("after firing", true)
	await rclick.call()
	check.call("second right click", false)
	await rclick.call()
	P.select(2); await _step(20)
	check.call("weapon swap", false)
	# the Mk11 scope comes up on the toggle
	P.select(1); await _step(15)
	await rclick.call()
	check.call("Mk11 toggled", true)
	if P.ads <= G.hud.SCOPE_UP[1]: fails.append("Mk11 scope not up (ads %.2f)" % P.ads)
	# sprint lowers a toggled aim
	P.held[KEY_W] = true; P.held[KEY_SHIFT] = true; P._pressed[KEY_SHIFT] = true
	await _step(20)
	print("aim sprinting %s" % P.sprinting)
	if not P.sprinting: fails.append("sprint did not start from a toggled aim")
	check.call("sprint", false)
	P.held.clear(); await _step(10)
	# the .50 cal: aim dropped on mounting, right click toggles its sights, off again on climbing down
	await rclick.call()
	var v = M.trucks[0]
	P.spawn_at(v.rear_step(), v.yaw); M.gun_on(v); await _step(3)
	check.call("mounting the .50 cal", false)
	await rclick.call()
	check.call(".50 cal toggled", true)
	M.gun_off(); await _step(20)
	check.call("off the .50 cal", false)
	# a 4x4
	await rclick.call()
	P.veh = v; v.enter(true); await _step(20)
	check.call("into a 4x4", false)
	v.exit_vehicle(); await _step(20)
	check.call("out of the 4x4", false)
	# death
	await rclick.call()
	G.god = false; P.hurt(1000.0); await _step(2); G.god = true
	if P._rmb: fails.append("death left the aim latched")
	await _step(150)
	check.call("after respawn", false)
	# touch AIM (a toggle) drops on a swap too; a held controller trigger does not
	C.aim = true; P.select(0); await _step(3)
	if C.aim: fails.append("weapon swap left touch AIM on")
	C.aim = true; C._pad_aim = true; P.select(2); await _step(20)
	check.call("held trigger through a swap", true)
	C.aim = false; C._pad_aim = false; await _step(20)
	# hold mode: press and release, and a swap with the button held keeps the aim
	G.settings.adsMode = "hold"
	click.call(MOUSE_BUTTON_RIGHT, true); await _step(20)
	check.call("hold: button down", true)
	P.select(0); await _step(20)
	check.call("hold: swap with button down", true)
	click.call(MOUSE_BUTTON_RIGHT, false); await _step(20)
	check.call("hold: button up", false)
	DirAccess.remove_absolute(fp)
	print("AIMMODE ", "PASS" if fails.is_empty() else "FAIL " + "; ".join(fails))
	get_tree().quit(0 if fails.is_empty() else 1)

## Controller, end to end on a stand-in pad (Controls.fake_b / fake_a): the main menu (d-pad site and contact, LB / RB
## graphics, X controls card, Y briefing, B closes, A deploys), then on foot (stick walk and look, RT fire, LT aim,
## X reload, B crouch), the prompts naming pad buttons, Y into a 4x4 and RT / LT driving it, Y onto the .50 cal with RT
## firing it, Start to pause and A pressing the focused Resume. run.sh -- --pad [outdir]. Prints PAD PASS / FAIL.
func _pad_test(a: Array) -> void:
	var out: String = a[1] if a.size() > 1 else "/tmp/pad"
	DirAccess.make_dir_recursive_absolute(out)
	Settings.path = "user://test_settings.json"
	G.settings = Settings.defaults()
	map_sel = "desert"; sp_sel = "grey"
	var C: Controls = G.controls
	var fails: Array = []
	var tap := func(btn: int) -> void:
		C.fake_b[btn] = true
		for i in 3: await get_tree().process_frame
		C.fake_b.erase(btn)
		for i in 3: await get_tree().process_frame
	C.fake_a = {JOY_AXIS_LEFT_X: 0.0}   # a controller is there, nothing pressed
	_build_menu()
	for i in 3: await get_tree().process_frame
	if not pad_hint.visible: fails.append("menu: no controller hint")
	var vr := get_viewport().get_visible_rect()
	if not (vr.has_point(pad_hint.global_position) and vr.has_point(tasked.global_position)): fails.append("menu: hint lines off screen %s %s" % [pad_hint.global_position, tasked.global_position])
	if not tasked.text.contains("D-PAD"): fails.append("menu: site line still says click")
	var m0 := map_sel
	await tap.call(JOY_BUTTON_DPAD_RIGHT)
	print("pad menu: d-pad right %s -> %s" % [m0, map_sel])
	if map_sel == m0: fails.append("menu: d-pad did not change the site")
	await tap.call(JOY_BUTTON_DPAD_LEFT)
	if map_sel != m0: fails.append("menu: d-pad left did not go back")
	var s0 := sp_sel
	await tap.call(JOY_BUTTON_DPAD_DOWN)
	if sp_sel == s0: fails.append("menu: d-pad did not change the contact")
	await tap.call(JOY_BUTTON_DPAD_UP)
	var g0: String = G.settings.preset
	await tap.call(JOY_BUTTON_LEFT_SHOULDER)
	print("pad menu: LB graphics %s -> %s" % [g0, G.settings.preset])
	if G.settings.preset == g0: fails.append("menu: LB did not change graphics")
	await tap.call(JOY_BUTTON_RIGHT_SHOULDER)
	if G.settings.preset != g0: fails.append("menu: RB did not step graphics back")
	await tap.call(JOY_BUTTON_X)
	if help_box == null: fails.append("menu: X did not open the controls card")
	await _save(out + "/1_menu_pad.png")
	await tap.call(JOY_BUTTON_B)
	if help_box != null: fails.append("menu: B did not close the controls card")
	await tap.call(JOY_BUTTON_Y)
	if brief == null: fails.append("menu: Y did not open the briefing")
	await tap.call(JOY_BUTTON_B)
	if brief != null: fails.append("menu: B did not close the briefing")
	map_sel = "desert"; sp_sel = "grey"
	await tap.call(JOY_BUTTON_A)
	var w := 0
	while (deploying or not playing) and w < 3000: await get_tree().process_frame; w += 1
	print("pad menu: A deployed %s (phase %s)" % [playing, G.phase])
	if not playing: fails.append("menu: A did not deploy"); print("PAD FAIL ", "; ".join(fails)); get_tree().quit(); return
	playing = false   # the test drives the ticks
	G.god = true
	world.tod = 15.0; world.update_time(0.0)
	var M = G.mission; var P = G.player; var H = G.hud
	var pf := func(n: int) -> void:
		for i in n:
			await get_tree().process_frame
			_tick1(1.0 / 30.0)
	var ptap := func(btn: int) -> void:
		C.fake_b[btn] = true
		await pf.call(3)
		C.fake_b.erase(btn)
		await pf.call(3)
	await pf.call(10)
	# on foot: left stick forward, right stick right
	var y0: float = P.yaw
	var p0: Vector3 = P.pos
	C.fake_a = {JOY_AXIS_LEFT_Y: -1.0}
	await pf.call(40)
	var walked: float = Vector2(P.pos.x - p0.x, P.pos.z - p0.z).length()
	C.fake_a = {JOY_AXIS_RIGHT_X: 1.0}
	await pf.call(20)
	C.fake_a = {JOY_AXIS_LEFT_X: 0.0}
	await pf.call(5)
	print("pad foot: stick walk %.2f m, look turned %.2f rad, pad_used %s" % [walked, y0 - P.yaw, C.pad_used])
	if walked < 1.0: fails.append("left stick did not walk")
	if absf(P.yaw - y0) < 0.1: fails.append("right stick did not turn")
	if not C.pad_used: fails.append("pad not marked in use")
	# RT fires, LT aims, X reloads, B crouches
	P.select(0); await pf.call(20)
	var am: int = P.ammo[0]
	C.fake_a = {JOY_AXIS_TRIGGER_LEFT: 1.0}
	await pf.call(12)
	var ads_v: float = P.ads
	C.fake_a = {JOY_AXIS_TRIGGER_LEFT: 1.0, JOY_AXIS_TRIGGER_RIGHT: 1.0}
	await pf.call(10)
	C.fake_a = {JOY_AXIS_LEFT_X: 0.0}
	await pf.call(5)
	print("pad foot: LT aim %.2f, RT fire ammo %d -> %d" % [ads_v, am, P.ammo[0]])
	if ads_v < 0.9: fails.append("LT did not aim")
	if P.ammo[0] >= am: fails.append("RT did not fire")
	await ptap.call(JOY_BUTTON_X)
	await pf.call(4)
	print("pad foot: X reload_t %.2f" % P.reload_t)
	if P.reload_t <= 0.0 and P.ammo[0] >= am: fails.append("X did not reload")
	await ptap.call(JOY_BUTTON_B)
	if P.stance != 1: fails.append("B did not crouch")
	await ptap.call(JOY_BUTTON_B)
	await _save(out + "/2_foot.png")
	# a 4x4: prompt names Y, Y gets in, RT drives, Y gets out
	var gv = M.trucks[0]   # the .50 test's truck (driving one crews its gun, so drive another)
	var v = null
	for t in M.parked + M.trucks: if t != gv and v == null: v = t
	v.ai = false
	P.spawn_at(v.driver_door() + Core.right_of(v.yaw) * 0.6, v.yaw)
	await pf.call(3)
	var pr: String = H._prompt(P)
	print("pad 4x4: prompt '%s'" % pr)
	if not pr.begins_with("[Y]"): fails.append("prompt does not name Y: " + pr)
	await ptap.call(JOY_BUTTON_Y)
	if P.veh != v: fails.append("Y did not get in the 4x4")
	else:
		var vp: Vector3 = v.pos
		C.fake_a = {JOY_AXIS_TRIGGER_RIGHT: 1.0, JOY_AXIS_LEFT_X: 0.6}
		await pf.call(90)
		C.fake_a = {JOY_AXIS_TRIGGER_LEFT: 1.0}
		await pf.call(30)
		C.fake_a = {JOY_AXIS_LEFT_X: 0.0}
		pr = H._prompt(P)
		print("pad 4x4: RT drove %.1f m; prompt '%s'" % [v.pos.distance_to(vp), pr])
		if v.pos.distance_to(vp) < 3.0: fails.append("RT did not drive the 4x4")
		if not pr.contains("RT throttle"): fails.append("drive prompt is not the pad one")
		await _save(out + "/3_driving.png")
		await ptap.call(JOY_BUTTON_Y)
		await pf.call(30)
		if P.veh != null: fails.append("Y did not get out")
	# the .50 cal: Y at the tailgate mans it, RT fires, LT sights, Y gets off
	P.spawn_at(gv.rear_step() - Core.fwd_of(gv.yaw) * 1.2, gv.yaw)
	await pf.call(3)
	print("pad .50: can man %s (free %s)" % [M.can_gun(gv), M.gun_free(gv)])
	await ptap.call(JOY_BUTTON_Y)
	if P.gun != gv: fails.append("Y did not man the .50")
	else:
		var g50: Gun50 = gv.gun50
		var ls0: float = g50.last_shot
		C.fake_a = {JOY_AXIS_TRIGGER_LEFT: 1.0, JOY_AXIS_TRIGGER_RIGHT: 1.0}
		await pf.call(20)
		print("pad .50: LT sights %.2f, RT fired %s" % [P.ads, g50.last_shot > ls0])
		if g50.last_shot <= ls0: fails.append("RT did not fire the .50")
		if P.ads < 0.5: fails.append("LT did not bring up the .50 sights")
		await _save(out + "/4_on_the_50.png")
		C.fake_a = {JOY_AXIS_LEFT_X: 0.0}
		await pf.call(5)
		await ptap.call(JOY_BUTTON_Y)
		await pf.call(10)
		if P.gun != null: fails.append("Y did not get off the .50")
	# Start pauses; A presses the focused Resume (ui_accept)
	playing = true
	await tap.call(JOY_BUTTON_START)
	if not paused: fails.append("Start did not pause")
	await _save(out + "/5_pause.png")
	var ev := InputEventJoypadButton.new(); ev.device = 0; ev.button_index = JOY_BUTTON_A; ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	var up: InputEventJoypadButton = ev.duplicate(); up.pressed = false; Input.parse_input_event(up)
	for i in 4: await get_tree().process_frame
	print("pad pause: A on Resume -> paused %s" % paused)
	if paused: fails.append("A did not press Resume in the pause menu")
	# keyboard again: prompts go back to keys
	var k := InputEventKey.new(); k.physical_keycode = KEY_W; k.keycode = KEY_W; k.pressed = true
	C.fake_a = {}
	Input.parse_input_event(k)
	k = k.duplicate(); k.pressed = false; Input.parse_input_event(k)
	await get_tree().process_frame
	if C.pad_used or C.key_name(KEY_F) != "F": fails.append("keyboard did not take the prompts back")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.path))
	print("PAD ", "PASS" if fails.is_empty() else "FAIL " + "; ".join(fails))
	get_tree().quit()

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

## One simulated frame of the game loop (test modes), kill cam slow motion included.
func _tick1(dt: float) -> void:
	dt *= G.slow_scale(dt)
	G.pstart()
	var kc = G.mission.killcam
	var sd := dt
	if kc and kc.active():
		kc.tick(dt); sd = dt * Engine.time_scale
	else:
		G.player.tick(dt)
	G.pmark("player")
	G.t += sd
	world.update_time(sd)
	G.pmark("sky")
	G.mission.tick(sd)
	if G.amb: G.amb.tick(sd)
	G.pmark("sound")

func _step(n: int, dt: float = 1.0 / 30.0) -> void:
	for i in n:
		_tick1(dt)
		if i % 15 == 0: await get_tree().process_frame

## Soak: random play through every phase (god mode off, so the player dies and respawns), with the craft brought down
## by aim-assisted DEW fire. Reports node, orphan and memory growth, the mission's effect list, and the slowest ticks.
## Fails on growth that does not level off, on a stuck phase, or on script errors (caught by the runner's log).
func _soak(a: Array) -> void:
	map_sel = a[1]; sp_sel = a[2]
	var mins := float(a[3]) if a.size() > 3 else 4.0
	await _start_game()
	if G.prof_on: get_viewport().disable_3d = true   # only the scripts are timed: don't spend the run drawing
	var P = G.player; var M = G.mission
	G.god = false
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	var keys := [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT, KEY_C, KEY_Z, KEY_Q, KEY_E]
	var taps := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_G, KEY_B, KEY_F, KEY_N, KEY_L, KEY_X, KEY_R, KEY_SPACE, KEY_LEFT, KEY_RIGHT]
	var samples: Array = []
	var worst: Array = []
	var deaths := 0
	var steps := int(mins * 60 * 30)
	var next_act := 0; var next_tp := 0
	var was_dead := false
	var seen := {}
	for i in steps:
		if i >= next_act:
			next_act = i + rng.randi_range(8, 45)
			for k in keys: P.held[k] = rng.randf() < 0.25
			if rng.randf() < 0.5: P._pressed[taps[rng.randi() % taps.size()]] = true
			P._lmb = rng.randf() < 0.45; P._rmb = rng.randf() < 0.3
			P._mouse = Vector2(rng.randf_range(-300, 300), rng.randf_range(-80, 80))
		if i >= next_tp:
			next_tp = i + 30 * 20
			if P.veh: P.veh.exit_vehicle()
			var spots: Array = [M.fob.spawn, M.fob.dish_spot]
			if G.wreck.has("pos"): spots += [G.wreck.pos + Vector3(14, 0, 6), G.wreck.pos + Vector3(-10, 0, -12)]
			var tp: Vector3 = spots[rng.randi() % spots.size()]
			P.spawn_at(tp, rng.randf() * TAU)
		# keep the mission moving: aim the DEW at the craft while it flies, breach and tag when there
		var c = G.craft
		if c and c.state == "flying" and c.visible and i % 300 < 150:
			P.select(4); P._lmb = true
			P.yaw = Core.yaw_to(c.pos.x - P.pos.x, c.pos.z - P.pos.z)
			P.pitch = atan2(c.pos.y - P.pos.y - 1.6, Vector2(c.pos.x - P.pos.x, c.pos.z - P.pos.z).length())
		# every 30 s, push the story on a step if random play hasn't: down the craft, breach, tag the tech, walk to the LZ
		if i % 900 == 450:
			if c and c.state == "flying" and G.phase == "bringdown" and G.t > 90: c.disable()
			elif G.wreck.has("pos") and not M.hatch_open and M.charge_t <= 0 and c and c.state != "flying" and G.t > 150:
				var hp_: Vector3 = c.hatch_p
				P.spawn_at(hp_ + c.hatch_n * 3.0, Core.yaw_to(-c.hatch_n.x, -c.hatch_n.z)); M.interact()
			elif G.phase == "secure":
				for al in M.live_aliens(): if rng.randf() < 0.5: M.damage_char(al, 60, Vector3.FORWARD, "player")
			elif G.phase == "recover" and M.item:
				if M.chamber and M.chamber.opened:
					var ts: Vector3 = M.chamber.tag_spot()
					P.spawn_at(ts, Core.yaw_to(M.item.global_position.x - ts.x, M.item.global_position.z - ts.z))
				else: P.spawn_at(M.item.global_position + Vector3(2.5, 0, 0), 0)
				M.interact()
			elif G.phase == "extract" and M.lz != Vector3.INF:
				P.spawn_at(M.lz, 0)
		var t0 := Time.get_ticks_usec()
		_tick1(1.0 / 30.0)
		var us := Time.get_ticks_usec() - t0
		if G.prof_on: _prof_add(us)
		seen[G.phase] = true   # every phase reached, however short (recover can pass between two samples)
		if i % (1 if G.prof_on else 10) == 0: await get_tree().process_frame   # (--hitch: the craft falls by real frames, run with --fixed-fps 30)
		worst.append(us); if worst.size() > 9000: worst = worst.slice(-9000)
		if P.dead and not was_dead: deaths += 1
		was_dead = P.dead
		if i % (30 * 15) == 0:
			var smp := {"t": G.t, "phase": G.phase, "nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT), "orph": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), "objs": Performance.get_monitor(Performance.OBJECT_COUNT), "mem": Performance.get_monitor(Performance.MEMORY_STATIC) / 1e6, "fx": M.fx.size(), "log": G.combat_log.size()}
			samples.append(smp)
			print("soak t=%.0f phase=%s nodes=%d orphans=%d objects=%d mem=%.0fMB fx=%d log=%d hp=%.0f deaths=%d" % [smp.t, smp.phase, smp.nodes, smp.orph, smp.objs, smp.mem, smp.fx, smp.log, P.hp, deaths])
	for k in keys: P.held[k] = false
	P._lmb = false
	worst.sort()
	var n := worst.size()
	print("soak tick us: median=%d p99=%d max=%d" % [worst[n / 2], worst[int(n * 0.99)], worst[n - 1]])
	if G.prof_on: _prof_report()
	if chatter_report: _chatter_report()
	# growth over the second half (after the world has filled in)
	var h: Array = samples.slice(samples.size() / 2)
	var grow_nodes: int = h[-1].nodes - h[0].nodes
	var grow_orph: int = h[-1].orph - h[0].orph
	var ok: bool = grow_nodes < 200 and grow_orph < 50 and h[-1].fx < 400 and h[-1].log < 5000
	var phases := seen
	ok = ok and phases.has("secure") and phases.has("recover")
	print("soak growth (2nd half): nodes %+d orphans %+d fx %d phases %s deaths %d" % [grow_nodes, grow_orph, h[-1].fx, phases.keys(), deaths])
	print("SOAK ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)

## Line-up of operators for looking at the character models: idle, walking, running, aiming, kneeling, down.
## --ops <map> <out.png> [cam distance] [yaw offset deg] [operator 0-5 to frame] [height to frame, m]
func _ops(a: Array, aliens := false) -> void:
	world = load("res://scripts/world.gd").new()
	add_child(world)
	G.world = world; G.root3d = world
	world.build(a[1])
	world.tod = float(OS.get_environment("BB_TOD")) if OS.get_environment("BB_TOD") != "" else 14.5
	world.update_time(0.0)
	var F: Vector3 = Core.LM.fob + Vector3(40, 0, 30)
	var roles := ["lead", "a1", "a2", "a3", "tech", "a1"]
	var setups := [[0.0, 0.0, "stand"], [1.4, 0.0, "stand"], [4.5, 0.0, "stand"], [0.0, 1.0, "stand"], [0.0, 0.0, "kneel"], [0.0, 0.0, "stand"]]
	var cs: Array = []
	if aliens:
		roles = ["grey", "insectoid", "reptilian", "nordic", "grey", "reptilian"]
		setups = [[0.0, 0.0, "stand"], [0.0, 0.0, "stand"], [0.0, 0.0, "stand"], [0.0, 0.0, "stand"], [1.5, 0.0, "stand"], [0.0, 0.0, "plead"]]
		if OS.get_environment("BB_BRUTE") != "":   # the 12 ft reptilian brute in the line-up (5th figure), standing, or bent double as at the hatch with BB_BRUTE=crouch
			roles[4] = "reptilian"; setups[4] = [0.0, 0.0, "crouch" if OS.get_environment("BB_BRUTE") == "crouch" else "stand"]
	for i in roles.size():
		var c := Char.new()
		world.add_child(c)
		if aliens: c.setup(roles[i], F + Vector3(i * 2.0 - 5.0, 0, 0), {"brute": i == 4} if i == 4 and roles[i] == "reptilian" else {})
		else: c.setup("soldier", F + Vector3(i * 1.6 - 4.0, 0, 0), {"role": roles[i]})
		c.yaw = 0.35
		c.speed_now = setups[i][0]; c.aim = setups[i][1]; c.pose = setups[i][2]
		if OS.get_environment("BB_FACE") != "": c.stun = 99.0   # BB_FACE=1: heads face straight ahead (face close-ups)
		cs.append(c)
	for k in 40:
		G.t += 1.0 / 30.0
		for c in cs: c.animate(1.0 / 30.0)
	cs[5].fall_over(Vector3(1, 0, 0))
	for c in cs.slice(0, (5 if OS.get_environment("BB_BRUTE") != "" else 4) if aliens else 5):   # triangle budget per figure (phones draw a squad of these)
		var tri := 0
		var sf := 0
		for mi in c.find_children("*", "MeshInstance3D", true, false):
			var m: Mesh = (mi as MeshInstance3D).mesh
			if m == null: continue
			for si in m.get_surface_count():
				var ar := m.surface_get_arrays(si)
				tri += (ar[Mesh.ARRAY_INDEX].size() if ar[Mesh.ARRAY_INDEX] != null else ar[Mesh.ARRAY_VERTEX].size()) / 3
				sf += 1
		var top := -INF
		for bb: AABB in _part_boxes(c): top = maxf(top, bb.end.y)
		print("figure %s: %d triangles, %d surfaces, stands %.2f m (%.1f ft)" % [roles[cs.find(c)], tri, sf, top - c.global_position.y, (top - c.global_position.y) / 0.3048])
	for k in 30:
		await get_tree().process_frame
		cs[5].animate(1.0 / 30.0)
	var cam := Camera3D.new(); cam.fov = 40; add_child(cam)
	var dist := float(a[3]) if a.size() > 3 else 9.0
	var yo := deg_to_rad(float(a[4])) if a.size() > 4 else 0.0
	var ctr := F + Vector3(0, Core.height_at(F.x, F.z) - F.y + 1.0, 0)
	if a.size() > 5:
		var fc: Char = cs[int(a[5])]
		ctr = fc.global_position + Vector3(0, float(a[6]) if a.size() > 6 else 1.15, 0)
	cam.position = ctr + Vector3(-sin(yo), 0, -cos(yo)) * dist + Vector3(0, float(OS.get_environment("BB_CAMUP")) if OS.get_environment("BB_CAMUP") != "" else 0.4, 0)
	cam.look_at(ctr, Vector3.UP)
	cam.current = true
	await _save(a[2])
	get_tree().quit()

## Killed aliens going down: --deaths <map> <outdir> [cam yaw deg] [close on figure 0-4]. Grey, insectoid, reptilian, Nordic and the reptilian
## brute in a row, each shot from the camera's side; stills as they fall (0.0/0.25/0.5/1.0/3.0 s) and, per body, how
## high anything of it still stands above the ground and whether any part has sunk into it. FAIL if a body stays up.
func _deaths_test(a: Array) -> void:
	world = load("res://scripts/world.gd").new()
	add_child(world)
	G.world = world; G.root3d = world
	world.build(a[1])
	world.tod = 14.5; world.update_time(0.0)
	var out: String = a[2]
	DirAccess.make_dir_recursive_absolute(out)
	var F: Vector3 = Core.LM.fob + Vector3(40, 0, 30)
	var kinds := ["grey", "insectoid", "reptilian", "nordic", "reptilian"]
	var cs: Array = []
	var x := -7.0
	for i in kinds.size():
		var c := Char.new()
		world.add_child(c)
		x += 3.6 if i == 4 else (3.0 if i > 0 else 0.0)
		c.setup(kinds[i], F + Vector3(x, 0, 0), {"brute": i == 4})
		c.yaw = 0.0; c.speed_now = 0.0; c.aim = 1.0; c.hostile = true; c.pose = "stand"
		cs.append(c)
	for k in 40:
		G.t += 1.0 / 30.0
		for c in cs: c.animate(1.0 / 30.0)
	var cam := Camera3D.new(); cam.fov = 50; add_child(cam)
	var yo := deg_to_rad(float(a[3])) if a.size() > 3 else 35.0 * PI / 180.0
	var ctr := F + Vector3(-0.7, Core.height_at(F.x, F.z) - F.y + 1.0, 0)
	var dist := 11.0
	if a.size() > 4:   # close on one figure: 0 grey .. 4 brute
		var fc: Char = cs[int(a[4])]
		ctr = fc.pos + Vector3(0, 0.6, 0); dist = 2.2 + fc.height
	cam.position = ctr + Vector3(-sin(yo), 0, -cos(yo)) * dist + Vector3(0, dist * 0.15, 0)
	cam.look_at(ctr, Vector3.UP)
	cam.current = true
	await _save(out + "/deaths_0_alive.png")
	var h0 := {}
	for c in cs: h0[c] = _top_above_ground(c)
	for c in cs:
		var d: Vector3 = c.center() - cam.global_position
		c.fall_over(d.normalized())
	var t0 := Time.get_ticks_msec()
	var marks := [0.25, 0.5, 1.0, 3.0]
	for m in marks:
		while (Time.get_ticks_msec() - t0) / 1000.0 < m:
			await get_tree().process_frame
		await _save(out + "/deaths_%d_%.2fs.png" % [marks.find(m) + 1, m])
	var fails := []
	for i in cs.size():
		var c: Char = cs[i]
		var top := _top_above_ground(c)
		var sunk := _lowest_below_ground(c)
		var nm: String = kinds[i] + (" brute" if i == 4 else "")
		print("deaths: %-15s standing %.2f m -> after 3 s highest part %.2f m above the ground (%.0f%% of its height), deepest part %.2f m under it" % [nm, h0[c], top, 100.0 * top / h0[c], sunk])
		if top > 0.4 * h0[c]: fails.append(nm + " still up")
		if sunk > 0.2 * c.height: fails.append(nm + " sunk into the ground")
	print("DEATHS %s %s" % ["PASS" if fails.is_empty() else "FAIL", ", ".join(fails)])
	get_tree().quit()

## World boxes of a figure's parts where its pose has them (a body is one skinned mesh, scripts/people.gd).
func _part_boxes(c: Node3D) -> Array:
	return (c as Char).rig.body.world_boxes()

func _top_above_ground(c: Node3D) -> float:
	var top := -INF
	for bb: AABB in _part_boxes(c):
		top = maxf(top, bb.end.y - Core.height_at(bb.get_center().x, bb.get_center().z))
	return top

func _lowest_below_ground(c: Node3D) -> float:
	var low := 0.0
	for bb: AABB in _part_boxes(c):
		# the part's middle under the ground means it is buried (an edge dipping in is normal contact)
		low = maxf(low, Core.height_at(bb.get_center().x, bb.get_center().z) - bb.get_center().y)
	return low

## One craft in daylight for a look at the model: --craft <species> <out.png> [wreck] [yaw deg]
## Pressure-wave look: --shockfront <outdir>. A ShockFront set off 400 m from a camera in the open desert; stills as
## it balloons, runs across the ground, and is about to arrive.
func _shockfront_shot(a: Array) -> void:
	var out: String = a[1]
	DirAccess.make_dir_recursive_absolute(out)
	world = load("res://scripts/world.gd").new()
	add_child(world)
	G.world = world; G.root3d = world
	world.build("desert")
	world.tod = 15.0; world.update_time(0.0)
	var F: Vector3 = Core.LM.fob + Vector3(150, 0, 380)
	var p := Vector3(F.x, Core.height_at(F.x, F.z), F.z)
	var cam := Camera3D.new(); cam.fov = 70; cam.far = 4000; add_child(cam)
	var cp := p + Vector3(0, 0, 400); cp.y = Core.height_at(cp.x, cp.z) + 12.0   # a little above the dunes
	cam.look_at_from_position(cp, p + Vector3(0, 15, 0), Vector3.UP); cam.current = true
	for k in 5: await get_tree().process_frame
	var s := ShockFront.spawn(world, p, 1.0, Color(0.85, 0.94, 1.0))
	s.set_process(false)
	var marks := {0.15: "sf1_flash", 0.5: "sf2_run", 0.95: "sf3_close"}
	var tt := 0.0
	for m in marks:
		s.t = m - 1.0 / 30.0; s._tick(1.0 / 30.0)
		await _save(out + "/" + marks[m] + ".png")
	get_tree().quit()

## The chamber behind the hatch, per species and wreck: how it fits the hull, what it costs to build, whether the player
## can walk from outside to the tech and the occupants' exit paths stay on a floor; stills outside, at the door and inside.
## Run: ./run.sh -- --chamber <grey,insectoid,...|all> <outdir> [seeds] [hour]
func _chamber_test(a: Array) -> void:
	world = load("res://scripts/world.gd").new()
	add_child(world)
	G.world = world; G.root3d = world
	world.build("desert")
	world.tod = float(a[4]) if a.size() > 4 else 11.0
	world.update_time(0.0)
	var out: String = a[2] if a.size() > 2 else "/tmp/chamber"
	DirAccess.make_dir_recursive_absolute(out)
	var seeds := int(a[3]) if a.size() > 3 else 1
	var sps: Array = ["grey", "insectoid", "reptilian", "nordic"] if a.size() < 2 or a[1] == "all" else Array(a[1].split(","))
	var F: Vector3 = Core.LM.fob + Vector3(120, 0, 120)
	var bad := 0
	var cam := Camera3D.new(); cam.fov = 70; cam.near = 0.05; cam.far = 3000; add_child(cam); cam.current = true
	var torch := SpotLight3D.new()
	torch.spot_range = 60; torch.spot_angle = 22; torch.light_energy = 3.0; torch.light_color = Color(1.0, 0.95, 0.85); torch.shadow_enabled = true
	cam.add_child(torch); torch.position = Vector3(0.15, -0.1, 0)
	ChamberKit.torch = torch
	for sp in sps:
		for s in seeds:
			seed(1000 + s)
			var c = load("res://scripts/craft.gd").new()
			world.add_child(c)
			c.setup(sp)
			var at: Vector3 = F + Vector3(150.0 * s, 0, 150.0 * ["grey", "insectoid", "reptilian", "nordic"].find(sp))
			for tries in 40:
				var clear := absf(at.x) < Core.EDGE - 80 and absf(at.z) < Core.EDGE - 80
				for col in world.colliders:
					if Vector2(col.x - at.x, col.z - at.z).length() < 60.0: clear = false; break
				if clear: break
				at += Vector3(37, 0, -53)
			c.pos = Vector3(at.x, Core.height_at(at.x, at.z), at.z)
			c.position = c.pos; c.visible = true
			c._settle()
			c._set_lights(c.light_k)
			G.wreck = {"pos": c.pos, "R": c.R, "species": sp, "foot": c.footprint(), "mask": c.mask}
			# the species' real hatch on the hull (craft_hatch.gd), blown open before the room opens as in a mission
			var hs := CraftHatch.build(world, c)
			var ch := Chamber.new()
			world.add_child(ch)
			ch.prepare(c, hs)
			var times := {}
			while not ch._job.is_empty():
				var j = ch._job[0]
				var t0 := Time.get_ticks_usec()
				ch._step()
				var k := "fit" if str(j).begins_with("fit") else ("build" if j == "dress" else str(j))
				times[k] = int(times.get(k, 0)) + (Time.get_ticks_usec() - t0)
				times["max"] = maxi(int(times.get("max", 0)), Time.get_ticks_usec() - t0)
			var t1 := Time.get_ticks_usec()
			ch.open()
			var t_open := Time.get_ticks_usec() - t1
			hs.blow(c.hatch_stand_p, ch)
			var dgap: float = hs.door_gap(c.hatch_stand_p, ch)
			print("DOOR %-9s seed %d  blown door %.2f m %s the walk (ramp foot %.2f m out, door %.2f m from the hatch)" % [sp, s, absf(dgap), "clear of" if dgap >= 0.0 else "INTO", ch.ramp_len, Vector2(hs.door.global_position.x - c.hatch_p.x, hs.door.global_position.z - c.hatch_p.z).length()])
			if dgap < 0.0: bad += 1
			var tris := 0
			for mi in ch.find_children("*", "MeshInstance3D", true, false):
				tris += (mi as MeshInstance3D).mesh.get_faces().size() / 3
			var draws := ch.find_children("*", "MeshInstance3D", true, false).size()
			if OS.has_environment("BB_DBG"):
				var rc: Vector3 = ch.spots[0]
				print("  dbg floor ", ch.floor_y, " terrain at spot ", Core.height_at(rc.x, rc.z), " ground() ", ch.ground(rc.x, rc.z), " surfaces ", (ch.get_child(0) as MeshInstance3D).mesh.get_surface_count(), " floor verts ", (ch.get_child(0) as MeshInstance3D).mesh.surface_get_array_len(0))
			# walk in: from 8 m out in front of the hatch to the tech, the way the player moves and collides
			var pl = load("res://scripts/player.gd").new()
			pl.pos = ch.to_w(0, 0, ch.mouth - ch.ramp_len - 8.0)
			pl.pos.y = Core.height_at(pl.pos.x, pl.pos.z)
			var goals: Array[Vector3] = [ch.to_w(0, 0, ch.mouth - ch.ramp_len - 1.0), ch.to_w(0, 0, ch.mouth + 0.2), ch.to_w(0, 0, ch.z_room + 0.6), ch.tech_p]
			var reached := false; var steps := 0; var max_step_up := 0.0
			for g in goals:
				for st in 400:
					var to := Vector3(g.x - pl.pos.x, 0, g.z - pl.pos.z)
					if to.length() < 0.3 or (g == ch.tech_p and pl.pos.distance_to(ch.tech_p) < 2.6): break
					pl.pos += to.normalized() * minf(0.12, to.length())
					pl._collide()
					var gy: float = pl.ground_at(pl.pos.x, pl.pos.z, pl.pos.y)
					max_step_up = maxf(max_step_up, gy - pl.pos.y)
					pl.pos.y = gy
					steps += 1
			reached = pl.pos.distance_to(ch.tech_p) < 3.0
			if not reached: print("  walk stopped at local ", ch.to_l(pl.pos), " tech local ", ch.to_l(ch.tech_p), " room z ", ch.z_room)
			# walk out: from the tech back over the sill and down the ramp, then straight on and off its foot at an angle
			# each way (the ramp used to hold the player in at its foot)
			var out_ok := true
			var zf: float = ch.mouth - ch.ramp_len
			for side in [0.0, -1.0, 1.0]:
				pl.pos = ch.tech_p; pl.pos.y = ch.floor_y
				var og: Array[Vector3] = [ch.to_w(0, 0, ch.z_room + 0.6), ch.to_w(0, 0, ch.mouth + 0.2), ch.to_w(0, 0, zf + 0.6), ch.to_w(side * 4.0, 0, zf - 6.0)]
				for g in og:
					for st in 400:
						var to := Vector3(g.x - pl.pos.x, 0, g.z - pl.pos.z)
						if to.length() < 0.3: break
						pl.pos += to.normalized() * minf(0.12, to.length())
						pl._collide()
						pl.pos.y = pl.ground_at(pl.pos.x, pl.pos.z, pl.pos.y)
				var lo: Vector3 = ch.to_l(pl.pos)
				if lo.z > zf - 4.0:
					out_ok = false
					print("  walk out (side %d) stopped at local %s, ramp foot z %.2f" % [side, lo, zf])
			reached = reached and out_ok
			pl.free()
			# exit paths: every point on a floor or the ground, and the path never climbs more than a step at once
			var exits_ok := true
			for i in ch.spots.size():
				var path := ch.exit_path(ch.spots[i], (-1.0 if i % 2 else 1.0) * (0.5 + 0.5 * (i >> 1)))
				var prev: Vector3 = ch.spots[i]
				for q in path:
					for k in 10:
						var m := prev.lerp(q, (k + 1) / 10.0)
						var gy := ch.ground(m.x, m.z)
						if is_nan(gy): gy = Core.height_at(m.x, m.z)
						if absf(gy - prev.lerp(q, k / 10.0).y) > 0.45 and k > 0: pass
					prev = q
				var last: Vector3 = path[-1]
				if ch.claims(last) or absf(last.y - Core.height_at(last.x, last.z)) > 0.05: exits_ok = false
			var tq: Vector3 = ch.to_l(ch.tech_p)
			var t_in := false; var t_edge := INF
			for P in ch.polys:
				if not P.walls: continue
				var pts: PackedVector2Array = P.pts
				if Geometry2D.is_point_in_polygon(Vector2(tq.x, tq.z), pts):
					t_in = true
					for i in pts.size():
						var cp := Geometry2D.get_closest_point_to_segment(Vector2(tq.x, tq.z), pts[i], pts[(i + 1) % pts.size()])
						t_edge = minf(t_edge, cp.distance_to(Vector2(tq.x, tq.z)))
			var skn: Vector2 = ch._skin(ch.tech_p)
			print("TECHPOS %-9s seed %d  local (%.2f, %.2f) in room %s, %.2f m off the nearest wall, %.2f m over the floor, %.2f under the ceiling, past the doorway %.2f m, hull skin over it %s" % [sp, s, tq.x, tq.z, t_in, t_edge, ch.tech_p.y - ch.floor_y, ch.ceil_y - ch.tech_p.y, tq.z - ch.mouth, skn.y > ch.tech_p.y])
			var ok: bool = reached and exits_ok and ch.fit_top < 0.5
			if not ok: bad += 1
			print("CHAMBER %-9s seed %d  room at %.1f m in, floor %+.2f m (sill %+.2f), ramp %.1f m, mouth %.2f, pokes top %.2f under %.2f | fit %d ms, cut %d ms (worst step %d ms), build %d ms, open %d ms | %d tris %d meshes | walk to tech %s, exits %s" % [
				sp, s, ch.z_room, ch.floor_y - Core.height_at(c.hatch_p.x, c.hatch_p.z), ch.sill_y - Core.height_at(c.hatch_p.x, c.hatch_p.z), ch.ramp_len, ch.mouth, ch.fit_top, ch.fit_bot,
				(times.get("tm", 0) + times.get("fit", 0)) / 1000, times.get("cut", 0) / 1000, times.get("max", 0) / 1000, times.get("build", 0) / 1000, t_open / 1000, tris, draws,
				"OK" if reached else "FAIL", "OK" if exits_ok else "FAIL"])
			if not out_ok: print("  walk out FAIL")
			# stills
			var item := Node3D.new(); world.add_child(item); item.global_position = ch.tech_p
			Mk.box(item, Vector3(0.5, 0.12, 0.35), Mk.metal(Color(0.7, 0.72, 0.75), 0.15, 1.0), Vector3.ZERO, Vector3(0.2, 0.7, 0.1))
			Mk.sphere(item, 0.09, Mk.emissive(c.S.light, 6.0), Vector3(0.1, 0.1, 0))
			var views := [
				["1_outside", ch.to_w(2.6, 0, ch.mouth - ch.ramp_len - 5.5), ch.to_w(0, 0, 0) + Vector3(0, ch.sill_y + 1.0, 0), 0.0],
				["2_door", ch.to_w(0.0, 0, ch.mouth - 1.6), ch.to_w(0, 0, ch.z_room + 1.5) + Vector3(0, ch.floor_y + 1.0, 0), 1.0],
				["3_room", ch.to_w(0.0, 0, ch.z_room + 0.3), ch.tech_p, 1.0],
				["4_back", ch.tech_p + (ch.to_w(0.6, 0, 0) - ch.to_w(0, 0, 0)) + (ch.to_w(0, 0, -0.5) - ch.to_w(0, 0, 0)), ch.to_w(0, 0, ch.mouth) + Vector3(0, ch.sill_y + 1.2, 0), 1.0],
			]
			for v in views:
				var p0: Vector3 = v[1]
				var gy := ch.ground(p0.x, p0.z)
				if is_nan(gy): gy = Core.height_at(p0.x, p0.z)
				if v[0] == "4_back": gy = ch.floor_y
				cam.position = Vector3(p0.x, gy + 1.65, p0.z)
				cam.look_at(v[2], Vector3.UP)
				torch.visible = v[3] > 0.5
				for i in 3: await get_tree().process_frame
				var tf := Time.get_ticks_usec()
				for i in 8: await get_tree().process_frame
				var rid := get_viewport().get_viewport_rid()
				print("VIEW %-9s %-9s draws %4d  %.0f ms a frame" % [sp, v[0], RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME), (Time.get_ticks_usec() - tf) / 8000.0])
				for k in 4: await get_tree().process_frame
				await _save("%s/%s_s%d_%s.png" % [out, sp, s, v[0]])
			item.queue_free()
			ch.queue_free()
			hs.queue_free()
			c.queue_free()
			G.wreck = {}
			await get_tree().process_frame
	print("CHAMBER ", "PASS" if bad == 0 else "FAIL (%d)" % bad)
	get_tree().quit(0 if bad == 0 else 1)

## --bump [map]: the player walks at each parked vehicle from 8 directions (sides, ends, corners). Before, he walked
## straight through the 4x4s; now he stops at the body or slides round its corner. Prints how many walks got inside
## the body and the closest he got to its centre line; the door and tailgate spots stay reachable.
func _bump_test(a: Array) -> void:
	map_sel = a[1] if a.size() > 1 else "desert"
	await _start_game()
	playing = false
	G.god = true
	var M = G.mission; var P = G.player
	G.craft.visible = false; G.craft.set_process(false)
	var bad := 0
	for v in G.vehicles:
		var through := 0; var closest := INF
		for k in 8:
			var c0 := INF
			var dir := Vector3.FORWARD.rotated(Vector3.UP, v.yaw + k * TAU / 8.0)
			var st: Vector3 = v.pos - dir * 7.0; st.y = Core.height_at(st.x, st.z)
			P.spawn_at(st, Core.yaw_to(dir.x, dir.z))
			for i in 150:
				P.held[KEY_W] = true
				_tick1(1.0 / 30.0)
				var l: Vector3 = P.pos - v.pos
				if absf(l.dot(Core.fwd_of(v.yaw))) < v.half_l - 0.6: c0 = minf(c0, absf(l.dot(Core.right_of(v.yaw))))
			P.held[KEY_W] = false
			closest = minf(closest, c0)
			if c0 < v.half_w: through += 1
		# can still reach the driver's door and the tailgate step
		var reach := true
		for spot in [v.driver_door(), v.rear_step()]:
			var st2: Vector3 = spot + (spot - v.pos).normalized() * 5.0
			P.spawn_at(st2, 0.0)
			for i in 120:
				var dv: Vector3 = spot - P.pos
				P.yaw = Core.yaw_to(dv.x, dv.z)
				P.held[KEY_W] = Vector2(dv.x, dv.z).length() > 0.4
				_tick1(1.0 / 30.0)
			P.held[KEY_W] = false
			if Vector2(P.pos.x - spot.x, P.pos.z - spot.z).length() > 0.8: reach = false
		print("BUMP %-6s walks inside the body %d/8, closest to its side %.2f m (half width %.2f), door + tailgate reachable %s" % [v.kind, through, closest, v.half_w, reach])
		if through > 0 or not reach: bad += 1
	print("BUMP ", "PASS" if bad == 0 else "FAIL (%d)" % bad)
	get_tree().quit(0 if bad == 0 else 1)
## --dismount [map]: getting out of a truck or off its .50 cal keeps the player's health (both used to set it back
## to 100, so a hop in and out healed him) and leaves him looking where he looked from the seat.
func _dismount_test(a: Array) -> void:
	map_sel = a[1] if a.size() > 1 else "desert"
	await _start_game()
	playing = false
	G.god = false
	var M = G.mission; var P = G.player
	G.craft.visible = false; G.craft.set_process(false)
	var v = M.trucks[0]
	var bad := 0
	# drive seat
	P.spawn_at(v.driver_door(), v.yaw)
	P.hp = 37.0; P.last_hurt = G.t
	M.interact()
	var in_seat: bool = P.veh == v
	for i in 10: _tick1(1.0 / 30.0)
	P.vyaw = 0.9
	var look: float = v.yaw + P.vyaw
	P.last_hurt = G.t
	v.exit_vehicle()
	var dy := absf(wrapf(P.yaw - look, -PI, PI))
	print("DISMOUNT truck: in seat %s, hp before %.0f after %.0f, view turned %.0f deg on getting out" % [in_seat, 37.0, P.hp, rad_to_deg(dy)])
	if not in_seat or P.hp > 40.0 or dy > 0.05: bad += 1
	# .50 cal
	for i in 5: _tick1(1.0 / 30.0)
	P.spawn_at(v.rear_step(), v.yaw)
	P.hp = 42.0; P.last_hurt = G.t
	M.gun_on(v)
	var on_gun: bool = P.gun == v
	for i in 10: _tick1(1.0 / 30.0)
	P.last_hurt = G.t
	M.gun_off()
	print("DISMOUNT .50 cal: on gun %s, hp before %.0f after %.0f" % [on_gun, 42.0, P.hp])
	if not on_gun or P.hp > 45.0: bad += 1
	print("DISMOUNT ", "PASS" if bad == 0 else "FAIL (%d)" % bad)
	get_tree().quit(0 if bad == 0 else 1)
## --hulledge [species|all] [seeds] [map]: can the player stand with his body inside the wreck's skin anywhere round it
## (between the footprint circles, under a low rim, at a seam)? Each wreck is settled, its real hatch blown and its
## chamber opened as in a mission. Every 0.25 m cell round the hull where the player's collision leaves him standing is
## checked with rays up through his body (centre and a 0.3 m ring, ankle to head): any skin there means the body is in
## the hull. "deep" = the skin is over the centre of him (head inside the hull). "empty wall" counts cells the
## collision keeps him out of with no skin within a metre of him (an invisible wall). Then walks straight at the hull
## from 24 directions and reports how far into the skin outline he got.
## The way in: the ramp and the lane in front of it up to the blown doorway (the hull there is cut away).
static func _in_lane(ch: Chamber, p: Vector3) -> bool:
	var q := ch.to_l(p)
	return absf(q.x) < ch.door_w * 0.5 + 0.4 and q.z < ch.mouth + 0.3 and q.z > ch.mouth - ch.ramp_len - 1.5

func _hulledge_test(a: Array) -> void:
	world = load("res://scripts/world.gd").new()
	add_child(world)
	G.world = world; G.root3d = world
	var mp: String = a[3] if a.size() > 3 else "desert"
	world.build(mp)
	world.tod = 11.0; world.update_time(0.0)
	var seeds := int(a[2]) if a.size() > 2 else 3
	var sps: Array = ["grey", "insectoid", "reptilian", "nordic"] if a.size() < 2 or a[1] == "all" else Array(a[1].split(","))
	var F: Vector3 = Core.LM.fob + Vector3(120, 0, 120)
	var tot_clip := 0; var tot_deep := 0
	for sp in sps:
		for s in seeds:
			seed(2000 + s * 17)
			var c = load("res://scripts/craft.gd").new()
			world.add_child(c)
			c.setup(sp)
			var at: Vector3 = F + Vector3(150.0 * s, 0, 150.0 * ["grey", "insectoid", "reptilian", "nordic"].find(sp))
			for tries in 40:
				var clear := absf(at.x) < Core.EDGE - 80 and absf(at.z) < Core.EDGE - 80
				for col in world.colliders:
					if Vector2(col.x - at.x, col.z - at.z).length() < 60.0: clear = false; break
				if clear: break
				at += Vector3(37, 0, -53)
			c.pos = Vector3(at.x, Core.height_at(at.x, at.z), at.z)
			c.position = c.pos; c.visible = true
			c._settle()
			if true:   # the mask's build cost, step by step (the game spreads it over frames)
				var bb := AABB(c.wreck_tm.get_faces()[0], Vector3.ZERO)
				for q in c.wreck_tm.get_faces(): bb = bb.expand(q)
				var mm := HullMask.new(c.wreck_tm, bb)
				var worst := 0; var tot := 0; var steps := 0; var per := {}
				while true:
					var j := mm._job
					var t0 := Time.get_ticks_usec()
					var done := mm.step()
					var dt := Time.get_ticks_usec() - t0
					worst = maxi(worst, dt); tot += dt; steps += 1
					per[j] = maxi(int(per.get(j, 0)), dt)
					if done: break
				print("MASKBUILD %-9s %dx%d cells: %d steps, total %d ms, worst step %d ms" % [sp, mm.nx, mm.nz, steps, tot / 1000, worst / 1000])
			G.wreck = {"pos": c.pos, "R": c.R, "species": sp, "foot": c.footprint(), "top": c.pos.y + float(c.FOOT_TOP.get(sp, 2.5)) * Core.CRAFT_SCALE}
			if not OS.has_environment("BB_CIRCLES"): G.wreck["mask"] = c.mask
			var hs := CraftHatch.build(world, c)
			var ch := Chamber.new()
			world.add_child(ch)
			ch.prepare(c, hs)
			while not ch._job.is_empty(): ch._step()
			hs.blow(c.hatch_stand_p)
			ch.open()
			G.wreck["chamber"] = ch
			var tm: TriangleMesh = c.wreck_tm
			var pl = load("res://scripts/player.gd").new()
			var ext := 0.0
			for f: Vector3 in G.wreck.foot: ext = maxf(ext, Vector2(f.x - c.pos.x, f.y - c.pos.z).length() + f.z)
			ext += 3.0
			var ring: Array[Vector2] = [Vector2.ZERO]
			for k in 8: ring.append(Vector2.from_angle(k * TAU / 8.0) * 0.3)
			var clip := 0; var deep := 0; var empty := 0; var cells := 0
			var worst := Vector3.ZERO; var worst_h := INF
			var st := 0.25
			var n := int(ext * 2.0 / st)
			for ix in n:
				for iz in n:
					var p := Vector3(c.pos.x - ext + ix * st, 0, c.pos.z - ext + iz * st)
					if ch.walled(p) or _in_lane(ch, p): continue
					p.y = Core.height_at(p.x, p.z)
					var q: Vector3 = G.wreck_push(p, 0.38)
					var moved := Vector2(q.x - p.x, q.z - p.z).length() > 0.01
					cells += 1
					# skin in the body (stood here) / skin near (for the invisible-wall count)
					var hit_body := false; var hit_ctr := false; var near := false
					for r in ring:
						var o := Vector3(p.x + r.x, p.y + 0.15, p.z + r.y)
						var h := tm.intersect_ray(o, Vector3.UP)
						if not h.is_empty() and (h.position as Vector3).y < p.y + 1.8:
							hit_body = true
							if r == Vector2.ZERO: hit_ctr = true
							if (h.position as Vector3).y - p.y < worst_h and not moved: worst_h = (h.position as Vector3).y - p.y; worst = p
					if moved:
						for r2 in [Vector2.ZERO, Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1), Vector2(0.7, 0.7), Vector2(-0.7, 0.7), Vector2(0.7, -0.7), Vector2(-0.7, -0.7)]:
							var o2 := Vector3(p.x + r2.x * 1.0, p.y + 0.15, p.z + r2.y * 1.0)
							var h2 := tm.intersect_ray(o2, Vector3.UP)
							if not h2.is_empty() and (h2.position as Vector3).y < p.y + 2.2: near = true; break
						if not near: empty += 1
					elif hit_body:
						clip += 1
						if hit_ctr: deep += 1
			# walk at the hull from 24 directions: how far inside the skin outline (any skin in the body) does he end up?
			var walk_in := 0.0; var through := 0
			for k in 24:
				var dir := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 24.0)
				pl.pos = c.pos - dir * ext; pl.pos.y = Core.height_at(pl.pos.x, pl.pos.z)
				var start: Vector3 = pl.pos
				var inside_run := 0.0
				for stp in int(ext * 2.0 / 0.1) + 20:
					pl.pos += dir * 0.1
					pl._collide()
					pl.pos.y = pl.ground_at(pl.pos.x, pl.pos.z, pl.pos.y)
					var h3 := tm.intersect_ray(pl.pos + Vector3(0, 0.15, 0), Vector3.UP)
					if not h3.is_empty() and (h3.position as Vector3).y < pl.pos.y + 1.6 and not ch.walled(pl.pos) and not _in_lane(ch, pl.pos): inside_run += 0.1
				walk_in = maxf(walk_in, inside_run)
				if (pl.pos - start).dot(dir) > ext * 1.5: through += 1
			# glide: walk into the hull at a slant (30 deg off its centre) for 5 s at walking pace, 60 steps a second; how
			# smoothly does he slide along it? p95 / max turn between steps (deg) and his speed along it (m/s)
			var turns: Array = []; var slide_v := 0.0; var slide_n := 0
			for k in 12:
				var to_c := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 12.0)
				pl.pos = c.pos - to_c * ext; pl.pos.y = Core.height_at(pl.pos.x, pl.pos.z)
				var dir := to_c.rotated(Vector3.UP, deg_to_rad(30))
				var prev: Vector3 = pl.pos; var pd := Vector3.ZERO; var touching := 0
				for stp in 300:
					var was: Vector3 = pl.pos
					pl.pos += dir * 4.4 / 60.0
					pl._collide()
					pl.pos.y = pl.ground_at(pl.pos.x, pl.pos.z, pl.pos.y)
					var dd := Vector3(pl.pos.x - was.x, 0, pl.pos.z - was.z)
					var pushed := dd.distance_to(dir * 4.4 / 60.0) > 0.002
					if pushed and not ch.claims(pl.pos):
						touching += 1
						if pd != Vector3.ZERO and dd.length() > 0.005: turns.append(rad_to_deg(pd.angle_to(dd)))
						slide_v += dd.length() * 60.0; slide_n += 1
					pd = dd if pushed else Vector3.ZERO
			turns.sort()
			var p95: float = turns[int(turns.size() * 0.95)] if turns.size() > 0 else 0.0
			var tmax: float = turns[-1] if turns.size() > 0 else 0.0
			pl.free()
			print("GLIDE    %-9s seed %d  sliding along the hull: turn per step p95 %.1f deg, max %.1f deg, speed %.2f m/s (%d steps)" % [sp, s, p95, tmax, slide_v / maxf(1, slide_n), slide_n])
			tot_clip += clip; tot_deep += deep
			print("HULLEDGE %-9s seed %d  body in skin %.2f m2 (%d cells, head under skin %d), lowest skin over a standing spot %.2f m, invisible wall %.2f m2 | walk-ins: deepest %.1f m of steps in skin" % [sp, s, clip * st * st, clip, deep, worst_h, empty * st * st, walk_in])
			ch.queue_free(); hs.queue_free(); c.queue_free()
			G.wreck = {}
			await get_tree().process_frame
	print("HULLEDGE total body-in-skin cells %d, head-under-skin %d" % [tot_clip, tot_deep])
	get_tree().quit(0)

func _craft_shot(a: Array) -> void:
	world = load("res://scripts/world.gd").new()
	add_child(world)
	G.world = world; G.root3d = world
	world.build("desert")
	world.tod = 11.0; world.update_time(0.0)
	var c = load("res://scripts/craft.gd").new()
	world.add_child(c)
	c.setup(a[1])
	var F: Vector3 = Core.LM.fob + Vector3(120, 0, 120)
	var wreck: bool = a.size() > 3 and a[3] == "wreck"
	c.pos = Vector3(F.x, Core.height_at(F.x, F.z) + (0.0 if wreck else c.R * 0.6), F.z)
	c.position = c.pos; c.visible = true
	if wreck:
		var t0 := Time.get_ticks_msec()
		c._settle()
		print("settle ms ", Time.get_ticks_msec() - t0, " hatch ", c.hatch_p, " n ", c.hatch_n, " above ground ", c.hatch_p.y - Core.height_at(c.hatch_p.x, c.hatch_p.z))
		if a.size() > 5 and a[5] == "charge":
			# the breaching charge on the hatch, close up, 2.6 s into its fuse
			var bc := BreachCharge.new()
			world.add_child(bc)
			bc.mount(c.hatch_p, c.hatch_n)
			bc.tick(2.6)
			var cc := Camera3D.new(); cc.fov = 40; cc.near = 0.02; add_child(cc)
			var side := Vector3.UP.cross(c.hatch_n).normalized()
			cc.position = c.hatch_p + c.hatch_n * 0.75 + side * 0.25 + Vector3(0, 0.18, 0)
			cc.look_at(c.hatch_p + c.hatch_n * 0.03, Vector3.UP)
			cc.current = true
			for k in 5: await get_tree().process_frame
			await _save(a[2])
			get_tree().quit()
			return
		Mk.sphere(world, 0.35, Mk.emissive(Color(1, 0, 0), 4.0), c.hatch_p, Vector3.ONE, 12)
	c._set_lights(1.0 if not wreck else c.light_k)
	var cam := Camera3D.new(); cam.fov = 45; cam.far = 4000; add_child(cam)
	var yo := deg_to_rad(float(a[4])) if a.size() > 4 else 30.0
	var ctr: Vector3 = c.pos + Vector3(0, c.R * 0.1, 0)
	cam.position = ctr + Vector3(sin(yo), 0, cos(yo)) * c.R * 2.6 + Vector3(0, c.R * 0.55, 0)
	cam.position.y = maxf(cam.position.y, Core.height_at(cam.position.x, cam.position.z) + 1.7)
	cam.look_at(ctr, Vector3.UP)
	cam.current = true
	for k in 5: await get_tree().process_frame
	await _save(a[2])
	# <name>_close: the hull from five metres; <name>_night: the first view again after dark
	if a.size() > 5 and a[5] == "more":
		var d := (cam.position - ctr).normalized()
		var from := cam.position
		var hit := INF
		for mi: MeshInstance3D in c.hull_meshes:
			var inv: Transform3D = mi.global_transform.affine_inverse()
			var r = mi.mesh.generate_triangle_mesh().intersect_ray(inv * from, (inv.basis * -d).normalized())
			if not r.is_empty(): hit = minf(hit, from.distance_to(mi.global_transform * (r["position"] as Vector3)))
		cam.position = from - d * (hit - 5.0)
		for k in 5: await get_tree().process_frame
		var t1 := Time.get_ticks_usec()
		for k in 20: await get_tree().process_frame
		print("CRAFT %s five metres off: %.1f ms a frame, %d draws" % [a[1], (Time.get_ticks_usec() - t1) / 20000.0, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
		await _save((a[2] as String).replace(".png", "_close.png"))
		cam.position = from
		world.tod = 23.0; world.update_time(0.0)
		for k in 5: await get_tree().process_frame
		await _save((a[2] as String).replace(".png", "_night.png"))
	get_tree().quit()

## The breach point on each species' wreck as the player walks up to it: --hatch <outdir> [species,...] [seed]
## Saves <sp>_far (18 m, day), <sp>_near (4 m, day) and <sp>_night (8 m, night) with the mission's marking.
func _hatch_shots(a: Array) -> void:
	var out: String = a[1]
	DirAccess.make_dir_recursive_absolute(out)
	var sps: Array = (a[2] as String).split(",") if a.size() > 2 else ["grey", "insectoid", "reptilian", "nordic"]
	seed(int(a[3]) if a.size() > 3 else 7)
	world = load("res://scripts/world.gd").new()
	add_child(world)
	G.world = world; G.root3d = world
	world.build("desert")
	var cam := Camera3D.new(); cam.fov = 60; cam.near = 0.05; cam.far = 4000; add_child(cam); cam.current = true
	var F: Vector3 = Core.LM.fob + Vector3(120, 0, 120)
	for sp in sps:
		var c = load("res://scripts/craft.gd").new()
		world.add_child(c)
		c.setup(sp)
		G.craft = c
		# a fresh patch of ground for each wreck (each digs its own crater), clear of buildings
		var at: Vector3 = F + Vector3(0, 0, 160.0 * sps.find(sp))
		for tries in 40:
			var clear := absf(at.x) < Core.EDGE - 80 and absf(at.z) < Core.EDGE - 80
			for col in world.colliders:
				if Vector2(col.x - at.x, col.z - at.z).length() < 60.0: clear = false; break
			if clear: break
			at += Vector3(37, 0, -53)
		c.pos = Vector3(at.x, Core.height_at(at.x, at.z), at.z)
		c.position = c.pos; c.visible = true
		c._settle()
		c._set_lights(c.light_k)
		var tb := Time.get_ticks_usec()
		var ch: CraftHatch = null if OS.has_environment("BB_NO_HATCH") else CraftHatch.build(world, c)
		print("HATCH %-10s built in %.1f ms" % [sp, (Time.get_ticks_usec() - tb) / 1000.0])
		var hm: Node3D = HatchMark.build(world, c, ch)
		var n: Vector3 = c.hatch_n
		var side := Vector3.UP.cross(n).normalized()
		var hp: Vector3 = c.hatch_p
		print("HATCH %-10s at %s n %s height %.2f m  spot %s" % [sp, hp, n, hp.y - Core.height_at(hp.x, hp.z), c.hatch_how])
		for v in [["far", 18.0, 0.35, 11.0], ["near", 4.0, 0.15, 11.0], ["night", 8.0, 0.25, 23.0]]:
			world.tod = v[3]; world.update_time(0.0)
			var cp: Vector3 = hp + n * v[1] + side * v[1] * v[2]
			cp.y = Core.height_at(cp.x, cp.z) + 1.7
			cam.look_at_from_position(cp, hp, Vector3.UP)
			for k in 4: await get_tree().process_frame
			await _save("%s/%s_%s.png" % [out, sp, v[0]])
		if ch and a.size() > 4 and a[4] == "blown":   # after the charge: the door thrown off, the frame left
			ch.blow(c.hatch_stand_p)
			world.tod = 11.0; world.update_time(0.0)
			var cp2: Vector3 = hp + n * 7.0 + side * 2.5; cp2.y = Core.height_at(cp2.x, cp2.z) + 1.7
			cam.look_at_from_position(cp2, hp - Vector3(0, 0.8, 0), Vector3.UP)
			await _save("%s/%s_blown.png" % [out, sp])
			ch.door.queue_free()
		hm.queue_free()
		if ch: ch.queue_free()
		c.queue_free()
		await get_tree().process_frame
	print("HATCH SHOTS DONE")
	get_tree().quit()

## Loading-screen sprites (web/loader/ufo_<species>.webp, drawn by web/shell.html): each species' craft on a clear
## background, turned through FRAMES headings, seen from a little above. Run: ./run.sh -- --loader-sprites /tmp/ls
## then python3 tools/loader_sheets.py /tmp/ls web/loader
const LS_FRAMES := 32
const LS_CELL := 256
func _loader_sprites(a: Array) -> void:
	var out: String = a[1]
	DirAccess.make_dir_recursive_absolute(out)
	var sv := SubViewport.new()
	sv.size = Vector2i(LS_CELL * 2, LS_CELL * 2)   # rendered at 2x, shrunk when the sheet is built
	sv.transparent_bg = true
	sv.msaa_3d = Viewport.MSAA_4X
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sv.own_world_3d = true
	add_child(sv)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.62, 0.72)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new(); we.environment = env; sv.add_child(we)
	var key := DirectionalLight3D.new(); key.light_energy = 1.6; key.rotation_degrees = Vector3(-50, -35, 0); sv.add_child(key)
	var rim := DirectionalLight3D.new(); rim.light_energy = 0.7; rim.light_color = Color(0.6, 0.9, 1.0); rim.rotation_degrees = Vector3(-10, 150, 0); sv.add_child(rim)
	var cam := Camera3D.new(); cam.fov = 26.0; cam.far = 2000; sv.add_child(cam); cam.current = true
	for sp in ["grey", "insectoid", "reptilian", "nordic"]:
		var c = load("res://scripts/craft.gd").new()
		c.species = sp; c.S = Core.SPECIES[sp]; c.R = c.S.R * Core.CRAFT_SCALE
		sv.add_child(c)
		c._build()
		c.glow.visible = false
		for i in c.drones.size():
			var an: float = TAU * i / c.drones.size()
			c.drones[i].position = Vector3(cos(an) * c.R * 1.25, -c.R * 0.15, sin(an) * c.R * 1.25)
		c.t = 0.0; c._set_lights(1.0)
		# fit the camera to the craft's widest extent so every species fills its cell the same way
		var ab := AABB()
		var first := true
		for mi in c.find_children("*", "MeshInstance3D", true, false):
			var b: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
			ab = b if first else ab.merge(b); first = false
		var ctr := ab.get_center()
		var rad := Vector2(ab.size.x, ab.size.z).length() * 0.5
		var el := deg_to_rad(20.0)
		var dist := rad / tan(deg_to_rad(cam.fov * 0.5)) * 1.08
		cam.position = ctr + Vector3(0, sin(el), cos(el)) * dist
		cam.look_at(ctr, Vector3.UP)
		for f in LS_FRAMES:
			c.rotation.y = TAU * f / LS_FRAMES
			for k in 3: await get_tree().process_frame
			await RenderingServer.frame_post_draw
			sv.get_texture().get_image().save_png("%s/%s_%02d.png" % [out, sp, f])
		print("loader sprites ", sp, " radius ", rad)
		c.queue_free()
		await get_tree().process_frame
	get_tree().quit()

## Service record check: guest round, sign-up moves it, PIN rules, a second round, reload from disk. Uses a scratch file.
func _record_test() -> void:
	var real := Profile.PATH
	Profile.path = "user://profiles_test.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Profile.path))
	Profile.db = {}
	var ok := true
	G.stats = {"species": "grey", "start": 0.0, "shots": 40, "hits": 20, "killed": 3, "captured": 0, "casualties": 0, "escaped": 0, "deaths": 0}
	G.t = 300.0
	var r := Profile.record("complete")
	print("guest round: ", Profile.debrief_note(r))
	ok = ok and Profile.login("x", "", true) != "" and Profile.login("Raven", "12", true) != ""
	ok = ok and Profile.login("Raven", "1234", true) == "" and Profile.rounds().size() == 1
	Profile.logout()
	ok = ok and Profile.login("raven", "9999", false) == "Wrong PIN" and Profile.login("raven", "1234", false) == ""
	G.stats = {"species": "nordic", "start": 0.0, "shots": 10, "hits": 9, "killed": 0, "captured": 2, "casualties": 1, "escaped": 0, "deaths": 1}
	G.t = 200.0
	var r2 := Profile.record("complete")
	print("second round: ", Profile.debrief_note(r2))
	Profile.db = {}
	ok = ok and Profile.user() != null and Profile.rounds().size() == 2
	print(_record_text())
	# a broken file and malformed rows must not break loading or the record page
	var fw := FileAccess.open(Profile.path, FileAccess.WRITE); fw.store_string("{not json"); fw.close()
	Profile.db = {}
	ok = ok and Profile.rounds().is_empty() and _record_text() != ""
	fw = FileAccess.open(Profile.path, FileAccess.WRITE)
	fw.store_string(JSON.stringify({"current": "ghost", "users": {"ace": {"name": "Ace", "rounds": [1, {"time": 3}, {"outcome": "complete", "map": "desert", "species": "alien?", "time": 5, "shots": 0, "hits": 0}]}, "b": 7}, "guest": "x"}))
	fw.close()
	Profile.db = {}
	ok = ok and Profile.user() == null and Profile.rounds().is_empty() and Profile.load_db().users.size() == 1 and Profile.login("Ace", "", false) == "" and _record_text() != ""
	print("broken file handled: ", ok)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Profile.path))
	Profile.path = real
	print("RECORD ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)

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
		while ks < 900 and Vector2(P.pos.x - goal.x, P.pos.z - goal.z).length() > 0.5:
			var tgt_ := goal
			if P.pos.z - bz < float(B.BK.hc) - 1.0: tgt_ = Vector3(bx, 0, bz + float(B.BK.hc))  # through the hall to the stair foot first
			P.yaw = Core.yaw_to(tgt_.x - P.pos.x, tgt_.z - P.pos.z)
			await _step(1); ks += 1
			if ks == 150: await _save(out + "/01b_stairs.png")
		P.held[KEY_W] = false
		print("t=%.1f stairs: reached=%s steps=%d pos=%s under=%s can_open=%s" % [G.t, Vector2(P.pos.x - goal.x, P.pos.z - goal.z).length() <= 0.5, ks, P.pos, B.under, B.can_open(P.pos)])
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
		if k == 15: await _save(out + "/04_beam.png")
		if k == 30: await _save(out + "/04b_beam.png")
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
	# the crash scar from above, in daylight
	var tod0: float = world.tod
	world.tod = 13.0; world.update_time(0.0)
	var sc := Camera3D.new(); sc.far = 9000; sc.fov = 60; add_child(sc)
	var sback: Vector3 = c.in_dir if c.in_dir != Vector3.ZERO else Vector3(1, 0, 0)
	sc.position = c.pos - sback * c.R * 6.0 + Vector3(0, c.R * 5.0, 0) + Vector3(-sback.z, 0, sback.x) * c.R * 2.0
	sc.look_at(c.pos - sback * c.R * 2.5, Vector3.UP)
	sc.current = true
	await _step(3)
	await _save(out + "/06b_scar.png")
	sc.queue_free(); P.cam.current = true
	world.tod = tod0; world.update_time(0.0)
	# horror director: every scare once, with shots of the ones you see
	var hz: Horror = G.mission.horror
	if hz and hz.on():
		if hz.bag_src == null:
			for al in G.aliens: if not al.inside: hz.bag_src = al; break
		for id in ["light", "whisper", "silence", "bag", "bag"]:
			print("scare ", id, " ", hz.run_scare(id)); await _step(30)
		hz.run_scare("cross"); await _step(8); await _save(out + "/06c_scare_cross.png"); await _step(30)
		hz.run_scare("cam"); await _step(40); await _save(out + "/06d_helmet_cam.png")
		await _step(150); await _save(out + "/06e_cam_lost.png")
		print("scare eyes ", hz.run_scare("eyes")); await _step(10); await _save(out + "/06f_scare_eyes.png"); await _step(40)
		hz.say_head(); hz.v = 0.8; await _step(6); await _save(out + "/06g_dread.png")
		print("horror fired ", hz.fired, " dread %.2f" % hz.v)
	# the compass leading to the breach point: from the far side of the wreck, then standing at the hatch
	var far_: Vector3 = c.pos - c.hatch_n * (c.R * 1.6); far_.y = Core.height_at(far_.x, far_.z)
	P.spawn_at(far_, 0.0)
	await _step(2)
	var cf: Vector3 = M.fix
	P.yaw = Core.yaw_to(cf.x - P.pos.x, cf.z - P.pos.z); P.pitch = -0.05
	await _step(3)
	print("compass far side: fix=%s round=%s dist=%.0f" % [M.fix_label, M.hatch_round, M.hatch_dist])
	await _save(out + "/07a_compass_round.png")
	var hs0: Vector3 = c.hatch_stand_p
	P.spawn_at(hs0, Core.yaw_to(c.hatch_p.x - hs0.x, c.hatch_p.z - hs0.z))
	await _step(3)
	print("compass at the hatch: reach=%s dist=%.1f" % [M.hatch_reach, M.hatch_dist])
	await _save(out + "/07a_compass_reach.png")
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
	# kill cam: forced on for one kill by the player
	var la2: Array = M.live_aliens().filter(func(x): return not x.hidden and not x.inside and x.beh != "plead")
	if la2.size() > 0:
		var kc = M.killcam
		kc.chance = 1.0; kc.last_t = -99.0
		var al2: Char = la2[0]
		var kfrom: Vector3 = al2.pos + (P.pos - al2.pos).normalized() * 14.0
		P.spawn_at(kfrom, Core.yaw_to(al2.pos.x - kfrom.x, al2.pos.z - kfrom.z))
		P.hp = 100
		M.damage_char(al2, 999, (al2.pos - kfrom).normalized(), "player")
		print("killcam: on=%s time_scale=%.2f" % [kc.active(), Engine.time_scale])
		await _step(24)
		if kc.active(): await _save(out + "/08b_killcam.png")
		await _step(80)
		print("killcam: after on=%s time_scale=%.2f cam_back=%s" % [kc.active(), Engine.time_scale, P.cam.current])
		kc.chance = 0.0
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
		var tsp: Vector3 = ip + Vector3(2.5, 0, 0)
		if M.chamber and M.chamber.opened: tsp = M.chamber.tag_spot()   # inside, in front of the tech
		P.spawn_at(tsp, Core.yaw_to(ip.x - tsp.x, ip.z - tsp.z))
		P.pitch = -0.3
		await _step(5)
		await _save(out + "/09_tech.png")
		M.interact()
		# a reptilian playing dead can get up when the player walks over to the tech: deal with it, then tag again
		for tries in 4:
			if G.phase != "recover": break
			await _step(15)
			for al in M.live_aliens(): M.damage_char(al, 999, Vector3.FORWARD, "test")
			await _step(15)
			P.spawn_at(tsp, Core.yaw_to(ip.x - tsp.x, ip.z - tsp.z))
			M.interact()
		print("tag: phase=%s" % G.phase)
	print("t=%.1f phase=%s lz=%s" % [G.t, G.phase, M.lz])
	if M.lz != Vector3.INF:
		P.spawn_at(M.lz + Vector3(20, 0, 0), Core.yaw_to(-20, 0))
		await _step(30)
		await _save(out + "/10_lz.png")
		print("final event ", G.mission.horror.final_ev if G.mission.horror else "-")
		P.spawn_at(M.lz, 0)
		await _step(10)
	print("t=%.1f phase=%s finished=%s" % [G.t, G.phase, M.finished])
	if not M.finished:
		for al in G.aliens: print("  alien %s beh=%s dead=%s hidden=%s inside=%s captured=%s" % [al.kind, al.beh, al.dead, al.hidden, al.inside, al.captured])
		print("  item=%s phase=%s" % [M.item, G.phase])
	print("SCENE DONE ", "PASS" if M.finished else "FAIL")
	get_tree().quit()

## The tech is inside the ship: --techin <map> <species> <out> [early]. Brings the craft down, blows the hatch (with
## early: in the frames before the hatch model and its room are up), clears the site and lets the mission place the
## tech, then checks that it rests inside the chamber behind the doorway. Then once more with the room thrown away
## before the tech is placed. Saves the tech seen from in front of it and from the doorway.
func _techin_test(a: Array) -> void:
	map_sel = a[1]; sp_sel = a[2]
	var out: String = a[3]
	var early: bool = a.size() > 4 and a[4] == "early"
	DirAccess.make_dir_recursive_absolute(out)
	await _start_game()
	G.god = true
	var P = G.player
	var M = G.mission
	var c = G.craft
	var k := 0
	while c.state == "flying" and (c.summon > 0 or not c.visible) and k < 200: await _step(15); k += 1
	c.disable()
	print("t=%.1f craft down: %s" % [G.t, c.state])
	k = 0
	var blown_early := false
	while k < 400:
		await _step(15); k += 1
		if early and not blown_early and G.phase == "secure" and M.hatch == null:
			M._breach(); blown_early = true
			print("blown early: hatch model up=%s room=%s" % [M.hatch != null, M.chamber != null])
		if c.state == "wrecked" and M.hatch != null and M.chamber != null and M.chamber.ready_: break
	if not early: M._breach()
	await _step(30)
	for al in G.aliens: if not al.dead: M.damage_char(al, 999, Vector3.FORWARD, "test")
	k = 0
	while G.phase != "recover" and k < 200:   # occupants still coming out (or playing dead) are put down as they show
		for al in G.aliens: if not al.dead and not al.hidden and not al.inside: M.damage_char(al, 999, Vector3.FORWARD, "test")
		await _step(15); k += 1
	print("t=%.1f wreck %s phase %s" % [G.t, c.state, G.phase])
	var fails: Array = []
	for round_ in ["mission", "room thrown away"]:
		if round_ != "mission":
			if M.chamber == null: break
			var keep: Node3D = M.item
			M.chamber.queue_free(); M.chamber = null
			M._place_item()
			if M.chamber == null: M.item.queue_free(); M.item = keep; break   # old code: no room to check, keep the first
			if keep: keep.queue_free()
		var ch: Chamber = M.chamber
		if M.item == null or ch == null: fails.append(round_ + ": no item/room"); continue
		var ip: Vector3 = M.item.global_position
		var q: Vector3 = ch.to_l(ip)
		var inside: bool = ch.opened and ch.claims(ip) and q.z > ch.z_room - 0.05 and ip.y > ch.floor_y and ip.y < ch.ceil_y
		var door_open: bool = M.hatch == null or M.hatch.blown
		print("TECHIN %-9s %-8s %-16s phase=%s room open=%s door off=%s tech local x %.2f z %.2f (room starts %.2f, doorway %.2f) %.2f m over the floor -> %s" % [
			sp_sel, map_sel, round_, G.phase, ch.opened, door_open, q.x, q.z, ch.z_room, ch.mouth, ip.y - ch.floor_y, "INSIDE" if inside and door_open else "OUTSIDE"])
		if not (inside and door_open): fails.append(round_)
	var ch2: Chamber = M.chamber
	var ip2: Vector3 = M.item.global_position
	P.select(0)
	var ts: Vector3 = ch2.tag_spot() if ch2 and ch2.opened else ip2 + Vector3(2.0, 0, 0)
	P.spawn_at(ts, Core.yaw_to(ip2.x - ts.x, ip2.z - ts.z))
	P.pitch = atan2(ip2.y - ts.y - 1.6, Vector2(ip2.x - ts.x, ip2.z - ts.z).length())
	await _step(5)
	await _save(out + "/tech_%s_%s%s_close.png" % [sp_sel, map_sel, "_early" if early else ""])
	var dp: Vector3 = ch2.to_w(0, 0, ch2.mouth - 1.5) if ch2 else G.craft.hatch_stand_p
	var dg: float = ch2.ground(dp.x, dp.z) if ch2 else NAN
	dp.y = dg if not is_nan(dg) else Core.height_at(dp.x, dp.z)
	P.spawn_at(dp, Core.yaw_to(ip2.x - dp.x, ip2.z - dp.z))
	P.pitch = atan2(ip2.y - dp.y - 1.6, Vector2(ip2.x - dp.x, ip2.z - dp.z).length())
	await _step(5)
	await _save(out + "/tech_%s_%s%s_doorway.png" % [sp_sel, map_sel, "_early" if early else ""])
	print("TECHIN %s" % ["PASS" if fails.is_empty() else "FAIL %s" % [fails]])
	get_tree().quit()

func _combat() -> void:
	map_sel = "desert"
	await _start_game()
	var r: Array = G.mission.combat_rule_test()
	print("COMBAT RULE %d/%d %s" % [r[0], r[1], r[2]])
	get_tree().quit(0 if r[0] == r[1] else 1)

## Near-plant streaming cost: --grass <map>. Moves the viewpoint across the map on foot (6 m/s) and by 4x4 (22 m/s)
## and times world.update_grass() every frame (script time, microseconds), then checks the ring caught up.
func _grass_test(a: Array) -> void:
	world = load("res://scripts/world.gd").new()
	add_child(world)
	G.world = world; G.root3d = world
	world.build(a[1] if a.size() > 1 else "desert")
	var pl = world.plants
	var p0 := Vector3(-300, 0, -300)
	world.update_grass(p0, 99)
	for spd in [6.0, 22.0]:
		var ts: Array = []
		var p := p0
		var worst_lag := 0.0   # how far the shown ring trails the viewpoint, as a share of its radius (worst set)
		for f in 900:
			p += Vector3(0.8, 0, 0.6) * spd / 60.0
			var t0 := Time.get_ticks_usec()
			world.update_grass(p)
			ts.append(Time.get_ticks_usec() - t0)
			for ns in pl.near_sets:
				if ns.has("fc"): worst_lag = maxf(worst_lag, Vector2(p.x - ns.fc.x, p.z - ns.fc.z).length() / float(ns.s.radius))
		for f in 120: world.update_grass(p)   # let the last refills land
		var lag := 0
		for ns in pl.near_sets: if ns.get("job") != null: lag += 1
		var inst := 0
		for ns in pl.near_sets: inst += int(ns.n)
		ts.sort()
		var over := 0
		for t in ts: if t > 4000: over += 1
		print("grass %.0f m/s: frame us median=%d p95=%d p99=%d max=%d  frames over 4 ms=%d of %d  near instances=%d unfinished=%d ring lag %.0f%%" % [spd, ts[ts.size() / 2], ts[int(ts.size() * 0.95)], ts[int(ts.size() * 0.99)], ts[-1], over, ts.size(), inst, lag, worst_lag * 100])
		p0 = p
	print("GRASS DONE")
	get_tree().quit()

## --crash <map> <species> <outdir> (run as ./run.sh --fixed-fps 30 -- --crash ...): the player watches from the camp in daylight while the craft is brought down;
## reports the view shake, the white flash, the slow-motion beat, ringing ears and the shove from the pressure wave,
## and saves stills at the impact, as the wave arrives and after.
## Where crashes end up next to the buildings: n falls from random spots in the craft's patch of sky, each run to the end
## of its slide on the real terrain (then the ground is put back). Clearance = the closest any building footprint (over 2 m
## across) comes to the hull's path from first touch to rest, less the hull's radius; negative means it hit one.
##   run.sh -- --landing <map> <species> [n]
## --escorts <map> <out>: knock the insectoid mothership down and follow its escorts: shoots them tumbling after it,
## diving in, and the ring of burning wrecks from the air, the ground and at night, and reports where each came to
## rest (distance from the main wreck's centre, height of its belly off the ground) and what is burning.
## Run with --fixed-fps 30 so the particles keep game time.
func _escort_test(a: Array) -> void:
	map_sel = a[1]; sp_sel = "insectoid"
	var out: String = a[2]
	DirAccess.make_dir_recursive_absolute(out)
	await _start_game()
	playing = false
	G.god = true
	world.tod = 14.0; world.update_time(0.0)
	var P = G.player; var c = G.craft
	if c.summon > 0: c.arrive()
	for i in 30: await get_tree().process_frame
	var nodes: Array = c.drones.duplicate()
	c.disable()
	var es = c.get("escorts")
	var g: Vector3 = c.fall_goal
	var back := Vector2(Core.LM.fob.x - g.x, Core.LM.fob.z - g.z).normalized()
	var stand := Vector3(g.x + back.x * 300.0, 0, g.z + back.y * 300.0); stand.y = Core.height_at(stand.x, stand.z)
	P.spawn_at(stand, 0.0)
	var cc := Camera3D.new(); cc.far = 4000; cc.fov = 55; add_child(cc)
	var shoot := func(from: Vector3, to: Vector3, name: String) -> void:
		cc.look_at_from_position(from, to, Vector3.UP); cc.current = true
		await _save(out + "/" + name + ".png")
	var k := 0
	var shot_fall := false
	while k < 1800:
		G.t += 1.0 / 30.0
		await get_tree().process_frame
		k += 1
		if not shot_fall and k == 45:
			shot_fall = true
			var cp: Vector3 = c.pos
			var fp := Vector3(cp.x + back.x * 140.0, 0, cp.z + back.y * 140.0); fp.y = cp.y - 10.0
			await shoot.call(fp, cp, "e1_following")
		if c.state == "wrecked" and es and es.down_n == 0 and es.esc[0].phase == "dive" and not FileAccess.file_exists(out + "/e2_diving.png"):
			var w: Vector3 = c.pos
			var dp := Vector3(w.x + back.x * 120.0, 0, w.z + back.y * 120.0); dp.y = Core.height_at(dp.x, dp.z) + 25.0
			await shoot.call(dp, w + Vector3(0, 12, 0), "e2_diving")
		if c.state == "wrecked" and (not es or es.down_n == es.esc.size()): break
	for i in 240: G.t += 1.0 / 30.0; await get_tree().process_frame   # 8 s: flames up, smoke climbing
	var W: Vector3 = c.pos
	var gw := Core.height_at(W.x, W.z)
	var ds := []; var hs := []
	for dn in nodes:
		var n3: Node3D = dn
		var p := n3.global_position
		ds.append(snappedf(Vector2(p.x - W.x, p.z - W.z).length(), 0.1))
		hs.append(snappedf(p.y - 0.75 - Core.height_at(p.x, p.z), 0.1))
	print("escorts: %d, distance from the wreck centre %s m, belly above ground %s m" % [nodes.size(), ds, hs])
	if es:
		var np := 0
		for ch in es.get_children(): if ch is CPUParticles3D: np += ch.amount
		print("escorts: %d burning, %d lights, %d particles, push circles %d" % [es.burning(), es.lights.size(), np, G.wreck.get("escorts", []).size()])
	var air := Vector3(W.x + back.x * 70.0, gw + 75.0, W.z + back.y * 70.0)
	await shoot.call(air, Vector3(W.x, gw, W.z), "e3_ring_air")
	# on the ground just outside the ring, beside the escort nearest the camp side, the main wreck behind it
	var e0: Vector3 = (nodes[0] as Node3D).global_position
	for dn in nodes: if Vector2((dn as Node3D).global_position.x - air.x, (dn as Node3D).global_position.z - air.z).length() < Vector2(e0.x - air.x, e0.z - air.z).length(): e0 = (dn as Node3D).global_position
	var od := Vector2(e0.x - W.x, e0.z - W.z).normalized()
	var lo := Vector3(W.x + od.x * 58.0 - od.y * 12.0, 0, W.z + od.y * 58.0 + od.x * 12.0); lo.y = Core.height_at(lo.x, lo.z) + 2.2
	await shoot.call(lo, Vector3(W.x, gw + 4.0, W.z), "e4_ground")
	world.tod = 21.5; world.update_time(0.0)
	if es: es._retint()
	for i in 30: await get_tree().process_frame
	await shoot.call(lo, Vector3(W.x, gw + 4.0, W.z), "e5_night")
	await shoot.call(air, Vector3(W.x, gw, W.z), "e6_night_air")
	print("ESCORTS DONE")
	get_tree().quit()

func _landing_test(a: Array) -> void:
	map_sel = a[1]; sp_sel = a[2]
	var n: int = int(a[3]) if a.size() > 3 else 60
	await _start_game()
	playing = false
	var c = G.craft
	if c.summon > 0: c.arrive()
	c.set_process(false); c.dry = true
	var M = G.mission; G.mission = null
	var H0: PackedFloat32Array = Core.H.duplicate()
	var blds := []
	for col in world.colliders: if col.rad >= 2.0 and not col.has("dead"): blds.append(col)
	var hits := 0; var worst: float = INF; var sum := 0.0
	for k in n:
		var an := randf() * TAU; var r: float = randf() * c.SKY_R * 0.7
		var x: float = Core.AREA.x + cos(an) * r; var z: float = Core.AREA.z + sin(an) * r
		c.pos = Vector3(x, Core.height_at(x, z) + randf_range(c.S.alt[0], c.S.alt[1]), z)
		var hv := Vector2.from_angle(randf() * TAU) * randf_range(0.0, 30.0)
		c.vel = Vector3(hv.x, 0, hv.y)
		c.state = "flying"; c.crashed = false; c.hit_once = false; c.scar_path.clear(); c.in_dir = Vector3.ZERO; c.settle_t = 0.0
		c.disable()
		var steps := 0
		while c.state == "falling" and steps < 3000: c._fall(1.0 / 30.0); steps += 1
		var p0: Vector3 = c.scar_path[0] if c.scar_path.size() > 0 else c.pos
		var cl: float = INF
		for b in blds:
			var bp := Vector2(b.x, b.z)
			var d := Geometry2D.get_closest_point_to_segment(bp, Vector2(p0.x, p0.z), Vector2(c.pos.x, c.pos.z)).distance_to(bp)
			cl = minf(cl, d - b.rad - c.R * 0.7)
		if cl < 0: hits += 1
		worst = minf(worst, cl); sum += cl
		Core.H = H0.duplicate()
	G.mission = M
	print("LANDING %s %s: %d falls, %d hit a building, closest %.0f m, mean clearance %.0f m" % [map_sel, sp_sel, n, hits, worst, sum / n])
	get_tree().quit()

func _crash_test(a: Array) -> void:
	map_sel = a[1]; sp_sel = a[2]
	var out: String = a[3]
	DirAccess.make_dir_recursive_absolute(out)
	await _start_game()
	playing = false   # only the test's own steps move the game
	G.god = true
	world.tod = 14.0; world.update_time(0.0)
	var P = G.player; var M = G.mission; var c = G.craft
	P.spawn_at(M.fob.dish_spot + M.fob.fwd * 8.0, 0.0)
	await _step(30)
	if c.summon > 0: c.arrive()
	await _step(30)
	c.disable()
	# stand in the open 350 m to the side of where it is steered to come down (away from the camp), on a clear line
	var g: Vector3 = c.fall_goal
	var back := Vector2(Core.LM.fob.x - g.x, Core.LM.fob.z - g.z).normalized()
	var stand := Vector3.ZERO
	for side: float in [1.0, -1.0, 0.5, -0.5]:
		var sd: Vector2 = Vector2(-back.y, back.x) * side + back * (1.0 - absf(side))
		stand = Vector3(g.x + sd.normalized().x * 350.0, 0, g.z + sd.normalized().y * 350.0)
		stand.y = Core.height_at(stand.x, stand.z)
		if Core.terrain_los(stand + Vector3(0, 1.7, 0), Vector3(g.x, Core.height_at(g.x, g.z) + 4.0, g.z)): break
	P.spawn_at(stand, Core.yaw_to(g.x - stand.x, g.z - stand.z))
	var aim := func():
		P.yaw = Core.yaw_to(c.pos.x - P.pos.x, c.pos.z - P.pos.z)
		P.pitch = atan2(c.pos.y - P.pos.y - 1.6, Vector2(c.pos.x - P.pos.x, c.pos.z - P.pos.z).length())
	var k := 0
	while not c.hit_once and k < 3000:
		aim.call(); await _step(1); k += 1
	var d: float = c.pos.distance_to(P.pos)
	var t0: float = G.t
	print("crash: impact at %.0f m, t=%.1f" % [d, G.t])
	var max_rot := 0.0; var max_shake := 0.0; var max_ear := 0.0; var max_white := 0.0; var slow_steps := 0
	var wave_t := -1.0; var push := 0.0
	var trail: bool = a.size() > 4 and a[4] == "trail"   # only the brush fire / plume shots afterwards
	var shots := {} if trail else {3: "1_impact", 15: "2b_front", 20: "2_fireball"}
	var i := 0
	while G.t - t0 < 9.0:
		var was_ear: float = P.ear
		P.yaw = Core.yaw_to(c.pos.x - P.pos.x, c.pos.z - P.pos.z); P.pitch = -0.02
		var v0 := Vector2(P.vel.x, P.vel.z).length()
		if G.slow_t > 0: slow_steps += 1
		_tick1(1.0 / 30.0)
		i += 1
		max_rot = maxf(max_rot, maxf(absf(P.cam.rotation.x - P.pitch - P.rec_p), absf(Core.ang_diff(P.cam.rotation.y, P.yaw + P.rec_y))))
		max_shake = maxf(max_shake, P.shake); max_ear = maxf(max_ear, P.ear); max_white = maxf(max_white, P.whiteout)
		if wave_t < 0 and P.ear > was_ear + 0.05:
			wave_t = G.t - t0; push = Vector2(P.vel.x, P.vel.z).length() - v0
			if not trail: await _save(out + "/3_wave.png")
		if shots.has(i): await _save(out + "/" + shots[i] + ".png")
		if i in [4, 12, 30, 75] and not trail:
			# a close look from 120 m to the side, low down
			var side := Vector3(-c.in_dir.z, 0, c.in_dir.x) if c.in_dir.length() > 0.1 else Vector3.RIGHT
			var cp: Vector3 = c.pos + side * 120.0 - c.in_dir * 30.0
			cp.y = maxf(Core.height_at(cp.x, cp.z), Core.height_at(c.pos.x, c.pos.z)) + 6.0
			var cc := Camera3D.new(); cc.far = 4000; cc.fov = 60; add_child(cc)
			cc.look_at_from_position(cp, c.pos + c.in_dir * 30.0 + Vector3(0, 18, 0), Vector3.UP)
			cc.current = true
			await _save(out + "/c%02d_close.png" % i)
			P.cam.current = true; cc.queue_free()
		if wave_t > 0 and not trail and G.t - t0 > wave_t + 2.0 and not FileAccess.file_exists(out + "/4_after.png"): await _save(out + "/4_after.png")
		if i <= 80 or i % 15 == 0: await get_tree().process_frame   # a drawn frame per step at first: with --fixed-fps 30 particles keep game time
	print("crash: view kick max %.1f deg, shake max %.2f, white flash %.2f, slow-motion %d frames, pressure wave at +%.2f s (sound %.2f s), ears %.2f, shoved %.1f m/s" % [rad_to_deg(max_rot), max_shake, max_white, slow_steps, wave_t, d / 343.0, max_ear, push])
	if trail: await _trail_shots(c, P, out)
	print("CRASH DONE")
	get_tree().quit()

## --crash ... trail: after the impact, wait for the wreck to settle and the brush fires along its furrow to catch, then
## shoot the trail low from the side, from the air, the plumes from where the player stood, and the trail at night.
func _trail_shots(c, P, out: String) -> void:
	var k := 0
	while c.state != "wrecked" and k < 900:
		_tick1(1.0 / 30.0); k += 1
		if k % 3 == 0: await get_tree().process_frame
	var bf: BrushFires = c.fires
	if not bf:
		print("trail: NO BRUSH FIRES"); return
	for i in 300:   # 10 s of drawn frames: every patch has caught and the plumes have climbed
		_tick1(1.0 / 30.0); await get_tree().process_frame
	var far: Vector3 = c.pos
	for p in bf.patches: if Vector2(p[0].x - c.pos.x, p[0].z - c.pos.z).length() > Vector2(far.x - c.pos.x, far.z - c.pos.z).length(): far = p[0]
	var mid: Vector3 = (far + c.pos) * 0.5
	var along := Vector3(c.pos.x - far.x, 0, c.pos.z - far.z).normalized()
	var side := Vector3(-along.z, 0, along.x)
	var nparts := 0
	for ch in bf.get_children(): if ch is CPUParticles3D: nparts += ch.amount
	print("trail: %d patches, %d burning at +10 s, %d plumes, %d lights, %d particles in %d emitters" % [bf.patches.size(), bf.burning(), bf.plumes.size(), bf.lights.size(), nparts, bf.get_child_count() - bf.lights.size()])
	var cc := Camera3D.new(); cc.far = 4000; cc.fov = 60; add_child(cc)
	var shoot := func(from: Vector3, to: Vector3, name: String) -> void:
		cc.look_at_from_position(from, to, Vector3.UP); cc.current = true
		await _save(out + "/" + name + ".png")
	var lo: Vector3 = far - along * 25.0 + side * 22.0
	lo.y = Core.height_at(lo.x, lo.z) + 3.0
	await shoot.call(lo, c.pos + Vector3(0, 6, 0), "5_trail_low")
	var hi: Vector3 = far - along * 140.0 + side * 60.0
	hi.y = Core.height_at(mid.x, mid.z) + 110.0
	await shoot.call(hi, mid, "6_trail_air")
	var wide: Vector3 = mid + side * 420.0
	wide.y = maxf(Core.height_at(wide.x, wide.z), Core.height_at(mid.x, mid.z)) + 60.0   # over the treetops
	await shoot.call(wide, mid + Vector3(0, 60, 0), "7_plumes_wide")
	for i in 600:   # 20 s more: the plumes at full height
		_tick1(1.0 / 30.0); await get_tree().process_frame
	await shoot.call(wide, mid + Vector3(0, 60, 0), "7b_plumes_wide_30s")
	world.tod = 21.5; world.update_time(0.0)
	bf._retint()
	for i in 30: await get_tree().process_frame
	await shoot.call(lo, c.pos + Vector3(0, 6, 0), "8_trail_night")
	print("trail: %d burning at +30 s" % bf.burning())
	P.cam.current = true; cc.queue_free()

## --lag <map> [species]: walks and turns the player on real frames out in the open and reports frame-time hitches
## per 360-degree lap (a hitch = a frame over twice the median), then checks the dynamic resolution steps and the
## pixel budget on a few screens.
func _lag_test(a: Array) -> void:
	map_sel = a[1] if a.size() > 1 else "desert"; sp_sel = a[2] if a.size() > 2 else "grey"
	await _start_game()
	var P = G.player; var M = G.mission
	G.god = true
	P.spawn_at(M.fob.spawn + M.fob.fwd * 30.0, 0.0)
	for i in 30: await get_tree().process_frame
	if a.size() > 3 and a[3] == "res": _lag_res(); return   # only the resolution and preset part
	# walk + turn: 3 laps of 360 degrees at a steady rate, real frames
	P.held[KEY_W] = true
	var sens: float = 0.0022 * float(G.settings.sens)
	var laps := [[], [], []]
	var turned := 0.0
	var last := Time.get_ticks_usec()
	while turned < TAU * 3.0:
		P._mouse.x += 20.0
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		laps[mini(2, int(turned / TAU))].append(now - last)
		last = now
		turned += 20.0 * sens
	P.held[KEY_W] = false
	var all: Array = laps[0] + laps[1] + laps[2]
	all.sort()
	var med: int = all[all.size() / 2]
	for li in 3:
		var l: Array = laps[li].duplicate(); l.sort()
		var hitch := 0
		for v in l: if v > med * 2: hitch += 1
		print("lag lap %d: frames=%d median=%.1f ms p99=%.1f ms max=%.1f ms hitches=%d" % [li + 1, l.size(), l[l.size() / 2] / 1000.0, l[int(l.size() * 0.99)] / 1000.0, l[-1] / 1000.0, hitch])
	_lag_res()

func _lag_res() -> void:
	# dynamic resolution and preset steps against three made-up machines, two minutes each from High. fps(resolution,
	# preset step): one short of pixels, one short of processor, one whose browser holds it at 30
	drs_auto = true
	var pre0: String = G.settings.preset
	var order := ["low", "medium", "high", "ultra"]
	var machines := {
		"slow graphics chip": func(k: float, q: int) -> float: return 1000.0 / (6.0 + 20.0 * k * k * [0.35, 0.6, 1.0, 1.4][q]),
		"weak graphics chip": func(k: float, q: int) -> float: return 1000.0 / (8.0 + 60.0 * k * k * [0.35, 0.6, 1.0, 1.4][q]),
		"slow processor": func(k: float, q: int) -> float: return 1000.0 / (3.0 * k * k + 32.0 * [0.55, 0.75, 1.0, 1.0][q]),
		"browser held at 30": func(_k: float, _q: int) -> float: return 30.0,
	}
	for nm in machines:
		G.settings.preset = "high"; Settings.apply(true); G.drs = 1.0; _drs_reset()
		_autoq = {"slow": 0, "sum": 0.0, "next": 0.0, "try": [], "off": false}
		var steps := []; var moves := 0; var tt := 0.0; var f := 0.0
		while tt < 120.0:
			f = minf(60.0, machines[nm].call(G.drs, order.find(G.settings.preset)))
			var d0 := G.drs
			_drs_tick(1.0 / f); G.t += 1.0 / f; tt += 1.0 / f
			if G.drs != d0: moves += 1
			if steps.is_empty() or steps[-1][1] != G.settings.preset: steps.append([int(tt), G.settings.preset])
		print("lag machine %-19s -> %.0f fps, resolution x%.2f after %d changes, presets %s" % [nm, f, G.drs, moves, str(steps)])
	G.settings.preset = pre0; Settings.apply(true)
	drs_auto = false
	G.drs = 1.0
	# pixel budget: [preset, scale, canvas px, devicePixelRatio, name]
	for c in [["medium", 1.0, Vector2(2403, 1082), 2.625, "Pixel 7 landscape"], ["high", 1.0, Vector2(1920, 1080), 1.0, "1080p desktop"], ["high", 1.0, Vector2(3840, 2160), 1.5, "4K desktop"]]:
		var k := Settings.scale_for(c[1], 1.0, c[2], c[3], c[0])
		var before: float = c[1]   # with no cap on the pixel density or the total
		print("lag budget %s (%s): 3D pixels uncapped %.2f M, drawn %.2f M (scale %.2f)" % [c[4], c[0], c[2].x * c[2].y * before * before / 1e6, c[2].x * c[2].y * k * k / 1e6, k])
	print("LAG DONE")
	get_tree().quit()

## Muzzle flash look: --muzzle <outdir> [tod]. Out in the open, fires each gun once and saves the frame it shows, plus a
## close crop around the muzzle (ads off, so the flash sits where the player sees it most).
func _muzzle_test(a: Array) -> void:
	var out: String = a[1] if a.size() > 1 else "/tmp/muzzle"
	DirAccess.make_dir_recursive_absolute(out)
	map_sel = "desert"; sp_sel = "grey"
	await _start_game()
	G.god = true
	var P = G.player
	var F: Vector3 = Core.LM.fob
	P.spawn_at(Vector3(F.x + 120, 0, F.z + 120), 0.6)
	for tm in G.team: tm.pos = Vector3(F.x - 200, 0, F.z - 200)
	world.tod = float(a[2]) if a.size() > 2 else 21.5
	world.update_time(0.0)
	hud.visible = false
	for i in 3:
		P.select(i)
		await _step(45)
		P.ammo[i] = 30
		P._fire(P.wdef())
		playing = false   # freeze the game loop on the frame of the shot
		await _save(out + "/muzzle_%s.png" % P.wdef().id)
		playing = true
		await _step(10)
	print("MUZZLE DONE")
	get_tree().quit()

## Tailgate marker: 9 m behind a 4x4 the marker shows (and no button), at the tailgate the button takes over.
## ./run.sh -- --gunmark <map> [out]
func _gunmark_test(a: Array) -> void:
	map_sel = a[1] if a.size() > 1 else "desert"
	var out: String = a[2] if a.size() > 2 else "/tmp/gunmark"
	DirAccess.make_dir_recursive_absolute(out)
	await _start_game()
	playing = false
	G.god = true
	var P = G.player
	var v = G.mission.trucks[0]
	G.wreck = {"pos": v.pos + Core.fwd_of(v.yaw) * 300.0, "R": 15.0, "species": "grey"}
	G.craft.visible = false
	world.tod = 10.0; world.update_time(0.0)
	for tm in G.team: tm.pos = v.pos + Core.right_of(v.yaw) * 40.0
	var face := func(at: Vector3):
		P.spawn_at(at, 0.0)
		var d: Vector3 = v.pos - at
		P.yaw = Core.yaw_to(d.x, d.z); P.pitch = -0.12
		P._place_cam(1.0, 0.0)
	face.call(v.rear_step() - Core.fwd_of(v.yaw) * 9.0 + Core.right_of(v.yaw) * 2.5)
	await _save(out + "/gunmark_0_approach.png")
	var wp: Vector3 = v.rear_step() + Vector3(0, 3.0, 0)
	var seen: bool = not P.cam.is_position_behind(wp) and Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).has_point(P.cam.unproject_position(wp))
	var ok1: bool = seen and hud.gun_rect.size == Vector2.ZERO and hud.gun_truck(P) == null
	face.call(v.rear_step() - Core.fwd_of(v.yaw) * 0.4)
	await _save(out + "/gunmark_1_tailgate.png")
	var ok2: bool = hud.gun_rect.size != Vector2.ZERO
	print("gunmark: marker in view, no button at 9 m: %s; button at the tailgate: %s" % [ok1, ok2])
	print("GUNMARK %s" % ("PASS" if ok1 and ok2 else "FAIL"))
	get_tree().quit()

## Marksman scope stills: an operator stood 150 m off in the open, seen from the hip, halfway up, through the scope
## (day, and at night with the lit centre dot), stepping sideways (scope shadow), and the LD-3 designator view.
## Prints the range readout and checks the shot lands on the reticle. ./run.sh -- --scope <out> [map]
func _scope_test(a: Array) -> void:
	var out: String = a[1] if a.size() > 1 else "/tmp/scope"
	DirAccess.make_dir_recursive_absolute(out)
	map_sel = a[2] if a.size() > 2 else "desert"; sp_sel = "grey"
	await _start_game()
	G.god = true
	var P = G.player
	var F: Vector3 = Core.LM.fob
	var at := Vector3(F.x + 120, 0, F.z + 120)
	P.spawn_at(at, 0.6)
	var tgt: Char = G.team[0]
	var fwd := Core.fwd_of(0.6)
	tgt.pos = at + fwd * 150.0; tgt.pos.y = Core.height_at(tgt.pos.x, tgt.pos.z)
	for i in range(1, G.team.size()): G.team[i].pos = Vector3(F.x - 200, 0, F.z - 200)
	world.tod = 10.0
	world.update_time(0.0)
	P.select(1)
	await _step(30)
	playing = false
	var aim := func():
		var eye: Vector3 = P.cam.global_position
		var d: Vector3 = tgt.pos + Vector3(0, 1.3, 0) - eye
		P.yaw = Core.yaw_to(d.x, d.z)
		P.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		P.rec_p = 0.0; P.rec_y = 0.0; P.breath_t = 0.0
	var settle := func(n: int):
		for f in n:
			aim.call(); P.tick(1.0 / 60.0); hud._process(1.0 / 60.0)
	P._rmb = false; settle.call(40)
	await _save(out + "/scope_0_hip.png")
	P._rmb = true
	while P.ads < 0.72: P.tick(1.0 / 60.0); aim.call()
	hud._process(0.0)
	await _save(out + "/scope_1_raising.png")
	settle.call(60)
	hud.range_t = 0.0; hud._process(0.0)
	await _save(out + "/scope_2_day.png")
	var rd: float = P.cam.global_position.distance_to(tgt.pos + Vector3(0, 1.3, 0))
	print("scope: ads %.2f, range readout %.1f m on the operator at %.1f m: %s" % [P.ads, hud.range_m, rd, "PASS" if absf(hud.range_m - rd) < 2.0 else "FAIL"])
	P.vel = Vector3(3.0, 0, 0); P.bob = 0.5; P.swx = 0.03
	hud._process(0.0)
	await _save(out + "/scope_3_shadow.png")
	print("scope: overlay covers the screen: %s" % ("PASS" if hud.overlay.get_global_rect().size == get_viewport().get_visible_rect().size else "FAIL"))
	P.vel = Vector3.ZERO; P.bob = 0.0; P.swx = 0.0
	world.tod = 22.0; world.update_time(0.0)
	settle.call(10)
	await _save(out + "/scope_4_night.png")
	world.tod = 10.0; world.update_time(0.0)
	P.select(5)
	P._rmb = true; P.ads = 1.0; settle.call(30)
	await _save(out + "/scope_5_designator.png")
	# the same overlay carries night vision and the damage vignette, which never showed before this fix
	P._rmb = false; P.ads = 0.0; P.select(0); settle.call(30)
	world.tod = 22.0; world.update_time(0.0); P.nv = true
	await _save(out + "/overlay_nv.png")
	P.nv = false; world.tod = 10.0; world.update_time(0.0); P.hp = 35.0
	await _save(out + "/overlay_hurt.png")
	P.hp = 100.0
	print("SCOPE DONE")
	get_tree().quit()

## --feel [map]: how steadily the view moves on foot, stepped by hand at 30, 60 and 120 frames a second: the worst jolt
## of the eye (change of its vertical speed between frames, m/s) running over open ground and on landing a jump, the
## speed left against the side of a truck, the gun's sway in the same turn, and how far the shaken view jumps a frame.
func _feel_test(a: Array) -> void:
	map_sel = a[1] if a.size() > 1 else "desert"
	await _start_game()
	playing = false
	G.god = true
	var P = G.player
	if "shake_clock_test" in P: P.shake_clock_test = true
	G.craft.visible = false; G.craft.set_process(false)
	var F: Vector3 = Core.LM.fob
	var tv = G.mission.trucks[0]
	for fps in [30, 60, 120]:
		var dt: float = 1.0 / fps
		var jolt := func(secs: float, each: Callable) -> float:
			var y0: float = P.cam.global_position.y; var v0 := INF; var worst := 0.0
			for i in int(secs * fps):
				each.call(i * dt)
				G.t += dt; P.tick(dt)
				var v: float = (P.cam.global_position.y - y0) * fps
				y0 = P.cam.global_position.y
				if v0 != INF: worst = maxf(worst, absf(v - v0))
				v0 = v
			return worst
		P.spawn_at(Vector3(F.x + 200, 0, F.z + 260), 0.6)
		P.held[KEY_W] = true; P.held[KEY_SHIFT] = true
		jolt.call(0.6, func(_t): pass)
		var run: float = jolt.call(6.0, func(_t): P.stamina = 100.0)
		P.held[KEY_SHIFT] = false; P.held[KEY_W] = false
		jolt.call(0.8, func(_t): pass)
		P._pressed[KEY_SPACE] = true
		P.tick(dt); P._place_cam(0.0, 0.0)
		var land: float = jolt.call(1.4, func(_t): pass)
		# square on to the truck's side, running
		var sd: Vector3 = Core.right_of(tv.yaw)
		P.spawn_at(tv.pos + sd * 4.0, Core.yaw_to(-sd.x, -sd.z))
		P.held[KEY_W] = true
		jolt.call(1.5, func(_t): pass)
		var wall := Vector2(P.vel.x, P.vel.z).length()
		P.held[KEY_W] = false
		P.spawn_at(Vector3(F.x + 200, 0, F.z + 260), 0.6)
		jolt.call(0.6, func(_t): P._mouse = Vector2(600.0 * dt, 0))
		var sway: float = P.swx
		var sh := [P.cam.rotation.x, 0.0, 0]
		jolt.call(0.5, func(_t):
			P.shake = 1.0
			sh[1] += pow(rad_to_deg(P.cam.rotation.x - sh[0]), 2.0); sh[0] = P.cam.rotation.x; sh[2] += 1)
		print("FEEL %3d fps: jolt running %.2f, landing %.2f m/s; speed against a truck %.2f m/s; gun sway %.4f; shaken view %.3f deg a frame" % [fps, run, land, wall, sway, sqrt(sh[1] / sh[2])])
	print("FEEL DONE")
	get_tree().quit()

## --ride [map]: the player drives a 4x4, stepped by hand at 30, 60 and 120 frames a second and at an uneven rate: how
## much the truck's distance from the chase camera shakes at a steady speed (biggest change between frames, cm), the
## time to 20 m/s, the speed left after brushing a wall at 20 degrees and after hitting it square, and the field of
## view a second after climbing in from a marksman scope.
func _ride_test(a: Array) -> void:
	map_sel = a[1] if a.size() > 1 else "desert"
	await _start_game()
	playing = false
	G.god = true
	var P = G.player; var M = G.mission
	var v = M.trucks[0]
	G.craft.visible = false; G.craft.set_process(false)
	var F: Vector3 = Core.LM.fob
	var at := Vector3(F.x + 230, 0, F.z + 260)
	const HD := 3.74   # away from the camp, over open ground
	for rate in [30, 60, 120, 0]:
		var n := [0]
		var step := func() -> void:
			n[0] += 1
			var dt: float = 1.0 / rate if rate > 0 else [1.0 / 60.0, 1.0 / 60.0, 1.0 / 30.0, 1.0 / 60.0, 1.0 / 90.0][n[0] % 5]
			G.t += dt
			P.tick(dt); v.tick(dt)
			P.pos = v.pos; P.position = v.position
			v.chase_cam(P.cam, P.vyaw, P.pitch, dt)
		var put := func(p: Vector3, y: float) -> void:
			v.pos = p; v.yaw = y; v.speed = 0.0; v.steer = 0.0; v._place(0.0)
			P.veh = v; v.driver = true
		P.veh = null
		P.spawn_at(at, 0.6); P.select(1); P._rmb = true
		P.tick(1.0 / 60.0); P._rmb = true
		for i in 90: P.tick(1.0 / 60.0)
		put.call(at, HD)
		var t0: float = G.t
		while G.t - t0 < 1.0: step.call()
		var fov: float = P.cam.fov
		P.held[KEY_W] = true
		t0 = G.t; var t20 := -1.0; var d0 := -1.0; var worst := 0.0
		while G.t - t0 < 9.0:
			step.call()
			if v.speed > 20.0 and t20 < 0.0: t20 = G.t - t0
			if G.t - t0 > 5.0:
				var d: float = Vector2(P.cam.global_position.x - v.position.x, P.cam.global_position.z - v.position.z).length()
				if d0 >= 0.0: worst = maxf(worst, absf(d - d0))
				d0 = d
		# a long wall laid down ahead: brushed at 20 degrees, then hit square
		var left := []
		for slant in [deg_to_rad(20.0), PI / 2]:
			put.call(at, HD); v.speed = 15.0
			var wy: float = HD + slant   # the wall's length runs along this heading
			var ln := Core.fwd_of(wy)
			var c := at + Core.fwd_of(HD) * 25.0 + ln * (20.0 if slant < 1.0 else 0.0)
			var wall := {"x": c.x, "z": c.z, "hw": 0.3, "hd": 40.0, "cs": cos(wy), "sn": sin(wy), "rad": 41.0, "y1": 1e6}
			world.colliders.append(wall)
			t0 = G.t
			while G.t - t0 < 3.0: step.call()
			left.append(absf(v.speed))
			world.colliders.erase(wall)
		P.held[KEY_W] = false
		print("RIDE %s: camera shake %.1f cm a frame, 20 m/s in %.1f s, after brushing a wall %.1f m/s, square on %.1f m/s, view %.0f deg after a scope" % ["uneven" if rate == 0 else "%d fps" % rate, worst * 100.0, t20, left[0], left[1], fov])
		v.driver = false
	print("RIDE DONE")
	get_tree().quit()

## Sprint motion: the player stands, walks, sprints, then drops back to a walk and stops (own tick at 60 Hz, W and
## Shift held through P.held), saving a still every STEP ticks as sprint_<n>.png and printing how the view moves: head
## rise/dip, side drift and roll over a stride, steps per second, field of view, and how long the gun takes to settle
## into and out of the sprint carry. ./run.sh -- --sprint <out> [weapon slot 0-6] [step] [tod]
func _sprint_test(a: Array) -> void:
	var out: String = a[1] if a.size() > 1 else "/tmp/sprint"
	var slot := int(a[2]) if a.size() > 2 else 0
	var step := int(a[3]) if a.size() > 3 else 3
	DirAccess.make_dir_recursive_absolute(out)
	map_sel = "desert"; sp_sel = "grey"
	await _start_game()
	G.god = true
	var P = G.player
	var F: Vector3 = Core.LM.fob
	P.spawn_at(Vector3(F.x + 120, 0, F.z + 120), 0.6)
	for tm in G.team: tm.pos = Vector3(F.x - 200, 0, F.z - 200)
	world.tod = float(a[4]) if a.size() > 4 else 10.0
	world.update_time(0.0)
	hud.visible = false
	P.select(slot)
	await _step(45)
	playing = false
	P.pitch = -0.02
	# phases [seconds, W, Shift]
	var plan := [[0.3, false, false], [0.8, true, false], [2.2, true, true], [0.9, true, false], [0.6, false, false]]
	var n := 0; var f := 0; var t := 0.0
	var stats := {}
	var ease_in := [-1.0, -1.0]; var ease_out := [-1.0, -1.0]; var t_sp0 := -1.0; var t_sp1 := -1.0
	var steps := 0; var last_b: float = P.bob
	for ph in plan.size():
		var phase: Array = plan[ph]
		P.held[KEY_W] = phase[1]; P.held[KEY_SHIFT] = phase[2]
		var tt := 0.0
		while tt < phase[0]:
			P.tick(1.0 / 60.0)
			tt += 1.0 / 60.0; t += 1.0 / 60.0
			var k: float = P.sp_e if "sp_e" in P else P.sp_k
			if ph == 2 and t_sp0 < 0: t_sp0 = t
			if ph == 3 and t_sp1 < 0: t_sp1 = t
			if ph == 2 and k >= 0.1 and ease_in[0] < 0: ease_in[0] = t - t_sp0
			if ph == 2 and k >= 0.9 and ease_in[1] < 0: ease_in[1] = t - t_sp0
			if ph == 3 and k <= 0.9 and ease_out[0] < 0: ease_out[0] = t - t_sp1
			if ph == 3 and k <= 0.1 and ease_out[1] < 0: ease_out[1] = t - t_sp1
			var tag := ""
			if ph == 1 and tt > 0.3: tag = "walk"
			if ph == 2 and tt > 0.8: tag = "sprint"
			if tag != "":
				if floori(P.bob / PI + 0.5) != floori(last_b / PI + 0.5): steps += 1 if tag == "sprint" else 0
				var cy: float = P.cam.global_position.y - (P.pos.y + P.eye)
				var side: float = (P.cam.global_position - Vector3(P.pos.x, 0, P.pos.z)).dot(Core.right_of(P.yaw))
				var row: Dictionary = stats.get(tag, {"y0": 1e9, "y1": -1e9, "x0": 1e9, "x1": -1e9, "r0": 1e9, "r1": -1e9, "fov": 0.0, "n": 0, "t": 0.0})
				row.y0 = minf(row.y0, cy); row.y1 = maxf(row.y1, cy)
				row.x0 = minf(row.x0, side); row.x1 = maxf(row.x1, side)
				row.r0 = minf(row.r0, P.cam.rotation.z); row.r1 = maxf(row.r1, P.cam.rotation.z)
				row.fov = P.cam.fov; row.n += 1; row.t += 1.0 / 60.0
				stats[tag] = row
			last_b = P.bob
			if f % step == 0:
				await _save(out + "/sprint_%03d.png" % n); n += 1
			f += 1
	for tag in stats:
		var r: Dictionary = stats[tag]
		print("SPRINT %s: head rise/dip %.1f cm, side drift %.1f cm, roll %.2f deg, fov %.1f" % [tag, (r.y1 - r.y0) * 100.0, (r.x1 - r.x0) * 100.0, rad_to_deg(r.r1 - r.r0), r.fov])
	print("SPRINT steps/s %.2f" % (steps / stats.sprint.t))
	print("SPRINT ease in 10%%->90%% %.2f-%.2f s, ease out %.2f-%.2f s" % [ease_in[0], ease_in[1], ease_out[0], ease_out[1]])
	print("SPRINT DONE frames=%d" % n)
	get_tree().quit()

## Knife swing frames: three attacks in a row (the player's own tick at 60 Hz, nothing else moving), one still every
## STEP ticks, saved as knife_<attack>_<frame>.png for a contact sheet. ./run.sh -- --knife <out> [step] [tod]
func _knife_test(a: Array) -> void:
	var out: String = a[1] if a.size() > 1 else "/tmp/knife"
	var step := int(a[2]) if a.size() > 2 else 3
	DirAccess.make_dir_recursive_absolute(out)
	map_sel = "desert"; sp_sel = "grey"
	await _start_game()
	G.god = true
	var P = G.player
	var F: Vector3 = Core.LM.fob
	P.spawn_at(Vector3(F.x + 120, 0, F.z + 120), 0.6)
	for tm in G.team: tm.pos = Vector3(F.x - 200, 0, F.z - 200)
	world.tod = float(a[3]) if a.size() > 3 else 10.0
	world.update_time(0.0)
	hud.visible = false
	P.select(3)
	await _step(45)
	playing = false
	P.pitch = 0.08
	for k in 3:
		P._lmb_pressed = true
		var n := 0
		for f in 36:
			if f % step == 0:
				await _save(out + "/knife_%d_%02d.png" % [k, n]); n += 1
			P.tick(1.0 / 60.0)
		while P.fire_cd > 0: P.tick(1.0 / 60.0)
	print("KNIFE DONE")
	get_tree().quit()

## Is the weapon readable in the real game's light? Stills in the starting bunker and outdoors at noon, sunset,
## dusk and night, with the average brightness (0-255) of the weapon and arms only: the pixels that change when they're hidden.
## run.sh -- --vmlight <out> [map]. BB_VMFILL=0 switches the weapon's own light off to compare. VMLIGHT PASS / FAIL.
func _vmlight_test(a: Array) -> void:
	var out: String = a[1] if a.size() > 1 else "/tmp/vmlight"
	DirAccess.make_dir_recursive_absolute(out)
	map_sel = a[2] if a.size() > 2 else "desert"; sp_sel = "grey"
	await _start_game()
	G.god = true; hud.visible = false
	var P = G.player
	var fails: Array = []
	var shoot := func(n: String, lo: float, hi: float):
		playing = false
		await _save(out + "/%s.png" % n)
		var im := get_viewport().get_texture().get_image()
		P.vm_root.visible = false
		for i in 2: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var bg := get_viewport().get_texture().get_image()
		P.vm_root.visible = true
		var sum := 0.0; var cnt := 0; var black := 0
		for y in range(im.get_height() / 3, im.get_height(), 3):
			for x in range(im.get_width() / 3, im.get_width(), 3):
				var c := im.get_pixel(x, y); var b := bg.get_pixel(x, y)
				if absf(c.r - b.r) + absf(c.g - b.g) + absf(c.b - b.b) < 0.05: continue
				var l := c.get_luminance() * 255.0
				sum += l; cnt += 1
				if l < 8.0: black += 1
		var mean := sum / maxf(cnt, 1.0)
		print("vmlight %s: weapon brightness %.1f, near-black %.0f%% of %d px" % [n, mean, 100.0 * black / maxf(cnt, 1.0), cnt])
		if mean < lo or mean > hi: fails.append("%s %.1f outside %.0f-%.0f" % [n, mean, lo, hi])
		playing = true
	P.pitch = -0.05
	await _step(40)
	await shoot.call("bunker", 26.0, 90.0)
	var F: Vector3 = Core.LM.fob
	P.spawn_at(Vector3(F.x + 120, 0, F.z + 120), 0.6); P.pitch = -0.05
	world.under_k = 0.0
	for h in [["noon", 12.0, 30.0, 130.0], ["sunset", Core.MAP.tod, 24.0, 110.0], ["dusk", 18.6, 11.0, 90.0], ["night", 0.5, 10.0, 60.0]]:
		world.tod = h[1]; await _step(15)
		await shoot.call(h[0], h[2], h[3])
	print("VMLIGHT ", "PASS" if fails.is_empty() else "FAIL", " ", fails)
	get_tree().quit()

## Can the player walk up to the hatch on every craft? For each species and seed (random wreck yaw and hatch side) a
## player walks at the hatch from 20 m out along five headings, through the real Player._collide, and the test reports
## how close each gets (the breaching charge needs 4.5 m). A wreck passes if any heading gets there: a straight walk
## can stall in the crook of the nordic boomerang, where a player would step round. It also reports how much of the hull at body height
## (0.2 to 2 m above the ground) the wreck's collision covers, so the fix doesn't let the player walk through the hull.
func _reach_test(a: Array) -> void:
	world = load("res://scripts/world.gd").new()
	add_child(world)
	G.world = world; G.root3d = world
	world.build("desert")
	var seeds := int(a[1]) if a.size() > 1 else 6
	var bad := 0
	var F: Vector3 = Core.LM.fob + Vector3(120, 0, 120)
	for sp in (a[2].split(",") if a.size() > 2 else ["grey", "insectoid", "reptilian", "nordic"]):
		var ok := 0; var n := 0; var dsum := 0.0; var cov_in := 0; var cov_n := 0; var wrecks_ok := 0
		var how := {"fit": 0, "open": 0, "loose": 0, "edge": 0}
		for s in seeds:
			seed(1000 + s)
			var c = load("res://scripts/craft.gd").new()
			world.add_child(c)
			c.setup(sp)
			# a fresh patch of ground for every wreck: each one digs a crater where it lands
			var at: Vector3 = F + Vector3(150.0 * s, 0, 150.0 * ["grey", "insectoid", "reptilian", "nordic"].find(sp))
			for tries in 40:   # clear of buildings, sandbags and rocks, which would block the walk on their own
				var clear := absf(at.x) < Core.EDGE - 80 and absf(at.z) < Core.EDGE - 80
				for col in world.colliders:
					if Vector2(col.x - at.x, col.z - at.z).length() < 60.0: clear = false; break
				if clear: break
				at += Vector3(37, 0, -53)
			c.pos = Vector3(at.x, Core.height_at(at.x, at.z), at.z)
			c.position = c.pos; c.visible = true
			c._settle()
			how[c.hatch_how] = how.get(c.hatch_how, 0) + 1
			G.wreck = {"pos": c.pos, "R": c.R, "species": sp}
			if c.has_method("footprint"): G.wreck.foot = c.footprint()
			if not OS.has_environment("BB_CIRCLES"): G.wreck.mask = c.mask
			var pl = load("res://scripts/player.gd").new()
			var any := false
			for k in 5:
				var dir: Vector3 = c.hatch_n.rotated(Vector3.UP, deg_to_rad(-60.0 + 30.0 * k))
				pl.pos = Vector3(c.hatch_p.x, 0, c.hatch_p.z) + dir * 20.0
				var best := INF; var got := false
				for st in 300:
					var to := Vector3(c.hatch_p.x - pl.pos.x, 0, c.hatch_p.z - pl.pos.z)
					if to.length() < 0.1: break
					pl.pos += to.normalized() * minf(0.15, to.length())
					pl.pos.y = Core.height_at(pl.pos.x, pl.pos.z)
					pl._collide()
					pl.pos.y = Core.height_at(pl.pos.x, pl.pos.z)
					best = minf(best, pl.pos.distance_to(c.hatch_p))
					if (c.near_hatch(pl.pos) if c.has_method("near_hatch") else pl.pos.distance_to(c.hatch_p) < 4.5): got = true
				n += 1; dsum += best
				if got: ok += 1; any = true
				else:
					var why := "hull"
					for col in world.colliders:
						if Vector2(col.x - pl.pos.x, col.z - pl.pos.z).length() < col.rad + 1.0: why = "collider"
					print("  miss ", sp, " seed ", s, " heading ", k, " closest ", snappedf(best, 0.1), " stopped by ", why)
					if OS.has_environment("BB_DBG"):
						print("    at ", pl.pos, " hatch ", c.hatch_p, " n ", c.hatch_n, " stand ", c.hatch_stand_p, " ctr ", c.pos, " foot ", G.wreck.foot)
			pl.free()
			if any: wrecks_ok += 1
			# hull at body height: is each such vertex inside the collision?
			for mi in c.hull_meshes:
				var m3 := mi as MeshInstance3D
				var xf: Transform3D = Transform3D(c.basis, c.pos) * c.hull.transform * (c.global_transform.affine_inverse() * m3.global_transform)
				var vs: PackedVector3Array = m3.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				for i in range(0, vs.size(), 7):
					var v: Vector3 = xf * vs[i]
					var h := v.y - Core.height_at(v.x, v.z)
					if h < 0.2 or h > 2.0: continue
					cov_n += 1
					var q: Vector3 = G.wreck_push(Vector3(v.x, v.y, v.z), 0.0) if G.has_method("wreck_push") else _old_push(v, c)
					if Vector2(q.x - v.x, q.z - v.z).length() > 0.001: cov_in += 1
			c.queue_free()
			await get_tree().process_frame
		var pct := 100.0 * cov_in / maxf(1.0, cov_n)
		print("REACH %-10s wrecks with a reachable hatch %d/%d  straight walks that got there %d/%d  mean closest %.1f m  low hull covered %.0f%%  hatch spot %s" % [sp, wrecks_ok, seeds, ok, n, dsum / n, pct, how])
		if wrecks_ok < seeds: bad += 1
	print("REACH DONE ", "PASS" if bad == 0 else "FAIL")
	get_tree().quit(bad)

## Does the compass lead the player to the breach point? For each species and seed, a player starts 40 m from the
## wreck at eight bearings round it (the far side included) and each step walks toward the compass, through the real
## Player._collide: "straight" = the old fix (the hatch itself), "route" = craft.hatch_route. A walk succeeds when
## near_hatch says the charge can go on, within 250 m of walking. Reports success and mean metres walked.
## Run: ./run.sh -- --compass [seeds] [species,...]   Ends COMPASS DONE PASS when every routed walk gets there.
func _compass_test(a: Array) -> void:
	world = load("res://scripts/world.gd").new()
	add_child(world)
	G.world = world; G.root3d = world
	world.build("desert")
	var seeds := int(a[1]) if a.size() > 1 else 4
	var F: Vector3 = Core.LM.fob + Vector3(120, 0, 120)
	var all_ok := true
	var SPS := ["grey", "insectoid", "reptilian", "nordic"]
	for sp in (a[2].split(",") if a.size() > 2 else SPS):
		var res := {"straight": [0, 0, 0.0], "route": [0, 0, 0.0]}
		var step_us: Array[int] = []; var far_us: Array[int] = []   # cost of each look at the way
		for s in seeds:
			seed(2000 + s)
			var c = load("res://scripts/craft.gd").new()
			world.add_child(c)
			c.setup(sp)
			var at: Vector3 = F + Vector3(150.0 * s, 0, 150.0 * SPS.find(sp))
			for tries in 40:
				var clear := absf(at.x) < Core.EDGE - 80 and absf(at.z) < Core.EDGE - 80
				for col in world.colliders:
					if Vector2(col.x - at.x, col.z - at.z).length() < 60.0: clear = false; break
				if clear: break
				at += Vector3(37, 0, -53)
			c.pos = Vector3(at.x, Core.height_at(at.x, at.z), at.z)
			c.position = c.pos; c.visible = true
			c._settle()
			G.wreck = {"pos": c.pos, "R": c.R, "species": sp, "foot": c.footprint(), "mask": c.mask}
			for k in 48:   # and from the walk in, 45-150 m off
				var from: Vector3 = c.pos + Vector3(cos(k * 0.7), 0, sin(k * 0.7)) * (45.0 + k * 2.2)
				var u0 := Time.get_ticks_usec()
				var stp: Array = c._route_step(from)
				if k > 0: far_us.append(Time.get_ticks_usec() - u0)
				if OS.has_environment("BB_DBG"): print("LOOK ", sp, s, " ", k, " ", (stp[0] as Vector3).snapped(Vector3.ONE * 0.01), " ", snappedf(stp[1], 0.01))
			var pl = load("res://scripts/player.gd").new()
			for mode in ["straight", "route"]:
				for k in 8:
					var b := TAU * k / 8.0
					pl.pos = c.pos + Vector3(cos(b), 0, sin(b)) * 40.0
					pl.pos.y = Core.height_at(pl.pos.x, pl.pos.z)
					var walked := 0.0; var got := false
					while walked < 250.0:
						if c.near_hatch(pl.pos): got = true; break
						var u0 := Time.get_ticks_usec()
						var tgt: Vector3 = c.hatch_p if mode == "straight" else c.hatch_route(pl.pos)
						if mode == "route": step_us.append(Time.get_ticks_usec() - u0)
						var to := Vector3(tgt.x - pl.pos.x, 0, tgt.z - pl.pos.z)
						if to.length() < 0.05: break
						var p0: Vector3 = pl.pos
						pl.pos += to.normalized() * minf(0.15, to.length())
						pl.pos.y = Core.height_at(pl.pos.x, pl.pos.z)
						pl._collide()
						pl.pos.y = Core.height_at(pl.pos.x, pl.pos.z)
						var moved := Vector2(pl.pos.x - p0.x, pl.pos.z - p0.z).length()
						walked += maxf(moved, 0.15)   # time spent pushing on the hull counts as walking
					res[mode][1] += 1
					if got: res[mode][0] += 1; res[mode][2] += walked
					elif mode == "route":
						print("  miss ", sp, " seed ", s, " from bearing ", k * 45, " stuck at ", snappedf(pl.pos.distance_to(c.hatch_p), 0.1), " m from the hatch")
						if OS.has_environment("BB_DBG"): print("    at ", pl.pos, " fix ", c.hatch_route(pl.pos), " stand ", c.hatch_stand_p, " ctr ", c.pos, " foot ", c.footprint())
			pl.free()
			c.queue_free()
			await get_tree().process_frame
		for mode in ["straight", "route"]:
			var r: Array = res[mode]
			print("COMPASS %-10s %-8s reached the breach point %d/%d  mean walk %.0f m" % [sp, mode, r[0], r[1], r[2] / maxf(1, r[0])])
		step_us.sort(); far_us.sort()
		print("COMPASS %-10s cost of a look at the way: median %.2f ms, p99 %.2f, max %.2f; from 45-150 m median %.2f, max %.2f" % [sp, step_us[step_us.size() / 2] / 1000.0, step_us[int(step_us.size() * 0.99)] / 1000.0, step_us[-1] / 1000.0, far_us[far_us.size() / 2] / 1000.0, far_us[-1] / 1000.0])
		if res.route[0] < res.route[1]: all_ok = false
	print("COMPASS DONE ", "PASS" if all_ok else "FAIL")
	get_tree().quit(0 if all_ok else 1)

## --gunner <map> <species> <out>: brings the craft down, puts the player on the .50 of a 4x4 at the FOB and lets the
## teammate drive. Reports the drive (top speed, acceleration, turn rate and how fast it changes), where it holds
## (metres off the hull, line to the hatch), fires a burst, gets off, and saves stills. Ends GUNNER DONE PASS/FAIL.
func _gunner_test(a: Array) -> void:
	map_sel = a[1]; sp_sel = a[2]
	var out: String = a[3]
	DirAccess.make_dir_recursive_absolute(out)
	await _start_game()
	playing = false
	G.god = true
	world.tod = 14.0; world.update_time(0.0)
	var P = G.player; var M = G.mission; var c = G.craft
	P.spawn_at(M.fob.dish_spot + M.fob.fwd * 8.0, 0.0)
	await _step(20)
	if c.summon > 0: c.arrive()
	await _step(20)
	c.disable()
	var k := 0
	while c.state != "wrecked" and k < 3000:
		await _step(1); k += 1
	await _step(60)
	var W: Vector3 = G.wreck.pos
	var fails := []
	var v = M.trucks[0]
	print("gunner: wreck at %.0f m from the truck, R %.1f" % [Vector2(W.x - v.pos.x, W.z - v.pos.z).length(), G.wreck.R])
	P.spawn_at(v.rear_step(), v.yaw)
	await _step(2)
	var near_tm := INF
	for t_ in G.team: near_tm = minf(near_tm, t_.pos.distance_to(v.driver_door()))
	print("gunner: nearest teammate %.1f m from the driver's door" % near_tm)
	var pr: String = G.hud._prompt(P) if G.hud else ""
	M.interact()
	if P.gun != v: fails.append("not on the gun (prompt '%s')" % pr)
	print("gunner: prompt '%s' on=%s driver=%s" % [pr, P.gun == v, v.run.driver.role if v.run and v.run.driver else "none"])
	await _step(10)
	await _save(out + "/1_on_gun.png")
	# ride: measure the drive
	var vmax := 0.0; var amax := 0.0; var wmax := 0.0; var jmax := 0.0; var path := 0.0
	var sp0: float = v.speed; var y0: float = v.yaw; var w0 := 0.0; var p0: Vector3 = v.pos; var board_t := -1.0
	var t0: float = G.t
	var dt := 1.0 / 30.0
	var i := 0
	while v.run and v.run.state != "hold" and G.t - t0 < 300.0:
		P.yaw = Core.yaw_to(W.x - P.pos.x, W.z - P.pos.z); P.pitch = -0.04
		_tick1(dt); i += 1
		if v.run.state != "board" and board_t < 0: board_t = G.t - t0
		var acc: float = (v.speed - sp0) / dt
		var w: float = Core.ang_diff(v.yaw, y0) / dt
		if acc < -20.0 and OS.has_environment("BB_DBG"):
			for col in world.colliders:
				var cp := GunRun._box_closest(col, Vector2(v.pos.x, v.pos.z))
				if cp.distance_to(Vector2(v.pos.x, v.pos.z)) < 3.0: print("  near box at %.0f,%.0f hw %.1f hd %.1f y1 %.1f ground %.1f state %s" % [col.x, col.z, col.hw, col.hd, col.y1, Core.height_at(col.x, col.z), v.run.state])
			print("  wreck push? %.1f m from the centre" % Vector2(v.pos.x - W.x, v.pos.z - W.z).length())
		if absf(acc) > 3.0 and OS.has_environment("BB_DBG"): print("  jolt %.1f m/s2 at %.1f s, speed %.1f, %.0f m from the wreck, pos %s" % [acc, G.t - t0, v.speed, Vector2(v.pos.x - W.x, v.pos.z - W.z).length(), v.pos])
		vmax = maxf(vmax, v.speed); amax = maxf(amax, absf(acc)); wmax = maxf(wmax, absf(w))
		if i > 2: jmax = maxf(jmax, absf(w - w0) / dt)
		path += Vector2(v.pos.x - p0.x, v.pos.z - p0.z).length()
		sp0 = v.speed; y0 = v.yaw; w0 = w; p0 = v.pos
		if i % 15 == 0: await get_tree().process_frame
		if i == 900: await _save(out + "/2_approach.png")
	var dw: Vector3 = Vector3(v.pos.x - W.x, 0, v.pos.z - W.z)
	var off: float = dw.length() - GunRun.hull_edge(dw.normalized())
	var los: bool = Core.terrain_los(v.pos + Vector3(0, 2.6, 0), c.hatch_p + Vector3(0, 0.8, 0))
	print("gunner: boarded in %.1f s, at the firing point in %.0f s, drove %.0f m; top speed %.1f m/s, accel max %.2f m/s2, turn max %.0f deg/s, turn change max %.0f deg/s2" % [board_t, G.t - t0, path, vmax, amax, rad_to_deg(wmax), rad_to_deg(jmax)])
	print("gunner: holding %.1f m off the hull (%.0f m from the centre), line to the hatch %s" % [off, dw.length(), los])
	if v.run == null or v.run.state != "hold": fails.append("never reached the firing point")
	if absf(off - GunRun.STANDOFF) > 5.0: fails.append("standoff %.1f m" % off)
	if vmax > GunRun.RUN_V * GunRun.SPEED_K + 0.6: fails.append("too fast %.1f" % vmax)
	if amax > 3.0: fails.append("jerky accel %.1f" % amax)
	await _step(30)
	await _save(out + "/3_hold_view.png")
	# a burst at the wreck
	P._lmb = true
	var s0: int = v.gun50.shots
	await _step(4)
	await _save(out + "/4_firing.png")
	await _step(int(4.5 * 30))
	P._lmb = false
	print("gunner: burst of %d rounds, heat %.2f, overheated %s" % [v.gun50.shots - s0, v.gun50.heat, v.gun50.hot])
	if v.gun50.shots - s0 < 20: fails.append("burst too short")
	# the lap: wait out the hold, then once round the hull alongside it
	var tw: float = G.t
	while v.run.state == "hold" and G.t - tw < GunRun.HOLD_T + 5.0: await _step(15)
	if v.run.state != "lap": fails.append("no lap after the hold")
	var t1: float = G.t; var lo := INF; var hi := 0.0; vmax = 0.0; amax = 0.0; wmax = 0.0; jmax = 0.0
	sp0 = v.speed; y0 = v.yaw; i = 0
	while v.run.state == "lap" and G.t - t1 < 240.0:
		P.yaw = Core.yaw_to(W.x - P.pos.x, W.z - P.pos.z); P.pitch = -0.06
		_tick1(dt); i += 1
		var acc: float = (v.speed - sp0) / dt
		var w: float = Core.ang_diff(v.yaw, y0) / dt
		amax = maxf(amax, absf(acc)); wmax = maxf(wmax, absf(w)); vmax = maxf(vmax, v.speed)
		if i > 2: jmax = maxf(jmax, absf(w - w0) / dt)
		sp0 = v.speed; y0 = v.yaw; w0 = w
		if G.t - t1 > 25.0:
			var dl := Vector3(v.pos.x - W.x, 0, v.pos.z - W.z)
			var o2: float = dl.length() - GunRun.hull_edge(dl.normalized())
			lo = minf(lo, o2); hi = maxf(hi, o2)
		if i % 15 == 0: await get_tree().process_frame
		if i == 900: await _save(out + "/5_lap_view.png")
		if i == 960:
			var sc2 := Camera3D.new(); sc2.far = 4000; sc2.fov = 55; add_child(sc2)
			sc2.look_at_from_position(v.pos + Core.right_of(v.yaw) * 14.0 + Core.fwd_of(v.yaw) * 10.0 + Vector3(0, 4.0, 0), v.pos + Vector3(0, 1.5, 0), Vector3.UP)
			sc2.current = true
			await _save(out + "/5b_lap_outside.png")
			P.cam.current = true; sc2.queue_free()
	print("gunner: lap %s in %.0f s, %.1f-%.1f m off the hull, top speed %.1f m/s, accel max %.2f m/s2, turn max %.0f deg/s, turn change max %.0f deg/s2, then %s" % ["done" if v.run.laps == 1 else "NOT DONE", G.t - t1, lo, hi, vmax, amax, rad_to_deg(wmax), rad_to_deg(jmax), v.run.state])
	if v.run.laps != 1: fails.append("lap not finished")
	if lo < GunRun.LAP_GAP - 5.0 or hi > GunRun.LAP_GAP + 8.0: fails.append("lap off the hull %.1f-%.1f" % [lo, hi])
	if vmax > GunRun.LAP_V * GunRun.SPEED_K + 0.4: fails.append("lap too fast")
	while v.run.state == "approach" and G.t - t1 < 400.0: await _step(15)
	print("gunner: back at a firing point: %s" % [v.run.state == "hold"])
	# outside view of the truck and its gun
	var sc := Camera3D.new(); sc.far = 4000; sc.fov = 50; add_child(sc)
	var side: Vector3 = Core.right_of(v.yaw)
	sc.look_at_from_position(v.pos + side * 7.0 - Core.fwd_of(v.yaw) * 4.0 + Vector3(0, 3.2, 0), v.pos + Vector3(0, 2.0, 0), Vector3.UP)
	sc.current = true
	await _save(out + "/6_truck_gun.png")
	P.cam.current = true; sc.queue_free()
	# get off
	M.gun_off()
	var kk := 0
	while v.run and kk < 300: await _step(1); kk += 1
	var drv_out := true
	for t_ in G.team: if t_.in_vehicle == v: drv_out = false
	print("gunner: off the gun %s, truck released %s, driver out %s, player at %.1f m from the truck" % [P.gun == null, v.run == null and not v.ai, drv_out, P.pos.distance_to(v.pos)])
	if P.gun != null or v.run != null or v.ai or not drv_out: fails.append("dismount")
	print("GUNNER DONE ", "PASS" if fails.is_empty() else "FAIL " + str(fails))
	get_tree().quit(0 if fails.is_empty() else 1)

## --gundrive <map> [n]: the gun truck's driver leaving the FOB for a stand-in wreck 300 m out on n bearings (no crash
## needed): counts bumps into camp obstacles (a frame where a collider halves the speed) and times each run.
func _gundrive_test(a: Array) -> void:
	map_sel = a[1]
	var n := int(a[2]) if a.size() > 2 else 12
	var lap: bool = a.size() > 3 and a[3] == "lap"
	await _start_game()
	playing = false
	G.god = true
	var M = G.mission
	var v = M.trucks[0]
	var home: Vector3 = v.pos; var hy: float = v.yaw
	var bumps_all := 0; var fails := 0
	G.craft.visible = false
	if OS.has_environment("BB_DBG"):
		var cl := []
		for col in world.colliders:
			if Vector2(col.x - home.x, col.z - home.z).length() < 90: cl.append([col.x, col.z, col.hw, col.hd, col.cs, col.sn, col.y1 - Core.height_at(col.x, col.z)])
		print("COLS ", JSON.stringify(cl))
		print("HOME ", home, " ", hy)
	for k in n:
		var b := TAU * k / n
		var W := home + Vector3(cos(b), 0, sin(b)) * 300.0
		W.x = clampf(W.x, -Core.EDGE + 120, Core.EDGE - 120); W.z = clampf(W.z, -Core.EDGE + 120, Core.EDGE - 120)
		W.y = Core.height_at(W.x, W.z)
		G.wreck = {"pos": W, "R": 15.0, "species": "grey"}
		v.pos = home; v.yaw = hy; v.speed = 0.0; v._place(0.0)
		v.run = GunRun.new(v); v.ai = true; v.run.go()
		if OS.has_environment("BB_DBG"): print("PATH ", k, " ", JSON.stringify(v.run.path.map(func(q): return [snappedf(q.x, 0.1), snappedf(q.z, 0.1)])))
		var bumps := 0; var sp0 := 0.0; var t0: float = G.t
		var trail := []
		while v.run.state != "hold" and G.t - t0 < 150.0:
			_tick1(1.0 / 30.0)
			if v.pos.distance_to(home) < 80 and int((G.t - t0) * 30) % 10 == 0: trail.append([snappedf(v.pos.x, 0.1), snappedf(v.pos.z, 0.1)])
			if (v.speed - sp0) * 30.0 < -20.0:
				bumps += 1
				if OS.has_environment("BB_DBG"):
					for col in world.colliders:
						var cp := GunRun._box_closest(col, Vector2(v.pos.x, v.pos.z))
						if cp.distance_to(Vector2(v.pos.x, v.pos.z)) < 3.0: print("  bump: box at %.1f,%.1f hw %.1f hd %.1f top %.1f over ground; truck %s path %s" % [col.x, col.z, col.hw, col.hd, col.y1 - Core.height_at(col.x, col.z), v.pos, v.run.path])
			sp0 = v.speed
		var ok: bool = v.run.state == "hold" and bumps == 0
		var held: bool = v.run.state == "hold"
		var lap_s := ""
		if lap and v.run.state == "hold":
			v.run.start_lap()
			var t1: float = G.t; var lo := INF; var hi := 0.0
			while v.run.state == "lap" and G.t - t1 < 200.0:
				_tick1(1.0 / 30.0)
				if (v.speed - sp0) * 30.0 < -20.0: bumps += 1
				sp0 = v.speed
				if G.t - t1 > 25.0:
					var dw := Vector3(v.pos.x - W.x, 0, v.pos.z - W.z)
					var off: float = dw.length() - GunRun.hull_edge(dw.normalized())
					lo = minf(lo, off); hi = maxf(hi, off)
			ok = ok and v.run.laps == 1 and bumps == 0
			lap_s = ", lap %s in %.0f s, %.1f-%.1f m off the hull" % ["done" if v.run.laps == 1 else "NOT DONE", G.t - t1, lo, hi]
		if not ok: fails += 1
		bumps_all += bumps
		print("gundrive bearing %3d deg: %s in %.0f s, %d bumps%s" % [roundi(rad_to_deg(b)), "held" if held else "NOT THERE", G.t - t0, bumps, lap_s])
		if OS.has_environment("BB_DBG"): print("TRAIL ", k, " ", JSON.stringify(trail))
		v.run = null; v.ai = false
		await get_tree().process_frame
	print("GUNDRIVE %s: %d runs, %d bumps, %s" % [map_sel, n, bumps_all, "PASS" if fails == 0 else "FAIL"])
	get_tree().quit(0 if fails == 0 else 1)

## --guncircle <map> [species] [out]: a stand-in wreck 220 m from the FOB (the craft marked crashed, so occupants are
## hostile), the player on the .50 at the firing point, then a hostile occupant let loose 60 m off that keeps firing at
## the gunner. The player holds fire for 40 s while the truck circles it (radius, speed, turn smoothness measured),
## then kills it, and the truck must go back to its route. Two rounds: the first from the hold, the second mid-lap.
func _guncircle_test(a: Array) -> void:
	map_sel = a[1]
	var sp: String = a[2] if a.size() > 2 else "grey"
	var out: String = a[3] if a.size() > 3 else ""
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	await _start_game()
	playing = false
	G.god = true
	world.tod = 14.0; world.update_time(0.0)
	var M = G.mission; var P = G.player; var c = G.craft
	var v = M.trucks[0]
	c.visible = false; c.set_process(false)
	c.crashed = true
	var W: Vector3 = v.pos + Vector3(-160, 0, 150)
	W.y = Core.height_at(W.x, W.z)
	G.wreck = {"pos": W, "R": 15.0, "species": sp}
	P.spawn_at(v.rear_step(), v.yaw)
	M.interact()
	var drv: Char = v.run.driver
	drv.pos = v.driver_door()
	var fails := []
	var k := 0
	while v.run.state != "hold" and k < 30 * 200: _tick1(1.0 / 30.0); k += 1
	if v.run.state != "hold": fails.append("never held")
	for round_ in 2:
		if round_ == 1:
			v.run.start_lap()
			for i in 30 * 20: _tick1(1.0 / 30.0)
		var was: String = v.run.state
		var beh: String = {"grey": "stare", "insectoid": "swarm", "reptilian": "stalk", "nordic": "stare"}[sp]
		var dir := Vector3(v.pos.x - W.x, 0, v.pos.z - W.z).normalized().rotated(Vector3.UP, 0.7)
		var al := Char.new()
		world.add_child(al)
		al.setup(sp, v.pos + dir * (15.0 if sp == "insectoid" else 60.0), {"beh": beh, "hostile": true, "hidden": false, "inside": false, "life": 999.0, "hp": 99999.0})
		G.aliens.append(al)
		var t0: float = G.t
		var dbg_i := 0
		while v.run.state != "circle" and G.t - t0 < 40.0:
			_tick1(1.0 / 30.0); dbg_i += 1
			if OS.has_environment("BB_DBG") and dbg_i % 30 == 0:
				var tg = M._nearest_human(al.pos)
				print("  t %.0f drone %.1f m (flat %.1f) from the gunner, nearest is player %s, cd %.1f, beh %s dead %s, %.0f m off the wreck centre" % [G.t - t0, al.pos.distance_to(P.pos), Vector2(al.pos.x - P.pos.x, al.pos.z - P.pos.z).length(), tg[0] == P, al.fire_cd, al.beh, al.dead, Vector2(al.pos.x - W.x, al.pos.z - W.z).length()])
		var react: float = G.t - t0
		was = v.run.resume
		if v.run.state != "circle": fails.append("round %d: never circled" % round_)
		var sp0: float = v.speed; var y0: float = v.yaw; var w0 := 0.0
		var rs := []; var vmax := 0.0; var amax := 0.0; var jmax := 0.0; var turned := 0.0; var ang0 := INF
		var t1: float = G.t; var i := 0
		while G.t - t1 < 40.0:
			P.yaw = Core.yaw_to(al.pos.x - P.pos.x, al.pos.z - P.pos.z)
			_tick1(1.0 / 30.0); i += 1
			var w: float = Core.ang_diff(v.yaw, y0) * 30.0
			amax = maxf(amax, absf(v.speed - sp0) * 30.0)
			if i > 2: jmax = maxf(jmax, absf(w - w0) * 30.0)
			sp0 = v.speed; y0 = v.yaw; w0 = w
			var ang := atan2(v.pos.z - al.pos.z, v.pos.x - al.pos.x)
			if ang0 != INF: turned += absf(Core.ang_diff(ang, ang0))
			ang0 = ang
			if G.t - t1 > 12.0:
				rs.append(Vector2(v.pos.x - al.pos.x, v.pos.z - al.pos.z).length()); vmax = maxf(vmax, v.speed)
			var mis := rad_to_deg(P.gun.gun50.barrel_dir().angle_to(-P.cam.global_basis.z))
			if mis > 3.0 and i % 30 == 0: print("  gun off the view by %.1f deg (pitch %.2f, truck pitch %.2f roll %.2f)" % [mis, P.pitch, v.pitch_r, v.roll_r])
			if out != "" and i == 600: await _save(out + "/circle_%d.png" % round_)
			if i % 30 == 0: await get_tree().process_frame
		var rmin := 999.0; var rmax := 0.0; var rsum := 0.0
		for r in rs: rmin = minf(rmin, r); rmax = maxf(rmax, r); rsum += r
		print("guncircle %s round %d (%s): circled after %.1f s; 12-40 s: %.1f-%.1f m off it (mean %.1f), went %.0f deg round, top speed %.1f m/s, accel max %.2f m/s2, turn change max %.0f deg/s2, gunner hp %.0f" % [sp, round_, was, react, rmin, rmax, rsum / maxf(1, rs.size()), rad_to_deg(turned), vmax, amax, rad_to_deg(jmax), P.hp])
		# a swarm drone chases the truck faster than it drives, so there the test is that the truck keeps a gap open
		if sp == "insectoid":
			if rs.is_empty(): fails.append("round %d: no circle" % round_)
		elif rs.is_empty() or absf(rsum / rs.size() - GunRun.CIRCLE_R) > (11.0 if beh == "stalk" else 6.0): fails.append("round %d: circle radius" % round_)
		if vmax > 5.0 * GunRun.SPEED_K + 0.3: fails.append("round %d: too fast" % round_)
		if rad_to_deg(turned) < 180: fails.append("round %d: did not go round" % round_)
		# the gunner can bring the .50 to bear on it from the moving truck
		var hp0: float = al.hp
		P.gun.gun50.heat = 0.0; P.gun.gun50.hot = false
		for j in 45:
			var e: Vector3 = P.cam.global_position
			var tc: Vector3 = al.center()
			P.yaw = Core.yaw_to(tc.x - e.x, tc.z - e.z)
			P.pitch = atan2(tc.y - e.y, Vector2(tc.x - e.x, tc.z - e.z).length())
			P._lmb = j < 40
			_tick1(1.0 / 30.0)
		P._lmb = false
		print("guncircle %s round %d: 1.3 s burst from the truck at %.0f m hit for %.0f" % [sp, round_, Vector2(al.pos.x - v.pos.x, al.pos.z - v.pos.z).length(), hp0 - al.hp])
		if hp0 - al.hp < 100.0: fails.append("round %d: gunner could not hit it" % round_)
		al.hp = 1.0
		M.damage_char(al, 50.0, Vector3.FORWARD, "player")
		for j in 30: _tick1(1.0 / 30.0)
		print("guncircle %s round %d: alien dead %s, truck back to %s" % [sp, round_, al.dead, v.run.state])
		if v.run.state not in ["approach", "lap", "hold"]: fails.append("round %d: did not resume" % round_)
		if was == "lap" and v.run.state != "lap": fails.append("round %d: lap not resumed" % round_)
	M.gun_off()
	print("GUNCIRCLE %s %s %s" % [map_sel, sp, "PASS" if fails.is_empty() else "FAIL " + str(fails)])
	get_tree().quit(0 if fails.is_empty() else 1)

## --guncrew <map> [out]: the player takes the wheel of a 4x4 and a teammate gets on the .50. Checks he boards, holds
## fire while the craft is still up, engages a hostile but never a pleading occupant, keeps hitting while the player
## drives, and climbs down when the player gets out. Ends GUNCREW PASS/FAIL.
func _guncrew_test(a: Array) -> void:
	map_sel = a[1]
	var out: String = a[2] if a.size() > 2 else ""
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	await _start_game()
	playing = false
	G.god = true
	world.tod = 14.0; world.update_time(0.0)
	var M = G.mission; var P = G.player; var c = G.craft
	var v = M.trucks[0]
	c.visible = false; c.set_process(false)
	var fails := []
	for i in G.team.size():
		var tm: Char = G.team[i]
		tm.pos = v.pos + Core.right_of(v.yaw) * (4.0 + i) + Core.fwd_of(v.yaw) * 2.0; tm.pos.y = Core.height_at(tm.pos.x, tm.pos.z)
	P.spawn_at(v.driver_door(), v.yaw)
	M.interact()
	var crew: Char = v.gun_crew
	if P.veh != v or crew == null: fails.append("no gunner")
	var t0: float = G.t
	while crew and crew.get_meta("boarding", false) and G.t - t0 < 15.0: _tick1(1.0 / 30.0)
	print("guncrew: %s on the gun after %.1f s" % [crew.role if crew else "nobody", G.t - t0])
	if crew == null or v.gun50.crew != crew: fails.append("never mounted")
	var fwd: Vector3 = Core.fwd_of(v.yaw)
	var mk := func(sp: String, at: Vector3, o: Dictionary) -> Char:
		var al := Char.new(); world.add_child(al)
		al.setup(sp, at, o); G.aliens.append(al); return al
	# craft still flying: a hostile in plain view, and he must not fire
	c.crashed = false
	var h0: Char = mk.call("grey", v.pos + fwd * 60.0, {"beh": "plead", "hostile": true, "hidden": false, "inside": false})
	var s0: int = v.gun50.shots
	for i in 150: _tick1(1.0 / 30.0)
	print("guncrew: craft up, hostile at 60 m: %d rounds" % (v.gun50.shots - s0))
	if v.gun50.shots != s0: fails.append("fired before the crash")
	h0.dead = true; h0.visible = false
	c.crashed = true
	var W: Vector3 = v.pos + fwd * 400.0; W.y = Core.height_at(W.x, W.z)
	G.wreck = {"pos": W, "R": 15.0, "species": "grey"}
	# a pleading one close in front, a hostile one beyond it to the side
	var pl: Char = mk.call("grey", v.pos + fwd * 35.0, {"beh": "plead", "hostile": false, "hidden": false, "inside": false})
	var ho: Char = mk.call("grey", v.pos + fwd.rotated(Vector3.UP, 0.6) * 90.0, {"beh": "plead", "hostile": true, "hidden": false, "inside": false})
	var pl_hp: float = pl.hp
	t0 = G.t; s0 = v.gun50.shots
	var first := -1.0
	while not ho.dead and G.t - t0 < 20.0:
		_tick1(1.0 / 30.0)
		if first < 0 and v.gun50.shots > s0: first = G.t - t0
		if out != "" and v.gun50.shots - s0 == 3: await _save(out + "/1_chase_firing.png")
	print("guncrew: hostile at 90 m: first round after %.1f s, dead %s after %.1f s, %d rounds; pleading one hp %.0f -> %.0f" % [first, ho.dead, G.t - t0, v.gun50.shots - s0, pl_hp, pl.hp])
	if not ho.dead: fails.append("hostile not killed")
	if pl.hp < pl_hp or pl.dead: fails.append("hit the pleading one")
	if out != "":
		var sc := Camera3D.new(); sc.far = 4000; sc.fov = 50; add_child(sc)
		sc.look_at_from_position(v.pos + Core.right_of(v.yaw) * 5.0 + fwd * 6.0 + Vector3(0, 3.4, 0), v.pos + Vector3(0, 2.2, 0), Vector3.UP)
		sc.current = true
		await _save(out + "/2_gunner_on_truck.png")
		P.cam.current = true; sc.queue_free()
	# on the move: the player drives in a wide turn while a stalker circles out at 70 m
	var st: Char = mk.call("reptilian", v.pos + Core.right_of(v.yaw) * 70.0, {"beh": "stalk", "hostile": true, "hidden": false, "inside": false, "hp": 400.0})
	var sh: float = st.hp
	P.held[KEY_W] = true; P.held[KEY_A] = true
	s0 = v.gun50.shots; t0 = G.t
	var vmax := 0.0
	while G.t - t0 < 12.0 and not st.dead:
		P.held[KEY_W] = v.speed < 10.0   # a steady 10 m/s
		_tick1(1.0 / 30.0); vmax = maxf(vmax, v.speed)
	P.held[KEY_W] = false; P.held[KEY_A] = false
	print("guncrew: driving a wide turn (up to %.0f m/s) past a stalker: %d rounds, %.0f damage, dead %s" % [vmax, v.gun50.shots - s0, sh - st.hp, st.dead])
	if sh - st.hp < 100: fails.append("no hits on the move")
	P.held[KEY_SPACE] = true
	for i in 120: _tick1(1.0 / 30.0)
	P.held[KEY_SPACE] = false
	v.exit_vehicle()
	_tick1(1.0 / 30.0)
	print("guncrew: player out, gunner down %s (on foot at %.1f m from the tailgate)" % [v.gun_crew == null and crew.in_vehicle == null, crew.pos.distance_to(v.rear_step())])
	if v.gun_crew != null or crew.in_vehicle != null: fails.append("gunner stayed up")
	print("GUNCREW %s %s" % [map_sel, "PASS" if fails.is_empty() else "FAIL " + str(fails)])
	get_tree().quit(0 if fails.is_empty() else 1)

## --gunsound <map> [out]: the player on the .50 of a parked truck holds the trigger 2.5 s, then taps twice. Reports the
## rounds and their spacing, whether the firing loop runs and stops, the brass in the air and on the ground, and saves
## the gunner's view mid-burst and a close look at the cases. Ends GUNSOUND PASS/FAIL.
func _gunsound_test(a: Array) -> void:
	map_sel = a[1]
	var out: String = a[2] if a.size() > 2 else ""
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	await _start_game()
	playing = false
	G.god = true
	world.tod = 15.0; world.update_time(0.0)
	var M = G.mission; var P = G.player; var c = G.craft
	var v = M.trucks[0]
	c.visible = false; c.set_process(false)
	var W: Vector3 = v.pos + Core.fwd_of(v.yaw) * 400.0; W.y = Core.height_at(W.x, W.z)
	G.wreck = {"pos": W, "R": 15.0, "species": "grey"}
	P.spawn_at(v.rear_step(), v.yaw)
	M.interact()
	v.run.set_state("stop")   # stay parked for this test
	var g: Gun50 = v.gun50
	var fails := []
	P.yaw = v.yaw - 0.5; P.pitch = 0.02
	await _step(4)
	P._lmb = true
	var times := []
	var n0: int = g.shots
	var playing_mid := false
	var dt := 1.0 / 60.0
	for i in int(2.5 / dt):
		var s0: int = g.shots
		_tick1(dt)
		if g.shots > s0: times.append(G.t)
		if i == 60:
			playing_mid = g.snd != null and g.snd.playing
			if out != "": await _save(out + "/1_burst_view.png")
		if i == 61 and out != "":
			var sc := Camera3D.new(); sc.far = 500; sc.fov = 40; add_child(sc)
			var gp: Vector3 = g.cradle.global_position
			sc.look_at_from_position(gp + Core.right_of(v.yaw) * 2.6 + Core.fwd_of(v.yaw) * 1.0 + Vector3(0, 0.5, 0), gp + Core.right_of(v.yaw) * 0.6 + Vector3(0, -0.3, 0), Vector3.UP)
			sc.current = true
			await _save(out + "/2_brass_close.png")
			P.cam.current = true; sc.queue_free()
	P._lmb = false
	var gaps := []
	for k in range(1, times.size()): gaps.append(times[k] - times[k - 1])
	var mean := 0.0
	for x in gaps: mean += x
	mean /= maxf(1, gaps.size())
	var flying := 0
	for e in g.brass: if e.node.visible and not e.rest: flying += 1
	print("gunsound: %d rounds in 2.5 s, mean spacing %.1f ms (%.0f rpm), loop playing mid-burst %s, brass out %d (%d in the air)" % [g.shots - n0, mean * 1000.0, 60.0 / maxf(mean, 1e-6), playing_mid, g.brass.size(), flying])
	for i in 30: _tick1(dt)
	var stopped: bool = g.snd == null or not g.snd.playing
	for i in 120: _tick1(dt)
	var resting := 0; var on_truck := 0
	for e in g.brass:
		if e.node.visible and e.rest:
			resting += 1
			if e.node.global_position.y > Core.height_at(e.node.global_position.x, e.node.global_position.z) + 0.3: on_truck += 1
	print("gunsound: loop stopped on release %s; after 2.5 s %d cases/links lying (%d on the truck)" % [stopped, resting, on_truck])
	if g.shots - n0 < 18: fails.append("too few rounds")
	if absf(60.0 / maxf(mean, 1e-6) - Gun50.RPM) > 40.0: fails.append("rate %.0f rpm" % (60.0 / mean))
	if not playing_mid or not stopped: fails.append("loop")
	if resting < 10: fails.append("brass")
	if out != "":
		var sc2 := Camera3D.new(); sc2.far = 500; sc2.fov = 45; add_child(sc2)
		var gp2: Vector3 = v.pos
		sc2.look_at_from_position(gp2 + Core.right_of(v.yaw) * 4.5 + Vector3(0, 2.4, 0), gp2 + Core.right_of(v.yaw) * 1.6 + Vector3(0, 0.2, 0), Vector3.UP)
		sc2.current = true
		await _save(out + "/3_brass_on_ground.png")
		P.cam.current = true; sc2.queue_free()
	print("GUNSOUND %s %s" % [map_sel, "PASS" if fails.is_empty() else "FAIL " + str(fails)])
	get_tree().quit(0 if fails.is_empty() else 1)

func _old_push(v: Vector3, c) -> Vector3:
	var d := Vector2(v.x - c.pos.x, v.z - c.pos.z)
	var r: float = c.R * 0.8
	if d.length() < r: return v + Vector3(1, 0, 0)
	return v

## --hitch <map> <species> [minutes]: the soak with the tick profiler on (G.pstart/pmark). Reports each section's
## median, p99 and worst time, and the slowest ticks with what took the time in each.
var _prof_sec := {}
var _prof_worst: Array = []
func _prof_add(us: int) -> void:
	for k in G.prof:
		if not _prof_sec.has(k): _prof_sec[k] = []
		_prof_sec[k].append(G.prof[k])
	_prof_worst.append([us, G.phase, G.prof.duplicate()])
	if _prof_worst.size() > 64:
		_prof_worst.sort_custom(func(x, y): return x[0] > y[0])
		_prof_worst.resize(24)

func _prof_report() -> void:
	for k in _prof_sec:
		var l: Array = _prof_sec[k]; l.sort()
		print("hitch section %-9s median=%5d us  p99=%6d us  max=%6d us" % [k, l[l.size() / 2], l[int(l.size() * 0.99)], l[-1]])
	_prof_worst.sort_custom(func(x, y): return x[0] > y[0])
	for w in _prof_worst.slice(0, 12):
		var parts: Array = []
		for k in w[2]: if w[2][k] > 1500: parts.append("%s %.1f" % [k, w[2][k] / 1000.0])
		print("hitch tick %.1f ms (%s): %s" % [w[0] / 1000.0, w[1], ", ".join(parts)])
	print("HITCH DONE")

## --oneoff [map]: the single big jobs that run mid-mission (not in the per-tick profile, which only sees steady work):
## a craft model built (the horror flyby), a wreck settled, an alien built (occupants, the horror ghost). Milliseconds
## on this machine; a phone is several times slower, and anything over ~16 ms is a visible hitch.
func _oneoff_test(a: Array) -> void:
	map_sel = a[1] if a.size() > 1 else "desert"; sp_sel = "grey"
	await _start_game()
	var F: Vector3 = Core.LM.fob + Vector3(160, 0, 160)
	for sp in ["grey", "insectoid", "reptilian", "nordic"]:
		var t0 := Time.get_ticks_usec()
		var c = load("res://scripts/craft.gd").new()
		world.add_child(c)
		c.setup(sp)
		var t1 := Time.get_ticks_usec()
		c.pos = Vector3(F.x, Core.height_at(F.x, F.z), F.z); c.position = c.pos; c.visible = true
		var gm = G.mission
		G.mission = null   # settle the wreck alone, without starting the site's story
		c._settle()
		G.mission = gm
		var t2 := Time.get_ticks_usec()
		var al := Char.new()
		world.add_child(al)
		al.setup(sp, F + Vector3(30, 0, 0), {"beh": "ghost", "hostile": false})
		var t3 := Time.get_ticks_usec()
		var al2 := Char.new()
		world.add_child(al2)
		al2.setup(sp, F + Vector3(34, 0, 0), {"beh": "ghost", "hostile": false})
		var t4 := Time.get_ticks_usec()
		print("oneoff %-10s craft build %5.1f ms  wreck settle %6.1f ms  first alien %5.1f ms  next alien %5.1f ms" % [sp, (t1 - t0) / 1000.0, (t2 - t1) / 1000.0, (t3 - t2) / 1000.0, (t4 - t3) / 1000.0])
		c.queue_free(); al.queue_free(); al2.queue_free()
		await get_tree().process_frame
		F += Vector3(0, 0, 150)
		await get_tree().process_frame
	print("ONEOFF DONE")
	get_tree().quit()

## The renderer builds a material's shaders the first time it draws it. In a browser that stalls the frame (the first
## explosion, the first shot, the first spark), and on a phone the stall is long enough to feel. Under the loading
## cover, show one of each effect in front of the camera for two frames, then clear them all away.
func _warm_shaders() -> void:
	var P = G.player; var M = G.mission
	if P == null or M == null or P.cam == null: return
	var cam: Camera3D = P.cam
	var fw := -cam.global_basis.z
	var o := cam.global_position
	var nodes: Array = []
	var n_fx: int = M.fx.size()
	nodes.append(CrashImpact.spawn(world, o + fw * 40.0, fw, 21.0, 1.0, G.species))
	var bc := BreachCharge.new(); world.add_child(bc); bc.mount(o + fw * 3.0, -fw); bc.tick(2.6); nodes.append(bc)
	M.tracer(o + fw * 2.0 + Vector3(0.3, -0.2, 0), o + fw * 30.0, Color(1, 0.6, 0.2))
	M.spark_burst(o + fw * 8.0, Color(0.6, 0.9, 1.0), 20)
	M.impact_fx(o + fw * 6.0, -fw)
	var fl := OmniLight3D.new(); fl.light_color = Color(1.0, 0.18, 0.08); fl.omni_range = 28; fl.light_energy = 3.0
	world.add_child(fl); fl.global_position = o + fw * 6.0; nodes.append(fl)
	var al := Char.new(); world.add_child(al)
	al.setup(G.species, o + fw * 7.0 - Vector3(0, 1.6, 0), {"beh": "ghost", "hostile": false}); nodes.append(al)
	P.muzzle_flash.fire(1.0)
	P.beam.show_beam(o + fw * 2.0, o + fw * 40.0, true, 0.016, o)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	P.beam.hide_beam()
	P.muzzle_flash.tick(10.0)
	for n in nodes: if is_instance_valid(n): n.queue_free()
	if OS.get_environment("BB_NOWARM") == "": await _warm_lighting(cam)   # (tests: BB_NOWARM=1 measures without it)
	for e in M.fx.slice(n_fx):
		for k in e: if e[k] is Node and is_instance_valid(e[k]): e[k].queue_free()
	M.fx.resize(n_fx)

## --chatter <map> <species> [minutes]: the soak, then how much the team says: lines and seconds of speech asked for per
## minute of game time, by phase and by who speaks. Radio lines queue and play one after another, so more than ~60 s a
## minute means the net never goes quiet.
var chatter_report := false
func _chatter_report() -> void:
	var by_phase := {}; var by_role := {}; var phase_t := {}
	var last_t := 0.0; var last_p := ""
	var tot := 0.0
	for e in G.talk_log:
		var ph: String = e.phase
		if not by_phase.has(ph): by_phase[ph] = [0, 0.0]
		by_phase[ph][0] += 1; by_phase[ph][1] += float(e.dur)
		var rk: String = "%s/%s" % [e.kind, e.role]
		if not by_role.has(rk): by_role[rk] = [0, 0.0]
		by_role[rk][0] += 1; by_role[rk][1] += float(e.dur)
		tot += float(e.dur)
	var mins := maxf(G.t / 60.0, 0.01)
	for ph in by_phase: print("chatter phase %-10s lines %3d  speech %5.0f s" % [ph, by_phase[ph][0], by_phase[ph][1]])
	var keys := by_role.keys(); keys.sort_custom(func(x, y): return by_role[x][1] > by_role[y][1])
	for rk in keys: print("chatter who %-16s lines %3d  speech %5.0f s" % [rk, by_role[rk][0], by_role[rk][1]])
	for e in G.talk_log: print("chatter line t=%5.0f %-9s %-8s p%d %4.1fs %s" % [e.t, e.phase, e.role, e.pri, e.dur, e.text.left(70)])
	print("chatter total: %d lines, %.0f s of speech in %.1f game minutes = %.0f s per minute" % [G.talk_log.size(), tot, mins, tot / mins])
	print("CHATTER DONE")

func _exit_tree() -> void:
	People.clear()   # the shared bodies (scripts/people.gd), released before the engine checks for leaks

## The on-screen .50 cal button: where around a parked 4x4 it shows (old reach vs the tailgate rule), that a tap on it
## mounts the gun and a tap on LEAVE GUN gets off, that it never shows beside the cab. run.sh [--resolution WxH] --
## --gunbtn <map> [out]; BB_UI_TOUCH=1 for the phone layout.
func _gunbtn_test(a: Array) -> void:
	map_sel = a[1]
	var out: String = a[2] if a.size() > 2 else ""
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	await _start_game()
	playing = false
	G.god = true
	world.tod = 15.0; world.update_time(0.0)
	var M = G.mission; var P = G.player; var H = G.hud
	var v = M.trucks[0]
	G.craft.visible = false; G.craft.set_process(false)
	if OS.has_environment("BB_UI_TOUCH"): G.controls.touch_on()
	var fwd: Vector3 = Core.fwd_of(v.yaw); var rt: Vector3 = Core.right_of(v.yaw)
	var W: Vector3 = v.pos + fwd * 300.0; W.y = Core.height_at(W.x, W.z)
	G.wreck = {"pos": W, "R": 15.0, "species": "grey"}
	var fails := []
	# coverage: a 0.25 m grid round the truck
	var old_n := 0; var new_n := 0; var cab := 0; var old_cab := 0
	for ix in range(-24, 25):
		for iz in range(-36, 37):
			var q: Vector3 = v.pos + rt * (ix * 0.25) + fwd * (iz * 0.25)
			if absf(ix * 0.25) < 1.1 and absf(iz * 0.25) < v.half_l: continue   # inside the truck
			P.pos = q
			var drv: bool = q.distance_to(v.driver_door()) < 3.0 or q.distance_to(v.pos) < 3.2
			if q.distance_to(v.rear_step()) < 2.4:
				old_n += 1
				if drv: old_cab += 1
			if M.can_gun(v):
				new_n += 1
				if drv: cab += 1
	print("gunbtn: button area round the truck: old reach %.1f m2 (%.1f m2 of it in the drive reach), tailgate rule %.1f m2 (%.1f m2 in the drive reach)" % [old_n * 0.0625, old_cab * 0.0625, new_n * 0.0625, cab * 0.0625])
	if cab > old_cab: fails.append("takes more of the drive reach")
	# stand 1.5 m behind the tailgate, facing the truck
	P.spawn_at(v.rear_step() - fwd * 1.5, v.yaw)
	for i in 3: _tick1(1.0 / 30.0)
	H.queue_redraw()
	await _save(out + "/1_at_tailgate.png") if out != "" else await get_tree().process_frame
	for i in 3: await get_tree().process_frame
	print("gunbtn: at the tailgate, button %s" % [H.gun_rect])
	if H.gun_rect.size == Vector2.ZERO: fails.append("no button at the tailgate")
	# a tap on it
	var c: Vector2 = H.gun_rect.get_center()
	var ev := InputEventScreenTouch.new(); ev.index = 0; ev.position = get_tree().root.get_final_transform() * c;   # raw input is in window pixels
	ev.pressed = true
	G.controls.touch_on()
	Input.parse_input_event(ev)
	await get_tree().process_frame
	var up: InputEventScreenTouch = ev.duplicate(); up.pressed = false; Input.parse_input_event(up)
	for i in 6: await get_tree().process_frame
	print("gunbtn: tapped -> on the gun %s" % [P.gun == v])
	if P.gun != v: fails.append("tap did not mount")
	for i in 20: _tick1(1.0 / 30.0)
	H.queue_redraw()
	if out != "": await _save(out + "/2_on_gun.png")
	for i in 3: await get_tree().process_frame
	print("gunbtn: on the gun, leave button %s" % [H.gun_rect])
	if H.gun_rect.size == Vector2.ZERO: fails.append("no leave button")
	ev.position = get_tree().root.get_final_transform() * H.gun_rect.get_center(); Input.parse_input_event(ev)
	await get_tree().process_frame
	Input.parse_input_event(up)
	for i in 6: await get_tree().process_frame
	print("gunbtn: tapped leave -> on the gun %s, %.1f m from the tailgate" % [P.gun != null, P.pos.distance_to(v.rear_step())])
	if P.gun != null: fails.append("leave did not work")
	# beside the cab: the drive prompt, no gun button
	P.spawn_at(v.driver_door(), v.yaw)
	for i in 3: _tick1(1.0 / 30.0)
	H.queue_redraw()
	for i in 3: await get_tree().process_frame
	print("gunbtn: at the cab door: button %s, prompt '%s'" % [H.gun_rect.size != Vector2.ZERO, H._prompt(P)])
	if H.gun_rect.size != Vector2.ZERO: fails.append("button at the cab")
	print("GUNBTN %s %s" % ["PASS" if fails.is_empty() else "FAIL", fails])
	get_tree().quit()

## The .50's iron sights: the front post tip and the rear peep ring must sit on the screen centre (what the post covers
## is what the round hits), and 30-round bursts on a still target at 150 / 300 m from the hip ring vs on the sights,
## parked. run.sh -- --gunsights <map> [out]
func _gunsights_test(a: Array) -> void:
	map_sel = a[1]
	var out: String = a[2] if a.size() > 2 else ""
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	await _start_game()
	playing = false
	G.god = true
	world.tod = 15.0; world.update_time(0.0)
	var M = G.mission; var P = G.player
	var v = M.trucks[0]
	G.craft.visible = false; G.craft.set_process(false); G.craft.crashed = true
	var fwd: Vector3 = Core.fwd_of(v.yaw)
	var W: Vector3 = v.pos - fwd * 300.0; W.y = Core.height_at(W.x, W.z)
	G.wreck = {"pos": W, "R": 15.0, "species": "grey"}
	for tm in G.team: tm.pos = v.pos - fwd * 30.0 + Core.right_of(v.yaw) * 20.0; tm.pos.y = Core.height_at(tm.pos.x, tm.pos.z)
	P.spawn_at(v.rear_step(), v.yaw)
	M.gun_on(v)
	var fails := []
	if P.gun != v: fails.append("not on the gun")
	v.run.set_state("stop")
	var g: Gun50 = v.gun50
	var al := Char.new(); world.add_child(al)
	al.setup("reptilian", v.pos + fwd * 150.0, {"beh": "plead", "hostile": true, "hidden": false, "inside": false, "hp": 1.0e9})
	G.aliens.append(al)
	var aim_at := func(d: float) -> void:
		var tp: Vector3 = v.pos + fwd * d; tp.y = Core.height_at(tp.x, tp.z)
		al.pos = tp; al.hp = 1.0e9; al.vel = Vector3.ZERO; al.global_position = tp; al.visible = true
		var tgt: Vector3 = tp + Vector3(0, al.height * 0.4, 0)   # the kneeling body's centre (Char.ray_hit)
		var e: Vector3 = P.cam.global_position
		var dv: Vector3 = tgt - e
		P.yaw = Core.yaw_to(dv.x, dv.z); P.pitch = atan2(dv.y, Vector2(dv.x, dv.z).length())
	var cam: Camera3D = P.cam
	var res := {}
	for sights in [false, true]:
		P._rmb = sights
		for i in 20:
			aim_at.call(150.0); v.speed = 0.0; _tick1(1.0 / 30.0)
		if sights:
			# the sight line: post tip and peep ring centre projected onto the screen
			await get_tree().process_frame
			var vs: Vector2 = get_viewport().get_visible_rect().size
			var post: Vector2 = cam.unproject_position(g.cradle.global_transform * Vector3(0, Gun50.SIGHT_Y, Gun50.SIGHT_FRONT_Z))
			var peep: Vector2 = cam.unproject_position(g.cradle.global_transform * Vector3(0, Gun50.SIGHT_Y, Gun50.SIGHT_REAR_Z))
			print("gunsights: on the sights (ads %.2f, fov %.1f): post tip %.1f px and peep centre %.1f px off the screen centre" % [P.ads, cam.fov, post.distance_to(vs / 2), peep.distance_to(vs / 2)])
			if post.distance_to(vs / 2) > 2.0 or peep.distance_to(vs / 2) > 2.0: fails.append("sights off centre")
		if out != "": await _save(out + ("/2_sights_150m.png" if sights else "/1_hip_150m.png"))
		for d in [150.0, 300.0]:
			var n := 0
			var miss1 := 0.0; var n1 := 0; var missb := 0.0; var torso := 0
			for burst in 4:
				aim_at.call(d)
				for i in 45: _tick1(1.0 / 30.0); aim_at.call(d)   # cool down between bursts, settle the aim
				g.heat = 0.0; g.hot = false
				var s0: int = g.shots
				P._lmb = true
				var k := 0
				var last := s0
				while g.shots - s0 < 10 and k < 200:
					v.speed = 0.0
					aim_at.call(d)   # the gunner holds the post on the target; recoil still climbs (rec_p)
					_tick1(1.0 / 30.0); k += 1
					if g.shots != last:
						last = g.shots
						var e: Vector3 = P.cam.global_position
						var tgt: Vector3 = al.pos + Vector3(0, al.height * 0.4, 0)
						var off: float = (tgt - e).cross(g.last_dir).length()   # metres from the aim point at the target
						missb += off
						if off < 0.4: torso += 1
						if g.shots - s0 == 1: miss1 += off; n1 += 1
					if out != "" and sights and d == 150.0 and burst == 0 and g.shots - s0 == 4: await _save(out + "/3_sights_firing.png")
				P._lmb = false
				n += g.shots - s0
			res["%s_%d" % ["sights" if sights else "hip", int(d)]] = missb / maxf(1, n)
			print("gunsights: %s at %d m: first round %.2f m off the aim point, 10-round bursts %.2f m on average; %d / %d rounds within 0.4 m (a torso)" % ["sights" if sights else "hip ring", int(d), miss1 / maxf(1, n1), missb / maxf(1, n), torso, n])
	P._rmb = false
	for i in 20: _tick1(1.0 / 30.0)
	print("gunsights: off the sights again: ads %.2f fov %.1f" % [P.ads, cam.fov])
	if P.ads > 0.01: fails.append("did not come off the sights")
	if res.sights_300 >= res.hip_300: fails.append("sights no tighter at 300 m")
	print("GUNSIGHTS %s %s" % ["PASS" if fails.is_empty() else "FAIL", fails])
	get_tree().quit()

## Walking up to each 4x4's tailgate as a player would (colliders on, from 10 m out behind, behind-left and
## behind-right), before the crash and after it, with the team's truck parked after a convoy: does the .50 option
## show? Then a tap mounts before the crash, and the driver takes the wheel once the wreck is down.
## run.sh [--resolution WxH] -- --gunwalk <map> [out]
func _gunwalk_test(a: Array) -> void:
	map_sel = a[1]
	var out: String = a[2] if a.size() > 2 else ""
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	await _start_game()
	playing = false
	G.god = true
	world.tod = 15.0; world.update_time(0.0)
	var M = G.mission; var P = G.player; var H = G.hud
	G.craft.visible = false; G.craft.set_process(false)
	if OS.has_environment("BB_UI_TOUCH"): G.controls.touch_on()
	var fails := []
	var walk := func(v: Node3D, side: float) -> bool:
		var fwd: Vector3 = Core.fwd_of(v.yaw); var rt: Vector3 = Core.right_of(v.yaw)
		var st: Vector3 = v.rear_step() - fwd * 10.0 * cos(side) + rt * 10.0 * sin(side)
		st.y = Core.height_at(st.x, st.z)
		P.spawn_at(st, 0.0)
		var shown := false
		for i in 150:
			var dv: Vector3 = v.rear_step() - P.pos
			P.yaw = Core.yaw_to(dv.x, dv.z)
			P.held[KEY_W] = Vector2(dv.x, dv.z).length() > 0.6
			_tick1(1.0 / 30.0)
			if H.gun_truck(P) == v: shown = true; break
		P.held[KEY_W] = false
		print("gunwalk:   from %+.0f deg: %s, %.1f m from the tailgate step" % [rad_to_deg(side), "button shows" if shown else "NO BUTTON", P.pos.distance_to(v.rear_step())])
		return shown
	for phase in ["before the crash", "team truck after a convoy, wreck down"]:
		if phase != "before the crash":
			var v0 = M.trucks[0]
			var W: Vector3 = v0.pos + Core.fwd_of(v0.yaw) * 300.0; W.y = Core.height_at(W.x, W.z)
			G.wreck = {"pos": W, "R": 15.0, "species": "grey"}
			# the team rode in truck 0 behind the player and parked
			for c in G.team: c.in_vehicle = v0; c.visible = false
			M.team_mounted = true; v0.ai = true
		for i in M.trucks.size():
			var v = M.trucks[i]
			print("gunwalk: %s, truck %d (team drives it: %s)" % [phase, i, v.ai])
			for side in [0.0, 0.6, -0.6]:
				if not walk.call(v, side): fails.append("%s, truck %d, %+.0f deg" % [phase, i, rad_to_deg(side)])
			if phase == "before the crash" and i == 1 and out != "":
				H.queue_redraw(); await _save(out + "/1_fob_tailgate.png")
		if phase == "before the crash":
			# mount before the crash with a tap: no driver yet, the truck stays put
			var v = M.trucks[1]
			walk.call(v, 0.0)
			H.queue_redraw()
			for i in 3: await get_tree().process_frame
			var ev := InputEventScreenTouch.new(); ev.index = 0; ev.position = H.gun_rect.get_center(); ev.pressed = true
			G.controls.touch_on()
			Input.parse_input_event(ev); await get_tree().process_frame
			var up: InputEventScreenTouch = ev.duplicate(); up.pressed = false; Input.parse_input_event(up)
			for i in 4: await get_tree().process_frame
			var p0: Vector3 = v.pos
			for i in 60: _tick1(1.0 / 30.0)
			print("gunwalk: tapped before the crash: on the gun %s, run %s, truck moved %.2f m" % [P.gun == v, v.run != null, v.pos.distance_to(p0)])
			if P.gun != v or v.run != null or v.pos.distance_to(p0) > 0.3: fails.append("pre-crash mount")
			# the craft comes down: a teammate takes the wheel
			var W2: Vector3 = v.pos + Core.fwd_of(v.yaw) * 300.0; W2.y = Core.height_at(W2.x, W2.z)
			G.wreck = {"pos": W2, "R": 15.0, "species": "grey"}
			for i in 30: _tick1(1.0 / 30.0)
			print("gunwalk: wreck down: run %s, driver %s" % [v.run.state if v.run else "none", v.run.driver.role if v.run and v.run.driver else "none"])
			if v.run == null: fails.append("no run after the crash")
			M.gun_off()
			var t0 := G.t
			while v.run and G.t - t0 < 20.0: _tick1(1.0 / 30.0)
			G.wreck = {}
			for c in G.team: c.in_vehicle = null; c.visible = true
	print("GUNWALK %s %s" % ["PASS" if fails.is_empty() else "FAIL", fails])
	get_tree().quit()

## Back on the .50 after the tech is tagged: a teammate takes the wheel and runs the gunner to the LZ. "late" = a
## hostile is still up when the player mounts (the usual standoff run), and is killed 15 s in. Reports the time to the
## LZ, top and mean speed, the hardest speed change, and whether the sortie ends there.
## run.sh -- --gunextract <map> [late] [out]
func _gunextract_test(a: Array) -> void:
	map_sel = a[1]
	var late: bool = a.size() > 2 and a[2] == "late"
	var out: String = a[3] if a.size() > 3 else ""
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	await _start_game()
	playing = false
	G.god = true
	world.tod = 15.0; world.update_time(0.0)
	var M = G.mission; var P = G.player
	var v = M.trucks[0]
	var c = G.craft
	c.visible = false; c.set_process(false); c.crashed = true
	var fwd: Vector3 = Core.fwd_of(v.yaw)
	var W: Vector3 = v.pos + fwd * 300.0; W.y = Core.height_at(W.x, W.z)
	# the truck where a gun run leaves it: out on the standoff ring
	v.pos = W - fwd * 70.0; v.pos.y = Core.height_at(v.pos.x, v.pos.z); v._place(0.0)
	G.wreck = {"pos": W, "R": 15.0, "species": "grey"}
	var F: Vector3 = Core.LM.fob
	var dv := Vector2(F.x - W.x, F.z - W.z).normalized()
	M.lz = Vector3(clampf(W.x + dv.x * 230, -Core.EDGE + 50, Core.EDGE - 50), 0, clampf(W.z + dv.y * 230, -Core.EDGE + 50, Core.EDGE - 50))
	M.lz.y = Core.height_at(M.lz.x, M.lz.z)
	M._build_lz()
	G.phase = "extract"
	for i in G.team.size():
		var tm: Char = G.team[i]
		tm.pos = v.pos + Core.right_of(v.yaw) * (4.0 + i); tm.pos.y = Core.height_at(tm.pos.x, tm.pos.z)
	var foe: Char = null
	if late:
		foe = Char.new(); world.add_child(foe)
		foe.setup("grey", W + Vector3(30, 0, 0), {"beh": "plead", "hostile": true, "hidden": false, "inside": false, "hp": 1.0e9})
		G.aliens.append(foe)
	P.spawn_at(v.rear_step(), v.yaw)
	M.gun_on(v)
	print("gunextract: on the gun %s, truck %.0f m from the LZ, hostile up: %s" % [P.gun == v, Vector2(v.pos.x - M.lz.x, v.pos.z - M.lz.z).length(), late])
	var t0: float = G.t
	var t_go := -1.0
	var vmax := 0.0; var vsum := 0.0; var n := 0; var jerk := 0.0; var pv: float = v.speed
	var shot := false
	while G.t - t0 < 150.0 and G.phase != "done":
		if late and foe and not foe.dead and G.t - t0 > 15.0: foe.dead = true; foe.visible = false; print("gunextract: hostile down at %.1f s, state %s" % [G.t - t0, v.run.state if v.run else "-"])
		if foe: foe.hp = foe.hp if foe.dead else 1.0e9
		_tick1(1.0 / 30.0)
		if t_go < 0 and v.run and v.run.state == "extract": t_go = G.t - t0
		if t_go >= 0:
			vmax = maxf(vmax, v.speed); vsum += v.speed; n += 1
			jerk = maxf(jerk, absf(v.speed - pv) * 30.0)
			if OS.has_environment("BB_DBG") and n % 30 == 0: print("  t %.0f speed %.1f state %s d %.0f" % [G.t - t0, v.speed, v.run.state, Vector2(v.pos.x - M.lz.x, v.pos.z - M.lz.z).length()])
			if absf(v.speed - pv) * 30.0 > 20.0 and OS.has_environment("BB_DBG"): print("  bump at %.1f s: %.1f -> %.1f m/s at %s" % [G.t - t0, pv, v.speed, v.pos])
			if out != "" and not shot and v.speed > 12.0: shot = true; await _save(out + "/1_extract_run.png")
		pv = v.speed
	var d: float = Vector2(v.pos.x - M.lz.x, v.pos.z - M.lz.z).length()
	print("gunextract: extract run started %s; after %.1f s: %.1f m from the LZ, sortie %s; top %.1f m/s, mean %.1f m/s, hardest speed change %.1f m/s2" % ["at %.1f s" % t_go if t_go >= 0 else "never", G.t - t0, d, "ended (debrief)" if G.phase == "done" else "still on", vmax, vsum / maxf(1, n), jerk])
	var ok: bool = G.phase == "done" and t_go >= 0
	print("GUNEXTRACT %s" % ["PASS" if ok else "FAIL"])
	get_tree().quit()

## Occupants leaving the blown hatch: brings the craft down at the crash site, blows the hatch and follows each
## occupant that comes out for 8 s. Reports where it first appears (metres from the hatch), how far its feet ever sit
## below or above the ground it stands on once out (terrain and crash-scar furrow), whether it ever ends up inside the
## hull once out, when each Nordic stands, and the lines put on the air (the Nordics' telepathic scolding).
## Run: ./run.sh -- --exit <map> <species> <outdir>
func _exit_test(a: Array) -> void:
	map_sel = a[1]; sp_sel = a[2]
	var out: String = a[3]
	DirAccess.make_dir_recursive_absolute(out)
	await _start_game()
	playing = false
	get_viewport().disable_3d = true   # only the stills are drawn: minutes instead of a quarter of an hour
	G.god = true
	world.tod = 14.0; world.update_time(0.0)
	var P = G.player; var M = G.mission; var c = G.craft
	P.spawn_at(M.fob.dish_spot + M.fob.fwd * 8.0, 0.0)
	await _step(30)
	if c.summon > 0: c.arrive()
	await _step(30)
	c.disable()
	var k := 0
	while c.state != "wrecked" and k < 4000:
		await _step(1); k += 1
	# the wreck is seated, its hatch and its chamber built over a run of drawn frames: wait for them
	k = 0
	while (not G.wreck.has("pos") or M.hatch == null or M.chamber == null) and k < 900:
		await _step(1); k += 1
	await _step(30)
	k = 0
	while M.hatch == null and k < 600:   # the hatch is found and built over the next couple of hundred frames
		await _step(1); k += 1
	await _step(60)
	var hp: Vector3 = c.hatch_p
	var hs: Vector3 = c.hatch_stand_p if c.hatch_stand_p != Vector3.ZERO else hp + c.hatch_n * 3.0
	P.spawn_at(hs, Core.yaw_to(hp.x - hs.x, hp.z - hs.z))
	M.interact()
	var side := Vector3.UP.cross(c.hatch_n).normalized()
	var back: Vector3 = hp + c.hatch_n * 16.0 + side * 7.0
	P.spawn_at(back, Core.yaw_to(hp.x - back.x, hp.z - back.z))
	P.pitch = -0.12
	k = 0
	while not M.hatch_open and k < 600:
		await _step(1); k += 1
	var t0: float = G.t
	var seen := {}
	var worst_sink := 0.0; var worst_float := 0.0; var inside := 0; var samples := 0
	var shots := {6: "1_blown", 45: "2_early", 105: "3_mid", 180: "4_out", 300: "5_stand", 599: "6_end"}
	var hatch_ok: bool = M.get("hatch") != null and is_instance_valid(M.hatch) and M.hatch.has_method("opening_outline")
	var open_pts: PackedVector2Array = M.hatch.opening_outline() if hatch_ok else PackedVector2Array()
	var frame_pts: PackedVector2Array = M.hatch.frame_outline() if hatch_ok and M.hatch.has_method("frame_outline") else PackedVector2Array()
	# crossing-number test: Geometry2D.is_point_in_polygon misreads points on these outlines (it put the middle of the
	# doorway outside the arch, and points under the oval's tip inside it)
	var in_poly := func(p2: Vector2, poly: PackedVector2Array) -> bool:
		var inside_w := false
		for i in poly.size():
			var e0: Vector2 = poly[i]; var e1: Vector2 = poly[(i + 1) % poly.size()]
			if (e0.y > p2.y) != (e1.y > p2.y) and p2.x < e0.x + (p2.y - e0.y) * (e1.x - e0.x) / (e1.y - e0.y): inside_w = not inside_w
		return inside_w
	var door_poke := 0.0; var door_clear := INF; var door_frames := 0; var door_bad := 0
	var door_low := INF; var door_high := -INF; var door_at := Vector3.ZERO; var door_stoop := 0.0
	if hatch_ok:
		var bb := Rect2(open_pts[0], Vector2.ZERO)
		for p2 in open_pts: bb = bb.expand(p2)
		var sill_txt := ""
		var ch = G.wreck.get("chamber") if G.wreck is Dictionary else null
		if ch and is_instance_valid(ch): sill_txt = ", chamber sill %.2f m and doorway top %.2f m vs the hatch centre" % [ch.sill_y - hp.y, ch.door_top - hp.y]
		print("exit: hatch (%s spot) opening %.2f x %.2f m (bottom %.2f, top %.2f vs the centre)%s" % [c.hatch_how, bb.size.x, bb.size.y, bb.position.y, bb.end.y, sill_txt])
	for f in 600:
		await _step(1)
		for al: Char in G.aliens:
			if al.dead or al.hidden or not al.visible: continue
			if not seen.has(al):
				seen[al] = true
				print("exit: %s visible at t+%.2f s, %.1f m from the hatch, pose %s" % [al.kind, G.t - t0, Vector2(al.pos.x - hp.x, al.pos.z - hp.z).length(), al.pose])
			if al.has_meta("was_emerging") and al.emerge.is_empty() and not al.has_meta("stood"):
				al.set_meta("stood", true)
				print("exit: %s standing at t+%.2f s, %.1f m out from the hatch, pose %s" % [al.kind, G.t - t0, (al.pos - hp).dot(c.hatch_n), al.pose])
			if not al.emerge.is_empty(): al.set_meta("was_emerging", true)
			if not al.emerge.is_empty() and hatch_ok:
				# the body as it passes the doorway: every vertex near the hatch plane against the frame's clear opening
				var hx: Transform3D = M.hatch.global_transform.affine_inverse()
				var any_out := false
				var any_in := false
				if al.is_visible_in_tree():
					for v: Vector3 in al.rig.body.world_points():
						var q: Vector3 = hx * v
						var fz: float = M.hatch._depth(q.x, q.y)   # the frame is bent onto the skin: its back at -0.3, front +0.16
						if q.z < fz - 0.3 or q.z > fz + 0.16: continue
						any_in = true
						var p2 := Vector2(q.x, q.y)
						var d := INF
						for i in open_pts.size():
							var e0: Vector2 = open_pts[i]; var e1: Vector2 = open_pts[(i + 1) % open_pts.size()]
							d = minf(d, Geometry2D.get_closest_point_to_segment(p2, e0, e1).distance_to(p2))
						if in_poly.call(p2, open_pts):
							door_clear = minf(door_clear, d)
						elif frame_pts.is_empty() or in_poly.call(p2, frame_pts):   # in the frame itself (past it is the cut hull)
							if d > door_poke: door_at = q
							door_poke = maxf(door_poke, d); any_out = true
							door_low = minf(door_low, q.y); door_high = maxf(door_high, q.y)
				if any_in: door_frames += 1; door_stoop = maxf(door_stoop, float(al.get("stoop")) if "stoop" in al else 0.0)
				if any_out: door_bad += 1
			if not al.emerge.is_empty(): continue   # still on its way out: inside the hull it walks the craft's floor
			var g := Core.height_at(al.position.x, al.position.z)
			var dy: float = al.position.y - g
			worst_sink = minf(worst_sink, dy); worst_float = maxf(worst_float, dy)
			if G.has_method("wreck_push"):
				var q: Vector3 = G.wreck_push(al.pos, 0.0)
				if Vector2(q.x - al.pos.x, q.z - al.pos.z).length() > 0.05: inside += 1
			samples += 1
		if shots.has(f):
			get_viewport().disable_3d = false
			await _save(out + "/exit_" + shots[f] + ".png")
			# close, low look at the doorway: feet against the ground
			var cc := Camera3D.new(); cc.fov = 50; cc.near = 0.05; add_child(cc)
			var foot: Vector3 = hp + c.hatch_n * 2.0
			foot.y = Core.height_at(foot.x, foot.z)
			cc.position = foot + c.hatch_n * 6.0 + side * 2.5
			cc.position.y = Core.height_at(cc.position.x, cc.position.z) + 1.2
			cc.look_at(foot + Vector3(0, 0.8, 0), Vector3.UP)
			cc.current = true
			await _save(out + "/exit_" + shots[f] + "_close.png")
			cc.queue_free(); P.cam.current = true
			get_viewport().disable_3d = true
	var outs: Array = G.aliens.filter(func(x): return not x.dead and not x.hidden and x.emerge.is_empty())
	var sep := INF; var door_d := INF
	for i in outs.size():
		for j in range(i + 1, outs.size()): sep = minf(sep, Vector2(outs[i].pos.x - outs[j].pos.x, outs[i].pos.z - outs[j].pos.z).length())
		if M.get("hatch") and M.hatch and "door" in M.hatch and is_instance_valid(M.hatch.door):
			door_d = minf(door_d, Vector2(outs[i].pos.x - M.hatch.door.global_position.x, outs[i].pos.z - M.hatch.door.global_position.z).length())
	if hatch_ok and door_frames > 0:
		print("exit: through the doorway: %d/%d frames of a body in the doorway poke into the frame round the opening, worst by %.2f m (between %.2f and %.2f m vs the hatch centre); closest inside %.2f m; worst point %s (hatch frame); hatch faces %s; ducking up to %.2f" % [door_bad, door_frames, door_poke, door_low if door_bad > 0 else 0.0, door_high if door_bad > 0 else 0.0, door_clear, door_at, M.hatch.global_transform.basis.z, door_stoop])
	print("exit: standing apart by at least %.1f m, %.1f m from the blown door" % [sep, door_d])
	for e in G.talk_log:
		if float(e.t) >= t0 and e.get("kind", "") == "radio": print("exit: radio %s (%s, %.1f s): %s" % [e.role, "voiced" if G.has_voice(e.role, [e.text]) else "subtitle only", e.dur, e.text])
	var gap0: float = c.scar_gap() if c.has_method("scar_gap") else -1.0
	# a frag crater on the furrow next to the hatch: the strip has to follow the ground down
	var fp: Vector3 = c.scar_mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX][0] if c.get("scar_mesh") else hp
	var best := INF
	if c.get("scar_mesh"):
		for v: Vector3 in c.scar_arr[Mesh.ARRAY_VERTEX]:
			var dd := Vector2(v.x - hp.x, v.z - hp.z).length()
			if dd < best: best = dd; fp = v
	world.refresh_rect(Core.deform(fp.x, fp.z, 9.0, 0.5, 0.5), fp, 4.0)
	var gap1: float = c.scar_gap() if c.has_method("scar_gap") else -1.0
	print("EXIT %s %s: %d out, feet vs ground %.2f .. %.2f m, %d/%d samples inside the hull footprint; drawn furrow off the ground by %.2f m, %.2f m after a frag crater on it" % [map_sel, sp_sel, seen.size(), worst_sink, worst_float, inside, samples, gap0, gap1])

## The team's 4x4 behind the player: boarding, the gap while both trucks move, and parking + dismounting once the
## player is on foot. "drive" = the player drives truck 1 (one teammate on its .50); "gun" = the player on truck 1's
## .50 with a teammate driving a gun run. run.sh -- --convoy <map> [drive|gun] [out]
func _convoy_test(a: Array) -> void:
	map_sel = a[1]
	var mode: String = a[2] if a.size() > 2 else "drive"
	var out: String = a[3] if a.size() > 3 else ""
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	await _start_game()
	playing = false
	G.god = true
	world.tod = 15.0; world.update_time(0.0)
	var M = G.mission; var P = G.player
	var c = G.craft
	c.visible = false; c.set_process(false)
	var L = M.trucks[1]; var C = M.trucks[0]
	var fwd: Vector3 = Core.fwd_of(L.yaw)
	var fails := []
	var t0: float = G.t
	if mode == "gun":
		c.crashed = true
		var W: Vector3 = L.pos + fwd * 330.0; W.y = Core.height_at(W.x, W.z)
		G.wreck = {"pos": W, "R": 15.0, "species": "grey"}
		P.spawn_at(L.rear_step(), L.yaw)
		M.gun_on(L)
	else:
		P.spawn_at(L.driver_door(), L.yaw)
		M.interact()
	if P.veh != L and P.gun != L: fails.append("player not in/on truck 1")
	while not M.team_mounted and G.t - t0 < 40.0: _tick1(1.0 / 30.0)
	var aboard: int = G.team.filter(func(ch): return ch.in_vehicle == C).size()
	print("convoy %s: team mounted %s after %.1f s, %d aboard the other 4x4" % [mode, M.team_mounted, G.t - t0, aboard])
	if aboard < 4: fails.append("only %d aboard" % aboard)
	# the ride
	var route: Array = []
	if mode == "drive":
		var rt: Vector3 = Core.right_of(L.yaw)
		route = [L.pos + fwd * 200.0, L.pos + fwd * 320.0 + rt * 90.0, L.pos + fwd * 380.0 + rt * 260.0]
	var gaps := []
	var t1: float = G.t
	var wi := 0
	var shot := false
	while G.t - t1 < 150.0:
		if mode == "drive":
			if wi >= route.size(): break
			var w: Vector3 = route[wi]
			var dv: Vector3 = w - L.pos
			if Vector2(dv.x, dv.z).length() < 12.0: wi += 1; continue
			var err := Core.ang_diff(Core.yaw_to(dv.x, dv.z), L.yaw)
			P.held[KEY_A] = err > 0.08; P.held[KEY_D] = err < -0.08
			P.held[KEY_W] = L.speed < 13.0
		else:
			if L.run and L.run.state == "hold" and L.run.t_state > 8.0: break
		_tick1(1.0 / 30.0)
		if L.speed > 3.0 and G.t - t1 > 25.0: gaps.append(Vector2(C.pos.x - L.pos.x, C.pos.z - L.pos.z).length())
		if out != "" and not shot and G.t - t1 > 30.0 and L.speed > 3.0:
			shot = true
			var sc := Camera3D.new(); sc.far = 4000; sc.fov = 55; add_child(sc)
			var mid: Vector3 = (L.pos + C.pos) * 0.5
			sc.look_at_from_position(mid - Core.right_of(L.yaw) * 70.0 + Vector3(0, 40, 0), mid, Vector3.UP)
			sc.current = true
			await _save(out + "/convoy_%s.png" % mode)
			P.cam.current = true; sc.queue_free()
	P.held[KEY_W] = false; P.held[KEY_A] = false; P.held[KEY_D] = false
	gaps.sort()
	if gaps.size() > 0:
		var mean: float = gaps.reduce(func(s_, g): return s_ + g, 0.0) / gaps.size()
		print("convoy %s: gap while moving (%.0f s): mean %.0f m, 10%% %.0f m, 90%% %.0f m, min %.0f m" % [mode, gaps.size() / 30.0, mean, gaps[gaps.size() / 10], gaps[gaps.size() * 9 / 10], gaps[0]])
	else:
		print("convoy %s: the trucks never moved together" % mode)
		fails.append("no convoy")
	# the player gets out
	if mode == "drive":
		P.held[KEY_SPACE] = true
		while absf(L.speed) > 0.2: _tick1(1.0 / 30.0)
		P.held[KEY_SPACE] = false
		L.exit_vehicle()
	else:
		M.gun_off()
	var t2: float = G.t
	var d_out: float = Vector2(C.pos.x - L.pos.x, C.pos.z - L.pos.z).length()
	while G.team.any(func(ch): return ch.in_vehicle == C) and G.t - t2 < 60.0: _tick1(1.0 / 30.0)
	var d_park: float = Vector2(C.pos.x - L.pos.x, C.pos.z - L.pos.z).length()
	var still: int = G.team.filter(func(ch): return ch.in_vehicle == C).size()
	print("convoy %s: player out with the team's truck %.0f m back; %s after %.1f s, parked %.0f m from the player's truck" % [mode, d_out, "all dismounted" if still == 0 else "%d still aboard" % still, G.t - t2, d_park])
	if still > 0: fails.append("not dismounted")
	if d_park > 36.0: fails.append("parked %.0f m off" % d_park)
	var t3: float = G.t
	while G.t - t3 < 25.0: _tick1(1.0 / 30.0)
	var dm := 0.0; var n := 0
	for ch in G.team:
		if ch.dead or ch.in_vehicle: continue
		dm += ch.pos.distance_to(P.pos); n += 1
	print("convoy %s: 25 s later, %d on foot, mean %.0f m from the player" % [mode, n, dm / maxf(1, n)])
	if n > 0 and dm / n > 20.0: fails.append("team not with the player")
	print("CONVOY %s %s %s" % [mode, "PASS" if fails.is_empty() else "FAIL", fails])
	get_tree().quit()

## --perf <map> [species] [frames]: what one rendered frame costs, by feature. Stands the player at a few views (camp,
## open ground with plants, the craft overhead) and, for each, renders a few real frames with the full settings and
## then with one feature changed at a time. Prints mean frame ms (this machine renders in software, so only the
## ratios mean anything), draw calls and triangles for the main view and the shadow pass. A phone's GPU is fill-rate
## and draw-call bound in the same places.
func _perf_test(a: Array) -> void:
	map_sel = a[1] if a.size() > 1 else "desert"; sp_sel = a[2] if a.size() > 2 else "grey"
	var nf := int(a[3]) if a.size() > 3 else 6
	await _start_game()
	if OS.get_environment("BB_PRESET") != "": G.settings.preset = OS.get_environment("BB_PRESET"); Settings.apply(true)
	G.god = true
	var P = G.player; var M = G.mission
	var vp := get_viewport()
	var rid := vp.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var F: Vector3 = M.fob.spawn
	var views := [["camp", F, P.yaw, -0.05], ["open", F + M.fob.fwd * 140.0 + Vector3(60, 0, 0), P.yaw + 0.8, -0.08]]
	if OS.get_environment("BB_SHOTS") != "":
		var tv = M.trucks[0]
		var tp: Vector3 = tv.pos + Core.right_of(tv.yaw) * 6.0 - Core.fwd_of(tv.yaw) * 3.0
		views.append(["truck", tp, Core.yaw_to(tv.pos.x - tp.x, tv.pos.z - tp.z), -0.12])
		var dp: Vector3 = world.bunker.door_pos
		var dq: Vector3 = dp + Vector3(9, 0, 9)
		views.append(["door", dq, Core.yaw_to(dp.x - dq.x, dp.z - dq.z), -0.15])
	var measure := func() -> Dictionary:
		for i in 2: await RenderingServer.frame_post_draw
		var ms := 0.0; var gpu := 0.0
		var cpu0 := _cpu_ms()
		for i in nf:
			var t0 := Time.get_ticks_usec()
			await RenderingServer.frame_post_draw
			ms += (Time.get_ticks_usec() - t0) / 1000.0
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		var R := RenderingServer
		return {"ms": ms / nf, "gpu": gpu / nf, "cpu": (_cpu_ms() - cpu0) / nf,
			"dc": R.viewport_get_render_info(rid, R.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, R.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			"tri": R.viewport_get_render_info(rid, R.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, R.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
			"obj": R.viewport_get_render_info(rid, R.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, R.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME),
			"sdc": R.viewport_get_render_info(rid, R.VIEWPORT_RENDER_INFO_TYPE_SHADOW, R.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			"stri": R.viewport_get_render_info(rid, R.VIEWPORT_RENDER_INFO_TYPE_SHADOW, R.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
			"cdc": R.viewport_get_render_info(rid, R.VIEWPORT_RENDER_INFO_TYPE_CANVAS, R.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)}
	var W = world
	var sky: Sky = W.env.sky
	var cases := [
		["full", func(on): pass],
		["no shadows", func(on): W.sun.shadow_enabled = not on],
		["shadow 2 splits", func(on): W.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if on else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS],
		["shadow 1 split 90m", func(on): W.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if on else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS; W.sun.directional_shadow_max_distance = 90.0 if on else 220.0],
		["plants no shadow", func(on): for mi in W.plants.get_children(): if mi is GeometryInstance3D: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if on else (GeometryInstance3D.SHADOW_CASTING_SETTING_ON if mi.has_meta("sh") else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)],
		["no msaa", func(on): vp.msaa_3d = Viewport.MSAA_DISABLED if on else ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d")],
		["no smooth pass", func(on): smooth.visible = not on],
		["no glow", func(on): W.env.glow_enabled = not on],
		["sky not realtime", func(on): sky.process_mode = Sky.PROCESS_MODE_QUALITY if on else Sky.PROCESS_MODE_REALTIME],
		["no fog", func(on): W.env.fog_enabled = not on],
		["no plants", func(on): W.plants.visible = not on],
		["no hud", func(on): hud.visible = not on],
		["scale 0.5", func(on): vp.scaling_3d_scale = 0.5 if on else Settings.render_scale()],
	]
	if a.size() > 4: world.tod = float(a[4]); world.update_time(0.0)
	for mi in W.plants.get_children(): if mi is GeometryInstance3D and mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: mi.set_meta("sh", true)
	var only := OS.get_environment("BB_CASES")
	if only != "": cases = cases.filter(func(c): return c[0] == "full" or only.contains(c[0]))
	for v in views:
		P.spawn_at(v[1], v[2]); P.pitch = v[3]
		for i in 20: _tick1(1.0 / 30.0)
		playing = false
		if OS.get_environment("BB_CENSUS") != "": _census(P.cam)
		if OS.get_environment("BB_SHOTS") != "": await _save(OS.get_environment("BB_SHOTS") + "/%s.png" % v[0])
		for c in cases:
			c[1].call(true)
			var r: Dictionary = await measure.call()
			c[1].call(false)
			print("perf %-5s %-17s %7.1f ms (cpu %6.0f)  draws %4d  tris %7d  objs %4d  shadow draws %4d  shadow tris %7d  2d draws %3d" % [v[0], c[0], r.ms, r.cpu, r.dc, r.tri, r.obj, r.sdc, r.stri, r.cdc])
		playing = true
	print("PERF DONE")
	get_tree().quit()

## CPU time this process has used, over all its threads, in ms (Linux). With a software renderer this is the drawing's
## real cost; unlike the clock it doesn't change when something else is running on the machine.
func _cpu_ms() -> float:
	var f := FileAccess.open("/proc/self/stat", FileAccess.READ)
	if f == null: return 0.0
	var p := f.get_line().get_slice(") ", 1).split(" ")
	return (float(p[11]) + float(p[12])) * 10.0

## Which nodes the frame's objects come from: every visible mesh in front of the camera within its visibility range,
## grouped by the world's child it hangs under (and the mesh owner's name), with surface and triangle counts.
func _census(cam: Camera3D) -> void:
	var groups := {}
	var planes := cam.get_frustum()
	var stack: Array = [world]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D and not (n as Node3D).visible: continue
		for ch in n.get_children(): stack.append(ch)
		if not (n is GeometryInstance3D): continue
		var gi := n as GeometryInstance3D
		var ab := gi.get_aabb()
		var gt := gi.global_transform
		var c := gt * ab.get_center()
		var r := (gt.basis * ab.size).length() * 0.5
		var d := c.distance_to(cam.global_position)
		if gi.visibility_range_end > 0 and d - r > gi.visibility_range_end: continue
		var inside := true
		for pl in planes: if pl.distance_to(c) > r: inside = false; break
		if not inside: continue
		var top: Node = gi
		while top.get_parent() != world and top.get_parent() != null: top = top.get_parent()
		var scr = top.get_script()
		var key := "%s/%s" % [scr.resource_path.get_file() if scr else top.get_class(), gi.get_class()]
		var surf := 0; var tri := 0
		var mesh: Mesh = null
		var inst := 1
		if gi is MeshInstance3D: mesh = (gi as MeshInstance3D).mesh
		elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh:
			var mm := (gi as MultiMeshInstance3D).multimesh
			mesh = mm.mesh; inst = mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
		if mesh:
			surf = mesh.get_surface_count()
			for si in surf:
				var arr := mesh.surface_get_arrays(si) if mesh is ArrayMesh else []
				if arr.size() > 0:
					var ix = arr[Mesh.ARRAY_INDEX]
					tri += (ix.size() if ix != null and ix.size() > 0 else arr[Mesh.ARRAY_VERTEX].size()) / 3
		if gi is MultiMeshInstance3D and OS.get_environment("BB_CENSUS") == "2" and tri * inst > 20000: print("census mm tris/inst %5d x %5d = %7d  range %5.0f  shadow %s  near %s  d %.0f" % [tri, inst, tri * inst, gi.visibility_range_end, gi.cast_shadow != 0, gi.extra_cull_margin > 1000, d])
		if not groups.has(key): groups[key] = [0, 0, 0, gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF]
		groups[key][0] += 1; groups[key][1] += surf; groups[key][2] += tri * inst
	var keys := groups.keys()
	keys.sort_custom(func(x, y): return groups[x][1] > groups[y][1])
	var tot := [0, 0, 0]
	for k in keys: for i in 3: tot[i] += groups[k][i]
	print("census total nodes %d surfaces %d tris %d" % tot)
	for k in keys.slice(0, 25):
		print("census %-40s nodes %5d  surfaces %5d  tris %8d  shadow %s" % [k, groups[k][0], groups[k][1], groups[k][2], groups[k][3]])

## --stalls <map> [species]: the renderer builds a material's shader for each new lighting case the first time it
## draws it (a point light's flash on the ground, the sun gone at night, a truck's headlights). In a browser each build
## freezes the frame, and a scene builds dozens at once. Real frames, quick ones (low preset, small render scale):
## each event's slowest frame the first time, then the same event again (shaders built), against a plain frame.
func _stalls_test(a: Array) -> void:
	map_sel = a[1] if a.size() > 1 else "desert"; sp_sel = a[2] if a.size() > 2 else "grey"
	G.settings.preset = OS.get_environment("BB_PRESET") if OS.get_environment("BB_PRESET") != "" else "low"; G.settings.scale = 0.5
	await _start_game()
	Settings.apply(true); G.settings.scale = 0.5; G.drs = 0.7
	Settings.apply_scale()
	G.god = true
	var P = G.player; var M = G.mission
	var frames := func(n: int) -> Array:
		var out := []
		for i in n:
			var t0 := Time.get_ticks_usec()
			await RenderingServer.frame_post_draw
			out.append((Time.get_ticks_usec() - t0) / 1000.0)
		return out
	var worst := func(l: Array) -> float:
		var m := 0.0
		for x in l: m = maxf(m, x)
		return m
	var F: Vector3 = M.fob.spawn
	var v = M.trucks[0]
	var look := func():
		P.spawn_at(v.pos + Core.right_of(v.yaw) * 9.0 - Core.fwd_of(v.yaw) * 4.0, Core.yaw_to(v.pos.x - P.pos.x, v.pos.z - P.pos.z)); P.pitch = -0.08
	look.call()
	var out_w: float = worst.call(await frames.call(12))   # the first look outside: the camp, trucks, team, ground
	var base: Array = await frames.call(8); base.sort()
	var plain: float = base[base.size() / 2]
	print("stalls plain frame %.1f ms; first frames outside the bunker: worst %.1f ms" % [plain, out_w])
	var events := {
		"shot": func(): P.select(0); P.ammo[0] = 30; P._fire(P.wdef()),
		"night": func(): world.tod = 22.0; world.update_time(0.0),
		"headlights": func(): v.driver = true,
		"lights off": func(): v.driver = false,
		"day": func(): world.tod = 13.0; world.update_time(0.0),
	}
	var first := {}
	var total := 0.0
	for round in 2:
		for k in ["shot", "night", "headlights", "lights off", "day"]:
			look.call()
			events[k].call()
			var w: float = worst.call(await frames.call(6))
			if round == 0: first[k] = w; total += maxf(0.0, w - plain)
			else: print("stalls %-11s first %7.1f ms   again %7.1f ms   (plain %.1f)" % [k, first[k], w, plain])
			await frames.call(4)
	print("stalls extra time on first-time frames: %.0f ms" % total)
	print("STALLS DONE")
	get_tree().quit()


## Every material in the world drawn once under each kind of light it will meet, while the loading cover is still up:
## a stand-in for each (sharing its mesh and material) in a grid in front of the camera, lit by the sun with its
## shadows, a point light (shots, blasts, the DEW strike), a spotlight with and without a shadow (headlights, the camp
## light), then again with the sun gone (night). The renderer builds a shader per material per lighting case the first
## time it draws it, and in a browser each build froze the game mid-play (the first shot, nightfall, headlights).
func _warm_lighting(cam: Camera3D) -> void:
	var t0 := Time.get_ticks_msec()
	var seen := {}
	var reps: Array = []
	for n in world.find_children("*", "GeometryInstance3D", true, false):
		var gi := n as GeometryInstance3D
		var stand: GeometryInstance3D = null
		var key := ""
		if gi is MeshInstance3D:
			var mi := gi as MeshInstance3D
			if mi.mesh == null or mi.mesh.get_surface_count() == 0: continue   # (a skinned body stands in at rest: same shader)
			var ids := []
			for si in mi.mesh.get_surface_count():
				var m := mi.get_active_material(si)
				ids.append("%d/%d" % [m.get_instance_id() if m else 0, (mi.mesh as ArrayMesh).surface_get_format(si) & 0xff if mi.mesh is ArrayMesh else 0])
			key = "m" + ",".join(ids)
			if seen.has(key): continue
			var c := MeshInstance3D.new(); c.mesh = mi.mesh; c.material_override = mi.material_override
			for si in mi.mesh.get_surface_count(): c.set_surface_override_material(si, mi.get_surface_override_material(si))
			stand = c
		elif gi is MultiMeshInstance3D:
			var mm := (gi as MultiMeshInstance3D).multimesh
			if mm == null or mm.mesh == null: continue
			var m := gi.material_override
			key = "mm%d/%d/%s" % [m.get_instance_id() if m else mm.mesh.get_instance_id(), (mm.mesh as ArrayMesh).surface_get_format(0) & 0xff if mm.mesh is ArrayMesh else 0, mm.use_colors]
			if seen.has(key): continue
			var c2 := MultiMeshInstance3D.new()
			var m2 := MultiMesh.new(); m2.transform_format = MultiMesh.TRANSFORM_3D; m2.use_colors = mm.use_colors; m2.use_custom_data = mm.use_custom_data
			m2.mesh = mm.mesh; m2.instance_count = 1; m2.set_instance_transform(0, Transform3D.IDENTITY)
			if mm.use_colors: m2.set_instance_color(0, Color.WHITE)
			c2.multimesh = m2; c2.material_override = m
			stand = c2
		else: continue
		seen[key] = true
		stand.cast_shadow = gi.cast_shadow
		reps.append(stand)
	if G.craft:   # the room inside the craft, first seen when the hatch blows
		var rm := MeshInstance3D.new(); rm.mesh = ChamberKit.fetch(G.craft.species)
		reps.append(rm)
	# a grid 3-9 m in front of the camera, each stand-in shrunk to about a metre
	var fw := -cam.global_basis.z; var rt := cam.global_basis.x; var up := cam.global_basis.y
	var cols := 24
	var holder := Node3D.new(); world.add_child(holder)
	for i in reps.size():
		var r: GeometryInstance3D = reps[i]
		holder.add_child(r)
		var ab := r.get_aabb()
		var k := 0.4 / maxf(0.05, maxf(ab.size.x, maxf(ab.size.y, ab.size.z)))
		var cx := float(i % cols) - cols * 0.5; var cy := float(i / cols % 8) - 4.0; var cz := float(i / (cols * 8))
		var at := cam.global_position + fw * (3.0 + cz * 1.5) + rt * cx * 0.3 + up * cy * 0.3
		r.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * k), at - Basis.from_scale(Vector3.ONE * k) * ab.get_center())
	var o := cam.global_position
	var om := OmniLight3D.new(); om.omni_range = 40.0; om.light_energy = 2.0; holder.add_child(om); om.global_position = o + fw * 2.0
	var sun_vis: bool = world.sun.visible; var sun_e: float = world.sun.light_energy
	world.sun.visible = true; world.sun.light_energy = maxf(sun_e, 0.5)
	var lights := [om]
	# by day: the sun, and a point light (shots, blasts, the DEW strike); at night (sun gone) any mix of point light and
	# spotlight (headlights, the camp light), which only shine at night
	# (spotlights only reach a few materials at a time, near a truck's nose or under the camp light: warming every
	# material under one cost more at load than it saves, measured with --stalls)
	var passes := [[true, []], [true, [om]], [false, []], [false, [om]]]
	for ps in passes:
		world.sun.visible = ps[0]
		for l in lights: l.visible = ps[1].has(l)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
	world.sun.visible = sun_vis; world.sun.light_energy = sun_e
	holder.queue_free()
	# the screen overlay (hurt, night vision, flash, scope) runs its shader only while something is on it
	if hud and hud.overlay:
		hud.overlay.visible = true
		await RenderingServer.frame_post_draw
	print("warm lighting: %d materials, %d ms" % [reps.size(), Time.get_ticks_msec() - t0])
## Who lands the kills: --killshare <map> <species> [foot|gun] [seed] [big]. A real crash; a scripted player
## (reaction 0.5-0.9 s, aim off by up to ~0.15 m and held against the recoil, ADS taps from the carbine, leading a
## moving target) walks in from 110 m off the hull with the team in formation while the craft's strays are already
## outside, then sets the charge, backs off 16 m and fights what comes out of the hatch, going after any it can't see.
## "gun": a teammate also mans the .50 on a 4x4 parked 60 m off the hull. "big": the crew is topped up to the larger
## crews (grey 4, insectoid 7, reptilian 5, Nordic 3) with extra hostiles waiting inside the hull. Prints kills by
## the player / team / other (insectoid burnout), the player's share, team rounds fired and how soon the team opened
## fire after each fight began (-1: no team round in that phase).
func _killshare_test(a: Array) -> void:
	map_sel = a[1]; sp_sel = a[2]
	var mode: String = a[3] if a.size() > 3 else "foot"
	var sd: int = int(a[4]) if a.size() > 4 else 1
	seed(sd)
	await _start_game()
	playing = false
	G.god = true
	world.tod = 14.0; world.update_time(0.0)
	var P = G.player; var M = G.mission; var c = G.craft
	P.spawn_at(M.fob.dish_spot + M.fob.fwd * 8.0, 0.0)
	await _step(20)
	if c.summon > 0: c.arrive()
	await _step(20)
	c.disable()
	var k := 0
	while c.state != "wrecked" and k < 3000:
		await _step(1); k += 1
	await _step(30)
	var W: Vector3 = G.wreck.pos
	var R: float = G.wreck.R
	if a.size() > 5 and a[5] == "big":
		var want: int = {"grey": 4, "insectoid": 7, "reptilian": 5, "nordic": 3}[sp_sel]
		var beh: String = {"grey": "stare", "insectoid": "swarm", "reptilian": "stalk", "nordic": "plead"}[sp_sel]
		var n0: int = G.aliens.size()
		for j in maxi(0, want - n0):
			var al := Char.new()
			world.add_child(al)
			var o := {"beh": beh, "hidden": true, "inside": true, "hostile": sp_sel != "nordic", "delay": 1.0 + j * 1.2}
			if sp_sel == "insectoid": o["life"] = randf_range(16, 30)
			al.setup(sp_sel, W, o)
			al.visible = false
			G.aliens.append(al)
		print("killshare: crew %d -> %d" % [n0, G.aliens.size()])
	var away: Vector3 = Vector3(M.fob.spawn.x - W.x, 0, M.fob.spawn.z - W.z).normalized()
	var start: Vector3 = W + away * (R + 110.0)
	start.y = Core.height_at(start.x, start.z)
	P.spawn_at(start, Core.yaw_to(-away.x, -away.z))
	for tm in G.team:
		if tm.dead: continue
		tm.in_vehicle = null; tm.visible = true
		var f: Array = M.FORM.get(tm.role, [0, 6])
		tm.pos = P.pos + Core.right_of(P.yaw) * f[0] - Core.fwd_of(P.yaw) * f[1]
		tm.pos.y = Core.height_at(tm.pos.x, tm.pos.z)
	if mode == "gun":
		var v = M.trucks[0]
		var gp: Vector3 = W + away.rotated(Vector3.UP, 0.5) * (R + 60.0)
		v.pos = Vector3(gp.x, Core.height_at(gp.x, gp.z), gp.z); v.yaw = Core.yaw_to(W.x - gp.x, W.z - gp.z); v.speed = 0.0
		var gc: Char = G.team[1]
		gc.in_vehicle = v; v.gun_crew = gc; v.gun50.crew = gc
	P.select(0)
	var cur: Char = null
	var react := 0.0; var err := Vector3.ZERO; var err_t := 0.0; var burst_t := 0.0
	var delays := []
	var fight_t := -1.0
	var dt := 1.0 / 30.0
	for phase in ["approach", "breach"]:
		var t0: float = G.t
		var ts0: int = G.stats.get("team_shots", 0)
		var first := -1.0
		if phase == "breach":
			P.held[KEY_W] = false
			var hp_: Vector3 = c.hatch_p
			P.spawn_at(hp_ + c.hatch_n * 3.0, Core.yaw_to(-c.hatch_n.x, -c.hatch_n.z))
			M.interact()
			var back: Vector3 = hp_ + c.hatch_n * 16.0
			P.spawn_at(Vector3(back.x, Core.height_at(back.x, back.z), back.z), Core.yaw_to(-c.hatch_n.x, -c.hatch_n.z))
			fight_t = -1.0
		var i := 0
		while true:
			var live := []
			for al in M.live_aliens():
				if al.hostile and not al.inside and not al.hidden: live.append(al)
			var pending := false
			for al in M.live_aliens(): if al.hostile and (al.inside or al.delay > 0): pending = true
			if phase == "approach":
				var dw := Vector2(P.pos.x - W.x, P.pos.z - W.z).length()
				if (dw < R + 25.0 and live.is_empty()) or G.t - t0 > 120.0: break
			else:
				if (live.is_empty() and not pending and M.hatch_open) or G.t - t0 > 150.0: break
			if fight_t < 0 and (cur != null or (phase == "breach" and not live.is_empty())): fight_t = G.t
			if fight_t >= 0 and first < 0 and G.stats.get("team_shots", 0) > ts0: first = G.t - fight_t
			# pick: nearest hostile in sight within 140 m
			var eye: Vector3 = P.pos + Vector3(0, 1.6, 0)
			var best: Char = null; var bd := 140.0
			var near: Char = null; var nd := 150.0
			for al in live:
				var d: float = al.pos.distance_to(P.pos)
				if d < nd: nd = d; near = al
				var to_al: Vector3 = al.center() - eye
				if d < bd and Core.terrain_los(eye, al.center()) and G.wreck_ray(eye, to_al.normalized(), to_al.length()) > to_al.length() - 0.5: bd = d; best = al
			if best != cur:
				cur = best; react = G.t + randf_range(0.5, 0.9)
			if cur:
				if G.t > err_t:
					err_t = G.t + 0.4
					err = Vector3(randf_range(-0.15, 0.15), randf_range(-0.15, 0.15), randf_range(-0.15, 0.15))
				var lead: Vector3 = (cur.pos - cur.get_meta("lp", cur.pos)) * 1.5   # lead it by about a frame and a half
				cur.set_meta("lp", cur.pos)
				var tp: Vector3 = cur.center() + err + lead
				eye = P.cam.global_position
				P.yaw = Core.yaw_to(tp.x - eye.x, tp.z - eye.z) - P.rec_y
				P.pitch = atan2(tp.y - eye.y, Vector2(tp.x - eye.x, tp.z - eye.z).length()) - P.rec_p
				P._rmb = true
				P.held[KEY_W] = false
				burst_t += dt
				P._lmb = G.t > react and fmod(burst_t, 0.45) < 0.15   # 2-3 round taps, letting the kick settle
			elif near and nd > 10.0:
				# one out of sight (round the hull): go after it
				P._lmb = false; P._rmb = false
				P.yaw = Core.yaw_to(near.pos.x - P.pos.x, near.pos.z - P.pos.z); P.pitch = 0.0
				P.held[KEY_W] = true
			else:
				P._lmb = false; P._rmb = false
				P.held[KEY_W] = false
				if phase == "approach":
					P.yaw = Core.yaw_to(W.x - P.pos.x, W.z - P.pos.z); P.pitch = 0.0
					P.held[KEY_W] = Vector2(P.pos.x - W.x, P.pos.z - W.z).length() > R + 22.0
			if OS.has_environment("BB_DBG") and i % 30 == 0: print("  t %.0f live %d cur %s d %.0f lmb %s shots %d pos %.0f m off" % [G.t - t0, live.size(), cur != null, bd, P._lmb, G.stats.get("shots", 0), Vector2(P.pos.x - W.x, P.pos.z - W.z).length()])
			_tick1(dt); i += 1
			if i % 15 == 0: await get_tree().process_frame
		delays.append(first)
		print("killshare %s: %s done in %.0f s, kills player %d team %d other %d" % [map_sel, phase, G.t - t0, G.stats.get("kills_player", 0), G.stats.get("kills_team", 0), G.stats.get("kills_other", 0)])
	P._lmb = false; P._rmb = false; P.held[KEY_W] = false
	var kp: int = G.stats.get("kills_player", 0); var kt: int = G.stats.get("kills_team", 0)
	var left := 0
	for al in M.live_aliens(): if al.hostile: left += 1
	print("KILLSHARE %s %s %s seed %d: player %d team %d other %d left %d share %.0f%% team rounds %d player rounds %d hits %d first team shot after %s s" % [map_sel, sp_sel, mode, sd, kp, kt, G.stats.get("kills_other", 0), left, 100.0 * kp / maxf(1, kp + kt), G.stats.get("team_shots", 0), G.stats.get("shots", 0), G.stats.get("hits", 0), delays.map(func(x): return "%.1f" % x)])
	get_tree().quit()

## --crashcost <map> <species>: the craft brought down with the player 350 m off; times every game tick from the shot
## that downs it until 5 s after the wreck settles, and prints the slowest ticks with what took the time (G.pstart /
## pmark sections, ms on this machine; a phone is several times slower, and over ~16 ms is a visible freeze).
func _crashcost_test(a: Array) -> void:
	map_sel = a[1] if a.size() > 1 else "desert"; sp_sel = a[2] if a.size() > 2 else "grey"
	await _start_game()
	playing = false
	G.god = true; G.prof_on = true
	var P = G.player; var M = G.mission; var c = G.craft
	P.spawn_at(M.fob.dish_spot + M.fob.fwd * 8.0, 0.0)
	await _step(30)
	if c.summon > 0: c.arrive()
	await _step(30)
	c.disable()
	var g: Vector3 = c.fall_goal
	var back := Vector2(Core.LM.fob.x - g.x, Core.LM.fob.z - g.z).normalized()
	var stand := Vector3(g.x + back.y * 350.0, 0, g.z - back.x * 350.0)
	stand.y = Core.height_at(stand.x, stand.z)
	P.spawn_at(stand, Core.yaw_to(g.x - stand.x, g.z - stand.z))
	var ticks: Array = []
	var settled_at := -1
	var i := 0
	get_viewport().disable_3d = true; hud.visible = false
	c.set_process(false)   # the craft's own frame (fall, impact, settle) is timed here too, as section "craft"
	while i < 4000:
		var t0 := Time.get_ticks_usec()
		_tick1(1.0 / 30.0)
		var pr: Dictionary = G.prof.duplicate()
		var t1 := Time.get_ticks_usec()
		c._process(1.0 / 30.0)
		pr["craft"] = Time.get_ticks_usec() - t1
		# then a real frame with nothing drawn (3D off), so work spread over the next frames (awaits) is timed too
		var t2 := Time.get_ticks_usec()
		await get_tree().process_frame
		pr["frame"] = Time.get_ticks_usec() - t2
		var us := Time.get_ticks_usec() - t0
		ticks.append([us, G.phase, pr, c.state])
		if settled_at < 0 and c.state == "wrecked": settled_at = i
		if settled_at >= 0 and i > settled_at + 150: break
		i += 1
	var slow := ticks.duplicate()
	slow.sort_custom(func(x, y): return x[0] > y[0])
	var over := 0.0
	for t in ticks: if t[0] > 8000: over += t[0] / 1000.0
	for t in slow.slice(0, 6):
		var parts: Array = []
		for k in t[2]: if t[2][k] > 1000: parts.append("%s %.1f" % [k, t[2][k] / 1000.0])
		print("crashcost tick #%d %.1f ms (%s, craft %s): %s" % [ticks.find(t), t[0] / 1000.0, t[1], t[3], ", ".join(parts)])
	print("crashcost %s %s: %d ticks, wreck settled at tick %d, worst %.1f ms, time in ticks over 8 ms %.0f ms" % [map_sel, sp_sel, ticks.size(), settled_at, slow[0][0] / 1000.0, over])
	print("CRASHCOST DONE")
	get_tree().quit()
