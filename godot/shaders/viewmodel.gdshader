// First-person weapons, gloves and sleeves (scripts/viewmodel.gd, FINISH). Detail is laid on in the model's own space
// from three sides, so the parts need no texture layout. Baked into the vertex colours by tools/build_viewmodels.py:
// R = how open the spot is (occlusion), G = a bevelled edge (where a finish wears through), B = region (gloves: 0 knit,
// 0.5 leather palm, 1 moulded knuckle).
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(0.2);
uniform vec3 tint2 : source_color = vec3(0.1);   // region 0.5
uniform vec3 tint3 : source_color = vec3(0.1);   // region 1
uniform vec3 worn : source_color = vec3(0.6);    // bare material under the finish
uniform float wear = 0.0;                        // how far the edges are rubbed through
uniform float metal = 0.0;
uniform float worn_metal = 0.0;
uniform float gloss = 0.4;                       // 1 - roughness
uniform float bump = 0.6;
uniform float scale = 9.0;                       // detail tiles per metre
uniform float spec = 0.4;
uniform float dust = 0.25;                       // pale dust settled in the open, dark grime in the gaps
uniform vec3 fill = vec3(0.0);                   // soft light of its own, set from the hour and place (Viewmodel.light)
varying vec3 op;
varying vec3 on;

void vertex() {
	op = VERTEX;
	on = NORMAL;
}

void fragment() {
	vec3 n = normalize(on);
	vec3 w = pow(abs(n), vec3(6.0));
	w /= w.x + w.y + w.z;
	vec3 p = op * scale;
	vec4 tx = texture(detail, p.zy);
	vec4 ty = texture(detail, p.xz);
	vec4 tz = texture(detail, p.xy);
	// each side's normal tilts the surface along its own two axes
	vec2 nx = (tx.xy - 0.5) * 2.0;
	vec2 ny = (ty.xy - 0.5) * 2.0;
	vec2 nz = (tz.xy - 0.5) * 2.0;
	vec3 tilt = vec3(0.0, nx.y, nx.x) * w.x + vec3(ny.x, 0.0, ny.y) * w.y + vec3(nz.x, nz.y, 0.0) * w.z;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(normalize(n + tilt * bump), 0.0)).xyz);
	vec2 m = tx.zw * w.x + ty.zw * w.y + tz.zw * w.z;   // blotches, marks
	float ao = COLOR.r;
	float rg = COLOR.b;
	vec3 c = mix(mix(tint, tint2, smoothstep(0.15, 0.4, rg)), tint3, smoothstep(0.65, 0.9, rg));
	c *= 0.88 + 0.24 * m.x;
	float rub = wear * clamp(COLOR.g * (0.25 + 1.3 * m.x) + m.y * 0.55, 0.0, 1.0) * smoothstep(0.25, 0.7, ao);
	c = mix(c, worn * (0.8 + 0.4 * m.x), rub);
	c = mix(c, vec3(0.30, 0.26, 0.21), dust * 0.22 * smoothstep(0.45, 0.8, m.x) * ao * (1.0 - rub));
	c *= mix(0.42, 1.0, ao);
	ALBEDO = c;
	METALLIC = mix(metal, worn_metal, rub);
	ROUGHNESS = clamp(1.0 - gloss + (m.x - 0.5) * 0.14 + (1.0 - ao) * 0.18 - rub * 0.12 - smoothstep(0.65, 0.9, rg) * 0.2, 0.08, 1.0);
	SPECULAR = spec * mix(0.3, 1.0, ao);
	AO = ao;
	AO_LIGHT_AFFECT = 0.35;
	// The dark finishes go pure black indoors and at dusk. A broad light from the upper left and a rim from the right,
	// both fixed to the view and worked out here, keep the shape and the surface readable at no cost in lights.
	vec3 L = vec3(-0.42, 0.80, 0.43);
	float key = pow(dot(NORMAL, L) * 0.5 + 0.5, 1.6);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * clamp(NORMAL.x * 0.6 + NORMAL.y * 0.6 + 0.2, 0.0, 1.0);
	float hl = pow(clamp(dot(NORMAL, normalize(L + VIEW)), 0.0, 1.0), mix(6.0, 60.0, 1.0 - ROUGHNESS));
	EMISSION = fill * ao * (c * (0.18 + key) + (hl * (1.0 - ROUGHNESS) * 0.16 + rim * 0.05) * mix(0.35, 1.0, spec));
}
