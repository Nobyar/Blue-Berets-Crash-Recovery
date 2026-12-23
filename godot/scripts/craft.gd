extends Node3D
## The craft: four species' hulls, the summoning, flight over the working area, DEW-7 disruption, per-species evasion
## (EV_* in 05_craft.js), the fall steered into FALL_BAND, the first impact (which arms the combat rule) and the wreck.

const SUMMON_T := 15.0
const SPOT_FRAC := 0.55
const SKY_R := 260.0
const SKIN_RELIEF := 1.0   # strength of the hull plates' relief
const DETAIL_M := 1.4      # metres one tile of the close-up scratches covers
const HALO := 0.30         # brightness of the reptilian's heat haze
const FALL_BAND := [380.0, 950.0]
const FALL_CLEAR := 1.6   # the fall is steered at least this many hull radii, plus FALL_CLEAR_M, off any building
const FALL_CLEAR_M := 25.0
const EV := {
	"grey": {"heat": 2.2, "turn": [0.7, 1.6], "dist": [180, 520], "speed": 900.0, "shed": 7.0},
	"insectoid": {"heat": 1.4, "turn": [0.6, 1.4], "dist": [200, 480], "speed": 200.0, "shed": 7.0},
	"reptilian": {"heat": 2.6, "turn": [1.2, 2.6], "dist": [220, 520], "speed": 0.0, "gone": [0.9, 1.6], "shed": 7.0},
	"nordic": {"heat": 2.0, "turn": [1.0, 2.0], "dist": [300, 600], "speed": 125.0, "shed": 15.0},
}

var species := "grey"
var S: Dictionary
var R := 21.0
var state := "flying"   # flying | falling | wrecked
var summon := SUMMON_T
var dis := 0.0           # disruption 0..100
var heat := 0.0
var beam_t := 0.0
var crashed := false
var hit_once := false
var scar_path: Array[Vector3] = []   # ground contacts while sliding to a stop (c.path in 05a_wreck.js)
var in_dir := Vector3.ZERO
var slide_acc := 0.0   # metres slid since the last dust burst
var scar_len := 0.0
var fires: BrushFires    # the brush fires and smoke plumes left along the furrow (brush_fires.gd)
var moves := 0
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var ang_vel := Vector3.ZERO
var tgt := Vector3.ZERO
var wander_t := 0.0
var gone_t := 0.0
var fall_t := 0.0
var fall_goal := Vector3.ZERO
var settle_t := 0.0
var dry := false   # run.sh -- --landing: stop at the slide's end, without the scar, wreck or mission
var light_k := 1.0
var spin := 0.0
var lights: Array = []   # [material, i0, pulse, o0] for each material the JS flickers (named "L|i0|pulse|o0")
var skins: Array[BaseMaterial3D] = []
var halos: Array = []         # the reptilian's glow shells
var _has_skin := true
var hull_meshes: Array = []   # the craft model's meshes, for seating the wreck and finding the hatch   # hull and fitting materials, darkened when it wrecks
var glow: OmniLight3D
var hull: Node3D
var drones: Array = []
var escorts: EscortWrecks   # the insectoid's escorts once they go down with it (escorts.gd)
var hatch_p := Vector3.ZERO
var hatch_stand_p := Vector3.ZERO   # where the player stands to work the hatch (hatch_stand)
var hatch_n := Vector3.ZERO
var hatch_sn := Vector3.ZERO   # the skin's own normal at the hatch (hatch_n is its level part): the hatch model sits on it
var hatch_how := ""   # how the hatch spot was found: fit (whole door on skin), loose (skin at its centre), edge (fallback)
var wreck_tm: TriangleMesh     # the wreck's skin as found by the hatch search, for bending the hatch model onto it
var mask: HullMask             # where no body can stand round the wreck (hull_mask.gd), built from wreck_tm at settle
var _mask_staged := false
var smoke: CPUParticles3D
var fire: CPUParticles3D
var trail: CPUParticles3D
var t := 0.0

func setup(sp: String) -> void:
	species = sp
	S = Core.SPECIES[sp]
	R = S.R * Core.CRAFT_SCALE
	_build()
	var F: Vector3 = Core.LM.fob
	var a := randf() * TAU
	var sx := lerpf(F.x, Core.AREA.x, SPOT_FRAC)
	var sz := lerpf(F.z, Core.AREA.z, SPOT_FRAC)
	pos = Vector3(sx + cos(a) * 60, 0, sz + sin(a) * 60)
	pos.y = Core.height_at(pos.x, pos.z) + randf_range(S.alt[0], S.alt[1]) + 80
	tgt = pos
	position = pos
	visible = false

# ---------------------------------------------------------------- models
func _build() -> void:
	hull = Node3D.new()
	add_child(hull)
	var lc: Color = S.light
	# the browser game's own craft (buildCraftModel + craftDetail), baked by tools/bake_craft.mjs at model scale
	var mdl := Core.scene("res://models/craft_%s.glb" % species)
	mdl.scale = Vector3.ONE * Core.CRAFT_SCALE
	hull.add_child(mdl)
	_take_lights(mdl)
	ChamberKit.fetch(species)   # the room inside, wanted once the hatch is blown
	for mi in mdl.find_children("*", "MeshInstance3D", true, false):
		if not mi in halos: hull_meshes.append(mi)
	if species == "insectoid":
		for d in 5:
			var dn := Node3D.new(); add_child(dn)
			var dm := Core.scene("res://models/craft_drone.glb")
			dm.scale = Vector3.ONE * 0.55
			dn.add_child(dm)
			_has_skin = false; _take_lights(dm); _has_skin = true   # the drones' models carry no UVs worth using
			drones.append(dn)
	glow = OmniLight3D.new()
	glow.light_color = lc
	glow.omni_range = R * 7.0
	glow.light_energy = 3.0
	glow.position = Vector3(0, -R * 0.2, 0)
	add_child(glow)
	for mi in find_children("*", "MeshInstance3D", true, false):
		if not mi in halos: (mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

## Give this craft its own copies of the imported materials (so flicker and wreck damage don't leak into the next
## mission's craft) and sort them: flickering lights, additive glow shells, hull skin.
func _take_lights(root: Node) -> void:
	var seen := {}
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		m3.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for i in m3.mesh.get_surface_count():
			var src := m3.mesh.surface_get_material(i) as BaseMaterial3D
			if src == null: continue
			if String(src.resource_name).begins_with("halo"):
				_take_halo(m3, src)
				break
			if not seen.has(src):
				var m := src.duplicate() as BaseMaterial3D
				var nm := String(src.resource_name)
				_skin(m, nm)
				if nm.begins_with("L|"):
					var f := nm.split("|")
					lights.append([m, float(f[1]), f[2] == "1", float(f[3])])
					if nm.ends_with("|skin"): skins.append(m)   # the reptilian / nordic hull itself glows faintly
				else:
					skins.append(m)
					if species == "insectoid" and nm == "hull":
						# the JS chitin is wet and iridescent with a strong green sheen (sheenColor 0x40ff90), which Godot's
						# material has no slot for: a green rim and a greener base colour read the same (no glow, so it goes dark at night)
						m.rim_enabled = true; m.rim = 0.8; m.rim_tint = 0.0
						m.albedo_color = m.albedo_color.lerp(Color(0.2, 0.75, 0.42), 0.28)
				seen[src] = m
			m3.set_surface_override_material(i, seen[src])

## The reptilian's heat haze: shells round the hull that are brightest against it and fade out to nothing at their own
## edge (they used to be flat see-through capsules with a hard outline). Not part of the skin, so not in hull_meshes.
func _take_halo(m3: MeshInstance3D, src: BaseMaterial3D) -> void:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/craft_halo.gdshader")
	m.set_shader_parameter("tint", src.albedo_color)
	m3.set_surface_override_material(0, m)
	m3.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halos.append(m3)

## The hull's own skin (tools/gen_hulls.py): plates, scales or inlay on the model's UVs, and over everything a fine tile
## of scratches, pits or pores laid on in the hull's own space, DETAIL_M across, that shows when you stand next to it.
func _skin(m: BaseMaterial3D, nm: String) -> void:
	var main := nm == "hull" or nm.ends_with("|skin")
	if main and _has_skin:
		m.albedo_texture = load("res://textures/hull_%s.png" % species)
		m.normal_enabled = true
		m.normal_texture = load("res://textures/hull_%s_n.png" % species)
		m.normal_scale = SKIN_RELIEF
		m.roughness_texture = m.albedo_texture
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_ALPHA
		m.roughness = 0.95
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if species == "nordic":   # its UVs are a plan view, stretched down the sides of the wing
			m.uv1_triplanar = true; m.uv1_triplanar_sharpness = 4.0; m.uv1_scale = Vector3.ONE / 4.6
	if not (main or nm == "hull_fit"): return
	var k := "chitin" if species == "insectoid" else "metal"
	m.normal_enabled = true
	m.detail_enabled = true
	m.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	m.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	m.detail_albedo = load("res://textures/hulldet_%s.png" % k)
	m.detail_normal = load("res://textures/hulldet_%s_n.png" % k)
	if main and _has_skin and species != "nordic": return   # tools/craft_prep.py gave these a second set of UVs: a third of the cost
	m.uv2_triplanar = true
	m.uv2_scale = Vector3.ONE * Core.CRAFT_SCALE / DETAIL_M

## Light levels as the JS sets them each frame: i0 x k, a slow breathing pulse on the grey's belly light, opacity for glow shells.
func _set_lights(k: float) -> void:
	var pulse := 0.5 + 0.5 * sin(t * 1.3)
	for L in lights:
		var m: BaseMaterial3D = L[0]
		m.emission_energy_multiplier = L[1] * k * ((0.12 + 0.88 * pulse * pulse) if L[2] else 1.0)
	for h: MeshInstance3D in halos:
		h.visible = k > 0.01 and state != "wrecked"
		(h.get_surface_override_material(0) as ShaderMaterial).set_shader_parameter("level", HALO * k * (0.8 + 0.2 * sin(t * 1.3)))

# ---------------------------------------------------------------- flight
func _sky_spot(from_player: Vector3, ev: Dictionary) -> Vector3:
	# a new bearing and range as seen from the player, kept on the leash round the working area
	var cur := Core.yaw_to(pos.x - from_player.x, pos.z - from_player.z)
	for i in 20:
		var turn := randf_range(ev.turn[0], ev.turn[1]) * (1 if randf() < 0.5 else -1)
		var d := randf_range(ev.dist[0], ev.dist[1])
		var a := cur + turn
		var p := from_player + Core.fwd_of(a) * d
		if Vector2(p.x - Core.AREA.x, p.z - Core.AREA.z).length() < SKY_R or i == 19:
			p.y = Core.height_at(p.x, p.z) + randf_range(S.alt[0], S.alt[1])
			return p
	return tgt

func arrive() -> void:
	summon = 0.0
	visible = true
	position = pos
	if G.mission: G.mission.on_craft_arrived(self)

func beam(dt: float) -> void:
	if state != "flying" or summon > 0 or gone_t > 0: return
	dis = minf(100.0, dis + 8.2 * dt)
	heat += dt
	beam_t = 0.4
	if dis >= 100.0: disable()
	elif heat > EV[species].heat: _evade()

func _evade() -> void:
	var ev: Dictionary = EV[species]
	heat = 0.0
	moves += 1
	dis = maxf(0.0, dis - ev.shed)
	var pp: Vector3 = G.player.pos if G.player else Core.LM.fob
	tgt = _sky_spot(pp, ev)
	if species == "grey":
		_flash(); pos = tgt; _flash()
	elif species == "reptilian":
		gone_t = randf_range(ev.gone[0], ev.gone[1]); visible = false; _flash()
	if G.mission: G.mission.on_craft_moved(self)

func _flash() -> void:
	if G.mission: G.mission.spark_burst(pos, S.light, 30)

func _process(dt: float) -> void:
	t += dt
	if summon > 0:
		summon -= dt
		if summon <= 0: arrive()
		return
	beam_t = maxf(0.0, beam_t - dt)
	if beam_t <= 0: heat = maxf(0.0, heat - dt * 0.5)
	match state:
		"flying": _fly(dt)
		"falling": _fall(dt)
		"wrecked": _wrecked(dt)
	position = pos
	# lights: steady, stutter as systems fail
	var stut := 1.0
	if state == "flying" and dis > 20.0 and randf() < dis / 300.0: stut = randf() * 0.3
	if state == "wrecked": stut = light_k * (0.6 + 0.4 * sin(t * 7.0)) if randf() > 0.05 else 0.0
	_set_lights(stut)
	glow.light_energy = 3.0 * stut

func _fly(dt: float) -> void:
	if gone_t > 0:
		gone_t -= dt
		if gone_t <= 0: pos = tgt; visible = true; _flash()
		return
	wander_t -= dt
	if wander_t <= 0:
		wander_t = randf_range(6, 12)
		var a := randf() * TAU
		var r := randf() * SKY_R * 0.7
		var cx: float = Core.AREA.x + cos(a) * r
		var cz: float = Core.AREA.z + sin(a) * r
		tgt = Vector3(cx, Core.height_at(cx, cz) + randf_range(S.alt[0], S.alt[1]), cz)
	var ev: Dictionary = EV[species]
	var to := tgt - pos
	var sp := 14.0
	if moves > 0 and to.length() > 30: sp = maxf(sp, ev.speed if ev.speed > 0 else 30.0)
	var want := to.limit_length(sp) if to.length() > 1 else Vector3.ZERO
	vel = vel.lerp(want, minf(1.0, dt * (3.0 if species == "insectoid" else 1.2)))
	pos += vel * dt
	pos.y += sin(t * 0.8) * 0.15
	spin += dt * (0.6 if species in ["grey", "insectoid"] else 0.0)
	var tilt := Vector3(vel.z, 0, -vel.x) * 0.004
	if species in ["reptilian", "nordic"]:
		var hd := Core.yaw_to(vel.x, vel.z) if Vector2(vel.x, vel.z).length() > 2 else rotation.y
		rotation = Vector3(tilt.x, lerp_angle(rotation.y, hd, dt * 1.5), tilt.z)
	else:
		hull.rotation.y = spin
		rotation = Vector3(tilt.x, 0, tilt.z)
	for i in drones.size():
		var dn: Node3D = drones[i]
		var a := t * 0.9 + TAU * i / drones.size()
		dn.position = Vector3(cos(a) * R * 2.2, sin(t * 1.3 + i) * 4.0, sin(a) * R * 2.2)

# ---------------------------------------------------------------- the fall
func disable() -> void:
	if state != "flying": return
	if summon > 0: arrive()
	state = "falling"
	dis = 100.0
	fall_t = 0.0
	visible = true
	gone_t = 0
	# steer the fall so it lands in FALL_BAND metres from the FOB, toward the lake
	var F: Vector3 = Core.LM.fob
	var d := Vector2(pos.x - F.x, pos.z - F.z)
	var dist := clampf(d.length(), FALL_BAND[0], FALL_BAND[1])
	var dir := d.normalized() if d.length() > 1 else Vector2(Core.SITES.ux, Core.SITES.uz)
	fall_goal = Vector3(F.x + dir.x * dist + randf_range(-40, 40), 0, F.z + dir.y * dist + randf_range(-40, 40))
	fall_goal = clear_of_structures(fall_goal)
	var flat := Vector3(fall_goal.x - pos.x, 0, fall_goal.z - pos.z)
	var tfall := sqrt(2.0 * maxf(10.0, pos.y - Core.height_at(fall_goal.x, fall_goal.z)) / (9.81 * 0.82))
	vel = flat / maxf(tfall, 1.0) + Vector3(0, 4, 0)
	ang_vel = Vector3(randf_range(-0.6, 0.6), randf_range(-1, 1), randf_range(-0.6, 0.6))
	trail = _emitter("smoke" if species == "reptilian" else "glow")
	trail.emitting = true
	if not dry: escorts = EscortWrecks.spawn(self)
	if G.mission: G.mission.on_craft_disabled(self)

## A spot near p that keeps the hull and its slide off the buildings (BB_NOCLEAR=1 turns it off for --landing) (Raybon, Dec 8: a wreck came down half under a
## desert ranch house). Pushed straight out from each building footprint (over 2 m across) it is too close to.
func clear_of_structures(p: Vector3) -> Vector3:
	if not G.world or OS.get_environment("BB_NOCLEAR") == "1": return p
	var q := Vector2(p.x, p.z)
	for it in 6:
		var moved := false
		for c in G.world.colliders:
			if c.rad < 2.0: continue
			var cc := Vector2(c.x, c.z)
			var need: float = c.rad + R * FALL_CLEAR + FALL_CLEAR_M
			var d := q.distance_to(cc)
			if d < need:
				var away := (q - cc).normalized() if d > 0.5 else Vector2(Core.SITES.ux, Core.SITES.uz)
				q = cc + away * (need + 1.0); moved = true
		if not moved: break
	return Vector3(q.x, p.y, q.y)

func _fall(dt: float) -> void:
	fall_t += dt
	vel.y -= 9.81 * 0.82 * dt
	vel.x *= 1.0 - 0.12 * dt
	vel.z *= 1.0 - 0.12 * dt
	pos += vel * dt
	rotation += ang_vel * dt
	var r := R * 0.32
	var h := Core.height_at(pos.x, pos.z)
	if pos.y - r < h:
		if not crashed:
			crashed = true    # the one place hostile behaviour is enabled
			G.stats.crash_t = G.t
		var n := Core.normal_at(pos.x, pos.z)
		pos.y = h + r
		if in_dir == Vector3.ZERO and Vector2(vel.x, vel.z).length() > 0.5: in_dir = Vector3(vel.x, 0, vel.z).normalized()
		if scar_path.is_empty() or Vector2(pos.x - scar_path[-1].x, pos.z - scar_path[-1].z).length() > 0.5: scar_path.append(pos)
		# ploughing along: a burst of dust every 5 m of slide (the slide branch of craftFall)
		var vs := Vector2(vel.x, vel.z).length()
		if vs > 3.0 and G.world:
			slide_acc += vs * dt
			if slide_acc > 5.0:
				slide_acc = 0.0
				CrashImpact.dust_burst(G.world, Vector3(pos.x, h + 1.0, pos.z), 10, R * 0.8, vs * 0.4, 9.0, 7.0)
		var vn := vel.dot(n)
		if vn < 0:
			var imp := -vn
			var e := 0.12 if imp > 40 else (0.28 if imp > 12 else (0.18 if imp > 4 else 0.0))
			vel -= n * (1.0 + e) * vn
			if imp > 6:
				var first := not hit_once
				hit_once = true
				var pw := clampf(imp / 40.0, 0.2, 1.5)
				var rect := Core.deform(pos.x, pos.z, R * (0.9 + pw * 0.7), (0.5 + pw * 1.7) * 1.4)
				G.world.refresh_rect(rect, pos, R * 1.4)
				pos.y = Core.height_at(pos.x, pos.z) + r
				if G.mission: G.mission.on_craft_impact(self, pw, first)
			vel *= 0.8
			ang_vel *= 0.6
		vel.x *= 1.0 - 2.5 * dt
		vel.z *= 1.0 - 2.5 * dt
		ang_vel *= 1.0 - 3.0 * dt
		settle_t += dt
		if vel.length() < 2.0 or settle_t > 6.0:
			if dry: state = "wrecked"   # the landing test only wants where it stops
			else: _settle(true)

## crashScar() in 05a_wreck.js: the long furrow the craft ploughed coming in. The recorded slide, stretched back along
## the line it came in on to 5.5-7 hulls long, gouged into the ground with spoil banks shoved up either side (kept off
## the hull), and a darker strip of turned earth draped over the bed.
func _crash_scar() -> void:
	var raw: Array[Vector3] = []
	for p in scar_path: raw.append(Vector3(p.x, 0, p.z))
	raw.append(Vector3(pos.x, 0, pos.z))
	if raw.size() < 2:
		var a0 := randf() * TAU
		raw.push_front(raw[0] + Vector3(cos(a0), 0, sin(a0)) * R * 2.5)
	var rects: Array[Rect2i] = []
	var L := 0.0
	for i in range(1, raw.size()): L += Vector2(raw[i].x - raw[i - 1].x, raw[i].z - raw[i - 1].z).length()
	var want := R * randf_range(5.5, 7.0)
	if L < want:
		var d0 := in_dir if in_dir != Vector3.ZERO else (raw[1] - raw[0]).normalized()
		var hd := -Vector2(d0.x, d0.z).normalized()
		var bend := randf_range(-0.004, 0.004)
		var x := raw[0].x; var z := raw[0].z
		var ext: Array[Vector3] = []
		var d := 0.0
		while d < want - L:
			hd = hd.rotated(bend * 6.0); x += hd.x * 6.0; z += hd.y * 6.0
			if absf(x) > Core.EDGE - 20 or absf(z) > Core.EDGE - 20: break
			ext.push_front(Vector3(x, 0, z)); d += 6.0
		for i in ext.size():
			if i % 2 == 0:
				var t := float(i) / ext.size()
				rects.append(Core.deform(ext[i].x, ext[i].z, R * lerpf(0.2, 0.38, t), lerpf(0.4, 1.1, t), 0.6))
		raw = ext + raw
	var pts: Array[Vector3] = []
	for i in raw.size() - 1:
		var a := raw[i]; var b := raw[i + 1]
		var n := maxi(1, ceili(Vector2(b.x - a.x, b.z - a.z).length() / 2.0))
		for k in n: pts.append(a.lerp(b, float(k) / n))
	pts.append(raw[-1])
	for it in 3:
		for i in range(1, pts.size() - 1): pts[i] = (pts[i - 1] + pts[i] * 2.0 + pts[i + 1]) / 4.0
	var np := pts.size()
	var lens := PackedFloat32Array(); lens.resize(np)
	var tot := 0.0
	for i in np:
		if i > 0: tot += pts[i].distance_to(pts[i - 1])
		lens[i] = tot
	var side := func(i: int) -> Vector2:
		var dv: Vector3 = pts[mini(np - 1, i + 1)] - pts[maxi(0, i - 1)]
		var v2 := Vector2(dv.x, dv.z).normalized()
		return Vector2(-v2.y, v2.x)
	var near_wreck := func(x: float, z: float) -> bool: return Vector2(x - pos.x, z - pos.z).length() < R * 1.15
	# spoil banks
	var nb := 0
	var i := 0
	while i < np and nb < 36:
		var t := lens[i] / maxf(tot, 1.0)
		var sd: Vector2 = side.call(i)
		var hw := R * lerpf(0.32, 0.55, t)
		for sg in [-1.0, 1.0]:
			var x: float = pts[i].x + sd.x * sg * hw * 1.2
			var z: float = pts[i].z + sd.y * sg * hw * 1.2
			if near_wreck.call(x, z): continue
			rects.append(Core.deform(x, z, hw * 0.55 + 3.0, -lerpf(0.5, 1.4, t), 0.0)); nb += 1
		i += 5
	var all := rects[0] if rects.size() > 0 else Rect2i()
	for rc in rects: all = all.merge(rc)
	if rects.size() > 0: G.world.refresh_rect(all)
	# the furrow bed: a strip of turned, darker earth draped over the deformed ground, in the terrain's own material
	var XS := 9
	var verts := PackedVector3Array(); var norms := PackedVector3Array(); var cols := PackedColorArray(); var tans := PackedFloat32Array()
	var idx := PackedInt32Array()
	var col := Core.COLMAP
	var hws := PackedFloat32Array(); hws.resize(np)
	for j in np:
		var t := lens[j] / maxf(tot, 1.0)
		var sd: Vector2 = side.call(j)
		var hw := R * lerpf(0.32, 0.55, t) * 1.15 * lerpf(0.25, 1.0, Core.sstep(0.0, 0.08, t))   # tapers in where it first touched down
		var dk := lerpf(0.62, 0.42, t)
		hws[j] = hw
		if j % 3 == 0: Core.CLEARS.append([pts[j].x, pts[j].z, hw * 0.9])
		for k in XS:
			var u := float(k) / (XS - 1)
			var o := (u - 0.5) * 2.0 * hw * (1.0 + 0.08 * sin(j * 0.7 + k))
			var x: float = pts[j].x + sd.x * o
			var z: float = pts[j].z + sd.y * o
			verts.append(Vector3(x, Core.height_at(x, z) + SCAR_LIFT, z))
			norms.append(Core.normal_at(x, z))
			tans.append_array([1.0, 0.0, 0.0, 1.0])
			var gi := clampi(roundi((x + Core.HALF) / Core.CELL), 0, Core.N)
			var gj := clampi(roundi((z + Core.HALF) / Core.CELL), 0, Core.N)
			var c := col.get_pixel(gi, gj)
			var edge := 1.0 - pow(absf(u - 0.5) * 2.0, 3.0)   # soften into the ground at the sides
			var f := lerpf(1.0, dk, edge)
			cols.append(Color(c.r * f + 0.03 * edge, c.g * f + 0.025 * edge, c.b * f + 0.02 * edge, Core.BIO[gj * Core.NV + gi] / 7.0))
	for j in np - 1:
		for k in XS - 1:
			var a := j * XS + k; var b := a + XS
			idx.append_array([a, b, a + 1, a + 1, b, b + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts; arr[Mesh.ARRAY_NORMAL] = norms; arr[Mesh.ARRAY_TANGENT] = tans
	arr[Mesh.ARRAY_COLOR] = cols; arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = G.world.terrain_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "CrashScar"
	G.world.add_child(mi)
	scar_mesh = mi; scar_arr = arr
	scar_box = Rect2(verts[0].x, verts[0].z, 0, 0)
	for v in verts: scar_box = scar_box.expand(Vector2(v.x, v.z))
	scar_len = tot
	if G.world.plants and G.world.plants.has_method("refill_near"): G.world.plants.refill_near()
	# a real crash (not a wreck placed by a test): brush fires along the furrow and smoke plumes over the site
	if hit_once and G.mission: fires = BrushFires.spawn(G.world, pts, hws, pos, R)
	print("crash scar %.0f m, %d banks" % [tot, nb])

## The furrow strip floats this far over the ground, so it never z-fights the terrain under it. Characters stand on
## Core.height_at, so anything that lowers the ground under the strip must drape it again (drape_scar) or they look
## sunk into it: the wreck's crater used to be dug after the strip was laid, leaving the strip up to 0.8 m over the
## ground the occupants walked on at the hatch, and a frag on the furrow did the same.
const SCAR_LIFT := 0.12
var scar_mesh: MeshInstance3D
var scar_arr := []
var scar_box := Rect2()

## Lays the furrow strip back onto the ground (heights and normals) after the ground under it changed.
## World.refresh_rect calls it for any rect that overlaps the strip.
func drape_scar(r: Rect2i = Rect2i()) -> void:
	if scar_mesh == null or not is_instance_valid(scar_mesh): return
	if r.size != Vector2i.ZERO:
		var wr := Rect2(r.position.x * Core.CELL - Core.HALF, r.position.y * Core.CELL - Core.HALF, (r.size.x + 1) * Core.CELL, (r.size.y + 1) * Core.CELL)
		if not wr.grow(1.0).intersects(scar_box): return
	var verts: PackedVector3Array = scar_arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = scar_arr[Mesh.ARRAY_NORMAL]
	for i in verts.size():
		var v := verts[i]
		verts[i] = Vector3(v.x, Core.height_at(v.x, v.z) + SCAR_LIFT, v.z)
		norms[i] = Core.normal_at(v.x, v.z)
	scar_arr[Mesh.ARRAY_VERTEX] = verts; scar_arr[Mesh.ARRAY_NORMAL] = norms
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, scar_arr)
	scar_mesh.mesh = m

## Worst gap between the drawn furrow and the ground characters stand on (test hook).
func scar_gap() -> float:
	if scar_mesh == null: return 0.0
	var worst := 0.0
	for v: Vector3 in scar_arr[Mesh.ARRAY_VERTEX]: worst = maxf(worst, absf(v.y - SCAR_LIFT - Core.height_at(v.x, v.z)))
	return worst

const WRECK_SINK := 0.4        # this share of the underside (by area) ends up below ground
const WRECK_DIG := 0.3         # ...by this much, metres
const WRECK_SINK_MAX := 0.16   # never sunk deeper than this fraction of R below where it came to rest
const WRECK_TILT := {"grey": 0.14, "insectoid": 0.14, "reptilian": 0.12, "nordic": 0.06}   # random lean off the slope, radians

## staged (the game's own crash): the hatch search and the site's story run on the next frame, and the hatch model is
## built over the frames after (CraftHatch.build_staged): done all at once, the impact froze the game for 70-130 ms
## here, most of a second on a phone. Direct calls (tests) settle whole, at once.
func _settle(staged := false) -> void:
	state = "wrecked"
	vel = Vector3.ZERO
	if trail: trail.emitting = false
	var gd := R * 0.5
	var n := Vector3(Core.height_at(pos.x - gd, pos.z) - Core.height_at(pos.x + gd, pos.z), 2 * gd, Core.height_at(pos.x, pos.z - gd) - Core.height_at(pos.x, pos.z + gd)).normalized()
	var tl: float = WRECK_TILT.get(species, 0.14)
	n = (n + Vector3(randf_range(-tl, tl), 0, randf_range(-tl, tl))).normalized()
	var yaw := randf() * TAU
	var b := Basis(Vector3.UP, yaw)
	b = Basis(Quaternion(Vector3.UP, n)) * b
	# dig the wreck's crater before the furrow is laid, so the strip drapes the finished ground
	var rect := Core.deform(pos.x, pos.z, R * 1.3, 0.7, 0.5)
	G.world.refresh_rect(rect, pos, R * 1.3)
	_crash_scar()
	basis = b
	# seatWreck: rest the hull on the ground, then sink it until WRECK_SINK of its underside (by area, 1 m cells) is
	# WRECK_DIG below ground, never more than WRECK_SINK_MAX * R. Measured on the hull's own vertices. Before, the
	# lowest bounding-box corner was put 18% of the height under the centre's ground: on the long reptilian hull a box
	# corner hangs metres below the rounded nose, and a tilted hull rested on one end, so its belly floated 1-3 m up and
	# the hatch search found only underside, leaving the hatch inside the hull out of reach.
	var g0 := Core.height_at(pos.x, pos.z)
	var under := {}
	prep_wreck()   # the skin's vertices, gathered once at load (glow shells left out)
	for k in hull_meshes.size():
		var m3 := hull_meshes[k] as MeshInstance3D
		var xf: Transform3D = Transform3D(b, Vector3.ZERO) * hull.transform * (global_transform.affine_inverse() * m3.global_transform)
		for v in xf * (_wreck_prep[k][3] as PackedVector3Array):
			var cell := Vector2i(floori(v.x), floori(v.z))
			if not under.has(cell) or v.y < under[cell]: under[cell] = v.y
	var cl: Array = []
	for cell: Vector2i in under:
		cl.append(under[cell] - (Core.height_at(pos.x + cell.x + 0.5, pos.z + cell.y + 0.5) - g0))
	cl.sort()
	if cl.is_empty(): pos.y = g0 + R * 0.06
	else:
		var rest: float = -cl[0]   # centre height above g0 with the lowest point just touching
		var dy := clampf(cl[int(cl.size() * WRECK_SINK)] - cl[0] + WRECK_DIG, 0.0, R * WRECK_SINK_MAX)
		pos.y = g0 + rest - dy
	rotation = basis.get_euler()
	position = pos
	light_k = 0.6 if species == "nordic" else 0.35
	# crumpleWreck: dented, and hull and fittings scorched darker and duller
	_crumple()
	var dk: float = {"reptilian": 0.45, "grey": 0.7}.get(species, 0.6)
	for m in skins:
		m.albedo_color = Color(m.albedo_color.r * dk, m.albedo_color.g * dk, m.albedo_color.b * dk, m.albedo_color.a)
		m.roughness = minf(1.0, m.roughness + 0.25)
	smoke = _emitter("smoke")
	smoke.position = Vector3(0, R * 0.2, 0)
	smoke.emitting = true
	if species == "reptilian":
		fire = _emitter("fire"); fire.emitting = true
	if staged:
		await get_tree().process_frame
		if not is_inside_tree(): return
	# hatch: on the side facing the FOB, on the hull's rim
	var F: Vector3 = Core.LM.fob
	var to := Vector3(F.x - pos.x, 0, F.z - pos.z).normalized()
	var side := to.rotated(Vector3.UP, randf_range(-0.6, 0.6))
	var rim := R * (0.62 if species != "reptilian" else 0.45)
	hatch_p = pos + side * rim
	hatch_p.y = maxf(Core.height_at(hatch_p.x, hatch_p.z) + 1.0, pos.y + 0.3)
	hatch_n = side
	_mask_staged = staged
	await _hatch_on_skin(side)
	if not is_inside_tree(): return
	hatch_stand_p = hatch_stand()
	_route.clear()
	if staged:
		await get_tree().process_frame   # the site's story (occupants, radio, LZ) on a frame of its own
		if not is_inside_tree(): return
	if G.mission: G.mission.on_wreck_settled(self, staged)

## WRECK_FOOT from src/05a_wreck.js: the hull's ground footprint as circles [x, z, r] in model units, so the player can
## walk right up to a long hull (one circle around the reptilian tic-tac kept everyone 21.6 m off its 8.4 m wide body).
const FOOT := {
	"grey": [[0, 0, 5.8]], "insectoid": [[0, 0, 5.0]],
	"reptilian": [[0, -5.4, 2.6], [0, -2.7, 2.8], [0, 0, 2.8], [0, 2.7, 2.8], [0, 5.4, 2.6]],
	"nordic": [[0, -2.9, 1.7], [2.1, -1.4, 1.5], [-2.1, -1.4, 1.5], [4.0, 0.3, 1.3], [-4.0, 0.3, 1.3], [5.8, 1.9, 1.1], [-5.8, 1.9, 1.1], [7.4, 3.3, 0.9], [-7.4, 3.3, 0.9]],
}
const FOOT_TOP := {"grey": 2.6, "insectoid": 2.0, "reptilian": 2.8, "nordic": 1.0}   # hull top above its centre, model units

## The wreck's footprint in the world: Vector3(x, z, radius) per circle, turned with the settled hull (wreckFoot).
func footprint() -> Array:
	var mdl: Node3D = hull.get_child(0)
	var xf: Transform3D = Transform3D(basis, pos) * hull.transform * (global_transform.affine_inverse() * mdl.global_transform)
	var out: Array = []
	for f in FOOT.get(species, FOOT.grey):
		var p := xf * Vector3(f[0], 0, f[1])
		out.append(Vector3(p.x, p.z, float(f[2]) * Core.CRAFT_SCALE))
	return out

## crumpleWreck: the whole hull (skin and fittings together, so nothing floats off a dent) pushed in and squashed by
## low-frequency noise in model space, as the JS does it. Meshes are rebuilt per surface; materials stay as they are.
## The dented meshes are made ahead by prep_wreck (the mission calls it while loading) and only swapped in here: done
## at impact, the rebuild froze the game for 50-140 ms on the crash frame, more on a phone.
func _crumple() -> void:
	prep_wreck()
	for k in hull_meshes.size():
		var m3 := hull_meshes[k] as MeshInstance3D
		var pr: Array = _wreck_prep[k]
		m3.mesh = pr[0]
		for si in pr[1].size(): m3.set_surface_override_material(si, pr[1][si])

var _wreck_prep: Array = []   # per hull mesh: [dented ArrayMesh, surface materials, its solid faces in mesh space]

## Build the dented hull and the faces the hatch search casts at, ahead of the crash. Safe to call more than once.
func prep_wreck() -> void:
	if not _wreck_prep.is_empty(): return
	var mdl: Node3D = hull.get_child(0)
	for mi in hull_meshes:
		var m3 := mi as MeshInstance3D
		var to_m: Transform3D = mdl.global_transform.affine_inverse() * m3.global_transform   # mesh -> model units
		var from_m := to_m.affine_inverse()
		var src := m3.mesh
		var out := ArrayMesh.new()
		var mats: Array = []
		var faces := PackedVector3Array()
		var seat_set := {}   # the skin's own vertices, each once (meshes repeat a vertex per face), for seating the wreck
		for si in src.get_surface_count():
			var mat := m3.get_surface_override_material(si)
			if mat is BaseMaterial3D and (mat as BaseMaterial3D).blend_mode == BaseMaterial3D.BLEND_MODE_ADD:
				out.add_surface_from_arrays(src.surface_get_primitive_type(si), src.surface_get_arrays(si)); mats.append(mat); continue
			var arr := src.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for v0 in vs: seat_set[v0] = true
			for i in vs.size():
				var v := to_m * vs[i]
				var k := 1.0 - 0.16 * Core.vnoise(v.x * 0.9 + 3.0, v.z * 0.9 + v.y)
				v = Vector3(v.x * k, v.y * (k - 0.1 * Core.vnoise(v.x * 2.0, v.z * 2.0)), v.z * k)
				vs[i] = from_m * v
			arr[Mesh.ARRAY_VERTEX] = vs
			arr[Mesh.ARRAY_TANGENT] = null
			var st := SurfaceTool.new()
			st.create_from_arrays(arr, src.surface_get_primitive_type(si))
			st.generate_normals()
			if arr[Mesh.ARRAY_TEX_UV] != null: st.generate_tangents()
			st.commit(out)
			mats.append(mat)
			# the glow shells are left out: the hatch goes on the skin
			var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(vs.size()))
			var base := faces.size()
			faces.resize(base + ix.size() - ix.size() % 3)
			for i in faces.size() - base: faces[base + i] = vs[ix[i]]
		_wreck_prep.append([out, mats, faces, PackedVector3Array(seat_set.keys())])

## Where a ray from outside first meets the flying craft's skin: {"p": point, "n": outward normal}, or {} on a miss.
## The skin (glow shells left out) is gathered once into a TriangleMesh in the hull's own frame, which spins and
## tilts with the craft, so the ray is carried into that frame. Used to put the DEW strike right on the hull.
var _skin_tm: TriangleMesh
var _skin_pts := PackedVector3Array()   # points spread over the skin (hull frame), for skin_hit's fallback

## The DEW strike's spot: where the ray from `from` along `dir` meets the skin, or, when that misses (the lock cone
## is wider than the hull, and a boomerang has nothing at its centre), on the skin point nearest that ray.
func skin_hit(from: Vector3, dir: Vector3) -> Dictionary:
	var r := skin_ray(from, dir)
	if not r.is_empty(): return r
	var hx := hull.global_transform
	var best := Vector3.ZERO; var bd := -2.0
	for q in _skin_pts:
		var w := hx * q
		var d := (w - from).normalized().dot(dir)
		if d > bd: bd = d; best = w
	return skin_ray(from, (best - from).normalized()) if bd > -2.0 else {}

func skin_ray(from: Vector3, dir: Vector3) -> Dictionary:
	if _skin_tm == null:
		var faces := PackedVector3Array()
		var inv := hull.global_transform.affine_inverse()
		for mi in hull_meshes:
			var m3 := mi as MeshInstance3D
			if not is_instance_valid(m3) or m3.mesh == null: continue
			var xf := inv * m3.global_transform
			for si in m3.mesh.get_surface_count():
				var mat := m3.get_surface_override_material(si)
				if mat is BaseMaterial3D and (mat as BaseMaterial3D).blend_mode == BaseMaterial3D.BLEND_MODE_ADD: continue
				var arr := m3.mesh.surface_get_arrays(si)
				var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(vs.size()))
				for i in ix.size() - ix.size() % 3: faces.append(xf * vs[ix[i]])
		_skin_tm = TriangleMesh.new()
		_skin_tm.create_from_faces(faces)
		var step := maxi(1, faces.size() / 3 / 64)
		for i in range(0, faces.size() / 3, step): _skin_pts.append((faces[i * 3] + faces[i * 3 + 1] + faces[i * 3 + 2]) / 3.0)
	var hx := hull.global_transform
	var li := hx.affine_inverse()
	var r := _skin_tm.intersect_ray(li * from, (li.basis * dir).normalized())
	if r.is_empty(): return {}
	var n: Vector3 = (hx.basis * (r.normal as Vector3)).normalized()
	if n.dot(dir) > 0: n = -n
	return {"p": hx * (r.position as Vector3), "n": n}

## Put the hatch on the actual skin (findHatchSpot): walk in from outside on the FOB side at standing reach until
## the ray meets the hull; the hatch faces back along the ray. Rays go through a TriangleMesh (the engine's own
## tree of triangles) rather than testing every triangle in script, which took up to 250 ms on the grey saucer.
func _hatch_on_skin(side: Vector3) -> void:
	prep_wreck()
	var faces := PackedVector3Array()
	for k in hull_meshes.size():
		var m3 := hull_meshes[k] as MeshInstance3D
		var xf := Transform3D(basis, pos) * hull.transform * (global_transform.affine_inverse() * m3.global_transform)
		faces.append_array(xf * (_wreck_prep[k][2] as PackedVector3Array))
	var tm := TriangleMesh.new()
	tm.create_from_faces(faces)
	# the hull's walking mask from the same faces (HullMask), before the search, which tests standing spots against it
	if mask == null or not mask.ready:
		var bb := AABB(faces[0], Vector3.ZERO)
		for q in faces: bb = bb.expand(q)
		mask = HullMask.new(tm, bb)
		if _mask_staged:
			while not mask.step(): await get_tree().process_frame
			if not is_inside_tree(): return
		else: mask.build_now()
	# first pass wants an upright patch of side; the second takes the curve of a belly too (a long hull lying on the
	# ground shows mostly underside at standing height)
	# and first of all a patch big enough for the species' hatch (CraftHatch.SIZE): no door on a thin rim or a corner
	wreck_tm = tm
	# tiers: 2 = whole door on skin and in the open, 1 = in the open, 0 = any reachable skin (the old rule)
	for tier in [2, 1, 0]:
		for flat in [0.75, 0.92]:
			if _hatch_rays(side, tm, flat, tier):
				hatch_how = ["loose", "open", "fit"][tier]
				return
	print("hatch: no reachable skin, footprint edge fallback (", species, ")")
	hatch_how = "edge"
	var e := _foot_edge(side)
	hatch_p = pos + side * maxf(1.0, e - 0.4)
	hatch_p.y = Core.height_at(hatch_p.x, hatch_p.z) + maxf(1.2, (CraftHatch.SIZE.get(species, CraftHatch.SIZE.grey) as Vector2).y + 0.1)
	hatch_sn = side

## How far from the centre the wreck's footprint ends along horizontal unit dir (wreckEdge).
func _foot_edge(dir: Vector3) -> float:
	var e := 0.0
	for f: Vector3 in footprint():
		var cx := f.x - pos.x; var cz := f.y - pos.z
		var t := cx * dir.x + cz * dir.z
		var q := f.z * f.z - (cx * cx + cz * cz - t * t)
		if q > 0: e = maxf(e, t + sqrt(q))
	if mask and mask.ready: e = maxf(e, mask.edge(pos, dir))
	return e if e > 0 else R * 0.8

## Where the player stands to work the hatch: just outside the footprint, in front of it.
func hatch_stand() -> Vector3:
	return _stand_for(hatch_p, hatch_n, footprint())

func _stand_for(hp: Vector3, hn: Vector3, foot: Array) -> Vector3:
	var p := Vector3(hp.x, 0, hp.z) + hn * 0.6
	for it in 4:
		for f: Vector3 in foot:
			var d := Vector2(p.x - f.x, p.z - f.y)
			if d.length() < f.z + 0.45:
				var n := d.normalized() if d.length() > 0.01 else Vector2(hn.x, hn.z)
				p.x = f.x + n.x * (f.z + 0.45); p.z = f.y + n.y * (f.z + 0.45)
		if mask and mask.ready: p = mask.push(p, 0.45)
	p.y = Core.height_at(p.x, p.z)
	return p

## Where the compass points on the walk to the hatch (mission HATCH fix): the hatch itself when the straight walk to
## its standing spot is clear of the hull, otherwise the next turn of the shortest walk round the wreck. The walk is
## planned once over a ring of points ROUTE_CLEAR metres off the hull's edge plus a lane straight out from the
## hatch (the nordic boomerang's hatch can sit in its crook), so following the compass leads round to the right spot.
const ROUTE_CLEAR := 3.0
const ROUTE_RING := 36
var _route: Array = []   # [[point, metres from there to the hatch's standing spot], ...]; [0] is the standing spot

func hatch_route(from: Vector3) -> Vector3:
	return _route_step(from)[0]

## [compass point, metres to walk to the hatch by way of it]
func _route_step(from: Vector3) -> Array:
	var foot := footprint()
	var last := Vector2(hatch_stand_p.x - hatch_p.x, hatch_stand_p.z - hatch_p.z).length()
	if not _seg_hits_foot(from, hatch_stand_p, foot):
		return [hatch_p, Vector2(from.x - hatch_p.x, from.z - hatch_p.z).length()]
	if _route.is_empty(): _plan_route(foot)
	# standing on (within 1.5 m of) a turn point: look on from that point, so the next leg shows before you're exactly on it
	var eye := from
	for nd in _route:
		if Vector2((nd[0] as Vector3).x - from.x, (nd[0] as Vector3).z - from.z).length() < 1.5: eye = nd[0]; break
	var best := [Vector3.INF, INF]
	for nd in _route:
		var q: Vector3 = nd[0]
		var d := Vector2(q.x - from.x, q.z - from.z).length()
		if d < 1.5 or nd[1] == INF or (_seg_hits_foot(from, q, foot) and _seg_hits_foot(eye, q, foot)): continue
		if d + nd[1] < best[1]: best = [q, d + nd[1]]
	if best[0] == Vector3.INF:   # tucked in against the hull: step straight out first
		var out := Vector3(from.x - pos.x, 0, from.z - pos.z).normalized()
		var q := pos + out * (_foot_edge(out) + ROUTE_CLEAR)
		q.y = Core.height_at(q.x, q.z)
		return [q, Vector2(q.x - from.x, q.z - from.z).length() + R * 2.0]
	best[1] += last
	return best

func _plan_route(foot: Array) -> void:
	var pts: Array[Vector3] = [hatch_stand_p]
	for k in [2.0, 4.0, 7.0, 11.0, 16.0, 24.0]: pts.append(hatch_stand_p + hatch_n * k)
	for i in ROUTE_RING:
		var a := TAU * i / ROUTE_RING
		var dir := Vector3(cos(a), 0, sin(a))
		pts.append(pos + dir * (_foot_edge(dir) + ROUTE_CLEAR))
	var keep: Array[Vector3] = []
	for q in pts:
		var inside := false
		for f: Vector3 in foot:
			if Vector2(q.x - f.x, q.z - f.y).length() < f.z + 0.2: inside = true
		if mask and mask.ready and mask.near(q.x, q.z, 0.3): inside = true
		if not inside or keep.is_empty(): keep.append(Vector3(q.x, Core.height_at(q.x, q.z), q.z))
	# Dijkstra from the standing spot over straight walks that clear the hull
	var n := keep.size()
	var dist: Array[float] = []; dist.resize(n); dist.fill(INF); dist[0] = 0.0
	var done: Array[bool] = []; done.resize(n); done.fill(false)
	for it in n:
		var u := -1
		for i in n:
			if not done[i] and dist[i] < INF and (u < 0 or dist[i] < dist[u]): u = i
		if u < 0: break
		done[u] = true
		for v in n:
			if done[v]: continue
			var w := Vector2(keep[u].x - keep[v].x, keep[u].z - keep[v].z).length()
			if dist[u] + w < dist[v] and not _seg_hits_foot(keep[u], keep[v], foot): dist[v] = dist[u] + w
	_route.clear()
	for i in n: _route.append([keep[i], dist[i]])

func _seg_hits_foot(a: Vector3, b: Vector3, foot: Array) -> bool:
	var A := Vector2(a.x, a.z); var B := Vector2(b.x, b.z)
	for f: Vector3 in foot:
		var c := Vector2(f.x, f.y)
		if Geometry2D.get_closest_point_to_segment(c, A, B).distance_to(c) < f.z + 0.2: return true
	return mask != null and mask.ready and mask.seg_hits(a, b, 0.2)

## Close enough to the hatch to place the breaching charge: 4.5 m from it, or right at its standing spot (under an
## overhanging hull the hatch itself can be a little further than 4.5 m from anywhere the player can stand).
func near_hatch(p: Vector3) -> bool:
	return p.distance_to(hatch_p) < 4.5 or Vector2(p.x - hatch_stand_p.x, p.z - hatch_stand_p.z).length() < 2.5

## Is there skin under the whole hatch fitting round hit (normal nrm)? Rays from just outside, parallel to nrm, at
## the corners and edge middles of CraftHatch.SIZE must all meet skin within HATCH_FIT metres of the hatch plane.
const HATCH_FIT := 0.6
func _hatch_fits(tm: TriangleMesh, hit: Vector3, nrm: Vector3) -> bool:
	var x := Vector3.UP.cross(nrm)
	if x.length() < 0.1: return false
	x = x.normalized()
	var y := nrm.cross(x).normalized()
	var sz: Vector2 = CraftHatch.SIZE.get(species, CraftHatch.SIZE.grey) * 0.9
	for q in [Vector2(-1, -1), Vector2(0, -1), Vector2(1, -1), Vector2(-1, 0), Vector2(1, 0), Vector2(-1, 1), Vector2(0, 1), Vector2(1, 1)]:
		var o: Vector3 = hit + x * q.x * sz.x + y * q.y * sz.y + nrm * 1.5
		var r := tm.intersect_ray(o, -nrm)
		if r.is_empty(): return false
		if absf(1.5 - o.distance_to(r.position)) > HATCH_FIT: return false
		if (r.position as Vector3).y < Core.height_at((r.position as Vector3).x, (r.position as Vector3).z) - 0.1: return false
	return _hatch_open(tm, hit, nrm)

## In the open: not tucked in under a saucer's rim, where it would sit in the dark out of sight.
func _hatch_open(tm: TriangleMesh, hit: Vector3, nrm: Vector3) -> bool:
	var hz := Vector3(nrm.x, 0, nrm.z).normalized()
	var look := tm.intersect_ray(hit + nrm * 0.15, (hz * 0.6 + Vector3.UP).normalized())
	return look.is_empty() or hit.distance_to(look.position) >= 3.0

func _hatch_rays(side: Vector3, tm: TriangleMesh, flat: float, tier := 0) -> bool:
	var foot := footprint()
	# the FOB side first; then anywhere round the hull (the compass leads the player round to it) before giving up
	for turn in [0.0, 0.35, -0.35, 0.7, -0.7, 1.05, -1.05, 1.4, -1.4, 1.75, -1.75, 2.1, -2.1, 2.45, -2.45, 2.8, -2.8, PI]:
		var dir := -side.rotated(Vector3.UP, turn)
		var o := pos - dir * R * 2.5
		for hh in ([1.3, 1.7, 1.0, 2.2, 2.6, 3.0, 0.7] if tier > 0 else [1.3, 1.7, 1.0, 2.2, 0.7]):
			var from := Vector3(o.x, Core.height_at(pos.x - dir.x * R, pos.z - dir.z * R) + hh, o.z)
			var r := tm.intersect_ray(from, dir)
			if not r.is_empty():
				var hit: Vector3 = r.position
				var nrm: Vector3 = (r.normal as Vector3).normalized()
				if nrm.dot(dir) > 0: nrm = -nrm
				if absf(nrm.y) > flat: continue   # a near-flat patch of roof or belly: no door there
				var ground := Core.height_at(hit.x, hit.z)
				if hit.y - ground < 0.4 or hit.y - ground > (2.8 if tier > 0 else 2.4): continue
				# skin deep under a raised edge (a hull resting on a slope) can be out of the player's reach
				var hn := Vector3(nrm.x, 0, nrm.z).normalized()
				var st := _stand_for(hit, hn, foot)
				if Vector2(st.x - hit.x, st.z - hit.z).length() > 3.0: continue
				if tier == 2 and not _hatch_fits(tm, hit, nrm): continue
				if tier == 1 and not _hatch_open(tm, hit, nrm): continue
				# seen from where the player stands to work it (not on top of a rim, above eye level)
				# tall doors need their whole height above the ground
				if tier > 0 and hit.y - ground < (CraftHatch.SIZE.get(species, CraftHatch.SIZE.grey) as Vector2).y - 0.35: continue
				var eye := st + Vector3(0, 1.7, 0)
				if tier > 0 and (nrm.dot((eye - hit).normalized()) < 0.3 or not tm.intersect_segment(eye, hit + nrm * 0.25).is_empty()): continue
				hatch_p = hit
				hatch_n = hn
				hatch_sn = nrm
				return true
	return false

func _wrecked(dt: float) -> void:
	light_k = maxf(0.08, light_k - dt * 0.004)
	glow.light_energy = 2.0 * light_k

func _emitter(kind: String) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	add_child(p)
	p.top_level = kind != "smoke" or state != "wrecked"
	p.local_coords = false
	var q := QuadMesh.new()
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _puff_tex()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	q.material = m
	p.mesh = q
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	match kind:
		"smoke":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
			p.amount = 90; p.lifetime = 14.0; p.emission_sphere_radius = R * 0.3
			p.direction = Vector3(0.2, 1, 0); p.spread = 18; p.initial_velocity_min = 2.5; p.initial_velocity_max = 5.0
			p.gravity = Vector3(0.6, 0.35, 0.2); p.scale_amount_min = R * 0.25; p.scale_amount_max = R * 0.45
			p.scale_amount_curve = _curve(0.4, 1.6)
			p.color_ramp = _ramp(Color(0.12, 0.11, 0.1, 0.0), Color(0.16, 0.15, 0.14, 0.55), Color(0.3, 0.3, 0.3, 0.0))
		"glow":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			var c: Color = S.light
			p.amount = 80; p.lifetime = 2.5; p.emission_sphere_radius = R * 0.4
			p.initial_velocity_min = 0; p.initial_velocity_max = 2; p.gravity = Vector3.ZERO
			p.scale_amount_min = R * 0.2; p.scale_amount_max = R * 0.4
			p.color_ramp = _ramp(Color(c.r * 2, c.g * 2, c.b * 2, 0.8), Color(c.r, c.g, c.b, 0.4), Color(c.r, c.g, c.b, 0.0))
		"fire":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			p.amount = 60; p.lifetime = 1.4; p.emission_sphere_radius = R * 0.35
			p.direction = Vector3.UP; p.spread = 15; p.initial_velocity_min = 3; p.initial_velocity_max = 7; p.gravity = Vector3(0, 2, 0)
			p.scale_amount_min = 2.0; p.scale_amount_max = 4.5
			p.color_ramp = _ramp(Color(2.5, 1.2, 0.4, 0.9), Color(1.8, 0.5, 0.1, 0.6), Color(0.2, 0.1, 0.05, 0.0))
	q.material = PFX.puff(m.blend_mode == BaseMaterial3D.BLEND_MODE_ADD)   # keeps each puff's scale (see pfx.gd)
	p.global_position = global_position
	return p

static var _puff: Texture2D
static func _puff_tex() -> Texture2D:
	if _puff: return _puff
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2(x - 31.5, y - 31.5).length() / 32.0
			var n := Core.vnoise(x * 0.15, y * 0.15) * 0.5 + Core.vnoise(x * 0.4, y * 0.4) * 0.5
			var a := clampf(1.0 - d, 0, 1)
			img.set_pixel(x, y, Color(1, 1, 1, clampf(a * a * (0.5 + n), 0, 1)))
	_puff = ImageTexture.create_from_image(img)
	return _puff

static func _ramp(a: Color, b: Color, c: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, a); g.set_color(1, c)
	g.add_point(0.3, b)
	return g

static func _curve(a: float, b: float) -> Curve:
	var c := Curve.new()
	c.max_value = 3.0
	c.add_point(Vector2(0, a)); c.add_point(Vector2(1, b))
	return c
