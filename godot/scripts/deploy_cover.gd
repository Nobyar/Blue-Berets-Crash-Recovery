class_name DeployCover
extends Control
## What is on screen while a site builds after DEPLOY: the site from orbit (textures/site_<map>.jpg, small, so the
## globe's own big pictures can be let go before the map loads), where it is, and what to expect there. It is drawn
## once and left alone: the game thread is busy building the map.

var map_id := "desert"
var species := "grey"
var tex: Texture2D   # kept: a texture let go right after the draw call shows white

func _init(m: String, s: String) -> void:
	map_id = m; species = s
	tex = load("res://textures/site_%s.jpg" % m)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _draw() -> void:
	var m: Dictionary = Core.MAPS[map_id]
	var W := size.x; var H := size.y
	draw_rect(Rect2(0, 0, W, H), UiKit.INK)
	var k := maxf(W / tex.get_width(), H / tex.get_height())
	var ts := tex.get_size() * k
	var at := (Vector2(W, H) - ts) / 2.0
	draw_texture_rect(tex, Rect2(at, ts), false)
	var c := Vector2(W, H) / 2.0
	# grid, target and the shade that carries the words
	var g := maxf(W, H) / 12.0
	for i in range(-6, 7):
		draw_line(Vector2(c.x + i * g, 0), Vector2(c.x + i * g, H), Color(1, 1, 1, 0.05)); draw_line(Vector2(0, c.y + i * g), Vector2(W, c.y + i * g), Color(1, 1, 1, 0.05))
	var n := UiKit.NEON
	for r in [34.0, 74.0, 130.0]: draw_arc(c, r, 0, TAU, 96, Color(n, 0.85 if r < 40 else 0.28), 2.0 if r < 40 else 1.2, true)
	for q in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]: draw_line(c + q * 24, c + q * 46, n, 2.0, true)
	draw_circle(c, 3.5, n, true, -1.0, true)
	var sh := minf(300.0, H * 0.5)
	var dark := Color(UiKit.INK, 0.96); var clear := Color(UiKit.INK, 0.0)
	draw_polygon(PackedVector2Array([Vector2(0, H - sh), Vector2(W, H - sh), Vector2(W, H), Vector2(0, H)]), PackedColorArray([clear, clear, dark, dark]))
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(W, 0), Vector2(W, 110), Vector2(0, 110)]), PackedColorArray([Color(dark, 0.8), Color(dark, 0.8), clear, clear]))
	var x := 36.0
	UiKit.text(self, UiKit.bold(), "DEPLOYING", Vector2(x, 50), 30, n)
	var y := H - 104.0
	var fs := 46 if UiKit.width(UiKit.bold(), String(m.name).to_upper(), 46) < W - 72 else 36
	UiKit.text(self, UiKit.semi(), "%s   %.1f°%s  %.1f°%s" % [String(m.site).to_upper(), absf(m.lat), "S" if m.lat < 0 else "N", absf(m.lon), "W" if m.lon < 0 else "E"], Vector2(x, y - fs), 19, UiKit.AMBER)
	UiKit.text(self, UiKit.bold(), String(m.name).to_upper(), Vector2(x, y), fs, Color.WHITE)
	UiKit.text(self, UiKit.medium(), "%s   ·   expect: %s, %s" % [m.cond, String(Core.SPECIES[species].name).to_lower(), Core.SPECIES[species].craft], Vector2(x, y + 28), 19, UiKit.PALE)
