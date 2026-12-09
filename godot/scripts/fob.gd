extends Node3D
## Everything the browser game builds on the map besides terrain, plants and the bunker, exported from it per map
## (tools/bake_world.mjs: models/world_<map>.glb + data/world_<map>.json): the FOB camp (framed tents, the psionic
## asset's tent, crates and cases, light tower, satellite terminal with the team's waiting spots), the gas station, the
## old concrete bunkers and radar, and the outbuildings. Registers the colliders and runs the night lights and the
## windmill. Vehicle parking follows placeVehicles() in 06_game.js.

var center := Vector3.ZERO
var fwd := Vector3.FORWARD
var right := Vector3.RIGHT
var face := 0.0
var spawn := Vector3.ZERO
var dish_spot := Vector3.ZERO
var dish_slots := {}          # role -> Vector3 where each teammate waits at the terminal
var truck_spots: Array = []   # [team LTV, player LTV, pulse-array truck] as [pos, yaw]
var lights: Array = []        # [light, night energy, flicker]
var windmill: Node3D
var turbine: Node3D
var t := 0.0

func build() -> void:
	var F: Vector3 = Core.LM.fob
	center = Vector3(F.x + 10, 0, F.z + 2)
	fwd = Vector3(Core.SITES.ux, 0, Core.SITES.uz)
	right = Vector3(-fwd.z, 0, fwd.x)
	face = Core.yaw_to(fwd.x, fwd.z)
	spawn = Vector3(F.x, Core.height_at(F.x, F.z + 6), F.z + 6)
	var at := func(dx: float, dz: float) -> Vector3: return Vector3(F.x + dx, Core.height_at(F.x + dx, F.z + dz), F.z + dz)
	truck_spots = [[at.call(8, 16), 2.6], [at.call(14, 10), 2.6], [at.call(26, -4), 2.2]]
	var mid := Core.map_id
	var W: Dictionary = Core.read_json("res://data/world_%s.json" % mid)
	if W.is_empty(): return
	var scn: Node3D = Core.scene("res://models/world_%s.glb" % mid)
	add_child(scn)
	for mi in scn.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_vertex_colours(m)
	windmill = scn.find_child("windmill", true, false) as Node3D
	turbine = scn.find_child("turbine", true, false) as Node3D
	var mg := Mk.merge_static(scn, [windmill, turbine])   # the camp's fixed kit, one mesh per material per block
	print("fob merge: %d parts -> %d surfaces" % mg)
	for c in W.cols:
		G.world.colliders.append({"x": c[0], "z": c[1], "hw": c[2], "hd": c[3], "cs": cos(c[4]), "sn": sin(c[4]), "rad": Vector2(c[2], c[3]).length(), "y0": c[5], "y1": c[6]})
	if W.dish:
		dish_spot = Vector3(W.dish.x, 0, W.dish.z); dish_spot.y = Core.height_at(dish_spot.x, dish_spot.z)
		for role in W.dish.slots:
			var s: Array = W.dish.slots[role]
			dish_slots[role] = Vector3(s[0], Core.height_at(s[0], s[1]), s[1])
	for L in W.lights:
		var p := Vector3(L.pos[0], L.pos[1], L.pos[2])
		var l: Light3D
		if L.type == "spot":
			var sl := SpotLight3D.new()
			sl.spot_range = L.range; sl.spot_angle = rad_to_deg(L.angle); sl.shadow_enabled = true
			l = sl
		else:
			var ol := OmniLight3D.new()
			ol.omni_range = L.range
			l = ol
		l.light_color = Color(L.col[0], L.col[1], L.col[2])
		add_child(l)
		l.global_position = p
		if L.target: l.look_at(Vector3(L.target[0], L.target[1], L.target[2]), Vector3.UP)
		l.light_energy = 0.0
		lights.append([l, 5.0 if L.type == "spot" else clampf(0.6 + float(L.i) * 0.06, 0.8, 3.0), L.flicker])

## Surfaces carrying baked colour in their vertices (tent shading, painted kit) show it.
static func _vertex_colours(m: MeshInstance3D) -> void:
	if m.mesh == null: return
	for i in m.mesh.get_surface_count():
		var arr := m.mesh.surface_get_arrays(i)
		if arr[Mesh.ARRAY_COLOR] == null: continue
		var bm := m.mesh.surface_get_material(i) as BaseMaterial3D
		if bm and not bm.vertex_color_use_as_albedo:
			var d := bm.duplicate() as BaseMaterial3D
			d.vertex_color_use_as_albedo = true
			m.set_surface_override_material(i, d)

## Settings.QUALITY lshadow: the night spotlight's shadow map is redrawn every frame it is on; the lighter presets skip it.
func set_light_shadows(on: bool) -> void:
	for e in lights:
		if e[0] is SpotLight3D: (e[0] as SpotLight3D).shadow_enabled = on

func tick(dt: float, night: bool) -> void:
	t += dt
	for e in lights:
		var l: Light3D = e[0]
		var k: float = e[1] if night else 0.0
		if e[2] and night and Core.hash2(int(t * 30.0), 9) > 0.85: k *= 0.15
		l.light_energy = k
		l.visible = k > 0.01
	if windmill: windmill.rotation.z += dt * 0.7
	if turbine: turbine.rotation.z += dt * 1.0
