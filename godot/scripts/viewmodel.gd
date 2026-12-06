class_name Viewmodel
## First-person weapon models: carbine, marksman rifle, sidearm, knife and the DEW-7 emitter. Built from parts with
## PBR finishes (anodised receiver, phosphate steel, polymer), gloved hands, a holo sight with a lit reticle.

static func arms(root: Node3D, rh: Vector3, lh: Vector3) -> void:
	var sleeve := Mk.fabric(Color(0.42, 0.38, 0.3) if Core.map_id != "antarctic" else Color(0.8, 0.82, 0.85))
	var glove := Mk.mat(Color(0.08, 0.08, 0.085), 0.75)
	for h in [rh, lh]:
		var hand: Vector3 = h
		Mk.sphere(root, 0.045, glove, hand, Vector3(1.0, 0.8, 1.3))
		var elbow := hand + Vector3(0.1 * signf(hand.x + 0.001) + 0.04, -0.3, 0.38)
		var mid := (hand + elbow) / 2
		var arm := Mk.capsule(root, 0.042, (elbow - hand).length() + 0.08, sleeve, mid)
		arm.look_at_from_position(mid, elbow, Vector3.UP)
		arm.rotate_object_local(Vector3.RIGHT, PI / 2)

static func build(id: String) -> Node3D:
	var g := Node3D.new()
	var rec := Mk.metal(Color(0.2, 0.21, 0.22), 0.38, 0.85)
	var steel := Mk.metal(Color(0.2, 0.21, 0.22), 0.3, 1.0)
	var poly := Mk.mat(Color(0.12, 0.125, 0.13), 0.6)
	var tan := Mk.mat(Color(0.45, 0.38, 0.28), 0.7)
	match id:
		"carbine", "dmr":
			var L := 1.0 if id == "carbine" else 1.3
			var furn: Material = poly if id == "carbine" else tan
			Mk.box(g, Vector3(0.034, 0.05, 0.19), rec, Vector3(0, 0.03, -0.02))            # upper receiver
			Mk.box(g, Vector3(0.022, 0.012, 0.2), rec, Vector3(0, 0.062, -0.02))           # top rail
			for i in 9: Mk.box(g, Vector3(0.024, 0.005, 0.008), steel, Vector3(0, 0.069, -0.1 + i * 0.02))
			Mk.box(g, Vector3(0.03, 0.045, 0.15), rec, Vector3(0, -0.015, 0.0))            # lower receiver
			Mk.box(g, Vector3(0.032, 0.05, 0.07), rec, Vector3(0, -0.04, -0.06))           # magwell
			Mk.box(g, Vector3(0.024, 0.11, 0.065), furn, Vector3(0, -0.11, -0.068), Vector3(0.12, 0, 0))   # magazine
			Mk.box(g, Vector3(0.024, 0.09, 0.062), furn, Vector3(0, -0.2, -0.05), Vector3(0.28, 0, 0))
			Mk.box(g, Vector3(0.028, 0.09, 0.04), poly, Vector3(0, -0.075, 0.062), Vector3(-0.35, 0, 0))   # pistol grip
			Mk.box(g, Vector3(0.005, 0.006, 0.06), rec, Vector3(0, -0.047, 0.0))           # trigger guard
			Mk.box(g, Vector3(0.004, 0.022, 0.006), steel, Vector3(0, -0.04, 0.005), Vector3(0.3, 0, 0))   # trigger
			Mk.cyl(g, 0.026, 0.026, 0.3 * L, furn, Vector3(0, 0.03, -0.26 * L), Vector3(PI / 2, 0, 0), 8)  # handguard
			Mk.box(g, Vector3(0.016, 0.01, 0.3 * L), rec, Vector3(0, 0.058, -0.26 * L))
			for sd in [-1, 1]: Mk.box(g, Vector3(0.008, 0.014, 0.18 * L), rec, Vector3(0.026 * sd, 0.03, -0.3 * L))
			for i in 6: Mk.box(g, Vector3(0.054, 0.006, 0.012), poly, Vector3(0, 0.03, -0.16 * L - i * 0.04 * L))   # vent ribs
			Mk.box(g, Vector3(0.012, 0.05, 0.02), rec, Vector3(0, 0.07, -0.42 * L))       # front sight post
			Mk.cyl(g, 0.008, 0.008, 0.2 * L, steel, Vector3(0, 0.03, -0.5 * L), Vector3(PI / 2, 0, 0), 10)  # barrel
			Mk.cyl(g, 0.012, 0.012, 0.055, steel, Vector3(0, 0.03, -0.62 * L), Vector3(PI / 2, 0, 0), 10)   # muzzle device
			Mk.box(g, Vector3(0.02, 0.01, 0.03), rec, Vector3(0, 0.058, 0.088))            # charging handle
			Mk.cyl(g, 0.014, 0.014, 0.17, rec, Vector3(0, 0.022, 0.15), Vector3(PI / 2, 0, 0), 10)   # buffer tube
			Mk.box(g, Vector3(0.04, 0.07, 0.13), poly, Vector3(0, 0.002, 0.22))            # stock
			Mk.box(g, Vector3(0.042, 0.1, 0.02), poly, Vector3(0, -0.006, 0.29))
			Mk.box(g, Vector3(0.006, 0.02, 0.012), steel, Vector3(0.018, 0.04, -0.06))     # ejection port cover
			if id == "carbine":
				Mk.box(g, Vector3(0.03, 0.012, 0.06), rec, Vector3(0, 0.074, 0.0))         # holo sight base
				for sd in [-1, 1]: Mk.box(g, Vector3(0.004, 0.045, 0.055), rec, Vector3(0.019 * sd, 0.1, 0.0))
				Mk.box(g, Vector3(0.042, 0.005, 0.055), rec, Vector3(0, 0.124, 0.0))
				var glass := StandardMaterial3D.new()
				glass.albedo_color = Color(0.4, 0.6, 0.6, 0.16); glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				glass.roughness = 0.05; glass.metallic = 0.5
				Mk.box(g, Vector3(0.034, 0.04, 0.003), glass, Vector3(0, 0.1, -0.02))
				var ret := Mk.sphere(g, 0.0016, Mk.emissive(Color(1.0, 0.15, 0.1), 10.0), Vector3(0, 0.1, -0.022))
				ret.name = "reticle"
			else:
				Mk.cyl(g, 0.019, 0.019, 0.24, rec, Vector3(0, 0.1, -0.02), Vector3(PI / 2, 0, 0), 14)   # scope tube
				Mk.cyl(g, 0.027, 0.019, 0.06, rec, Vector3(0, 0.1, -0.16), Vector3(PI / 2, 0, 0), 14)
				Mk.cyl(g, 0.024, 0.019, 0.05, rec, Vector3(0, 0.1, 0.11), Vector3(PI / 2, 0, 0), 14)
				for sd in [-1, 1]: Mk.box(g, Vector3(0.022, 0.03, 0.016), rec, Vector3(0, 0.08, 0.06 * sd))
			arms(g, Vector3(0.0, -0.085, 0.065), Vector3(-0.012, 0.005, -0.3 * L))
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
