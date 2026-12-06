extends Node3D
## The forward operating base on its ridge: bunker head-house, tents, the satellite terminal the team waits at,
## generator, crates, light towers, antenna mast, and the two 4x4s. Registers colliders with the world.

var center := Vector3.ZERO
var fwd := Vector3.FORWARD
var right := Vector3.RIGHT
var face := 0.0
var spawn := Vector3.ZERO
var dish_spot := Vector3.ZERO
var truck_spots: Array = []
var tower_lights: Array[SpotLight3D] = []
var mast_light: StandardMaterial3D
var t := 0.0

func L(x: float, z: float) -> Vector3:
	# local camp frame: +z toward the crash area, +x to its right
	var p := center + right * x + fwd * z
	p.y = Core.height_at(p.x, p.z)
	return p

func collider(p: Vector3, hw: float, hd: float, yaw: float, h: float, deck := false) -> void:
	G.world.colliders.append({"x": p.x, "z": p.z, "hw": hw, "hd": hd, "cs": cos(yaw), "sn": sin(yaw), "rad": Vector2(hw, hd).length(), "y1": p.y + h, "deck": deck})

func build() -> void:
	center = Vector3(Core.LM.fob.x + 10, 0, Core.LM.fob.z + 2)
	fwd = Vector3(Core.SITES.ux, 0, Core.SITES.uz)
	right = Vector3(-fwd.z, 0, fwd.x)
	face = Core.yaw_to(fwd.x, fwd.z)
	var conc := Mk.mat(Color(0.55, 0.54, 0.5), 0.9)
	var steel := Mk.metal(Color(0.25, 0.27, 0.25), 0.5, 0.7)
	var dark := Mk.mat(Color(0.06, 0.06, 0.07), 0.7)
	var tc: Array = Core.MAP.tent
	var tent_col := Color(tc[0], tc[1], tc[2])
	# bunker head-house: the stairs come up into it from the ops room below
	var hh := L(0, -26)
	var bunker := Node3D.new(); add_child(bunker); bunker.position = hh; bunker.rotation.y = face
	Mk.box(bunker, Vector3(7, 3.6, 6), Mk.rock(Color(0.62, 0.6, 0.55)), Vector3(0, 1.4, 0))
	Mk.box(bunker, Vector3(7.6, 0.4, 6.6), conc, Vector3(0, 3.3, 0))
	Mk.box(bunker, Vector3(2.0, 2.4, 0.2), steel, Vector3(0, 1.2, -3.02))     # blast door
	Mk.box(bunker, Vector3(0.1, 0.4, 0.1), Mk.emissive(Color(1, 0.75, 0.3), 2), Vector3(1.3, 2.5, -3.08))
	Mk.cyl(bunker, 0.25, 0.25, 1.4, steel, Vector3(2.4, 4.1, 1.5), Vector3.ZERO, 10)   # vent
	collider(hh, 3.5, 3.0, face, 3.6)
	spawn = L(0, -21)
	# tents
	var tents := [[-26, -18, 0.0], [-26, -34, 0.0], [26, -20, 0.0], [26, -36, 0.05], [-12, -48, 1.5708], [14, -50, 1.5708]]
	for td in tents:
		_tent(L(td[0], td[1]), face + td[2], tent_col)
	# satellite terminal where the team huddles
	dish_spot = L(14, -6)
	_dish(dish_spot)
	# generator, crates, fuel
	var gen := L(-12, -30)
	var gn := Node3D.new(); add_child(gn); gn.position = gen; gn.rotation.y = face + 0.3
	Mk.box(gn, Vector3(2.2, 1.4, 1.2), Mk.metal(Color(0.3, 0.35, 0.26), 0.6, 0.4), Vector3(0, 0.7, 0))
	Mk.cyl(gn, 0.07, 0.07, 1.0, steel, Vector3(0.8, 1.8, 0.3), Vector3.ZERO, 6)
	collider(gen, 1.1, 0.6, face + 0.3, 1.4)
	var cr_m := Mk.mat(Color(0.33, 0.36, 0.25), 0.85)
	var rng := RandomNumberGenerator.new(); rng.seed = 33
	for i in 9:
		var cp := L(rng.randf_range(-20, 20), rng.randf_range(-12, 4))
		if Vector2(cp.x - dish_spot.x, cp.z - dish_spot.z).length() < 6: continue
		var sz := Vector3(1.2, 0.7, 0.8) * rng.randf_range(0.9, 1.3)
		var cn := Node3D.new(); add_child(cn); cn.position = cp; cn.rotation.y = rng.randf() * TAU
		Mk.box(cn, sz, cr_m, Vector3(0, sz.y / 2, 0))
		Mk.box(cn, Vector3(sz.x + 0.02, 0.06, sz.z + 0.02), steel, Vector3(0, sz.y * 0.75, 0))
		if rng.randf() < 0.5: Mk.box(cn, sz * 0.9, cr_m, Vector3(0, sz.y * 1.45, 0))
		collider(cp, sz.x / 2, sz.z / 2, cn.rotation.y, sz.y * 1.9)
	for k in 4:
		var drum := L(-16 + k * 0.7, -24)
		Mk.cyl(self, 0.3, 0.3, 0.9, Mk.metal(Color(0.2, 0.3, 0.22), 0.5, 0.6), drum + Vector3(0, 0.45, 0), Vector3.ZERO, 12)
	# light towers
	for lp in [[-34, 0], [34, 0], [0, -58], [-30, -50]]:
		var p := L(lp[0], lp[1])
		Mk.cyl(self, 0.08, 0.12, 7.0, steel, p + Vector3(0, 3.5, 0), Vector3.ZERO, 6)
		Mk.box(self, Vector3(1.4, 0.4, 0.3), dark, p + Vector3(0, 7.1, 0))
		var em := Mk.emissive(Color(1.0, 0.92, 0.75), 0.0)
		var lamp := Mk.box(self, Vector3(1.3, 0.3, 0.05), em, p + Vector3(0, 7.1, -0.16))
		var sl := SpotLight3D.new()
		add_child(sl)
		sl.position = p + Vector3(0, 7.0, 0)
		sl.look_at(center + Vector3(0, center.y, 0) * 0 + Vector3(center.x, Core.height_at(center.x, center.z), center.z) - Vector3(0, 0, 0), Vector3.UP)
		sl.spot_range = 55; sl.spot_angle = 50; sl.light_color = Color(1.0, 0.9, 0.75); sl.light_energy = 0
		sl.set_meta("lamp", em)
		tower_lights.append(sl)
	# antenna mast with a red beacon
	var mp := L(22, -44)
	Mk.cyl(self, 0.05, 0.14, 16.0, steel, mp + Vector3(0, 8, 0), Vector3.ZERO, 6)
	mast_light = Mk.emissive(Color(1, 0.1, 0.05), 6.0)
	Mk.sphere(self, 0.15, mast_light, mp + Vector3(0, 16.1, 0), Vector3.ONE, 8)
	# pennant
	var fp := L(-6, -14)
	Mk.cyl(self, 0.04, 0.05, 8.0, steel, fp + Vector3(0, 4, 0), Vector3.ZERO, 6)
	var flag := Mk.box(self, Vector3(0.02, 0.8, 1.4), Mk.fabric(Color(0.25, 0.45, 0.85)), fp + Vector3(0, 7.4, 0.7))
	flag.rotation.y = face
	truck_spots = [[L(-9, 6), face], [L(-15, 9), face]]
	for mi in find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

func _tent(p: Vector3, yaw: float, col: Color) -> void:
	var n := Node3D.new(); add_child(n); n.position = p; n.rotation.y = yaw
	var fab := Mk.fabric(col.darkened(0.2))
	var roof := Mk.fabric(col.darkened(0.32))
	var dark := Mk.mat(col.darkened(0.75), 0.95)
	var w := 5.6; var d := 9.0; var wall := 1.6; var ridge := 3.2
	Mk.box(n, Vector3(w, wall, d), fab, Vector3(0, wall / 2, 0))
	var pr := PrismMesh.new(); pr.size = Vector3(w + 0.4, ridge - wall, d + 0.2)
	Mk.inst(n, pr, roof, Vector3(0, wall + (ridge - wall) / 2, 0))
	for k in 4: Mk.box(n, Vector3(w + 0.45, 0.05, 0.08), dark, Vector3(0, wall + 0.02, -d / 2 + 0.6 + k * (d - 1.2) / 3.0))  # sleeve seams
	Mk.box(n, Vector3(1.4, 1.9, 0.05), dark, Vector3(0, 0.95, -d / 2 - 0.02))  # door
	Mk.box(n, Vector3(1.6, 0.12, 0.08), roof, Vector3(0, 1.95, -d / 2 - 0.05))   # rolled flap
	for sd in [-1, 1]:
		for k in 3:
			Mk.box(n, Vector3(0.04, 0.5, 0.9), dark, Vector3(sd * (w / 2 + 0.01), 1.1, -d / 2 + 1.8 + k * 2.6))   # windows
			Mk.box(n, Vector3(0.08, 0.1, 1.0), roof, Vector3(sd * (w / 2 + 0.04), 1.4, -d / 2 + 1.8 + k * 2.6))
	Mk.cyl(n, 0.07, 0.07, 1.2, Mk.metal(Color(0.2, 0.2, 0.2), 0.6, 0.6), Vector3(1.0, ridge - 0.1, 2.5), Vector3.ZERO, 8)   # stove pipe
	var rope := Mk.mat(Color(0.25, 0.22, 0.18), 0.9)
	for s in [-1, 1]:
		for k in 4:
			var z := -d / 2 + 0.5 + k * (d - 1.0) / 3.0
			var st := Mk.cyl(n, 0.012, 0.012, 2.2, rope, Vector3(s * (w / 2 + 0.7), 1.0, z), Vector3(0, 0, s * 0.95), 4)
	collider(p, w / 2, d / 2, yaw, ridge)

func _dish(p: Vector3) -> void:
	var n := Node3D.new(); add_child(n); n.position = p; n.rotation.y = face + 2.4
	var wm := Mk.metal(Color(0.85, 0.85, 0.82), 0.35, 0.2).duplicate()
	wm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var steel := Mk.metal(Color(0.25, 0.25, 0.25), 0.5, 0.8)
	for k in 3:
		var a := TAU * k / 3
		var leg := Mk.cyl(n, 0.03, 0.03, 1.6, steel, Vector3(cos(a) * 0.45, 0.7, sin(a) * 0.45), Vector3(sin(a) * 0.35, 0, -cos(a) * 0.35), 6)
	var dish := Mk.inst(n, Mk.lathe([[0, 0], [0.4, 0.03], [0.8, 0.12], [1.1, 0.25], [1.12, 0.27]], 32), wm, Vector3(0, 1.5, 0), Vector3(-0.9, 0, 0))
	Mk.cyl(n, 0.02, 0.02, 0.9, steel, Vector3(0, 1.75, -0.5), Vector3(0.7, 0, 0), 6)
	var case_ := Mk.box(n, Vector3(0.6, 0.35, 0.45), Mk.mat(Color(0.15, 0.17, 0.15), 0.6), Vector3(1.2, 0.18, 0.4))
	Mk.box(n, Vector3(0.5, 0.02, 0.35), Mk.emissive(Color(0.3, 0.9, 1.0), 1.5), Vector3(1.2, 0.37, 0.4))
	collider(p, 0.9, 0.9, 0.0, 2.2)

func tick(dt: float, night: bool) -> void:
	t += dt
	for sl in tower_lights:
		sl.light_energy = 6.0 if night else 0.0
		(sl.get_meta("lamp") as StandardMaterial3D).emission_energy_multiplier = 6.0 if night else 0.0
	mast_light.emission_energy_multiplier = 8.0 if fmod(t, 1.6) < 0.25 else 0.2
