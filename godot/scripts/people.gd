class_name People
extends RefCounted
## Bodies of the team and the occupants, ready to draw: models/people/<key>.res, made by tools/bake_people.gd from the part
## builders (OpBody, ReptBody and the other species' parts). Each is one skinned mesh in one shared material
## (shaders/people.gdshader) with distance detail levels, so a soldier is one or two draws where he was 61, and his
## sleeves and trousers bend at the joints instead of being separate tubes.
## A rig (OpRig, AlienRig) still places every part by name each frame; here a part is a bone.
## After changing a part builder: godot --headless --path godot -s tools/bake_people.gd [-- key ...]

const DIR := "res://models/people/%s.res"
## What the ground leaves on boots, knees and cuffs on each map: colour and how much.
const DUST := {"desert": [Color(0.78, 0.64, 0.45), 1.0], "antarctic": [Color(0.93, 0.95, 0.98), 0.8],
	"jungle": [Color(0.27, 0.19, 0.12), 0.95], "tundra": [Color(0.42, 0.36, 0.28), 0.8]}

## Detail layers of textures/people_detail.png, in tools/gen_people_tex.py's order.
enum {PLAIN, RIPSTOP, CORDURA, WEBBING, SKIN, METAL, LEATHER, SCALES, PLATES, HIDE, CHITIN, STRAND}

static var _stuff := {}
## What a surface is made of, for the part builders; tools/bake_people.gd reads it back off the material and writes it into the
## vertices. dust: how much ground dust it takes low on the body; sheen: 1 = skin, -1 = beetle-shell iridescence.
static func stuff(key: String, col: Color, rough: float, metal := 0.0, layer := PLAIN, relief := 0.7, dust := 0.0, sheen := 0.0, glow := 0.0) -> StandardMaterial3D:
	if _stuff.has(key): return _stuff[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col; m.roughness = rough; m.metallic = metal
	m.set_meta("stuff", {"layer": layer, "relief": relief, "dust": dust, "sheen": sheen, "glow": glow})
	_stuff[key] = m
	return m

## A baked material carrying a picture of its own (call-sign tapes, flag patches).
static func is_print(m: Material) -> bool:
	var sm := m as StandardMaterial3D
	return sm != null and sm.albedo_texture != null and sm.albedo_texture.get_width() > sm.albedo_texture.get_height()

static var _mat: ShaderMaterial = null
static var _kept := {}

static func has(key: String) -> bool:
	return _kept.has(key) or ResourceLoader.exists(DIR % key)

static func mesh(key: String) -> ArrayMesh:
	if not _kept.has(key): _kept[key] = load(DIR % key)
	return _kept[key]

## Released before the engine checks for leaks (main._exit_tree).
static func clear() -> void:
	_kept.clear(); _stuff.clear(); _mat = null

static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://shaders/people.gdshader")
		_mat.set_shader_parameter("detail", load("res://textures/people_detail.png"))
	return _mat

## Sunlight thrown back up by the ground, which fills in the shaded side of a figure standing on sand or snow. Once a frame.
## Somewhat stronger than life: the filmic tone curve crushes dark cloth and skin to black otherwise.
const GROUND := {"desert": Color(1.0, 0.9, 0.74), "antarctic": Color(1.15, 1.22, 1.32), "jungle": Color(0.42, 0.44, 0.34), "tundra": Color(0.62, 0.6, 0.52)}
static var _lit := -1
static func relight() -> void:
	var f := Engine.get_process_frames()
	if f == _lit or G.world == null or not is_instance_valid(G.world) or G.world.sun == null: return
	_lit = f
	var sun: DirectionalLight3D = G.world.sun
	var up := clampf(sun.global_basis.z.y, 0.0, 1.0) * sun.light_energy if sun.visible else 0.0
	var g: Color = GROUND.get(Core.map_id, GROUND.desert)
	var c := sun.light_color.srgb_to_linear()
	material().set_shader_parameter("bounce", Vector3(g.r * c.r, g.g * c.g, g.b * c.b) * up)

## The body `key` as a child of c.
static func body(c: Node3D, key: String) -> Body:
	var d: Array = DUST.get(Core.map_id, DUST.desert)
	material().set_shader_parameter("dust_col", d[0])
	material().set_shader_parameter("dust_k", d[1])
	var b := Body.new()
	b.make(c, mesh(key))
	return b

class Body:
	var sk: Skeleton3D
	var mi: MeshInstance3D
	var bone := {}      # part name -> bone index
	var live := {}      # jaw, mandibles, hair, wings: name -> [bone, part it hangs from, place, scale]
	var boxes: Array    # per bone: the part's own box
	var at: Array[Transform3D] = []

	func make(c: Node3D, m: ArrayMesh) -> void:
		sk = Skeleton3D.new(); sk.name = "body"
		var names: PackedStringArray = m.get_meta("bones")
		var skin := Skin.new()
		var binds: Array = m.get_meta("binds")
		for i in names.size():
			sk.add_bone(names[i]); bone[names[i]] = i
			skin.add_bind(i, binds[i])
			var r: Transform3D = (binds[i] as Transform3D).affine_inverse()
			at.append(r)
			sk.set_bone_pose(i, r)
		live = m.get_meta("live")
		boxes = m.get_meta("boxes")
		c.add_child(sk)
		mi = MeshInstance3D.new(); mi.name = "skin"
		mi.mesh = m; mi.skin = skin
		mi.set_surface_override_material(0, People.material())
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		sk.add_child(mi)
		mi.skeleton = NodePath("..")

	func has(part: String) -> bool: return bone.has(part)

	func place(part: String, t: Transform3D) -> void:
		var i: int = bone.get(part, -1)
		if i < 0: return
		at[i] = t
		sk.set_bone_pose(i, t)

	## A moving bit (jaw, wing) turned about its own hinge on the part it hangs from; call after that part is placed.
	func hinge(part: String, turn: Vector3) -> void:
		if not live.has(part): return
		var l: Array = live[part]
		place(part, at[bone[l[0]]] * Transform3D(Basis.from_euler(turn).scaled_local(l[2]), l[1]))

	## Hide or show one part (the slung rifle) without a separate node.
	func show_part(part: String, on: bool) -> void:
		if not on: place(part, Transform3D(Basis.from_scale(Vector3.ONE * 1e-4), Vector3.ZERO))

	## Each part's box in world space (tests: what stands above or lies under the ground).
	func world_boxes() -> Array:
		var out := []
		for i in at.size(): out.append(sk.global_transform * at[i] * (boxes[i] as AABB))
		return out

	## Every vertex where the pose puts it, in world space (tests only: slow).
	func world_points() -> PackedVector3Array:
		var out := PackedVector3Array()
		var X := []
		for i in at.size(): X.append(sk.global_transform * at[i] * mi.skin.get_bind_pose(i))
		for si in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(si)
			var V: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var B: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var W: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			for v in V.size():
				var p := Vector3.ZERO
				for k in 4:
					if W[v * 4 + k] > 0.0: p += (X[B[v * 4 + k]] as Transform3D) * V[v] * W[v * 4 + k]
				out.append(p)
		return out
