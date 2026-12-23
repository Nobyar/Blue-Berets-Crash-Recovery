extends Node3D
class_name Char
## A person or an occupant: a jointed procedural body with gait animation, plus the small AI each kind needs.
## kind: soldier | grey | insectoid | reptilian | nordic

var kind := "soldier"
var role := ""
var beh := ""            # alien behaviour: stare | swarm | stalk | plead | flee | playdead
var hp := 100.0
var hp_max := 100.0
var dead := false
var captured := false
var hostile := false
var hidden := false
var inside := false      # still inside the wreck until the breach
var exit_path: Array[Vector3] = []   # walking out of the chamber after the breach (mission._walk_out)
var exit_lane := 0.0     # sideways offset of the last step out, so occupants don't end on one spot
var delay := 0.0
var life := -1.0
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var yaw := 0.0
var speed_now := 0.0
var phase_t := 0.0
var pose := "stand"      # stand | kneel | plead | down | sit | ride
var straddle := 0.0      # ride: boot height over the Char's origin (the snowmobile's running boards)
var grips: Array = []    # ride: the two handlebar grips (left, right) in the Char's own frame
var aim := 0.0
var fire_cd := 1.0
var target_pos := Vector3.INF
var target: Variant = null
var height := 1.8
var radius := 0.35
var seed := 0.0
var think := 0.0
var down_t := 0.0
var in_vehicle: Node3D = null
var static_spot := false
var stun := 0.0          # seconds dazed by a flashbang
var stoop := 0.0         # 0..1: ducking the head under a doorway lower than it is tall (a Nordic leaving the hatch)
var emerge := {}         # stepping out of the blown hatch (mission._emerge_tick): path, floor, progress
var brute := false       # reptilian only: the 12 ft brute (ReptBody.BRUTE), taller, heavier, BRUTE.hp_x the hit points

# joints
var hips: Node3D
var spine: Node3D
var head: Node3D
var arm_l: Node3D
var arm_r: Node3D
var fore_l: Node3D
var fore_r: Node3D
var leg_l: Node3D
var leg_r: Node3D
var shin_l: Node3D
var shin_r: Node3D
var gun: Node3D
var eyes: Array = []

func setup(k: String, p: Vector3, o: Dictionary = {}) -> Char:
	kind = k
	seed = randf() * 100.0
	for key in o: set(key, o[key])
	pos = p
	pos.y = Core.height_at(p.x, p.z)
	match kind:
		"soldier": height = 1.8; hp = 100
		"grey": height = 1.25; hp = 60
		"insectoid": height = 1.65; hp = 45
		"reptilian": height = 2.1; hp = 160
		"nordic": height = 1.95; hp = 70
	hp_max = hp
	if kind != "soldier" and AlienRig.has(kind): height = float(AlienRig.meta()[kind].h)   # the browser game's sizes
	brute = brute and kind == "reptilian" and AlienRig.has("reptilian_brute")
	if brute:
		height = float(AlienRig.meta()["reptilian_brute"].h)
		hp *= float(ReptBody.BRUTE.hp_x); hp_max = hp
	_build()
	position = pos
	return self

# ---------------------------------------------------------------- body
func _limb(parent: Node3D, at: Vector3, r: float, l: float, m: Material) -> Node3D:
	var j := Node3D.new()
	j.position = at
	parent.add_child(j)
	Mk.capsule(j, r, l + r * 2.0, m, Vector3(0, -l / 2.0, 0))
	return j

func _build() -> void:
	var H := height
	var skin: Material
	var cloth: Material
	var dark := Mk.mat(Color(0.05, 0.05, 0.06), 0.4)
	var w := 1.0
	match kind:
		"soldier":
			var camo := {"desert": Color(0.55, 0.48, 0.36), "antarctic": Color(0.82, 0.84, 0.86), "jungle": Color(0.28, 0.32, 0.22), "tundra": Color(0.42, 0.42, 0.36)}
			cloth = Mk.fabric(camo.get(Core.map_id, Color(0.4, 0.4, 0.35)))
			skin = Mk.mat(Color(0.62, 0.46, 0.36).lerp(Color(0.3, 0.2, 0.15), randf() * 0.6), 0.6)
		"grey":
			cloth = Mk.mat(Color(0.62, 0.64, 0.66), 0.45); skin = cloth; w = 0.7
		"insectoid":
			cloth = Mk.mat(Color(0.18, 0.22, 0.12), 0.3, 0.1); skin = cloth; w = 0.8
		"reptilian":
			cloth = Mk.rock(Color(0.32, 0.36, 0.22)); skin = cloth; w = 1.25
		"nordic":
			cloth = Mk.metal(Color(0.86, 0.8, 0.62), 0.3, 0.6); skin = Mk.mat(Color(0.93, 0.87, 0.8), 0.5)
	var pel := H * 0.53
	hips = Node3D.new(); hips.position = Vector3(0, pel, 0); add_child(hips)
	Mk.box(hips, Vector3(0.3 * w, 0.18, 0.2) * H / 1.8, cloth)
	spine = Node3D.new(); spine.position = Vector3(0, 0.05 * H, 0); hips.add_child(spine)
	var torso := Mk.capsule(spine, 0.16 * w * H / 1.8, 0.34 * H, cloth, Vector3(0, 0.17 * H, 0))
	torso.scale = Vector3(1.15, 1, 0.78)
	if kind == "soldier":
		var plate := Mk.fabric(Color(0.3, 0.3, 0.26) if Core.map_id != "antarctic" else Color(0.75, 0.77, 0.8))
		Mk.box(spine, Vector3(0.36, 0.34, 0.26), plate, Vector3(0, 0.2 * H, 0.0))
		for i in 3: Mk.box(spine, Vector3(0.08, 0.1, 0.05), plate, Vector3(-0.1 + i * 0.1, 0.12 * H, -0.15))
		Mk.box(spine, Vector3(0.28, 0.34, 0.12), plate, Vector3(0, 0.22 * H, 0.18))  # pack
	head = Node3D.new(); head.position = Vector3(0, 0.39 * H, 0); spine.add_child(head)
	match kind:
		"soldier":
			Mk.sphere(head, 0.1, skin, Vector3(0, 0.09, 0), Vector3(0.9, 1.1, 1.0))
			var hm := Mk.fabric(Color(0.36, 0.36, 0.3) if Core.map_id != "antarctic" else Color(0.85, 0.86, 0.88))
			var helm := Mk.sphere(head, 0.135, hm, Vector3(0, 0.14, 0.01), Vector3(1, 0.82, 1.08))
			Mk.box(head, Vector3(0.06, 0.05, 0.04), dark, Vector3(0, 0.2, -0.13))  # NVG mount
			Mk.box(head, Vector3(0.05, 0.08, 0.06), dark, Vector3(-0.13, 0.1, 0))   # comms cups
			Mk.box(head, Vector3(0.05, 0.08, 0.06), dark, Vector3(0.13, 0.1, 0))
		"grey":
			Mk.sphere(head, 0.2, skin, Vector3(0, 0.16, 0), Vector3(1.0, 1.25, 1.05))
			var em := Mk.mat(Color(0.01, 0.01, 0.015), 0.05, 0.0, "greyeye")
			for s in [-1, 1]:
				var e := Mk.sphere(head, 0.06, em, Vector3(0.075 * s, 0.14, -0.17), Vector3(1.0, 0.6, 0.4))
				e.rotation.z = 0.5 * s
		"insectoid":
			Mk.sphere(head, 0.13, skin, Vector3(0, 0.08, -0.04), Vector3(0.9, 0.8, 1.4))
			var ge := Mk.emissive(Color(0.3, 1.0, 0.4), 3.0)
			for s in [-1, 1]:
				Mk.sphere(head, 0.035, ge, Vector3(0.07 * s, 0.12, -0.17))
				Mk.sphere(head, 0.025, ge, Vector3(0.05 * s, 0.07, -0.2))
				Mk.capsule(head, 0.015, 0.14, dark, Vector3(0.04 * s, 0.0, -0.22), Vector3(0.6, 0, 0.3 * s))
		"reptilian":
			Mk.sphere(head, 0.14, skin, Vector3(0, 0.1, 0), Vector3(1, 1, 1.2))
			Mk.box(head, Vector3(0.14, 0.1, 0.2), skin, Vector3(0, 0.05, -0.16))  # snout
			var ae := Mk.emissive(Color(1.0, 0.55, 0.1), 3.0)
			for s in [-1, 1]: Mk.sphere(head, 0.025, ae, Vector3(0.08 * s, 0.13, -0.1))
		"nordic":
			Mk.sphere(head, 0.11, skin, Vector3(0, 0.1, 0), Vector3(0.9, 1.15, 1.0))
			Mk.sphere(head, 0.115, Mk.mat(Color(0.93, 0.88, 0.7), 0.7), Vector3(0, 0.14, 0.03), Vector3(0.95, 1.0, 1.0))
			for s in [-1, 1]: Mk.sphere(head, 0.015, Mk.mat(Color(0.3, 0.55, 0.8), 0.2), Vector3(0.04 * s, 0.11, -0.095))
	var sh := 0.33 * H
	var sx := 0.19 * w * H / 1.8
	var ua := 0.17 * H
	var fa := 0.15 * H
	if kind == "soldier" and OpRig.has(role):
		# the browser game's proportions (poseChar in 04_chars.js): shoulders 0.29 H over the pelvis, 0.105 H out,
		# upper arm and forearm 0.158 H each; head 0.42 H over the pelvis
		sh = 0.24 * H; sx = 0.105 * H * w; ua = 0.158 * H; fa = 0.158 * H
		head.position.y = 0.37 * H
	var lr := 0.045 * H / 1.8 * (0.7 if kind == "grey" else 1.0) * (1.3 if kind == "reptilian" else 1.0)
	arm_l = _limb(spine, Vector3(-sx, sh, 0), lr, ua, cloth)
	arm_r = _limb(spine, Vector3(sx, sh, 0), lr, ua, cloth)
	fore_l = _limb(arm_l, Vector3(0, -ua, 0), lr * 0.85, fa, skin if kind != "soldier" else cloth)
	fore_r = _limb(arm_r, Vector3(0, -ua, 0), lr * 0.85, fa, skin if kind != "soldier" else cloth)
	if kind == "soldier":
		var glove := Mk.mat(Color(0.12, 0.11, 0.1), 0.7)
		Mk.sphere(fore_l, 0.045, glove, Vector3(0, -fa, 0))
		Mk.sphere(fore_r, 0.045, glove, Vector3(0, -fa, 0))
		gun = Node3D.new(); fore_r.add_child(gun); gun.position = Vector3(0, -fa, -0.02)
		var gm := Mk.metal(Color(0.12, 0.12, 0.13), 0.5, 0.6)
		Mk.box(gun, Vector3(0.06, 0.09, 0.62), gm, Vector3(0, 0.02, -0.2))
		Mk.box(gun, Vector3(0.05, 0.16, 0.06), gm, Vector3(0, -0.07, -0.12))
		Mk.cyl(gun, 0.012, 0.012, 0.3, gm, Vector3(0, 0.04, -0.62), Vector3(PI / 2, 0, 0), 6)
		Mk.box(gun, Vector3(0.05, 0.1, 0.22), gm, Vector3(0, 0.0, 0.18))
	var lx := 0.1 * w * H / 1.8
	var tl := 0.25 * H
	var sl := 0.25 * H
	var boot := Mk.mat(Color(0.2, 0.17, 0.13), 0.8) if kind == "soldier" else skin
	leg_l = _limb(hips, Vector3(-lx, -0.03 * H, 0), lr * 1.25, tl, cloth)
	leg_r = _limb(hips, Vector3(lx, -0.03 * H, 0), lr * 1.25, tl, cloth)
	shin_l = _limb(leg_l, Vector3(0, -tl, 0), lr * 1.05, sl, cloth)
	shin_r = _limb(leg_r, Vector3(0, -tl, 0), lr * 1.05, sl, cloth)
	Mk.box(shin_l, Vector3(0.1, 0.08, 0.24) * H / 1.8, boot, Vector3(0, -sl, -0.05))
	Mk.box(shin_r, Vector3(0.1, 0.08, 0.24) * H / 1.8, boot, Vector3(0, -sl, -0.05))
	if kind == "reptilian":
		var tail := _limb(hips, Vector3(0, -0.05, 0.12), 0.07, 0.9, cloth)
		tail.rotation.x = -1.1
	for mi in find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if kind == "soldier" and OpRig.has(role):
		# the joints stay as the animation skeleton; the placeholder shapes give way to the browser game's operator
		for mi in find_children("*", "MeshInstance3D", true, false): mi.free()
		rig = OpRig.new(); rig.build(self, role, fa, sl)
	elif kind != "soldier" and AlienRig.has(kind):
		for mi in find_children("*", "MeshInstance3D", true, false): mi.free()
		rig = AlienRig.new(); rig.build(self, kind + ("_brute" if brute else ""))

# ---------------------------------------------------------------- animation
var rig = null   # OpRig (team) or AlienRig (occupants)

## Past LOD_D metres from the camera a character casts no shadow (each part was drawn again for every shadow split)
## and poses its limbs every other frame (with both frames' time); it still moves to its spot every frame.
const LOD_D := 45.0
var _lod_far := false
var _lod_skip := false
var _lod_dt := 0.0
func animate(dt: float) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var far := cam != null and cam.global_position.distance_squared_to(pos) > LOD_D * LOD_D
	if far != _lod_far:
		_lod_far = far
		for n in find_children("*", "GeometryInstance3D", true, false):
			var gi := n as GeometryInstance3D
			if far and gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				gi.set_meta("lod_cs", gi.cast_shadow); gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif not far and gi.has_meta("lod_cs"):
				gi.cast_shadow = gi.get_meta("lod_cs"); gi.remove_meta("lod_cs")
	_lod_dt += dt
	if far:
		_lod_skip = not _lod_skip
		if _lod_skip:
			position = pos; rotation = Vector3(0, yaw, 0)
			return
	dt = _lod_dt; _lod_dt = 0.0
	_animate_joints(dt)
	if rig:
		People.relight()
		rig.draw(self, dt)

func _animate_joints(dt: float) -> void:
	var sp := speed_now
	var run := Core.sstep(2.0, 3.0, sp)
	var cad := lerpf(1.25 + 0.45 * sp, 2.45 + 0.12 * sp, run) * minf(1.0, sp / 0.3)  # GAIT cadWalk / cadRun (04_chars.js)
	phase_t += dt * cad * PI
	var mv := Core.sstep(0.05, 0.7, sp)
	var s := sin(phase_t)
	var c := cos(phase_t)
	var amp := lerpf(0.45, 0.9, run) * mv
	position = pos
	rotation = Vector3(0, yaw, 0)
	var H := height
	var hunch := 0.25 if kind == "insectoid" else (0.15 if kind == "reptilian" else 0.0)
	if dead:
		return
	if pose == "kneel" or pose == "plead":
		hips.position.y = H * 0.3
		leg_l.rotation.x = -1.4; shin_l.rotation.x = 1.5
		leg_r.rotation.x = 0.1; shin_r.rotation.x = 1.6
		spine.rotation.x = -0.15 if pose == "kneel" else 0.2
		if pose == "plead":
			arm_l.rotation = Vector3(-1.2, 0, -0.3); arm_r.rotation = Vector3(-1.2, 0, 0.3)
			fore_l.rotation.x = -0.6; fore_r.rotation.x = -0.6
		return
	if pose == "sit" or pose == "ride":
		hips.position.y = H * 0.32
		leg_l.rotation.x = -1.5; leg_r.rotation.x = -1.5; shin_l.rotation.x = 1.5; shin_r.rotation.x = 1.5
		return
	var bob := (0.5 + 0.5 * cos(2.0 * phase_t)) * (0.02 + 0.03 * run) * H * mv
	hips.position.y = H * 0.53 - bob - run * 0.03 * H
	hips.rotation.y = s * 0.12 * mv
	spine.rotation = Vector3(-(0.04 + run * 0.18 + hunch + aim * 0.05), -s * 0.18 * mv, 0)
	leg_l.rotation.x = s * amp
	leg_r.rotation.x = -s * amp
	shin_l.rotation.x = maxf(0.0, -c) * amp * 1.4 + 0.05
	shin_r.rotation.x = maxf(0.0, c) * amp * 1.4 + 0.05
	if kind == "soldier":
		# rifle carried at low ready, raised when aiming
		var up := lerpf(0.55, 1.35, aim)
		arm_r.rotation = Vector3(-up + s * 0.05 * mv, 0.15, 0.1)
		fore_r.rotation = Vector3(-0.9 + aim * 0.5, 0, 0)
		arm_l.rotation = Vector3(-up - 0.25, -0.4, -0.2)
		fore_l.rotation = Vector3(-1.2 + aim * 0.4, 0.3, 0)
		head.rotation.x = aim * 0.12
	else:
		arm_l.rotation = Vector3(-s * amp * 0.8 - (0.6 if hostile and kind == "insectoid" else 0.0), 0, -0.08)
		arm_r.rotation = Vector3(s * amp * 0.8 - (0.6 if hostile and kind == "insectoid" else 0.0) - aim * 1.2, 0, 0.08)
		fore_l.rotation.x = -0.3 - 0.4 * run
		fore_r.rotation.x = -0.3 - 0.4 * run
		head.rotation.x = 0.0

## Fall over: the body tips to the ground and stays there.
func fall_over(dir: Vector3) -> void:
	dead = true
	if rig is AlienRig:
		# aliens go down as a ragdoll (AlienRig.ragdoll), stepped here every frame until the body lies still
		speed_now = 0.0; vel = Vector3.ZERO
		rig.ragdoll(self, dir)
		set_process(true)
		return
	var tw := create_tween()
	# fall along the flat part of the push; a straight-up one (a swarm drone burning out) falls backwards
	var h := Vector3(dir.x, 0, dir.z)
	if h.length() < 0.01: h = -Core.fwd_of(yaw)
	h = h.normalized()
	var axis := Vector3(h.z, 0, -h.x)
	var b := Basis(axis, PI / 2 * 0.95) * Basis(Vector3.UP, yaw)
	tw.tween_property(self, "basis", b, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(self, "position", pos + Vector3(0, 0.15, 0) + h * 0.4, 0.55)

# ---------------------------------------------------------------- movement
func move_toward(goal: Vector3, max_speed: float, dt: float, stop_at: float = 0.5) -> void:
	var d := Vector3(goal.x - pos.x, 0, goal.z - pos.z)
	var L := d.length()
	var want := Vector3.ZERO
	if L > stop_at:
		var sp := max_speed * clampf((L - stop_at) / 3.0, 0.25, 1.0)
		want = d / L * sp
	var k := minf(1.0, dt * (3.4 if want.length() > vel.length() else 6.0))  # GAIT accel / brake
	vel = vel.lerp(want, k)
	pos += vel * dt
	collide()
	pos.x = clampf(pos.x, -Core.EDGE, Core.EDGE)
	pos.z = clampf(pos.z, -Core.EDGE, Core.EDGE)
	pos.y = Core.height_at(pos.x, pos.z)
	speed_now = Vector2(vel.x, vel.z).length()
	if speed_now > 0.3: yaw = lerp_angle(yaw, Core.yaw_to(vel.x, vel.z), minf(1.0, dt * 8.0))

func face(p: Vector3, dt: float) -> void:
	yaw = lerp_angle(yaw, Core.yaw_to(p.x - pos.x, p.z - pos.z), minf(1.0, dt * 6.0))

func collide() -> void:
	if G.world == null: return
	for c in G.world.colliders:
		_push_box(c)
	if G.wreck.has("pos") and not inside:
		var q := G.wreck_push(pos, radius)
		pos.x = q.x; pos.z = q.z

func _push_box(c: Dictionary) -> void:
	pos = push_box(pos, radius, c)

## p moved out of box c for a body of radius rad (the player and the trucks use it too).
static func push_box(p: Vector3, rad: float, c: Dictionary) -> Vector3:
	var dx: float = p.x - c.x
	var dz: float = p.z - c.z
	var reach: float = c.rad + rad
	if absf(dx) > reach or absf(dz) > reach or c.get("dead", false): return p
	var cs: float = c.cs
	var sn: float = c.sn
	var lx := dx * cs - dz * sn
	var lz := dx * sn + dz * cs
	var qx := clampf(lx, -c.hw, c.hw)
	var qz := clampf(lz, -c.hd, c.hd)
	var ox := lx - qx
	var oz := lz - qz
	var d := sqrt(ox * ox + oz * oz)
	if d >= rad: return p
	var nx: float; var nz: float; var pen: float
	if d > 1e-5: nx = ox / d; nz = oz / d; pen = rad - d
	else:
		var px: float = c.hw - absf(lx)
		var pz: float = c.hd - absf(lz)
		if px < pz: nx = signf(lx) if lx != 0 else 1.0; nz = 0; pen = px + rad
		else: nx = 0; nz = signf(lz) if lz != 0 else 1.0; pen = pz + rad
	p.x += (nx * cs + nz * sn) * pen
	p.z += (-nx * sn + nz * cs) * pen
	return p

# ---------------------------------------------------------------- hits
## Approximate hit volumes: head sphere + torso capsule (as two spheres). Returns [t, part] or [].
func ray_hit(from: Vector3, dir: Vector3, max_d: float) -> Array:
	if dead or hidden or in_vehicle: return []
	var H := height
	var hp_ := head.global_position + Vector3(0, 0.1, 0) if is_inside_tree() else pos + Vector3(0, H * 0.92, 0)
	var parts := [[hp_, 0.14 * H / 1.8, "head"], [pos + Vector3(0, H * 0.62, 0), 0.24 * H / 1.8, "body"], [pos + Vector3(0, H * 0.42, 0), 0.2 * H / 1.8, "body"], [pos + Vector3(0, H * 0.2, 0), 0.17 * H / 1.8, "legs"]]
	if pose == "kneel" or pose == "plead":
		parts = [[hp_, 0.14, "head"], [pos + Vector3(0, H * 0.4, 0), 0.25, "body"]]
	var best := []
	for p in parts:
		var oc: Vector3 = from - p[0]
		var b: float = oc.dot(dir)
		var rr: float = p[1]
		var cc := oc.dot(oc) - rr * rr
		var disc := b * b - cc
		if disc < 0: continue
		var t := -b - sqrt(disc)
		if t < 0 or t > max_d: continue
		if best.is_empty() or t < best[0]: best = [t, p[2]]
	return best

func center() -> Vector3:
	if dead and rig is AlienRig and not rig.rag.is_empty(): return to_global(rig.pts[1])   # the chest, wherever it fell
	return pos + Vector3(0, height * 0.6, 0)

## Only a falling alien (see fall_over) uses this; everyone else is animated by the game loop.
func _process(dt: float) -> void:
	if dead and rig is AlienRig and rig.rag_on():
		rig.draw(self, dt)
	else:
		set_process(false)
