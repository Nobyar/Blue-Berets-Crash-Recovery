class_name UiKit
## The look shared by the HUD, the map, the touch buttons and the menus: typefaces, colours, icons and a few drawing
## helpers. Barlow Condensed (project default font) for text, Share Tech Mono for readouts; both SIL Open Font Licence.

const NEON := Color(0.36, 0.95, 0.64)
const AMBER := Color(1.0, 0.74, 0.28)
const RED := Color(1.0, 0.33, 0.25)
const PALE := Color(0.93, 0.945, 0.93)
const DIM := Color(0.68, 0.73, 0.72)
const INK := Color(0.018, 0.028, 0.034)
const ICON := Vector2(256, 96)   # a cell of textures/hud_icons.png (tools/gen_hud_icons.py): the weapons in slot order, frag, flash
const ICON_FRAG := 7
const ICON_FLASH := 8

static var _f := {}
static func _font(n: String) -> Font:
	if not _f.has(n): _f[n] = load("res://fonts/%s.ttf" % n)
	return _f[n]
static func medium() -> Font: return _font("BarlowCondensed-Medium")
static func semi() -> Font: return _font("BarlowCondensed-SemiBold")
static func bold() -> Font: return _font("BarlowCondensed-Bold")
static func mono() -> Font: return _font("ShareTechMono-Regular")

static var _icons: Texture2D
static func icon(ci: CanvasItem, i: int, r: Rect2, col := Color.WHITE) -> void:
	if _icons == null: _icons = load("res://textures/hud_icons.png")
	# keep the picture's shape inside r
	var cell := Rect2(Vector2(0, i * ICON.y), ICON)
	if i >= ICON_FRAG: cell = Rect2((ICON.x - ICON.y) / 2.0, i * ICON.y, ICON.y, ICON.y)   # the grenades fill a square in the middle
	var sz := cell.size * minf(r.size.x / cell.size.x, r.size.y / cell.size.y)
	var at := r.position + (r.size - sz) / 2.0
	ci.draw_texture_rect_region(_icons, Rect2(at, sz), cell, col)

static func width(f: Font, s: String, size: int) -> float:
	return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x

## Text with a soft dark edge, so it reads over snow and sand without a box behind it.
static func text(ci: CanvasItem, f: Font, s: String, at: Vector2, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	ci.draw_string_outline(f, at + Vector2(0, 1), s, align, w, size, 5, Color(0, 0, 0, 0.42 * col.a))
	ci.draw_string(f, at, s, align, w, size, col)

## A box with its top-left and bottom-right corners cut, dark and see-through.
static func plate(ci: CanvasItem, r: Rect2, cut: float, col: Color, edge := Color(0, 0, 0, 0)) -> void:
	var a := r.position; var b := r.end
	var p := PackedVector2Array([a + Vector2(cut, 0), Vector2(b.x, a.y), b - Vector2(0, cut), b - Vector2(cut, 0), Vector2(a.x, b.y), a + Vector2(0, cut)])
	ci.draw_colored_polygon(p, col)
	if edge.a > 0:
		p.append(p[0])
		ci.draw_polyline(p, edge, 1.0, true)

## A band that is solid in the middle and fades out to both ends.
static func band(ci: CanvasItem, r: Rect2, col: Color, solid := 0.6) -> void:
	var c0 := Color(col, 0.0)
	var x0 := r.position.x; var x3 := r.end.x
	var x1 := x0 + r.size.x * (1.0 - solid) / 2.0; var x2 := x3 - r.size.x * (1.0 - solid) / 2.0
	var y0 := r.position.y; var y1 := r.end.y
	ci.draw_polygon(PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]), PackedColorArray([c0, col, col, c0]))
	ci.draw_rect(Rect2(x1, y0, x2 - x1, y1 - y0), col)
	ci.draw_polygon(PackedVector2Array([Vector2(x2, y0), Vector2(x3, y0), Vector2(x3, y1), Vector2(x2, y1)]), PackedColorArray([col, c0, c0, col]))

## The same, solid on the left (or the right) and fading out to the other side.
static func fade(ci: CanvasItem, r: Rect2, col: Color, to_left := false) -> void:
	var c0 := Color(col, 0.0)
	var l := c0 if to_left else col; var q := col if to_left else c0
	ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), PackedColorArray([l, q, q, l]))

## A slanted gauge: dark track, the lost part k..ghost in pale red, the fill, and gaps between `parts` segments.
static func gauge(ci: CanvasItem, r: Rect2, k: float, ghost: float, col: Color, parts := 1, a := 1.0) -> void:
	var sk := r.size.y * 0.5
	var quad := func(u0: float, u1: float, c: Color):
		if u1 - u0 < 0.002: return
		var x0 := r.position.x + r.size.x * u0; var x1 := r.position.x + r.size.x * u1
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x0 + sk, r.position.y), Vector2(x1 + sk, r.position.y), Vector2(x1, r.end.y), Vector2(x0, r.end.y)]), c)
	var gap := 2.5 / r.size.x if parts > 1 else 0.0
	for i in parts:
		var u0 := float(i) / parts; var u1 := float(i + 1) / parts - gap
		quad.call(u0, u1, Color(0, 0, 0, 0.5 * a))
		if ghost > k: quad.call(clampf(k, u0, u1), clampf(ghost, u0, u1), Color(1.0, 0.45, 0.35, 0.65 * a))
		quad.call(u0, clampf(k, u0, u1), Color(col, col.a * a))

## A key or button cap with its name; returns its width.
static func cap(ci: CanvasItem, key: String, at: Vector2, h: float, a := 1.0) -> float:
	var fs := int(h * 0.68)
	var w := maxf(h, width(bold(), key, fs) + h * 0.5)
	var sb := _cap_box(); sb.bg_color = Color(PALE, 0.94 * a)
	ci.draw_style_box(sb, Rect2(at, Vector2(w, h)))
	ci.draw_string(bold(), at + Vector2(0, h * 0.5 + fs * 0.35), key, HORIZONTAL_ALIGNMENT_CENTER, w, fs, Color(INK, a))
	return w
static var _cap: StyleBoxFlat
static func _cap_box() -> StyleBoxFlat:
	if _cap == null: _cap = StyleBoxFlat.new(); _cap.set_corner_radius_all(4); _cap.anti_aliasing = true
	return _cap

## A flat box for the menus: ground, edge, edge width, corner radius and side / top margins.
static func box(bg: Color, edge := Color(0, 0, 0, 0), w := 0, r := 4, mx := 14.0, my := 6.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg; sb.border_color = edge; sb.set_border_width_all(w); sb.set_corner_radius_all(r)
	sb.content_margin_left = mx; sb.content_margin_right = mx; sb.content_margin_top = my; sb.content_margin_bottom = my
	return sb

## The menus' theme, set once on the window. Button kinds: plain; "Picked" (the chosen option, green); "Primary"
## (DEPLOY, amber); "Nav" (a list entry); "Card" is a framed panel and "Key" a key cap.
static var _theme: Theme
static func theme() -> Theme:
	if _theme: return _theme
	var t := Theme.new()
	t.default_font = medium(); t.default_font_size = 18
	t.set_font("font", "Button", semi()); t.set_font_size("font_size", "Button", 18)
	var ring := box(Color(0, 0, 0, 0), Color(PALE, 0.9), 2)   # where a controller or the keyboard is
	ring.draw_center = false; ring.set_expand_margin_all(2)
	var kinds := {
		"Button": [box(Color(0.10, 0.135, 0.145, 0.92), Color(1, 1, 1, 0.09), 1), box(Color(0.16, 0.21, 0.22, 0.96), Color(NEON, 0.55), 1), box(Color(0.07, 0.10, 0.10), Color(NEON, 0.9), 1), PALE, Color.WHITE],
		"Picked": [box(Color(NEON, 0.20), NEON, 1), box(Color(NEON, 0.28), NEON, 1), box(Color(NEON, 0.14), NEON, 1), Color(0.78, 1.0, 0.88), Color.WHITE],
		"Primary": [box(Color(1.0, 0.71, 0.2), Color(1.0, 0.86, 0.55), 1), box(Color(1.0, 0.79, 0.36), Color(1, 0.95, 0.8), 1), box(Color(0.88, 0.58, 0.12), Color(1.0, 0.8, 0.4), 1), INK, Color.BLACK],
		"Nav": [box(Color(0, 0, 0, 0)), box(Color(1, 1, 1, 0.07)), box(Color(NEON, 0.2)), PALE, Color.WHITE],
		"NavOn": [box(Color(NEON, 0.16)), box(Color(NEON, 0.24)), box(Color(NEON, 0.12)), Color(0.78, 1.0, 0.88), Color.WHITE],
	}
	for k in kinds:
		var d: Array = kinds[k]
		if k != "Button": t.set_type_variation(k, "Button")
		if k == "Picked" or k == "Primary":
			d[0].shadow_color = Color(d[0].border_color, 0.22); d[0].shadow_size = 7
		if k == "NavOn":
			for i in 3: d[i].border_color = NEON; d[i].border_width_left = 3
		for i in 3: t.set_stylebox(["normal", "hover", "pressed"][i], k, d[i])
		t.set_stylebox("disabled", k, d[0]); t.set_stylebox("focus", k, ring)
		for c in ["font_color", "font_focus_color"]: t.set_color(c, k, d[3])
		for c in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color"]: t.set_color(c, k, d[4])
	t.set_font("font", "Primary", bold())
	t.set_type_variation("Small", "Button"); t.set_font_size("font_size", "Small", 16)
	for i in 3:
		var sb: StyleBoxFlat = kinds.Button[i].duplicate(); sb.content_margin_left = 6; sb.content_margin_right = 6
		t.set_stylebox(["normal", "hover", "pressed"][i], "Small", sb)
	var card := box(Color(INK, 0.96), Color(NEON, 0.30), 1, 8, 24.0, 18.0)
	card.border_width_top = 3; card.shadow_color = Color(0, 0, 0, 0.55); card.shadow_size = 28
	t.set_type_variation("Card", "PanelContainer"); t.set_stylebox("panel", "Card", card)
	t.set_type_variation("Key", "Label"); t.set_stylebox("normal", "Key", box(Color(PALE, 0.93), Color(0, 0, 0, 0), 0, 4, 7.0, 0.0))
	t.set_color("font_color", "Key", INK); t.set_font("font", "Key", bold()); t.set_font_size("font_size", "Key", 16)
	t.set_stylebox("normal", "LineEdit", box(Color(0, 0, 0, 0.45), Color(1, 1, 1, 0.18), 1)); t.set_stylebox("focus", "LineEdit", box(Color(0, 0, 0, 0), NEON, 1))
	t.set_stylebox("scroll", "VScrollBar", box(Color(1, 1, 1, 0.05), Color(0, 0, 0, 0), 0, 4, 4.0, 0.0))
	for g in ["grabber", "grabber_highlight", "grabber_pressed"]: t.set_stylebox(g, "VScrollBar", box(Color(NEON, 0.35 if g == "grabber" else 0.7), Color(0, 0, 0, 0), 0, 4, 4.0, 0.0))
	for k in {"bold_font": bold(), "italics_font": medium(), "mono_font": mono()}: t.set_font(k, "RichTextLabel", {"bold_font": bold(), "italics_font": medium(), "mono_font": mono()}[k])
	_theme = t
	return t

## A section heading: small amber capitals with a thin rule running off to the right.
static func heading(parent: Node, s: String, col := AMBER) -> HBoxContainer:
	var h := HBoxContainer.new(); h.add_theme_constant_override("separation", 10); parent.add_child(h)
	var l := Label.new(); l.text = s.to_upper(); l.add_theme_font_override("font", bold()); l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", col); h.add_child(l)
	var r := ColorRect.new(); r.color = Color(1, 1, 1, 0.10); r.custom_minimum_size = Vector2(0, 1); r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL; r.size_flags_vertical = Control.SIZE_SHRINK_CENTER; h.add_child(r)
	return h

## A card over the menu: the view behind dimmed, a title and a Close button, and a body that scrolls if it is taller
## than the screen. Returns [the whole thing, the body to fill]. It keeps to the screen when a phone is turned.
static func card(parent: Control, title: String, width_: float, close: Callable) -> Array:
	var root := ColorRect.new(); root.color = Color(0, 0, 0, 0.55); root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); parent.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mid := CenterContainer.new(); root.add_child(mid); mid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var pc := PanelContainer.new(); pc.theme_type_variation = "Card"; mid.add_child(pc)
	var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 12); pc.add_child(v)
	var head := HBoxContainer.new(); v.add_child(head)
	var l := Label.new(); l.text = title; l.add_theme_font_override("font", bold()); l.add_theme_font_size_override("font_size", 30)
	l.add_theme_color_override("font_color", NEON); l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; head.add_child(l)
	var x := Button.new(); x.text = "Close"; x.focus_mode = Control.FOCUS_NONE; x.custom_minimum_size = Vector2(90, 40); x.pressed.connect(close); head.add_child(x)
	var sc := ScrollContainer.new(); sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; v.add_child(sc)
	var body := VBoxContainer.new(); body.add_theme_constant_override("separation", 8); body.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sc.add_child(body)
	var fit := func():
		var s := root.size
		sc.custom_minimum_size = Vector2(minf(width_, s.x - 84.0), minf(body.get_combined_minimum_size().y + 4.0, s.y - 140.0))
	root.resized.connect(fit); body.minimum_size_changed.connect(fit); body.resized.connect(fit); fit.call()
	root.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and not pc.get_global_rect().has_point(e.global_position): close.call())
	appear(root)
	return [root, body]

static func appear(c: Control) -> void:
	c.modulate.a = 0.0
	c.create_tween().tween_property(c, "modulate:a", 1.0, 0.16)
