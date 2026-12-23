extends RefCounted
## The reptilian gunship's chamber (chamber.gd fits the room into the wreck; tools/build_chambers.py models and lights it):
## a cold steel drive hall. Riveted walls between ribs, machinery and racks in the bays, hard white strip lights, the ship's
## amber running band at waist height, and at the far end the warp drive: a field ring in its cradle, broken open in the
## crash, its core still guttering and spitting sparks. The tech lies on the cradle's deck plate in front of the core.
## Here: what a body walks round, where the tech lies, the sparks and the lamps for the bodies in the room.

const CORE := Color(1.0, 0.42, 0.2)

## A light that gutters like a failing core, in step with the model's (chamber.gdshader).
class Gutter extends OmniLight3D:
	var base := 2.0
	func _process(_dt: float) -> void:
		var t := Time.get_ticks_msec() * 0.001
		light_energy = base * maxf(0.15, 0.62 + 0.24 * sin(t * 7.0) + 0.16 * sin(t * 23.0 + 1.3) + (0.9 if fmod(t, 3.7) < 0.12 else 0.0))

static func dress(ch: Chamber) -> void:
	var fl := ch.floor_y
	var dz := ch.back_z() - 1.35   # the cradle's middle
	var ring_r := 1.05
	var ring_y := fl + 1.5
	ch.blocks.append(Vector3(-0.8, dz, 0.8)); ch.blocks.append(Vector3(0.8, dz, 0.8))   # the cradle
	ch.blocks.append(Vector3(-1.5, dz - 0.9, 0.45))   # the fallen plate
	ch.tech_p = ch.to_w(0.0, fl + 0.42, dz - 0.5)
	ch.tech_yaw = ch.rotation.y + 0.4
	ch.lamp(ch.room_light, Color(0.72, 0.85, 1.0), 1.4, 6.5, Vector3(0, ch.ceil_y - 0.4, (ch.z_room + ch.back_z()) * 0.5 - 0.6))
	var g := Gutter.new()
	g.base = 2.2
	ch.lamp(g, CORE, g.base, 4.5, Vector3(0, ring_y, dz - 0.7))
	var sp := CPUParticles3D.new()
	sp.amount = 14; sp.lifetime = 0.7; sp.explosiveness = 0.6; sp.one_shot = false
	sp.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; sp.emission_sphere_radius = 0.12
	sp.direction = Vector3(0, -0.3, -1); sp.spread = 50; sp.initial_velocity_min = 1.0; sp.initial_velocity_max = 2.6
	sp.gravity = Vector3(0, -6, 0)
	sp.scale_amount_min = 0.5; sp.scale_amount_max = 1.0
	var q := QuadMesh.new(); q.size = Vector2(0.016, 0.016)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; sm.albedo_color = Color(1.0, 0.75, 0.35)
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = sm
	sp.mesh = q
	sp.position = Vector3(cos(TAU * 4 / 18) * ring_r, ring_y + sin(TAU * 4 / 18) * ring_r, dz)
	ch.props.add_child(sp)
