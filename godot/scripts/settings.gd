class_name Settings
extends RefCounted
## Player settings as in 07_ui.js (PRESETS, SET_UI, applySettings), kept in user://settings.json, plus the pause menu
## (Resume / Settings / Controls / Help / Exit to main menu) that shows them.

static var path := "user://settings.json"

const PRESETS := {
	"low": {"scale": 0.7, "shadows": false, "bloom": false, "dens": 0.35},
	"medium": {"scale": 1.0, "shadows": true, "bloom": true, "dens": 0.65},
	"high": {"scale": 1.0, "shadows": true, "bloom": true, "dens": 1.0},
	"ultra": {"scale": 1.0, "shadows": true, "bloom": true, "dens": 1.4},
}
## What each preset changes beyond the menu's own options (render scale, shadows on / off, bloom, plant density). Measured
## with run.sh -- --perf: the sun's 4-way split shadows draw every caster four times (and add a lighting pass), MSAA
## costs a third of the frame, and far plants were drawing and casting shadows across whole map quarters.
##   msaa: 3D multisampling (0 off, 2 = 2x, 4 = 4x) · aniso: sharpness of textures seen at a slant
##   (Viewport.ANISOTROPY_2X 1, 4X 2, 8X 3, 16X 4) · splits / sdist / satlas / sfilter: sun shadow cascades, reach in metres,
##   shadow map size, soft-filter quality (0 hard .. 5) · prange: plant draw distance factor · pshadow: far plants
##   cast shadows · lshadow: spotlights cast shadows (the camp's night light, the headlights of the truck you drive)
##   relief: reach of the ground's close-up detail (1 = 120 m)
##   air: share of the snow, dust and pollen in the air (Weather.KINDS n)
##   csteps: how many slices a cloud is built from
const QUALITY := {
	"low": {"msaa": 0, "aniso": 1, "splits": 2, "sdist": 90.0, "satlas": 1024, "sfilter": 1, "prange": 0.6, "pshadow": false, "lshadow": false, "relief": 0.2, "csteps": 4, "air": 0.2},
	"medium": {"msaa": 0, "aniso": 2, "splits": 2, "sdist": 130.0, "satlas": 2048, "sfilter": 1, "prange": 0.8, "pshadow": false, "lshadow": false, "relief": 0.4, "csteps": 6, "air": 0.45},
	"high": {"msaa": 2, "aniso": 3, "splits": 4, "sdist": 220.0, "satlas": 4096, "sfilter": 3, "prange": 1.0, "pshadow": true, "lshadow": true, "relief": 1.0, "csteps": 10, "air": 1.0},
	"ultra": {"msaa": 4, "aniso": 4, "splits": 4, "sdist": 220.0, "satlas": 4096, "sfilter": 3, "prange": 1.0, "pshadow": true, "lshadow": true, "relief": 1.6, "csteps": 12, "air": 1.8},
}
static func quality() -> Dictionary:
	return QUALITY.get(str(G.settings.get("preset", "high")), QUALITY.high)

## [key, label, options] ("bool" = On / Off); a one-item row is a heading
const UI := [
	["Graphics"], ["preset", "Quality preset", ["low", "medium", "high", "ultra"]], ["shadows", "Shadows", "bool"],
	["bloom", "Bloom on alien lights", "bool"], ["scale", "Render scale", [0.5, 0.7, 0.85, 1.0, 1.25]],
	["smooth", "Smooth and sharpen edges", "bool"],
	["fov", "Field of view", [65, 75, 85, 95]], ["fps", "Show frame rate", "bool"],
	["drs", "Lower resolution when the frame rate drops", "bool"],
	["autoq", "Lower the graphics preset if the game keeps running slowly", "bool"],
	["Audio"], ["vol", "Master volume", [0.0, 0.25, 0.5, 0.8, 1.0]], ["voices", "Radio voices (generated voice pack)", "bool"],
	["Controls"], ["sens", "Mouse sensitivity", [0.5, 0.75, 1.0, 1.5, 2.0]], ["adsSens", "Aimed sensitivity (all inputs)", [0.6, 0.8, 1.0, 1.2, 1.5]],
	["adsMode", "Right mouse aim (toggle suits Mac trackpads)", ["hold", "toggle"]], ["padSens", "Controller look speed", [0.6, 0.8, 1.0, 1.25, 1.5]],
	["padInvert", "Controller: invert look up / down", "bool"], ["rumble", "Controller rumble", "bool"],
	["aimAssist", "Aim slow-down on targets (controller and touch)", "bool"], ["touchSens", "Touch look speed", [0.6, 0.8, 1.0, 1.25, 1.5]],
	["touchUI", "On-screen touch controls", ["auto", "on", "off"]],
	["Accessibility"], ["bob", "Head bob", [0.0, 0.5, 1.0]], ["shake", "Screen shake", [0.0, 0.5, 1.0]],
	["flashSafe", "Reduce flashes / whiteouts", "bool"], ["horror", "Horror events & psionic distortion", "bool"],
]

static func defaults() -> Dictionary:
	var d := {"preset": "high", "scale": 1.0, "smooth": true, "shadows": true, "bloom": true, "dens": 1.0, "fov": 75, "fps": false, "drs": true, "autoq": true,
		"vol": 0.8, "voices": true, "sens": 1.0, "adsSens": 1.0, "adsMode": default_ads_mode(), "adsPicked": false, "padSens": 1.0, "padInvert": false,
		"rumble": true, "aimAssist": true, "touchSens": 1.0, "touchUI": "auto", "bob": 1.0, "shake": 1.0,
		"flashSafe": false, "horror": true, "binds": {}}
	# phones and tablets start a step down (the browser game started touch devices on its lightest preset), until the
	# player picks a preset themselves
	if not FileAccess.file_exists(path) and (DisplayServer.is_touchscreen_available() or modest_gpu()):
		var p: Dictionary = PRESETS.medium
		d.preset = "medium"; d.scale = p.scale; d.shadows = p.shadows; d.bloom = p.bloom; d.dens = p.dens
	if FileAccess.file_exists(path):
		# a damaged or half-written file (a tab closed mid-save) falls back to the defaults quietly
		var js := JSON.new()
		var s = js.data if js.parse(FileAccess.get_file_as_string(path)) == OK else null
		if s is Dictionary:
			# files from before the Mac default: "toggle" there was always the player's own pick (the default was "hold")
			if not s.has("adsPicked") and s.get("adsMode", "") == "toggle": s.adsPicked = true
			# Medium used to draw at 0.85: files saved with it (from before the "smooth" setting) move to its new scale
			if not s.has("smooth") and s.get("preset", "") == "medium" and absf(float(s.get("scale", 1.0)) - 0.85) < 0.001: s.scale = PRESETS.medium.scale
			for k in s:
				if d.has(k) and (typeof(s[k]) == typeof(d[k]) or (d[k] is float and s[k] is int) or (d[k] is int and s[k] is float)): d[k] = s[k]
	# aim mode: until the player picks one in the menu it follows the device (a saved file from before the setting's
	# Mac default holds "hold" without the player having chosen it)
	if not d.adsPicked: d.adsMode = default_ads_mode()
	return d

## Right-mouse aim starts on "toggle" on a Mac (browser on macOS, or the desktop build), "hold" elsewhere.
## BB_MAC=1 / 0 stands in for the platform in tests.
static func default_ads_mode() -> String:
	var e := OS.get_environment("BB_MAC")
	var mac := e == "1" if e != "" else (OS.has_feature("web_macos") or OS.has_feature("macos"))
	return "toggle" if mac else "hold"

## Integrated laptop graphics, phone GPUs and software renderers start on Medium too (first run only; the automatic
## step-down and the menu take it from there). On the web this is the browser's WebGL renderer string.
const MODEST_GPU := ["intel(r) hd", "intel(r) uhd", "intel hd", "intel uhd", "intel(r) iris", "intel iris", "mesa intel",
	"mali", "adreno", "powervr", "apple gpu", "swiftshader", "llvmpipe", "microsoft basic", "radeon(tm) graphics", "radeon graphics", "vega 8", "vega 3"]
static func modest_gpu(name: String = "") -> bool:
	var n := (name if name != "" else RenderingServer.get_video_adapter_name()).to_lower()
	for k in MODEST_GPU: if n.contains(k): return true
	return false

static func save() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(G.settings))

## Push the settings into the running game (applySettings): render scale, shadows, bloom, plant density, field of view.
static func apply(from_preset := false) -> void:
	var s := G.settings
	if from_preset:
		var p: Dictionary = PRESETS.get(s.preset, PRESETS.high)
		s.scale = p.scale; s.shadows = p.shadows; s.bloom = p.bloom; s.dens = p.dens
	var q := quality()
	var vp := G.main.get_viewport() if G.main else null
	if vp:
		apply_scale()
		vp.anisotropic_filtering_level = int(q.aniso)
		vp.msaa_3d = Viewport.MSAA_2X if int(q.msaa) == 2 else (Viewport.MSAA_4X if int(q.msaa) == 4 else Viewport.MSAA_DISABLED)
	RenderingServer.directional_shadow_atlas_set_size(int(q.satlas), true)
	RenderingServer.directional_soft_shadow_filter_set_quality(int(q.sfilter))
	RenderingServer.positional_soft_shadow_filter_set_quality(int(q.sfilter))
	if G.world and is_instance_valid(G.world):
		if G.world.sun: G.world.sun.shadow_enabled = bool(s.shadows)
		if G.world.env: G.world.env.glow_enabled = bool(s.bloom)
		if G.world.has_method("apply_quality"): G.world.apply_quality(q)
		if G.world.has_method("set_density"): G.world.set_density(float(s.dens))
	if G.controls:
		match s.touchUI:
			"on": G.controls.touch_on()
			"off": if G.controls.hud_touch: G.controls.touch = false; G.controls.hud_touch.visible = false
	save()

## 3D render resolution (resize() in the JS): the preset's scale x the dynamic scale G.drs, with the screen's pixel
## density counted at no more than 2x and the whole frame kept under the preset's pixel budget, so a phone's 2.6x
## screen or a 4K monitor does not multiply the load. Godot renders the web canvas at the full devicePixelRatio.
const PX_BUDGET := {"low": 1.2e6, "medium": 2.4e6, "high": 4.4e6, "ultra": 9.5e6}
const DPR_CAP := 2.0
static func render_scale() -> float:
	# real canvas pixels: the viewport's own size is in UI units once the phone UI is scaled up (content_scale_factor)
	var px := Vector2(DisplayServer.window_get_size())
	return scale_for(float(G.settings.scale), G.drs, px, DisplayServer.screen_get_scale(), str(G.settings.preset))

## Set the 3D render resolution, and the edge pass that smooths and sharpens the enlarged picture, to the current scale.
static func apply_scale() -> void:
	if G.main == null or not G.main.is_inside_tree(): return
	var k := render_scale()
	G.main.get_viewport().scaling_3d_scale = k
	if G.main.smooth: G.main.smooth.set_scale3d(k)

static func scale_for(scale: float, drs: float, px: Vector2, dpr: float, preset: String) -> float:
	var k := clampf(scale, 0.5, 1.25) * drs
	if dpr > DPR_CAP: k *= DPR_CAP / dpr
	var cap: float = PX_BUDGET.get(preset, 4.4e6)
	if px.x * px.y * k * k > cap: k = sqrt(cap / (px.x * px.y))
	return clampf(k, 0.35, 1.25)

# ---------------------------------------------------------------- pause menu
static func build_menu(parent: Node, on_resume: Callable, on_exit: Callable) -> Control:
	var root := PanelContainer.new(); root.theme = UiKit.theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_stylebox_override("panel", UiKit.box(Color(UiKit.INK, 0.88), Color(0, 0, 0, 0), 0, 0, 0.0, 0.0))
	parent.add_child(root)
	var h := BoxContainer.new(); h.add_theme_constant_override("separation", 0); root.add_child(h)
	# the list on the left (across the top on a phone held upright)
	var side := PanelContainer.new(); h.add_child(side)
	side.add_theme_stylebox_override("panel", UiKit.box(Color(0, 0, 0, 0.35), Color(0, 0, 0, 0), 0, 0, 18.0, 22.0))
	var sv := VBoxContainer.new(); sv.add_theme_constant_override("separation", 14); side.add_child(sv)
	var title := Label.new(); title.text = "PAUSED"; title.add_theme_font_override("font", UiKit.bold()); title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", UiKit.NEON); sv.add_child(title)
	var nav := HFlowContainer.new(); nav.add_theme_constant_override("v_separation", 4); nav.add_theme_constant_override("h_separation", 4); sv.add_child(nav)
	var bm := MarginContainer.new(); bm.size_flags_horizontal = Control.SIZE_EXPAND_FILL; bm.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for m in [["left", 26], ["top", 22], ["right", 20], ["bottom", 10]]: bm.add_theme_constant_override("margin_" + m[0], m[1])
	h.add_child(bm)
	var body := ScrollContainer.new(); body.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; body.follow_focus = true; bm.add_child(body)
	var tab := VBoxContainer.new(); tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL; tab.add_theme_constant_override("separation", 7); body.add_child(tab)
	var tabs := {}
	var show := func(which: String):
		for k in tabs: tabs[k].theme_type_variation = "NavOn" if k == which else "Nav"
		body.scroll_vertical = 0
		_fill(tab, which)
	var first := _nav(nav, "Resume", on_resume)
	for k in ["settings", "controls", "help"]: tabs[k] = _nav(nav, k.capitalize(), show.bind(k))
	var ex := _nav(nav, "Exit to main menu", Callable())
	ex.pressed.connect(func():
		if ex.text == "Exit to main menu": ex.text = "Press again to exit"
		else: on_exit.call())
	var fit := func():
		var up := root.size.x < 760.0
		h.vertical = up
		sv.custom_minimum_size.x = 0.0 if up else 210.0
		for b in nav.get_children(): b.custom_minimum_size.x = 0.0 if up else 210.0
	root.resized.connect(fit); fit.call()
	show.call("settings")
	if not (G.controls and G.controls.touch and not G.controls.pad_on): first.grab_focus.call_deferred()
	UiKit.appear(root)
	return root

static func _nav(nav: Container, t: String, cb: Callable) -> Button:
	var b := Button.new(); b.text = t; b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.custom_minimum_size = Vector2(0, 44)
	b.theme_type_variation = "Nav"; b.add_theme_font_size_override("font_size", 20)
	if cb.is_valid(): b.pressed.connect(cb)
	nav.add_child(b)
	return b

## What each control does, per device: [keys, action].
const KEYS := {
	"Keyboard and mouse": [["W A S D", "move, drive"], ["SHIFT", "sprint"], ["SPACE", "jump, handbrake"], ["C Z", "crouch, prone"], ["Q E", "lean"], ["LMB", "fire"], ["RMB", "aim"],
		["R", "reload"], ["1 - 7", "weapons (or the wheel)"], ["G B", "frag, flashbang"], ["T", "pulse array"], ["F", "interact, drive, man the .50"], ["X", "psionic assets"], ["M", "tactical map"], ["N L", "night vision, flashlight"], ["ESC", "pause"]],
	"Controller": [["LEFT STICK", "move, steer"], ["RIGHT STICK", "look"], ["RT LT", "fire and aim, throttle and brake"], ["A", "jump, handbrake"], ["B", "crouch (hold: prone)"], ["X", "reload"], ["Y", "interact, drive, man the .50"],
		["LB RB", "frag, flashbang (both: pulse array)"], ["L3 R3", "sprint, night vision"], ["D-PAD UP", "psionic assets"], ["D-PAD DOWN", "flashlight"], ["D-PAD L R", "change weapon"], ["BACK", "tactical map"], ["START", "pause"]],
	"Touch": [["LEFT SIDE", "move (past the arc: sprint)"], ["DRAG", "look (also from FIRE or AIM)"], ["FIRE AIM", "shoot, sights (toggle)"], ["JUMP RLD", "jump, reload"], ["USE", "when there is something to use"], ["PSI", "psionic assets"], ["MORE", "map, crouch, light, night vision, grenades, pulse, menu"]],
}
const KEYS_NOTE := {
	"Controller": "Xbox, PlayStation and other standard pads. In a browser, press a button on it once the page is open. On the main menu: d-pad picks site and contact, LB / RB graphics, Y briefing, X controls, A deploys, B closes a card. In the pause menu: d-pad moves, A presses, B resumes.",
}

## One device's controls as key caps in two columns (one on a narrow screen).
static func keys(tab: Control, device: String, width: float) -> void:
	UiKit.heading(tab, device)
	var g := GridContainer.new(); g.columns = 2 if width > 760.0 else 1
	g.add_theme_constant_override("h_separation", 24); g.add_theme_constant_override("v_separation", 7); tab.add_child(g)
	for k in KEYS[device]:
		var row := HBoxContainer.new(); row.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_theme_constant_override("separation", 4); g.add_child(row)
		var caps := HBoxContainer.new(); caps.custom_minimum_size = Vector2(118, 0); caps.add_theme_constant_override("separation", 4); row.add_child(caps)
		var parts: Array = [k[0]] if device != "Controller" and k[0] in ["LEFT SIDE", "1 - 7"] or String(k[0]).ends_with("STICK") or String(k[0]).begins_with("D-PAD") else Array(String(k[0]).split(" "))
		for c in parts:
			var l := Label.new(); l.text = c; l.theme_type_variation = "Key"; l.size_flags_vertical = Control.SIZE_SHRINK_BEGIN; caps.add_child(l)
		var d := Label.new(); d.text = k[1]; d.size_flags_horizontal = Control.SIZE_EXPAND_FILL; d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; row.add_child(d)
	if KEYS_NOTE.has(device): _text(tab, KEYS_NOTE[device]).add_theme_color_override("font_color", UiKit.DIM)

static func _head(tab: Control, t: String) -> void:
	if tab.get_child_count() > 0:
		var gap := Control.new(); gap.custom_minimum_size = Vector2(0, 8); tab.add_child(gap)
	UiKit.heading(tab, t)

static func _fill(tab: VBoxContainer, which: String) -> void:
	for c in tab.get_children(): tab.remove_child(c); c.queue_free()
	match which:
		"settings":
			for r in UI:
				if r.size() == 1: _head(tab, r[0]); continue
				var row := HBoxContainer.new(); tab.add_child(row)
				var l := Label.new(); l.text = r[1]; l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; row.add_child(l)
				var opts: Array = [true, false] if typeof(r[2]) == TYPE_STRING and r[2] == "bool" else r[2]
				var seg := HBoxContainer.new(); seg.add_theme_constant_override("separation", 3); seg.size_flags_vertical = Control.SIZE_SHRINK_CENTER; row.add_child(seg)
				for v in opts:
					var b := Button.new(); b.text = ("On" if v else "Off") if v is bool else str(v).capitalize() if v is String else str(v)
					b.custom_minimum_size = Vector2(52, 36)
					b.set_meta("v", v)
					var key: String = r[0]
					var mark := func(): for o in seg.get_children(): o.theme_type_variation = "Picked" if _same(G.settings.get(key), o.get_meta("v")) else ""
					b.pressed.connect(func():
						G.settings[key] = v
						if key == "adsMode":
							G.settings.adsPicked = true
							if G.player: G.player.cancel_aim(true)
						apply(key == "preset")
						if key == "preset": _fill(tab, "settings")   # it changes other rows too
						else: mark.call())
					seg.add_child(b); mark.call()
			var n := Label.new(); n.text = "Settings are saved on this device."; n.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6)); tab.add_child(n)
		"controls":
			var touch: bool = G.controls != null and G.controls.touch
			if touch: keys(tab, "Touch", tab.get_viewport_rect().size.x)
			_head(tab, "Keyboard (click a key, then press the new one)")
			for a in Controls.ACTIONS:
				var row := HBoxContainer.new(); tab.add_child(row)
				var l := Label.new(); l.text = a[1]; l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(l)
				var b := Button.new(); b.custom_minimum_size = Vector2(130, 36)
				b.text = OS.get_keycode_string(G.controls.binds[a[0]])
				var act: String = a[0]
				b.pressed.connect(func(): b.text = "press a key…"; b.set_meta("rebind", act))
				b.gui_input.connect(func(e):
					if b.has_meta("rebind") and e is InputEventKey and e.pressed and not e.echo:
						if e.physical_keycode != KEY_ESCAPE: G.controls.rebind(act, e.physical_keycode)
						b.remove_meta("rebind"); b.accept_event(); _fill(tab, "controls"))
				row.add_child(b)
			var rb := Button.new(); rb.text = "Reset keys to defaults"; rb.pressed.connect(func(): G.controls.reset_binds(); _fill(tab, "controls")); tab.add_child(rb)
			_head(tab, "Mouse")
			_text(tab, "Left button fire · right button aim (hold or toggle in Settings) · wheel changes weapon")
			for d in (["Controller"] if touch else ["Controller", "Touch"]): keys(tab, d, tab.get_viewport_rect().size.x)
		"help":
			_text(tab, "Bring the craft down with the DEW-7 (slot 5): keep the beam on the hull until its systems fail. The psionic assets (X) call its bearing when you lose it.\nOnce it's down: secure the site, find the hatch and place a breaching charge (F), deal with the occupants, tag the key tech with the RAD-7 (slot 7) and get to the LZ.\nNothing from the craft can hurt anyone before it crashes; after that, it can.")

static func _same(a, b) -> bool:
	if (a is float or a is int) and (b is float or b is int): return absf(float(a) - float(b)) < 0.001
	return a == b

static func _text(tab: Control, t: String) -> Label:
	var l := Label.new(); l.text = t; l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; tab.add_child(l)
	return l
