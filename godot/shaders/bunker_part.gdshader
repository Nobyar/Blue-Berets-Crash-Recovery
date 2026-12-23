shader_type spatial;
render_mode unshaded;
// Everything standing in the bunker's rooms: colour times baked lamp light in the vertex colours (tools/build_bunker.py),
// with the shared surface tile over it and a soft shine from the ceiling lamps on metal and plastic.
uniform sampler2D tile : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float gain = 3.8;     // light_max over the tile's own mean brightness
uniform float shine = 0.0;
varying vec3 lit;
varying vec3 wn;
varying vec3 wp;
void vertex() {
	lit = pow(COLOR.rgb, vec3(1.55));   // softer than the true 2.2: the scene's own contrast deepens the dark paints again
	wn = NORMAL;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec4 t = texture(tile, UV);
	vec3 c = lit * t.rgb * gain;
	vec3 r = reflect(normalize(wp - CAMERA_POSITION_WORLD), normalize(wn));
	float g = smoothstep(0.35, 1.0, r.y);
	ALBEDO = c + (c * 0.8 + vec3(0.05)) * g * g * shine * (1.0 - 0.6 * t.a) * step(0.004, lit.r + lit.g + lit.b);
}
