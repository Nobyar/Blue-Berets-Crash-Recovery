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
		if mi.has_meta("room"): return "room"   # (its bounds still span the vertices of the part it was cut from)
		var ab: AABB = (sx * xf) * mi.mesh.get_aabb()
		var c := ab.get_center()
		return "room" if ab.end.y < Core.height_at(c.x, c.z) - 0.2 else ""
	var t0 := Time.get_ticks_msec()
	var cut := 0
	for mi in scn.find_children("*", "MeshInstance3D", true, false):
		if door_piv == null or not door_piv.is_ancestor_of(mi): cut += _split_rooms(mi, sx * _to_root(mi, scn))
	print("bunker split: %d triangles moved to the rooms, %d ms" % [cut, Time.get_ticks_msec() - t0])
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

static func _to_root(n: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	while n != root:
		t = n.transform * t
		n = n.get_parent() as Node3D
	return t

## The export has a few big meshes per material that run from the ops room to the head-house on the surface (108,000
## of the bunker's 160,000 triangles), so they counted as above ground and were drawn from anywhere at the camp. Moves
## their triangles that belong to the rooms (under the ground, short of the stairs) to a mesh of their own beside mi.
## Returns how many moved.
func _split_rooms(mi: MeshInstance3D, xf: Transform3D) -> int:
	if mi.mesh == null or mi.mesh.get_surface_count() != 1: return 0
	var ab: AABB = xf * mi.mesh.get_aabb()
	var y1: float = float(BK.gmin) - 0.2
	var z1: float = float(BK.z) + float(BK.hc)
	if ab.position.y > y1 or ab.end.y < y1 or ab.position.z > z1: return 0   # all above ground, all below, or no room
	var arr := mi.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = xf * (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
	var parts := [PackedInt32Array(), PackedInt32Array()]
	for i in range(0, ix.size(), 3):
		var a := v[ix[i]]; var b := v[ix[i + 1]]; var c := v[ix[i + 2]]
		var room: bool = a.y < y1 and b.y < y1 and c.y < y1 and a.z < z1 and b.z < z1 and c.z < z1
		var to: PackedInt32Array = parts[1 if room else 0]
		to.append(ix[i]); to.append(ix[i + 1]); to.append(ix[i + 2])
	if parts[1].is_empty(): return 0
	var mat := mi.get_active_material(0)
	for k in 2:
		if parts[k].is_empty(): continue
		arr[Mesh.ARRAY_INDEX] = parts[k]
		# (both keep the whole vertex list, 3 MB more in all: sorting out each part's own took ten times as long)
		var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		if k == 0: mi.mesh = m; mi.set_surface_override_material(0, mat)
		else:
			var r := MeshInstance3D.new(); r.set_meta("room", true); r.mesh = m; r.transform = mi.transform; r.cast_shadow = mi.cast_shadow
			mi.add_sibling(r); r.set_surface_override_material(0, mat)
	return parts[1].size() / 3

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
## (to look down the stairwell; further off, the line of sight over its lip stops at the upper stairs). From anywhere
## else the ground hides them, but the GPU still drew all of them.
const ROOMS_SEEN := 16.0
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
