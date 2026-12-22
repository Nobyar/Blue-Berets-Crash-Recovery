class_name ScreenSmooth
extends CanvasLayer
## Smooths the jagged edges of the 3D picture and sharpens the rest, in one pass under the HUD (shaders/smooth.gdshader).
## The web renderer has no screen-space anti-aliasing of its own, and multisampling (High and Ultra) does nothing for
## leaves, wire mesh and other cut-out textures. Off with the "Smooth edges" setting.

var mat: ShaderMaterial

func _ready() -> void:
	layer = -10
	var r := ColorRect.new()
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/smooth.gdshader")
	r.material = mat
	add_child(r)

## k: the 3D render scale. Edges are looked for in steps of the render's own pixels, and the more the picture is enlarged
## the harder it is sharpened.
func set_scale3d(k: float) -> void:
	visible = bool(G.settings.get("smooth", true))
	mat.set_shader_parameter("step_px", 1.0 / clampf(k, 0.35, 1.0))
	mat.set_shader_parameter("sharp", clampf(remap(k, 1.0, 0.5, 0.35, 0.9), 0.35, 0.9))
