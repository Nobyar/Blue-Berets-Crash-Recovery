shader_type spatial;
// The craft's inner chambers (tools/build_chambers.py): the paint is in the vertex colours, and the room's own light is baked
// into the second UV set as the strengths of two lamp colours, x the steady one and y the one that breathes or gutters.
// No engine lights: each one with a shadow would draw the whole room again. The player's flashlight is worked out here
// (torch_*, and the muzzle flash as shot_*, kept up by ChamberKit.follow).
render_mode unshaded;
uniform sampler2D tile : source_color, filter_linear_mipmap_anisotropic, repeat_enable;   // roughness in alpha
uniform sampler2D tile_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float gain = 2.4;       // over the tile's own mean brightness
uniform float relief = 0.8;
uniform float metal = 0.0;
uniform vec3 col_a : source_color = vec3(1.0);
uniform vec3 col_b : source_color = vec3(1.0);
uniform int beat = 0;           // 0 steady, 1 breathing, 2 guttering
uniform vec3 torch_p = vec3(0.0);
uniform vec3 torch_d = vec3(0.0, 0.0, -1.0);
uniform vec3 torch_c = vec3(0.0);   // linear colour x energy, black when it is off
uniform vec4 torch_k = vec4(40.0, 0.9, 1.0, 1.0);   // range, cosine of the half angle, distance falloff, cone falloff
uniform vec3 shot_p = vec3(0.0);   // the muzzle flash, 9 m
uniform vec3 shot_c = vec3(0.0);
varying vec3 glow;
varying vec3 wp;
varying vec3 wn;
varying vec3 wt;
varying vec3 wb;
varying vec3 paint;
float pulse() {
	if (beat == 1) return 0.86 + 0.14 * sin(TIME * 1.7);
	if (beat == 2) return 0.62 + 0.24 * sin(TIME * 7.0) + 0.16 * sin(TIME * 23.0 + 1.3) + 0.9 * step(mod(TIME, 3.7), 0.12);
	return 1.0;
}
void vertex() {
	paint = pow(COLOR.rgb, vec3(1.9));
	glow = col_a * UV2.x + col_b * UV2.y * pulse();
	mat3 m = mat3(MODEL_MATRIX);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = m * NORMAL; wt = m * TANGENT; wb = m * BINORMAL;
}
void fragment() {
	vec4 t = texture(tile, UV);
	vec3 nt = texture(tile_n, UV).xyz * 2.0 - 1.0;
	vec3 c = paint * t.rgb * gain;
	float r = clamp(t.a, 0.12, 1.0);
	vec3 n = normalize(normalize(wn) + (wt * nt.x + wb * nt.y) * relief);
	vec3 v = normalize(CAMERA_POSITION_WORLD - wp);
	float f = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 4.0) * (1.0 - r);
	vec3 col = glow * (c * clamp(1.0 + (nt.y * 0.9 + nt.x * 0.35) * relief, 0.35, 1.8) + f * (0.10 + 0.35 * metal));
	vec3 l = torch_p - wp;
	float d = length(l);
	l /= d;
	float cone = dot(-l, torch_d);
	if (cone > torch_k.y && d < torch_k.x) {
		float q = d / torch_k.x;
		q *= q;
		float a = max(1.0 - q * q, 0.0);
		a *= a * pow(max(d, 0.4), -torch_k.z) * (1.0 - pow(max((1.0 - cone) / (1.0 - torch_k.y), 0.001), torch_k.w));
		float nl = max(dot(n, l), 0.0);
		float g = pow(max(dot(n, normalize(l + v)), 0.0), mix(110.0, 8.0, r)) * (1.0 - r) * (0.25 + metal);
		col += torch_c * a * nl * (c + g);
	}
	if (shot_c.r > 0.001) {
		vec3 s = shot_p - wp;
		float e = length(s);
		float a = max(1.0 - pow(e / 9.0, 4.0), 0.0);
		col += shot_c * a * a / max(e, 0.5) * max(dot(n, s / e), 0.0) * c;
	}
	ALBEDO = col;
}
