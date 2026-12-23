// Ground. The map's own colour (tint, one texel per 7.6 m) carries five close-up materials drawn by
// tools/gen_ground.py (sand, dunes, cracked lake bed, track, rock face and their snow / forest / tundra kin). Where one
// gives way to another the taller grains win, so edges break up into stones and tufts instead of a blur. Rock and
// close-up samples run only where they show.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2DArray mat_a : repeat_enable, filter_linear_mipmap_anisotropic;   // rgb colour ratio (0.5 = the tint), a height
uniform sampler2DArray mat_n : repeat_enable, filter_linear_mipmap_anisotropic;   // rg slope
uniform sampler2D tint_map : source_color, repeat_disable, filter_linear;
uniform sampler2D mask_map : repeat_disable, filter_linear;   // r inside a track, g off its centre line, b lake, a dunes
uniform sampler2D pack : repeat_enable, filter_linear_mipmap;
uniform float half_map = 1943.0;
uniform vec3 rock_col = vec3(0.4, 0.25, 0.17);
uniform vec3 track_col = vec3(0.4, 0.28, 0.18);
uniform float track_mix = 0.6;    // how far a track's colour leaves the ground's own
uniform float ice = 0.0;          // the lake is ice: polished, reflects the sky
uniform float wet = 0.0;          // mud: standing water in the low spots of the lake bed and the tracks
uniform float snow_cover = 0.0;   // drifts lying over open ground (uses the dune / drift material)
uniform vec3 snow_col = vec3(0.70, 0.74, 0.79);
uniform float strip = 0.0;        // 1: the crash furrow's mesh, all turned earth; its vertex alpha runs from 0 at the sides to 1
uniform vec4 hole = vec4(1e9, 1e9, 1e9, 1e9);   // stairwell opening down to the bunker: x0, z0, x1, z1
uniform vec4 scorch[8];           // burnt ground: x, z, radius, strength
uniform int scorch_n = 0;
uniform float detail = 1.0;       // how far out the close-up relief reaches (Settings.QUALITY relief; 1 = 120 m)
uniform vec2 blow = vec2(0.0);    // snow or sand running over the ground: x how far it has travelled (m), y how much (Weather)
uniform vec3 blow_col = vec3(0.7);

varying vec3 wpos;
varying vec3 wnrm;

const float TILE = 3.0;       // metres a close-up tile covers
const float TILE_FAR = 23.0;  // the same material again, turned and stretched, so the tile never reads as a grid
const float ROCK_TILE = 9.0;
const mat2 TURN = mat2(vec2(0.819, 0.574), vec2(-0.574, 0.819));

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = NORMAL;
}

// one material at a ground point: colour ratio (1 = the tint) and height
vec4 layer(float l, vec2 uv, vec2 dx, vec2 dy, float near) {
	vec4 far = textureGrad(mat_a, vec3(TURN * uv / TILE_FAR, l), TURN * dx / TILE_FAR, TURN * dy / TILE_FAR);
	vec3 c = mix(vec3(1.0), far.rgb * 2.0, 0.75);
	float h = far.a;
	if (near > 0.01) {
		vec4 n = textureGrad(mat_a, vec3(uv / TILE, l), dx / TILE, dy / TILE);
		c = mix(c, n.rgb * 2.0 * mix(vec3(1.0), c, 0.45), near);
		h = mix(h, n.a, near);
	}
	return vec4(c, h);
}

vec2 slope_of(float l, vec2 uv, vec2 dx, vec2 dy) {
	return textureGrad(mat_n, vec3(uv / TILE, l), dx / TILE, dy / TILE).rg * 2.0 - 1.0;
}

void fragment() {
	if (wpos.x > hole.x && wpos.x < hole.z && wpos.z > hole.y && wpos.z < hole.w) discard;
	vec2 uv = wpos.xz;
	vec2 dx = dFdx(uv), dy = dFdy(uv);
	float dist = length(VERTEX);
	float near = 1.0 - smoothstep(22.0, 95.0, dist / sqrt(detail));
	float relief = 1.0 - smoothstep(35.0, 120.0, dist / detail);
	vec4 p2 = texture(pack, uv / 31.0);
	vec4 p3 = texture(pack, uv / 290.0);
	vec3 N = normalize(wnrm);
	float slope = 1.0 - clamp(N.y, 0.0, 1.0);

	vec2 muv = uv / (2.0 * half_map) + 0.5;
	vec2 wob = (vec2(p2.g, p2.r) - 0.5);
	vec3 tint = texture(tint_map, muv + (wob * 9.0 + (p3.gb - 0.5) * 8.0) / (2.0 * half_map)).rgb;
	vec4 mask = texture(mask_map, muv + wob * 1.5 / (2.0 * half_map));

	// open ground, with drifts / dunes over it
	vec4 g = layer(0.0, uv, dx, dy, near);
	vec2 sl = vec2(0.0);
	if (relief > 0.01) sl = slope_of(0.0, uv, dx, dy);
	float drift = mask.a;
	float sn = 0.0;
	if (snow_cover > 0.0) sn = snow_cover * smoothstep(0.36, 0.66, p3.g * 0.75 + p2.g * 0.45 - slope * 0.9 - 0.08);
	float w1 = clamp(max(drift, sn), 0.0, 1.0);
	vec3 col = tint * g.rgb;
	float hgt = g.a;
	if (w1 > 0.01) {
		vec4 d = layer(1.0, uv, dx, dy, near);
		float k = smoothstep(0.35, 0.65, w1 + (d.a - g.a) * 0.35 * near + (p2.g - 0.5) * 0.3);
		col = mix(col, mix(tint, snow_col, clamp(sn * 1.6, 0.0, 1.0)) * d.rgb, k);
		hgt = mix(hgt, d.a, k);
		if (relief > 0.01) sl = mix(sl, slope_of(1.0, uv, dx, dy), k);
	}
	float rough = 0.94;
	float spec = 0.3;
	float water = 0.0;
	if (mask.b > 0.02) {
		vec4 d = layer(2.0, uv, dx, dy, near);
		float k = smoothstep(0.35, 0.65, mask.b + (hgt - d.a) * -0.25 * near + (p2.g - 0.5) * 0.35);
		vec3 lc = tint * d.rgb;
		col = mix(col, lc, k);
		if (relief > 0.01) sl = mix(sl, slope_of(2.0, uv, dx, dy), k);
		hgt = mix(hgt, d.a, k);
		rough = mix(rough, 0.16 + 0.5 * smoothstep(0.35, 0.75, d.a) + 0.12 * p2.g, ice * k);
		spec = mix(spec, 0.5, ice * k);
		water = wet * k * smoothstep(0.45, 0.37, p3.g * 0.45 + p2.g * 0.45 + d.a * 0.12 * near + 0.02);
	}
	// tracks: worn down the middle of each wheel line, loose stones thrown to the crown and the verge
	float inside = (mask.r - 0.5) * 24.0;
	if (inside > -3.0 || strip > 0.5) {
		float across = abs((mask.g - 0.5) * 24.0);
		float rut = (smoothstep(0.55, 0.2, abs(across - 0.95 - 0.12 * p2.g)) + 0.6 * smoothstep(0.5, 0.2, abs(across - 2.9))) * (1.0 - strip) * smoothstep(0.0, 1.5, inside);
		vec4 d = layer(3.0, uv, dx, dy, near);
		float k = smoothstep(-0.9, 0.9, inside + (d.a - hgt) * 1.6 * near + (p2.g - 0.5) * 4.0 + (p2.r - 0.5) * 0.8);
		// the crash furrow: earth thrown up dark and damp, ragged where it meets the ground beside it
		if (strip > 0.5) k = smoothstep(0.10, 0.50, COLOR.a + (d.a - 0.5) * 0.5 * near + (p2.g - 0.5) * 0.5);
		vec3 tc = mix(tint, track_col, track_mix * (0.75 + 0.4 * p3.g)) * d.rgb;
		if (strip > 0.5) tc = mix(tint, track_col, track_mix) * d.rgb * mix(0.75, 0.42, COLOR.a) * (0.8 + 0.4 * p2.r);
		tc *= 1.0 - 0.17 * rut * (0.5 + 0.5 * p2.b + 0.3 * p2.g);
		col = mix(col, tc, k);
		hgt = mix(hgt, d.a, k);
		if (relief > 0.01) sl = mix(sl, slope_of(3.0, uv, dx, dy) * (1.0 - 0.5 * rut), k);
		water = max(water * (1.0 - k), wet * k * smoothstep(0.42, 0.30, p2.g * 0.8 + d.a * 0.2 * near) * (0.2 + 0.8 * rut));
	}
	vec3 nw = N + vec3(sl.x, 0.0, sl.y) * relief * 1.1;

	// rock on steep faces, projected from three sides so nothing stretches
	float rk = smoothstep(0.17, 0.30, slope + (p2.g - 0.5) * 0.16 + (0.5 - hgt) * 0.04 * near) * (1.0 - strip);
	if (rk > 0.01) {
		vec3 bl = pow(abs(N), vec3(5.0)); bl /= (bl.x + bl.y + bl.z);
		vec3 ddx = dFdx(wpos) / ROCK_TILE, ddy = dFdy(wpos) / ROCK_TILE;
		vec3 q = wpos / ROCK_TILE;
		vec3 rc = vec3(0.0); vec3 rn = vec3(0.0);
		if (bl.x > 0.04) {
			rc += textureGrad(mat_a, vec3(q.zy, 4.0), ddx.zy, ddy.zy).rgb * bl.x;
			vec2 t = textureGrad(mat_n, vec3(q.zy, 4.0), ddx.zy, ddy.zy).rg * 2.0 - 1.0; rn += vec3(0.0, t.y, t.x) * bl.x;
		}
		if (bl.z > 0.04) {
			rc += textureGrad(mat_a, vec3(q.xy, 4.0), ddx.xy, ddy.xy).rgb * bl.z;
			vec2 t = textureGrad(mat_n, vec3(q.xy, 4.0), ddx.xy, ddy.xy).rg * 2.0 - 1.0; rn += vec3(t.x, t.y, 0.0) * bl.z;
		}
		if (bl.y > 0.04) {
			rc += textureGrad(mat_a, vec3(q.xz, 4.0), ddx.xz, ddy.xz).rgb * bl.y;
			vec2 t = textureGrad(mat_n, vec3(q.xz, 4.0), ddx.xz, ddy.xz).rg * 2.0 - 1.0; rn += vec3(t.x, 0.0, t.y) * bl.y;
		}
		// the big shapes a cliff shows from a kilometre off: broad beds and stains, from the same sheet stretched 7x
		float side = step(bl.x, bl.z);
		vec2 fq = mix(q.zy, q.xy, side) / 7.0;
		vec3 big = textureGrad(mat_a, vec3(fq, 4.0), mix(ddx.zy, ddx.xy, side) / 7.0, mix(ddy.zy, ddy.xy, side) / 7.0).rgb * 2.0;
		vec2 bn = (textureGrad(mat_n, vec3(fq, 4.0), mix(ddx.zy, ddx.xy, side) / 7.0, mix(ddy.zy, ddy.xy, side) / 7.0).rg * 2.0 - 1.0) * 1.3 * (1.0 - bl.y);
		rn += mix(vec3(0.0, bn.y, bn.x), vec3(bn.x, bn.y, 0.0), side);
		vec3 rcol = rock_col * rc * 2.0 * mix(vec3(1.0), big, 0.8) * (0.85 + 0.3 * p3.g);
		col = mix(col, rcol, rk);
		nw = mix(nw, N + rn * 1.25, rk);
		rough = mix(rough, 0.85, rk);
		water *= 1.0 - rk;
	}
	if (water > 0.01) {
		col = mix(col, col * 0.4, water);
		rough = mix(rough, 0.05, water);
		spec = mix(spec, 0.5, water);
		nw = mix(nw, N, water);
	}
	// scorched ground, ragged at the rim
	for (int i = 0; i < scorch_n; i++) {
		float r = length(uv - scorch[i].xy) / scorch[i].z;
		if (r < 1.7) {
			float b = scorch[i].w * (1.0 - smoothstep(0.25, 1.25, r + (p2.g - 0.5) * 0.7 + (hgt - 0.5) * 0.25 * near));
			// soot and ash over the ground's own grain: dark in the sun, still readable in the wreck's shadow
			col = mix(col, vec3(0.085, 0.077, 0.070) * (0.55 + 0.9 * hgt) * (0.8 + 0.4 * p2.r) + col * 0.14, b);
			rough = mix(rough, 0.95, b);
		}
	}
	// sheets of loose snow or sand running downwind, long thin tongues that come and go
	if (blow.y > 0.01) {
		vec2 q = vec2(uv.x * 0.8 + uv.y * 0.6, uv.y * 0.8 - uv.x * 0.6);
		vec2 qx = vec2(dx.x * 0.8 + dx.y * 0.6, dx.y * 0.8 - dx.x * 0.6), qy = vec2(dy.x * 0.8 + dy.y * 0.6, dy.y * 0.8 - dy.x * 0.6);
		q.y += (p2.g - 0.5) * 1.6;
		vec2 k1 = vec2(1.0 / 24.0, 1.0 / 5.0), k2 = vec2(1.0 / 60.0, 1.0 / 21.0);
		float a = textureGrad(pack, (q - vec2(blow.x, 0.0)) * k1, qx * k1, qy * k1).g;
		float b = textureGrad(pack, (q - vec2(blow.x * 0.8, 0.0)) * k2, qx * k2, qy * k2).g;
		float run = smoothstep(0.36, 0.72, a * b * 1.9) * blow.y * (1.0 - smoothstep(60.0, 190.0, dist));
		col = mix(col, blow_col, run);
		nw = mix(nw, N, run * 0.7);
		rough = mix(rough, 0.95, run);
	}
	// broad lighter and darker reaches across the map
	col *= 0.86 + 0.28 * mix(p3.g, p2.g, 0.35);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(nw), 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
}
