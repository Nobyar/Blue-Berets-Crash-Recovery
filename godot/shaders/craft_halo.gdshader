shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never, shadows_disabled;
// A soft glow shell round a craft: only its far side is drawn, strongest where it faces the viewer (behind the hull) and
// fading to nothing at its own outline.
uniform vec4 tint : source_color = vec4(1.0, 0.3, 0.1, 1.0);
uniform float level = 0.2;
void fragment() {
	float f = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	ALBEDO = tint.rgb;
	ALPHA = clamp(level * f * f * f, 0.0, 1.0);
}
