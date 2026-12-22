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
var crumb_base := 0          # crumbs dropped off the front so far (so a follower's index into the track stays valid)
const CRUMB := 6.0
var trail_i := 0             # following: absolute index of the track segment it is on
var passengers: Array = []
var body: Node3D
var wheels: Array = []
var head_l: SpotLight3D
var head_r: SpotLight3D
var bar: SpotLight3D          # the narrow long-range beam
var spill: OmniLight3D        # beam light thrown back off the ground onto the bumper and bonnet
var lamp_k := 0.0             # how far the lamps are on (0..1), eased
var lamp_on_t := -1.0         # seconds since the lamps were switched on (ignition flicker)
var lens_mats: Array = []     # the lamp lenses' materials (glow with the lamps)
var cones: Array = []         # beam haze cones
static var cone_shader: Shader
static var lamps_off := false   # tests: measure the scene with the lamps out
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
var sled_bar: Node3D          # the snowmobile's handlebar (turns with the steering)
var bar_rest := Basis.IDENTITY
var sb_rest := Basis.IDENTITY   # the sled body's own rotation in the model, before any lean
var rider: Char               # the player's own figure astride the snowmobile, seen from the chase camera
var half_l := 2.6
var half_w := 1.05
var lean := 0.0
var roll_spin := 0.0
var gun50: Gun50          # the .50 cal on the 4x4's roof ring
var run: GunRun           # a teammate driving the gunner (gunrun.gd)
var gun_crew: Char        # a teammate on the .50 while the player drives

func setup(p: Vector3, y: float, col: Color, k: String = "ltv") -> void:
	kind = k
	pos = p
	yaw = y
	pos.y = Core.height_at(p.x, p.z)
	_build(col)
	_place(0.0)
	if kind == "ltv": gun50 = Gun50.mount_on(self)   # (measures the roof from the separate parts: before the merge)
	# models from tools/build_vehicles.py come with their fixed parts already in one mesh ("main"), which keeps its
	# distance LODs. For the others, bake the fixed parts into one mesh per material here: wheels, skis, the sled's
	# leaning body and the lamp lenses move or glow on their own and stay separate
	if model.find_child("main", true, false) == null:
		var skip: Array = wheels + skis + [sled_body]
		for i in 3: skip.append(model.find_child("hl_%d" % i, true, false))
		Mk.merge_static(model, skip)

var model: Node3D   # the vehicle's own model (veh_<kind>.glb) under body

func _build(_col: Color) -> void:
	# the browser game's own model (tools/bake_vehicles.mjs), set down so its lowest point (tyres / skis) meets the ground
	body = Node3D.new()
	add_child(body)
	if VEH.is_empty(): VEH = Core.read_json("res://models/veh.json")
	var scn: Node3D = Core.scene("res://models/veh_%s.glb" % kind)
	Surf.dress(scn)
	body.add_child(scn)
	model = scn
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
	sled_bar = scn.find_child("bar", true, false) as Node3D
	if sled_bar: bar_rest = sled_bar.transform.basis
	if sled_body: sb_rest = sled_body.transform.basis
	var hl0 := scn.find_child("hl_0", true, false) as Node3D
	var hl_z := (hl0.position.z if hl0 else -2.4)
	var hl_y := (hl0.position.y if hl0 else 1.3) + scn.position.y
	half_l = (VEH.get(kind, {}).get("half", [1.0, 0, 2.2]) as Array)[2] + 0.4
	half_w = (VEH.get(kind, {}).get("half", [1.0, 0, 2.2]) as Array)[0]
	var hx := 0.0 if kind == "sled" else 0.72
	_build_lamps(scn, Vector3(hx, hl_y, hl_z))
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

## Headlamps after the browser game's (LP.lamps in 03_fx.js, the lamp sync in 05_craft.js): a dipped beam on each lamp
## (90 m, 30 deg, aimed 1 deg down) and, on the truck being driven, a narrow long-range bar (200 m, 8.6 deg) aimed nearly
## level. The falloff is gentler than the JS inverse square (dip_atten / bar_atten), so the road stays lit 40-80 m out
## without a burnt-out patch in front of the bonnet.
## They hang off the body, so they pitch and roll with the suspension; the dipped beams turn a little into the
## corner with the steering; switching on, they flicker up; the lenses glow; at night a faint haze shows each beam;
## a soft spill light stands for the beam bouncing off the ground back onto the truck's nose.
const LAMP := {"dip": 5.0, "dip_atten": 1.25, "dip_range": 90.0, "dip_angle": 30.0, "dip_down": 1.0, "bar": 9.0, "bar_atten": 1.0, "bar_range": 200.0,
	"bar_angle": 8.6, "bar_down": 0.6, "turn": 0.12, "spill": 0.9, "haze": 0.05, "col": Color(1.0, 0.95, 0.86)}

func _build_lamps(scn: Node3D, at: Vector3) -> void:
	var sl := kind == "sled"
	head_l = SpotLight3D.new(); head_r = SpotLight3D.new(); bar = SpotLight3D.new()
	for l in [head_l, head_r, bar]:
		l.light_color = LAMP.col; l.light_energy = 0.0; l.visible = false
		l.shadow_bias = 0.08; l.shadow_normal_bias = 1.5
		body.add_child(l)
	for l in [head_l, head_r]:
		l.spot_range = LAMP.dip_range; l.spot_angle = LAMP.dip_angle; l.spot_attenuation = LAMP.dip_atten; l.spot_angle_attenuation = 0.55
		l.rotation.x = deg_to_rad(-LAMP.dip_down)
	head_l.position = Vector3(-at.x, at.y, at.z - 0.15); head_r.position = Vector3(at.x, at.y, at.z - 0.15)
	bar.spot_range = LAMP.bar_range; bar.spot_angle = LAMP.bar_angle; bar.spot_attenuation = LAMP.bar_atten; bar.spot_angle_attenuation = 0.7
	bar.rotation.x = deg_to_rad(-LAMP.bar_down)
	bar.position = Vector3(0, at.y + (0.1 if sl else 0.28), at.z - 0.2)
	# the lamp lenses (hl_<i> in the model) glow with the lamps
	for i in 3:
		var n := scn.find_child("hl_%d" % i, true, false)
		if n == null: continue
		for mi in ([n] if n is MeshInstance3D else []) + n.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			for si in m.mesh.get_surface_count():
				var bm := m.get_active_material(si) as BaseMaterial3D
				if bm == null: continue
				var d := bm.duplicate() as BaseMaterial3D
				d.emission_enabled = true; d.emission = LAMP.col; d.emission_energy_multiplier = 0.0
				m.set_surface_override_material(si, d)
				lens_mats.append([d, 0.3 if i == 2 else 1.2])
	# haze cones: an additive cone along each dipped beam, brightest near the lamp and fading out along it
	if cone_shader == null:
		cone_shader = Shader.new()
		cone_shader.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform float k = 0.0;
uniform vec3 col : source_color = vec3(1.0, 0.95, 0.86);
varying float along;
void vertex() { along = clamp(0.5 - VERTEX.y / 16.0, 0.0, 1.0); }
void fragment() {
	float edge = pow(clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 1.5);
	float fall = (1.0 - along) * (1.0 - along);
	ALBEDO = col; ALPHA = 1.0;
	EMISSION = vec3(0.0);
	ALBEDO *= k * edge * fall;
}"""
	for l in [head_l, head_r]:
		var cm := CylinderMesh.new()
		var ln := 16.0
		cm.top_radius = 0.06; cm.bottom_radius = ln * tan(deg_to_rad(LAMP.dip_angle)) * 0.55; cm.height = ln
		cm.radial_segments = 16; cm.rings = 1; cm.cap_top = false; cm.cap_bottom = false
		var mat := ShaderMaterial.new(); mat.shader = cone_shader
		var mi := MeshInstance3D.new(); mi.mesh = cm; mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# the cylinder runs along -Y (top at the lamp): tip it forward along the beam's -Z
		var piv := Node3D.new(); l.add_child(piv); piv.rotation.x = PI / 2
		piv.add_child(mi); mi.position = Vector3(0, -ln * 0.5, 0)
		mi.visible = false
		cones.append([mi, mat, ln])
	spill = OmniLight3D.new(); spill.light_color = LAMP.col; spill.omni_range = 7.0; spill.omni_attenuation = 1.2
	spill.position = Vector3(0, 0.5, at.z - 3.5); spill.visible = false; spill.light_specular = 0.2
	body.add_child(spill)
	if sl: head_l.visible = false   # the snowmobile has one lamp: head_r at the centre
	if sl: head_r.position.x = 0.0

## Night factor as World.update_time works it out (1 = full night).
func _night() -> float:
	if G.world == null: return 0.0
	return 1.0 - Core.sstep(-0.3, -0.04, G.world.sun_dir_for(G.world.tod).y)

func _lamps(dt: float, st: float) -> void:
	var used := driver or ai or absf(speed) > 0.5
	var lit := Core.sstep(0.2, 0.5, _night()) if used and not lamps_off else 0.0
	if lit > 0.0 and lamp_k <= 0.001: lamp_on_t = 0.0
	if lamp_on_t >= 0.0: lamp_on_t += dt
	lamp_k = lerpf(lamp_k, lit, minf(1.0, dt * 6.0))
	var k := lamp_k
	if lamp_on_t >= 0.0 and lamp_on_t < 0.35:   # switching on: the filaments catch with a stutter
		k *= 0.35 + 0.65 * float(int(lamp_on_t * 40.0) % 3 != 1)
	var ex := 1.0
	if G.settings.get("preset", "high") == "low": ex *= 0.7
	var sl := kind == "sled"
	var dip: float = LAMP.dip * ex * k * (1.6 if sl else 1.0)
	for l in [head_l, head_r]:
		l.light_energy = dip
		l.visible = dip > 0.01 and not (sl and l == head_l)
		l.rotation.y = st * LAMP.turn
	head_l.shadow_enabled = driver and Settings.quality().lshadow   # High and Ultra only: an extra shadow map and lighting pass
	head_r.shadow_enabled = sl and head_l.shadow_enabled
	# the long-range bar only on the truck being driven, as the JS pool lends its second lamp to the player's truck
	bar.light_energy = LAMP.bar * ex * k * (0.6 if sl else 1.0)
	bar.visible = driver and bar.light_energy > 0.01
	for m in lens_mats: m[0].emission_energy_multiplier = k * m[1] * 2.0
	spill.light_energy = LAMP.spill * k * (0.5 if sl else 1.0)
	spill.visible = spill.light_energy > 0.01
	var night := _night()
	for c in cones:
		var on: bool = k * night > 0.02 and c[0].get_parent().get_parent().visible
		c[0].visible = on
		if on: c[1].set_shader_parameter("k", LAMP.haze * k * night * (1.6 if Core.map_id == "desert" else 1.0))

func driver_door() -> Vector3:
	return pos + Core.right_of(yaw) * -(half_w + 0.6) + Core.fwd_of(yaw) * 0.2

## Where the gunner climbs up: behind the tailgate.
func rear_step() -> Vector3:
	return pos - Core.fwd_of(yaw) * (half_l + 0.5)

func enter(as_player: bool) -> void:
	driver = as_player
	if as_player and kind == "sled": _seat_rider(0.0)
	if not engine.playing and kind != "sled": engine.play()

func exit_vehicle() -> void:
	driver = false
	if rider: rider.visible = false
	var p = G.player
	p.veh = null
	var d := driver_door()
	p.step_off(d, yaw + p.vyaw)   # facing where he looked from the seat (exitVehicle)
	p.vyaw = 0.0; p.pitch = 0.0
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
	elif ai:
		var r: Vector2 = run.steer(dt) if run else _ai_drive(dt)
		thr = r.x; st = r.y
	_drive(dt, thr, st, brake)
	_place(dt)
	# the track it drives (whoever is at the wheel), for the team's truck to follow
	if absf(speed) > 0.3 and (crumbs.is_empty() or crumbs[-1].distance_to(pos) > CRUMB):
		crumbs.append(pos)
		if crumbs.size() > 400: crumbs.pop_front(); crumb_base += 1
	_lamps(dt, st)
	if driver and kind == "sled": _seat_rider(dt)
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
		for c in G.world.colliders:
			# not the bunker's walls under the ground, nor anything knocked down (as the player's _collide)
			if c.get("dead", false) or pos.y > float(c.get("y1", 1e9)) - 0.05: continue
			tmp._push_box(c)
	if G.wreck.has("pos"): tmp.pos = G.wreck_push(tmp.pos, 1.8)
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

## The player on the snowmobile (seatDriver in 05_craft.js): the browser game's driver figure (an operator, role a3,
## rifle slung) sits astride the seat with boots on the running boards and gloves on the grips, and leans with the sled.
## It hangs off the sled's body node, so it pitches, rolls and leans with it. Positions are in the vehicle's frame
## (ground under the sled at y = 0, nose toward -Z): seat = the Char's origin (its pelvis sits 0.3 H above it, on the
## cushion), boards = running-board tops, grip = each grip's offset from the handlebar's centre.
const RIDER := {"role": "a3", "seat": Vector3(0, 0.16, 0.34), "boards": 0.33, "grip": Vector3(0.31, 0.0, 0.03), "bar_turn": 0.35, "look": 0.12}

static var rider_off := false   # tests: the before picture (no figure on the seat)

func _seat_rider(dt: float) -> void:
	if sled_body == null: return
	if rider_off:
		if rider: rider.visible = false
		return
	if rider == null:
		rider = Char.new()
		sled_body.add_child(rider)
		rider.setup("soldier", Vector3.ZERO, {"role": RIDER.role, "static_spot": true})
		rider.pose = "ride"
	# vehicle frame -> the sled body's own frame (it sits in the model with an offset, and leans)
	var to_sb: Transform3D = (sled_body.get_parent() as Node3D).transform
	var n: Node = sled_body.get_parent().get_parent()
	while n != null and n != self:
		to_sb = (n as Node3D).transform * to_sb
		n = n.get_parent()
	to_sb = (to_sb * Transform3D(sb_rest, sled_body.position)).affine_inverse()
	if sled_bar: sled_bar.transform.basis = Basis(Vector3.UP, steer * RIDER.bar_turn) * bar_rest
	rider.visible = true
	rider.pose = "ride"
	rider.pos = to_sb * RIDER.seat
	rider.yaw = steer * RIDER.look
	rider.straddle = (to_sb * Vector3(0, RIDER.boards, 0)).y - rider.pos.y
	rider.speed_now = 0.0; rider.aim = 0.0; rider.hp = 100.0; rider.dead = false
	var c_inv := Transform3D(Basis(Vector3.UP, rider.yaw), rider.pos).affine_inverse()
	var g: Array = []
	for sd in [-1.0, 1.0]:
		var off := Vector3(sd * RIDER.grip.x, RIDER.grip.y, RIDER.grip.z)
		var at: Vector3 = (sled_bar.transform * off) if sled_bar else (to_sb * Vector3(sd * 0.33, 1.03, -0.19))
		g.append(c_inv * at)
	rider.grips = g
	rider.animate(maxf(dt, 1.0 / 60.0))

## Team truck: keep 25 m behind the player's breadcrumb trail (or the player on foot).
## The team's truck: follows the lead truck's own track (its crumbs) with pure pursuit, holding CONVOY_GAP metres
## behind it along the track while the player rides (driving or on a gun); once the player is on foot, it closes up
## and stops PARK_GAP along the track short of the parked lead (the mission then dismounts the team).
func _ai_drive(_dt: float) -> Vector2:
	var m = G.mission
	var lead: Node3D = m.last_lead if m else null
	if lead == null or lead == self: return Vector2(-1.0 if speed > 0.5 else 0.0, 0.0)
	var riding: bool = m.lead_truck() != null
	var gap: float = m.CONVOY_GAP if riding else m.PARK_GAP
	var tr: Array = lead.crumbs.duplicate()
	tr.append(lead.pos)
	var p2 := Vector2(pos.x, pos.z)
	var goal: Vector3 = lead.pos
	var rem: float = p2.distance_to(Vector2(lead.pos.x, lead.pos.z))
	var i0: int = clampi(trail_i - lead.crumb_base, 0, maxi(0, tr.size() - 2))
	if tr.size() >= 2:
		var best := i0
		var bd := INF
		for i in range(i0, mini(i0 + 6, tr.size() - 1)):
			var q := Geometry2D.get_closest_point_to_segment(p2, Vector2(tr[i].x, tr[i].z), Vector2(tr[i + 1].x, tr[i + 1].z))
			var d := q.distance_to(p2)
			if d < bd: bd = d; best = i
		trail_i = best + lead.crumb_base
		var q0 := Geometry2D.get_closest_point_to_segment(p2, Vector2(tr[best].x, tr[best].z), Vector2(tr[best + 1].x, tr[best + 1].z))
		# metres left along the track to the lead, and the aim point LOOK metres on along it
		var along := 0.0
		var cur := q0
		var look := 12.0
		var aim := Vector2.INF
		for k in range(best + 1, tr.size()):
			var nx := Vector2(tr[k].x, tr[k].z)
			var L := cur.distance_to(nx)
			if aim == Vector2.INF and along + L >= look: aim = cur + (nx - cur) / maxf(L, 0.01) * (look - along)
			along += L; cur = nx
		if aim == Vector2.INF: aim = cur
		rem = along + bd
		goal = Vector3(aim.x, 0, aim.y)
		if bd > 25.0: goal = Vector3(q0.x, 0, q0.y)   # off the track: get back on it first
	var err := Core.ang_diff(Core.yaw_to(goal.x - pos.x, goal.z - pos.z), yaw)
	var thr := 0.0
	# match the lead's speed, plus or minus what it takes to close or open the gap to it
	var want := clampf(maxf(lead.speed, 0.0) + (rem - gap) * 0.4, 0.0, 24.0)
	if rem <= gap and lead.speed < 1.0: want = 0.0
	if absf(err) > 0.8: want = minf(want, 5.0)   # round a bend at a sane speed
	if want < 0.3:
		thr = -0.8 if speed > 0.5 else 0.0
	else:
		thr = clampf((want - speed) * 0.5, -0.6, 1.0)
	return Vector2(thr, clampf(err * 2.0, -1, 1))

## Chase camera with free look (mouse turns the view round the truck).
func chase_cam(cam: Camera3D, look_yaw: float, look_pitch: float, dt: float) -> void:
	cam_yaw = lerp_angle(cam_yaw, yaw, minf(1.0, dt * 3.0))
	var a := cam_yaw + look_yaw
	var sl := kind == "sled"
	var back := Core.fwd_of(a) * (-6.0 if sl else -9.0)
	var target := pos + Vector3(0, 1.4 if sl else 2.0, 0)
	var cp := target + back + Vector3(0, (2.4 if sl else 3.8) - look_pitch * 4.0, 0)
	cp.y = maxf(cp.y, Core.height_at(cp.x, cp.z) + 1.2)
	cam.global_position = cam.global_position.lerp(cp, minf(1.0, dt * 8.0)) if cam.global_position.distance_to(cp) < 30 else cp
	cam.look_at(target + Core.fwd_of(a) * 10.0, Vector3.UP)
