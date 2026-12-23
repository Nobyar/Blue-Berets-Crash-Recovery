extends Node
## How smoothly figures move, in numbers, without rendering:
##   slip   how far a foot on the ground drifts per metre walked, at a walk, a jog and a run
##   jump   the furthest any joint moves in one 60 Hz frame while the pose changes (kneel, stand, rifle up, rifle down)
##   pivot  the same for the feet while turning 180 degrees on the spot (sliding round), as metres slid flat on the ground
##   xvfb-run -a godot --path godot --rendering-driver opengl3 res://tools/gait_test.tscn
const DT := 1.0 / 60.0

func _ready() -> void:
	Core.set_map("desert"); Core.load_terrain(); Core.H.fill(0.0)
	var worst := 0.0
	for k in ["soldier", "grey", "insectoid", "reptilian", "nordic"]:
		var c := Char.new()
		add_child(c)
		c.setup(k, Vector3.ZERO, {"role": "a1"} if k == "soldier" else {})
		c.set_process(false)
		var line := "%-10s slip" % k
		for v in [1.2, 3.0, 5.5]:
			c.speed_now = v
			var slid := 0.0; var gone := 0.0
			var was := [null, null]
			for n in 420:
				c.pos += Core.fwd_of(c.yaw) * v * DT
				c.animate(DT)
				if n < 60: continue
				gone += v * DT
				for i in 2:
					var q: Vector3 = c.transform * (c.rig.pts[13 + i] as Vector3)
					var on: bool = (c.rig.pts[13 + i] as Vector3).y < 0.012 * c.height
					if on and was[i] != null: slid += Vector2(q.x - was[i].x, q.z - was[i].z).length()
					was[i] = q if on else null
			line += "  %.1f m/s: %.2f" % [v, slid / gone]
			worst = maxf(worst, slid / gone)
		c.speed_now = 0.0
		for n in 90: c.animate(DT)
		line += "   jump"
		var steps := [["kneel", 0.0], ["stand", 0.0], ["stand", 1.0], ["stand", 0.0]] if k == "soldier" else [["plead", 0.0], ["stand", 0.0]]
		for s in steps:
			c.pose = s[0]; c.aim = s[1]
			line += " %s%s %.2f m" % [s[0], "+aim" if s[1] > 0.0 else "", _jump(c, 60)]
		var slid := 0.0
		var was := [null, null]
		for n in 150:
			if n < 60: c.yaw += PI / 60.0
			c.animate(DT)
			for i in 2:
				var q: Vector3 = c.transform * (c.rig.pts[13 + i] as Vector3)
				var on: bool = (c.rig.pts[13 + i] as Vector3).y < 0.012 * c.height
				if on and was[i] != null: slid += Vector2(q.x - was[i].x, q.z - was[i].z).length()
				was[i] = q if on else null
		print("GAIT ", line, "   pivot %.2f m" % slid)
		c.free()
	print("GAIT worst slip %.2f" % worst)
	People.clear()
	get_tree().quit()

func _jump(c: Char, n: int) -> float:
	var j := 0.0
	for f in n:
		var old: Array = c.rig.pts.duplicate()
		c.animate(DT)
		for i in 15: j = maxf(j, (c.rig.pts[i] as Vector3).distance_to(old[i]))
	return j
