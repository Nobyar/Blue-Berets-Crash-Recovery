extends SceneTree
func _initialize() -> void:
	var nz := FastNoiseLite.new(); nz.frequency = 0.05; nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH; nz.fractal_type = FastNoiseLite.FRACTAL_NONE
	var im := nz.get_image(200, 200, false, false, false)
	var lo := 9.0; var hi := -9.0
	for j in 200: for i in 200:
		var v := im.get_pixel(i, j).r; lo = minf(lo, v); hi = maxf(hi, v)
	print("noise img range ", lo, " ", hi, " raw ", nz.get_noise_2d(3, 4))
	var C = root.get_node("Core")
	for mid in ["desert", "antarctic", "jungle", "tundra"]:
		var st := []
		for k in [0.0, 1.0]:
			C.undulate_k = k; C.set_map(mid); C.load_terrain()
			# roughness: mean abs height change over 30 m steps, on open ground (not pads), and max change vs plain
			var s := 0.0; var n := 0
			var rng := RandomNumberGenerator.new(); rng.seed = 5
			var hs := []
			for q in 4000:
				var x := rng.randf_range(-1500, 1500); var z := rng.randf_range(-1500, 1500)
				hs.append(C.height_at(x, z))
				if C.in_pad(x, z, 1.7): continue
				s += absf(C.height_at(x + 30, z) - C.height_at(x, z)); n += 1
			for p in C.PADS: hs.append(C.height_at(p[0], p[1]))
			for p in C.PADS: hs.append(C.height_at(p[0] + p[2] * 0.9, p[1]))
			st.append([s / n, hs])
		var dmax := 0.0
		for q in st[0][1].size(): dmax = maxf(dmax, absf(st[1][1][q] - st[0][1][q]))
		var pad := 0.0
		for q in C.PADS.size() * 2: pad = maxf(pad, absf(st[1][1][4000 + q] - st[0][1][4000 + q]))
		print("%s: mean |dh| per 30 m %.2f -> %.2f m, max change %.2f m, pads moved %.3f m" % [mid, st[0][0], st[1][0], dmax, pad])
	quit()
