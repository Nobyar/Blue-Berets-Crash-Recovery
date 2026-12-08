extends SceneTree
## Ground under every baked structure. For each collider in data/world_<map>.json: how far its base sits above the
## lowest ground under its footprint (positive = floating), on the terrain as loaded (gentle hills included), and
## again after the worst crash crater the game can make (radius 21 m x 1.95, 4.3 m deep) lands 10 m off each building.
##   godot --headless --path godot -s tools/structure_ground.gd      (BB_FLAT=1 for the plain bake)
func _gap(C, c: Array) -> float:
	var cs := cos(c[4]); var sn := sin(c[4])
	var lo := INF
	for u in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		for v in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			lo = minf(lo, C.height_at(c[0] + u * c[2] * cs + v * c[3] * sn, c[1] - u * c[2] * sn + v * c[3] * cs))
	return c[5] - lo

func _initialize() -> void:
	var C = root.get_node("Core")
	var bad := 0
	for mid in ["desert", "jungle", "tundra", "antarctic"]:
		C.set_map(mid); C.load_terrain()
		var W: Dictionary = C.read_json("res://data/world_%s.json" % mid)
		var gaps := []
		for c in W.cols: gaps.append([_gap(C, c), c])
		gaps.sort_custom(func(a, b): return a[0] > b[0])
		var n := 0
		for w in gaps: if w[0] > 0.2: n += 1
		print("%s: %d structures, %d stand more than 0.2 m clear of the ground; worst %.2f m at (%.0f, %.0f)" % [mid, gaps.size(), n, gaps[0][0], gaps[0][1][0], gaps[0][1][1]])
		bad += n
		# a full-power crater beside each building (footprint over 2 m across)
		var H0: PackedFloat32Array = C.H.duplicate()
		var worst := 0.0; var wc := []; var nb := 0
		for c in W.cols:
			var rad: float = Vector2(c[2], c[3]).length()
			if rad < 2.0: continue
			nb += 1
			var g0 := _gap(C, c)
			for a in [0.0, PI * 0.5, PI, PI * 1.5]:
				var R := 21.0 * 1.95
				C.deform(c[0] + cos(a) * (rad + 10.0 + R * 0.5), c[1] + sin(a) * (rad + 10.0 + R * 0.5), R, 4.3)
				var d := _gap(C, c) - g0
				if d > worst: worst = d; wc = c
				C.H = H0.duplicate()
		print("  crater beside each of %d buildings: base left up to %.2f m higher above the ground%s" % [nb, worst, "" if wc.is_empty() else " at (%.0f, %.0f)" % [wc[0], wc[1]]])
		if worst > 0.2: bad += 1
	print("STRUCTURES %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	quit()
