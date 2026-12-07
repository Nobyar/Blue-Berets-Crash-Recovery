extends Control
## Tactical map (M / Back / touch MAP), as buildMapImage() + drawMap() in 07_ui.js: shaded terrain, grid, road and trails,
## landmarks, the predicted impact cone, the psionic assets' last fix, crash site, LZ, vehicles, team and the player arrow.

var img_tex: ImageTexture
var font: Font

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = ThemeDB.fallback_font
	visible = false
	_build_image()

## Terrain colour lit by a north-west light from the height field, darkened a touch (buildMapImage).
func _build_image() -> void:
	var NV := 256
	var im := Image.create(NV, NV, false, Image.FORMAT_RGB8)
	var cm: Image = Core.COLMAP
	var span := Core.HALF * 2.0
	var hs := span / NV
	for j in NV:
		for i in NV:
			var x := -Core.HALF + (i + 0.5) * hs
			var z := -Core.HALF + (j + 0.5) * hs
			var h := Core.height_at(x, z)
			var sh := clampf(0.75 + (Core.height_at(x - hs, z) - Core.height_at(x + hs, z)) * 0.035 * 8.0 / hs + (Core.height_at(x, z - hs) - h) * 0.03 * 8.0 / hs, 0.35, 1.25)
			var c := Color(0.5, 0.45, 0.4)
			if cm: c = cm.get_pixel(clampi(int(float(i) / NV * cm.get_width()), 0, cm.get_width() - 1), clampi(int(float(j) / NV * cm.get_height()), 0, cm.get_height() - 1))
			im.set_pixel(i, j, Color(c.r * sh * 0.8, c.g * sh * 0.8, c.b * sh * 0.75))
	img_tex = ImageTexture.create_from_image(im)

func toggle() -> void:
	visible = not visible

func _process(_dt: float) -> void:
	if visible: queue_redraw()

func _draw() -> void:
	var vs := get_viewport_rect().size
	var S := minf(vs.x, vs.y) * 0.86
	var o := (vs - Vector2(S, S)) / 2.0
	var k := S / (Core.HALF * 2.0)
	var P := func(x: float, z: float) -> Vector2: return o + Vector2((x + Core.HALF) * k, (z + Core.HALF) * k)
	draw_rect(Rect2(o - Vector2(4, 4), Vector2(S + 8, S + 8)), Color(0.02, 0.03, 0.02, 0.85))
	draw_texture_rect(img_tex, Rect2(o, Vector2(S, S)), false, Color(1, 1, 1, 0.92))
	draw_rect(Rect2(o, Vector2(S, S)), Color(0.04, 0.055, 0.04, 0.25))
	for i in range(1, 8):
		draw_line(o + Vector2(i * S / 8, 0), o + Vector2(i * S / 8, S), Color(1, 1, 1, 0.08))
		draw_line(o + Vector2(0, i * S / 8), o + Vector2(S, i * S / 8), Color(1, 1, 1, 0.08))
	if Core.ROAD.size() > 1:
		var pts := PackedVector2Array()
		for p in Core.ROAD: pts.append(P.call(p[0], p[1]) if p is Array else P.call(p.x, p.y if p is Vector2 else p.z))
		draw_polyline(pts, Color(0.24, 0.18, 0.12, 0.9), 2.0)
	for t in Core.TRAILS:
		var tp := PackedVector2Array()
		for p in t: tp.append(P.call(p[0], p[1]) if p is Array else P.call(p.x, p.y if p is Vector2 else p.z))
		if tp.size() > 1: _dashed(tp, Color(0.35, 0.25, 0.16, 0.75))
	for key in Core.LM:
		var l: Vector3 = Core.LM[key]
		var q: Vector2 = P.call(l.x, l.z)
		draw_rect(Rect2(q - Vector2(2, 2), Vector2(4, 4)), Color(0, 0, 0, 0.6))
		_label(String(key).to_upper(), q + Vector2(0, -7), Color(0.91, 0.89, 0.81))
	var M = G.mission
	var c = G.craft
	if c and c.state == "falling" and c.fall_goal != Vector3.ZERO:
		var g: Vector2 = P.call(c.fall_goal.x, c.fall_goal.z)
		var r := maxf(60.0 * k, 3.0)
		draw_circle(g, r, Color(1, 0.67, 0.16, 0.22)); draw_arc(g, r, 0, TAU, 32, Color(1, 0.69, 0.19), 1.5)
		_label("PREDICTED IMPACT ±60 m", g + Vector2(0, r + 14), Color(1, 0.69, 0.19))
	if M and M.fix != Vector3.INF and not G.wreck.has("pos"):
		var f: Vector2 = P.call(M.fix.x, M.fix.z)
		draw_arc(f, 7, 0, TAU, 24, Color(0.69, 0.55, 1.0), 1.5)
		_label("%s · %s" % [Core.SPECIES[G.species].name, M.fix_label], f + Vector2(0, -12), Color(0.69, 0.55, 1.0))
	if G.wreck.has("pos"):
		var w: Vector2 = P.call(G.wreck.pos.x, G.wreck.pos.z)
		draw_line(w - Vector2(6, 6), w + Vector2(6, 6), Color(1, 0.31, 0.19), 2); draw_line(w + Vector2(6, -6), w + Vector2(-6, 6), Color(1, 0.31, 0.19), 2)
		_label("CRASH SITE", w + Vector2(0, 18), Color(1, 0.44, 0.31))
	if M and G.phase == "extract" and M.lz != Vector3.INF:
		var z2: Vector2 = P.call(M.lz.x, M.lz.z)
		draw_arc(z2, 6, 0, TAU, 24, Color(0.31, 1, 0.56), 1.5); _label("LZ", z2 + Vector2(0, -9), Color(0.31, 1, 0.56))
	if M and M.horror:
		for f in M.horror.false_c:
			if randf() < 0.3: continue
			var fq: Vector2 = P.call(f.x, f.z)
			draw_rect(Rect2(fq - Vector2(2, 2), Vector2(5, 5)), Color(1, 0.19, 0.19)); _label("CONTACT?", fq + Vector2(0, -6), Color(1, 0.19, 0.19))
	for v in G.vehicles:
		if is_instance_valid(v): draw_rect(Rect2(P.call(v.pos.x, v.pos.z) - Vector2(3, 2), Vector2(6, 4)), Color(0.78, 0.75, 0.5))
	for m in G.team:
		if is_instance_valid(m): draw_circle(P.call(m.pos.x, m.pos.z), 3, Color(0.35, 0.72, 1.0) if not m.dead else Color(0.4, 0.4, 0.4))
	var pl = G.player
	if pl:
		var pp: Vector2 = P.call(pl.pos.x, pl.pos.z)
		var yaw: float = pl.yaw if pl.veh == null else pl.veh.rotation.y
		var fw := Vector2(-sin(yaw), -cos(yaw)); var rt := Vector2(-fw.y, fw.x)
		draw_colored_polygon(PackedVector2Array([pp + fw * 9, pp - fw * 7 + rt * 6, pp - fw * 3, pp - fw * 7 - rt * 6]), Color.WHITE)
	_label("M / BACK: CLOSE MAP", o + Vector2(S / 2, S + 18), Color(0.7, 0.7, 0.7))

func _dashed(pts: PackedVector2Array, col: Color) -> void:
	for i in pts.size() - 1:
		var a := pts[i]; var b := pts[i + 1]; var L := a.distance_to(b); var d := 0.0
		while d < L:
			draw_line(a.lerp(b, d / L), a.lerp(b, minf(d + 5.0, L) / L), col, 1.2); d += 9.0

func _label(t: String, at: Vector2, col: Color) -> void:
	var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string(font, at + Vector2(-w / 2 + 1, 1), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0, 0, 0, 0.7))
	draw_string(font, at + Vector2(-w / 2, 0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)
