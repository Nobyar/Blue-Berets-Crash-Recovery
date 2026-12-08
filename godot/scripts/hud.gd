extends Control
## HUD: compass with the psionic/spotter fix, objective, radio subtitles, weapon and ammo, health and stamina,
## DEW-7 lock and craft systems, interaction prompts, damage and night-vision overlays, pause and debrief.

const NEON := Color(0.27, 0.96, 0.6)
var font: Font
var radio: Dictionary = {}
var radio_t := 0.0
var overlay: ColorRect
var ov_mat: ShaderMaterial
var panel: PanelContainer
var panel_label: RichTextLabel
var debug_txt := ""
var tacmap: Control
var wprev_rect := Rect2()
var wnext_rect := Rect2()
## "Use mounted .50 cal" button: shown while the player stands at a 4x4's tailgate (Mission.can_gun), and a "get off"
## one while on the gun. Clicked, tapped, or with the interact key/button named on it. MOUNT_MARK_R: inside this
## many metres of a 4x4 whose gun is free, a marker over the tailgate shows where to stand.
const MOUNT_BTN := Vector2(330, 64)
const MOUNT_MARK_R := 16.0
var mount_rect := Rect2()

## A click on the weapon arrows while the mouse is free (paused-out, or before the first click captures it).
func _input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and G.player and G.player.veh == null and not (G.main and G.main.paused):
		if e.device != InputEvent.DEVICE_ID_EMULATION and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			if wprev_rect.has_point(e.position): G.player.cycle(-1); get_viewport().set_input_as_handled()
			elif wnext_rect.has_point(e.position): G.player.cycle(1); get_viewport().set_input_as_handled()
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and G.player and not (G.main and G.main.paused):
		if e.device != InputEvent.DEVICE_ID_EMULATION and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and mount_rect.has_point(e.position):
			press_mount(); get_viewport().set_input_as_handled()

## The mount button was clicked or tapped: on or off the gun, as the interact key does.
func press_mount() -> void:
	var p = G.player
	if p == null or G.mission == null: return
	if p.gun: G.mission.gun_off()
	else: G.mission.interact()
	mount_rect = Rect2()

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = ThemeDB.fallback_font
	G.hud = self
	overlay = ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov_mat = ShaderMaterial.new()
	ov_mat.shader = load("res://shaders/overlay.gdshader")
	overlay.material = ov_mat
	add_child(overlay)
	move_child(overlay, 0)
	panel = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(620, 380)
	panel.position = Vector2(-310, -190)
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.02, 0.03, 0.04, 0.9); sb.border_color = NEON; sb.set_border_width_all(1); sb.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", sb)
	panel_label = RichTextLabel.new()
	panel_label.bbcode_enabled = true
	panel_label.fit_content = true
	panel_label.add_theme_font_size_override("normal_font_size", 16)
	panel.add_child(panel_label)
	panel.visible = false
	add_child(panel)
	tacmap = load("res://scripts/tacmap.gd").new()
	add_child(tacmap)

func radio_line(e: Dictionary) -> void:
	radio = e
	radio_t = 0.0

func _process(dt: float) -> void:
	radio_t += dt
	var p = G.player
	if p:
		ov_mat.set_shader_parameter("hurt", p.hurt_flash + (1.0 - p.hp / 100.0) * 0.5)
		ov_mat.set_shader_parameter("nv", 1.0 if p.nv else 0.0)
		ov_mat.set_shader_parameter("time_s", G.t)
		var scope: float = p.ads if p.wdef().id == "dmr" or p.wdef().id == "designator" else 0.0
		ov_mat.set_shader_parameter("white", p.whiteout * (0.25 if G.settings.get("flashSafe", false) else 1.0))
		ov_mat.set_shader_parameter("ring", p.ear)
		ov_mat.set_shader_parameter("beat", p.beat * p.ear)
		ov_mat.set_shader_parameter("scope", scope)
		ov_mat.set_shader_parameter("dread", G.mission.horror.distort() if G.mission and G.mission.horror else 0.0)
	queue_redraw()

func _txt(s: String, pos: Vector2, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	draw_string_outline(font, pos, s, align, w, size, 4, Color(0, 0, 0, 0.6))
	draw_string(font, pos, s, align, w, size, col)

func _draw() -> void:
	mount_rect = Rect2()
	var p = G.player
	if p == null or G.phase == "menu": return
	var vs := get_viewport_rect().size
	var W := vs.x
	var H := vs.y
	# compass
	var cy := 28.0
	var cw := minf(640.0, W * 0.5)
	var cx := W / 2
	draw_rect(Rect2(cx - cw / 2, cy - 16, cw, 32), Color(0, 0, 0, 0.35))
	var hz = G.mission.horror if G.mission else null
	var wob: float = sin(G.t * 0.7) * hz.v * 28.0 if hz and hz.on() else 0.0   # psionic distortion: the compass drifts
	var head: float = fposmod(rad_to_deg(-(p.yaw if p.veh == null else p.veh.yaw + p.vyaw)) + wob, 360.0)
	var span := 120.0
	for deg in range(0, 360, 5):
		var dd := Core.ang_diff(deg_to_rad(deg), deg_to_rad(head))
		var x := cx + rad_to_deg(dd) / span * cw
		if absf(rad_to_deg(dd)) > span / 2: continue
		var major := deg % 45 == 0
		draw_line(Vector2(x, cy + 6), Vector2(x, cy + (16 if major else 11)), Color(1, 1, 1, 0.7 if major else 0.35), 1.0)
		if deg % 90 == 0: _txt(["N", "E", "S", "W"][deg / 90], Vector2(x - 6, cy + 2), 16, NEON if deg == 0 else Color.WHITE)
		elif deg % 45 == 0: _txt(str(deg), Vector2(x - 11, cy + 2), 11, Color(1, 1, 1, 0.6))
	_txt("%03d" % roundi(head), Vector2(cx - 14, cy + 34), 14, Color.WHITE)
	var m = G.mission
	if m and m.fix != Vector3.INF:
		var b := Core.bearing_deg(m.fix.x - p.pos.x, m.fix.z - p.pos.z)
		var dd := Core.ang_diff(deg_to_rad(b), deg_to_rad(head))
		var x := cx + clampf(rad_to_deg(dd) / span, -0.5, 0.5) * cw
		draw_colored_polygon(PackedVector2Array([Vector2(x, cy - 14), Vector2(x - 7, cy - 24), Vector2(x + 7, cy - 24)]), Color(1.0, 0.75, 0.2))
		var dist := Vector2(m.fix.x - p.pos.x, m.fix.z - p.pos.z).length()
		_txt("%s %dm" % [m.fix_label, dist], Vector2(x - 60, cy - 28), 12, Color(1.0, 0.8, 0.35), HORIZONTAL_ALIGNMENT_CENTER, 120)
	if hz:
		for f in hz.false_c:
			if randf() < 0.3: continue
			var fb := Core.bearing_deg(f.x - p.pos.x, f.z - p.pos.z)
			var fd := Core.ang_diff(deg_to_rad(fb), deg_to_rad(head))
			if absf(rad_to_deg(fd)) > span / 2: continue
			var fx := cx + rad_to_deg(fd) / span * cw
			draw_colored_polygon(PackedVector2Array([Vector2(fx, cy - 14), Vector2(fx - 6, cy - 23), Vector2(fx + 6, cy - 23)]), Color(1, 0.19, 0.19))
		# words in the player's head
		if hz.head_t > 0:
			var ha := clampf(hz.head_t, 0.0, 1.0) * (0.75 + 0.25 * sin(G.t * 9.0))
			_txt(hz.head_text, Vector2(W / 2 - 300, H * 0.42), 26, Color(0.85, 0.8, 1.0, ha * 0.8), HORIZONTAL_ALIGNMENT_CENTER, 600)
		# Bravo-Two's helmet camera
		var ctex: Texture2D = hz.cam_texture()
		if ctex:
			var r := Rect2(W - 344, 70, 320, 180)
			var lost: bool = hz.cam_t > 5.0
			draw_rect(r.grow(3), Color(0, 0, 0, 0.7))
			if not lost: draw_texture_rect(ctex, r, false, Color(0.85, 1.0, 0.85))
			else:
				draw_rect(r, Color(0.05, 0.05, 0.05))
				for i in 140:
					var g := randf()
					var sx := randf() * (r.size.x - 4)
					draw_rect(Rect2(r.position + Vector2(sx, randf() * (r.size.y - 2)), Vector2(minf(randf_range(4, 40), r.size.x - sx), 2)), Color(g, g, g, 0.8))
			draw_rect(r, Color(0.27, 0.96, 0.6, 0.6), false, 1.0)
			if not lost and fmod(G.t, 1.0) < 0.5: draw_circle(r.position + Vector2(r.size.x - 14, 14), 4, Color(1, 0.2, 0.2))
			_txt("BRAVO-2 — SIGNAL LOST" if lost else "BRAVO-2 HELMET CAM", r.position + Vector2(8, 18), 13, Color(1, 0.35, 0.3) if lost else NEON)
	# objective
	if m:
		_txt(m.objective, Vector2(24, 80), 20, NEON)
		_txt(m.objsub, Vector2(24, 104), 15, Color(0.9, 0.92, 0.95))
	# radio
	if radio.size() > 0:
		var role: Dictionary = G.ROLES.get(radio.role, {"name": radio.role, "col": Color.WHITE})
		var line: String = ("%s: " % role.name if role.name != "" else "") + radio.text
		var a := clampf(radio_t * 4, 0, 1)
		var by := H - 150.0
		draw_rect(Rect2(W / 2 - 420, by - 24, 840, 34), Color(0, 0, 0, 0.45 * a))
		_txt(line, Vector2(W / 2 - 410, by), 17, Color(role.col.r, role.col.g, role.col.b, a), HORIZONTAL_ALIGNMENT_CENTER, 820)
	# health / stamina
	draw_rect(Rect2(24, H - 54, 220, 10), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(24, H - 54, 220 * p.hp / 100.0, 10), Color(0.9, 0.25, 0.2) if p.hp < 35 else Color(0.85, 0.9, 0.9))
	draw_rect(Rect2(24, H - 38, 220, 5), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(24, H - 38, 220 * p.stamina / 100.0, 5), Color(0.6, 0.8, 1.0, 0.8))
	_txt("HP %d" % p.hp, Vector2(24, H - 60), 13, Color.WHITE)
	# weapon (with the touch buttons up, the block moves left of RLD / JUMP so it isn't under a thumb)
	var rx := 24.0
	var ctl_ = G.controls
	if ctl_ and ctl_.touch and ctl_.hud_touch and ctl_.hud_touch.visible:
		var L := minf(H, W / 1.1)
		rx = 0.272 * L + 34.0 * L / 720.0 + 14.0
	var wd: Dictionary = p.wdef()
	if p.gun: _gun_hud(p, W, H, rx)
	# weapon selector (PR 10): < name > and the slot row; the arrows take a click or a tap
	var nw := font.get_string_size(wd.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	wnext_rect = Rect2(W - rx - 26, H - 80, 26, 22)
	wprev_rect = Rect2(W - rx - 26 - 10 - nw - 10 - 26, H - 80, 26, 22)
	if p.veh == null and p.gun == null:
		for rr in [wprev_rect, wnext_rect]:
			draw_rect(rr, Color(0.016, 0.03, 0.04, 0.5)); draw_rect(rr, Color(0.91, 0.89, 0.81, 0.5), false, 1.0)
		# drawn, not typed: the web build's font has no arrow glyphs (they showed as empty boxes on phones)
		for k in [-1.0, 1.0]:
			var cc: Vector2 = (wprev_rect if k < 0 else wnext_rect).get_center()
			draw_colored_polygon(PackedVector2Array([cc + Vector2(5 * k, 0), cc + Vector2(-4 * k, -6), cc + Vector2(-4 * k, 6)]), Color.WHITE)
	if p.gun == null: _txt(wd.name, Vector2(W - rx - 36 - nw, H - 64), 15, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, nw + 4)
	for i in (p.WEAPONS.size() if p.gun == null else 0):
		var sr := Rect2(W - rx - (p.WEAPONS.size() - i) * 20, H - 124, 17, 15)
		var on: bool = i == p.w
		draw_rect(sr, Color(0.91, 0.89, 0.81) if on else Color(0, 0, 0, 0.3)); draw_rect(sr, Color(0.91, 0.89, 0.81, 0.5), false, 1.0)
		_txt(str(i + 1), sr.position + Vector2(0, 0), 11, Color(0.07, 0.07, 0.07) if on else Color(0.7, 0.7, 0.7), HORIZONTAL_ALIGNMENT_CENTER, 17)
	if wd.has("mag") and p.gun == null:
		var s := "%d / %d" % [p.ammo[p.w], p.reserve[p.w]]
		if p.reload_t > 0: s = "RELOADING"
		_txt(s, Vector2(W - rx - 300, H - 36), 26, NEON, HORIZONTAL_ALIGNMENT_RIGHT, 300)
	# DEW-7 / craft systems
	var c = G.craft
	if c and c.summon <= 0 and c.state == "flying" and (wd.id == "emitter" or c.dis > 0):
		var bw := 300.0
		var bx := W / 2 - bw / 2
		var by2 := H - 96.0
		draw_rect(Rect2(bx, by2, bw, 8), Color(0, 0, 0, 0.55))
		draw_rect(Rect2(bx, by2, bw * (1.0 - c.dis / 100.0), 8), Color(c.S.light.r, c.S.light.g, c.S.light.b, 0.9))
		_txt("CRAFT SYSTEMS %d%%" % roundi(100 - c.dis), Vector2(bx, by2 - 6), 12, Color.WHITE)
		if p.beam_on: _txt("LOCK" if p.on_target else "NO LOCK", Vector2(bx + bw - 80, by2 - 6), 12, NEON if p.on_target else Color(1, 0.4, 0.3), HORIZONTAL_ALIGNMENT_RIGHT, 80)
	# grenades
	if p.gun == null: _txt("FRAG %d   FLASH %d" % [p.frags, p.flashes], Vector2(W - rx - 300, H - 93), 12, Color(0.85, 0.88, 0.9), HORIZONTAL_ALIGNMENT_RIGHT, 300)
	# LD-3 designator: paint progress, strike, cooldown
	if wd.id == "designator":
		var dy := H - 120.0
		var t := "HOLD THE LASER ON THE CRAFT"
		var col := Color(0.9, 0.9, 0.9)
		if p.strike_t >= 0: t = "ARRAY FIRING"; col = Color(0.5, 0.8, 1.0)
		elif p.des_cool > 0: t = "ARRAY RECHARGING %ds" % ceili(p.des_cool); col = Color(1, 0.6, 0.3)
		elif p.des > 0: t = "PAINTING %d%%" % roundi(p.des / 3.0 * 100.0); col = NEON if p.des_on_target else Color(1, 0.8, 0.3)
		_txt(t, Vector2(W / 2 - 200, dy), 14, col, HORIZONTAL_ALIGNMENT_CENTER, 400)
		if p.des > 0:
			draw_rect(Rect2(W / 2 - 100, dy + 6, 200, 5), Color(0, 0, 0, 0.5))
			draw_rect(Rect2(W / 2 - 100, dy + 6, 200 * p.des / 3.0, 5), NEON)
	# RAD-7
	if p.radm.on: _rad_panel(p, W, H)
	# crosshair
	if p.veh == null and p.gun == null and not (p.ads > 0.6 and wd.id in ["carbine", "dmr"]):
		var g: float = 6.0 + (1.0 - p.ads) * 6.0 + Vector2(p.vel.x, p.vel.z).length() * 1.2
		var cc := Vector2(W / 2, H / 2)
		for v in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			draw_line(cc + v * g, cc + v * (g + 7), Color(1, 1, 1, 0.8), 1.5)
	# the .50 cal: a button at the tailgate (or to get off), a marker over the tailgate on the way there
	var mt = _mount_truck(p)
	if p.gun: _mount_button(p, W, H, false)
	elif mt: _mount_button(p, W, H, true)
	else: _mount_marker(p, W, H)
	# prompt
	var pr := _prompt(p) if mt == null else ""
	if pr != "": _txt(pr, Vector2(W / 2 - 200, H / 2 + 60), 16, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 400)
	if debug_txt != "": _txt(debug_txt, Vector2(24, 140), 13, Color(1, 1, 0.6))
	var ctl := G.controls
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and G.phase != "done" and not get_tree().paused and not (G.main and G.main.paused) and not (ctl and (ctl.touch or ctl.pad_on)):
		_txt("Click to play", Vector2(W / 2 - 100, H / 2 - 30), 18, NEON, HORIZONTAL_ALIGNMENT_CENTER, 200)
	if ctl and ctl.note_t > 0:
		_txt(ctl.note, Vector2(W / 2 - 200, 18), 14, Color(0.91, 0.89, 0.81, minf(1.0, ctl.note_t / 0.4)), HORIZONTAL_ALIGNMENT_CENTER, 400)
	if G.settings.get("fps", false):
		_txt("%d FPS" % Engine.get_frames_per_second(), Vector2(W - 90, H - 120), 11, Color(0.7, 0.7, 0.7))

## RAD-7 readout and tracker dial (radDial() in 06_game.js): dose rate, bar, bearing wedge to the hottest untagged source.
func _rad_panel(p, W: float, H: float) -> void:
	var r: Dictionary = p.radm
	var k: float = r.k
	var col := Color(1.0, 0.31, 0.19) if k > 0.75 else (Color(1.0, 0.69, 0.19) if k > 0.4 else Color(0.35, 1.0, 0.56))
	var bx := W - 280.0
	var by := H - 330.0
	draw_rect(Rect2(bx, by, 250, 220), Color(0.02, 0.04, 0.03, 0.72))
	var v: float = r.v
	_txt("RAD-7  %s" % (("%.2f" % v) if v < 10 else (("%.1f" % v) if v < 100 else str(roundi(v)))), Vector2(bx + 12, by + 22), 16, col)
	draw_rect(Rect2(bx + 12, by + 30, 226, 6), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(bx + 12, by + 30, 226 * k, 6), col)
	var cx := Vector2(bx + 125, by + 118)
	var R := 62.0
	draw_arc(cx, R, 0, TAU, 48, Color(0.91, 0.89, 0.81, 0.25), 2.0)
	for i in 24:
		var a := i / 24.0 * TAU
		var l := 12.0 if i % 6 == 0 else 6.0
		draw_line(cx + Vector2(sin(a), -cos(a)) * R, cx + Vector2(sin(a), -cos(a)) * (R - l), Color(0.91, 0.89, 0.81, 0.25), 2.0)
	var td: float = r.td
	if not r.tgt:
		_txt("NO FIX", cx + Vector2(-40, 6), 16, Color(0.91, 0.89, 0.81, 0.35), HORIZONTAL_ALIGNMENT_CENTER, 80)
	elif td < 3.2:
		var ph := fmod(G.t * 1.5, 1.0)
		draw_arc(cx, R * (0.2 + 0.7 * ph), 0, TAU, 40, Color(col.r, col.g, col.b, 1.0 - ph), 4.0)
		draw_circle(cx, 10, Color(col.r, col.g, col.b, 0.9))
	else:
		var a: float = -r.dir
		var spread := clampf(0.12 + td / 600.0, 0.12, 0.7)
		var close := clampf(1.0 - td / 120.0, 0.15, 1.0)
		var pts := PackedVector2Array([cx])
		for i in 13:
			var aa := a - spread + 2.0 * spread * i / 12.0
			pts.append(cx + Vector2(sin(aa), -cos(aa)) * (R - 2))
		draw_colored_polygon(pts, Color(col.r, col.g, col.b, 0.25 + 0.45 * close))
		var tip := cx + Vector2(sin(a), -cos(a)) * (R - 4)
		draw_line(cx + Vector2(sin(a), -cos(a)) * R * 0.25, tip, Color(col.r, col.g, col.b, 0.95), 4.0)
		draw_circle(tip, 6 + 3 * sin(G.t * (4 + 10 * close)), Color(col.r, col.g, col.b, 0.95))
		_txt("CLOSE" if td < 15 else ("NEAR" if td < 40 else "%d m" % (roundi(td / 10.0) * 10)), cx + Vector2(-40, 6), 14, Color(0.91, 0.89, 0.81, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 80)
	var band := "AT YOUR FEET" if td < 3.2 else ("CLOSE" if td < 15 else ("NEAR" if td < 40 else "~%d m" % (roundi(td / 10.0) * 10)))
	var txt := ""
	if not r.tgt: txt = "NO SOURCE IN RANGE — HEAD FOR THE WRECK" if r.n > 0 else "ALL KEY SOURCES TAGGED"
	elif td < 3.2: txt = "SOURCE AT YOUR FEET — TAG IT"
	elif absf(r.dir) < 0.14 + 0.04 * td / 100.0: txt = "» SOURCE AHEAD « · " + band
	elif r.dir > 0: txt = "‹‹ STRONGER LEFT · " + band
	else: txt = "STRONGER RIGHT ›› · " + band
	_txt(txt, Vector2(bx + 8, by + 208), 12, Color(0.91, 0.89, 0.81), HORIZONTAL_ALIGNMENT_CENTER, 234)

## On the .50: the gun's name, the heat gauge, a ring sight and what the driver is doing.
func _gun_hud(p, W: float, H: float, rx: float) -> void:
	var g: Gun50 = p.gun.gun50
	var nm := "M2 .50 CAL"
	var nw := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	_txt(nm, Vector2(W - rx - nw, H - 64), 15, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, nw + 4)
	var hc := Color(1, 0.3, 0.2) if g.hot else (Color(1, 0.7, 0.3) if g.heat > 0.6 else NEON)
	draw_rect(Rect2(W - rx - 200, H - 44, 200, 8), Color(0, 0, 0, 0.55))
	draw_rect(Rect2(W - rx - 200, H - 44, 200 * g.heat, 8), hc)
	_txt("OVERHEATED" if g.hot else "BARREL HEAT", Vector2(W - rx - 200, H - 50), 12, hc)
	var cc := Vector2(W / 2, H / 2)
	var sp := 14.0 + absf(p.gun.speed) * 2.0
	draw_arc(cc, sp, 0, TAU, 40, Color(1, 1, 1, 0.75), 1.5)
	draw_circle(cc, 1.6, Color(1, 1, 1, 0.9))
	for v_ in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1)]:
		draw_line(cc + v_ * (sp + 4), cc + v_ * (sp + 14), Color(1, 1, 1, 0.75), 1.5)
	var r = p.gun.run
	var st: String = r.label() if r else ""
	var ctl = G.controls
	var how := "hold FIRE to shoot" if ctl and ctl.touch else "hold fire to shoot"
	_txt(st, Vector2(W / 2 - 250, H / 2 + 60), 15, NEON, HORIZONTAL_ALIGNMENT_CENTER, 500)
	_txt(how, Vector2(W / 2 - 250, H / 2 + 82), 13, Color(0.9, 0.9, 0.9, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 500)

## The 4x4 whose .50 the player can climb onto from where they stand, or null.
func _mount_truck(p):
	var m = G.mission
	if m == null or p.gun or p.veh or (G.world and G.world.bunker and G.world.bunker.can_open(p.pos)): return null
	for v in m.trucks:
		if m.can_gun(v): return v
	return null

## Name of the key / pad button for interact, for the chip on the button.
func _use_key() -> String:
	var ctl = G.controls
	if ctl and ctl.touch: return ""
	if ctl and ctl.pad_on: return "Y"
	var k: int = ctl.bound(KEY_F) if ctl else KEY_F
	return OS.get_keycode_string(k)

func _mount_button(p, W: float, H: float, mount: bool) -> void:
	var ctl = G.controls
	var touch: bool = ctl != null and ctl.touch
	var sz := MOUNT_BTN
	var c := Vector2(W / 2, H / 2 + (130.0 if mount else 120.0))
	if not mount: sz = Vector2(250, 46)
	var r := Rect2(c - sz / 2, sz)
	mount_rect = r.grow(6)
	var pulse := 0.5 + 0.5 * sin(G.t * 4.0) if mount else 0.0
	var amber := Color(1.0, 0.75, 0.25)
	draw_rect(r, Color(0.02, 0.035, 0.04, 0.78))
	draw_rect(r, amber.lerp(Color.WHITE, pulse * 0.35) if mount else Color(0.91, 0.89, 0.81, 0.6), false, 2.0 if mount else 1.5)
	if mount:
		draw_rect(r.grow(3 + pulse * 3), Color(amber.r, amber.g, amber.b, 0.25 * (1.0 - pulse)), false, 2.0)
	var x := r.position.x + 14
	var key := _use_key()
	if key != "":
		var kw := maxf(28.0, font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 14)
		var kr := Rect2(x, c.y - 14, kw, 28)
		draw_rect(kr, Color(0.91, 0.89, 0.81, 0.92))
		draw_string(font, Vector2(kr.position.x + (kw - font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x) / 2, c.y + 6), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.05, 0.06, 0.07))
		x += kw + 12
	if mount:
		_m2_icon(Vector2(x + 34, c.y + 2), 1.0, amber)
		x += 78
		_txt("USE MOUNTED .50 CAL", Vector2(x, c.y - 2), 17, Color.WHITE)
		_txt("tap to man the gun" if touch else "man the gun", Vector2(x, c.y + 17), 12, Color(0.85, 0.85, 0.8, 0.8))
	else:
		_txt("GET OFF THE .50", Vector2(x, c.y + 6), 15, Color.WHITE)

## A small M2 on its tripod pintle: barrel, jacket, receiver, spade grips, ammo can. Drawn, not typed (the web font
## has no such glyphs).
func _m2_icon(o: Vector2, k: float, col: Color) -> void:
	var line := func(a: Vector2, b: Vector2, w: float): draw_line(o + a * k, o + b * k, col, w * k)
	line.call(Vector2(-30, -6), Vector2(4, -6), 2.5)                      # barrel
	draw_rect(Rect2(o + Vector2(-14, -9) * k, Vector2(16, 6) * k), col)   # perforated jacket
	draw_rect(Rect2(o + Vector2(2, -11) * k, Vector2(20, 11) * k), col)   # receiver
	line.call(Vector2(22, -9), Vector2(28, -12), 2.0)                     # spade grips
	line.call(Vector2(22, -3), Vector2(28, 0), 2.0)
	draw_rect(Rect2(o + Vector2(6, 1) * k, Vector2(10, 7) * k), col.darkened(0.25))   # ammo can
	line.call(Vector2(10, 0), Vector2(10, 12), 2.5)                       # pintle
	line.call(Vector2(2, 12), Vector2(18, 12), 2.0)

## On the way to a 4x4 with a free .50: a marker over its tailgate, so it's plain where to stand.
func _mount_marker(p, W: float, H: float) -> void:
	var m = G.mission
	if m == null or p.gun or p.veh or not G.wreck.has("pos") or p.dead: return
	var cam: Camera3D = p.cam
	var best = null
	var bd := MOUNT_MARK_R
	var sp := Vector2.ZERO
	for v in m.trucks:   # the nearest one in view
		if v.gun50 == null or v.ai or v.run != null: continue
		var d: float = p.pos.distance_to(v.rear_step())
		var wp: Vector3 = v.rear_step() + Vector3(0, 3.0, 0)
		if d >= bd or cam.is_position_behind(wp): continue
		var s2 := cam.unproject_position(wp)
		if not Rect2(Vector2.ZERO, Vector2(W, H)).has_point(s2): continue
		bd = d; best = v; sp = s2
	if best == null: return
	var a := clampf((MOUNT_MARK_R - bd) / 4.0, 0.0, 1.0) * 0.9
	var amber := Color(1.0, 0.75, 0.25, a)
	var bob := sin(G.t * 3.0) * 3.0
	_m2_icon(sp + Vector2(0, -30 + bob), 1.0, amber)
	draw_colored_polygon(PackedVector2Array([sp + Vector2(-10, -8 + bob), sp + Vector2(10, -8 + bob), sp + Vector2(0, 4 + bob)]), amber)
	_txt(".50 CAL  %d m" % roundi(bd), sp + Vector2(-70, -50 + bob), 14, Color(1, 0.85, 0.5, a), HORIZONTAL_ALIGNMENT_CENTER, 140)

func _prompt(p) -> String:
	var m = G.mission
	if m == null: return ""
	if p.veh and p.veh.get("gun_crew") and not p.veh.gun_crew.get_meta("boarding", false):
		var nm: String = G.ROLES.get(p.veh.gun_crew.role, {"name": "Bravo"}).name
		var g50: Gun50 = p.veh.gun50
		return "[F] get out   ·   %s on the .50%s" % [nm, (" — FIRING" if G.t - g50.last_shot < 0.4 else "")]
	if p.veh: return "[F] get out   ·   W/S throttle   A/D steer   Space brake"
	if p.gun: return ""
	if G.world.bunker and G.world.bunker.can_open(p.pos): return "[F] open blast door"
	for v in m.trucks + m.parked:
		if m.trucks.has(v) and m.can_gun(v): return "[F] man the .50 cal"
		if not v.ai and (p.pos.distance_to(v.driver_door()) < 3.0 or p.pos.distance_to(v.pos) < 3.2): return "[F] drive"
	if G.wreck.has("pos") and G.craft:
		if not m.hatch_open and m.charge_t < 0 and G.craft.near_hatch(p.pos): return "[F] place breaching charge"
		if m.item and m.item.visible and p.pos.distance_to(m.item.global_position) < 3.0: return "[F] tag: " + str(m.item.get_meta("name"))
		for a in G.aliens:
			if not a.dead and not a.captured and not a.hidden and p.pos.distance_to(a.pos) < 2.5 and (a.beh == "plead" or a.beh == "playdead" or a.hp < a.hp_max * 0.35):
				return "[F] restrain"
	return ""

func show_panel(bb: String) -> void:
	panel_label.text = bb
	panel.visible = true

func hide_panel() -> void:
	panel.visible = false

## How to leave the debrief on this device.
func menu_hint() -> String:
	var ctl = G.controls
	if ctl and ctl.touch: return "Tap anywhere for the main menu"
	if ctl and ctl.pad_on: return "Press A for the main menu"
	return "Press Enter or click for the main menu"

func debrief() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var s := G.stats
	var tm := int(G.t - s.start)
	var sp: Dictionary = Core.SPECIES[s.species]
	var rec := Profile.record("complete")
	var note := Profile.debrief_note(rec) if not rec.is_empty() else ""
	show_panel("[center][font_size=26][color=#46f59a]EXTRACTION COMPLETE[/color][/font_size]\n%s %s — recovered[/center]\n\nMission time\t\t%dm %ds\nRounds fired / hits\t%d / %d\nOccupants killed\t\t%d\nOccupants captured\t%d\nUnaccounted for\t\t%d\nTeam casualties\t\t%d\n\n[i]This sortie did not happen. You were never here.[/i]\n\n[color=#9fb0c0]%s[/color]\n\n[center]%s[/center]" % [sp.name, sp.craft, tm / 60, tm % 60, s.shots, s.hits, s.killed, s.captured, s.escaped, s.casualties, note, menu_hint()])
