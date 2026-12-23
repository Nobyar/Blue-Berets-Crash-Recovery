shader_type spatial;
render_mode unshaded;
// Lamps, tubes and screens in the craft's inner chambers: one colour, brighter where it faces the eye, on the same beat as
// the light it gives (chamber.gdshader).
uniform vec3 colour : source_color = vec3(1.0);
uniform float power = 2.0;
uniform int beat = 0;
varying float k;
void vertex() {
	k = 1.0;
	if (beat == 1) k = 0.86 + 0.14 * sin(TIME * 1.7);
	if (beat == 2) k = 0.62 + 0.24 * sin(TIME * 7.0) + 0.16 * sin(TIME * 23.0 + 1.3) + 0.9 * step(mod(TIME, 3.7), 0.12);
}
void fragment() {
	float f = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = (colour + vec3(0.35) * f * f) * power * k * (0.55 + 0.45 * f);
}
