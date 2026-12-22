// Edge smoothing and sharpening over the finished 3D picture, under the HUD (scripts/screen_smooth.gd).
// Where a pixel sits on a contrast edge it is blended along the edge (FXAA: the edge's direction from the 3x3 luma
// neighbourhood, then a short walk to both ends to tell how far the staircase step is). Elsewhere the picture is
// sharpened by contrast (CAS): soft areas, blurred by the render scale, get more, already crisp ones hardly any.
shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform float step_px = 1.0;       // one pixel of the 3D render, in screen pixels (over 1 when it is enlarged)
uniform float sharp = 0.4;         // 0 none .. 1 strongest
const float EDGE_MIN = 0.035;      // contrast below this is never an edge (sRGB luma)
const float EDGE_REL = 0.125;      // nor below this share of the brightest neighbour
const float SUBPIX = 0.6;          // how much single bright or dark pixels (leaf tips, wires, glints) are softened
const int STEPS = 6;

float luma(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }
vec3 tap(vec2 uv) { return textureLod(screen, uv, 0.0).rgb; }

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE * step_px;
	vec3 m = tap(uv);
	vec3 n = tap(uv + vec2(0.0, -px.y)), s = tap(uv + vec2(0.0, px.y));
	vec3 w = tap(uv + vec2(-px.x, 0.0)), e = tap(uv + vec2(px.x, 0.0));
	float lm = luma(m), ln = luma(n), ls = luma(s), lw = luma(w), le = luma(e);
	float lo = min(lm, min(min(ln, ls), min(lw, le)));
	float hi = max(lm, max(max(ln, ls), max(lw, le)));
	float range = hi - lo;
	if (range < max(EDGE_MIN, hi * EDGE_REL)) {
		vec3 mn = min(m, min(min(n, s), min(w, e)));
		vec3 mx = max(m, max(max(n, s), max(w, e)));
		vec3 amp = sqrt(clamp(min(mn, 1.0 - mx) / max(mx, 1e-3), 0.0, 1.0));
		vec3 k = -amp * mix(0.0, 0.2, sharp);
		COLOR = vec4(clamp((m + (n + s + w + e) * k) / (1.0 + 4.0 * k), 0.0, 1.0), 1.0);
	} else {
		float nw = luma(tap(uv - px)), se = luma(tap(uv + px));
		float ne = luma(tap(uv + vec2(px.x, -px.y))), sw = luma(tap(uv + vec2(-px.x, px.y)));
		float sub = abs((2.0 * (ln + ls + lw + le) + nw + ne + sw + se) / 12.0 - lm) / range;
		sub = smoothstep(0.0, 1.0, clamp(sub, 0.0, 1.0));
		sub = sub * sub * SUBPIX;
		float eh = abs(nw + sw - 2.0 * lw) + 2.0 * abs(ln + ls - 2.0 * lm) + abs(ne + se - 2.0 * le);
		float ev = abs(nw + ne - 2.0 * ln) + 2.0 * abs(lw + le - 2.0 * lm) + abs(sw + se - 2.0 * ls);
		bool horz = eh >= ev;
		float la = horz ? ln : lw, lb = horz ? ls : le;
		float ga = abs(la - lm), gb = abs(lb - lm);
		float across = horz ? px.y : px.x;
		if (ga >= gb) across = -across;
		float grad = max(ga, gb) * 0.25;
		float mid = 0.5 * ((ga >= gb ? la : lb) + lm);
		// from the boundary between the two rows, walk both ways until the average leaves the edge's own level
		vec2 at = uv + (horz ? vec2(0.0, across * 0.5) : vec2(across * 0.5, 0.0));
		vec2 dir = horz ? vec2(px.x, 0.0) : vec2(0.0, px.y);
		float da = 0.0, db = 0.0, ea = 0.0, eb = 0.0;
		bool ha = false, hb = false;
		float stride = 1.0;
		for (int i = 0; i < STEPS; i++) {
			if (!ha) { da += stride; ea = luma(tap(at - dir * da)) - mid; ha = abs(ea) >= grad; }
			if (!hb) { db += stride; eb = luma(tap(at + dir * db)) - mid; hb = abs(eb) >= grad; }
			if (ha && hb) break;
			stride = i < 2 ? 1.5 : (i < 4 ? 2.0 : 4.0);
		}
		float near = min(da, db);
		bool good = ((da < db ? ea : eb) < 0.0) != (lm - mid < 0.0);
		float off = good ? 0.5 - near / (da + db) : 0.0;
		off = max(off, sub);
		COLOR = vec4(tap(uv + (horz ? vec2(0.0, off * across) : vec2(off * across, 0.0))), 1.0);
	}
}
