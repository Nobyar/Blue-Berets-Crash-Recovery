// Sky: analytic day/dusk/night gradient with Mie sun halo and disc, drifting fbm cloud deck lit by the sun,
// stars and a moon at night, and Antarctic aurora curtains.
shader_type sky;
render_mode use_debanding;

uniform vec3 sun_dir = vec3(0.0, 0.2, -1.0);
uniform vec3 moon_dir = vec3(0.35, 0.72, -0.6);
uniform vec3 haze = vec3(0.62, 0.48, 0.33);
uniform float cloud_cov = 0.45;
uniform float aurora = 0.0;
uniform float time_s = 0.0;
// the browser game's sky (02_world.js updateEnv + sky ShaderMaterial): colours set from the time of day by world.gd
uniform vec3 zenith = vec3(0.12, 0.3, 0.78);
uniform vec3 horizon = vec3(0.72, 0.78, 0.86);
uniform vec3 sun_col = vec3(1.0, 0.96, 0.88);
uniform vec3 fog_col = vec3(0.72, 0.78, 0.86);
uniform float fog_mix = 0.0;
uniform float night = 0.0;
uniform sampler2D pack : repeat_enable, filter_linear_mipmap;

float h3(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float n3(vec3 p) { vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z); }
float an2(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h3(vec3(i, 0.0)), h3(vec3(i + vec2(1, 0), 0.0)), f.x), mix(h3(vec3(i + vec2(0, 1), 0.0)), h3(vec3(i + vec2(1, 1), 0.0)), f.x), f.y); }
float aur_f(vec2 q, float t) { vec2 w = q * 0.2;
	w += (vec2(an2(w * 1.6 + vec2(t * 0.011, 0.0)), an2(w * 1.6 + vec2(5.2, -t * 0.009))) - 0.5) * 1.5;
	w += (vec2(an2(w * 4.7 + vec2(0.0, t * 0.035)), an2(w * 4.7 + vec2(t * 0.03, 3.1))) - 0.5) * 0.26;
	float y = w.y * 2.1 + sin(w.x * 1.2 + t * 0.017) * 0.4; float id = floor(y + 0.5), dy = y - id;
	float sheet = exp(-dy * dy * 120.0) + 0.3 * exp(-dy * dy * 12.0);
	float amp = smoothstep(0.3, 0.85, an2(vec2(id * 3.7 + 0.5, w.x * 0.55 - t * 0.022))) * (0.55 + 0.45 * sin(t * 0.07 + id * 2.1 + w.x * 0.8));
	float rays = 0.15 + 0.85 * pow(an2(vec2(w.x * 34.0 + t * 0.5 * (mod(id, 2.0) * 2.0 - 1.0), id * 11.0)), 1.6) * (0.6 + 0.4 * an2(vec2(w.x * 9.0 - t * 0.2, id)));
	return sheet * max(amp, 0.0) * rays; }
float n2(vec2 p) { return texture(pack, p).g; }
float fbmc(vec2 p) { float s = 0.0, a = 0.5; for (int i = 0; i < 5; i++) { s += a * texture(pack, p).g; p *= 2.03; a *= 0.5; } return s; }

vec3 atmosphere(vec3 d, vec3 s) {
	float sh = s.y;
	float day = smoothstep(-0.16, 0.2, sh);
	float dusk = smoothstep(-0.2, 0.02, sh) * (1.0 - smoothstep(0.05, 0.42, sh));
	vec3 zen = mix(vec3(0.004, 0.007, 0.018), mix(vec3(0.07, 0.14, 0.34), vec3(0.06, 0.2, 0.55), smoothstep(0.05, 0.4, sh)), day);
	vec3 hor_day = mix(vec3(0.62, 0.74, 0.88), haze * 1.25, 0.35);
	vec3 hor = mix(vec3(0.02, 0.028, 0.045), hor_day, day);
	float az = max(dot(normalize(d.xz + 1e-4), normalize(s.xz + 1e-4)), 0.0);
	hor = mix(hor, vec3(1.0, 0.45, 0.18) * (0.5 + 0.8 * az), dusk * pow(az, 3.0) * 0.9);
	hor = mix(hor, vec3(0.55, 0.62, 0.78), dusk * (1.0 - pow(az, 3.0)) * 0.35);
	float y = max(d.y, 0.0);
	vec3 col = mix(hor, zen, pow(y, 0.42));
	col = mix(col, hor * 0.95, exp(-y * 28.0) * 0.6);
	float cs = max(dot(d, s), 0.0);
	vec3 sc = mix(vec3(1.0, 0.45, 0.18), vec3(1.0, 0.92, 0.8), smoothstep(0.0, 0.35, sh));
	col += sc * (pow(cs, 6.0) * 0.18 + pow(cs, 64.0) * 0.5) * smoothstep(-0.08, 0.05, sh);
	return col;
}

void sky() {
	vec3 d = EYEDIR;
	vec3 s = normalize(sun_dir);
	float h = max(d.y, 0.0);
	vec3 col = mix(horizon, zenith, pow(h, 0.42));
	float sd = max(dot(d, s), 0.0);
	col += sun_col * (smoothstep(0.99985, 0.99995, sd) * 40.0 + pow(sd, 300.0) * 1.2 + pow(sd, 10.0) * 0.22);
	float cs = sd;
	// night: stars, moon
	if (night > 0.01 && d.y > 0.0) {
		// stars: two layers (many faint, few bright), coloured by type, crowding toward the galactic band (JS: 14000 points)
		vec3 mwN = normalize(vec3(0.45, 0.25, 0.86));
		float b = dot(d, mwN);
		float near_band = exp(-b * b * 18.0);
		for (int L = 0; L < 2; L++) {
			float sc = L == 0 ? 520.0 : 230.0;
			vec3 q = d * sc; vec3 c = floor(q); float r = h3(c + float(L) * 17.0);
			float thr = L == 0 ? 0.985 - near_band * 0.02 : 0.9965;
			float pt = smoothstep(L == 0 ? 0.32 : 0.4, 0.0, length(fract(q) - 0.5));
			float star = step(thr, r) * pt * (0.25 + 0.75 * h3(c + 3.1));
			float tw = 0.75 + 0.25 * sin(time_s * 3.0 + r * 80.0);
			float ty = h3(c + 9.7);
			vec3 tc = ty < 0.1 ? vec3(0.72, 0.84, 1.2) : ty < 0.55 ? vec3(0.95, 0.97, 1.05) : ty < 0.8 ? vec3(1.05, 0.97, 0.82) : ty < 0.95 ? vec3(1.12, 0.82, 0.58) : vec3(1.15, 0.68, 0.48);
			col += tc * star * tw * (L == 0 ? 2.5 : 9.0) * night * smoothstep(0.0, 0.2, d.y);
		}
		// the Milky Way (JS): a band with a bright core, clumps and a dark rift
		vec3 gc = normalize(cross(mwN, vec3(0.0, 1.0, 0.0)));
		float lc = dot(normalize(d - mwN * b), gc);
		float core = exp(-(1.0 - lc) * 3.2);
		float band = exp(-b * b * (26.0 - 15.0 * core)) * (0.4 + 1.2 * core);
		float nn = n3(d * 4.0) * 0.5 + n3(d * 9.5) * 0.3 + n3(d * 24.0) * 0.2;
		float clump = smoothstep(0.32, 0.78, nn);
		float rift = smoothstep(0.45, 0.68, n3(d * 6.0 + 3.0) * 0.65 + n3(d * 16.0 + 1.0) * 0.35) * exp(-(b + 0.015) * (b + 0.015) * 260.0) * (0.55 + 0.6 * core);
		vec3 mwc = mix(vec3(0.045, 0.055, 0.085), vec3(0.075, 0.064, 0.05), core);
		col += night * band * mwc * (0.3 + 1.5 * clump * clump) * (1.0 - 0.85 * clamp(rift, 0.0, 1.0)) * smoothstep(0.0, 0.3, d.y) * 1.6;
		vec3 m = normalize(moon_dir); float cm = dot(d, m);
		col += vec3(0.9, 0.92, 1.0) * smoothstep(0.99955, 0.9997, cm) * 6.0 * night;
		col += vec3(0.12, 0.14, 0.2) * pow(max(cm, 0.0), 40.0) * night;
	}
	// aurora (Antarctic): the JS AUR_GLSL, curtains sampled on 22 stacked height layers (1.0-4.4) so folds, rays
	// and the green-to-red height colouring come out in perspective; jittered per pixel like the JS
	if (aurora > 0.0 && d.y > 0.02 && night > 0.01) {
		vec3 acc = vec3(0.0); float j = h3(vec3(FRAGCOORD.xy, 1.0));
		for (int i = 0; i < 22; i++) {
			float f = (float(i) + j) / 22.0; float hh = mix(1.0, 4.4, f);
			float a = aur_f(d.xz * (hh / d.y), time_s); if (a < 0.002) continue;
			float prof = smoothstep(0.0, 0.02, f) * exp(-f * 2.3);
			vec3 ac = mix(vec3(0.16, 1.0, 0.42), vec3(0.75, 0.12, 0.42), smoothstep(0.35, 0.9, f));
			ac = mix(vec3(0.9, 0.25, 0.6), ac, smoothstep(0.0, 0.06, f) * 0.7 + 0.3);
			acc += ac * a * prof;
		}
		col += acc * (3.3 / 22.0) * smoothstep(0.02, 0.16, d.y) * aurora * night;
	}
	// cloud deck (JS: three octaves of value noise over a flat deck, lit toward the sun)
	if (d.y > 0.01 && cloud_cov > 0.0) {
		vec2 q = d.xz / (d.y + 0.16) * 1.25 + vec2(time_s * 0.003, time_s * 0.001);
		float cl = n3(vec3(q, 1.0)) * 0.5 + n3(vec3(q * 2.3, 4.0)) * 0.3 + n3(vec3(q * 5.3, 7.0)) * 0.2;
		cl = smoothstep(0.62 - cloud_cov * 0.22, 0.86 - cloud_cov * 0.14, cl) * smoothstep(0.01, 0.16, d.y);
		vec3 lit = mix(horizon * 1.15, vec3(dot(horizon + zenith, vec3(0.4))), 0.45) + sun_col * (pow(sd, 5.0) * 0.9 + 0.08) * (1.0 - night);
		col = mix(col, lit, cl * (0.75 - 0.6 * night));
	}
	if (d.y < 0.0) col = mix(horizon, fog_col, clamp(-d.y * 6.0, 0.0, 1.0));
	col = mix(col, fog_col, fog_mix * (1.0 - 0.5 * h));
	COLOR = col;
}
