shader_type canvas_item;
// The tactical map: the ground's own heights and colours drawn as a shaded relief sheet with contour lines and the
// kilometre grid, worked out per screen pixel so it is sharp at any size.
uniform sampler2D hgt : filter_linear, repeat_disable;
uniform sampler2D col : source_color, filter_linear, repeat_disable;
uniform float half_m = 1000.0;     // metres from the middle to the edge
uniform float step_m = 5.0;        // between contours; every fifth is heavier
uniform float cells = 8.0;         // grid squares across
uniform vec3 paper : source_color = vec3(0.60, 0.62, 0.55);

float h(vec2 uv) { return texture(hgt, uv).r; }

float contour(float v, float every, float w) {
	float x = v / every;
	float d = abs(fract(x - 0.5) - 0.5) / max(fwidth(x), 1e-5);
	float dense = 1.0 - smoothstep(0.18, 0.45, fwidth(x));   // on cliffs the lines run together: let them go
	return (1.0 - smoothstep(w - 0.6, w + 0.6, d)) * dense;
}

void fragment() {
	vec2 e = vec2(1.0 / float(textureSize(hgt, 0).x), 0.0);
	float m = 2.0 * half_m * e.x;                              // metres per height sample
	// height and slope smoothed over a few samples, so the relief shows landforms and the contours run clean
	float c = h(UV) * 0.36 + (h(UV + e.xy) + h(UV - e.xy) + h(UV + e.yx) + h(UV - e.yx)) * 0.16;
	vec2 g1 = vec2(h(UV + e.xy) - h(UV - e.xy), h(UV + e.yx) - h(UV - e.yx)) / (2.0 * m);
	vec2 g2 = vec2(h(UV + 3.0 * e.xy) - h(UV - 3.0 * e.xy), h(UV + 3.0 * e.yx) - h(UV - 3.0 * e.yx)) / (6.0 * m);
	vec2 g = g1 * 0.5 + g2 * 0.9;
	vec3 n = normalize(vec3(-g.x * 2.4, 1.0, -g.y * 2.4));
	float sh = dot(n, normalize(vec3(-0.6, 0.75, -0.6)));      // lit from the north-west
	vec3 a = texture(col, UV).rgb;
	float l = dot(a, vec3(0.3, 0.59, 0.11));
	a = mix(mix(vec3(l), a, 0.75), paper * (0.35 + l), 0.35);
	a *= 1.0 - 0.28 * smoothstep(0.55, 0.95, l);              // snow keeps some tone for the lines and names
	a *= 0.40 + 0.90 * smoothstep(0.05, 1.0, sh);
	a = mix(a, vec3(0.10, 0.07, 0.04), contour(c, step_m, 0.55) * 0.30);
	a = mix(a, vec3(0.08, 0.05, 0.03), contour(c, step_m * 5.0, 0.9) * 0.45);
	vec2 q = UV * cells;
	vec2 d = abs(fract(q - 0.5) - 0.5) / fwidth(q);
	a = mix(a, vec3(0.92, 0.97, 0.93), (1.0 - smoothstep(0.2, 1.1, min(d.x, d.y))) * 0.20);
	vec2 v = abs(UV - 0.5) * 2.0;
	a *= 1.0 - 0.28 * smoothstep(0.82, 1.0, max(v.x, v.y));
	COLOR = vec4(a, 1.0);
}
