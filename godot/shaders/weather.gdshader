// Snow, dust, pollen and fireflies round the camera (scripts/weather.gd). Every grain is a small quad that faces the
// camera, stretched a little along the wind, and never thinner than a pixel, so it fades with distance and does not
// flicker.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;
uniform vec3 box = vec3(24.0);
uniform vec3 off = vec3(0.0);       // how far the wind has carried the grains (wrapped to the box)
uniform vec3 streak = vec3(0.0);    // metres of motion blur
uniform vec3 tone = vec3(1.0);
uniform float size = 0.015;
uniform float alpha = 0.8;
uniform float flutter = 0.3;
uniform float night = 0.0;
uniform float night_glow = 0.0;     // 1: at night the grains are fireflies
global uniform float sky_time;
varying flat vec4 ink;

void vertex() {
	vec3 r = MODEL_MATRIX[3].xyz;
	vec3 cam = CAMERA_POSITION_WORLD;
	float id = fract(r.x * 77.7 + r.y * 31.3 + r.z * 13.1);
	vec3 wander = vec3(sin(sky_time * (0.5 + id) + r.z * 40.0), 0.4 * sin(sky_time * (0.4 + r.x) + id * 30.0), cos(sky_time * (0.6 + r.y) + r.x * 40.0)) * flutter;
	vec3 d = (fract(r + (off + wander - cam) / box) - 0.5) * box;
	float dist = length(d);
	float fly = night_glow * night;
	float s = size * mix(0.55, 1.35, id) * mix(1.0, 3.2, fly);
	// thinner than about a pixel: draw a pixel, fainter
	float px = dist * 1.3 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float w = max(s, px);
	float a = alpha * (s / w) * (s / w);
	a = mix(a, sqrt(a), 0.35);
	// clear of the eye, and gone before the edge of the box
	a *= smoothstep(0.5, 1.4, dist) * (1.0 - smoothstep(box.x * 0.34, box.x * 0.49, length(d.xz)));
	vec3 col = tone;
	if (night_glow > 0.5) {
		float blink = pow(max(0.0, sin(sky_time * (0.5 + 0.9 * id) + id * 60.0)), 3.0);
		float keep = step(0.55, fract(id * 7.31));           // a few of them, near the ground
		a = mix(a, min(1.0, blink * 1.4) * keep * smoothstep(0.5, 1.4, dist), night);
		col = mix(col, vec3(0.75, 1.0, 0.18) * 3.0, night);
	}
	ink = vec4(col, a);
	vec3 vd = (VIEW_MATRIX * vec4(d, 0.0)).xyz;
	vec3 vs = (VIEW_MATRIX * vec4(streak * (1.0 - fly), 0.0)).xyz;
	vec2 ax = vs.xy; float l = length(ax);
	ax = l > 1e-4 ? ax / l : vec2(1.0, 0.0);
	vec2 q = VERTEX.xy;
	vec2 p = ax * q.x * (w + l * 0.5) + vec2(-ax.y, ax.x) * q.y * w;
	if (a < 0.004) p = vec2(0.0);
	VERTEX = vd + vec3(p, 0.0);
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float a = ink.a * (1.0 - smoothstep(0.25, 1.0, r));
	if (a < 0.004) discard;
	ALBEDO = ink.rgb;
	ALPHA = a;
}
