extends Node3D
## The player: movement (speeds, stamina, stances from updatePlayer in 04_chars.js), weapons, DEW-7, interaction.

const WEAPONS := [
	{"id": "carbine", "name": "M4A1 CARBINE", "mag": 30, "res": 210, "rpm": 780, "auto": true, "dmg": 34, "ads_fov": 48, "rec": [0.011, 0.005], "spread": 0.0012, "hip": 0.022, "rt": 1.7, "snd": "car", "key": KEY_1},
	{"id": "dmr", "name": "MK11 MARKSMAN RIFLE", "mag": 10, "res": 60, "rpm": 220, "auto": false, "dmg": 80, "ads_fov": 14, "rec": [0.03, 0.008], "spread": 0.0002, "hip": 0.035, "rt": 2.2, "snd": "dmr", "key": KEY_2},
	{"id": "pistol", "name": "M17 SIDEARM", "mag": 17, "res": 68, "rpm": 420, "auto": false, "dmg": 25, "ads_fov": 62, "rec": [0.02, 0.008], "spread": 0.004, "hip": 0.018, "rt": 1.4, "snd": "pis", "key": KEY_3},
	{"id": "knife", "name": "COMBAT KNIFE", "melee": true, "ads_fov": 75, "key": KEY_4},
	{"id": "emitter", "name": "DEW-7 EMITTER", "tool": true, "ads_fov": 34, "key": KEY_5},
	{"id": "designator", "name": "LD-3 DESIGNATOR", "tool": true, "ads_fov": 16, "key": KEY_6},
	{"id": "rad", "name": "RAD-7 SURVEY METER", "tool": true, "ads_fov": 62, "key": KEY_7},
]
## Grenades as throwGrenade() / updateProjectiles() in 04_chars.js: 3 frags (G) and 3 flashbangs (B).
const FRAG_R := 13.0
## RAD-7 tracker reach, far falloff and bearing wander per 100 m, as RAD_RANGE / RAD_FAR / RAD_WANDER in 06_game.js.
const RAD_RANGE := 450.0
const RAD_FAR := 60.0
const RAD_WANDER := 0.04
const RECOIL_PAT := [0, 0.3, -0.2, 0.5, 0.8, 0.3, -0.5, -0.9, -0.4, 0.4, 0.9, 0.5, -0.3, -0.8]
const DEW_CONE := 0.07
const DEW_GRACE := 0.65
const BASE_FOV := 75.0

var pos := Vector3.ZERO
var vel := Vector3.ZERO
var yaw := 0.0
var pitch := 0.0
var stance := 0
var eye := 1.68
var on_ground := true
var hp := 100.0
var stamina := 100.0
var winded := false
var sprinting := false
var last_hurt := -99.0
var dead := false
var dead_t := 0.0
var w := 0
var ammo := []
var reserve := []
var reload_t := 0.0
var fire_cd := 0.0
var shot_n := 0
var ads := 0.0
var bob := 0.0
var shake := 0.0
var rec_p := 0.0
var rec_y := 0.0
var veh: Node3D = null
var gun: Node3D = null      # the truck whose .50 cal the player is on (a teammate drives)
var vyaw := 0.0
var nv := false
var light_on := false
var beam_on := false
var dew_grace := 0.0
var on_target := false
var lean := 0.0
var land := 0.0
var land_was := 0.0
var swap_t := 0.0
var motion := VmMotion.new()   # how the weapon in hand moves
var trig_k := 0.0              # the trigger finger, 0..1
var swing_t := -1.0   # seconds into the current knife attack, < 0 when the knife is at rest
var swing_n := 0      # attacks so far: picks slash, backhand or jab in turn
var frozen := 0.0
var hurt_flash := 0.0
var swx := 0.0   # weapon sway from mouse motion, as P.swx / P.swy
var swy := 0.0
var sp_k := 0.0
var last_shot := -99.0
var frags := 3
var flashes := 3
var grenades := []
var whiteout := 0.0
var ear := 0.0   # concussion (earRing in the JS): ringing ears, muffled world, blurred view; fades over ~7 s
var _ring: AudioStreamPlayer
static var _lp: AudioEffectLowPassFilter
# designator: paint time, cooldown, strike countdown (down.des / desCool / strikeT in 05_craft.js)
var des := 0.0
var des_cool := 0.0
var strike_t := -1.0
var des_on_target := false
# RAD-7 state (radm in 06_game.js)
var radm := {"on": false, "v": 0.1, "dir": 0.0, "click": 0.0, "tgt": false, "td": 0.0, "tdir": 0.0, "show": 0.0, "k": 0.0, "n": 0}
var _click: AudioStreamPlayer

var cam: Camera3D
var vm_root: Node3D
var vms := []
var flash_light: SpotLight3D
var muzzle_light: OmniLight3D
var muzzle_flash: MuzzleFlash
var beam: DewBeam
var _beam_was := false   # for the DEW's fire / power-down sounds
var _beam_hit := false   # this frame's beam, worked out in _dew and drawn by _beam_draw after the camera moves
var _beam_dt := 0.0
var _mouse := Vector2.ZERO
var _lmb := false
var _lmb_pressed := false
var _rmb := false
var _pressed := {}

func _ready() -> void:
	cam = Camera3D.new()
	cam.fov = BASE_FOV
	cam.near = 0.03
	cam.far = 9000.0
	add_child(cam)
	cam.current = true
	G.cam = cam
	vm_root = Node3D.new()
	vm_root.scale = Vector3.ONE * 0.74
	cam.add_child(vm_root)
	for wd in WEAPONS:
		var m := Viewmodel.build(wd.id)
		m.visible = false
		vm_root.add_child(m)
		vms.append(m)
		ammo.append(wd.get("mag", 0))
		reserve.append(wd.get("res", 0))
	var fill := OmniLight3D.new()   # a soft key light on the weapon only (layer 2), so the gun reads at dusk and at night
	fill.light_cull_mask = 2; fill.omni_range = 1.4; fill.light_energy = 0.04; fill.light_color = Color(1.0, 0.95, 0.9)
	cam.add_child(fill); fill.position = Vector3(0.35, 0.25, 0.1)
	flash_light = SpotLight3D.new()
	flash_light.spot_range = 60; flash_light.spot_angle = 22; flash_light.light_energy = 3.0; flash_light.visible = false
	flash_light.light_color = Color(1.0, 0.95, 0.85); flash_light.shadow_enabled = true
	cam.add_child(flash_light)
	flash_light.position = Vector3(0.15, -0.1, 0)
	muzzle_light = OmniLight3D.new()
	muzzle_light.omni_range = 9; muzzle_light.light_color = Color(1.0, 0.7, 0.35); muzzle_light.light_energy = 0
	cam.add_child(muzzle_light)
	muzzle_light.position = Vector3(0.1, -0.05, -0.8)
	ChamberKit.torch = flash_light; ChamberKit.muzzle = muzzle_light
	muzzle_flash = MuzzleFlash.new()
	cam.add_child(muzzle_flash)
	beam = DewBeam.new()
	G.root3d.add_child(beam)
	beam.set_gun(vms[4])
	select(0)

func spawn_at(p: Vector3, y: float) -> void:
	step_off(p, y)
	pitch = 0.0
	hp = 100.0
	dead = false

## Put the player on his feet at p facing y, as he is (getting out of a truck or off the .50): health, pitch and the
## rest kept. spawn_at, which this used to be, set health back to 100, so a hop in and out healed him.
func step_off(p: Vector3, y: float) -> void:
	pos = p
	pos.y = ground_at(p.x, p.z, p.y)
	yaw = y
	vel = Vector3.ZERO
	stance = 0
	climb = 0.0; dip = 0.0; dip_v = 0.0; jump_t = 0.0; jumped = false; on_ground = true

func wdef() -> Dictionary:
	return WEAPONS[w]

func cycle(d: int) -> void:
	select((w + d + WEAPONS.size()) % WEAPONS.size())

func select(i: int) -> void:
	if i < 0 or i >= WEAPONS.size(): return
	w = i
	for k in vms.size(): vms[k].visible = k == i
	swap_t = 0.35
	motion.raise()
	reload_t = 0.0
	swing_t = -1.0
	beam_on = false
	cancel_aim()   # a new weapon comes up at the hip (toggle / touch AIM; a held button or trigger keeps aiming)

# ---------------------------------------------------------------- input
func _unhandled_input(e: InputEvent) -> void:
	if G.phase == "menu" or get_tree().paused: return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_mouse += e.relative
	elif e is InputEventMouseButton:
		if e.device == InputEvent.DEVICE_ID_EMULATION: return   # a touch turned into a click: the touch controls handle it
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and e.pressed:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		if e.button_index == MOUSE_BUTTON_LEFT:
			_lmb = e.pressed
			if e.pressed: _lmb_pressed = true
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			if aim_toggle(): _rmb = (not _rmb) if e.pressed else _rmb
			else: _rmb = e.pressed
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP: select((w + WEAPONS.size() - 1) % WEAPONS.size())
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN: select((w + 1) % WEAPONS.size())
	elif e is InputEventKey and e.pressed and not e.echo:
		_pressed[e.physical_keycode] = true

## Aim mode (setting "adsMode", Settings.default_ads_mode): "hold" keeps the sights up while the right button is down,
## "toggle" flips them with each right click so the left button fires while aimed. Mac trackpads right-click with a
## two-finger click, which can't be held while clicking to fire, so Macs start on toggle.
static func aim_toggle() -> bool:
	return G.settings != null and G.settings.get("adsMode", "hold") == "toggle"

## Drop the sights where the aim was latched: the right-button toggle and the touch AIM button (both toggles). A held
## right button in hold mode and a held controller trigger stay with the player's hand. all = true also drops a held
## right button (death, a vehicle, the .50 cal), so the sights come up only when pressed again.
func cancel_aim(all := false) -> void:
	if all or aim_toggle(): _rmb = false
	var c = G.controls
	if c != null and c.aim and not c._pad_aim: c.aim = false

var _aim_ctx := []   # [vehicle, .50 cal, dead] last frame: a change drops the aim

var held := {}   # keys held down by a test script
## Key k is the default key of an action (Controls.ACTIONS); the player's own binding, the controller and the touch
## buttons all count. Test scripts hold or tap the default key.
func key(k: Key) -> bool:
	var c := G.controls
	if c == null: return Input.is_physical_key_pressed(k) or held.get(k, false)
	return Input.is_physical_key_pressed(c.bound(k)) or held.get(k, false) or c.vheld.get(c.action(k), false)

func hit(k: Key) -> bool:
	var c := G.controls
	if c == null: return _pressed.get(k, false)
	return _pressed.get(c.bound(k), false) or (c.bound(k) == k and _pressed.get(k, false)) or c.vhit.get(c.action(k), false)

# ---------------------------------------------------------------- update
func tick(dt: float) -> void:
	_ears(dt)
	var ctx := [veh, gun, dead]
	if ctx != _aim_ctx:
		if not _aim_ctx.is_empty(): cancel_aim(true)
		_aim_ctx = ctx
	var bf: float = G.settings.get("fov", BASE_FOV)
	var afov: float = (bf / Gun50.ADS_ZOOM) if gun else wdef().ads_fov
	var sens: float = 0.0022 * G.settings.sens * (lerpf(1.0, afov / bf * float(G.settings.get("adsSens", 1.0)), ads))
	# controller and touch look (already in mouse counts)
	if G.controls: _mouse += G.controls.look
	if frozen > 0: frozen -= dt; _mouse *= 0.04
	if dead:
		dead_t += dt
		eye = lerpf(eye, 0.25, dt * 3)
		_place_cam(dt, 1.2)
		_mouse = Vector2.ZERO
		_pressed.clear()
		_beam_stop()
		if G.controls: G.controls.consume()
		if dead_t > 4.0 and G.mission: G.mission.respawn(); G.pmark("p_respawn")
		return
	if veh == null:
		yaw -= _mouse.x * sens
	else:
		vyaw = clampf(vyaw - _mouse.x * sens, -2.6, 2.6)
	pitch = clampf(pitch - _mouse.y * sens, -1.5, 1.5)
	# the gun trails the view by how fast it turns (counts per 1/60 s, so it swings the same at any frame rate)
	var tk := 0.0006 / 60.0 / maxf(dt, 0.001)
	swx = lerpf(swx, clampf(_mouse.x * tk, -0.05, 0.05), 1.0 - exp(-dt * 8.0))
	swy = lerpf(swy, clampf(_mouse.y * tk, -0.05, 0.05), 1.0 - exp(-dt * 8.0))
	_mouse = Vector2.ZERO
	if G.t - last_hurt > 6.0: hp = minf(100.0, hp + dt * 4.0)
	hurt_flash = maxf(0.0, hurt_flash - dt * 1.5)
	if hit(KEY_N): nv = not nv
	if hit(KEY_L): light_on = not light_on
	var hz = G.mission.horror if G.mission else null
	flash_light.visible = light_on and not (hz and hz.flick > 0 and Core.hash2(int(G.t * 30), 9) > 0.5)
	if (hit(KEY_X) or hit(KEY_V)) and G.mission: G.mission.ping()
	if hit(KEY_M) and G.hud: G.hud.tacmap.toggle()
	if hit(KEY_T) and veh == null and gun == null and G.mission: G.mission.pulse(false)
	if veh and veh.kind == "pulse" and (_lmb_pressed or (G.controls and G.controls.fire_pressed)) and G.mission: G.mission.pulse(true)
	if gun:
		_gunner(dt)
		_pressed.clear()
		_lmb_pressed = false
		if G.controls: G.controls.consume()
		return
	if veh:
		# the weapon stays on the camera, so in the chase view it filled the screen as a black shape: put it away
		vm_root.visible = false
		muzzle_flash.visible = false
		ads = move_toward(ads, 0.0, dt * 6.0)   # no sights from the seat (look speed and field of view at the hip)
		_beam_stop()
		if hit(KEY_F): veh.exit_vehicle()
		_pressed.clear()
		if G.controls: G.controls.consume()
		return
	G.pmark("p_input")
	_move(dt)
	G.pmark("p_move")
	_weapons(dt)
	G.pmark("p_weapons")
	if hit(KEY_F) and G.mission: G.mission.interact()
	G.pmark("p_interact")
	_place_cam(dt, 0.0)
	_beam_draw()
	_pressed.clear()
	_lmb_pressed = false
	if G.controls: G.controls.consume()

## On the .50: the view is the aim. The mission places the camera after the truck has moved (gun_cam).
var gun_range := -1.0     # metres to what the .50's sights are on (ground or alien), -1 when nothing in range
var _range_t := 0.0

func _gunner(dt: float) -> void:
	sprinting = false; reload_t = 0.0
	# aim down the M2's iron sights: AIM / right mouse / left trigger, hold or toggle as for the rifles
	var c := G.controls
	ads = move_toward(ads, 1.0 if (_rmb or (c != null and c.aim)) else 0.0, dt * Gun50.ADS_SPEED)
	pitch = clampf(pitch, Gun50.PITCH_MIN, Gun50.PITCH_MAX)
	vm_root.visible = false
	muzzle_flash.visible = false
	_beam_stop()
	var g: Gun50 = gun.gun50
	var trig := _lmb or (G.controls != null and G.controls.fire)
	var dir := -cam.global_basis.z
	if trig and g.trigger(cam.global_position, dir, true, ads):
		shake = maxf(shake, lerpf(0.34, 0.22, ads))
		rec_p += lerpf(0.0045, 0.003, ads)   # braced on the spade grips, eye on the sights
		last_shot = G.t
	if hit(KEY_F) and G.mission: G.mission.gun_off()

func gun_cam(dt: float) -> void:
	var g: Gun50 = gun.gun50
	shake = maxf(0.0, shake - dt * 1.6)
	rec_p = lerpf(rec_p, 0.0, 1.0 - exp(-dt * 9))
	var sk := shake * shake * 0.03 * float(G.settings.get("shake", 1.0)) * lerpf(1.0, 0.45, ads)
	var a := ads * ads * (3.0 - 2.0 * ads)
	position = g.eye_world()
	rotation = Vector3.ZERO
	cam.position = Vector3.ZERO
	var sh := _shake_dir(sk)
	cam.rotation = Vector3(pitch + rec_p + sh.x, yaw + sh.y, lerpf(-gun.roll_r * 0.35, 0.0, a) + sh.z)
	var bf: float = G.settings.get("fov", BASE_FOV)
	cam.fov = lerpf(cam.fov, lerpf(bf, bf / Gun50.ADS_ZOOM, a), 1.0 - exp(-dt * 14))
	g.aim_world(-cam.global_basis.z)
	if a > 0.0:
		# the gun now points where the view does: slide the eye down behind the rear aperture, on the line of the
		# front post (parallel to the bore), riding the recoil with the cradle
		position = position.lerp(g.sight_eye_world(), a)
	pos = g.eye_world() - Vector3(0, 1.45, 0)
	_range_t -= dt
	if _range_t <= 0.0:
		_range_t = 0.25
		var res: Dictionary = shoot_ray(cam.global_position, -cam.global_basis.z, Gun50.RANGE)
		gun_range = cam.global_position.distance_to(res.point) if res.has("char") or res.has("ground") else -1.0

## Feel of the body. JUMP_EARLY / JUMP_LATE: seconds a jump counts before landing / after leaving an edge. climb: how far
## (m) the eyes still trail the feet over uneven ground, closing at CLIMB_RATE per second. dip: the knees giving on
## landing: the eyes keep LAND_DIP of the fall's speed (6 m/s at most) and a damped spring catches them.
const JUMP_EARLY := 0.12
const JUMP_LATE := 0.1
const CLIMB_MAX := 0.3
const CLIMB_RATE := 14.0
const LAND_DIP := 0.7
const DIP_K := 170.0
const DIP_C := 19.0
var jump_t := 0.0
var air_t := 0.0
var jumped := false
var climb := 0.0
var dip := 0.0
var dip_v := 0.0
var ground_k := 1.0   # 1 on the ground, easing to 0 in the air: how much of the head bob shows

func _move(dt: float) -> void:
	if hit(KEY_C): stance = 0 if stance == 1 else 1
	if hit(KEY_Z): stance = 0 if stance == 2 else 2
	eye = lerpf(eye, [1.68, 1.05, 0.36][stance], 1.0 - exp(-dt * 9.0))
	var ls: Vector2 = G.controls.move if G.controls else Vector2.ZERO
	var f := (1.0 if key(KEY_W) else 0.0) - (1.0 if key(KEY_S) else 0.0) - ls.y
	var s := (1.0 if key(KEY_D) else 0.0) - (1.0 if key(KEY_A) else 0.0) + ls.x
	if frozen > 0: f = 0; s = 0
	var moving := absf(f) + absf(s) > 0.1
	if stamina <= 2: winded = true
	elif stamina > 22: winded = false
	# a sprint started while aimed on a toggle (right click or touch AIM) lowers the sights and runs, as a held aim
	# would be let go; in hold mode the held button still wins
	if hit(KEY_SHIFT) and f > 0.5 and stance == 0 and not winded: cancel_aim()
	sprinting = key(KEY_SHIFT) and f > 0.5 and stance == 0 and not winded and ads < 0.5
	var mx: float = 7.6 if sprinting else [4.4, 2.3, 0.9][stance]
	if ads > 0.5: mx *= 0.6
	var fw := Core.fwd_of(yaw)
	var rt := Core.right_of(yaw)
	var wl := maxf(Vector2(f, s).length(), 1.0)
	var wx := (fw.x * f + rt.x * s) / wl * mx
	var wz := (fw.z * f + rt.z * s) / wl * mx
	var n := Core.normal_at(pos.x, pos.z)
	var was := on_ground
	# a jump asked for just before landing, or just after stepping off an edge, still counts
	jump_t = JUMP_EARLY if hit(KEY_SPACE) else maxf(0.0, jump_t - dt)
	air_t = 0.0 if on_ground else air_t + dt
	var y0 := pos.y
	if on_ground:
		var k := 1.0 - exp(-dt * (10.0 if moving else 13.0))
		vel.x += (wx - vel.x) * k
		vel.z += (wz - vel.z) * k
		if n.y < 0.7: vel.x += n.x * 14 * dt; vel.z += n.z * 14 * dt
		if jump_t > 0.0 and stance: stance = 0; jump_t = 0.0
	else:
		var ka := 1.0 - exp(-dt * 1.2)
		vel.x += (wx - vel.x) * ka
		vel.z += (wz - vel.z) * ka
		vel.y -= 12.5 * dt
	if jump_t > 0.0 and stance == 0 and stamina > 6 and not jumped and air_t < JUMP_LATE:
		vel.y = 4.9; on_ground = false; stamina -= 7; jump_t = 0.0; jumped = true
	pos += vel * dt
	var px := pos
	_collide()
	# against a wall, a truck or the hull the player keeps only the speed along it (he used to go on running on the
	# spot, footsteps and head bob included, and shot off at full speed on reaching the corner)
	var out := Vector2(pos.x - px.x, pos.z - px.z)
	if out.length_squared() > 1e-8:
		var wn := out.normalized()
		var into := vel.x * wn.x + vel.z * wn.y
		if into < 0.0: vel.x -= wn.x * into; vel.z -= wn.y * into
	var gh := ground_at(pos.x, pos.z, pos.y)
	if pos.y <= gh + 0.001 or (was and pos.y - gh < 0.5 and vel.y <= 0.01):
		if not was:
			land = minf(1.0, -vel.y / 8.0)
			dip_v = maxf(vel.y * LAND_DIP, -6.0)
			if land > 0.2 and G.amb: G.amb.landing(self, land)
			if vel.y < -14: hurt((-vel.y - 14) * 7, "fall")
		pos.y = gh; vel.y = 0; on_ground = true; jumped = false
		# a step, a kerb or a crease in the ground: the feet move at once, the eyes follow
		if was: climb = clampf(climb + y0 - pos.y, -CLIMB_MAX, CLIMB_MAX)
	else:
		on_ground = false
	pos.x = clampf(pos.x, -Core.EDGE, Core.EDGE)
	pos.z = clampf(pos.z, -Core.EDGE, Core.EDGE)
	var spd := Vector2(vel.x, vel.z).length()
	stamina = clampf(stamina + (-9.0 if sprinting else (7.0 if moving else 14.0)) * dt, 0, 100)
	lean = lerpf(lean, (1.0 if key(KEY_E) else 0.0) - (1.0 if key(KEY_Q) else 0.0), 1.0 - exp(-dt * 9))
	var b0 := bob
	bob += spd * dt * lerpf(1.9, 1.4, sp_e)
	if on_ground and G.amb: G.amb.player_steps(self, b0)

func ground_at(x: float, z: float, _y: float) -> float:
	if G.world and G.world.bunker:
		var b: float = G.world.bunker.ground_for(x, z, _y)
		if not is_nan(b): return b
	var ch = G.wreck.get("chamber")
	if ch:
		var cg: float = ch.ground(x, z)
		if not is_nan(cg): return cg
	var h := Core.height_at(x, z)
	if G.world:
		for c in G.world.near(Vector3(x, 0, z)):
			if c.get("deck", false):
				var dx: float = x - c.x
				var dz: float = z - c.z
				var lx: float = dx * c.cs - dz * c.sn
				var lz: float = dx * c.sn + dz * c.cs
				if absf(lx) < c.hw and absf(lz) < c.hd and _y >= c.y1 - 0.6: h = maxf(h, c.y1)
	return h

const VEH_BUMP_H := 2.2     # height band (m) round a vehicle's base in which the player bumps into it
const VEH_BUMP_END := 0.3   # the box stops this far short of half_l (bumpers), so the tailgate step stays clear

func _collide() -> void:
	if G.world == null: return
	var p := pos
	for c in G.world.near(pos):
		if c.get("dead", false) or pos.y + 1.7 < c.get("y0", -1e9): continue
		if c.get("deck", false) and pos.y >= c.y1 - 0.6: continue
		if pos.y > c.y1 - 0.05: continue
		p = Char.push_box(p, 0.38, c)
	# the vehicles: a box round each body (the player used to walk straight through the 4x4s and the pulse truck)
	for v in G.vehicles:
		if v == veh or not is_instance_valid(v) or not v.visible or absf(pos.y - v.pos.y) > VEH_BUMP_H: continue
		p = Char.push_box(p, 0.38, {"x": v.pos.x, "z": v.pos.z, "hw": v.half_w, "hd": v.half_l - VEH_BUMP_END, "cs": cos(v.yaw), "sn": sin(v.yaw), "rad": v.half_l + 0.5})
	if G.wreck.has("pos"): p = G.wreck_push(p, 0.38)
	pos.x = p.x; pos.z = p.z

## The view's shake, k radians at most: a fast wander (three tones per axis, 4 to 12 Hz) instead of a new random angle
## every frame, which buzzed, and buzzed differently at every frame rate.
func _shake_dir(k: float) -> Vector3:
	if k <= 0.0: return Vector3.ZERO
	var t := Time.get_ticks_usec() * 1e-6 * TAU if not shake_clock_test else G.t * TAU
	return Vector3(sin(t * 5.0) * 0.5 + sin(t * 8.3 + 1.0) * 0.35 + sin(t * 12.1 + 2.0) * 0.25,
		sin(t * 4.6 + 4.0) * 0.5 + sin(t * 7.7 + 2.5) * 0.35 + sin(t * 11.3 + 0.5) * 0.25,
		(sin(t * 3.7 + 3.0) * 0.6 + sin(t * 6.9 + 5.0) * 0.4) * 0.5) * k
var shake_clock_test := false   # tests that step the game by hand take the shake from game time

func _place_cam(dt: float, roll: float) -> void:
	shake = maxf(0.0, shake - dt * 1.6)
	land = maxf(0.0, land - dt * 3.0)
	rec_p = lerpf(rec_p, 0.0, 1.0 - exp(-dt * 9))
	rec_y = lerpf(rec_y, 0.0, 1.0 - exp(-dt * 9))
	var spd := Vector2(vel.x, vel.z).length()
	_sprint_ease(dt)
	ground_k = move_toward(ground_k, 1.0 if on_ground else 0.0, dt * 8.0)
	var hb := _head_bob(spd)
	var bb := hb.y
	# as the JS: the kick grows with the square of the shake, so small knocks stay small and a blast throws the view
	var sk := shake * shake * 0.03 * float(G.settings.get("shake", 1.0))
	var sh := _shake_dir(sk)
	climb *= exp(-dt * CLIMB_RATE)
	# the knee spring, in steps short enough to stay the same at any frame rate
	var n := ceili(dt / 0.008)
	for i in n:
		dip_v += (-dip * DIP_K - dip_v * DIP_C) * dt / n
		dip += dip_v * dt / n
	var lean_off := Core.right_of(yaw) * (lean * 0.35 + hb.x)
	position = Vector3(pos.x, pos.y + eye + bb + climb + dip, pos.z) + lean_off
	cam.position = Vector3.ZERO
	rotation = Vector3.ZERO
	# concussed: the head lolls in a slow sway and dips with each heartbeat
	var tt := Time.get_ticks_msec() / 1000.0
	var sway := Vector3(sin(tt * 0.9) * 0.012 - beat * 0.012, sin(tt * 0.63) * 0.02, sin(tt * 0.77) * 0.04) * ear * float(G.settings.get("shake", 1.0))
	cam.rotation = Vector3(pitch + rec_p + sh.x + sway.x + hb.z, yaw + rec_y + sh.y + sway.y, -lean * 0.12 + roll + sh.z + sway.z + hb.w)
	var br := _breath(dt)
	cam.rotation.x += br.y; cam.rotation.y += br.x
	var wd := wdef()
	var bfov: float = G.settings.get("fov", BASE_FOV)
	var tfov := lerpf(bfov, wd.ads_fov, ads * ads * (3.0 - 2.0 * ads)) if veh == null else bfov
	if veh == null: tfov += SPRINT_FOV * sp_e * (1.0 - ads) * float(G.settings.get("bob", 1.0))
	cam.fov = lerpf(cam.fov, tfov, 1.0 - exp(-dt * 22))
	_viewmodel(dt, wd)
	swap_t = maxf(0.0, swap_t - dt * 2.5)

## Sprint feel. sp_k runs 0..1 as the player eases into a sprint (SPRINT_IN per second, about a third of a second) and
## back out (SPRINT_OUT, a little quicker so the gun is up soon after the run ends); sp_e is that eased with a
## smoothstep, so the gun, the head and the field of view never start or stop with a jolt.
const SPRINT_IN := 3.0
const SPRINT_OUT := 4.0
const SPRINT_FOV := 5.0   # degrees the view widens at a full sprint, for a sense of speed (off with head bob 0)
var sp_e := 0.0
func _sprint_ease(dt: float) -> void:
	var tgt := 1.0 if sprinting and veh == null and gun == null else 0.0
	sp_k = move_toward(sp_k, tgt, dt * (SPRINT_IN if tgt > sp_k else SPRINT_OUT))
	sp_e = sp_k * sp_k * (3.0 - 2.0 * sp_k)

## Head motion while moving, locked to the footsteps (ambience.gd plays a step each time bob passes PI * (n + 0.5)):
## the head dips as each foot lands and rises mid-stride, drifts a little toward the planted foot over each stride,
## and at a sprint adds a slight roll and nod. HEAD_BOB rows are [walk, sprint]: rise/dip m, side m, nod rad, roll rad.
## Kept small (a sprint rolls the view under 0.6 degrees) for comfort; scaled by the Head bob setting and mostly
## damped when aiming. Returns (side m, height m, nod rad, roll rad).
const HEAD_BOB := [[0.03, 0.012, 0.002, 0.0015], [0.05, 0.026, 0.005, 0.0095]]
func _head_bob(spd: float) -> Vector4:
	var k := minf(1.0, spd / 4.0) * (1.0 - ads * 0.8) * float(G.settings.get("bob", 1.0)) * ground_k
	if k <= 0.0: return Vector4.ZERO
	var e := sp_e
	var up := lerpf(HEAD_BOB[0][0], HEAD_BOB[1][0], e)
	var sd := lerpf(HEAD_BOB[0][1], HEAD_BOB[1][1], e)
	var nd := lerpf(HEAD_BOB[0][2], HEAD_BOB[1][2], e)
	var rl := lerpf(HEAD_BOB[0][3], HEAD_BOB[1][3], e)
	var st := cos(2.0 * bob)   # -1 as a foot lands, +1 mid-stride
	return Vector4(sin(bob) * sd, st * up * 0.5, -st * nd, -sin(bob) * rl) * k

## Marksman scope: a slow figure-eight of breathing that the reticle drifts through when scoped in, smaller crouched and
## smallest prone (SCOPE_BREATH, radians per stance), larger while moving or winded. Returns [yaw, pitch] offsets.
const SCOPE_BREATH := [0.0016, 0.0009, 0.00045]
var breath_t := 0.0
func _breath(dt: float) -> Vector2:
	breath_t += dt
	if wdef().id != "dmr" or veh != null or gun != null: return Vector2.ZERO
	var k: float = SCOPE_BREATH[clampi(stance, 0, 2)] * ads * (1.0 + minf(1.0, Vector2(vel.x, vel.z).length() / 3.0) * 2.0 + (1.0 if winded else 0.0))
	return Vector2(sin(breath_t * 0.55) * k, sin(breath_t * 1.1) * k * 0.6)

## Where the eye sits off the scope's axis, in lens radii, for the scope shadow: the gun's sway from looking around, a
## step bobbing the head, and the kick of a shot.
func scope_eye() -> Vector2:
	var spd := minf(1.0, Vector2(vel.x, vel.z).length() / 4.0)
	var kick := maxf(0.0, 1.0 - (G.t - last_shot) * 5.0)
	var o := Vector2(-swx * 4.0 + sin(bob) * 0.1 * spd, -swy * 4.0 + (0.5 - 0.5 * cos(2.0 * bob)) * 0.14 * spd + kick * 0.18)
	return o.limit_length(0.35)

## Weapon pose: hip / aimed position, bob, sprint carry and knife swing; recoil, lag, landing, the raise and the
## magazine change come from VmMotion.
const ADS_SWAY := 0.15
## Sprint carry per weapon, at a full sprint: [position offset m, rotation rad (pitch, yaw, roll)]. Long guns drop to
## a low ready with the muzzle down and turned in across the chest, canted onto their side; the pistol tucks low and in
## by the chest, muzzle down; the knife rides low in a loose fist.
const SPRINT_POSE := {
	"rifle": [Vector3(-0.03, -0.1, 0.02), Vector3(-0.5, 0.5, 0.5)],
	"dmr": [Vector3(-0.03, -0.1, 0.02), Vector3(-0.5, 0.5, 0.5)],
	"pistol": [Vector3(-0.06, -0.05, 0.04), Vector3(-0.45, 0.35, 0.3)],
	"knife": [Vector3(-0.02, -0.06, 0.04), Vector3(-0.3, 0.2, 0.15)],
}
func _viewmodel(dt: float, wd: Dictionary) -> void:
	var g: Node3D = vms[w]
	var a := ads * ads * (3.0 - 2.0 * ads)   # the gun eases off the hip and settles onto the sights
	var ad: Vector3 = g.get_meta("ads")
	for r in Viewmodel.parts(g, "rear"): r.visible = a < 0.72
	var rt: float = wd.get("rt", 1.0)
	var ru := clampf(1.0 - reload_t / rt, 0.0, 1.0) if reload_t > 0 else -1.0
	var dry: bool = wd.has("mag") and ammo[w] == 0
	var rl := VmMotion.cant(ru)
	var seat := VmMotion.seat(ru, dry)
	var v2 := vel.rotated(Vector3.UP, -yaw)
	motion.step(dt, Vector2(swx, swy), Vector3(v2.x, 0, v2.z), land if land > land_was else 0.0, beam_on)
	land_was = land
	trig_k = move_toward(trig_k, 1.0 if (_lmb or (G.controls and G.controls.fire)) and not sprinting else 0.0, dt * 14.0)
	motion.parts(g, wd.id, ru, dry, trig_k)
	var spd := Vector2(vel.x, vel.z).length()
	var bk := minf(1.0, spd / 4.0)
	# the gun swings with the stride: across and back once per two steps, down as each foot lands (as the head)
	var bobx := sin(bob) * lerpf(0.009, 0.02, sp_e) * (1.0 - a) * bk
	var boby := (0.5 - 0.5 * cos(2.0 * bob)) * lerpf(0.008, 0.016, sp_e) * (1.0 - a) * bk
	var sp: Array = SPRINT_POSE.get(wd.id, SPRINT_POSE.rifle)
	var spp: Vector3 = sp[0] * sp_e
	var spr: Vector3 = sp[1] * sp_e
	# at a run the hands rock the gun about its grip in step with the feet; at a walk just enough to give it weight
	var rock := sin(bob) * bk * lerpf(0.16 * (1.0 - a), 1.0, sp_e)
	var e := VmMotion.ease01(a)
	var arc := sin(e * PI)                 # up to the eye in a shallow arc, rolling level, not along a ruler
	var swk := 1.0 - a * (1.0 - ADS_SWAY)
	var lk := motion.look.x * swk
	var ks := _knife_swing(dt) if wd.get("melee", false) else []
	g.position = Vector3(lerpf(0.2, ad.x, e) + bobx + lk.y - rl * 0.05,
		lerpf(-0.2, ad.y, e) - boby + lk.x + rl * 0.045 + seat * 0.014 - arc * 0.012,
		lerpf(-0.42, ad.z, e) + rl * 0.03) + spp + motion.pos(a)
	g.rotation = Vector3(rl * 0.34 + lk.x * 2.0 + seat * 0.05 + absf(rock) * 0.05,
		lk.y * 2.0 + rl * 0.2 + rock * 0.07,
		-rl * 0.42 + lk.y * 1.5 + arc * 0.07 + rock * 0.1) + spr + motion.rot(a)
	if ks.size() == 0 and wd.get("melee", false) and motion.throw_t < 0.3:   # no left hand in view to throw with: the arm dips
		g.position.y -= sin(motion.throw_t / 0.3 * PI) * 0.1
	if ks.size() > 0:
		# the arm turns about the elbow, then the hand about the grip (the model's origin)
		var eb := Basis.from_euler(ks[1])
		g.transform = Transform3D(g.basis, g.position + ks[0]) * Transform3D(eb, KNIFE_ELBOW - eb * KNIFE_ELBOW) \
			* Transform3D(Basis.from_euler(ks[2]), Vector3.ZERO)
	vm_root.visible = veh == null and not dead and not ((wd.id == "dmr" or wd.id == "designator") and a > 0.85)

## Knife attacks, in turn: a forehand slash from high right down across to the left, a backhand slash back the other
## way, then a straight jab. The whole arm swings from the elbow (KNIFE_ELBOW, where the sleeve leaves the screen, so
## the forearm stays planted off the bottom edge) while the wrist turns the blade into the cut. Each move is a set of
## keys [time s, hand offset, elbow rotation, wrist rotation] from the ready stance (KNIFE_POSE), eased through with a
## Catmull-Rom curve so the hand never stops dead or snaps: a short cock back, a fast cut, a follow-through that
## carries past the target and slows, then an easy return. The cut crosses the centre about 0.15 s in, and every move
## is back in the stance exactly when the next may start (KNIFE_SWING_T, the knife's fire_cd).
const KNIFE_SWING_T := 0.55
const KNIFE_ELBOW := Vector3(0.19, -0.28, 0.35)
const KNIFE_MOVES := [
	[   # forehand slash
		[0.0, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO],
		[0.08, Vector3(0.03, 0.04, 0.03), Vector3(0.15, -0.15, -0.2), Vector3(0.1, -0.1, -0.25)],
		[0.15, Vector3(-0.04, 0.03, -0.06), Vector3(0.02, 0.15, 0.1), Vector3(-0.15, 0.1, 0.25)],
		[0.24, Vector3(-0.14, 0.0, -0.06), Vector3(-0.05, 0.3, 0.3), Vector3(-0.25, 0.15, 0.45)],
		[0.34, Vector3(-0.13, -0.01, -0.05), Vector3(-0.05, 0.27, 0.27), Vector3(-0.22, 0.13, 0.4)],
		[0.55, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO],
	],
	[   # backhand slash
		[0.0, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO],
		[0.08, Vector3(-0.02, 0.04, 0.03), Vector3(0.1, 0.35, 0.2), Vector3(0.05, 0.15, 0.35)],
		[0.15, Vector3(0.0, 0.02, -0.05), Vector3(0.05, 0.0, -0.05), Vector3(-0.15, -0.05, -0.1)],
		[0.24, Vector3(0.03, -0.01, -0.03), Vector3(-0.1, -0.3, -0.3), Vector3(-0.25, -0.15, -0.3)],
		[0.34, Vector3(0.02, -0.02, -0.02), Vector3(-0.09, -0.27, -0.27), Vector3(-0.22, -0.13, -0.27)],
		[0.55, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO],
	],
	[   # jab
		[0.0, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO],
		[0.08, Vector3(0.0, -0.02, 0.05), Vector3(0.12, 0.0, 0.0), Vector3(0.1, 0.0, 0.0)],
		[0.15, Vector3(-0.05, 0.1, -0.1), Vector3(-0.36, 0.2, 0.1), Vector3(-0.38, 0.1, 0.1)],
		[0.22, Vector3(-0.05, 0.1, -0.11), Vector3(-0.38, 0.21, 0.1), Vector3(-0.4, 0.1, 0.1)],
		[0.34, Vector3(-0.02, 0.05, -0.05), Vector3(-0.18, 0.1, 0.05), Vector3(-0.19, 0.05, 0.05)],
		[0.55, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO],
	],
]

## Advances the current knife attack and returns its [hand offset, elbow rotation, wrist rotation], or [] at rest.
func _knife_swing(dt: float) -> Array:
	if swing_t < 0: return []
	var keys: Array = KNIFE_MOVES[(swing_n - 1) % KNIFE_MOVES.size()]
	var t := swing_t
	swing_t += dt
	if swing_t >= KNIFE_SWING_T: swing_t = -1.0
	var i := 0
	while i < keys.size() - 2 and t > keys[i + 1][0]: i += 1
	var k1: Array = keys[i]; var k2: Array = keys[i + 1]
	var k0: Array = keys[maxi(i - 1, 0)]; var k3: Array = keys[mini(i + 2, keys.size() - 1)]
	var h: float = k2[0] - k1[0]
	var u := clampf((t - k1[0]) / h, 0.0, 1.0)
	var u2 := u * u; var u3 := u2 * u
	var out := []
	for c in [1, 2, 3]:
		# Catmull-Rom with tangents scaled for the uneven key spacing; the first and last keys get zero tangents so
		# the move eases out of and back into the stance
		var m1: Vector3 = Vector3.ZERO if i == 0 else (k2[c] - k0[c]) / (k2[0] - k0[0]) * h
		var m2: Vector3 = Vector3.ZERO if i + 1 == keys.size() - 1 else (k3[c] - k1[c]) / (k3[0] - k1[0]) * h
		out.append(k1[c] * (2 * u3 - 3 * u2 + 1) + m1 * (u3 - 2 * u2 + u) + k2[c] * (-2 * u3 + 3 * u2) + m2 * (u3 - u2))
	return out

# ---------------------------------------------------------------- weapons
func _weapons(dt: float) -> void:
	for i in WEAPONS.size():
		if hit(WEAPONS[i].key): select(i)
	if hit(KEY_LEFT): select((w + WEAPONS.size() - 1) % WEAPONS.size())
	if hit(KEY_RIGHT): select((w + 1) % WEAPONS.size())
	var wd := wdef()
	var c := G.controls
	var want_ads := (_rmb or (c != null and c.aim)) and not sprinting
	ads = move_toward(ads, 1.0 if want_ads else 0.0, dt * 6.0)
	var trig := _lmb or (c != null and c.fire)
	if c != null and c.fire_pressed: _lmb_pressed = true
	fire_cd -= dt
	muzzle_light.light_energy = maxf(0.0, muzzle_light.light_energy - dt * 60.0)
	muzzle_flash.tick(dt)
	beam_on = false
	_grenades(dt)
	_designator(dt, trig and wd.id == "designator" and swap_t <= 0)
	_rad(dt, wd.id == "rad" and veh == null and not dead)
	if hit(KEY_G) and frags > 0 and veh == null:
		frags -= 1; _throw("frag")
	if hit(KEY_B) and flashes > 0 and veh == null:
		flashes -= 1; _throw("flash")
	if wd.get("tool", false):
		beam_on = trig and swap_t <= 0 and wd.id == "emitter"
		_dew(dt)
		return
	_dew(dt)
	if wd.get("melee", false):
		if (_lmb_pressed or (trig and fire_cd <= 0)) and fire_cd <= 0:
			fire_cd = KNIFE_SWING_T; swing_t = 0.0; swing_n += 1
			_melee()
		return
	if reload_t > 0:
		var r0: float = 1.0 - reload_t / wd.rt
		reload_t -= dt
		var r1: float = 1.0 - reload_t / wd.rt
		# the sounds go with the hands
		if r0 < VmMotion.R_SEAT and r1 >= VmMotion.R_SEAT: G.sfx("magin", Vector3.INF, -6)
		if ammo[w] == 0 and r0 < VmMotion.R_BOLT and r1 >= VmMotion.R_BOLT: G.sfx("slide", Vector3.INF, -8)
		if reload_t <= 0:
			var need: int = wd.mag - ammo[w]
			var take: int = mini(need, reserve[w])
			ammo[w] += take; reserve[w] -= take
		return
	if hit(KEY_R) and ammo[w] < wd.mag and reserve[w] > 0:
		reload_t = wd.rt
		G.sfx("magout" if wd.id != "pistol" else "pmagout", Vector3.INF, -6)
		return
	var want: bool = trig and (wd.auto or _lmb_pressed or not _lmb)
	if want and fire_cd <= 0 and swap_t <= 0 and not sprinting:
		if ammo[w] <= 0:
			if reserve[w] > 0: reload_t = wd.rt; G.sfx("magout" if wd.id != "pistol" else "pmagout", Vector3.INF, -6)
			fire_cd = 0.25
			return
		if not wd.auto and not _lmb_pressed and _lmb: return
		_fire(wd)

func _fire(wd: Dictionary) -> void:
	fire_cd = 60.0 / wd.rpm
	last_shot = G.t
	ammo[w] -= 1
	shot_n += 1
	motion.kick(wd.id, ads)
	G.stats.shots = G.stats.get("shots", 0) + 1
	var rp: float = RECOIL_PAT[shot_n % RECOIL_PAT.size()]
	rec_p += wd.rec[0] * (1.0 - ads * 0.4)
	rec_y += wd.rec[1] * rp
	pitch += wd.rec[0] * 0.35
	shake = maxf(shake, 0.15)
	muzzle_light.light_energy = 6.0
	# at the muzzle of the gun model, as MUZZLE in 04_chars.js (z along the barrel, flash size)
	var mz: Array = {"carbine": [-0.57, 1.0], "dmr": [-0.96, 0.55], "pistol": [-0.21, 0.7]}.get(wd.id, [-0.57, 1.0])
	if muzzle_flash.get_parent() != vms[w]: muzzle_flash.reparent(vms[w], false)
	muzzle_flash.position = Vector3(0, 0.004, mz[0])
	muzzle_flash.rotation = Vector3.ZERO
	muzzle_flash.fire(mz[1] * 1.8)
	G.sfx(wd.snd + str(1 + randi() % 3), Vector3.INF, -3.0, randf_range(0.96, 1.04))
	var spread: float = lerpf(wd.hip, wd.spread, ads) + Vector2(vel.x, vel.z).length() * 0.002
	var from := cam.global_position
	var dir := (-cam.global_basis.z + cam.global_basis.x * randf_range(-spread, spread) + cam.global_basis.y * randf_range(-spread, spread)).normalized()
	var res := shoot_ray(from, dir, 1200.0)
	if G.mission and res.point.distance_to(from) > 4.0: G.mission.tracer(from + dir * 2.5 + cam.global_basis.x * 0.12 - cam.global_basis.y * 0.08, res.point, Color(1.0, 0.75, 0.4))
	if res.has("char"):
		var ch: Char = res.char
		var dmg: float = wd.dmg * (2.2 if res.part == "head" else (0.7 if res.part == "legs" else 1.0))
		G.stats.hits = G.stats.get("hits", 0) + 1
		if G.hud: G.hud.hit_head = res.part == "head"
		if G.mission: G.mission.damage_char(ch, dmg, dir, "player")
	elif res.has("ground") and G.mission:
		G.mission.impact_fx(res.point, res.normal, Color.WHITE, "hull" if res.get("hull", false) else "ground")

## Ray from the eye: occupants/team bodies, the wreck hull (sphere-ish), the terrain. Returns {point, char?, part?, ground?}.
func shoot_ray(from: Vector3, dir: Vector3, max_d: float) -> Dictionary:
	var best_t := max_d
	var out := {"point": from + dir * max_d}
	for a in G.aliens:
		var h: Array = a.ray_hit(from, dir, best_t)
		if h.size() > 0 and h[0] < best_t: best_t = h[0]; out = {"point": from + dir * h[0], "char": a, "part": h[1]}
	# the hull, or the chamber's walls from inside it, before the terrain (the ground lies under the chamber floor)
	var wreck_t := INF
	if G.wreck.has("pos") and not out.has("char"):
		wreck_t = G.wreck_ray(from, dir, best_t)
		if wreck_t < best_t: best_t = wreck_t
	# terrain march
	var step := 1.5
	var t := 0.5
	while t < best_t:
		var p := from + dir * t
		if Core.height_at(p.x, p.z) > p.y:
			var lo := t - step
			var hi := t
			for k in 8:
				var mid := (lo + hi) * 0.5
				var pm := from + dir * mid
				if Core.height_at(pm.x, pm.z) > pm.y: hi = mid
				else: lo = mid
			var pp := from + dir * hi
			return {"point": pp, "ground": true, "normal": Core.normal_at(pp.x, pp.z)}
		t += step
		step = minf(step * 1.04, 6.0)
	if wreck_t < INF and wreck_t <= best_t:
		var pp := from + dir * wreck_t
		var wp: Vector3 = G.wreck.pos
		return {"point": pp, "ground": true, "normal": (pp - wp).normalized(), "hull": true}
	return out

func _melee() -> void:
	G.sfx("cas1", Vector3.INF, -12, 0.6)
	var from := cam.global_position
	var dir := -cam.global_basis.z
	for a in G.aliens:
		var h: Array = a.ray_hit(from, dir, 2.2)
		if h.size() > 0 and G.mission:
			G.mission.damage_char(a, 55.0, dir, "player")
			return

## Draws the beam once the camera and the gun are placed for this frame, so it leaves the barrel exactly (drawn from
## _dew it started where the muzzle was a frame earlier, and trailed off the gun while turning). When it bites it ends
## on the craft's skin, not at its centre inside it.
func _beam_draw() -> void:
	if not beam_on or _beam_dt <= 0.0: return
	var glow := Viewmodel.part(vms[4], "glow") as MeshInstance3D
	var from := cam.global_position
	var o: Vector3 = glow.global_position if glow else from - cam.global_basis.z
	var e: Vector3 = from - cam.global_basis.z * 900.0
	var n := Vector3.ZERO
	# a reptilian craft that has blinked out is still held by the lock for a moment: nothing there to strike
	var on_hull: bool = _beam_hit and G.craft.visible
	if on_hull:
		# on the skin where the crosshair is, or the skin nearest it (the lock cone is wider than the hull); the old
		# sphere guess, 0.75 R short of the centre, left the strike floating in the air beside a flat saucer
		var c = G.craft
		var sk: Dictionary = c.skin_hit(from, -cam.global_basis.z)
		if sk.is_empty(): e = c.global_position - (c.global_position - o).normalized() * c.R * 0.75
		else: e = sk.p; n = sk.n
	beam.show_beam(o, e, on_hull, _beam_dt, from, n, G.craft.R if G.craft else 20.0)
	_beam_dt = 0.0

## The beam off without going through _dew (dead, or in a vehicle), with its power-down if it was firing.
func _beam_stop() -> void:
	if _beam_was and G.amb: G.amb.play("dew_off", 0.6)
	beam_on = false; _beam_was = false
	if beam: beam.hide_beam()

## DEW-7: lock cone, range, line of sight and grace as updateDowning() in 05_craft.js.
func _dew(dt: float) -> void:
	on_target = false
	var c = G.craft
	var fl: bool = c != null and c.state == "flying" and c.summon <= 0
	beam.tick_gun(dt, beam_on)
	if beam_on != _beam_was and G.amb:
		G.amb.play("dew_on" if beam_on else "dew_off", 0.9 if beam_on else 0.6)
	_beam_was = beam_on
	if not beam_on:
		beam.hide_beam()
		return
	var from := cam.global_position
	var dir := -cam.global_basis.z
	var d := 0.0
	var ang := 9.0
	var los := false
	if fl:
		var to: Vector3 = c.global_position - from
		d = to.length()
		ang = acos(clampf(to.dot(dir) / d, -1, 1))
		los = d < 4000 and Core.terrain_los(from, c.global_position)
	var soft: float = clampf(c.dis / 40.0, 0, 1) if c else 0.0
	var cone: float = DEW_CONE + soft * 0.06 + (c.R / maxf(d, 1.0) if c else 0.0)
	var hit_ := fl and los and d < 1700.0 and ang < cone
	if hit_: dew_grace = DEW_GRACE
	elif fl and los and dew_grace > 0 and ang < cone * 2.2:
		dew_grace -= dt; hit_ = true
	on_target = hit_
	if hit_: c.beam(dt * (3.0 if G.god else 1.0))
	_beam_hit = hit_; _beam_dt = dt
	shake = maxf(shake, 0.25)

# ---------------------------------------------------------------- grenades
func _throw(type: String) -> void:
	var d := -cam.global_basis.z
	var o := cam.global_position + d * 0.5
	var m := Mk.sphere(G.root3d, 0.05, Mk.mat(Color(0.23, 0.25, 0.19) if type == "frag" else Color(0.54, 0.55, 0.56), 0.6), o)
	grenades.append({"p": o, "v": d * 17.0 + vel + Vector3(0, 3.5, 0), "fuse": 3.4 if type == "frag" else 2.2, "type": type, "m": m})
	motion.throw()

func _grenades(dt: float) -> void:
	whiteout = maxf(0.0, whiteout - dt * 0.6)
	for i in range(grenades.size() - 1, -1, -1):
		var g: Dictionary = grenades[i]
		g.v.y -= 9.81 * dt
		g.p += g.v * dt
		var h := Core.height_at(g.p.x, g.p.z) + 0.05
		if g.p.y < h:
			g.p.y = h
			var n := Core.normal_at(g.p.x, g.p.z)
			var vn: float = g.v.dot(n)
			if vn < 0:
				g.v += n * (-1.4 * vn)
				g.v *= 0.55
		(g.m as Node3D).global_position = g.p
		g.fuse -= dt
		if g.fuse > 0: continue
		(g.m as Node3D).queue_free()
		grenades.remove_at(i)
		if g.type == "frag": _frag(g.p)
		else: _flashbang(g.p)

func _frag(p: Vector3) -> void:
	var M = G.mission
	if M: M.explosion(p, 0.7, false)
	var rect := Core.deform(p.x, p.z, 9.0, 0.5, 0.5)
	G.world.refresh_rect(rect, p, 4.0)
	for a in G.aliens:
		if a.dead or a.hidden or a.inside: continue
		var d: float = a.center().distance_to(p)
		if d < FRAG_R and M: M.damage_char(a, 170.0 * pow(1.0 - d / FRAG_R, 1.5), (a.center() - p).normalized(), "player")
	var dp := pos.distance_to(p)
	if dp < FRAG_R: hurt(110.0 * pow(1.0 - dp / FRAG_R, 1.5), "frag")

func _flashbang(p: Vector3) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color.WHITE; l.omni_range = 60; l.light_energy = 12
	G.root3d.add_child(l); l.global_position = p + Vector3(0, 1, 0)
	if G.mission:
		G.mission.fx.append({"kind": "flash", "node": l, "t": 0.0})
		G.mission.spark_burst(p, Color(1, 1, 1), 20)
	G.sfx("exp2", p, -4.0, 1.8, 600)
	for a in G.aliens:
		if not a.dead and not a.hidden and a.center().distance_to(p) < 16.0: a.stun = 7.0
	var d := p.distance_to(pos)
	if d < 25.0 and (p - cam.global_position).normalized().dot(-cam.global_basis.z) > 0.2:
		whiteout = maxf(whiteout, 1.2 * (1.0 - d / 25.0))
		shake = maxf(shake, 0.5 * (1.0 - d / 25.0))

# ---------------------------------------------------------------- LD-3 designator
## Hold the laser on the craft for 3 s and an off-map array strikes it: +55 disruption, 24 s cooldown (05_craft.js).
func _designator(dt: float, on: bool) -> void:
	des_cool = maxf(0.0, des_cool - dt)
	des_on_target = false
	var c = G.craft
	var fl: bool = c != null and c.state == "flying" and c.summon <= 0
	if on and des_cool <= 0 and strike_t < 0:
		var hit_ := false
		if fl:
			var from := cam.global_position
			var to: Vector3 = c.global_position - from
			var d := to.length()
			var ang := acos(clampf(to.dot(-cam.global_basis.z) / d, -1, 1))
			hit_ = d < 3600.0 and ang < 0.02 + float(c.S.R) / d and Core.terrain_los(from, c.global_position)
		des_on_target = hit_
		des = des + dt if hit_ else maxf(0.0, des - dt * 2.0)
		if des >= 3.0:
			des = 0.0; strike_t = 2.4; des_cool = 24.0
			G.radio("weapons", "Good paint. Off-map array firing — two seconds.")
	elif not on:
		des = maxf(0.0, des - dt)
	if strike_t >= 0:
		strike_t -= dt
		if strike_t < 0 and fl: _strike(c)

func _strike(c) -> void:
	var cp: Vector3 = c.global_position
	var top := cp + Vector3(randf_range(-300, 300), 2500, randf_range(-300, 300))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.6, 0.85, 1.0, 0.9)
	m.emission_enabled = true; m.emission = Color(0.5, 0.8, 1.0); m.emission_energy_multiplier = 8
	var cy := CylinderMesh.new(); cy.top_radius = 2.5; cy.bottom_radius = 2.5; cy.height = 1.0; cy.radial_segments = 10
	var bolt := Mk.inst(G.root3d, cy, m, (top + cp) * 0.5)
	bolt.look_at(cp, Vector3.RIGHT)
	bolt.rotate_object_local(Vector3.RIGHT, -PI / 2)
	bolt.scale = Vector3(1, top.distance_to(cp), 1)
	var tw := bolt.create_tween()
	tw.tween_property(m, "albedo_color:a", 0.0, 0.6)
	tw.tween_callback(bolt.queue_free)
	if G.mission:
		var l := OmniLight3D.new(); l.light_color = Color(0.5, 0.78, 1.0); l.omni_range = 900; l.light_energy = 12
		G.root3d.add_child(l); l.global_position = cp
		G.mission.fx.append({"kind": "flash", "node": l, "t": 0.0})
		G.mission.spark_burst(cp, Color(0.6, 0.8, 1.0), 80)
	var d := cp.distance_to(pos)
	get_tree().create_timer(d / 343.0).timeout.connect(func(): G.sfx("exp1", cp, 8.0, 0.7, 6000))
	shake = maxf(shake, clampf(3.0 / (1.0 + d / 400.0), 0.2, 1.5))
	c.dis = minf(100.0, c.dis + 55.0)
	c.beam_t = 1.5
	if c.dis >= 100.0: c.disable()

# ---------------------------------------------------------------- RAD-7 survey meter
## Dose rate read by the probe (strongest where it points) and a tracker that finds the hottest untagged source out to
## RAD_RANGE, as updateRad() in 06_game.js.
func _rad(dt: float, on: bool) -> void:
	radm.on = on
	if not on: return
	var fw := -cam.global_basis.z
	var cp := cam.global_position
	var fy := atan2(-fw.x, -fw.z)
	var total := 0.09 + randf() * 0.03
	var ts := 0.0
	radm.tgt = false
	var srcs := []
	var M = G.mission
	if M and M.item and is_instance_valid(M.item): srcs.append([M.item.global_position, 6.0 if M.tagged else 95.0, 5.0, not M.tagged])
	if G.wreck.has("pos"): srcs.append([G.wreck.pos, 14.0, 30.0, false])
	if G.craft and G.craft.state != "wrecked" and G.craft.summon <= 0: srcs.append([G.craft.global_position, 40.0, 120.0, false])
	for sv in srcs:
		var to: Vector3 = sv[0] - cp
		var d := to.length()
		if d > RAD_RANGE: continue
		var dot := to.dot(fw) / maxf(d, 0.001)
		var gain := 0.18 + 0.82 * pow(maxf(0.0, dot), 3.0)
		var sx: float = sv[1] / (1.0 + pow(d / sv[2], 2.0)) * gain
		total += sx
		if sv[3]:
			total += sv[1] * 0.06 / (1.0 + pow(d / RAD_FAR, 2.0)) * gain
			var s2: float = sv[1] / (1.0 + pow(d / RAD_FAR, 2.0))
			if s2 > ts:
				ts = s2; radm.tgt = true; radm.td = d
				radm.tdir = Core.ang_diff(atan2(-to.x, -to.z), fy)
	radm.n = 1 if M and M.item and not M.tagged else 0
	radm.v = lerpf(radm.v, total * (1.0 + randf_range(-0.08, 0.08)), 1.0 - exp(-dt * 7.0))
	radm.click -= dt
	var rate := clampf(1.5 + radm.v * 1.4, 1.5, 70.0)
	if radm.click <= 0:
		radm.click = -log(randf() + 1e-6) / rate
		_tick_click()
	var k := clampf(log(1.0 + radm.v) / log(10.0) / 2.0, 0.0, 1.0)
	radm.k = k
	var g: Node3D = vms[6]
	var needle := Viewmodel.part(g, "needle")
	if needle: needle.rotation.y = 1.0 - k * 2.0 + randf_range(-0.04, 0.04) * (0.3 + k)
	var lamp := Viewmodel.part(g, "lamp") as MeshInstance3D
	if lamp and lamp.material_override:
		var lm := lamp.material_override as BaseMaterial3D
		lm.emission_enabled = true; lm.emission = Color(1.0, 0.19, 0.06)
		lm.emission_energy_multiplier = 0.0 if radm.click > 0 and randf() < 0.5 else k * 6.0
	if radm.tgt:
		var want: float = radm.tdir + sin(G.t * 0.7) * RAD_WANDER * radm.td / 100.0
		radm.dir = Core.ang_diff(radm.dir + Core.ang_diff(want, radm.dir) * (1.0 - exp(-dt * 5.0)) if radm.show > 0.05 else want, 0.0)
	radm.show = lerpf(radm.show, 1.0 if radm.tgt else 0.0, 1.0 - exp(-dt * 4.0))

func _tick_click() -> void:
	if _click == null:
		_click = AudioStreamPlayer.new()
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_8_BITS; wav.mix_rate = 22050
		var b := PackedByteArray(); b.resize(120)
		for i in 120: b[i] = int(clampf(randf_range(-1, 1) * exp(-i / 18.0) * 110.0, -127, 127)) & 0xff
		wav.data = b
		_click.stream = wav; _click.volume_db = -8
		add_child(_click)
	_click.pitch_scale = randf_range(0.9, 1.15)
	_click.play()

func hurt(dmg: float, _src: String = "", from := Vector3.INF) -> void:
	if dead or G.god: return
	if G.hud and from != Vector3.INF: G.hud.hurt_from(from, dmg)
	hp -= dmg
	last_hurt = G.t
	hurt_flash = minf(1.0, hurt_flash + dmg / 30.0)
	shake = maxf(shake, 0.4)
	if hp <= 0:
		hp = 0; dead = true; dead_t = 0.0
		if G.mission: G.mission.on_player_dead()

# ---------------------------------------------------------------- shellshock
## shakeAt(): a knock that falls off with the square of the distance (60 m = half strength).
func shake_at(p: Vector3, power: float) -> void:
	var d := p.distance_to(pos)
	shake = minf(2.5, shake + power / (1.0 + pow(d / 60.0, 2.0)))

## concussion(): ears ring and the world goes muffled and soft, strongest at once, gone in about 7 s.
## It comes on over a third of a second rather than in one frame, so the boom's first crack is heard before the world
## goes muffled; while it lasts the heart pounds (heartbeat clip, faster the harder the hit), the view sways and the
## screen pulses darker with each beat (overlay `beat`).
func concussion(s: float) -> void:
	_ear_goal = maxf(_ear_goal, clampf(s, 0.0, 1.0))

var _ear_goal := 0.0
var _beat_t := 0.0
var beat := 0.0   # 1 on a heartbeat, decaying; the overlay darkens and the view dips with it
func _ears(dt: float) -> void:
	_ear_goal = maxf(0.0, _ear_goal - dt * 0.14)
	ear = minf(_ear_goal, ear + dt * 3.0) if ear < _ear_goal else maxf(0.0, ear - dt * 0.14)
	beat = maxf(0.0, beat - dt * 3.5)
	if ear > 0.18:
		_beat_t -= dt
		if _beat_t <= 0.0:
			_beat_t = lerpf(1.05, 0.62, clampf(ear, 0.0, 1.0))
			beat = 1.0
			if G.amb: G.amb.play("heartbeat", clampf(ear * 1.1, 0.2, 1.0))
	else: _beat_t = 0.0
	if _lp == null:
		_lp = AudioEffectLowPassFilter.new()
		AudioServer.add_bus_effect(0, _lp)
	var idx := -1
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) == _lp: idx = i
	if idx >= 0:
		var on := ear > 0.02
		if AudioServer.is_bus_effect_enabled(0, idx) != on: AudioServer.set_bus_effect_enabled(0, idx, on)
		if on: _lp.cutoff_hz = lerpf(20000.0, 280.0, clampf(ear * 1.3, 0.0, 1.0))
	if ear > 0.01:
		if _ring == null:
			_ring = AudioStreamPlayer.new()
			_ring.stream = _ring_tone()
			add_child(_ring)
		if not _ring.playing: _ring.play()
		_ring.volume_db = linear_to_db(ear * 0.12 * float(G.settings.get("vol", 0.8)))
	elif _ring and _ring.playing:
		_ring.stop()

func _exit_tree() -> void:
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) == _lp: AudioServer.set_bus_effect_enabled(0, i, false)

## A one-second loop of the 5.2 kHz tinnitus whine (AU.ring in the JS), with a slow wobble so it isn't a test tone.
static func _ring_tone() -> AudioStreamWAV:
	var rate := 44100
	var b := PackedByteArray(); b.resize(rate * 2)
	for i in rate:
		var t := float(i) / rate
		var v := sin(TAU * 5200.0 * t) * (0.8 + 0.2 * sin(TAU * 3.0 * t)) + sin(TAU * 5207.0 * t) * 0.15
		b.encode_s16(i * 2, int(clampf(v * 0.45, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = rate; w.data = b
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD; w.loop_begin = 0; w.loop_end = rate
	return w
