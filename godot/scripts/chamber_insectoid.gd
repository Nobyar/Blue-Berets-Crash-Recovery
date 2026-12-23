extends RefCounted
## The insectoid saucer's chamber (chamber.gd fits the room into the wreck; tools/build_chambers.py models and lights it):
## a six-sided cell grown out of dark resin, its walls a comb of sealed and open cells, sinews running up the corners to a
## node in the ceiling, and strange crystals growing out of the corners and the roof. In the alcove in the back wall purple
## energy tubes run floor to ceiling and the tech hangs between them, held in their field.
## Here: what a body walks round, where the tech hangs, and the lamps for the bodies in the room.

const PURPLE := Color(0.72, 0.3, 1.0)

## The tubes' light: a slow breathing pulse, in step with the model's (chamber.gdshader).
class Pulse extends OmniLight3D:
	var base := 2.5
	func _process(_dt: float) -> void: light_energy = base * (0.86 + 0.14 * sin(Time.get_ticks_msec() * 0.0017))

static func dress(ch: Chamber) -> void:
	var R: Dictionary = Chamber.ROOM.insectoid
	var fl := ch.floor_y
	var zc: float = ch.z_room + R.r * 0.866   # the hexagon's centre (chamber._room_pts)
	var zb := ch.back_z()
	for a in [60.0, 180.0, 240.0, 0.0]:   # the crystal clusters, 0.45 m in from four of the corners
		var b := Vector2(cos(deg_to_rad(a)) * R.r, zc + sin(deg_to_rad(a)) * R.r)
		var c := b + (Vector2(0, zc) - b).normalized() * 0.45
		ch.blocks.append(Vector3(c.x, c.y, 0.42))
	var zt: float = zb + R.alcove[1] * 0.45
	ch.tech_p = ch.to_w(0.0, fl + 1.15, zt)
	ch.tech_yaw = ch.rotation.y + 0.6
	ch.lamp(ch.room_light, Color(0.6, 0.45, 0.85), 2.0, 5.0, Vector3(0, ch.ceil_y - 0.5, zc))
	var pl := Pulse.new()
	pl.base = 2.6
	ch.lamp(pl, PURPLE, pl.base, 4.2, Vector3(0, fl + 1.3, zb + 0.1))
