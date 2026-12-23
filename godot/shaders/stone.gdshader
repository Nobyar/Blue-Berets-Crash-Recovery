// Loose stones, ice and snow lumps. They wear the map's own rock and snow (the same sheets as the ground, drawn by
// tools/gen_ground.py), carry snow, dust or moss on top, and take on the ground's colour where they sit in it, so they
// look bedded in and not dropped on.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2DArray mat_a : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2DArray mat_n : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tint_map : source_color, repeat_disable, filter_linear;
uniform float half_map = 1943.0;
uniform vec3 rock_col = vec3(0.2);
uniform vec3 snow_col = vec3(0.70, 0.74, 0.79);
uniform float snow_cover = 0.0;
uniform float cap = 0.5;     // how much lies on top
uniform int kind = 0;        // 0 stone, 1 ice, 2 snow
varying vec3 wpos;
varying vec3 wnrm;
varying float bed;           // metres above the ground it sits in
varying vec3 own;            // this stone's own shade
varying flat vec2 shift;

void vertex() {
	float sc = length(MODEL_MATRIX[1].xyz);
	if (kind == 2) {         // wind-packed: low and long
		VERTEX.y *= 0.52; VERTEX.xz *= 1.35;
		NORMAL = normalize(vec3(NORMAL.x, NORMAL.y * 2.4, NORMAL.z));
	}
	bed = VERTEX.y * sc;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	vec2 o = MODEL_MATRIX[3].xz;
	float r = fract(sin(dot(o, vec2(12.9898, 78.233))) * 43758.5453);
	shift = vec2(r, fract(r * 57.3)) * 7.0;
	float l = dot(COLOR.rgb, vec3(0.33));
	own = mix(vec3(1.0), COLOR.rgb / max(l, 0.05), 0.5) * mix(0.75, 1.5, fract(r * 91.7));
}

void fragment() {
	vec3 N = normalize(wnrm);
	vec3 bl = pow(abs(N), vec3(4.0)); bl /= bl.x + bl.y + bl.z;
	vec2 muv = wpos.xz / (2.0 * half_map) + 0.5;
	vec3 tint = texture(tint_map, muv).rgb;
	vec4 g = texture(mat_a, vec3(wpos.xz / 3.0, kind == 2 ? 1.0 : 0.0));
	vec3 ground = mix(tint, snow_col, clamp(snow_cover * 1.6, 0.0, 1.0)) * g.rgb * 2.0;
	vec3 col; vec3 nw; float rough = 0.88; float spec = 0.3;
	if (kind == 2) {
		vec2 s = texture(mat_n, vec3(wpos.xz / 3.0, 1.0)).rg * 2.0 - 1.0;
		col = mix(mix(tint, snow_col, clamp(snow_cover * 1.6, 0.0, 1.0)), ground, smoothstep(0.6, 0.92, N.y)) * 1.04;   // ripples only on top: on the sides they would smear
		nw = N + vec3(s.x, 0.0, s.y) * 0.9 * smoothstep(0.5, 0.9, N.y);
		nw = mix(vec3(0.0, 1.0, 0.0), nw, smoothstep(0.0, 0.22, bed));
		spec = 0.35; rough = 0.8;
	} else {
		vec3 q = wpos / 1.7 + shift.xyx;
		vec4 a = texture(mat_a, vec3(q.zy, 4.0)) * bl.x + texture(mat_a, vec3(q.xz, 4.0)) * bl.y + texture(mat_a, vec3(q.xy, 4.0)) * bl.z;
		vec2 nx = texture(mat_n, vec3(q.zy, 4.0)).rg * 2.0 - 1.0;
		vec2 ny = texture(mat_n, vec3(q.xz, 4.0)).rg * 2.0 - 1.0;
		vec2 nz = texture(mat_n, vec3(q.xy, 4.0)).rg * 2.0 - 1.0;
		vec3 bump = vec3(0.0, nx.y, nx.x) * bl.x + vec3(ny.x, 0.0, ny.y) * bl.y + vec3(nz.x, nz.y, 0.0) * bl.z;
		nw = N + bump * (kind == 1 ? 0.45 : 1.0);
		if (kind == 1) {
			float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
			col = mix(vec3(0.30, 0.50, 0.62), vec3(0.68, 0.79, 0.86), clamp(a.a * 0.7 + rim * 0.6, 0.0, 1.0));
			rough = 0.22 + 0.3 * a.a; spec = 0.5;
		} else {
			col = rock_col * 1.45 * own * a.rgb * 2.0;
		}
		float top = smoothstep(0.55, 0.85, N.y + (a.a - 0.5) * 0.5 + (cap - 0.5) * 0.7) * step(0.01, cap);
		float foot = 1.0 - smoothstep(0.0, 0.07, bed + (g.a - 0.5) * 0.05);
		col = mix(col, ground, max(top * 0.9, foot * 0.7)) * (1.0 - 0.3 * foot);
		rough = mix(rough, 0.92, max(top, foot));
		nw = mix(nw, N, top * 0.6);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(nw), 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
}
