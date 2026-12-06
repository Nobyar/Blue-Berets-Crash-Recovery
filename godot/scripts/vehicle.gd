extends Node3D
## The 4x4s: a detailed procedural truck, arcade driving over the height field (wheel-height pitch and roll,
## suspension bob, engine loop from the recorded truck clips), and the team truck that convoys behind the player.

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
const HALF_L := 2.6
const HALF_W := 1.05

func setup(p: Vector3, y: float, col: Color) -> void:
	pos = p
	yaw = y
	pos.y = Core.height_at(p.x, p.z)
	_build(col)
	_place(0.0)

func _build(col: Color) -> void:
	body = Node3D.new()
	add_child(body)
	var paint := Mk.metal(col, 0.55, 0.35)
	var dark := Mk.mat(Color(0.05, 0.05, 0.055), 0.6)
	var steel := Mk.metal(Color(0.15, 0.15, 0.16), 0.4, 0.9)
	var glass := Mk.mat(Color(0.05, 0.07, 0.08), 0.05, 0.6)
	var tarp := Mk.fabric(col.darkened(0.25))
	Mk.box(body, Vector3(2.05, 0.55, 5.1), paint, Vector3(0, 0.95, 0))          # lower body
	Mk.box(body, Vector3(1.95, 0.55, 1.6), paint, Vector3(0, 1.45, -1.55))     # hood
	Mk.box(body, Vector3(1.98, 0.85, 1.8), paint, Vector3(0, 1.65, 0.1))      # cab
	Mk.box(body, Vector3(1.9, 0.55, 0.06), glass, Vector3(0, 1.82, -0.79), Vector3(-0.35, 0, 0))   # windscreen
	Mk.box(body, Vector3(0.06, 0.45, 1.3), glass, Vector3(-0.99, 1.85, 0.15))
	Mk.box(body, Vector3(0.06, 0.45, 1.3), glass, Vector3(0.99, 1.85, 0.15))
	Mk.box(body, Vector3(1.9, 0.35, 0.06), glass, Vector3(0, 1.85, 1.0))
	Mk.box(body, Vector3(2.0, 1.0, 1.55), tarp, Vector3(0, 1.75, 1.75))        # covered bed
	for i in 3: Mk.box(body, Vector3(2.04, 0.04, 0.05), steel, Vector3(0, 2.25, 1.1 + i * 0.6))
	Mk.box(body, Vector3(2.1, 0.35, 0.18), steel, Vector3(0, 0.95, -2.62))     # bull bar
	for s in [-1, 1]:
		Mk.box(body, Vector3(0.12, 0.6, 0.12), steel, Vector3(0.75 * s, 1.15, -2.62))
		Mk.sphere(body, 0.11, Mk.emissive(Color(1.0, 0.95, 0.8), 3.0), Vector3(0.72 * s, 1.35, -2.36), Vector3(1, 1, 0.4), 10)
		Mk.box(body, Vector3(0.12, 0.08, 0.04), Mk.emissive(Color(1, 0.1, 0.05), 1.5), Vector3(0.88 * s, 1.15, 2.56))
		Mk.box(body, Vector3(0.05, 0.12, 0.2), dark, Vector3(1.05 * s, 1.95, -0.65))  # mirrors
		Mk.box(body, Vector3(0.35, 0.12, 1.2), dark, Vector3(1.0 * s, 0.68, 0.2))     # step / sill
	Mk.cyl(body, 0.03, 0.03, 1.8, steel, Vector3(-0.85, 2.9, 0.5), Vector3.ZERO, 6)   # whip antenna
	Mk.box(body, Vector3(1.7, 0.08, 1.2), steel, Vector3(0, 2.1, 0.1))         # roof rack
	for wz in [-1.6, 1.65]:
		for s in [-1, 1]:
			var wn := Node3D.new()
			wn.position = Vector3(0.95 * s, 0.48, wz)
			body.add_child(wn)
			Mk.cyl(wn, 0.48, 0.48, 0.36, dark, Vector3.ZERO, Vector3(0, 0, PI / 2), 18)
			Mk.cyl(wn, 0.26, 0.26, 0.38, steel, Vector3.ZERO, Vector3(0, 0, PI / 2), 10)
			wheels.append(wn)
	for mi in body.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	head_l = SpotLight3D.new(); head_r = SpotLight3D.new()
	for hl in [head_l, head_r]:
		hl.spot_range = 70; hl.spot_angle = 28; hl.light_energy = 0.0; hl.light_color = Color(1.0, 0.95, 0.85)
		body.add_child(hl)
	head_l.position = Vector3(-0.72, 1.35, -2.5); head_r.position = Vector3(0.72, 1.35, -2.5)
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
	return pos + Core.right_of(yaw) * -1.6 + Core.fwd_of(yaw) * 0.2

func enter(as_player: bool) -> void:
	driver = as_player
	if not engine.playing: engine.play()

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
		thr = (1.0 if Input.is_physical_key_pressed(KEY_W) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_S) else 0.0)
		thr += Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT)
		st = (1.0 if Input.is_physical_key_pressed(KEY_A) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_D) else 0.0)
		var lx := Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
		if absf(lx) > 0.15: st -= lx
		brake = Input.is_physical_key_pressed(KEY_SPACE)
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
	if engine.playing:
		engine.pitch_scale = 0.7 + absf(speed) / 22.0 * 0.9 + absf(thr) * 0.1
		engine.volume_db = -14 + absf(thr) * 4 + absf(speed) * 0.2

func _drive(dt: float, thr: float, st: float, brake: bool) -> void:
	var n := Core.normal_at(pos.x, pos.z)
	var fw := Core.fwd_of(yaw)
	var slope_acc := -Vector3(fw.x, 0, fw.z).dot(Vector3(n.x, 0, n.z)) * -9.0
	if thr > 0: speed += thr * (7.0 if speed >= 0 else 14.0) * dt
	elif thr < 0: speed += thr * (12.0 if speed > 0 else 4.0) * dt
	else: speed = move_toward(speed, 0.0, 2.0 * dt)
	if brake: speed = move_toward(speed, 0.0, 16.0 * dt)
	speed += slope_acc * dt * 0.3
	var rough := 1.0 - 0.25 * (1.0 - Core.sstep(0.85, 0.98, n.y))
	speed = clampf(speed, -7.0, 26.0 * rough)
	steer = lerpf(steer, st, 1.0 - exp(-dt * 5.0))
	var turn := steer * clampf(absf(speed) / 6.0, 0, 1) * lerpf(0.9, 0.35, clampf(absf(speed) / 26.0, 0, 1))
	yaw += turn * dt * signf(speed) if absf(speed) > 0.1 else 0.0
	var move := Core.fwd_of(yaw) * speed * dt
	pos += move
	# colliders and the wreck stop the truck
	var tmp := Char.new()
	tmp.radius = 1.6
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
	for i in wheels.size():
		(wheels[i] as Node3D).rotation.x -= speed * dt / 0.48
		if i % 2 == 0: pass
	for i in [0, 1]: (wheels[i] as Node3D).rotation.y = steer * 0.45

func _place(dt: float) -> void:
	var fw := Core.fwd_of(yaw)
	var rt := Core.right_of(yaw)
	var hf := Core.height_at(pos.x + fw.x * 1.6, pos.z + fw.z * 1.6)
	var hb := Core.height_at(pos.x - fw.x * 1.6, pos.z - fw.z * 1.6)
	var hl := Core.height_at(pos.x - rt.x * 0.95, pos.z - rt.z * 0.95)
	var hr := Core.height_at(pos.x + rt.x * 0.95, pos.z + rt.z * 0.95)
	var gy := (hf + hb + hl + hr) * 0.25
	var tp := atan2(hf - hb, 3.2)
	var tr := atan2(hr - hl, 1.9)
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
	var back := Core.fwd_of(a) * -9.0
	var target := pos + Vector3(0, 2.0, 0)
	var cp := target + back + Vector3(0, 3.2 - look_pitch * 4.0, 0)
	cp.y = maxf(cp.y, Core.height_at(cp.x, cp.z) + 1.2)
	cam.global_position = cam.global_position.lerp(cp, minf(1.0, dt * 8.0)) if cam.global_position.distance_to(cp) < 30 else cp
	cam.look_at(target + Core.fwd_of(a) * 6.0, Vector3.UP)
