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
## Inside this many metres of a 4x4 whose .50 is free, a marker over its tailgate shows where to stand for the button.
const MOUNT_MARK_R := 16.0
const HATCH_CLOSE := 25.0   # compass HATCH marker turns green with decimetres inside this many metres
## Marksman scope: the overlay fades the tube in over this stretch of the aim (0 hip .. 1 fully aimed), and the
## laser range readout under the lens reaches out to SCOPE_RANGE metres.
const SCOPE_UP := [0.55, 0.92]
const SCOPE_RANGE := 1200.0
var range_t := 0.0
var range_m := -1.0
var gun_rect := Rect2()      # the on-screen "Use mounted .50 cal gun" / "Leave the gun" button, empty when not shown

## A click on the weapon arrows while the mouse is free (paused-out, or before the first click captures it).
func _input(e: InputEvent) -> void:
	# the .50 cal button takes a click whenever the mouse is free (touch goes through Controls.TouchHud)
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and e.device != InputEvent.DEVICE_ID_EMULATION \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and gun_press(e.position):
		get_viewport().set_input_as_handled(); return
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and G.player and G.player.veh == null and not (G.main and G.main.paused):
		if e.device != InputEvent.DEVICE_ID_EMULATION and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			if wprev_rect.has_point(e.position): G.player.cycle(-1); get_viewport().set_input_as_handled()
			elif wnext_rect.has_point(e.position): G.player.cycle(1); get_viewport().set_input_as_handled()

func _ready() -> void:
	# anchors AND offsets: set_anchors_preset alone, called once the node is in the tree, keeps the old (empty) rect,
	# which left the HUD 0x0 and the full-screen overlay (scope, night vision, damage, shellshock, flashbang) unseen
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = ThemeDB.fallback_font
	G.hud = self
	overlay = ColorRect.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov_mat = ShaderMaterial.new()
	ov_mat.shader = load("res://shaders/overlay.gdshader")
	overlay.material = ov_mat
	overlay.show_behind_parent = true   # under the HUD's own text and gauges, over the 3D view
	overlay.visible = false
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
		var hurt: float = p.hurt_flash + (1.0 - p.hp / 100.0) * 0.5
		var white: float = p.whiteout * (0.25 if G.settings.get("flashSafe", false) else 1.0)
		var dread: float = G.mission.horror.distort() if G.mission and G.mission.horror else 0.0
		ov_mat.set_shader_parameter("hurt", hurt)
		ov_mat.set_shader_parameter("nv", 1.0 if p.nv else 0.0)
		ov_mat.set_shader_parameter("time_s", G.t)
		var sid: String = p.wdef().id
		var scoped: bool = (sid == "dmr" or sid == "designator") and p.veh == null and p.gun == null and not p.dead
		var scope: float = Core.sstep(SCOPE_UP[0], SCOPE_UP[1], p.ads) if scoped else 0.0
		ov_mat.set_shader_parameter("white", white)
		ov_mat.set_shader_parameter("ring", p.ear)
		ov_mat.set_shader_parameter("beat", p.beat * p.ear)
		ov_mat.set_shader_parameter("dread", dread)
		# the overlay copies the whole screen, so it only runs while something is on it
		overlay.visible = scope > 0.01 or p.nv or hurt > 0.01 or white > 0.01 or p.ear > 0.01 or dread > 0.01
		ov_mat.set_shader_parameter("scope", scope)
		ov_mat.set_shader_parameter("scope_kind", 1 if sid == "dmr" else 0)
		ov_mat.set_shader_parameter("scope_off", p.scope_eye())
		ov_mat.set_shader_parameter("scope_lit", 1.0 if G.world and G.world.is_night() else 0.0)
		if scope > 0.9 and sid == "dmr":
			range_t -= dt
			if range_t <= 0:
				range_t = 0.15
				var cam: Camera3D = p.cam
				var hit: Dictionary = p.shoot_ray(cam.global_position, -cam.global_basis.z, SCOPE_RANGE)
				var d: float = hit.point.distance_to(cam.global_position)
				for tm in G.team:   # the laser ranges friendlies too (the rifle's own ray skips them)
					var th: Array = tm.ray_hit(cam.global_position, -cam.global_basis.z, d)
					if th.size() > 0: d = minf(d, th[0])
				range_m = d if d < SCOPE_RANGE - 1.0 else -1.0
		else: range_t = 0.0
	else: overlay.visible = false
	queue_redraw()

func _txt(s: String, pos: Vector2, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	draw_string_outline(font, pos, s, align, w, size, 4, Color(0, 0, 0, 0.6))
	draw_string(font, pos, s, align, w, size, col)

func _draw() -> void:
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
		var dist := Vector2(m.fix.x - p.pos.x, m.fix.z - p.pos.z).length()
		if m.fix_label == "HATCH" and m.hatch_dist >= 0:
			# the breach point: the marker leads round the hull, turns green close in, and pulses once the charge can go on
			var close: bool = m.hatch_dist < HATCH_CLOSE
			var hc := NEON if close else Color(1.0, 0.75, 0.2)
			var sz := 9.0 if close else 7.0
			if m.hatch_reach: hc.a = 0.6 + 0.4 * sin(G.t * 8.0)
			draw_colored_polygon(PackedVector2Array([Vector2(x, cy - 14), Vector2(x - sz, cy - 16 - sz * 1.4), Vector2(x + sz, cy - 16 - sz * 1.4)]), hc)
			if close and absf(rad_to_deg(dd)) < 6.0: draw_rect(Rect2(x - 1, cy - 14, 2, 30), hc)   # on the bearing
			var lbl := "HATCH %dm" % roundi(m.hatch_dist)
			if m.hatch_reach: lbl = "HATCH · IN REACH (F)"
			elif m.hatch_round: lbl = "HATCH · ROUND HULL %dm" % roundi(m.hatch_dist)
			elif close: lbl = "HATCH %.1fm" % m.hatch_dist
			_txt(lbl, Vector2(x - 110, cy + 54), 15 if close else 13, hc, HORIZONTAL_ALIGNMENT_CENTER, 220)   # under the bar: above it is off screen
		else:
			draw_colored_polygon(PackedVector2Array([Vector2(x, cy - 14), Vector2(x - 7, cy - 24), Vector2(x + 7, cy - 24)]), Color(1.0, 0.75, 0.2))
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
	# marksman scope readout: magnification and laser range under the lens
	if wd.id == "dmr" and p.veh == null and p.gun == null and p.ads > SCOPE_UP[1]:
		var lr := H * 0.44
		var mag := tan(deg_to_rad(float(G.settings.get("fov", p.BASE_FOV)) / 2.0)) / tan(deg_to_rad(wd.ads_fov / 2.0))
		var rt := "RNG ----" if range_m < 0 else "RNG %d m" % roundi(range_m)
		_txt("%.1fx   %s" % [mag, rt], Vector2(W / 2 - 150, H / 2 + lr + 26), 14, Color(0.85, 0.9, 0.85, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 300)
	# crosshair
	if p.veh == null and p.gun == null and not (p.ads > 0.6 and wd.id in ["carbine", "dmr"]):
		var g: float = 6.0 + (1.0 - p.ads) * 6.0 + Vector2(p.vel.x, p.vel.z).length() * 1.2
		var cc := Vector2(W / 2, H / 2)
		for v in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			draw_line(cc + v * g, cc + v * (g + 7), Color(1, 1, 1, 0.8), 1.5)
	# prompt
	var pr := _prompt(p)
	gun_rect = Rect2()
	if gun_truck(p) or p.gun: _gun_button(p, W, H)
	else:
		_mount_marker(p, W, H)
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
	var hip: float = clampf(1.0 - p.ads * 1.6, 0.0, 1.0)   # the ring fades as the iron sights come up: they are the aim
	if hip > 0.0:
		var sp := 14.0 + absf(p.gun.speed) * 2.0
		draw_arc(cc, sp, 0, TAU, 40, Color(1, 1, 1, 0.75 * hip), 1.5)
		draw_circle(cc, 1.6, Color(1, 1, 1, 0.9 * hip))
		for v_ in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1)]:
			draw_line(cc + v_ * (sp + 4), cc + v_ * (sp + 14), Color(1, 1, 1, 0.75 * hip), 1.5)
	if p.ads > 0.6:
		# a soft dark edge round the view, and the range to what the post is on, set off to the lower right
		var va: float = (p.ads - 0.6) / 0.4
		for i in 6:
			var r := maxf(W, H) * (0.62 + i * 0.05)
			draw_arc(cc, r, 0, TAU, 64, Color(0, 0, 0, 0.09 * va), maxf(W, H) * 0.05)
		var rg := "RANGE ---- m" if p.gun_range < 0 else "RANGE %d m" % int(round(p.gun_range))
		_txt(rg, cc + Vector2(60, 70), 13, Color(NEON, 0.85 * va))
		_txt("x%.1f" % Gun50.ADS_ZOOM, cc + Vector2(60, 88), 11, Color(0.9, 0.9, 0.9, 0.6 * va))
	var r = p.gun.run
	var st: String = r.label() if r else ""
	var ctl = G.controls
	var how := "Hold FIRE to shoot   ·   AIM for the sights" if ctl and ctl.touch else ("RT fire   ·   LT sights   ·   Y get off the gun" if ctl and ctl.pad_used else "Hold LMB to fire   ·   RMB sights   ·   [F] get off the gun")
	if p.ads > 0.5: st = ""; how = ""   # keep the sight picture clean
	_txt(st, Vector2(W / 2 - 250, H / 2 + 60), 15, NEON, HORIZONTAL_ALIGNMENT_CENTER, 500)
	_txt(how, Vector2(W / 2 - 250, H / 2 + 82), 13, Color(0.9, 0.9, 0.9, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 500)

## The 4x4 whose .50 the player can take right now (standing at its tailgate), or null.
func gun_truck(p) -> Node3D:
	var m = G.mission
	if m == null or p == null or p.veh or p.gun: return null
	for v in m.trucks:
		if m.can_gun(v): return v
	return null

## A press on the .50 cal button (screen position): mounts the gun, or leaves it. True when it was the button.
func gun_press(at: Vector2) -> bool:
	var p = G.player
	if p == null or G.mission == null or gun_rect.size == Vector2.ZERO or not gun_rect.grow(10).has_point(at): return false
	if p.gun: G.mission.gun_off()
	else:
		var v := gun_truck(p)
		if v == null: return false
		G.mission.gun_on(v)
	gun_rect = Rect2()
	return true

## The button itself: a big pill under the crosshair with a drawn M2 silhouette, the action and the key for this device.
## Standing at the tailgate it reads "USE MOUNTED .50 CAL GUN" and pulses; on the gun a small "LEAVE GUN" sits low.
func _gun_button(p, W: float, H: float) -> void:
	var ctl = G.controls
	var touch: bool = ctl != null and ctl.touch
	var pad: bool = ctl != null and ctl.pad_used
	var key := "TAP" if touch else ("Y" if pad else (ctl.key_name(KEY_F) if ctl else "F"))
	var on_gun: bool = p.gun != null
	var u := clampf(minf(W, H) / 720.0, 0.75, 1.6)
	var title := "LEAVE GUN" if on_gun else "USE MOUNTED .50 CAL GUN"
	var sub := "" if on_gun else ("tap to man the gun" if touch else ("press Y to man the gun" if pad else "press %s to man the gun" % key))
	var fs := int(17 * u)
	var tw := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var bw := (tw + 180.0 * u) if not on_gun else (tw + 70.0 * u)
	var bh := (58.0 if not on_gun else 40.0) * u
	var cy := H * (0.66 if H >= 600 else 0.77)   # under the crosshair, below the subtitle bar on a phone held sideways
	if on_gun: cy = H * 0.86
	if touch and on_gun: cy = H - bh * 0.5 - 10.0 * u   # bottom centre: clear of the stick, the fire cluster and the objective
	# on a touch screen, a little left of centre keeps it off the weapon panel and the button cluster
	var cx := W * (0.45 if touch and not on_gun else 0.5)
	gun_rect = Rect2(cx - bw / 2, cy - bh / 2, bw, bh)
	var pulse := 0.5 + 0.5 * sin(G.t * 4.2)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.05, 0.04, 0.78)
	sb.set_corner_radius_all(int(bh / 2))
	sb.set_border_width_all(int(2 * u) if on_gun else int(lerpf(2.0, 3.5, pulse) * u))
	sb.border_color = Color(NEON, 0.55) if on_gun else Color(NEON, lerpf(0.55, 1.0, pulse))
	draw_style_box(sb, gun_rect)
	# key cap on the left
	var kc := Vector2(gun_rect.position.x + bh / 2, cy)
	var kr := bh * 0.34
	draw_circle(kc, kr, Color(NEON, 0.9))
	var kfs := int((14.0 if key.length() == 1 else 10.0) * u)
	var kw := font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, kfs).x
	draw_string(font, kc + Vector2(-kw / 2, kfs * 0.36), key, HORIZONTAL_ALIGNMENT_LEFT, -1, kfs, Color(0.02, 0.05, 0.04))
	var tx := kc.x + kr + 12 * u
	if not on_gun:
		# an M2 on its pintle: barrel, receiver, spade grips
		var gx := gun_rect.end.x - 40 * u
		var gc := Color(0.93, 0.91, 0.84, 0.9)
		draw_line(Vector2(gx - 28 * u, cy - 6 * u), Vector2(gx + 6 * u, cy - 6 * u), gc, 2.5 * u)
		draw_rect(Rect2(gx + 4 * u, cy - 11 * u, 18 * u, 10 * u), gc)
		draw_line(Vector2(gx + 22 * u, cy - 9 * u), Vector2(gx + 28 * u, cy - 4 * u), gc, 2.0 * u)
		draw_line(Vector2(gx + 12 * u, cy - 1 * u), Vector2(gx + 12 * u, cy + 12 * u), gc, 2.5 * u)
		draw_line(Vector2(gx + 5 * u, cy + 12 * u), Vector2(gx + 19 * u, cy + 12 * u), gc, 2.5 * u)
		_txt(title, Vector2(tx, cy + fs * 0.05), fs, Color.WHITE)
		_txt(sub, Vector2(tx, cy + fs * 0.05 + 15 * u), int(12 * u), Color(0.85, 0.9, 0.86, 0.85))
	else:
		_txt(title, Vector2(tx, cy + fs * 0.36), fs, Color.WHITE)

## On the way to a 4x4 with a free .50: an M2 icon, a chevron and the distance over the nearest tailgate in view.
func _mount_marker(p, W: float, H: float) -> void:
	var m = G.mission
	if m == null or p.gun or p.veh or p.dead: return
	var cam: Camera3D = p.cam
	var best = null
	var bd := MOUNT_MARK_R
	var sp := Vector2.ZERO
	for v in m.trucks:
		if not m.gun_free(v): continue
		var d: float = p.pos.distance_to(v.rear_step())
		var wp: Vector3 = v.rear_step() + Vector3(0, 3.0, 0)
		if d >= bd or cam.is_position_behind(wp): continue
		var s2 := cam.unproject_position(wp)
		if not Rect2(Vector2.ZERO, Vector2(W, H)).has_point(s2): continue
		bd = d; best = v; sp = s2
	if best == null: return
	var a := clampf((MOUNT_MARK_R - bd) / 4.0, 0.0, 1.0) * 0.9
	var col := Color(NEON, a)
	var o := sp + Vector2(0, -30 + sin(G.t * 3.0) * 3.0)
	draw_line(o + Vector2(-30, -6), o + Vector2(4, -6), col, 2.5)       # an M2: barrel, receiver, grips, pintle
	draw_rect(Rect2(o + Vector2(2, -11), Vector2(20, 11)), col)
	draw_line(o + Vector2(22, -9), o + Vector2(28, -4), col, 2.0)
	draw_line(o + Vector2(12, 0), o + Vector2(12, 12), col, 2.5)
	draw_line(o + Vector2(4, 12), o + Vector2(20, 12), col, 2.0)
	draw_colored_polygon(PackedVector2Array([o + Vector2(-10, 22), o + Vector2(10, 22), o + Vector2(0, 32)]), col)
	_txt(".50 CAL  %d m" % roundi(bd), o + Vector2(-70, -20), 14, Color(NEON, a), HORIZONTAL_ALIGNMENT_CENTER, 140)

func _prompt(p) -> String:
	var m = G.mission
	if m == null: return ""
	var ctl = G.controls
	var f := "[%s]" % (ctl.key_name(KEY_F) if ctl else "F")   # the interact key / button on the device in use
	if p.veh and p.veh.get("gun_crew") and not p.veh.gun_crew.get_meta("boarding", false):
		var nm: String = G.ROLES.get(p.veh.gun_crew.role, {"name": "Bravo"}).name
		var g50: Gun50 = p.veh.gun50
		return f + " get out   ·   %s on the .50%s" % [nm, (" — FIRING" if G.t - g50.last_shot < 0.4 else "")]
	if p.veh:
		if ctl and ctl.touch: return f + " get out   ·   stick to drive"
		if ctl and ctl.pad_used: return f + " get out   ·   RT throttle   LT brake / reverse   left stick steer   A handbrake"
		return f + " get out   ·   %s/%s throttle   %s/%s steer   %s brake" % [ctl.key_name(KEY_W), ctl.key_name(KEY_S), ctl.key_name(KEY_A), ctl.key_name(KEY_D), ctl.key_name(KEY_SPACE)] if ctl else "[F] get out   ·   W/S throttle   A/D steer   Space brake"
	if p.gun: return ""
	if G.world.bunker and G.world.bunker.can_open(p.pos): return f + " open blast door"
	for v in m.trucks + m.parked:
		if m.trucks.has(v) and m.can_gun(v): return f + " man the .50 cal"
		if not v.ai and (p.pos.distance_to(v.driver_door()) < 3.0 or p.pos.distance_to(v.pos) < 3.2): return f + " drive"
	if G.wreck.has("pos") and G.craft:
		if not m.hatch_open and m.charge_t < 0 and G.craft.near_hatch(p.pos): return f + " place breaching charge"
		if m.item and m.item.visible and p.pos.distance_to(m.item.global_position) < 3.0: return f + " tag: " + str(m.item.get_meta("name"))
		for a in G.aliens:
			if not a.dead and not a.captured and not a.hidden and p.pos.distance_to(a.pos) < 2.5 and (a.beh == "plead" or a.beh == "playdead" or a.hp < a.hp_max * 0.35):
				return f + " restrain"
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
	if ctl and ctl.pad_used: return "Press A for the main menu"
	return "Press Enter or click for the main menu"

func debrief() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var s := G.stats
	var tm := int(G.t - s.start)
	var sp: Dictionary = Core.SPECIES[s.species]
	var rec := Profile.record("complete")
	var note := Profile.debrief_note(rec) if not rec.is_empty() else ""
	show_panel("[center][font_size=26][color=#46f59a]EXTRACTION COMPLETE[/color][/font_size]\n%s %s — recovered[/center]\n\nMission time\t\t%dm %ds\nRounds fired / hits\t%d / %d\nOccupants killed\t\t%d\nOccupants captured\t%d\nUnaccounted for\t\t%d\nTeam casualties\t\t%d\n\n[i]This sortie did not happen. You were never here.[/i]\n\n[color=#9fb0c0]%s[/color]\n\n[center]%s[/center]" % [sp.name, sp.craft, tm / 60, tm % 60, s.shots, s.hits, s.killed, s.captured, s.escaped, s.casualties, note, menu_hint()])
