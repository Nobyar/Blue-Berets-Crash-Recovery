## The FOB bunker under the camp: ops room, hall, atrium, stairwell and head-house with its blast door, exported from the
## browser game per map (tools/bake_bunker.mjs: models/bunker_<map>.glb with the lamp light baked into vertex colours,
## data/bunker_<map>.json with the layout BK, colliders and stairwell hole). Floor heights, spawn and the door follow
## groundFor() / bunkerSpawn() / openBunkerDoor() in src/02y_bunker.js.
extends Node3D

var BK: Dictionary
var door_piv: Node3D
var door_open := false
var door_k := 0.0
var shut_col: Dictionary
var leaf_col: Dictionary
var door_pos := Vector3.ZERO

func build(map_id: String) -> void:
	BK = Core.read_json("res://data/bunker_%s.json" % map_id)
	if BK.is_empty(): return
	var scn: Node3D = Core.scene("res://models/bunker_%s.glb" % map_id)
	add_child(scn)
	for mi in scn.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var arr := m.mesh.surface_get_arrays(0) if m.mesh.get_surface_count() > 0 else []
		var has_col: bool = arr.size() > 0 and arr[Mesh.ARRAY_COLOR] != null
		for i in m.mesh.get_surface_count():
			var bm := m.mesh.surface_get_material(i) as BaseMaterial3D
			if bm == null: continue
			if has_col and not bm.vertex_color_use_as_albedo:
				var d := bm.duplicate() as BaseMaterial3D
				d.vertex_color_use_as_albedo = true
				m.set_surface_override_material(i, d)
		# rooms are lit by their baked lamps: no sun shadows cast from the underground shell onto the camp
		if has_col: m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	door_piv = scn.find_child("door_piv", true, false) as Node3D
	# a part whose top is under the ground round it is one of the rooms
	var sx := scn.global_transform
	var below := func(mi: MeshInstance3D, xf: Transform3D) -> String:
		var ab: AABB = (sx * xf) * mi.mesh.get_aabb()
		var c := ab.get_center()
		return "room" if ab.end.y < Core.height_at(c.x, c.z) - 0.2 else ""
	var mg := Mk.merge_static(scn, [door_piv], below)
	for n in scn.get_children():
		if n is MeshInstance3D and n.get_meta("tag", "") == "room": rooms.append(n)
	print("bunker merge: %d parts -> %d surfaces, %d room meshes" % [mg[0], mg[1], rooms.size()])
	# the stairwell opening in the ground
	var h: Array = BK.hole
	G.world.terrain_mat.set_shader_parameter("hole", Vector4(h[0], h[1], h[2], h[3]))
	# ground dressing kept out of the entrance
	for c in BK.bio: Core.BIO[int(c[0])] = int(c[1])
	var cols := []
	for c in BK.cols:
		var d := {"x": c[0], "z": c[1], "hw": c[2], "hd": c[3], "cs": cos(c[4]), "sn": sin(c[4]), "rad": Vector2(c[2], c[3]).length(), "y0": c[5], "y1": c[6], "dead": false}
		G.world.colliders.append(d)
		cols.append(d)
	if BK.door:
		door_pos = Vector3(BK.door.pos[0], BK.door.pos[1], BK.door.pos[2])
		shut_col = cols[int(BK.door.shut)]
		leaf_col = cols[int(BK.door.leaf)]
		leaf_col.dead = true

## Floor height: the bunker floor and stair ramp when underground, else NAN (use the terrain). Sets under.
var under := false
func ground_for(x: float, z: float, y: float) -> float:
	under = false
	if BK.is_empty(): return NAN
	var lx: float = x - BK.x
	var lz: float = z - BK.z
	if absf(lx) < BK.sw + 0.12 and lz > BK.hc - 0.25 and lz < BK.s1 + 0.3:
		under = lz < BK.zE
		return BK.fy + clampf((lz - BK.s0) / (BK.s1 - BK.s0), 0.0, 1.0) * (BK.top - BK.fy)
	if y < BK.gmin - 0.8:
		var inside: bool = absf(lx) < BK.hw + 0.4 and lz > BK.z0 - 0.4 and lz < BK.z1 + 0.4
		for q in BK.rects:
			if absf(lx) < q[0] + 0.4 and lz > q[1] - 0.4 and lz < q[2] + 0.4: inside = true
		if inside:
			under = true
			return BK.fy
	return NAN

## Start of a sortie: in the ops room, door shut (bunkerSpawn in 02y_bunker.js).
func spawn_point() -> Array:
	return [Vector3(BK.x + 0.4, BK.fy, BK.z + 1.4), Core.yaw_to(0, -1)]

func reset_door() -> void:
	door_open = false; door_k = 0.0
	if door_piv: door_piv.rotation.y = 0
	if shut_col: shut_col.dead = false
	if leaf_col: leaf_col.dead = true

func open_door() -> void:
	if door_open: return
	door_open = true
	shut_col.dead = true
	G.sfx("magin", door_pos, 4.0, 0.35, 60)
	get_tree().create_timer(0.4).timeout.connect(func(): G.sfx("magout", door_pos, 6.0, 0.3, 60))
	get_tree().create_timer(1.7).timeout.connect(func(): G.sfx("exp2", door_pos, -14.0, 2.5, 40))

func can_open(p: Vector3) -> bool:
	return not BK.is_empty() and BK.door and not door_open and p.distance_to(door_pos) < 2.7

## The underground rooms are only drawn while the camera is in the bunker or within ROOMS_SEEN metres of the door
## (to look down the stairwell). From anywhere else the ground hides them, but the GPU still drew all of them.
const ROOMS_SEEN := 40.0
var rooms: Array = []
func show_rooms(cam_pos: Vector3) -> void:
	var on: bool = under or cam_pos.distance_to(door_pos) < ROOMS_SEEN or cam_pos.y < float(BK.get("gmin", -1e9))
	for r in rooms: (r as Node3D).visible = on

func tick(dt: float) -> void:
	if door_piv == null: return
	var tgt := 1.0 if door_open else 0.0
	if door_k != tgt:
		door_k = clampf(door_k + (dt / 1.7 if door_open else -dt * 4.0), 0.0, 1.0)
		var e := door_k * door_k * (3.0 - 2.0 * door_k)
		door_piv.rotation.y = e * 1.85
		if door_k >= 1.0: leaf_col.dead = false
