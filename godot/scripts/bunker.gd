## The FOB bunker under the camp: ops room, hall, atrium, stairwell and head-house with its blast door, built per
## map by tools/build_bunker.py (models/bunker_<map>.glb, with the lamp light baked in) from the browser game's layout
## (data/bunker_<map>.json: BK, colliders and stairwell hole, tools/bake_bunker.mjs). Floor heights, spawn and the door follow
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
	Surf.dress(scn)   # the head-house and its door
	door_piv = scn.find_child("door_piv", true, false) as Node3D
	var room := scn.find_child("rooms", true, false) as MeshInstance3D
	_dress_rooms(room)
	room.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # lit by baked lamps: no sun shadows from underground onto the camp
	rooms.append(room)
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

const LIT_MAX := 1.6   # as in tools/meshkit.py: baked light is stored over this
const SHINE := {"steel": 0.9, "paint": 0.45, "plastic": 0.35, "glass_": 0.8, "rubber": 0.1, "wood": 0.25, "canvas": 0.0}
const SHEEN := {"floor": 0.55, "wall": 0.12, "ceil": 0.0, "step": 0.2}

## The rooms carry their own light (tools/build_bunker.py), so they look the same on every quality preset and cost no
## lamps: walls and floors take it from a light map, everything in them from its vertex colours.
func _dress_rooms(room: MeshInstance3D) -> void:
	var mesh := room.mesh
	var lm: Texture2D = null
	for i in mesh.get_surface_count():
		var m := mesh.surface_get_material(i) as BaseMaterial3D
		if m and m.resource_name == "B_light": lm = m.albedo_texture
	for i in mesh.get_surface_count():
		var src := mesh.surface_get_material(i) as BaseMaterial3D
		if src == null: continue
		var nm := String(src.resource_name)
		if nm.begins_with("glow_"):   # lamps, screens and signs
			src.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			src.albedo_color = Color(src.albedo_color.srgb_to_linear() * LIT_MAX).linear_to_srgb()
			src.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			continue
		var m := ShaderMaterial.new()
		if nm.begins_with("B_shell_"):
			m.shader = load("res://shaders/bunker_shell.gdshader")
			m.set_shader_parameter("tile", src.albedo_texture)
			m.set_shader_parameter("light", lm)
			m.set_shader_parameter("light_max", LIT_MAX)
			m.set_shader_parameter("sheen", SHEEN[nm.trim_prefix("B_shell_")])
		elif nm.begins_with("B_") and nm != "B_light":
			var k := nm.substr(2)
			m.shader = load("res://shaders/bunker_part.gdshader")
			m.set_shader_parameter("tile", load("res://textures/srf_%s.png" % (k if Surf.CLASS.has(k) else "plastic")))
			m.set_shader_parameter("gain", LIT_MAX / Surf.MEAN)
			m.set_shader_parameter("shine", SHINE.get(k, 0.0))
		else: continue
		room.set_surface_override_material(i, m)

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
