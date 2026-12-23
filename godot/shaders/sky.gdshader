// Sky: a graded atmosphere with the glow round the sun, a cumulus deck marched through its thickness and lit from the
// sun's side, high cirrus, stars, Milky Way, a cratered moon, and the Antarctic aurora. world.gd sets the colours from
// the time of day (SKY_KEYS). The copy of the sky that lights reflections (AT_CUBEMAP_PASS) skips everything costly.
shader_type sky;
render_mode use_debanding;

global uniform float sky_time;      // seconds; global so the drifting clouds don't rebuild the reflections every frame
uniform vec3 sun_dir = vec3(0.0, 0.2, -1.0);
uniform vec3 moon_dir = vec3(0.35, 0.72, -0.6);
uniform float cloud_cov = 0.45;
uniform float aurora = 0.0;
uniform vec3 zenith = vec3(0.06, 0.18, 0.5);
uniform vec3 middle = vec3(0.17, 0.35, 0.7);
uniform vec3 horizon = vec3(0.55, 0.66, 0.8);
uniform vec3 glow = vec3(0.4, 0.36, 0.28);      // light scattered round the sun
uniform vec3 sun_col = vec3(1.0, 0.96, 0.88);
uniform vec3 cloud_lit = vec3(1.0);
uniform vec3 cloud_dark = vec3(0.4, 0.45, 0.55);
uniform vec3 fog_col = vec3(0.72, 0.78, 0.86);
uniform vec3 ground = vec3(0.2);     // light coming back up off the land, for the reflection copy
uniform float fog_mix = 0.0;
uniform float night = 0.0;
uniform int cloud_steps = 8;        // Settings.QUALITY csteps
uniform sampler2D pack : repeat_enable, filter_linear_mipmap;    // tools/gen_sky.py

float h3(vec3 p) { p = fract(p * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
float an2(vec2 p) { return textureLod(pack, p / 128.0, 0.0).r; }
float n3(vec3 p) { float i = floor(p.z), f = p.z - i; f = f * f * (3.0 - 2.0 * f);
	return mix(an2(p.xy + i * vec2(37.0, 17.0)), an2(p.xy + (i + 1.0) * vec2(37.0, 17.0)), f); }

// wide > 1 where the samples stand further apart than a curtain is thick (low in the sky): spread, not stripes
float aur_f(vec2 q, float t, float wide) { vec2 w = q * 0.2;
	w += (vec2(an2(w * 1.6 + vec2(t * 0.011, 0.0)), an2(w * 1.6 + vec2(5.2, -t * 0.009))) - 0.5) * 1.5;
	w += (vec2(an2(w * 4.7 + vec2(0.0, t * 0.035)), an2(w * 4.7 + vec2(t * 0.03, 3.1))) - 0.5) * 0.26;
	float y = w.y * 2.1 + sin(w.x * 1.2 + t * 0.017) * 0.4; float id = floor(y + 0.5), dy = y - id;
	float sheet = exp(-dy * dy * 120.0 / (wide * wide)) / wide + 0.3 * exp(-dy * dy * 12.0);
	float amp = smoothstep(0.3, 0.85, an2(vec2(id * 3.7 + 0.5, w.x * 0.55 - t * 0.022))) * (0.55 + 0.45 * sin(t * 0.07 + id * 2.1 + w.x * 0.8));
	float rays = 0.15 + 0.85 * pow(an2(vec2(w.x * 34.0 + t * 0.5 * (mod(id, 2.0) * 2.0 - 1.0), id * 11.0)), 1.6) * (0.6 + 0.4 * an2(vec2(w.x * 9.0 - t * 0.2, id)));
	return sheet * max(amp, 0.0) * mix(rays, 0.42, clamp((wide - 1.0) * 0.4, 0.0, 1.0)); }

// cumulus density at a point of the deck; h runs 0 (flat base) to 1 (tops)
float cloud(vec2 p, float h, float cut) {
	float b = textureLod(pack, p * 0.11, 0.0).g;
	float e = textureLod(pack, p * 0.37 + vec2(h * 0.05, 0.3), 0.0).b;
	float shape = b - cut - h * h * 0.30 - (1.0 - e) * (0.10 + 0.10 * h);
	return clamp(shape * 7.0, 0.0, 1.0) * smoothstep(0.0, 0.10, h + 0.02);
}

vec3 stars(vec3 d, vec3 mw) {
	vec3 o = vec3(0.0);
	float b = dot(d, mw);
	float near_band = exp(-b * b * 18.0);
	for (int L = 0; L < 2; L++) {
		float sc = L == 0 ? 330.0 : 150.0;
		vec3 q = d * sc; vec3 c = floor(q); float r = h3(c + float(L) * 17.0);
		float thr = L == 0 ? 0.985 - near_band * 0.03 : 0.9965;
		if (r < thr) continue;
		// the star sits somewhere inside its cell and is drawn as a soft round point
		vec3 off = vec3(h3(c + 1.7), h3(c + 5.3), h3(c + 8.9)) * 0.4 + 0.3;
		float pt = exp(-dot(fract(q) - off, fract(q) - off) * (L == 0 ? 42.0 : 60.0));
		float ty = h3(c + 9.7);
		vec3 tc = ty < 0.15 ? vec3(0.72, 0.84, 1.2) : ty < 0.6 ? vec3(0.95, 0.97, 1.05) : ty < 0.85 ? vec3(1.08, 0.95, 0.78) : vec3(1.15, 0.72, 0.5);
		float m = h3(c + 3.1);
		o += tc * pt * (0.15 + 0.85 * m * m) * (0.8 + 0.2 * sin(sky_time * (2.0 + 2.0 * m) + r * 800.0)) * (L == 0 ? 5.0 : 16.0);
	}
	return o;
}

void sky() {
	vec3 d = EYEDIR;
	vec3 s = normalize(sun_dir);
	float h = max(d.y, 0.0);
	float sd = max(dot(d, s), 0.0);
	// atmosphere: three bands, a warm fan on the sun's side low down, and the earth's shadow opposite at dusk
	vec3 col = mix(horizon, middle, smoothstep(0.0, 0.30, h));
	col = mix(col, zenith, smoothstep(0.10, 0.85, h));
	float az = max(dot(normalize(d.xz + 1e-4), normalize(s.xz + 1e-4)) * 0.5 + 0.5, 0.0);
	col += glow * (pow(az, 5.0) * exp(-h * 7.0) * 0.55 + pow(sd, 9.0) * 0.30 + pow(sd, 70.0) * 0.55);
	if (AT_CUBEMAP_PASS) {
		// enough for ambient reflections: the gradient, the glow and a wash of cloud
		col = mix(col, mix(cloud_dark, cloud_lit, 0.5), cloud_cov * 0.45 * smoothstep(0.0, 0.2, h));
		if (night > 0.01) col += vec3(0.05, 0.30, 0.14) * aurora * night * smoothstep(0.1, 0.6, h) * 0.12;
		if (d.y < 0.0) col = mix(horizon, ground, clamp(-d.y * 4.0, 0.0, 1.0));
		COLOR = col * 1.45;     // dark gear in the shade lives off this light
	} else {
		float clear = 1.0;     // how much of what lies behind the clouds comes through
		vec3 over = vec3(0.0);
		vec3 m = normalize(moon_dir);
		float cm = dot(d, m);
		if (d.y > 0.015 && cloud_cov > 0.0) {
			float fade = smoothstep(0.015, 0.15, d.y);
			vec2 drift = vec2(sky_time * 0.0035, sky_time * 0.0012);
			vec2 q = d.xz / (d.y + 0.13);
			// cirrus, far above
			float ci = textureLod(pack, q * 0.055 + drift * 0.3 + 0.37, 0.0).a;
			float cg = textureLod(pack, q * 0.031 + drift * 0.2, 0.0).g;
			float cir = smoothstep(0.35, 1.0, ci) * smoothstep(0.42, 0.85, cg) * (0.30 + 0.25 * cloud_cov) * fade * (1.0 - 0.6 * night);
			vec3 lc = mix(cloud_lit, horizon * 1.2, 0.35) + glow * pow(sd, 7.0) * 1.4;
			over += lc * cir; clear *= 1.0 - cir;
			// cumulus: walk up through the deck; at each step ask how much cloud stands between there and the sun
			float cut = 0.80 - cloud_cov * 0.52 + night * (0.10 + cloud_cov * 0.36);      // nights are clearer, for the stars
			float n = float(cloud_steps);
			vec2 base = q * 1.15 + drift;
			vec2 up = q * 0.34; up *= min(1.0, 0.42 / (length(up) + 1e-4));    // low down the slices would part company
			vec3 lsrc = night > 0.5 ? m : s;
			vec2 ls = lsrc.xz / (abs(lsrc.y) + 0.45) * 0.16;
			float den = 0.0; float lum = 0.0; float tr = 1.0;
			for (int i = 0; i < cloud_steps; i++) {
				float hh = (float(i) + 0.5) / n;
				vec2 p = base + up * hh;
				float a = cloud(p, hh, cut);
				if (a > 0.004) {
					float sh = cloud(p + ls, min(hh + 0.20, 1.0), cut) + 0.7 * cloud(p + ls * 2.4, min(hh + 0.45, 1.0), cut);
					float lit = exp(-sh * 1.25) * (0.45 + 0.55 * hh);
					float k = a * (1.0 - exp(-11.0 / n)) ;
					lum += lit * k * tr; den += k * tr; tr *= 1.0 - k;
					if (tr < 0.03) break;
				}
			}
			if (den > 0.001) {
				lum /= den;
				float al = smoothstep(0.0, 0.9, den) * fade;
				vec3 cc = mix(cloud_dark, cloud_lit, clamp(lum * 1.35, 0.0, 1.0));
				cc += glow * pow(sd, 6.0) * (1.6 * (1.0 - den) + 0.35);               // bright rims toward the sun
				cc += vec3(0.07, 0.085, 0.12) * pow(max(cm, 0.0), 60.0) * night * (1.3 - den);
				cc = mix(horizon, cc, smoothstep(0.02, 0.30, d.y) * 0.75 + 0.25);      // far clouds sink into the haze
				over = mix(over, cc, al); clear *= 1.0 - al;
			}
		}
		vec3 back = vec3(0.0);
		back += sun_col * (smoothstep(0.99986, 0.99993, sd) * 40.0 + pow(sd, 900.0) * 1.5);
		if (night > 0.01 && d.y > 0.0) {
			float up = smoothstep(0.0, 0.25, d.y);
			vec3 mw = normalize(vec3(0.45, 0.25, 0.86));
			back += stars(d, mw) * night * up;
			float b = dot(d, mw);
			vec3 gc = normalize(cross(mw, vec3(0.0, 1.0, 0.0)));
			float lc = dot(normalize(d - mw * b), gc);
			float core = exp(-(1.0 - lc) * 3.2);
			float band = exp(-b * b * (26.0 - 15.0 * core)) * (0.4 + 1.2 * core);
			if (band > 0.01) {
				float nn = n3(d * 4.0 + 9.0) * 0.45 + n3(d * 9.5 + 9.0) * 0.27 + n3(d * 24.0 + 9.0) * 0.17 + n3(d * 55.0 + 9.0) * 0.11;
				float clump = smoothstep(0.30, 0.75, nn);
				float rift = smoothstep(0.45, 0.66, n3(d * 6.0 + 3.0) * 0.55 + n3(d * 16.0 + 1.0) * 0.30 + n3(d * 42.0 + 5.0) * 0.15) * exp(-(b + 0.015) * (b + 0.015) * 260.0) * (0.55 + 0.6 * core);
				vec3 mwc = mix(vec3(0.045, 0.058, 0.10), vec3(0.095, 0.075, 0.062), core);
				back += night * band * mwc * (0.25 + 1.6 * clump * clump) * (1.0 - 0.85 * clamp(rift, 0.0, 1.0)) * up * 2.6;
			}
			// the moon: a shaded ball with maria and rayed craters, three days past the half
			const float MR = 0.019;
			if (cm > 0.9996) {
				vec3 mx = normalize(cross(m, vec3(0.0, 1.0, 0.0))); vec3 my = cross(mx, m);
				vec2 mp = vec2(dot(d, mx), dot(d, my)) / MR;
				float r2 = dot(mp, mp);
				if (r2 < 1.0) {
					vec3 mn = vec3(mp, sqrt(1.0 - r2));
					float mar = an2(mn.xy * 2.1 + 40.0) * 0.6 + an2(mn.xy * 5.0 + 11.0) * 0.4;
					float al = 1.0 - 0.45 * smoothstep(0.42, 0.62, mar);
					al *= 0.88 + 0.24 * textureLod(pack, mn.xy * 0.10 + 0.5, 0.0).b;
					float lit = smoothstep(-0.08, 0.35, dot(mn, normalize(vec3(0.75, 0.25, 0.60))));
					back = mix(back, vec3(1.0, 0.97, 0.90) * al * (lit * 0.62 + 0.01), smoothstep(1.0, 0.93, r2) * night);
				}
			}
			back += vec3(0.16, 0.19, 0.26) * (pow(max(cm, 0.0), 30.0) * 0.05 + pow(max(cm, 0.0), 260.0) * 0.12 + pow(max(cm, 0.0), 2500.0) * 0.5) * night;
		}
		// aurora: curtains sampled on stacked height layers so folds, rays and the green-to-red colouring come out in
		// perspective; jittered per pixel
		if (aurora > 0.0 && d.y > 0.02 && night > 0.01) {
			vec3 acc = vec3(0.0); float j = 0.25 + 0.5 * fract(52.9829 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.00584))));
			int as = cloud_steps * 2;
			float wide = max(1.0, 19.0 / (float(as) * d.y));
			for (int i = 0; i < as; i++) {
				float f = (float(i) + j) / float(as); float hh = mix(1.0, 4.4, f);
				float a = aur_f(d.xz * (hh / d.y), sky_time, wide); if (a < 0.002) continue;
				float prof = smoothstep(0.0, 0.02, f) * exp(-f * 2.3);
				vec3 ac = mix(vec3(0.13, 1.0, 0.45), vec3(0.62, 0.14, 0.62), smoothstep(0.30, 0.9, f));
				ac = mix(vec3(0.9, 0.25, 0.6), ac, smoothstep(0.0, 0.06, f) * 0.7 + 0.3);
				acc += ac * a * prof;
			}
			back += acc * (4.6 / float(as)) * smoothstep(0.02, 0.16, d.y) * aurora * night;
		}
		col = (col + back) * clear + over;
		if (d.y < 0.0) col = mix(horizon, fog_col, clamp(-d.y * 6.0, 0.0, 1.0));
		COLOR = mix(col, fog_col, fog_mix * (1.0 - 0.5 * h));
	}
}
