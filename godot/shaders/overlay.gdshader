// Full-screen overlay: damage vignette, night-vision tube (green, grain, vignette), the marksman / designator scope mask
// and the flashbang whiteout.
shader_type canvas_item;
uniform float hurt = 0.0;
uniform float nv = 0.0;
uniform float scope = 0.0;      // 0..1: how far the scope is up to the eye (the tube closes in as the rifle comes up)
uniform int scope_kind = 1;     // 1: Mk11 marksman scope (mil-dot duplex reticle), 0: LD-3 designator (plain cross)
uniform vec2 scope_off = vec2(0.0);   // eye off the scope's axis (sway, steps, breathing), in lens radii: the scope shadow
uniform float scope_lit = 0.0;  // illuminated centre dot: 0 by day, 1 at night
uniform float time_s = 0.0;
uniform float white = 0.0;   // flashbang whiteout
uniform float dread = 0.0;
uniform float ring = 0.0;    // concussion: the view swims soft and washes out   // horror director: ghosting, colour fringing, closing vignette
uniform float beat = 0.0;    // concussion heartbeat: the edges close in and darken with each beat
const float SCOPE_R = 0.44;   // lens radius in screen heights when the scope is fully up
uniform sampler2D screen : hint_screen_texture, filter_linear;
// hashes without sin(): that one turns into stripes in a phone's lower precision
float h(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float soft(vec2 p) {      // smooth noise, one lump a unit
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1.0, 0.0)), f.x), mix(h(i + vec2(0.0, 1.0)), h(i + vec2(1.0, 1.0)), f.x), f.y);
}
vec3 lin(vec3 c) { return pow(max(c, 0.0), vec3(2.2)); }
void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = (uv - 0.5) * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	float r = length((uv - 0.5) * vec2(1.6, 1.0));
	vec3 col = texture(screen, uv).rgb;
	if (scope > 0.01) {
		// through the scope: the rim of the lens bends the view inward a little, with colour fringes, a faint cool
		// tint and a touch more contrast (done first so night vision and the rest still apply on top)
		float R = mix(0.95, SCOPE_R, smoothstep(0.0, 1.0, scope));
		vec2 asp = vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
		float e = clamp(length(c) / R, 0.0, 1.0);
		float bend = 0.06 * pow(e, 4.0) * scope;
		vec3 lc = vec3(texture(screen, 0.5 + c * (1.0 - bend * 0.7) / asp).r, texture(screen, 0.5 + c * (1.0 - bend) / asp).g,
			texture(screen, 0.5 + c * (1.0 - bend * 1.35) / asp).b);
		lc = mix(lc, (lc - 0.5) * 1.06 + 0.5, scope) * mix(vec3(1.0), vec3(0.97, 1.0, 1.02), scope);
		col = mix(col, max(lc, 0.0), step(e, 0.999));
	}
	if (ring > 0.01) {
		// shellshock: a soft swimming blur, colour fringes pulling apart toward the edges, a drifting double image,
		// washed-out colour, and a dark tunnel that closes in on each heartbeat
		// the blur is an even disc (two rings of taps, wider toward the edges of the view), and a third of its taps look
		// where the double image is, so that comes out as soft as the rest instead of as a second sharp picture
		vec2 br = 0.0075 * ring * (0.6 + r) * vec2(SCREEN_PIXEL_SIZE.x / SCREEN_PIXEL_SIZE.y, 1.0);
		vec2 gh = vec2(sin(time_s * 0.8), cos(time_s * 0.6)) * 0.016 * ring;
		vec3 acc = col * 1.5; float sum = 1.5;
		for (int i = 0; i < 12; i++) {
			float a = float(i) * 2.39996 + time_s * 0.3;
			vec2 at = uv + vec2(cos(a), sin(a)) * br * sqrt((float(i) + 0.7) / 12.0);
			bool twin = i % 3 == 2;
			float w = twin ? 1.2 * ring : 1.0;
			acc += texture(screen, twin ? at + gh : at).rgb * w; sum += w;
		}
		col = acc / sum;
		vec2 ca = (uv - 0.5) * 0.009 * ring * (0.4 + r);
		col = mix(col, vec3(texture(screen, uv + ca).r, col.g, texture(screen, uv - ca).b), 0.3);
		col = mix(col, vec3(dot(col, vec3(0.3, 0.59, 0.11))), 0.45 * ring);
		col *= 1.0 - smoothstep(0.25 - beat * 0.12, 1.05, r) * (ring * 0.55 + beat * 0.35);
		col *= 1.0 - beat * 0.08;
	}
	if (dread > 0.01) {
		vec2 dir = normalize(uv - 0.5 + 1e-5);
		float ca = 0.0015 * dread * 2.5 * r * r * 4.0;
		col = vec3(texture(screen, uv + dir * ca).r, col.g, texture(screen, uv - dir * ca).b);
		vec3 g2 = texture(screen, uv + vec2(0.012 * dread * sin(time_s * 1.7), 0.0)).rgb;
		col = mix(col, max(col, g2), 0.5 * dread);
		col *= 1.0 - smoothstep(0.2, 1.1, r) * dread * 0.9;
	}
	if (nv > 0.5) {
		// an image tube: gain on linear light that rolls off instead of clipping, so bright sand keeps its detail; a
		// soft halo round whatever is bright; and a fine sparkle that only the dimmest parts show. No scan lines.
		vec2 px = SCREEN_PIXEL_SIZE;
		vec3 glow = vec3(0.0);
		for (int i = 0; i < 8; i++) {
			float a = float(i) * 2.39996;
			glow += lin(texture(screen, uv + vec2(cos(a) * px.x / px.y, sin(a)) * 0.007 * sqrt((float(i) + 0.5) / 8.0)).rgb);
		}
		vec3 k = vec3(0.3, 0.59, 0.11);
		// a grain a pixel and a half across at 720 lines, and no smaller than a pixel: smooth, not blocks
		vec2 gp = c * min(480.0, 0.67 / px.y) + vec2(fract(time_s * 7.3), fract(time_s * 5.1)) * 91.0;
		float grain = soft(gp) + soft(gp * 1.9 + 17.0) - 1.0;
		float l = dot(lin(col), k) + dot(glow, k) / 8.0 * 0.22;
		float lum = l * 9.0 + 0.35 * sqrt(l) + 0.004;
		lum = lum / (1.0 + 0.8 * lum);
		lum = max(lum + grain * (0.0012 + 0.035 * lum * (1.0 - lum)), 0.0);
		// the phosphor: deep green in the dark, paler as it brightens
		vec3 g = mix(vec3(0.08, 0.95, 0.24), vec3(0.5, 1.0, 0.62), smoothstep(0.2, 1.15, lum)) * lum * 1.1;
		vec2 cc = uv - 0.5;
		g *= smoothstep(0.31, 0.13, dot(cc, cc) + cc.x * cc.x * 0.35);
		col = pow(max(g, 0.0), vec3(1.0 / 2.2));
	}
	if (hurt > 0.005) {
		// hit: the edges flush and darken, with a soft uneven border that drifts, and the picture behind them still shows
		float hk = clamp(hurt, 0.0, 1.0);
		vec2 hp = c * 3.5 + vec2(0.0, time_s * 0.15);
		float edge = r + (soft(hp) * 0.65 + soft(hp * 2.3 + 9.0) * 0.35 - 0.5) * 0.22;
		float v = smoothstep(0.32, 0.95, edge) * hk;
		col = mix(col, col * vec3(0.58, 0.12, 0.1) + vec3(0.2, 0.004, 0.008), v * 0.9);
		col *= 1.0 - smoothstep(0.55, 1.05, edge) * hk * 0.45;
	}
	if (scope > 0.01) {
		// A real rifle scope: a round lens in a black tube, the view through it refracted and fringed toward the rim,
		// a dark crescent when the eye is off the axis, and an etched mil-dot duplex reticle (thick posts outside,
		// fine crosshair and mil dots inside, a lit centre dot at night). c is in screen heights, centred.
		float px = SCREEN_PIXEL_SIZE.y;
		float R = mix(0.95, SCOPE_R, smoothstep(0.0, 1.0, scope));
		float rr = length(c);
		vec3 lens = col;
		lens *= 1.0 - smoothstep(0.7, 1.0, clamp(rr / R, 0.0, 1.0)) * 0.25 * scope;
		// scope shadow: the exit pupil sits where the eye is; off the axis a dark crescent eats in from the far side
		float sh = smoothstep(R * 1.0, R * 0.88, length(c - scope_off * R));
		lens *= mix(1.0, sh, scope);
		// faint sheen on the glass, top left
		lens += vec3(0.03, 0.035, 0.045) * smoothstep(0.35, 0.0, length(c / R - vec2(-0.45, -0.5))) * scope;
		// the reticle, etched: anti-aliased in pixels so it stays crisp at any resolution
		float ink = 0.0;
		vec2 a = abs(c);
		if (scope_kind == 1) {
			float inner = R * 0.42;    // where the fine crosshair gives way to the thick posts
			float mil = inner / 5.0;   // mil-dot spacing
			float thin = 0.7 * px;
			float thick = mix(2.2, 3.4, step(720.0, 1.0 / px)) * px;
			float ln = max(clamp((thin - a.y) / px + 0.5, 0.0, 1.0) * step(a.x, inner), clamp((thin - a.x) / px + 0.5, 0.0, 1.0) * step(a.y, inner));
			float post = max(clamp((thick - a.y) / px + 0.5, 0.0, 1.0) * smoothstep(inner - px, inner + px, a.x),
				clamp((thick - a.x) / px + 0.5, 0.0, 1.0) * smoothstep(inner - px, inner + px, a.y));
			ink = max(ln, post);
			// mil dots along both arms, and small hash marks halfway between them
			float dr = max(1.6 * px, mil * 0.09);
			for (int k = 1; k <= 4; k++) {
				float o = float(k) * mil;
				ink = max(ink, clamp((dr - length(vec2(a.x - o, a.y))) / px + 0.5, 0.0, 1.0));
				ink = max(ink, clamp((dr - length(vec2(a.x, a.y - o))) / px + 0.5, 0.0, 1.0));
				float hm = o - mil * 0.5;
				ink = max(ink, clamp((thin * 1.4 - abs(a.x - hm)) / px + 0.5, 0.0, 1.0) * step(a.y, 3.0 * px));
				ink = max(ink, clamp((thin * 1.4 - abs(a.y - hm)) / px + 0.5, 0.0, 1.0) * step(a.x, 3.0 * px));
			}
			// gap at the very centre so the lit dot (or the target) reads
			ink *= smoothstep(mil * 0.18, mil * 0.3, rr);
		} else {
			float thin = 0.9 * px;
			ink = max(clamp((thin - a.y) / px + 0.5, 0.0, 1.0), clamp((thin - a.x) / px + 0.5, 0.0, 1.0)) * step(rr, R);
		}
		lens = mix(lens, vec3(0.01), ink * smoothstep(0.3, 0.8, scope));
		if (scope_kind == 1) {
			float dot_ = clamp((max(1.6 * px, R * 0.006) - rr) / px + 0.5, 0.0, 1.0);
			lens = mix(lens, mix(vec3(0.01), vec3(1.0, 0.16, 0.08), scope_lit), dot_ * smoothstep(0.3, 0.8, scope));
			lens += vec3(1.0, 0.1, 0.05) * scope_lit * 0.25 * exp(-rr / (R * 0.012)) * scope;
		}
		// the tube: a dark metal rim catching a little light, then black
		float rim = smoothstep(R - px, R + px, rr);
		vec3 tube = vec3(0.035, 0.037, 0.04) * (1.0 - smoothstep(R, R + 0.02, rr)) + vec3(0.006);
		vec3 outside = mix(col, tube, smoothstep(0.0, 0.65, scope));
		col = mix(lens, outside, rim);
	}
	col = mix(col, vec3(1.0), clamp(white, 0.0, 1.0));
	COLOR = vec4(col, 1.0);
}
