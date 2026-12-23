extends RefCounted
## The Nordic craft's chamber (chamber.gd fits the room into the wreck; tools/build_chambers.py models and lights it): a
## quiet vaulted room of porcelain and gold, blind arches with threads of warm light behind them, a star let into the
## floor, and behind it the egg-shaped vestibule with a ring of soft gold round its opening. At its heart a crown of petals
## round a pool of light, and the tech held above it.
## Here: the beam, where the tech hangs, and the lamps for the bodies in the room.

const GOLD := Color(1.0, 0.86, 0.5)

static func dress(ch: Chamber) -> void:
	var fl := ch.floor_y
	var hc := Vector3(0, fl, ch.back_z() + float(Chamber.EGG.cz) + 0.2)
	var beam := StandardMaterial3D.new()
	beam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam.albedo_color = Color(1.0, 0.9, 0.6, 0.12)
	beam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam.disable_fog = true
	Mk.cyl(ch.props, 0.3, 0.42, 1.0, beam, hc + Vector3(0, 0.62, 0), Vector3.ZERO, 32).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ch.blocks.append(Vector3(hc.x, hc.z, 0.45))
	ch.tech_p = ch.to_w(hc.x, fl + 1.1, hc.z)
	ch.tech_yaw = ch.rotation.y
	ch.lamp(ch.room_light, Color(1.0, 0.92, 0.78), 2.0, 4.8, Vector3(0, ch.ceil_y - 0.35, ch.z_room + float(Chamber.ROOM.nordic.d) * 0.5))
	ch.lamp(OmniLight3D.new(), GOLD, 2.0, 3.2, Vector3(0, fl + 1.6, hc.z))
