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
