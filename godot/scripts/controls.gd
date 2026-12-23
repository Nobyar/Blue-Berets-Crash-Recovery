class_name Controls
extends Node
## Every input that isn't the keyboard and mouse, fed into the same actions the keyboard drives, as 069_gamepad.js and
## setupTouch() in 07_ui.js do it. Also holds the key bindings (BINDS in 01_core.js), which the Controls tab can change.
##   Controller: left stick move / steer, right stick look; RT fire or throttle, LT aim or brake; A jump / handbrake,
##   B crouch (hold: prone), X reload, Y interact; LB frag, RB flashbang, LB+RB pulse array; L3 sprint, R3 night vision;
##   d-pad up psionic assets, down flashlight, left / right weapon; Back map; Start pause.
##   Touch: left 40% of the screen is a floating move stick (pushed well forward: sprint), the rest drags the view; FIRE, AIM, JUMP, RLD, USE, PSI and a
##   ••• tray (MAP, CROUCH, LIGHT, NVG, FRAG, FLASH, PULSE, MENU).

## action, label, default key (the keys the game code asks for; a rebinding maps the default onto the new key)
const ACTIONS := [
	["forward", "Move forward", KEY_W], ["back", "Move back", KEY_S], ["left", "Strafe left", KEY_A], ["right", "Strafe right", KEY_D],
	["sprint", "Sprint", KEY_SHIFT], ["jump", "Jump / vault / handbrake", KEY_SPACE], ["crouch", "Crouch", KEY_C], ["prone", "Prone", KEY_Z],
	["leanL", "Lean left", KEY_Q], ["leanR", "Lean right", KEY_E], ["reload", "Reload", KEY_R], ["interact", "Interact / enter vehicle / tag", KEY_F],
	["ping", "Psionic assets: request update", KEY_X], ["sense", "Psionic assets (same as above)", KEY_V], ["nv", "Night vision", KEY_N],
	["light", "Flashlight", KEY_L], ["map", "Tactical map", KEY_M], ["frag", "Frag grenade", KEY_G], ["flash", "Flashbang", KEY_B],
	["pulse", "Pulse array (from the truck)", KEY_T],
	["slot1", "Carbine", KEY_1], ["slot2", "Marksman rifle", KEY_2], ["slot3", "Sidearm", KEY_3], ["slot4", "Knife", KEY_4],
	["slot5", "DEW-7 emitter", KEY_5], ["slot6", "Designator", KEY_6], ["slot7", "RAD-7 meter", KEY_7],
	["wprev", "Previous weapon", KEY_LEFT], ["wnext", "Next weapon", KEY_RIGHT], ["pause", "Pause / menu", KEY_P],
]
## right stick: round dead zone, curve on the push, aimed slow-down, short ramp in / quick stop (PAD_LOOK in the JS)
const PAD_LOOK := {"dz": 0.12, "ads": 0.55, "rise": 0.06, "fall": 0.015, "assist": 0.45, "cone": 0.05}
const TOUCH_LOOK := 2.4
## A controller the browser doesn't map to the standard layout gets this one (buttons and sticks in the standard order,
## triggers as buttons 6 / 7): most pads that aren't recognised follow it, and unmapped they would read as nonsense.
const FALLBACK_MAP := "a:b0,b:b1,x:b2,y:b3,leftshoulder:b4,rightshoulder:b5,lefttrigger:b6,righttrigger:b7,back:b8,start:b9,leftstick:b10,rightstick:b11,dpup:b12,dpdown:b13,dpleft:b14,dpright:b15,guide:b16,leftx:a0,lefty:a1,rightx:a2,righty:a3"
## A stick or trigger counts as pushed (to pick which controller is in use) this far from where it rests.
const PAD_WAKE := 0.5
const FAKE := -2   # device id of the stand-in controller a test drives (fake_b / fake_a)

var binds := {}        # action -> Key in use
var act_of := {}       # default Key -> action
var vheld := {}        # action -> held by pad / touch
var vhit := {}         # action -> pressed this frame by pad / touch (cleared by the player each tick)
var move := Vector2.ZERO   # pad / touch move, x right, y back (+1 = pulling back)
var look := Vector2.ZERO   # pad / touch look, in mouse counts, taken by the player each tick
var throttle := 0.0        # pad triggers while driving: RT - LT
var fire := false
var fire_pressed := false
var aim := false
var pad_on := false
var pad_used := false      # the controller was the last thing used (not the keyboard or mouse): prompts name pad buttons
var dev := -1              # the controller in use, of all connected: the last one with a button pressed or a stick pushed
var fake_b := {}           # test: buttons held on a stand-in controller (FAKE), JOY_BUTTON_* -> true
var fake_a := {}           # test: its axes, JOY_AXIS_* -> value
var touch := false
var note := ""
var note_t := 0.0
var menu_hit := {}         # pad buttons pressed this frame, for the menus (A / B / Start / d-pad / shoulders)

var _prev := {}
var _rest := {}            # device -> its axes when first seen (some devices idle off centre)
var _hold_b := 0.0
var _prone_sent := false
var _pulse := false
var _sprint := false
var _pad_fire := false
var _pad_aim := false
var _lx := 0.0
var _ly := 0.0
var hud_touch: Control

func _ready() -> void:
	for a in ACTIONS:
		binds[a[0]] = a[2]
		act_of[a[2]] = a[0]
	var saved = G.settings.get("binds", {})
	if saved is Dictionary:
		for k in saved: if binds.has(k): binds[k] = int(saved[k])
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -10   # read the controller before main / the player act on it (same frame, not the next)
	Input.joy_connection_changed.connect(_on_joy)
	# A presses the focused button in the pause menu (Godot's ui_accept has no controller button by default)
	var ea := InputEventJoypadButton.new(); ea.button_index = JOY_BUTTON_A; ea.device = -1
	if not InputMap.action_has_event("ui_accept", ea): InputMap.action_add_event("ui_accept", ea)

func _on_joy(d: int, c: bool) -> void:
	_rest.erase(d)
	if c and not Input.is_joy_known(d):
		var nm := Input.get_joy_name(d).replace(",", " ")
		Input.add_joy_mapping("%s,%s,%s" % [Input.get_joy_guid(d), nm if nm != "" else "Controller", FALLBACK_MAP], true)
	_note(("Controller connected" if c else "Controller disconnected"))

## Name of the button / key that does the action whose default key is k, as the prompts show it.
func key_name(k: int) -> String:
	if touch: return {KEY_F: "USE", KEY_R: "RLD", KEY_SPACE: "JUMP", KEY_M: "MAP"}.get(k, "")
	if pad_used: return {KEY_F: "Y", KEY_R: "X", KEY_SPACE: "A", KEY_C: "B", KEY_M: "BACK", KEY_N: "R3", KEY_L: "D-PAD DOWN",
		KEY_X: "D-PAD UP", KEY_G: "LB", KEY_B: "RB", KEY_T: "LB+RB", KEY_SHIFT: "L3", KEY_P: "START"}.get(k, "")
	return OS.get_keycode_string(bound(k))

func _jb(d: int, i: int) -> bool:
	return fake_b.get(i, false) if d == FAKE else Input.is_joy_button_pressed(d, i)

func _ja(d: int, i: int) -> float:
	return float(fake_a.get(i, 0.0)) if d == FAKE else Input.get_joy_axis(d, i)

## A button down on the controller in use.
func any_down() -> bool:
	if dev == -1: return false
	for i in 21: if _jb(dev, i): return true
	return false

## Any button down, or a stick / trigger well off its resting place.
func _pushed(d: int) -> bool:
	for i in 21: if _jb(d, i): return true
	if not _rest.has(d):
		var r := []
		for i in 6: r.append(_ja(d, i))
		_rest[d] = r
	for i in 6: if absf(_ja(d, i) - _rest[d][i]) > PAD_WAKE: return true
	return false

## The key now bound to the action whose default is k (k itself when it isn't an action key).
func bound(k: int) -> int:
	var a = act_of.get(k)
	return binds[a] if a != null else k

func action(k: int) -> String:
	return act_of.get(k, "")

func rebind(act: String, k: int) -> void:
	for a in binds: if binds[a] == k and a != act: binds[a] = binds[act]   # swap with whatever had that key
	binds[act] = k
	var out := {}
	for a in ACTIONS:
		if binds[a[0]] != a[2]: out[a[0]] = binds[a[0]]
	G.settings["binds"] = out
	Settings.save()

func reset_binds() -> void:
	for a in ACTIONS: binds[a[0]] = a[2]
	G.settings["binds"] = {}
	Settings.save()

func _note(t: String) -> void:
	note = t.to_upper(); note_t = 2.6

func _pad_set(a: String, down: bool) -> void:
	if down and not vheld.get(a, false): vhit[a] = true
	vheld[a] = down

func consume() -> void:
	vhit.clear()
	fire_pressed = false
	look = Vector2.ZERO

func rumble(strong: float, weak: float, sec: float) -> void:
	if pad_on and dev >= 0 and G.settings.get("rumble", true): Input.start_joy_vibration(dev, clampf(weak, 0, 1), clampf(strong, 0, 1), sec)

# ---------------------------------------------------------------- controller
func _process(dt: float) -> void:
	note_t = maxf(0.0, note_t - dt)
	menu_hit.clear()
	var pads := Input.get_connected_joypads()
	if not fake_b.is_empty() or not fake_a.is_empty(): pads.append(FAKE)
	if pads.is_empty():
		dev = -1
		if pad_on:
			pad_on = false; pad_used = false
			move = Vector2.ZERO; throttle = 0.0
			for a in vheld.keys(): if not touch: vheld[a] = false
			if _pad_fire: fire = false; _pad_fire = false
			if _pad_aim: aim = false; _pad_aim = false
		return
	# several devices can be listed (a second pad, a wheel, a headset that calls itself a gamepad, or on Windows one
	# the browser lists ahead of the Xbox pad): follow the one last used, not simply the first
	if not pads.has(dev): dev = -1
	for pd in pads:
		if pd != dev and _pushed(pd):
			dev = pd; _prev.clear()
			for i in 21: _prev[i] = false
			break
	if dev == -1: dev = pads[0]
	var d: int = dev
	pad_on = true
	if _pushed(d): pad_used = true
	var b := func(i: int) -> bool: return _jb(d, i)
	var hitb := func(i: int) -> bool: return _jb(d, i) and not _prev.get(i, false)
	for i in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_START, JOY_BUTTON_BACK, JOY_BUTTON_DPAD_UP,
			JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		if hitb.call(i): menu_hit[i] = true
	var playing: bool = G.phase != "menu" and G.player != null and not get_tree().paused
	if not playing or (G.main and G.main.paused):
		if hitb.call(JOY_BUTTON_START) and G.phase != "menu": vhit["pause"] = true
		_done(d); return
	if hitb.call(JOY_BUTTON_START): vhit["pause"] = true
	var drive: bool = G.player.veh != null
	var lx := _dead(_ja(d, JOY_AXIS_LEFT_X))
	var ly := _dead(_ja(d, JOY_AXIS_LEFT_Y))
	var rt := _ja(d, JOY_AXIS_TRIGGER_RIGHT)
	var lt := _ja(d, JOY_AXIS_TRIGGER_LEFT)
	if not touch:
		move = Vector2(lx, ly if drive else ly * 0.9)
		throttle = (rt - lt) if drive else 0.0
	if hitb.call(JOY_BUTTON_LEFT_STICK): _sprint = true
	if ly > -0.3: _sprint = false   # full stick is a run; click the stick to sprint until it's let go
	var lk := _pad_look(_ja(d, JOY_AXIS_RIGHT_X), _ja(d, JOY_AXIS_RIGHT_Y), dt)
	var k := dt / (0.0022 * float(G.settings.get("sens", 1.0)))   # counts that turn look.x * 3.1 rad/s at the hip
	look += Vector2(lk.x * 3.1 * k, lk.y * 2.1 * k * (-1.0 if G.settings.get("padInvert", false) else 1.0))
	var f := not drive and rt > 0.35
	var am := not drive and lt > 0.35
	if f and not _pad_fire: fire = true; fire_pressed = true
	elif not f and _pad_fire: fire = false
	_pad_fire = f
	if am != _pad_aim: aim = am; _pad_aim = am
	_pad_set("jump", b.call(JOY_BUTTON_A)); _pad_set("reload", b.call(JOY_BUTTON_X)); _pad_set("interact", b.call(JOY_BUTTON_Y))
	_pad_set("sprint", _sprint and not drive)
	# B: tap to crouch, hold to go prone
	if b.call(JOY_BUTTON_B):
		_hold_b += dt
		if _hold_b > 0.45 and not _prone_sent: vhit["prone"] = true; _prone_sent = true
	else:
		if _prev.get(JOY_BUTTON_B, false) and not _prone_sent: vhit["crouch"] = true
		_hold_b = 0.0; _prone_sent = false
	var l1: bool = b.call(JOY_BUTTON_LEFT_SHOULDER); var r1: bool = b.call(JOY_BUTTON_RIGHT_SHOULDER)
	if l1 and r1:
		if not _pulse: vhit["pulse"] = true; _pulse = true
	else:
		if _prev.get(JOY_BUTTON_LEFT_SHOULDER, false) and not l1 and not _pulse: vhit["frag"] = true
		if _prev.get(JOY_BUTTON_RIGHT_SHOULDER, false) and not r1 and not _pulse: vhit["flash"] = true
		if not l1 and not r1: _pulse = false
	if hitb.call(JOY_BUTTON_RIGHT_STICK): vhit["nv"] = true
	if hitb.call(JOY_BUTTON_DPAD_UP): vhit["ping"] = true
	if hitb.call(JOY_BUTTON_DPAD_DOWN): vhit["light"] = true
	if hitb.call(JOY_BUTTON_BACK): vhit["map"] = true
	if hitb.call(JOY_BUTTON_DPAD_LEFT): vhit["wprev"] = true
	if hitb.call(JOY_BUTTON_DPAD_RIGHT): vhit["wnext"] = true
	_done(d)

func _done(d: int) -> void:
	for i in 21: _prev[i] = _jb(d, i)

func _dead(v: float, dz := 0.16) -> float:
	return 0.0 if absf(v) < dz else (v - signf(v) * dz) / (1.0 - dz)

func _pad_look(x: float, y: float, dt: float) -> Vector2:
	var r := Vector2(x, y).length()
	var m := 0.0 if r < PAD_LOOK.dz else minf(1.0, (r - PAD_LOOK.dz) / (1.0 - PAD_LOOK.dz))
	var s := (m * m * 0.7 + m * 0.3) / r if r > 0 else 0.0
	var rate: float = float(G.settings.get("padSens", 1.0)) * lerpf(1.0, PAD_LOOK.ads, G.player.ads) * aim_friction()
	var tx := x * s * rate; var ty := y * s * rate
	var kf := 1.0 - exp(-dt / (PAD_LOOK.fall if Vector2(tx, ty).length() < Vector2(_lx, _ly).length() else PAD_LOOK.rise))
	_lx = lerpf(_lx, tx, kf); _ly = lerpf(_ly, ty, kf)
	return Vector2(_lx, _ly)

## Aim slow-down (setting "Aim slow-down on targets"): while aimed, look speed drops toward PAD_LOOK.assist with the
## crosshair on an occupant in sight, easing back at the edge of a small cone. It never moves the aim by itself.
func aim_friction() -> float:
	var p = G.player
	if p == null or not G.settings.get("aimAssist", true) or p.ads < 0.5 or G.mission == null: return 1.0
	var cam: Camera3D = p.cam
	var fwd := -cam.global_transform.basis.z
	var cone := deg_to_rad(cam.fov) * PAD_LOOK.cone
	var f := 1.0
	for e in G.aliens:
		if e == null or not is_instance_valid(e) or e.dead or e.hidden: continue
		var t: Vector3 = e.pos + Vector3(0, 0.9, 0) - cam.global_position
		var dd := t.length()
		if dd > 600 or dd < 1: continue
		var ang := t.angle_to(fwd)
		if ang < cone and Core.terrain_los(cam.global_position, e.pos + Vector3(0, 0.9, 0)): f = minf(f, lerpf(PAD_LOOK.assist, 1.0, ang / cone))
	return lerpf(1.0, f, minf(1.0, (p.ads - 0.5) * 2.0))

# ---------------------------------------------------------------- touch
## Shown the first time the screen is touched (or at start on a touch device); hidden again by a mouse move.
func touch_on() -> void:
	if touch: return
	touch = true
	if hud_touch == null:
		hud_touch = TouchHud.new()
		hud_touch.ctrl = self
		var cl := CanvasLayer.new(); cl.layer = 5; add_child(cl)
		cl.add_child(hud_touch)
	hud_touch.visible = G.phase != "menu"

func _input(e: InputEvent) -> void:
	if pad_used and ((e is InputEventKey and e.pressed) or (e is InputEventMouseButton and e.pressed) or (e is InputEventMouseMotion and e.relative.length() > 6.0)):
		pad_used = false   # back on the keyboard and mouse: prompts name keys again
	if e is InputEventScreenTouch and e.pressed and not touch:
		touch_on()
		hud_touch.visible = G.phase != "menu" and G.player != null
		hud_touch._input(e)   # the first touch already counts

class TouchHud extends Control:
	var ctrl: Controls
	var mv := -1; var mv0 := Vector2.ZERO; var mvp := Vector2.ZERO
	var lk := -1; var lkp := Vector2.ZERO; var lk_btn := false
	var tray := false
	var btn_touch := {}   # touch index -> action
	const MAIN := [["fire", "FIRE", Vector2(-0.10, -0.40), 62.0], ["ads", "AIM", Vector2(-0.22, -0.31), 46.0],
		["jump", "JUMP", Vector2(-0.07, -0.21), 38.0], ["reload", "RLD", Vector2(-0.17, -0.18), 34.0],
		["interact", "USE", Vector2(-0.30, -0.47), 42.0], ["ping", "PSI", Vector2(-0.07, -0.62), 34.0], ["more", "•••", Vector2(-0.16, -0.62), 30.0]]
	const TRAY := [["map", "MAP"], ["crouch", "CROUCH"], ["light", "LIGHT"], ["nv", "NVG"], ["frag", "FRAG"], ["flash", "FLASH"], ["pulse", "PULSE"], ["menu", "MENU"]]

	func _ready() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		sheet = load("res://textures/touch_icons.png")
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	func _btns(s := Vector2.ZERO) -> Array:
		if s == Vector2.ZERO: s = get_viewport_rect().size
		var out := []
		# the layout is drawn for a phone held sideways; held upright, it keeps the same cluster in the bottom-right
		# corner (scaled to the width) instead of spreading up the screen and pushing USE and the tray off the left edge
		var L := minf(s.y, s.x / 1.1)
		var u := L / 720.0
		for b in MAIN: out.append([b[0], b[1], Vector2(s.x + b[2].x * L * 1.6, s.y + b[2].y * L), b[3] * u])
		if tray or (tray_k > 0.0 and is_inside_tree()):   # also while it fades out
			for i in TRAY.size():
				out.append([TRAY[i][0], TRAY[i][1], Vector2(s.x - (0.18 + 0.15 * (i % 4)) * L * 1.6, s.y - L + L * (0.18 + 0.12 * int(i / 4))), 30.0 * u])
		return out

	func _hit(p: Vector2) -> Array:
		for b in _btns():
			if p.distance_to(b[2]) < b[3] and (tray or MAIN.any(func(m): return m[0] == b[0])): return b
		return []

	## Every finger let go: a release that lands on the pause menu or while the page is in the background never reaches
	## the buttons here, and left the player walking or firing by itself.
	func release_all() -> void:
		mv = -1; lk = -1; lk_btn = false
		ctrl.move = Vector2.ZERO; ctrl.fire = false
		for a in btn_touch.values(): ctrl.vheld[a] = false
		btn_touch.clear()
		_run(false)
		queue_redraw()

	func _notification(what: int) -> void:
		if ctrl and (what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT): release_all()

	## The move stick: STICK_R px to full walk, a round dead zone, then straight on past STICK_RUN radii pushed forward is a
	## sprint (there was no way to sprint on a touch screen). Past STICK_TRAIL radii the ring follows the thumb, so turning
	## back answers at once.
	const STICK_R := 50.0
	const STICK_DZ := 0.12
	const STICK_RUN := 1.55
	const STICK_KEEP := 1.2   # a sprint lasts until the thumb comes back inside this
	const STICK_TRAIL := 2.0
	var running := false
	func _stick() -> void:
		var v := (mvp - mv0) / STICK_R
		var l := v.length()
		if l > STICK_TRAIL:
			mv0 = mvp - v / l * STICK_TRAIL * STICK_R
			v *= STICK_TRAIL / l; l = STICK_TRAIL
		ctrl.move = v / l * clampf((l - STICK_DZ) / (1.0 - STICK_DZ), 0.0, 1.0) if l > STICK_DZ else Vector2.ZERO
		_run(G.player.veh == null and l > (STICK_KEEP if running else STICK_RUN) and -v.y > l * (0.5 if running else 0.7))

	func _run(on: bool) -> void:
		if on == running: return
		running = on
		ctrl._pad_set("sprint", on)

	func _input(e: InputEvent) -> void:
		if not visible or G.phase == "menu" or G.player == null: return
		if G.main and G.main.paused: return
		if e is InputEventScreenTouch:
			var s := get_viewport_rect().size
			if e.pressed:
				if G.hud and G.player.veh == null and (G.hud.wprev_rect.grow(8).has_point(e.position) or G.hud.wnext_rect.grow(8).has_point(e.position)):
					G.player.cycle(-1 if G.hud.wprev_rect.grow(8).has_point(e.position) else 1)
					get_viewport().set_input_as_handled(); return
				if G.hud and G.hud.gun_press(e.position):
					get_viewport().set_input_as_handled(); return
				var b := _hit(e.position)
				if b.is_empty() and G.hud and G.hud.tacmap.visible:   # a tap off the buttons puts the map away
					G.hud.tacmap.toggle(); get_viewport().set_input_as_handled(); return
				if not b.is_empty():
					_press(b[0], e.index, e.position)
				elif e.position.x < s.x * 0.4 and mv < 0:
					mv = e.index; mv0 = e.position; mvp = e.position
				elif lk < 0 or lk_btn:
					lk = e.index; lkp = e.position; lk_btn = false   # a finger on the view takes the aim over from one dragging off FIRE / AIM
				get_viewport().set_input_as_handled()
			else:
				if e.index == mv: mv = -1; ctrl.move = Vector2.ZERO; _run(false)
				if e.index == lk: lk = -1
				var a = btn_touch.get(e.index)
				if a != null:
					btn_touch.erase(e.index)
					if a == "fire": ctrl.fire = false
					elif a != "ads": ctrl.vheld[a] = false
				get_viewport().set_input_as_handled()
			queue_redraw()
		elif e is InputEventScreenDrag:
			if e.index == mv:
				mvp = e.position
				_stick()
				queue_redraw()
			elif e.index == lk:
				var k: float = ctrl.TOUCH_LOOK * float(G.settings.get("touchSens", 1.0)) / (0.0022 * 450.0) * ctrl.aim_friction()
				ctrl.look += (e.position - lkp) * k
				lkp = e.position
			get_viewport().set_input_as_handled()

	func _press(a: String, idx: int, p: Vector2) -> void:
		if a == "more": tray = not tray; return
		if TRAY.any(func(t): return t[0] == a): tray = false
		if (a == "fire" or a == "ads") and lk < 0: lk = idx; lkp = p; lk_btn = true   # a drag from FIRE or AIM steers (PR 55)
		btn_touch[idx] = a
		match a:
			"fire": ctrl.fire = true; ctrl.fire_pressed = true
			"ads": ctrl.aim = not ctrl.aim
			"menu": ctrl.vhit["pause"] = true
			_: ctrl.vhit[a] = true; ctrl.vheld[a] = true

	func _process(dt: float) -> void:
		var want: bool = G.phase != "menu" and G.phase != "done" and G.player != null and not (G.main and G.main.paused)
		if visible != want:
			visible = want
			if not want: release_all()
		if visible: _ease(dt); queue_redraw()

	## The buttons are cells of textures/touch_icons.png (tools/gen_touch_icons.py): a glass disc and a white picture on it.
	const ICONS := {"fire": 2, "ads": 3, "jump": 4, "reload": 5, "interact": 6, "ping": 7, "more": 8, "map": 9, "crouch": 10, "light": 11, "nv": 12, "pulse": 13, "menu": 14}
	const WARM := Color(1.0, 0.78, 0.68)   # FIRE stands out a little
	var sheet: Texture2D
	var press := {}          # action -> 0..1, eased, so a button lights and shrinks under the thumb and lets go softly
	var tray_k := 0.0
	var use_k := 0.0

	func _cell(i: int, c: Vector2, r: float, col: Color) -> void:
		draw_texture_rect_region(sheet, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), Rect2(i % 4 * 128, i / 4 * 128, 128, 128), col)

	func _ease(dt: float) -> void:
		var down := btn_touch.values()
		for b in MAIN + TRAY:
			var on: bool = down.has(b[0]) or (b[0] == "ads" and ctrl.aim) or (b[0] == "more" and tray)
			press[b[0]] = move_toward(press.get(b[0], 0.0), 1.0 if on else 0.0, dt * (14.0 if on else 6.0))
		tray_k = move_toward(tray_k, 1.0 if tray else 0.0, dt * 6.0)
		var p = G.player
		use_k = move_toward(use_k, 1.0 if p != null and G.hud != null and G.hud._prompt(p) != "" else 0.0, dt * 6.0)

	func _draw() -> void:
		var p = G.player
		var s := get_viewport_rect().size
		if mv >= 0:
			_cell(0, mv0, 58.0, Color(1, 1, 1, 0.75))
			# the outer arc ahead: push the thumb past it to sprint
			if p != null and p.veh == null:
				draw_arc(mv0, STICK_R * STICK_RUN, -PI / 2 - 0.6, -PI / 2 + 0.6, 20, Color(0.27, 0.96, 0.6, 0.9) if running else Color(1, 1, 1, 0.3), 4.0 if running else 2.0, true)
			_cell(15, mv0 + (mvp - mv0).limit_length(STICK_R * STICK_RUN), 25.0, Color(0.6, 1.0, 0.8, 0.95) if running else Color(1, 1, 1, 0.95))
		else:   # where the thumb goes
			var c := Vector2(maxf(s.x * 0.13, 96.0), s.y - (170.0 if s.x > s.y else 340.0))
			_cell(0, c, 58.0, Color(1, 1, 1, 0.3)); _cell(15, c, 20.0, Color(1, 1, 1, 0.3))
		for b in _btns():
			var id: String = b[0]
			var a := 1.0
			if id == "interact": a = use_k
			elif not MAIN.any(func(m): return m[0] == id): a = tray_k
			if a <= 0.01: continue
			var k: float = press.get(id, 0.0)
			var r: float = b[3] * (1.0 - 0.07 * k) * lerpf(0.7, 1.0, a)
			var tint := WARM if id == "fire" else (Color(0.75, 1.0, 0.86) if id == "interact" else Color.WHITE)
			_cell(0, b[2], r * 1.03, Color(tint, a * (1.0 - k)))
			if k > 0.0: _cell(1, b[2], r * 1.03, Color(tint, a * k))
			var ink := Color.WHITE.lerp(Color(0.05, 0.07, 0.08), k); ink.a = 0.95 * a
			var n := -1
			if p != null and id == "frag": n = p.frags
			if p != null and id == "flash": n = p.flashes
			if n == 0: ink.a *= 0.4
			var fs := int(clampf(r * 0.3, 9, 17))
			var up := Vector2(0, -r * 0.13)
			if n >= 0: UiKit.icon(self, UiKit.ICON_FRAG if id == "frag" else UiKit.ICON_FLASH, Rect2(b[2] + up - Vector2(r, r) * 0.52, Vector2(r, r) * 1.04), ink)
			else: _cell(ICONS[id], b[2] + up, r * 0.52, ink)
			var label: String = "MORE" if id == "more" else b[1]
			if n >= 0: label += " %d" % n
			draw_string(UiKit.semi(), b[2] + Vector2(-r, r * 0.70), label, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, fs, Color(ink, ink.a * 0.9))
