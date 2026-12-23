extends Control
## Tactical map (M / Back / touch MAP), as buildMapImage() + drawMap() in 07_ui.js: shaded terrain, grid, road and trails,
## landmarks, the predicted impact cone, the psionic assets' last fix, crash site, LZ, vehicles, team and the player arrow.

## The ground is drawn by shaders/tacmap.gdshader from the height and colour fields themselves; the rest is drawn over it.
var base: ColorRect
var opened := 0.0       # seconds since it was opened: it comes up with a short fade
const CELLS := 8
const INSET := 26.0     # room round the sheet for the grid letters

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	base = ColorRect.new()
	base.show_behind_parent = true
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	base.material = ShaderMaterial.new()
	base.material.shader = load("res://shaders/tacmap.gdshader")
	add_child(base)

## The height and colour fields as they are now (the crash scar is in them), handed to the shader when the map is opened.
func _survey() -> void:
	var im := Image.create_from_data(Core.NV, Core.NV, false, Image.FORMAT_RF, Core.H.to_byte_array())
	im.convert(Image.FORMAT_RH)      # half floats: every phone can filter them
	base.material.set_shader_parameter("hgt", ImageTexture.create_from_image(im))
	if Core.COLMAP: base.material.set_shader_parameter("col", ImageTexture.create_from_image(Core.COLMAP))
	base.material.set_shader_parameter("half_m", Core.HALF)
	base.material.set_shader_parameter("cells", float(CELLS))
	var lo := INF; var hi := -INF
	for i in range(0, Core.H.size(), 97): lo = minf(lo, Core.H[i]); hi = maxf(hi, Core.H[i])
	base.material.set_shader_parameter("step_m", 2.0 if hi - lo < 60.0 else (5.0 if hi - lo < 200.0 else 10.0))

func toggle() -> void:
	visible = not visible
	opened = 0.0
	if visible: _survey()

func _process(dt: float) -> void:
	if not visible: return
	opened += dt
	modulate.a = clampf(opened / 0.15, 0.0, 1.0)
	queue_redraw()

func _draw() -> void:
	var vs := get_viewport_rect().size
	var S := floorf(minf(vs.x - INSET * 2.0, vs.y - INSET * 2.0 - 22.0))
	var o := Vector2((vs.x - S) / 2.0, (vs.y - S) / 2.0 + 8.0 if vs.x > vs.y else 120.0).floor()   # upright: above the buttons
	var k := S / (Core.HALF * 2.0)
	base.position = o; base.size = Vector2(S, S)
	var P := func(x: float, z: float) -> Vector2: return o + Vector2((x + Core.HALF) * k, (z + Core.HALF) * k)
	# everything round the sheet steps back; the sheet itself is behind this item, so it is left open
	var veil := Color(UiKit.INK, 0.86)
	for r in [Rect2(0, 0, vs.x, o.y), Rect2(0, o.y + S, vs.x, vs.y - o.y - S), Rect2(0, o.y, o.x, S), Rect2(o.x + S, o.y, vs.x - o.x - S, S)]: draw_rect(r, veil)
	draw_rect(Rect2(o, Vector2(S, S)), Color(UiKit.NEON, 0.55), false, 1.5)
	var c4 := 16.0
	for q in [[o, 1, 1], [o + Vector2(S, 0), -1, 1], [o + Vector2(0, S), 1, -1], [o + Vector2(S, S), -1, -1]]:
		draw_line(q[0], q[0] + Vector2(c4 * q[1], 0), UiKit.NEON, 3.0); draw_line(q[0], q[0] + Vector2(0, c4 * q[2]), UiKit.NEON, 3.0)
	for i in CELLS:
		var m := (i + 0.5) * S / CELLS
		for y in [o.y - 6.0, o.y + S + 16.0]: draw_string(UiKit.mono(), Vector2(o.x + m - 10, y), "ABCDEFGH"[i], HORIZONTAL_ALIGNMENT_CENTER, 20, 13, Color(UiKit.PALE, 0.6))
		for x in [o.x - 20.0, o.x + S + 4.0]: draw_string(UiKit.mono(), Vector2(x, o.y + m + 5), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 16, 13, Color(UiKit.PALE, 0.6))
	if Core.ROAD.size() > 1:
		var pts := PackedVector2Array()
		for p in Core.ROAD: pts.append(P.call(p[0], p[1]) if p is Array else P.call(p.x, p.y if p is Vector2 else p.z))
		draw_polyline(pts, Color(0.10, 0.07, 0.05, 0.75), 5.0, true); draw_polyline(pts, Color(0.86, 0.78, 0.62, 0.95), 2.4, true)
	for t in Core.TRAILS:
		var tp := PackedVector2Array()
		for p in t: tp.append(P.call(p[0], p[1]) if p is Array else P.call(p.x, p.y if p is Vector2 else p.z))
		if tp.size() > 1: _dashed(tp, Color(0.95, 0.88, 0.72, 0.75))
	var M = G.mission
	var pl = G.player
	var here: Vector3 = pl.pos if pl else Vector3.ZERO
	var far := func(v: Vector3) -> String: return "%d m" % roundi(Vector2(v.x - here.x, v.z - here.z).length())
	for key in Core.LM:
		var l: Vector3 = Core.LM[key]
		var q: Vector2 = P.call(l.x, l.z)
		_spot(q, 4.0, UiKit.PALE)
		_label(String(key).to_upper(), q + Vector2(0, -9), UiKit.PALE, 14)
	var c = G.craft
	if c and c.state == "falling" and c.fall_goal != Vector3.ZERO:
		var g: Vector2 = P.call(c.fall_goal.x, c.fall_goal.z)
		var r := maxf(60.0 * k, 5.0)
		draw_circle(g, r, Color(UiKit.AMBER, 0.2 + 0.08 * sin(G.t * 5.0)), true, -1.0, true); draw_arc(g, r, 0, TAU, 48, UiKit.AMBER, 2.0, true)
		_label("PREDICTED IMPACT ±60 m", g + Vector2(0, r + 17), UiKit.AMBER, 15)
	if M and M.fix != Vector3.INF and not G.wreck.has("pos"):
		var f: Vector2 = P.call(M.fix.x, M.fix.z)
		var vi := Color(0.78, 0.67, 1.0)
		draw_arc(f, 7, 0, TAU, 32, vi, 2.0, true)
		draw_arc(f, 7 + 16 * fmod(G.t * 0.6, 1.0), 0, TAU, 40, Color(vi, 0.7 * (1.0 - fmod(G.t * 0.6, 1.0))), 1.5, true)
		_label("%s · %s  %s" % [Core.SPECIES[G.species].name, M.fix_label, far.call(M.fix)], f + Vector2(0, -14), vi, 15)
	if G.wreck.has("pos"):
		var w: Vector2 = P.call(G.wreck.pos.x, G.wreck.pos.z)
		draw_circle(w, 11, Color(UiKit.RED, 0.22 + 0.1 * sin(G.t * 4.0)), true, -1.0, true)
		for o_ in [[Color(0, 0, 0, 0.6), 5.0], [UiKit.RED, 2.6]]:
			draw_line(w - Vector2(6, 6), w + Vector2(6, 6), o_[0], o_[1], true); draw_line(w + Vector2(6, -6), w + Vector2(-6, 6), o_[0], o_[1], true)
		_label("CRASH SITE  " + far.call(G.wreck.pos), w + Vector2(0, 25), Color(1, 0.55, 0.45), 15)
	if M and G.phase == "extract" and M.lz != Vector3.INF:
		var z2: Vector2 = P.call(M.lz.x, M.lz.z)
		draw_arc(z2, 8, 0, TAU, 32, UiKit.NEON, 2.0, true); _label("LZ  " + far.call(M.lz), z2 + Vector2(0, -13), UiKit.NEON, 15)
	if M and M.horror:
		for f in M.horror.false_c:
			if randf() < 0.3: continue
			var fq: Vector2 = P.call(f.x, f.z)
			_spot(fq, 4.0, UiKit.RED); _label("CONTACT?", fq + Vector2(0, -9), UiKit.RED, 13)
	for v in G.vehicles:
		if not is_instance_valid(v): continue
		var q: Vector2 = P.call(v.pos.x, v.pos.z)
		draw_set_transform(q, -v.rotation.y)
		draw_rect(Rect2(-3.6, -5.6, 7.2, 11.2), Color(0, 0, 0, 0.65)); draw_rect(Rect2(-2.6, -4.6, 5.2, 9.2), Color(0.95, 0.88, 0.55))
		draw_set_transform(Vector2.ZERO)
	for m in G.team:
		if is_instance_valid(m): _spot(P.call(m.pos.x, m.pos.z), 3.6, Color(0.42, 0.78, 1.0) if not m.dead else Color(0.45, 0.45, 0.45))
	if pl:
		var pp: Vector2 = P.call(pl.pos.x, pl.pos.z)
		var yaw: float = pl.yaw if pl.veh == null else pl.veh.rotation.y
		var fw := Vector2(-sin(yaw), -cos(yaw)); var rt := Vector2(-fw.y, fw.x)
		# what is in view, then the arrow
		var half := deg_to_rad(float(G.settings.get("fov", 75.0))) * 0.75
		var cone := PackedVector2Array([pp]); var tint := PackedColorArray([Color(1, 1, 1, 0.34)])
		for i in 9:
			cone.append(pp + fw.rotated(lerpf(-half, half, i / 8.0)) * 54.0); tint.append(Color(1, 1, 1, 0.0))
		draw_polygon(cone, tint)
		draw_colored_polygon(PackedVector2Array([pp + fw * 14, pp - fw * 10 + rt * 9.5, pp - fw * 5, pp - fw * 10 - rt * 9.5]), Color(0, 0, 0, 0.7))
		draw_colored_polygon(PackedVector2Array([pp + fw * 11, pp - fw * 8 + rt * 7, pp - fw * 3.6, pp - fw * 8 - rt * 7]), UiKit.NEON)
	# title, scale and north
	UiKit.text(self, UiKit.bold(), "TACTICAL MAP", Vector2(o.x, o.y - 20), 20, UiKit.NEON)
	UiKit.text(self, UiKit.semi(), String(Core.MAP.get("name", Core.map_id)).to_upper(), Vector2(o.x + 112, o.y - 20), 18, UiKit.PALE)
	var ctl = G.controls
	var how: String = "Tap to close" if ctl and ctl.touch else "%s to close" % (ctl.key_name(KEY_M) if ctl else "M")
	UiKit.text(self, UiKit.medium(), how, Vector2(o.x + S - 200, o.y - 20), 16, UiKit.DIM, HORIZONTAL_ALIGNMENT_RIGHT, 200)
	var unit := 500.0 if Core.HALF > 1200.0 else 200.0
	var sb := o + Vector2(14, S - 14)
	draw_line(sb, sb + Vector2(unit * k, 0), Color(0, 0, 0, 0.6), 5.0); draw_line(sb, sb + Vector2(unit * k, 0), UiKit.PALE, 2.0)
	for x in [0.0, unit * k / 2.0, unit * k]: draw_line(sb + Vector2(x, -5), sb + Vector2(x, 1), UiKit.PALE, 1.5)
	UiKit.text(self, UiKit.mono(), "%d m" % unit, sb + Vector2(0, -9), 13, UiKit.PALE)
	var nn := o + Vector2(S - 20, 34)
	draw_colored_polygon(PackedVector2Array([nn + Vector2(0, -14), nn + Vector2(6, 6), nn + Vector2(0, 2), nn + Vector2(-6, 6)]), UiKit.PALE)
	UiKit.text(self, UiKit.bold(), "N", nn + Vector2(-10, 22), 16, UiKit.PALE, HORIZONTAL_ALIGNMENT_CENTER, 20)

func _spot(at: Vector2, r: float, col: Color) -> void:
	draw_circle(at, r + 1.4, Color(0, 0, 0, 0.65), true, -1.0, true)
	draw_circle(at, r, col, true, -1.0, true)

func _dashed(pts: PackedVector2Array, col: Color) -> void:
	for i in pts.size() - 1:
		var a := pts[i]; var b := pts[i + 1]; var L := a.distance_to(b); var d := 0.0
		while d < L:
			draw_line(a.lerp(b, d / L), a.lerp(b, minf(d + 6.0, L) / L), col, 1.6, true); d += 10.0

## A name centred over at, kept on the sheet at its sides.
func _label(t: String, at: Vector2, col: Color, size: int) -> void:
	var w := UiKit.width(UiKit.semi(), t, size)
	var x := clampf(at.x - w / 2, base.position.x + 4, base.position.x + base.size.x - w - 4)
	draw_string_outline(UiKit.semi(), Vector2(x, at.y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(0, 0, 0, 0.7))
	draw_string(UiKit.semi(), Vector2(x, at.y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
