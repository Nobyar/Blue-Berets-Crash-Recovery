// Every person and creature (scripts/people.gd): one shared material, so a whole body is one draw. What a surface is
// made of travels with its vertices (tools/bake_people.gd writes them):
//   COLOR.rgb own colour (sRGB), COLOR.a baked ambient occlusion
//   UV  = roughness, metallic        UV2 = glow, sheen (> 0: light bleeding through skin, < 0: beetle-shell iridescence)
//   CUSTOM0 = place on the part at rest (metres), detail layer + relief 0..0.99
//   CUSTOM1 = normal at rest, how much ground dust settles there
// Fine relief (weave, pores, scales, scratches) comes from textures/people_detail.png, laid on from three sides in the part's
// own space, so it rides with the body and needs no UV maps or tangents.
shader_type spatial;
render_mode specular_schlick_ggx;
uniform sampler2DArray detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 dust_col : source_color = vec3(0.7, 0.58, 0.42);
uniform float dust_k = 1.0;
uniform vec3 bounce = vec3(0.0);   // daylight coming back up off the ground (linear), set by People.relight()
const float SLOPE = 1.5;
// tiles per metre of each layer (tools/gen_people_tex.py)
const float TILES[12] = float[](5.0, 2.38, 6.25, 10.0, 11.1, 4.0, 8.3, 2.94, 2.5, 3.33, 4.55, 8.3);
varying vec3 v_p;
varying vec3 v_n;
varying flat vec2 v_lay;
varying vec4 v_mat;
varying float v_dust;

void vertex() {
	v_p = CUSTOM0.xyz;
	float l = floor(CUSTOM0.w + 0.001);
	v_lay = vec2(l, clamp((CUSTOM0.w - l) * 1.0101, 0.0, 1.0));
	v_n = CUSTOM1.xyz;
	v_dust = max(CUSTOM1.w, 0.0);
	v_mat = vec4(UV, UV2);
}

vec3 to_lin(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c)); }

void fragment() {
	vec3 own = to_lin(COLOR.rgb);
	int li = int(v_lay.x + 0.5);
	float relief = v_lay.y;
	vec3 an = abs(normalize(v_n));
	vec3 w = pow(an, vec3(5.0));
	w /= w.x + w.y + w.z;
	vec3 q = v_p * TILES[li];
	vec4 tx = texture(detail, vec3(q.zy, float(li)));
	vec4 ty = texture(detail, vec3(q.xz, float(li)));
	vec4 tz = texture(detail, vec3(q.xy, float(li)));
	vec2 gx = tx.rg * 2.0 - 1.0; vec2 gy = ty.rg * 2.0 - 1.0; vec2 gz = tz.rg * 2.0 - 1.0;
	// slope of the relief in the part's own space, then pushed into the shading normal by how the part sits on screen
	vec3 g = (vec3(0.0, gx.y, gx.x) * w.x + vec3(gy.x, 0.0, gy.y) * w.y + vec3(gz.x, gz.y, 0.0) * w.z) * SLOPE * relief;
	vec2 sg = tx.ba * w.x + ty.ba * w.y + tz.ba * w.z;
	vec3 vx = dFdx(VERTEX); vec3 vy = dFdy(VERTEX);
	vec3 N = normalize(NORMAL);
	vec3 r1 = cross(vy, N); vec3 r2 = cross(N, vx);
	float det = dot(vx, r1);
	vec3 bent = abs(det) * N - sign(det) * (dot(g, dFdx(v_p)) * r1 + dot(g, dFdy(v_p)) * r2);
	if (dot(bent, bent) > 1e-24) N = normalize(bent);
	NORMAL = N;
	float shade = mix(1.0, sg.x * 2.0, min(relief * 1.6, 1.0));
	vec3 c = own * shade;
	float nv = clamp(dot(N, VIEW), 0.0, 1.0);
	float irid = max(-v_mat.w, 0.0);
	if (irid > 0.0) {   // colour turning from its own green to blue and bronze toward the edges
		vec3 hue = 0.5 + 0.5 * cos(6.2832 * (vec3(0.05, 0.33, 0.62) + (1.0 - nv) * 0.9 + sg.x * 0.35));
		c = mix(c, c * 0.45 + hue * dot(c, vec3(0.6)) , irid * (0.25 + 0.75 * (1.0 - nv)));
	}
	float d = clamp(v_dust * dust_k * smoothstep(0.7, 0.3, sg.x + 0.15 - v_dust * 0.25), 0.0, 0.7);
	c = mix(c, dust_col * (0.75 + 0.5 * sg.x), d);
	ALBEDO = c * (v_mat.z > 0.0 ? 0.2 : 1.0);
	ROUGHNESS = clamp(v_mat.x + (0.5 - sg.y) * 0.8 * min(relief * 1.6, 1.0) + d * 0.3, 0.06, 1.0);
	METALLIC = v_mat.y * (1.0 - d);
	SPECULAR = mix(0.5, 0.36, smoothstep(0.72, 0.95, ROUGHNESS));   // cloth mirrors little of the sky
	AO = COLOR.a * mix(1.0, 0.55 + 0.45 * smoothstep(0.1, 0.5, sg.x), min(relief, 1.0));
	AO_LIGHT_AFFECT = 0.45;
	float down = 0.5 - 0.5 * dot(N, VIEW_MATRIX[1].xyz);
	EMISSION = own * v_mat.z + ALBEDO * (1.0 - METALLIC) * bounce * (0.3 + 1.2 * down) * AO;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float l0 = max(nl, 0.0);
	vec3 dif = vec3(l0);
	float sss = max(v_mat.w, 0.0);
	if (sss > 0.0) {   // skin: the light creeps past the edge of the shadow, red furthest
		vec3 wr = vec3(0.15, 0.09, 0.07) * sss;
		dif = clamp((vec3(nl) + wr) / ((1.0 + wr) * (1.0 + wr)), 0.0, 1.0);
	}
	DIFFUSE_LIGHT += dif * ATTENUATION * LIGHT_COLOR / PI;
	if (nl > 0.0) {
		vec3 H = normalize(LIGHT + VIEW);
		float nh = max(dot(NORMAL, H), 0.0); float nv = max(dot(NORMAL, VIEW), 1e-3); float lh = max(dot(LIGHT, H), 0.0);
		float a = max(ROUGHNESS * ROUGHNESS, 0.01); float a2 = a * a;
		float dd = nh * nh * (a2 - 1.0) + 1.0;
		float D = a2 / (PI * dd * dd);
		float V = 0.5 / max(mix(2.0 * l0 * nv, l0 + nv, a), 1e-3);
		vec3 f0 = mix(vec3(mix(0.04, 0.012, smoothstep(0.72, 0.95, ROUGHNESS))), ALBEDO, METALLIC);
		vec3 F = f0 + (1.0 - f0) * pow(1.0 - lh, 5.0) * (1.0 - smoothstep(0.7, 0.95, ROUGHNESS) * 0.8);
		SPECULAR_LIGHT += min(D * V, 40.0) * F * l0 * ATTENUATION * LIGHT_COLOR;
	}
}
