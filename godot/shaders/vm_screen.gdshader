// The little instrument screens on the DEW-7 and the RAD-7: a dark phosphor face with a graticule, a live trace and scan
// lines, drawn in the model's own space (the DEW's faces the shooter, the RAD's faces up).
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 phosphor : source_color = vec3(0.30, 1.0, 0.62);
uniform float bright = 0.9;
varying vec3 op;
varying float up;
void vertex() {
	op = VERTEX;
	up = step(0.5, abs(NORMAL.y));
}
void fragment() {
	vec2 p = mix(op.xy, op.xz * vec2(1.0, -1.0), up) * 1000.0;   // millimetres
	vec2 aw = fwidth(p) + 0.001;
	vec2 g = abs(fract(p / 7.0 - 0.5) - 0.5) * 7.0;
	float grid = max(1.0 - smoothstep(0.2, 0.2 + aw.x, g.x), 1.0 - smoothstep(0.2, 0.2 + aw.y, g.y));
	float t = TIME * 1.4;
	float mid = mix(83.0, 38.0, up);
	float y = mid + 3.2 * sin(p.x * 0.35 + t * 2.0) * sin(p.x * 0.11 - t) + 1.2 * sin(p.x * 1.3 - t * 5.0);
	float trace = 1.0 - smoothstep(0.35, 0.35 + aw.y * 1.5, abs(p.y - y));
	float glow = exp(-abs(p.y - y) * 0.55) * 0.25;
	float scan = 0.88 + 0.12 * sin(p.y * 6.0);
	float v = (0.07 + grid * 0.12 + trace + glow) * scan;
	ALBEDO = vec3(0.008, 0.02, 0.015);
	EMISSION = phosphor * v * bright;
	ROUGHNESS = 0.12;
	SPECULAR = 0.5;
}
