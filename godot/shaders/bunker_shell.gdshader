shader_type spatial;
render_mode unshaded;
// The bunker's walls, floors and ceilings: a surface tile (its relief already shaded in) times the lamp light baked into
// the light map by tools/build_bunker.py, plus a sheen where the surface is seen at a flat angle.
uniform sampler2D tile : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D light : source_color, filter_linear, repeat_disable;
uniform float light_max = 1.6;   // LIT_MAX in tools/meshkit.py
uniform float sheen = 0.0;
void fragment() {
	vec3 l = texture(light, UV2).rgb * light_max;
	vec3 c = texture(tile, UV).rgb;
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = c * l + l * l * f * sheen * (0.5 + c.g);
}
