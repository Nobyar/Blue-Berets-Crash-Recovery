extends Node3D
## The 4x4s and the Antarctic snowmobiles: the browser game's own models (models/veh_<kind>.glb), arcade driving over
## the height field (wheel-height pitch and roll, suspension bob, engine loop from the recorded truck clips), and the team
## truck that convoys behind the player. Snowmobiles are lighter and quicker, carve on their skis and lean into turns.

## layout from the export (wheel spots, half extents, seat, chase camera)
static var VEH: Dictionary = {}

var pos := Vector3.ZERO
var yaw := 0.0
var speed := 0.0
var steer := 0.0
var driver := false     # player at the wheel
var ai := false         # team truck
var crumbs: Array = []
var passengers: Array = []
var body: Node3D
var wheels: Array = []
var head_l: SpotLight3D
var head_r: SpotLight3D
var engine: AudioStreamPlayer3D
var susp := 0.0
var susp_v := 0.0
var pitch_r := 0.0
var roll_r := 0.0
var board_t := 0.0
var cam_yaw := 0.0
var kind := "ltv"
var wheel_rest := []
var skis := []
var sled_body: Node3D
var half_l := 2.6
var half_w := 1.05
var lean := 0.0
var roll_spin := 0.0

func setup(p: Vector3, y: float, col: Color, k: String = "ltv") -> void:
	kind = k
	pos = p
	yaw = y
	pos.y = Core.height_at(p.x, p.z)
	_build(col)
	_place(0.0)

func _build(_col: Color) -> void:
	# the browser game's own model (tools/bake_vehicles.mjs), set down so its lowest point (tyres / skis) meets the ground
	body = Node3D.new()
	add_child(body)
	if VEH.is_empty(): VEH = Core.read_json("res://models/veh.json")
	var scn: Node3D = Core.scene("res://models/veh_%s.glb" % kind)
	body.add_child(scn)
	var lo := 1e9
	for mi in scn.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var ab: AABB = (scn.global_transform.affine_inverse() * m.global_transform) * m.mesh.get_aabb()
		lo = minf(lo, ab.position.y)
	scn.position.y = -lo if lo < 1e8 else 0.0
	for i in 8:
		var w := scn.find_child("wheel_%d" % i, true, false) as Node3D
		if w == null: break
		wheels.append(w)
		wheel_rest.append(w.rotation)
	for k in ["ski_0", "ski_1"]:
		var sk := scn.find_child(k, true, false) as Node3D
		if sk: skis.append(sk)
	sled_body = scn.find_child("body", true, false) as Node3D
	var hl0 := scn.find_child("hl_0", true, false) as Node3D
	var hl_z := (hl0.position.z if hl0 else -2.4)
	var hl_y := (hl0.position.y if hl0 else 1.3) + scn.position.y
	half_l = (VEH.get(kind, {}).get("half", [1.0, 0, 2.2]) as Array)[2] + 0.4
	half_w = (VEH.get(kind, {}).get("half", [1.0, 0, 2.2]) as Array)[0]
	head_l = SpotLight3D.new(); head_r = SpotLight3D.new()
	for hl in [head_l, head_r]:
		hl.spot_range = 70; hl.spot_angle = 28; hl.light_energy = 0.0; hl.light_color = Color(1.0, 0.95, 0.85)
		body.add_child(hl)
	var hx := 0.0 if kind == "sled" else 0.72
	head_l.position = Vector3(-hx, hl_y, hl_z - 0.1); head_r.position = Vector3(hx, hl_y, hl_z - 0.1)
	engine = AudioStreamPlayer3D.new()
	var st = load("res://audio/sfx/trk900.wav")
	if st is AudioStreamWAV:
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_begin = 0
		st.loop_end = int(st.get_length() * st.mix_rate) - 1
	engine.stream = st
	engine.unit_size = 10
	engine.volume_db = -8
	add_child(engine)

func driver_door() -> Vector3:
	return pos + Core.right_of(yaw) * -(half_w + 0.6) + Core.fwd_of(yaw) * 0.2

func enter(as_player: bool) -> void:
	driver = as_player
	if not engine.playing and kind != "sled": engine.play()

func exit_vehicle() -> void:
	driver = false
	var p = G.player
	p.veh = null
	var d := driver_door()
	p.spawn_at(d, yaw)
	p.hp = p.hp
	if G.mission: G.mission.on_exit_vehicle(self)

func tick(dt: float) -> void:
	var thr := 0.0
	var st := 0.0
	var brake := false
	if driver:
		var p = G.player
		thr = (1.0 if p.key(KEY_W) else 0.0) - (1.0 if p.key(KEY_S) else 0.0)
		st = (1.0 if p.key(KEY_A) else 0.0) - (1.0 if p.key(KEY_D) else 0.0)
		if G.controls:   # controller triggers / touch stick (pull back = reverse)
			thr += G.controls.throttle - G.controls.move.y * (1.0 if G.controls.touch else 0.0)
			st -= G.controls.move.x
		brake = p.key(KEY_SPACE)
		if crumbs.is_empty() or crumbs[-1].distance_to(pos) > 8.0:
			crumbs.append(pos)
			if crumbs.size() > 400: crumbs.pop_front()
	elif ai:
		var r := _ai_drive(dt)
		thr = r.x; st = r.y
	_drive(dt, thr, st, brake)
	_place(dt)
	var night: bool = G.world.is_night() if G.world else false
	var he := 4.0 if (night and (driver or ai or speed > 0.5)) else 0.0
	head_l.light_energy = he; head_r.light_energy = he
	head_l.shadow_enabled = driver; 
	if kind == "sled" and G.amb and (driver or G.amb.sled.get("v") == self): G.amb.sled_tick(self, driver, thr, dt)
	if engine.playing:
		engine.pitch_scale = 0.7 + absf(speed) / 22.0 * 0.9 + absf(thr) * 0.1
		engine.volume_db = -14 + absf(thr) * 4 + absf(speed) * 0.2

func _drive(dt: float, thr: float, st: float, brake: bool) -> void:
	var n := Core.normal_at(pos.x, pos.z)
	var fw := Core.fwd_of(yaw)
	var slope_acc := -Vector3(fw.x, 0, fw.z).dot(Vector3(n.x, 0, n.z)) * -9.0
	var sl := kind == "sled"
	if thr > 0: speed += thr * ((10.0 if sl else 7.0) if speed >= 0 else 14.0) * dt
	elif thr < 0: speed += thr * (12.0 if speed > 0 else 4.0) * dt
	else: speed = move_toward(speed, 0.0, 2.0 * dt)
	if brake: speed = move_toward(speed, 0.0, 16.0 * dt)
	speed += slope_acc * dt * 0.3
	var rough := 1.0 - 0.25 * (1.0 - Core.sstep(0.85, 0.98, n.y))
	speed = clampf(speed, -7.0, (30.0 if sl else 26.0) * rough)
	steer = lerpf(steer, st, 1.0 - exp(-dt * 5.0))
	var turn := steer * clampf(absf(speed) / 6.0, 0, 1) * lerpf(1.15 if sl else 0.9, 0.42 if sl else 0.35, clampf(absf(speed) / 26.0, 0, 1))
	yaw += turn * dt * signf(speed) if absf(speed) > 0.1 else 0.0
	var move := Core.fwd_of(yaw) * speed * dt
	pos += move
	# colliders and the wreck stop the truck
	var tmp := Char.new()
	tmp.radius = 0.8 if sl else 1.6
	tmp.pos = pos
	if G.world:
		for c in G.world.colliders: tmp._push_box(c)
	if G.wreck.has("pos"):
		var wp: Vector3 = G.wreck.pos
		var r: float = G.wreck.R * 0.85 + 1.8
		var d := Vector2(tmp.pos.x - wp.x, tmp.pos.z - wp.z)
		if d.length() < r:
			var nn := d.normalized()
			tmp.pos.x = wp.x + nn.x * r; tmp.pos.z = wp.z + nn.y * r
	if tmp.pos.distance_to(pos) > 0.05: speed *= 0.5
	pos.x = clampf(tmp.pos.x, -Core.EDGE, Core.EDGE)
	pos.z = clampf(tmp.pos.z, -Core.EDGE, Core.EDGE)
	tmp.free()
	roll_spin -= speed * dt / 0.42
	for i in wheels.size():
		var r0: Vector3 = wheel_rest[i]
		(wheels[i] as Node3D).rotation = Vector3(r0.x + roll_spin, r0.y + (steer * 0.45 if i < 2 else 0.0), r0.z)
	for sk in skis: (sk as Node3D).rotation.y = steer * 0.4
	# the rider leans the sled into the turn
	lean = lerpf(lean, steer * clampf(absf(speed) / 15.0, 0, 1) * 0.22, minf(1.0, dt * 5.0))
	if sled_body: sled_body.rotation.z = lean

func _place(dt: float) -> void:
	var fw := Core.fwd_of(yaw)
	var rt := Core.right_of(yaw)
	var L := half_l * 0.7
	var Wd := half_w * 0.9
	var hf := Core.height_at(pos.x + fw.x * L, pos.z + fw.z * L)
	var hb := Core.height_at(pos.x - fw.x * L, pos.z - fw.z * L)
	var hl := Core.height_at(pos.x - rt.x * Wd, pos.z - rt.z * Wd)
	var hr := Core.height_at(pos.x + rt.x * Wd, pos.z + rt.z * Wd)
	var gy := (hf + hb + hl + hr) * 0.25
	var tp := atan2(hf - hb, 2.0 * L)
	var tr := atan2(hr - hl, 2.0 * Wd)
	# a little suspension: spring toward the ground, kicked by bumps
	var bump := (Core.vnoise(pos.x * 0.7, pos.z * 0.7) - 0.5) * absf(speed) * 0.02
	susp_v += (-susp * 60.0 - susp_v * 9.0 + bump * 40.0) * dt
	susp += susp_v * dt
	pitch_r = lerpf(pitch_r, tp, minf(1.0, dt * 10.0)) if dt > 0 else tp
	roll_r = lerpf(roll_r, tr, minf(1.0, dt * 10.0)) if dt > 0 else tr
	pos.y = gy
	position = Vector3(pos.x, gy + susp * 0.3, pos.z)
	rotation = Vector3.ZERO
	basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch_r) * Basis(Vector3.BACK, -roll_r)

## Team truck: keep 25 m behind the player's breadcrumb trail (or the player on foot).
func _ai_drive(_dt: float) -> Vector2:
	var p = G.player
	var lead: Vector3 = p.veh.pos if p.veh else p.pos
	var goal := lead
	var src: Array = p.veh.crumbs if p.veh else []
	if src.size() > 4:
		goal = src[maxi(0, src.size() - 4)]
	var d := Vector2(goal.x - pos.x, goal.z - pos.z)
	var dist_lead := Vector2(lead.x - pos.x, lead.z - pos.z).length()
	var want_y := Core.yaw_to(d.x, d.y)
	var err := Core.ang_diff(want_y, yaw)
	var stop := 30.0 if p.veh else 22.0
	var thr := 0.0
	if dist_lead > stop:
		var target_speed := clampf((dist_lead - stop) * 0.6, 3.0, 24.0)
		thr = 1.0 if speed < target_speed else -0.4
	else:
		thr = -1.0 if speed > 0.5 else 0.0
	if absf(err) > 1.4 and speed > 6: thr = -0.5
	return Vector2(thr, clampf(err * 2.0, -1, 1))

## Chase camera with free look (mouse turns the view round the truck).
func chase_cam(cam: Camera3D, look_yaw: float, look_pitch: float, dt: float) -> void:
	cam_yaw = lerp_angle(cam_yaw, yaw, minf(1.0, dt * 3.0))
	var a := cam_yaw + look_yaw
	var sl := kind == "sled"
	var back := Core.fwd_of(a) * (-6.0 if sl else -9.0)
	var target := pos + Vector3(0, 1.4 if sl else 2.0, 0)
	var cp := target + back + Vector3(0, (2.2 if sl else 3.2) - look_pitch * 4.0, 0)
	cp.y = maxf(cp.y, Core.height_at(cp.x, cp.z) + 1.2)
	cam.global_position = cam.global_position.lerp(cp, minf(1.0, dt * 8.0)) if cam.global_position.distance_to(cp) < 30 else cp
	cam.look_at(target + Core.fwd_of(a) * 6.0, Vector3.UP)
