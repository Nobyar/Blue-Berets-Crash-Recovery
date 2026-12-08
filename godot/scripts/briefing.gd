class_name Briefing
extends Control
## The opening briefing, played from the main menu's PLAY BRIEFING button: a classified memo typed out paragraph by
## paragraph while the briefing officer reads it (godot/data/briefing.json, clips voiced by tools/gen_brief.py).
## Nothing here touches the sortie: it is an overlay on the menu, closed with CLOSE, Esc, B or Back, and DEPLOY at the
## end starts the round as the menu's own button does. A paragraph without a clip still types out at reading pace.

signal closed
signal deploy

const TYPE_LEAD := 0.86     # the typing finishes at this fraction of the paragraph's clip, a little ahead of the voice
const GAP := 0.9            # seconds of quiet between paragraphs
const READ_CPS := 16.0      # reading pace (characters a second) for a paragraph with no clip
const GREEN := Color(0.27, 0.96, 0.6)
const PAPER := Color(0.93, 0.9, 0.84)

var lines: Array = []
var i := -1
var t := 0.0
var dur := 0.0
var typed := 0.0
var done := false
var auto := true
var player: AudioStreamPlayer
var page: VBoxContainer
var labels: Array[Label] = []
var dots: HBoxContainer
var next_b: Button
var back_b: Button
var end_row: HBoxContainer
var stamp: Label

func _ready() -> void:
	lines = Core.read_json("res://data/briefing.json").get("lines", [])
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new(); bg.color = Color(0.01, 0.016, 0.03, 0.94); bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(bg)
	player = AudioStreamPlayer.new(); player.bus = "Master"; add_child(player)
	var m := MarginContainer.new(); m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for s in ["left", "right"]: m.add_theme_constant_override("margin_" + s, 40)
	m.add_theme_constant_override("margin_top", 24); m.add_theme_constant_override("margin_bottom", 18)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(m)
	var col := VBoxContainer.new(); col.add_theme_constant_override("separation", 10); col.mouse_filter = Control.MOUSE_FILTER_IGNORE; m.add_child(col)
	# header: the file's markings
	var head := HBoxContainer.new(); head.mouse_filter = Control.MOUSE_FILTER_IGNORE; col.add_child(head)
	var h1 := _lab(head, "BLUE BERETS · OPERATIONS BRIEFING", 15, GREEN)
	h1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stamp = _lab(head, "TOP SECRET // EYES ONLY", 15, Color(0.95, 0.32, 0.28))
	var rule := ColorRect.new(); rule.color = Color(GREEN, 0.35); rule.custom_minimum_size = Vector2(0, 1); col.add_child(rule)
	# the memo, in a column a comfortable reading width
	var sc := ScrollContainer.new(); sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; col.add_child(sc)
	var cc := CenterContainer.new(); cc.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sc.add_child(cc)
	page = VBoxContainer.new(); page.custom_minimum_size = Vector2(minf(760, get_viewport_rect().size.x / maxf(1.0, get_tree().root.content_scale_factor) - 100), 0)
	page.add_theme_constant_override("separation", 14); cc.add_child(page)
	for L in lines:
		var l := Label.new(); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(page.custom_minimum_size.x, 0)
		l.add_theme_font_size_override("font_size", 21); l.add_theme_color_override("font_color", PAPER)
		l.visible_characters = 0; l.text = String(L.text); l.visible = false
		page.add_child(l); labels.append(l)
	# controls
	var bar := HBoxContainer.new(); bar.add_theme_constant_override("separation", 12); col.add_child(bar)
	back_b = _btn(bar, "‹ BACK", func(): _go(i - 1))
	dots = HBoxContainer.new(); dots.add_theme_constant_override("separation", 8); dots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dots.alignment = BoxContainer.ALIGNMENT_CENTER; bar.add_child(dots)
	for k in lines.size():
		var d := ColorRect.new(); d.custom_minimum_size = Vector2(22, 5); d.size_flags_vertical = Control.SIZE_SHRINK_CENTER; d.color = Color(GREEN, 0.2); dots.add_child(d)
	next_b = _btn(bar, "NEXT ›", func(): _go(i + 1))
	_btn(bar, "CLOSE ×", close)
	end_row = HBoxContainer.new(); end_row.alignment = BoxContainer.ALIGNMENT_CENTER; end_row.add_theme_constant_override("separation", 16)
	end_row.visible = false; col.add_child(end_row)
	_lab(end_row, "END OF BRIEFING", 15, Color(GREEN, 0.8))
	var dep := _btn(end_row, "DEPLOY", func(): deploy.emit())
	var gsb := StyleBoxFlat.new(); gsb.bg_color = Color(0.98, 0.7, 0.18); gsb.set_corner_radius_all(2)
	for st in ["normal", "hover", "pressed", "focus"]: dep.add_theme_stylebox_override(st, gsb)
	dep.add_theme_color_override("font_color", Color(0.08, 0.06, 0.02)); dep.custom_minimum_size = Vector2(160, 44)
	_btn(end_row, "REPLAY", func(): _go(0))
	_go(0)

func _lab(p: Node, s: String, sz: int, c: Color) -> Label:
	var l := Label.new(); l.text = s; l.add_theme_font_size_override("font_size", sz); l.add_theme_color_override("font_color", c)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE; p.add_child(l); return l

func _btn(p: Node, s: String, cb: Callable) -> Button:
	var b := Button.new(); b.text = s; b.focus_mode = Control.FOCUS_NONE; b.custom_minimum_size = Vector2(110, 40)
	b.add_theme_font_size_override("font_size", 15); b.pressed.connect(cb); p.add_child(b); return b

## Show paragraph k (earlier ones stay up, dimmed; later ones are hidden) and start its voice.
func _go(k: int) -> void:
	k = clampi(k, 0, lines.size())
	player.stop()
	if k >= lines.size():
		_finish(); return
	done = false; end_row.visible = false
	i = k; t = 0.0; typed = 0.0
	for j in labels.size():
		var l := labels[j]
		l.visible = j <= i
		l.visible_characters = -1 if j < i else 0
		l.add_theme_color_override("font_color", PAPER if j == i else Color(PAPER, 0.5))
	for j in dots.get_child_count(): (dots.get_child(j) as ColorRect).color = Color(GREEN, 0.9 if j <= i else 0.2)
	var L: Dictionary = lines[i]
	var clip := "res://audio/brief/%s.mp3" % String(L.get("clip", ""))
	dur = 0.0
	if L.has("clip") and ResourceLoader.exists(clip):
		player.stream = load(clip)
		player.volume_db = linear_to_db(maxf(0.001, float(G.settings.get("vol", 0.8))))
		player.play()
		dur = float(L.get("dur", 0.0))
	if dur <= 0.0: dur = String(L.text).length() / READ_CPS
	back_b.disabled = i == 0

func _finish() -> void:
	done = true; i = lines.size() - 1
	for l in labels: l.visible = true; l.visible_characters = -1; l.add_theme_color_override("font_color", PAPER)
	for d in dots.get_children(): (d as ColorRect).color = Color(GREEN, 0.9)
	end_row.visible = true

func _process(dt: float) -> void:
	stamp.modulate.a = 0.75 + 0.25 * sin(Time.get_ticks_msec() / 400.0)
	if done or i < 0: return
	t += dt
	var l := labels[i]
	var n := l.text.length()
	typed = minf(n, typed + dt * n / maxf(0.3, dur * TYPE_LEAD))
	l.visible_characters = int(typed)
	if t > dur + GAP and not player.playing: _go(i + 1)

func _gui_input(e: InputEvent) -> void:
	# a tap on the memo finishes typing the current paragraph (the voice carries on)
	if (e is InputEventMouseButton and e.pressed) or (e is InputEventScreenTouch and e.pressed):
		if not done and i >= 0: typed = labels[i].text.length()
		accept_event()

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_ESCAPE, KEY_BACKSPACE: close()
			KEY_RIGHT, KEY_SPACE, KEY_ENTER:
				if done and e.physical_keycode == KEY_ENTER: deploy.emit()
				else: _go(i + 1)
			KEY_LEFT: _go(i - 1)
		get_viewport().set_input_as_handled()

## Controller (from main's pad handling): A next / deploy at the end, B or Start closes, d-pad left back.
func pad(h: Dictionary) -> void:
	if h.has(JOY_BUTTON_B) or h.has(JOY_BUTTON_START): close()
	elif h.has(JOY_BUTTON_A):
		if done: deploy.emit()
		else: _go(i + 1)
	elif h.has(JOY_BUTTON_DPAD_LEFT): _go(i - 1)
	elif h.has(JOY_BUTTON_DPAD_RIGHT): _go(i + 1)

func close() -> void:
	player.stop()
	closed.emit()
	queue_free()
