extends Control
## HUD: compass with the psionic/spotter fix, objective, radio subtitles, weapon and ammo, health and stamina,
## DEW-7 lock and craft systems, interaction prompts, damage and night-vision overlays, pause and debrief.

const NEON := UiKit.NEON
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
const HURT_T := 1.5          # seconds an arc shows where damage came from
var radio_old := {}          # the last subtitle, while it fades
var hit_t := 0.0             # the hit mark: time left, a kill, through the head
var hit_kill := false
var hit_gold := false
var hit_head := false
var hurts: Array = []        # {at, t, k}
var ghost := 1.0             # health just lost, draining behind the bar
var stam_a := 0.35
var slots_t := 0.0           # the weapon slots show this long after a change
var last_w := -1
var last_ammo := 0
var ammo_kick := 0.0
var gap := 12.0              # crosshair
var last_obj := ""
var obj_t := 0.0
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
	font = UiKit.semi()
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
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(UiKit.INK, 0.93); sb.border_color = Color(NEON, 0.45); sb.set_border_width_all(1); sb.border_width_top = 3
	sb.set_corner_radius_all(6); sb.set_content_margin_all(26); sb.shadow_color = Color(0, 0, 0, 0.5); sb.shadow_size = 24
	panel.add_theme_stylebox_override("panel", sb)
	panel_label = RichTextLabel.new()
	panel_label.bbcode_enabled = true
	panel_label.fit_content = true
	for k in ["normal", "bold", "italics", "mono"]: panel_label.add_theme_font_size_override(k + "_font_size", 20)
	for k in ["bold_font", "italics_font", "mono_font"]: panel_label.add_theme_font_override(k, {"bold_font": UiKit.bold(), "italics_font": UiKit.medium(), "mono_font": UiKit.mono()}[k])
	panel.add_child(panel_label)
	panel.visible = false
	add_child(panel)
	tacmap = load("res://scripts/tacmap.gd").new()
	add_child(tacmap)

func radio_line(e: Dictionary) -> void:
	if radio.size() > 0: radio_old = radio
	radio = e
	radio_t = 0.0

func _process(dt: float) -> void:
	radio_t += dt
	var p = G.player
	if p:
		_ease(p, dt)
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
	if panel.visible:   # as tall as its text, in the middle, also after the phone is turned
		var vs := get_viewport_rect().size
		panel.custom_minimum_size.x = minf(620.0, vs.x - 40.0)
		panel.reset_size()
		panel.position = ((vs - panel.size) / 2.0).round()
	queue_redraw()

func _txt(s: String, pos: Vector2, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	UiKit.text(self, font, s, pos, size, col, align, w)

## A round of the player's has hit someone: a mark at the crosshair, red on a kill, gold through the head.
func hit(killed: bool) -> void:
	hit_kill = killed or (hit_kill and hit_t > 0.12)   # a kill is not hidden by the next round of the same burst
	hit_gold = hit_head; hit_head = false
	hit_t = 0.34 if hit_kill else 0.2

## Damage from a place: a red arc round the crosshair points to it for a moment.
func hurt_from(at: Vector3, dmg: float) -> void:
	for h in hurts:
		if h.at.distance_to(at) < 8.0 and h.t > 0.6: h.t = HURT_T; h.k = minf(1.0, h.k + dmg / 40.0); return
	if hurts.size() >= 6: hurts.pop_front()
	hurts.append({"at": at, "t": HURT_T, "k": clampf(dmg / 30.0, 0.45, 1.0)})

## Everything on the HUD that eases rather than jumps.
func _ease(p, dt: float) -> void:
	hit_t = maxf(0.0, hit_t - dt)
	for h in hurts: h.t -= dt
	hurts = hurts.filter(func(h): return h.t > 0.0)
	var hp: float = p.hp / 100.0
	if hp > ghost: ghost = hp
	elif G.t - p.last_hurt > 0.45: ghost = move_toward(ghost, hp, dt * 0.8)
	stam_a = move_toward(stam_a, 0.35 if p.stamina > 99.0 else 1.0, dt * 3.0)
	slots_t = maxf(0.0, slots_t - dt)
	if p.w != last_w: last_w = p.w; slots_t = 2.6; last_ammo = p.ammo[p.w]
	if p.ammo[p.w] != last_ammo: ammo_kick = 1.0 if p.ammo[p.w] < last_ammo else 0.0; last_ammo = p.ammo[p.w]
	ammo_kick = maxf(0.0, ammo_kick - dt * 9.0)
	var g: float = 6.0 + (1.0 - p.ads) * 6.0 + Vector2(p.vel.x, p.vel.z).length() * 1.2 + ammo_kick * 5.0
	gap = lerpf(gap, g, 1.0 - exp(-dt * 18.0))
	var m = G.mission
	if m and m.objective != last_obj: last_obj = m.objective; obj_t = 0.0
	obj_t += dt

func _draw() -> void:
	var p = G.player
	if p == null or G.phase == "menu": return
	var vs := get_viewport_rect().size
	var W := vs.x
	var H := vs.y
	if G.phase == "done":   # the debrief: everything else steps back
		draw_rect(Rect2(0, 0, W, H), Color(UiKit.INK, 0.55)); return
	var ctl = G.controls
	var thumbs: bool = ctl != null and ctl.touch and ctl.hud_touch != null and ctl.hud_touch.visible
	var hz = G.mission.horror if G.mission else null
	_compass(p, W, hz)
	if hz and hz.cam_texture(): _helmet_cam(hz, W)
	_objective(W)
	_radio(W, H, thumbs)
	_vitals(p, H - (165.0 if thumbs and W < H else 0.0))   # above the weapon block on a phone held upright
	# with the touch buttons up, the weapon block moves left of RLD / JUMP so it isn't under a thumb
	var rx := 24.0
	if thumbs:
		var L := minf(H, W / 1.1)
		rx = 0.272 * L + 34.0 * L / 720.0 + 14.0
	var wd: Dictionary = p.wdef()
	if p.gun: _gun_hud(p, W, H, rx)
	else: _weapon(p, wd, W, H, rx, thumbs)
	_tools(p, wd, W, H)
	if p.radm.on: _rad_panel(p, W, H, rx, thumbs)
	_hurt_arcs(p, W, H)
	_crosshair(p, wd, W, H)
	# prompt
	var pr := _prompt(p)
	gun_rect = Rect2()
	if gun_truck(p) or p.gun: _gun_button(p, W, H)
	else:
		_mount_marker(p, W, H)
		if pr != "": _prompt_pill(pr, Vector2(W / 2, H / 2 + 62))
	if debug_txt != "": _txt(debug_txt, Vector2(24, 170), 13, Color(1, 1, 0.6))
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and G.phase != "done" and not get_tree().paused and not (G.main and G.main.paused) and not (ctl and (ctl.touch or ctl.pad_on)):
		_txt("Click to play", Vector2(W / 2 - 100, H / 2 - 30), 20, NEON, HORIZONTAL_ALIGNMENT_CENTER, 200)
	if ctl and ctl.note_t > 0:
		_txt(ctl.note, Vector2(W / 2 - 200, 108), 17, Color(UiKit.PALE, minf(1.0, ctl.note_t / 0.4)), HORIZONTAL_ALIGNMENT_CENTER, 400)
	if G.settings.get("fps", false):
		UiKit.text(self, UiKit.mono(), "%d FPS" % Engine.get_frames_per_second(), Vector2(24, H - 12), 12, UiKit.DIM)

## The compass tape: ticks fade out towards the ends, the fix and the breach point ride under it.
func _compass(p, W: float, hz) -> void:
	var cy := 28.0
	var cw := minf(640.0, W * 0.5)
	var cx := W / 2
	UiKit.band(self, Rect2(cx - cw * 0.56, cy - 17, cw * 1.12, 34), Color(UiKit.INK, 0.5), 0.35)
	var wob: float = sin(G.t * 0.7) * hz.v * 28.0 if hz and hz.on() else 0.0   # psionic distortion: the compass drifts
	var head: float = fposmod(rad_to_deg(-(p.yaw if p.veh == null else p.veh.yaw + p.vyaw)) + wob, 360.0)
	var span := 120.0
	for deg in range(0, 360, 5):
		var off := rad_to_deg(Core.ang_diff(deg_to_rad(deg), deg_to_rad(head)))
		if absf(off) > span / 2: continue
		var x := cx + off / span * cw
		var a := 1.0 - pow(absf(off) / (span / 2), 3.0)
		var major := deg % 45 == 0
		if deg % 15 == 0 and not major: _tape(str(deg), x, cy + 3, 12, Color(UiKit.PALE, 0.8 * a), UiKit.mono())
		draw_line(Vector2(x, cy + (7 if deg % 15 == 0 else 10)), Vector2(x, cy + 14), Color(UiKit.PALE, (0.8 if major else (0.5 if deg % 15 == 0 else 0.28)) * a), 1.5 if major else 1.0, true)
		if major: _tape(["N", "NE", "E", "SE", "S", "SW", "W", "NW"][deg / 45], x, cy + 3, 20 if deg % 90 == 0 else 15, Color(NEON if deg == 0 else (Color.WHITE if deg % 90 == 0 else UiKit.PALE), a), UiKit.bold())
	# where you are looking
	UiKit.plate(self, Rect2(cx - 23, cy + 18, 46, 20), 5, Color(UiKit.INK, 0.72))
	draw_colored_polygon(PackedVector2Array([Vector2(cx, cy + 13), Vector2(cx - 5, cy + 19), Vector2(cx + 5, cy + 19)]), NEON)
	draw_string(UiKit.mono(), Vector2(cx - 23, cy + 33), "%03d" % (roundi(head) % 360), HORIZONTAL_ALIGNMENT_CENTER, 46, 15, Color.WHITE)
	var m = G.mission
	if m and m.fix != Vector3.INF:
		var b := Core.bearing_deg(m.fix.x - p.pos.x, m.fix.z - p.pos.z)
		var dd := rad_to_deg(Core.ang_diff(deg_to_rad(b), deg_to_rad(head)))
		var x := cx + clampf(dd / span, -0.5, 0.5) * cw
		var dist := Vector2(m.fix.x - p.pos.x, m.fix.z - p.pos.z).length()
		if m.fix_label == "HATCH" and m.hatch_dist >= 0:
			# the breach point: the marker leads round the hull, turns green close in, and pulses once the charge can go on
			var close: bool = m.hatch_dist < HATCH_CLOSE
			var hc := NEON if close else UiKit.AMBER
			if m.hatch_reach: hc.a = 0.6 + 0.4 * sin(G.t * 8.0)
			_fix_mark(Vector2(x, cy - 7), 8.0 if close else 6.5, hc, dd / span)
			if close and absf(dd) < 6.0: draw_rect(Rect2(x - 1, cy - 7, 2, 22), hc)   # on the bearing
			var lbl := "HATCH  %d m" % roundi(m.hatch_dist)
			if m.hatch_reach: lbl = "HATCH  ·  IN REACH (%s)" % (G.controls.key_name(KEY_F) if G.controls else "F")
			elif m.hatch_round: lbl = "HATCH  ·  ROUND HULL %d m" % roundi(m.hatch_dist)
			elif close: lbl = "HATCH  %.1f m" % m.hatch_dist
			_txt(lbl, Vector2(x - 130, cy + 57), 18 if close else 16, hc, HORIZONTAL_ALIGNMENT_CENTER, 260)
		else:
			_fix_mark(Vector2(x, cy - 7), 6.5, UiKit.AMBER, dd / span)
			_txt("%s  %d m" % [m.fix_label, dist], Vector2(x - 130, cy + 57), 16, UiKit.AMBER, HORIZONTAL_ALIGNMENT_CENTER, 260)
	if hz:
		for f in hz.false_c:
			if randf() < 0.3: continue
			var fd := rad_to_deg(Core.ang_diff(deg_to_rad(Core.bearing_deg(f.x - p.pos.x, f.z - p.pos.z)), deg_to_rad(head)))
			if absf(fd) <= span / 2: _fix_mark(Vector2(cx + fd / span * cw, cy - 7), 6.0, UiKit.RED, 0.0)

func _tape(s: String, x: float, y: float, size: int, col: Color, f: Font) -> void:
	draw_string(f, Vector2(x - 30, y + 1), s, HORIZONTAL_ALIGNMENT_CENTER, 60, size, Color(0, 0, 0, 0.5 * col.a))
	draw_string(f, Vector2(x - 30, y), s, HORIZONTAL_ALIGNMENT_CENTER, 60, size, col)

## A diamond on the tape; off the end of it (u beyond half the span) an arrow that points the way to turn.
func _fix_mark(at: Vector2, r: float, col: Color, u: float) -> void:
	var pts := PackedVector2Array([at + Vector2(0, -r), at + Vector2(r * 0.8, 0), at + Vector2(0, r), at + Vector2(-r * 0.8, 0)])
	if absf(u) > 0.5:
		var s := signf(u) * r
		pts = PackedVector2Array([at + Vector2(s, 0), at + Vector2(-s * 0.7, -r), at + Vector2(-s * 0.7, r)])
	var dark := PackedVector2Array()
	for q in pts: dark.append(at + (q - at) * 1.35)
	draw_colored_polygon(dark, Color(0, 0, 0, 0.55 * col.a))
	draw_colored_polygon(pts, col)

## Bravo-Two's helmet camera.
func _helmet_cam(hz, W: float) -> void:
	var r := Rect2(W - 344, 70, 320, 180)
	var lost: bool = hz.cam_t > 5.0
	UiKit.plate(self, r.grow(5), 10, Color(UiKit.INK, 0.8), Color(NEON, 0.35))
	if not lost: draw_texture_rect(hz.cam_texture(), r, false, Color(0.85, 1.0, 0.85))
	else:
		draw_rect(r, Color(0.05, 0.05, 0.05))
		for i in 140:
			var g := randf()
			var sx := randf() * (r.size.x - 4)
			draw_rect(Rect2(r.position + Vector2(sx, randf() * (r.size.y - 2)), Vector2(minf(randf_range(4, 40), r.size.x - sx), 2)), Color(g, g, g, 0.8))
	if not lost and fmod(G.t, 1.0) < 0.5: draw_circle(r.position + Vector2(r.size.x - 14, 14), 4, UiKit.RED, true, -1.0, true)
	_txt("BRAVO-2  SIGNAL LOST" if lost else "BRAVO-2  HELMET CAM", r.position + Vector2(10, 20), 15, UiKit.RED if lost else NEON)

func _objective(W: float) -> void:
	var m = G.mission
	if m == null or m.objective == "": return
	var k := Core.sstep(0.0, 0.45, obj_t)            # slides in when it changes, its bar flashing for a moment
	var x := 24.0 - (1.0 - k) * 26.0
	var w := clampf(W * 0.3, 210.0, 340.0)
	var os := 23
	var oh := UiKit.bold().get_multiline_string_size(m.objective, HORIZONTAL_ALIGNMENT_LEFT, w, os).y
	var sub: String = m.objsub
	var sh := UiKit.medium().get_multiline_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, w, 17).y if sub != "" else 0.0
	var y := 62.0
	UiKit.fade(self, Rect2(x - 2, y, w + 60, oh + sh + 12), Color(UiKit.INK, 0.46 * k))
	var fl := maxf(0.0, 1.0 - obj_t / 1.6)
	draw_rect(Rect2(x - 2, y, 3, oh + sh + 12), Color(NEON.lerp(Color.WHITE, fl), k))
	_lines(UiKit.bold(), m.objective, Vector2(x + 11, y + 5), w, os, Color(NEON.lerp(Color.WHITE, fl), k))
	if sub != "": _lines(UiKit.medium(), sub, Vector2(x + 11, y + 6 + oh), w, 17, Color(UiKit.PALE, 0.95 * k))

## Wrapped text from its top-left corner.
func _lines(f: Font, s: String, at: Vector2, w: float, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var o := at + Vector2(0, f.get_ascent(size))
	draw_multiline_string_outline(f, o, s, align, w, size, -1, 4, Color(0, 0, 0, 0.45 * col.a))
	draw_multiline_string(f, o, s, align, w, size, -1, col)

## Radio subtitles: the speaker in their colour, the words in white, in a box that fits them and fades in and out.
func _radio(W: float, H: float, thumbs: bool) -> void:
	var e := radio if radio.size() > 0 else radio_old
	if e.is_empty(): return
	var a := clampf(radio_t * 6.0, 0, 1) if radio.size() > 0 else clampf(1.0 - radio_t * 4.0, 0, 1)
	if a <= 0.0: return
	var role: Dictionary = G.ROLES.get(e.role, {"name": e.role, "col": Color.WHITE})
	var fs := 20
	var f := UiKit.medium()
	var maxw := minf(660.0, W * (0.42 if thumbs else 0.5) if W > H else W - 60.0)
	var w := minf(maxw, UiKit.width(f, e.text, fs) + 2.0)
	var th := f.get_multiline_string_size(e.text, HORIZONTAL_ALIGNMENT_CENTER, maxw, fs).y
	var nm: String = role.name
	var nh := 20.0 if nm != "" else 0.0
	var bh := th + nh + 12.0
	var by := H - 134.0 - bh + (1.0 - a) * 6.0
	if thumbs: by = (126.0 if W > H else 156.0) - (1.0 - a) * 6.0   # the thumbs and the weapon block have the bottom of a phone
	UiKit.band(self, Rect2(W / 2 - w / 2 - 70, by, w + 140, bh), Color(UiKit.INK, 0.62 * a), w / (w + 140))
	if nm != "":
		var nw := UiKit.width(UiKit.bold(), nm.to_upper(), 16)
		UiKit.text(self, UiKit.bold(), nm.to_upper(), Vector2(W / 2 - nw / 2, by + 19), 16, Color(role.col.r, role.col.g, role.col.b, a))
		for s in [-1.0, 1.0]:   # a carrier wave on both sides of the name while the line is on the air
			for i in 4:
				var h := (3.0 + 7.0 * absf(sin(G.t * (9.0 + i * 2.3) + i * 1.7))) if radio.size() > 0 else 2.0
				draw_rect(Rect2(W / 2 + s * (nw / 2 + 9 + i * 5) - 1, by + 13 - h / 2, 2, h), Color(role.col.r, role.col.g, role.col.b, a * (0.8 - i * 0.17)))
	_lines(f, e.text, Vector2(W / 2 - maxw / 2, by + 5 + nh), maxw, fs, Color(UiKit.PALE, a), HORIZONTAL_ALIGNMENT_CENTER)

func _vitals(p, H: float) -> void:
	var low: bool = p.hp < 35
	var col := UiKit.PALE
	if low: col = UiKit.RED.lerp(Color.WHITE, 0.25 + 0.25 * sin(G.t * 7.0))
	UiKit.fade(self, Rect2(14, H - 70, 330, 48), Color(UiKit.INK, 0.42))
	var c := Vector2(34, H - 51)   # a cross
	for v in [Vector2(9, 3), Vector2(3, 9)]: draw_rect(Rect2(c - v, v * 2), col)
	UiKit.text(self, UiKit.bold(), str(ceili(p.hp)), Vector2(49, H - 41), 28, col)
	UiKit.gauge(self, Rect2(96, H - 57, 204, 11), p.hp / 100.0, ghost, col, 10)
	UiKit.gauge(self, Rect2(96, H - 40, 204, 4), p.stamina / 100.0, 0.0, UiKit.AMBER if p.winded else Color(0.55, 0.8, 1.0), 1, stam_a)

## The weapon in hand: its picture, name, rounds and magazine, grenades; the slots show for a moment on a change.
func _weapon(p, wd: Dictionary, W: float, H: float, rx: float, thumbs: bool) -> void:
	var X := W - rx
	UiKit.fade(self, Rect2(X - 300, H - 158, 300 + minf(rx, 14.0), 142), Color(UiKit.INK, 0.46), true)
	var ix := X - (46.0 if thumbs else 0.0)   # clear of the AIM button
	UiKit.icon(self, p.w, Rect2(ix - 143, H - 150, 144, 54), Color(0, 0, 0, 0.6))
	UiKit.icon(self, p.w, Rect2(ix - 144, H - 152, 144, 54), Color(1.25, 1.25, 1.22))
	# < name >: the arrows take a click or a tap
	var nw := UiKit.width(font, wd.name, 18)
	wnext_rect = Rect2(X - 28, H - 91, 28, 24)
	wprev_rect = Rect2(X - 28 - 8 - nw - 8 - 28, H - 91, 28, 24)
	if p.veh == null:
		# drawn, not typed: the web build's font has no arrow glyphs (they showed as empty boxes on phones)
		for k in [-1.0, 1.0]:
			var r: Rect2 = wprev_rect if k < 0 else wnext_rect
			UiKit.plate(self, r, 5, Color(UiKit.PALE, 0.14))
			var c := r.get_center()
			draw_polyline(PackedVector2Array([c + Vector2(-3 * k, -6), c + Vector2(3 * k, 0), c + Vector2(-3 * k, 6)]), Color.WHITE, 2.0, true)
	_txt(wd.name, Vector2(X - 36 - nw, H - 73), 18, Color.WHITE)
	if slots_t > 0.0:
		var a := minf(1.0, slots_t / 0.5)
		var n: int = p.WEAPONS.size()
		for i in n:
			var r := Rect2(ix - (n - i) * 25 + 3, H - 182, 22, 22)
			var on: bool = i == p.w
			UiKit.plate(self, r, 5, Color(NEON, 0.92 * a) if on else Color(UiKit.INK, 0.6 * a))
			draw_string(UiKit.bold(), r.position + Vector2(0, 17), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 22, 16, Color(UiKit.INK, a) if on else Color(UiKit.PALE, 0.8 * a))
	# grenades
	for g in [[UiKit.ICON_FRAG, p.frags, 0.0], [UiKit.ICON_FLASH, p.flashes, 48.0]]:
		var ga := 0.95 if g[1] > 0 else 0.3
		UiKit.icon(self, g[0], Rect2(X - 268 + g[2], H - 60, 30, 30), Color(1, 1, 1, ga))
		_txt(str(g[1]), Vector2(X - 239 + g[2], H - 36), 19, Color(UiKit.PALE, ga))
	if not wd.has("mag"): return
	var am: int = p.ammo[p.w]
	var low: bool = am <= ceili(wd.mag * 0.25)
	var ac := UiKit.RED if am == 0 else (UiKit.AMBER if low else Color.WHITE)
	var rs := "/ %d" % p.reserve[p.w]
	var rw := UiKit.width(UiKit.semi(), rs, 21)
	UiKit.text(self, UiKit.semi(), rs, Vector2(X - rw, H - 34), 21, UiKit.DIM if p.reserve[p.w] > 0 else UiKit.RED)
	var big := 40 + int(ammo_kick * 3.0)
	if p.reload_t > 0:
		# how far the reload is, round a turning ring
		var c := Vector2(X - rw - 26, H - 45)
		var k := clampf(1.0 - p.reload_t / float(wd.rt), 0.0, 1.0)
		draw_arc(c, 13, 0, TAU, 40, Color(0, 0, 0, 0.55), 5.0, true)
		draw_arc(c, 13, -PI / 2, -PI / 2 + TAU * k, 40, NEON, 3.5, true)
		_txt("RELOADING", c + Vector2(-90, 6), 15, NEON)
	else:
		var aw := UiKit.width(UiKit.bold(), str(am), big)
		UiKit.text(self, UiKit.bold(), str(am), Vector2(X - rw - 8 - aw, H - 34), big, ac)
	# a tick for every round in the magazine
	var n2: int = wd.mag
	var step := minf(7.0, 132.0 / n2)
	var loaded: bool = p.reload_t <= 0
	for i in n2:
		var full: bool = loaded and i < am
		draw_rect(Rect2(X - (i + 1) * step + 1.4, H - 27, step - 1.4, 6), Color(ac, 0.95) if full else Color(UiKit.PALE, 0.18))

## The DEW-7 against the craft, the LD-3 designator, and the marksman scope's readout.
func _tools(p, wd: Dictionary, W: float, H: float) -> void:
	var c = G.craft
	if c and c.summon <= 0 and c.state == "flying" and (wd.id == "emitter" or c.dis > 0):
		var bx := W / 2 - 150.0
		var by := H - 88.0
		UiKit.band(self, Rect2(bx - 60, by - 26, 420, 44), Color(UiKit.INK, 0.5), 0.6)
		UiKit.gauge(self, Rect2(bx, by, 300, 9), 1.0 - c.dis / 100.0, 0.0, Color(c.S.light.r, c.S.light.g, c.S.light.b, 0.95), 20)
		_txt("CRAFT SYSTEMS  %d%%" % roundi(100 - c.dis), Vector2(bx, by - 8), 16, Color.WHITE)
		if p.beam_on: _txt("LOCK" if p.on_target else "NO LOCK", Vector2(bx + 200, by - 8), 16, NEON if p.on_target else UiKit.RED, HORIZONTAL_ALIGNMENT_RIGHT, 100)
	if wd.id == "designator":
		var dy := H - 116.0 if c and c.dis > 0 and c.state == "flying" else H - 88.0
		var t := "HOLD THE LASER ON THE CRAFT"
		var col := UiKit.PALE
		if p.strike_t >= 0: t = "ARRAY FIRING"; col = Color(0.5, 0.8, 1.0)
		elif p.des_cool > 0: t = "ARRAY RECHARGING  %d s" % ceili(p.des_cool); col = UiKit.AMBER
		elif p.des > 0: t = "PAINTING  %d%%" % roundi(p.des / 3.0 * 100.0); col = NEON if p.des_on_target else UiKit.AMBER
		_txt(t, Vector2(W / 2 - 200, dy), 17, col, HORIZONTAL_ALIGNMENT_CENTER, 400)
		if p.des > 0: UiKit.gauge(self, Rect2(W / 2 - 100, dy + 7, 200, 6), p.des / 3.0, 0.0, col, 12)
	# magnification and laser range under the lens
	if wd.id == "dmr" and p.veh == null and p.gun == null and p.ads > SCOPE_UP[1]:
		var mag := tan(deg_to_rad(float(G.settings.get("fov", p.BASE_FOV)) / 2.0)) / tan(deg_to_rad(wd.ads_fov / 2.0))
		var rt := "RNG ----" if range_m < 0 else "RNG %d m" % roundi(range_m)
		UiKit.text(self, UiKit.mono(), "%.1fx   %s" % [mag, rt], Vector2(W / 2 - 150, H * 0.94 + 24), 16, Color(0.85, 0.95, 0.88, 0.9), HORIZONTAL_ALIGNMENT_CENTER, 300)

## Which way the damage came from, as arcs round the middle of the view.
func _hurt_arcs(p, W: float, H: float) -> void:
	if p.dead or p.cam == null: return
	var c := Vector2(W, H) / 2.0
	var R := minf(W, H) * 0.23
	var b: Basis = p.cam.global_basis
	for h in hurts:
		var d: Vector3 = h.at - p.cam.global_position
		var fw := Vector2(-b.z.x, -b.z.z)
		var a := fw.angle_to(Vector2(d.x, d.z)) - PI / 2
		var k: float = minf(1.0, h.t / (HURT_T * 0.6)) * h.k
		var out := PackedVector2Array(); var ins := PackedVector2Array()
		for i in 25:   # a crescent: thick in the middle, a point at each end
			var u := i / 24.0
			var e := Vector2.from_angle(a - 0.32 + 0.64 * u)
			var th := 13.0 * (1.0 - pow(absf(u - 0.5) * 2.0, 2.0)) + 0.4
			out.append(c + e * (R + th)); ins.append(c + e * R)
		ins.reverse(); out.append_array(ins)
		draw_colored_polygon(out, Color(1.0, 0.2, 0.13, 0.78 * k))
		out.append(out[0])
		draw_polyline(out, Color(1.0, 0.2, 0.13, 0.5 * k), 1.0, true)

func _crosshair(p, wd: Dictionary, W: float, H: float) -> void:
	var cc := Vector2(W, H) / 2.0
	if p.veh == null and p.gun == null and not p.dead:
		# fades as the sights come up; the knife and the tools keep a dot
		var a := 1.0 - Core.sstep(0.35, 0.7, p.ads) if wd.id in ["carbine", "dmr", "pistol"] else 1.0
		if a > 0.01:
			if wd.has("mag"):
				for o in [1.0, 0.0]:   # dark edge first, then the white bars
					var col := Color(0, 0, 0, 0.45 * a) if o > 0.0 else Color(1, 1, 1, 0.95 * a)
					for v in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
						var h: Vector2 = Vector2(4, 1) if v.y == 0 else Vector2(1, 4)
						draw_rect(Rect2(cc + v * (gap + 4) - h, h * 2.0).grow(o), col)
			else:
				draw_circle(cc, 3.2, Color(0, 0, 0, 0.4), true, -1.0, true)
				draw_circle(cc, 1.9, Color(1, 1, 1, 0.92), true, -1.0, true)
	if hit_t > 0.0:
		var k := hit_t / (0.34 if hit_kill else 0.2)
		var col := UiKit.RED if hit_kill else (UiKit.AMBER if hit_gold else Color.WHITE)
		var r0 := (7.0 if hit_kill else 6.0) + (1.0 - k) * 4.0
		var r1 := r0 + (11.0 if hit_kill else 7.0)
		for v in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var d: Vector2 = v.normalized()
			draw_line(cc + d * (r0 - 1), cc + d * (r1 + 1), Color(0, 0, 0, 0.45 * k), 4.5, true)
			draw_line(cc + d * r0, cc + d * r1, Color(col, k), 2.2, true)

## "[F] open blast door   ·   more" as a key cap and words on a dark band.
func _prompt_pill(s: String, c: Vector2) -> void:
	var key := ""
	var rest := s
	if s.begins_with("["):
		var e := s.find("]")
		key = s.substr(1, e - 1); rest = s.substr(e + 1).strip_edges()
	var fs := 20
	var kh := 26.0
	var kw := maxf(kh, UiKit.width(UiKit.bold(), key, int(kh * 0.68)) + kh * 0.5) if key != "" else 0.0
	var tw := UiKit.width(font, rest, fs)
	var room := get_viewport_rect().size.x - 60.0
	if kw + 10 + tw > room: fs = int(fs * room / (kw + 10 + tw)); tw = UiKit.width(font, rest, fs)
	var w := kw + (10.0 if key != "" else 0.0) + tw
	var x := c.x - w / 2
	UiKit.band(self, Rect2(x - 50, c.y - 19, w + 100, 38), Color(UiKit.INK, 0.6), w / (w + 100))
	if key != "": UiKit.cap(self, key, Vector2(x, c.y - kh / 2), kh)
	_txt(rest, Vector2(x + w - tw, c.y + fs * 0.35), fs, Color.WHITE)

## RAD-7 readout and tracker dial (radDial() in 06_game.js): dose rate, bar, bearing wedge to the hottest untagged source.
func _rad_panel(p, W: float, H: float, rx: float, thumbs: bool) -> void:
	var r: Dictionary = p.radm
	var k: float = r.k
	var col := Color(1.0, 0.31, 0.19) if k > 0.75 else (Color(1.0, 0.69, 0.19) if k > 0.4 else Color(0.35, 1.0, 0.56))
	var bx := 24.0 if thumbs else W - rx - 250.0     # on a phone it sits over the stick's side, clear of the buttons
	var by := H - (304.0 if thumbs else 410.0)
	UiKit.plate(self, Rect2(bx, by, 250, 220), 12, Color(UiKit.INK, 0.74), Color(col, 0.35))
	var v: float = r.v
	_txt("RAD-7", Vector2(bx + 14, by + 23), 17, UiKit.DIM)
	UiKit.text(self, UiKit.mono(), ("%.2f" % v) if v < 10 else (("%.1f" % v) if v < 100 else str(roundi(v))), Vector2(bx + 100, by + 25), 23, col, HORIZONTAL_ALIGNMENT_RIGHT, 136)
	UiKit.gauge(self, Rect2(bx + 14, by + 32, 220, 6), k, 0.0, col, 22)
	var cx := Vector2(bx + 125, by + 118)
	var R := 62.0
	draw_arc(cx, R, 0, TAU, 48, Color(0.91, 0.89, 0.81, 0.25), 1.5, true)
	for i in 24:
		var a := i / 24.0 * TAU
		var l := 12.0 if i % 6 == 0 else 6.0
		draw_line(cx + Vector2(sin(a), -cos(a)) * R, cx + Vector2(sin(a), -cos(a)) * (R - l), Color(0.91, 0.89, 0.81, 0.25), 1.5, true)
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
	_txt(txt, Vector2(bx + 8, by + 209), 14, Color(0.91, 0.89, 0.81), HORIZONTAL_ALIGNMENT_CENTER, 234)

## On the .50: the gun's name, the heat gauge, a ring sight and what the driver is doing.
func _gun_hud(p, W: float, H: float, rx: float) -> void:
	var g: Gun50 = p.gun.gun50
	var nm := "M2 .50 CAL"
	var nw := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	_txt(nm, Vector2(W - rx - nw, H - 72), 22, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, nw + 4)
	var hc := Color(1, 0.3, 0.2) if g.hot else (Color(1, 0.7, 0.3) if g.heat > 0.6 else NEON)
	UiKit.gauge(self, Rect2(W - rx - 204, H - 42, 200, 9), g.heat, 0.0, hc, 16)
	_txt("OVERHEATED" if g.hot else "BARREL HEAT", Vector2(W - rx - 200, H - 49), 15, hc)
	var cc := Vector2(W / 2, H / 2)
	var hip: float = clampf(1.0 - p.ads * 1.6, 0.0, 1.0)   # the ring fades as the iron sights come up: they are the aim
	if hip > 0.0:
		var sp := 14.0 + absf(p.gun.speed) * 2.0
		draw_arc(cc, sp, 0, TAU, 40, Color(1, 1, 1, 0.75 * hip), 1.5, true)
		draw_circle(cc, 1.6, Color(1, 1, 1, 0.9 * hip))
		for v_ in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1)]:
			draw_line(cc + v_ * (sp + 4), cc + v_ * (sp + 14), Color(1, 1, 1, 0.75 * hip), 1.5, true)
	if p.ads > 0.6:
		# a soft dark edge round the view, and the range to what the post is on, set off to the lower right
		var va: float = (p.ads - 0.6) / 0.4
		for i in 6:
			var r := maxf(W, H) * (0.62 + i * 0.05)
			draw_arc(cc, r, 0, TAU, 64, Color(0, 0, 0, 0.09 * va), maxf(W, H) * 0.05)
		var rg := "RANGE ---- m" if p.gun_range < 0 else "RANGE %d m" % int(round(p.gun_range))
		_txt(rg, cc + Vector2(60, 70), 16, Color(NEON, 0.85 * va))
		_txt("x%.1f" % Gun50.ADS_ZOOM, cc + Vector2(60, 88), 14, Color(0.9, 0.9, 0.9, 0.6 * va))
	var r = p.gun.run
	var st: String = r.label() if r else ""
	var ctl = G.controls
	var how := "Hold FIRE to shoot   ·   AIM for the sights" if ctl and ctl.touch else ("RT fire   ·   LT sights   ·   Y get off the gun" if ctl and ctl.pad_used else "Hold LMB to fire   ·   RMB sights   ·   [F] get off the gun")
	if p.ads > 0.5: st = ""; how = ""   # keep the sight picture clean
	_txt(st, Vector2(W / 2 - 250, H / 2 + 60), 18, NEON, HORIZONTAL_ALIGNMENT_CENTER, 500)
	_txt(how, Vector2(W / 2 - 250, H / 2 + 82), 16, Color(0.9, 0.9, 0.9, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 500)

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
	var fs := int(20 * u)
	var tw := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var bw := (tw + 180.0 * u) if not on_gun else (tw + 70.0 * u)
	var bh := (58.0 if not on_gun else 40.0) * u
	var cy := H * (0.66 if H >= 600 else 0.80)   # under the crosshair, below the subtitle bar on a phone held sideways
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
		_txt(sub, Vector2(tx, cy + fs * 0.05 + 15 * u), int(15 * u), Color(0.85, 0.9, 0.86, 0.85))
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
	_txt(".50 CAL  %d m" % roundi(bd), o + Vector2(-70, -20), 17, Color(NEON, a), HORIZONTAL_ALIGNMENT_CENTER, 140)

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
	var row := func(k: String, v: String) -> String: return "[cell][color=#a5b0ae]%s[/color][/cell][cell padding=70,0,0,0][right][font=res://fonts/BarlowCondensed-SemiBold.ttf]%s[/font][/right][/cell]" % [k, v]
	var acc := " (%d%%)" % roundi(100.0 * s.hits / s.shots) if s.shots > 0 else ""
	var rows: String = row.call("Mission time", "%d min %02d s" % [tm / 60, tm % 60]) + row.call("Rounds fired / hits", "%d / %d%s" % [s.shots, s.hits, acc]) \
		+ row.call("Occupants killed", str(s.killed)) + row.call("Occupants captured", str(s.captured)) \
		+ row.call("Unaccounted for", str(s.escaped)) + row.call("Team casualties", str(s.casualties))
	show_panel("[center][font_size=38][b][color=#5cf2a3]EXTRACTION COMPLETE[/color][/b][/font_size]\n[font_size=22]%s %s recovered[/font_size]\n\n[table=2]%s[/table]\n\n[color=#a5b0ae]This sortie did not happen. You were never here.[/color]\n%s\n\n[b]%s[/b][/center]" % [sp.name, sp.craft, rows, note, menu_hint()])
