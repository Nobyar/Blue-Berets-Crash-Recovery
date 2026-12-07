// Ground: baked per-map colour map (vertex colour) + biome id (vertex alpha), layered procedural detail at three
// scales so it never reads as a tile, triplanar rock on steep faces, ice/mud specular, crater scorch.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D pack : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D gnorm : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rpack : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rnorm : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 rock_col = vec3(0.58, 0.34, 0.24);
uniform float ripple = 1.0;   // dune-sand ripples (desert / sastrugi)
uniform float ice = 0.0;      // blue-ice lake (Antarctic) / frozen lake (tundra)
uniform float wet = 0.0;      // jungle mud
uniform float snow_cover = 0.0;
uniform float strata = 1.0;
uniform float litter = 0.0;   // leaf litter / moss patches over grass
uniform vec4 hole = vec4(1e9, 1e9, 1e9, 1e9);   // stairwell opening down to the bunker: x0, z0, x1, z1

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = NORMAL;
}

void fragment() {
	if (wpos.x > hole.x && wpos.x < hole.z && wpos.z > hole.y && wpos.z < hole.w) discard;
	vec3 base = COLOR.rgb;
	float bio = floor(COLOR.a * 7.0 + 0.5);
	vec2 uv = wpos.xz;
	float dist = length(VERTEX);
	vec4 p1 = texture(pack, uv / 6.0);
	vec4 p2 = texture(pack, uv / 47.0);
	vec4 p3 = texture(pack, uv / 330.0);
	float slope = 1.0 - clamp(wnrm.y, 0.0, 1.0);
	float near = 1.0 - smoothstep(30.0, 140.0, dist);

	vec3 alb = base * (0.84 + 0.32 * p3.g) * (0.92 + 0.16 * p2.g);
	alb *= mix(1.0, 0.95 + 0.1 * p1.r, near);
	alb *= 1.0 - p1.b * smoothstep(0.35, 0.8, p2.r + p3.b * 0.5) * 0.07 * near * (bio == 2.0 ? 0.3 : 1.0);
	// sand ripples on dunes and open ground, mud/tyre-worn trails
	float rip = (bio == 3.0 ? 1.0 : 0.35) * ripple;
	alb *= 1.0 - (texture(pack, uv / 2.3 + vec2(p2.g * 0.6, 0.0)).a - 0.5) * 0.07 * rip * near;
	if (bio == 6.0) { alb *= 0.92 + 0.16 * texture(pack, vec2(uv.x / 1.3, uv.y / 9.0)).r; }

	// leaf litter and moss: break up flat grass with brown and dark-green patches
	float lt = litter * smoothstep(0.35, 0.7, p2.g * 0.7 + p3.b * 0.5 + p1.g * 0.2) * (bio == 0.0 || bio == 3.0 ? 1.0 : 0.0);
	alb = mix(alb, mix(vec3(0.16, 0.11, 0.06), vec3(0.06, 0.12, 0.04), p1.g), lt * 0.75);
	// triplanar rock on steep faces and in canyons
	vec3 bl = pow(abs(wnrm), vec3(4.0)); bl /= (bl.x + bl.y + bl.z);
	vec3 rx = texture(rpack, wpos.zy / 11.0).rgb, ry = texture(rpack, wpos.xz / 11.0).rgb, rz = texture(rpack, wpos.xy / 11.0).rgb;
	vec3 rp = rx * bl.x + ry * bl.y + rz * bl.z;
	float band = 1.0 - strata * (0.14 - 0.2 * sin(wpos.y * 0.55 + p2.g * 5.0));
	vec3 rcol = rock_col * band * (0.62 + 0.7 * rp.r) * (1.0 - rp.b * 0.4);
	float rk = smoothstep(0.22, 0.45, slope + (p2.g - 0.5) * 0.18);
	alb = mix(alb, rcol, rk * 0.85);

	// snow caps in hollows and on flats (tundra)
	float sn = snow_cover * smoothstep(0.45, 0.62, p3.g + p2.b * 0.2 - slope * 0.6);
	alb = mix(alb, vec3(0.88, 0.91, 0.95), sn);

	vec3 n1 = texture(gnorm, uv / 6.0).rgb * 2.0 - 1.0;
	vec3 n2 = texture(gnorm, uv / 1.4).rgb * 2.0 - 1.0;
	vec3 rnx = texture(rnorm, wpos.zy / 11.0).rgb * 2.0 - 1.0;
	vec3 rny = texture(rnorm, wpos.xz / 11.0).rgb * 2.0 - 1.0;
	vec3 rnz = texture(rnorm, wpos.xy / 11.0).rgb * 2.0 - 1.0;
	vec3 rn = rnx * bl.x + rny * bl.y + rnz * bl.z;
	vec3 nm = normalize(mix(vec3(n1.xy * 0.45 + n2.xy * 0.5 * near, 1.0), vec3(rn.xy * 1.2, 1.0), rk));
	NORMAL_MAP = nm * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = mix(0.35, 1.4, rk) * mix(0.25, 0.8, near);

	float rough = mix(0.92, 0.75, rk);
	float spec = 0.4;
	if (bio == 2.0) {
		rough = mix(rough, 0.45 + 0.25 * p2.g, ice);
		spec = mix(spec, 0.5, ice);
		alb = mix(alb, mix(alb, vec3(dot(alb, vec3(0.333))), 0.35) * 0.74, ice);   // grey-blue polished ice, as the JS lake reads
	}
	if (wet > 0.0 && (bio == 2.0 || bio == 6.0)) { rough = mix(rough, 0.35, wet * p2.g); alb *= mix(1.0, 0.75, wet * 0.6); }
	ALBEDO = alb;
	ROUGHNESS = rough;
	SPECULAR = spec;
}
