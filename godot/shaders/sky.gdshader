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
uniform sampler2D pack : repeat_enable, filter_linear_mipmap;

float h3(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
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
	vec3 col = atmosphere(d, s);
	float day = smoothstep(-0.16, 0.2, s.y);
	// sun disc
	float cs = dot(d, s);
	vec3 sc = mix(vec3(1.0, 0.5, 0.2), vec3(1.0, 0.95, 0.85), smoothstep(0.0, 0.35, s.y));
	col += sc * smoothstep(0.99975, 0.9999, cs) * 40.0 * smoothstep(-0.03, 0.01, d.y);
	// night: stars, moon
	float night = 1.0 - day;
	if (night > 0.01 && d.y > 0.0) {
		vec3 q = d * 420.0; vec3 c = floor(q); float r = h3(c);
		float star = step(0.9965, r) * smoothstep(0.42, 0.0, length(fract(q) - 0.5)) * (0.4 + 0.6 * h3(c + 3.1));
		float tw = 0.75 + 0.25 * sin(time_s * 3.0 + r * 80.0);
		col += vec3(0.85, 0.9, 1.0) * star * tw * 3.5 * night * smoothstep(0.0, 0.2, d.y);
		// milky band
		float mw = exp(-pow(dot(d, normalize(vec3(0.45, 0.25, 0.86))) * 3.2, 2.0)) * fbmc(d.xz * 0.6 + d.y * 0.3);
		col += vec3(0.08, 0.09, 0.13) * mw * night * 0.6;
		vec3 m = normalize(moon_dir); float cm = dot(d, m);
		col += vec3(0.9, 0.92, 1.0) * smoothstep(0.99955, 0.9997, cm) * 6.0 * night;
		col += vec3(0.12, 0.14, 0.2) * pow(max(cm, 0.0), 40.0) * night;
	}
	// aurora (Antarctic): a few folded curtains sampled at stacked heights
	if (aurora > 0.0 && d.y > 0.02 && night > 0.05) {
		vec3 acc = vec3(0.0);
		for (int i = 0; i < 10; i++) {
			float f = (float(i) + 0.5) / 10.0; float hh = mix(1.0, 4.4, f);
			vec2 p = d.xz * (hh / d.y) * 0.2;
			p += (vec2(n2(p * 0.08 + vec2(time_s * 0.0006, 0.0)), n2(p * 0.08 + vec2(0.5, -time_s * 0.0005))) - 0.5) * 1.5;
			float yy = p.y * 2.1 + sin(p.x * 1.2 + time_s * 0.017) * 0.4; float id = floor(yy + 0.5), dy = yy - id;
			float sheet = exp(-dy * dy * 120.0) + 0.3 * exp(-dy * dy * 12.0);
			float amp = smoothstep(0.3, 0.85, n2(vec2(id * 0.37, p.x * 0.055 - time_s * 0.002)));
			float rays = 0.2 + 0.8 * n2(vec2(p.x * 0.9 + time_s * 0.01, id * 0.11));
			vec3 ac = mix(vec3(0.16, 1.0, 0.42), vec3(0.75, 0.12, 0.42), smoothstep(0.35, 0.9, f));
			acc += ac * sheet * amp * rays * exp(-f * 2.3);
		}
		col += acc * 0.45 * aurora * night * smoothstep(0.02, 0.16, d.y);
	}
	// cloud deck
	if (d.y > 0.0) {
		vec2 cp = d.xz / (d.y + 0.1) * 0.06 + vec2(time_s * 0.0009, time_s * 0.0004);
		vec2 wp = cp + (vec2(texture(pack, cp * 0.5).g, texture(pack, cp * 0.5 + 0.37).g) - 0.5) * 0.25;
		cp = wp;
		float big = texture(pack, cp * 0.23).g;
		float cn = fbmc(cp) * 0.75 + big * 0.5;
		float cut = 0.8 - cloud_cov * 0.45;
		float dens = smoothstep(cut - 0.05, cut + 0.2, cn);
		dens *= smoothstep(0.0, 0.1, d.y);
		float thick = smoothstep(cut, cut + 0.45, cn);
		float lit = clamp(0.75 + (fbmc(cp + s.xz * 0.015) * 0.75 + big * 0.5 - cn) * 4.0, 0.0, 1.3);
		vec3 sun_c = mix(vec3(1.0, 0.6, 0.38), vec3(1.0, 0.98, 0.95), smoothstep(0.0, 0.4, s.y));
		vec3 shade_c = mix(atmosphere(vec3(d.x, 0.05, d.z), s) * 0.85, vec3(0.45, 0.47, 0.52) * day, 0.4);
		vec3 cl = mix(shade_c, sun_c * (1.05 + 0.9 * pow(max(cs, 0.0), 5.0)), lit * day * (1.0 - thick * 0.45));
		cl = mix(cl, vec3(0.015, 0.018, 0.028), night * 0.9);
		col = mix(col, cl, dens * 0.92);
	}
	// below the horizon: the ground haze
	if (d.y < 0.0) col = mix(col, atmosphere(vec3(d.x, 0.0, d.z), s) * 0.55, smoothstep(0.0, -0.08, d.y));
	COLOR = col;
}
