extends SubViewport
class_name Globe
## The command center's main screen: a satellite view of Earth that cruises from hotspot to hotspot and flies to the
## site the player picks, as globeGL / globeFrame in src/066_globe.js. NASA Blue Marble imagery (textures/earth_day.jpg,
## earth_aux.jpg: r = city lights, g = cloud, b = water) on a lit sphere with the browser game's shader, an atmosphere
## halo, stars, and a 2D overlay of graticule, site markers, tracks and sensor text drawn on top.

const W := 1200
const H := 600
var cam_c := {"lon": 0.0, "lat": -20.0, "zoom": 1.0}
var tgt := {"lon": 0.0, "lat": -20.0, "zoom": 1.0}
var tour := 0
var tour_t := 4.0
var user := 0.0
var cruise := ""
var sel := "desert"
var t := 0.0
var tracks: Array = []
var cam: Camera3D
var globe_mat: ShaderMaterial
var halo_mat: ShaderMaterial
var overlay: Control
var _rng := RandomNumberGenerator.new()

const GLOBE_SH := """shader_type spatial;
render_mode unshaded, cull_back;
uniform sampler2D day : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D aux : filter_linear_mipmap, repeat_enable;
uniform vec3 sun; uniform vec3 view; uniform float drift;
varying vec3 vN;
void vertex() { vN = VERTEX; }
vec2 ll_uv(vec3 n) { return vec2(atan(-n.z, n.x) / 6.2831853 + 0.5, 0.5 - asin(clamp(n.y, -1.0, 1.0)) / 3.1415927); }
void fragment() {
	vec3 n = normalize(vN); float ndl = dot(n, sun), mu = max(dot(n, view), 0.0);
	vec2 uv = ll_uv(n); vec2 gx = dFdx(uv), gy = dFdy(uv); gx.x -= round(gx.x); gy.x -= round(gy.x);
	vec3 d = textureGrad(day, uv, gx, gy).rgb; vec4 a = textureGrad(aux, uv, gx, gy);
	vec2 cuv = vec2(uv.x + drift, uv.y);
	float cl = 0.25 * (textureGrad(aux, cuv + vec2(0.00025, 0.0005), gx, gy).g + textureGrad(aux, cuv - vec2(0.00025, 0.0005), gx, gy).g + textureGrad(aux, cuv + vec2(-0.00025, 0.0005), gx, gy).g + textureGrad(aux, cuv + vec2(0.00025, -0.0005), gx, gy).g);
	float cs = textureGrad(aux, cuv + vec2(0.0016, 0.001), gx, gy).g;
	float dayK = smoothstep(-0.14, 0.22, ndl), diff = max(ndl, 0.0) * 0.82 + 0.16 * smoothstep(-0.3, 0.25, ndl) + 0.018;
	vec3 col = d * 1.08 * (1.0 - 0.4 * cs * (1.0 - cl)) * diff;
	vec3 h = normalize(sun + view); float nh = max(dot(n, h), 0.0);
	col += vec3(1.0, 0.9, 0.75) * a.b * (pow(nh, 400.0) * 0.3 + pow(nh, 40.0) * 0.04) * dayK * (1.0 - cl);
	col = mix(col, vec3(0.97, 0.98, 1.0) * diff * 1.05, cl * 0.9);
	float term = exp(-ndl * ndl * 40.0); col *= mix(vec3(1.0), vec3(1.2, 0.78, 0.55), term * 0.55 * dayK);
	col += vec3(1.0, 0.7, 0.36) * pow(a.r, 1.3) * 1.6 * (1.0 - smoothstep(-0.06, 0.12, ndl)) * (1.0 - cl * 0.85);
	float fr = pow(1.0 - mu, 2.6); col = mix(col, vec3(0.3, 0.55, 1.0) * (0.12 + 0.9 * smoothstep(-0.35, 0.5, ndl)), fr * 0.7);
	ALBEDO = col;
}"""
const HALO_SH := """shader_type spatial;
render_mode unshaded, cull_front, blend_add, depth_draw_never;
uniform vec3 sun; uniform vec3 view;
varying vec3 vN;
void vertex() { vN = VERTEX; }
void fragment() {
	vec3 n = normalize(vN); float rho = length(cross(n, view)) * 1.07, k = clamp((1.07 - rho) / 0.07, 0.0, 1.0);
	vec3 fl = normalize(n - dot(n, view) * view); float lit = smoothstep(-0.45, 0.55, dot(fl, sun));
	ALBEDO = vec3(0.3, 0.55, 1.0) * pow(k, 2.2) * (0.15 + 0.85 * lit) * 0.9;
}"""

func _init() -> void:
	size = Vector2i(W, H)
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	own_world_3d = true
	transparent_bg = false

func _ready() -> void:
	_rng.seed = 12
	var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color(0.008, 0.016, 0.024)
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	cam = Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.near = 0.1; cam.far = 12.0; cam.current = true
	add_child(cam)
	var sm := SphereMesh.new(); sm.radius = 1.0; sm.height = 2.0; sm.radial_segments = 160; sm.rings = 80
	globe_mat = ShaderMaterial.new(); globe_mat.shader = Shader.new(); globe_mat.shader.code = GLOBE_SH
	globe_mat.set_shader_parameter("day", load("res://textures/earth_day.jpg"))
	globe_mat.set_shader_parameter("aux", load("res://textures/earth_aux.jpg"))
	var g := MeshInstance3D.new(); g.mesh = sm; g.material_override = globe_mat; add_child(g)
	var hm := SphereMesh.new(); hm.radius = 1.07; hm.height = 2.14; hm.radial_segments = 96; hm.rings = 48
	halo_mat = ShaderMaterial.new(); halo_mat.shader = Shader.new(); halo_mat.shader.code = HALO_SH
	var hmi := MeshInstance3D.new(); hmi.mesh = hm; hmi.material_override = halo_mat; add_child(hmi)
	overlay = Control.new(); overlay.size = Vector2(W, H); overlay.draw.connect(_draw_overlay); add_child(overlay)

static func v_of(lon: float, lat: float) -> Vector3:
	var lo := deg_to_rad(lon); var la := deg_to_rad(lat)
	return Vector3(cos(la) * cos(lo), sin(la), -cos(la) * sin(lo))

func goto(id: String) -> void:
	var m: Dictionary = Core.MAPS[id]
	tgt.lon = m.lon; tgt.lat = m.lat; tgt.zoom = 2.7; user = 12.0; cruise = id; sel = id

func radius_px() -> float: return H * 0.47 * cam_c.zoom

## Screen position of a lon/lat on the overlay, and whether it is on the visible face.
func proj(lon: float, lat: float) -> Array:
	var p := v_of(lon, lat)
	var vt := cam.global_transform
	var rel := vt.basis.inverse() * p
	var R := radius_px()
	return [Vector2(W * 0.5 + rel.x * R, H * 0.5 - rel.y * R), rel.z > 0.05]

## The hotspot nearest a point on the screen (uv 0..1), if one is close.
func pick(uv: Vector2) -> String:
	var best := ""; var bd := 60.0
	for id in Core.MAPS:
		var pr := proj(Core.MAPS[id].lon, Core.MAPS[id].lat)
		if not pr[1]: continue
		var d: float = (pr[0] as Vector2).distance_to(uv * Vector2(W, H))
		if d < bd: bd = d; best = id
	return best

func tick(dt: float) -> void:
	t += dt
	var k := 1.0 - exp(-dt * 1.4)
	var dl: float = fposmod(tgt.lon - cam_c.lon + 540.0, 360.0) - 180.0
	cam_c.lon += dl * k; cam_c.lat += (tgt.lat - cam_c.lat) * k; cam_c.zoom += (tgt.zoom - cam_c.zoom) * k
	tour_t -= dt
	if user > 0: user -= dt
	elif tour_t <= 0:
		var ids: Array = Core.MAPS.keys()
		tour = (tour + 1) % (ids.size() * 2)
		var site: String = ids[tour >> 1]
		if tour % 2 == 0:
			var m: Dictionary = Core.MAPS[site]
			tgt.lon = m.lon; tgt.lat = m.lat; tgt.zoom = 2.7; tour_t = 7.0; cruise = site
		else:
			tgt.zoom = 1.15; tgt.lat = clampf(tgt.lat, -45, 45); tour_t = 3.5; cruise = ""
	var V := v_of(cam_c.lon, cam_c.lat)
	var R := radius_px()
	cam.size = H / R
	cam.look_at_from_position(V * 4.0, Vector3.ZERO, Vector3.UP if absf(V.y) < 0.99 else Vector3.FORWARD)
	var right := cam.global_transform.basis.x; var up := cam.global_transform.basis.y
	var sw := 0.5 + 0.12 * sin(t * 0.05)
	var sun := (V * 0.62 - right * sw + up * 0.38).normalized()
	for m in [globe_mat, halo_mat]:
		m.set_shader_parameter("sun", sun); m.set_shader_parameter("view", V)
	globe_mat.set_shader_parameter("drift", fmod(t * 0.0009, 1.0))
	# live tracks from the array: a short vector that drags the camera toward it briefly
	if _rng.randf() < dt * 0.6 and tracks.size() < 4:
		var near: Dictionary = Core.MAPS[Core.MAPS.keys()[_rng.randi() % Core.MAPS.size()]]
		var unc := _rng.randf() < 0.35
		tracks.append({"lon": near.lon + _rng.randf_range(-14, 14), "lat": near.lat + _rng.randf_range(-9, 9), "dl": _rng.randf_range(-6, 6),
			"dt": _rng.randf_range(-4, 4), "t0": t, "id": "E-%d" % (1000 + _rng.randi() % 9000), "unc": unc})
	tracks = tracks.filter(func(k_): return t - k_.t0 < 7.0)
	overlay.queue_redraw()

func _draw_overlay() -> void:
	var o := overlay
	var f := ThemeDB.fallback_font
	var grat := Color(0.78, 0.88, 0.84, 0.07)
	for la in range(-75, 76, 15):
		var prev := Vector2.INF
		for lo in range(-180, 181, 3):
			var p := proj(lo, la)
			if p[1] and prev != Vector2.INF: o.draw_line(prev, p[0], grat, 1.0)
			prev = p[0] if p[1] else Vector2.INF
	for lo in range(-180, 180, 15):
		var prev := Vector2.INF
		for la in range(-85, 86, 3):
			var p := proj(lo, la)
			if p[1] and prev != Vector2.INF: o.draw_line(prev, p[0], grat, 1.0)
			prev = p[0] if p[1] else Vector2.INF
	for id in Core.MAPS:
		var m: Dictionary = Core.MAPS[id]
		var pr := proj(m.lon, m.lat)
		if not pr[1]: continue
		var p: Vector2 = pr[0]
		var is_sel: bool = id == sel
		var ph: float = fmod(t * 0.7 + (m.lon + 200.0) * 0.01, 1.0)
		var col := Color(0.27, 0.96, 0.6) if is_sel else Color(0.88, 0.9, 0.89, 0.8)
		o.draw_arc(p, 8.0 + ph * 30.0, 0, TAU, 32, Color(col, 1.0 - ph), 2.0 if is_sel else 1.2)
		o.draw_arc(p, 6.0, 0, TAU, 20, col, 2.0 if is_sel else 1.2)
		o.draw_circle(p, 2.5, col)
		if is_sel or cruise == id:
			o.draw_rect(Rect2(p - Vector2(22, 22), Vector2(44, 44)), col, false, 1.5)
			o.draw_polyline(PackedVector2Array([p + Vector2(22, -22), p + Vector2(60, -48), p + Vector2(320, -48)]), col, 1.5)
			o.draw_string(f, p + Vector2(66, -56), String(m.site).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.78, 1.0, 0.88) if is_sel else Color(0.86, 0.86, 0.83))
			o.draw_string(f, p + Vector2(66, -32), "%.1f°%s %.1f°%s · %s" % [absf(m.lat), "S" if m.lat < 0 else "N", absf(m.lon), "W" if m.lon < 0 else "E", m.cond], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.73, 0.77, 0.75))
		else:
			o.draw_string(f, p + Vector2(12, 22), m.site, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.81, 0.83, 0.82))
	for k_ in tracks:
		var a: float = (t - k_.t0) / 7.0
		var p0 := proj(k_.lon, k_.lat); var p1 := proj(k_.lon + k_.dl * minf(a * 2, 1), k_.lat + k_.dt * minf(a * 2, 1))
		if not p0[1] or not p1[1]: continue
		var c := Color(0.94, 0.75, 0.59, 1.0 - a) if k_.unc else Color(1, 1, 1, 0.8 * (1.0 - a))
		o.draw_dashed_line(p0[0], p1[0], c, 1.0, 5.0)
		o.draw_rect(Rect2(p1[0] - Vector2(2, 2), Vector2(4, 4)), c)
		o.draw_string(f, p1[0] + Vector2(7, -5), k_.id + (" •" if k_.unc else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, c)
	# sensor furniture: frame, ticks, scale bar, timestamp and a slow scan line
	var fc := Color(0.78, 0.82, 0.8, 0.3)
	o.draw_rect(Rect2(14, 14, W - 28, H - 28), fc, false, 1.0)
	for e in [[Vector2(W / 2.0, 30), Vector2(0, 18)], [Vector2(W / 2.0, H - 30), Vector2(0, -18)], [Vector2(30, H / 2.0), Vector2(18, 0)], [Vector2(W - 30, H / 2.0), Vector2(-18, 0)]]:
		o.draw_line(e[0], e[0] + e[1], fc, 1.0)
	var km := roundi(6371.0 * 2.0 / cam_c.zoom / 10.0 / 100.0) * 100
	o.draw_line(Vector2(40, H - 40), Vector2(160, H - 40), fc, 2.0)
	o.draw_string(f, Vector2(40, H - 48), "%d km" % maxi(km, 100), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.78, 0.82, 0.8, 0.7))
	var d := Time.get_datetime_dict_from_system(true)
	o.draw_string(f, Vector2(40, 44), "SKYWATCH · %04d-%02d-%02d %02d:%02d:%02dZ · %.1f°%s %.1f°%s" % [d.year, d.month, d.day, d.hour, d.minute, d.second, absf(cam_c.lat), "S" if cam_c.lat < 0 else "N", absf(cam_c.lon), "W" if cam_c.lon < 0 else "E"], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.78, 0.82, 0.8, 0.75))
	var sy: float = fmod(t * 40.0, float(H))
	o.draw_rect(Rect2(0, sy, W, 2), Color(0.7, 1.0, 0.85, 0.05))
