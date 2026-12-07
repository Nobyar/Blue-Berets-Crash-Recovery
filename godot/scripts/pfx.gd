class_name PFX
## Material for CPUParticles3D puffs, sparks and smoke. The stock StandardMaterial3D BILLBOARD_PARTICLES mode loses
## each particle's scale in the GL Compatibility renderer, so every puff drew at its bare quad size (a 1 m dot for an
## 8-30 m fireball or smoke cloud). This shader faces the camera itself and keeps the particle's scale and colour.

const CODE := """shader_type spatial;
render_mode unshaded, %s, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap;
void vertex() {
	vec3 c = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float s = length(MODEL_MATRIX[0].xyz);
	float a = INSTANCE_CUSTOM.x;   // the particle's own angle, so puffs don't all sit the same way up
	vec2 v = vec2(VERTEX.x * cos(a) - VERTEX.y * sin(a), VERTEX.x * sin(a) + VERTEX.y * cos(a));
	vec3 wp = c + (INV_VIEW_MATRIX[0].xyz * v.x + INV_VIEW_MATRIX[1].xyz * v.y) * s;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
}
void fragment() {
	vec4 t = texture(tex, UV) * COLOR;
	ALBEDO = t.rgb;
	ALPHA = t.a;
}
"""

static var _shaders := {}
static var _mats := {}

## A shared material for this texture: additive (fire, sparks, glow) or alpha-blended (smoke, dust, soil).
static func mat(tex: Texture2D, additive := false) -> ShaderMaterial:
	var key := "%d_%s" % [tex.get_instance_id(), additive]
	if _mats.has(key): return _mats[key]
	var mode := "blend_add" if additive else "blend_mix"
	if not _shaders.has(mode):
		var sh := Shader.new()
		sh.code = CODE % mode
		_shaders[mode] = sh
	var m := ShaderMaterial.new()
	m.shader = _shaders[mode]
	m.set_shader_parameter("tex", tex)
	_mats[key] = m
	return m

## The usual puff texture (craft._puff_tex), as a material.
static func puff(additive := false) -> ShaderMaterial:
	return mat(load("res://scripts/craft.gd")._puff_tex(), additive)
