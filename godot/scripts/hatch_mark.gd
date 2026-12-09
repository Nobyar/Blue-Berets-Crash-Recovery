class_name HatchMark
## The breach-point marking the team leaves on a wreck's hatch: a thin ring of matte spray paint round the spot and
## one chemlight taped below it. It used to be an emissive ring with a green light that lit the hull and the ground
## from far off; now it only reads up close (the compass leads the player there) and the chemlight is a faint point
## at night. Built by the mission when the wreck settles.

const PAINT := Color(0.62, 0.3, 0.12)    # dull orange marking paint, no emission
const RING_R := 0.8                      # ring radius (m)
const RING_W := 0.022                    # ring tube radius (m); was 0.06 and self-lit
const CHEM_ENERGY := 0.12                # chemlight omni energy; was 1.5
const CHEM_RANGE := 2.2                  # chemlight omni range (m); was 6

## With the species' hatch model (craft_hatch.gd) the paint line follows its frame, bent onto the skin, and the
## chemlight goes by its lower right edge.
static func build(parent: Node3D, c, hatch: CraftHatch = null, ring_r: float = RING_R) -> Node3D:
	var hm := Node3D.new()
	hm.name = "hatch_mark"
	parent.add_child(hm)
	var z: Vector3 = c.hatch_n
	var x := Vector3.UP.cross(z).normalized()
	var y := z.cross(x).normalized()
	hm.global_transform = Transform3D(Basis(x, y, z), c.hatch_p)
	if hatch:
		hm.global_transform = hatch.global_transform
		var mm: MeshInstance3D = hatch.mark_mi
		var t := mm.global_transform
		hatch.remove_child(mm); hm.add_child(mm); mm.global_transform = t
		var sz: Vector2 = CraftHatch.SIZE.get(c.species, CraftHatch.SIZE.grey)
		ring_r = minf(sz.x, sz.y) + 0.1
	else:
		var paint := Mk.mat(PAINT, 0.95, 0.0, "hatch_paint")
		var tor := TorusMesh.new(); tor.inner_radius = ring_r - RING_W; tor.outer_radius = ring_r + RING_W
		tor.rings = 48; tor.ring_segments = 6
		var ring := Mk.inst(hm, tor, paint, Vector3.ZERO, Vector3(PI / 2, 0, 0))
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the chemlight, taped just below the ring on the right
	var stick := Mk.cyl(hm, 0.013, 0.013, 0.15, Mk.emissive(Color(0.35, 1.0, 0.45), 0.9), Vector3(ring_r * 0.62, -ring_r * 0.62, 0.03), Vector3(0, 0, 0.8), 8)
	stick.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cl := OmniLight3D.new(); cl.light_color = Color(0.3, 1.0, 0.4); cl.omni_range = CHEM_RANGE; cl.light_energy = CHEM_ENERGY
	hm.add_child(cl)
	cl.position = Vector3(ring_r * 0.62, -ring_r * 0.62, 0.25)
	return hm
