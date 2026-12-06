class_name Viewmodel
## First-person weapon models: carbine, marksman rifle, sidearm, knife and the DEW-7 emitter. Built from parts with
## PBR finishes (anodised receiver, phosphate steel, polymer), gloved hands, a holo sight with a lit reticle.

static func arms(root: Node3D, rh: Vector3, lh: Vector3) -> void:
	var sleeve := Mk.fabric(Color(0.42, 0.38, 0.3) if Core.map_id != "antarctic" else Color(0.8, 0.82, 0.85))
	var glove := Mk.mat(Color(0.08, 0.08, 0.085), 0.75)
	for h in [rh, lh]:
		var hand: Vector3 = h
		Mk.sphere(root, 0.045, glove, hand, Vector3(1.0, 0.8, 1.3))
		var elbow := hand + Vector3(0.12 * signf(hand.x + 0.001), -0.2, 0.32)
		var mid := (hand + elbow) / 2
		var arm := Mk.capsule(root, 0.05, (elbow - hand).length() + 0.1, sleeve, mid)
		arm.look_at_from_position(mid, elbow, Vector3.UP)
		arm.rotate_object_local(Vector3.RIGHT, PI / 2)

static func build(id: String) -> Node3D:
	var g := Node3D.new()
	var rec := Mk.metal(Color(0.09, 0.095, 0.1), 0.42, 0.85)
	var steel := Mk.metal(Color(0.2, 0.21, 0.22), 0.3, 1.0)
	var poly := Mk.mat(Color(0.07, 0.075, 0.08), 0.65)
	var tan := Mk.mat(Color(0.45, 0.38, 0.28), 0.7)
	match id:
		"carbine", "dmr":
			var L := 1.0 if id == "carbine" else 1.25
			Mk.box(g, Vector3(0.05, 0.075, 0.26), rec, Vector3(0, 0, 0))              # upper receiver
			Mk.box(g, Vector3(0.045, 0.05, 0.2), rec, Vector3(0, -0.055, 0.02))        # lower
			Mk.box(g, Vector3(0.056, 0.06, 0.3 * L), poly if id == "carbine" else tan, Vector3(0, 0.005, -0.27 * L))  # handguard
			for i in 10: Mk.box(g, Vector3(0.022, 0.006, 0.012), rec, Vector3(0, 0.04, -0.13 - i * 0.026 * L))  # top rail slots
			Mk.cyl(g, 0.009, 0.009, 0.2 * L, steel, Vector3(0, 0.005, -0.5 * L), Vector3(PI / 2, 0, 0), 10)  # barrel
			Mk.cyl(g, 0.014, 0.014, 0.05, steel, Vector3(0, 0.005, -0.62 * L), Vector3(PI / 2, 0, 0), 10)    # muzzle device
			Mk.box(g, Vector3(0.03, 0.13, 0.06), poly if id == "carbine" else tan, Vector3(0, -0.12, -0.01), Vector3(0.25, 0, 0))  # magazine
			Mk.box(g, Vector3(0.034, 0.1, 0.045), poly, Vector3(0, -0.1, 0.1), Vector3(-0.3, 0, 0))   # grip
			Mk.box(g, Vector3(0.045, 0.06, 0.2), poly, Vector3(0, -0.02, 0.24))                       # stock
			Mk.cyl(g, 0.015, 0.015, 0.16, rec, Vector3(0, 0.0, 0.14), Vector3(PI / 2, 0, 0), 8)       # buffer tube
			if id == "carbine":
				Mk.box(g, Vector3(0.05, 0.045, 0.07), rec, Vector3(0, 0.065, 0.0))      # holo sight body
				var glass := StandardMaterial3D.new()
				glass.albedo_color = Color(0.4, 0.6, 0.6, 0.18); glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				glass.roughness = 0.05; glass.metallic = 0.5
				Mk.box(g, Vector3(0.04, 0.035, 0.004), glass, Vector3(0, 0.07, -0.03))
				var ret := Mk.sphere(g, 0.0022, Mk.emissive(Color(1.0, 0.15, 0.1), 8.0), Vector3(0, 0.07, -0.032))
				ret.name = "reticle"
			else:
				Mk.cyl(g, 0.02, 0.02, 0.26, rec, Vector3(0, 0.07, -0.02), Vector3(PI / 2, 0, 0), 12)  # scope
				Mk.cyl(g, 0.026, 0.02, 0.05, rec, Vector3(0, 0.07, -0.17), Vector3(PI / 2, 0, 0), 12)
			arms(g, Vector3(0.0, -0.1, 0.1), Vector3(-0.01, -0.02, -0.3 * L))
		"pistol":
			Mk.box(g, Vector3(0.032, 0.035, 0.19), steel, Vector3(0, 0.02, -0.03))   # slide
			for i in 6: Mk.box(g, Vector3(0.034, 0.025, 0.003), rec, Vector3(0, 0.02, 0.03 + i * 0.008))
			Mk.box(g, Vector3(0.03, 0.03, 0.16), poly, Vector3(0, -0.01, -0.02))      # frame
			Mk.box(g, Vector3(0.03, 0.11, 0.045), poly, Vector3(0, -0.07, 0.04), Vector3(-0.25, 0, 0))
			arms(g, Vector3(0.0, -0.09, 0.06), Vector3(-0.02, -0.1, 0.03))
		"knife":
			var blade := Mk.metal(Color(0.6, 0.62, 0.64), 0.2, 1.0)
			var b := Mk.box(g, Vector3(0.006, 0.035, 0.19), blade, Vector3(0, 0, -0.14))
			Mk.box(g, Vector3(0.04, 0.012, 0.012), steel, Vector3(0, 0, -0.04))
			Mk.box(g, Vector3(0.024, 0.03, 0.11), poly, Vector3(0, 0, 0.02))
			arms(g, Vector3(0.0, -0.0, 0.02), Vector3(-0.25, -0.18, 0.15))
		"emitter":
			var coil := Mk.emissive(Color(0.4, 0.8, 1.0), 2.0)
			Mk.box(g, Vector3(0.09, 0.1, 0.36), rec, Vector3(0, 0, -0.05))
			Mk.cyl(g, 0.045, 0.06, 0.22, steel, Vector3(0, 0.0, -0.33), Vector3(PI / 2, 0, 0), 16)
			for i in 5: Mk.cyl(g, 0.064, 0.064, 0.012, rec, Vector3(0, 0, -0.26 - i * 0.03), Vector3(PI / 2, 0, 0), 16)
			var lens := Mk.cyl(g, 0.04, 0.04, 0.01, coil, Vector3(0, 0, -0.445), Vector3(PI / 2, 0, 0), 16)
			lens.name = "glow"
			Mk.box(g, Vector3(0.06, 0.05, 0.14), poly, Vector3(0, 0.08, 0.0))
			Mk.box(g, Vector3(0.04, 0.12, 0.05), poly, Vector3(0, -0.1, 0.06), Vector3(-0.2, 0, 0))
			Mk.box(g, Vector3(0.02, 0.03, 0.05), Mk.emissive(Color(0.2, 1.0, 0.5), 1.5), Vector3(0.05, 0.03, 0.05)).name = "led"
			arms(g, Vector3(0.0, -0.1, 0.06), Vector3(-0.02, -0.05, -0.25))
	for mi in g.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(mi as MeshInstance3D).layers = 2
	return g
