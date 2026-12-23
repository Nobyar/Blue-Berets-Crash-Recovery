extends RefCounted
## The grey saucer's chamber (chamber.gd fits the room into the wreck; tools/build_chambers.py models and lights it): a
## tiny round room of seamless pale metal, a cold ring of light round the foot of the wall and round the top, and four
## containers on the floor in an arc round the back. Three are sealed under misted glass (one holds a small grey shape
## better not looked at for long); the fourth was cracked open in the crash, and the tech lies on its rim.
## Here: where the containers stand, where the tech rests, and the lamps for the bodies in the room.

const ANGLES := [20.0, 66.0, 114.0, 160.0]
const OPEN_I := 1

static func dress(ch: Chamber) -> void:
	var fl := ch.floor_y
	var zc: float = ch.z_room + Chamber.ROOM.grey.r - 0.32   # the round room's centre (chamber._room_pts)
	for i in 4:
		var a := deg_to_rad(ANGLES[i])
		var p := Vector3(cos(a) * 1.22, fl, zc + sin(a) * 1.22)
		ch.blocks.append(Vector3(p.x, p.z, 0.4))
		if i == OPEN_I:
			ch.tech_p = ch.to_w(p.x, fl + 0.46, p.z)
			ch.tech_yaw = ch.rotation.y + a
	ch.lamp(ch.room_light, Color(0.7, 0.85, 1.0), 1.5, 3.6, Vector3(0, ch.ceil_y - 0.3, zc))
	ch.lamp(OmniLight3D.new(), Color(0.4, 0.85, 0.95), 0.8, 2.6, Vector3(0, fl + 0.6, zc + 0.9))
