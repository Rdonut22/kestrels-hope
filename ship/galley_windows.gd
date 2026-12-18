@tool
class_name GalleyWindows
extends Node3D

## Panoramic windows for the galley (kitchen). Above the window sill the
## galley is pushed out to the fuselage's skin, so its outer wall and sloped
## upper glass are flush with the rest of the ship; below the sill the old
## wall stays, and the extra depth is a deep steel window counter.
##
## Ship space (the parent ship scene's frame): forward is -Z, starboard +X,
## floor y = 0. The kitchen is x 2.4..5.6, z -6.8..-3.4. The fuselage's
## starboard side there is near vertical at x ~7.0 up to y 2.1, then curves
## in toward the roof (ship/kestrel_exterior.gd clips the fuselage skin
## away over the bay, GALLEY_CUT, and closes its cut ends).
##
## At runtime this adds to the parent's Hull (CSGCombiner3D):
##   - GalleyBay: solid out to the skin line (BAY_OUTLINE),
##   - GalleyRoom: the room carved out of it above the sill (ROOM_OUTLINE),
##   - GalleyPane*: real openings through its outer wall and sloped top.
## And as its own children: the glass (with collision), brushed-steel
## bezels around each opening, the coated-pine window counter and a second
## pine counter on a cabinet along the aft wall. The kitchen's
## walls get the blue metal plate (corridor.gdshader surface 5).
## Nothing is given an owner, so a saved scene holds only this node.
##
## Each pane is laid out in a frame (u along the ship's z, v up the wall or
## the slope, w into the room); w = 0 is the interior surface.

@export var restyle_walls := true   # blue metal plate walls in the kitchen

const Z_RANGE := Vector2(-6.8, -3.4)
const SILL_Y := 0.95
const WALL_IN := 6.78        # the bay's outer wall: inner face
const WALL_OUT := 7.03       # outer face, on the fuselage's skin
# Exterior slope line in (x, y), along the skin: from the top of the wall
# to where the fuselage carries on above the bay.
const EXT0 := Vector2(7.03, 2.12)
const EXT1 := Vector2(6.3, 3.25)
const SLOPE_T := 0.2
const CEIL_Y := 3.0
const CORNER_R := 0.07
# The second counter along the aft wall: from here to the window counter.
const AFT_COUNTER_X0 := 3.1
const AFT_COUNTER_D := 0.62
## The user's kitchen wall unit (Meshy, decimated): upper cabinets, a vent
## block and a utensil rail, on the aft wall above the aft counter, facing
## into the kitchen. Its model is 1.9 x 0.9 x 0.39 m, centred on its origin,
## facing +Z.
const CABINET_PATH := "res://ship/models/kitchen_cabinet/kitchen_cabinet.glb"
const CABINET_SCALE := 1.25
const CABINET_HALF := Vector3(0.952, 0.452, 0.196)
## The user's textured two-burner stove (Meshy, decoded from its meshopt
## compression and decimated), on the window counter, controls toward the
## room. Its model is 2.0 x 0.36 x 1.18, front +Z, bottom at y -0.18.
const STOVE_PATH := "res://ship/models/stove/stove.glb"
const STOVE_SCALE := 0.48
const STOVE_BOTTOM := 0.18
## The knobs, in the model's frame: rings of STOVE_KNOB_RING round them,
## on the front panel.
const STOVE_KNOBS_X := [-0.5, 0.535]
const STOVE_KNOB_Y := 0.021
const STOVE_KNOB_Z := 0.572
const STOVE_KNOB_RING := 0.07
## The wok (Meshy): 1.9 across its handles, bottom at y -0.238; scaled
## and placed in the stove's frame (left burner at x -0.47).
const PAN_PATH := "res://ship/models/pan/pan.glb"
const PAN_SCALE := 0.58
const PAN_BOTTOM := 0.238
const PAN_AT := Vector2(-0.345, -0.1)
const STOVE_GRATE_Y := 0.16
## The kettle (Meshy): 1.9 tall with its handle, bottom at y -0.952, spout
## toward -X; on the right burner, in the stove's frame.
const KETTLE_PATH := "res://ship/models/kettle/kettle.glb"
const KETTLE_SCALE := 0.4
const KETTLE_BOTTOM := 0.952
const KETTLE_AT := Vector2(0.4, -0.1)
const STOVE_AT := Vector2(5.86, -5.1)   # (x, z) of its centre on the counter
## Cooking (cooking/) is shelved for later (the user's call, December
## 2026): the galley is set dressing until this is true again. The code and
## its playtest (tools/cooking_playtest.gd) are kept.
const COOKING := false
const CHEF_TRACK_X := 5.98    # the chefbot's track, over the window counter
const RADIO_AT := Vector2(5.98, -3.9)   # (x, z) on the window counter, right of the stove
const RADIO_YAW := -2.2                  # its front toward the galley, turned a little to the stove
const BEZEL_W := 0.055
const BEZEL_D := 0.035
# The bay's solid in (x, y): just inside the fuselage's curve below the
# sill, on its skin above.
const BAY_OUTLINE := [Vector2(5.62, -0.2), Vector2(5.9, -0.2), Vector2(6.2, 0.2), Vector2(6.55, 0.55),
	Vector2(6.98, 0.85), Vector2(WALL_OUT, 0.85), EXT0, EXT1, Vector2(5.62, 3.25)]

# Vertical panes, (u = ship z, v = height): three trapezoids split by two
# angled mullions.
const WALL_PANES := [
	[Vector2(-6.62, 0.98), Vector2(-5.6, 0.98), Vector2(-5.8, 2.0), Vector2(-6.62, 2.0)],
	[Vector2(-5.44, 0.98), Vector2(-4.76, 0.98), Vector2(-4.56, 2.0), Vector2(-5.64, 2.0)],
	[Vector2(-4.6, 0.98), Vector2(-3.58, 0.98), Vector2(-3.58, 2.0), Vector2(-4.4, 2.0)]]
# Sloped panes, (u = ship z, v = distance up the slope from its foot on the
# inner line): the mullions carry on from the wall and splay further.
const SLOPE_PANES := [
	[Vector2(-6.62, 0.27), Vector2(-5.8, 0.27), Vector2(-5.95, 1.08), Vector2(-6.62, 1.08)],
	[Vector2(-5.64, 0.27), Vector2(-4.56, 0.27), Vector2(-4.41, 1.08), Vector2(-5.79, 1.08)],
	[Vector2(-4.4, 0.27), Vector2(-3.58, 0.27), Vector2(-3.58, 1.08), Vector2(-4.25, 1.08)]]


var _glass: ShaderMaterial
var _steel: StandardMaterial3D
var _charcoal: StandardMaterial3D


func _ready() -> void:
	for c in get_children():
		c.free()
	_materials()
	# After the exterior has repainted the hull (its _ready runs first only
	# if it comes earlier in the tree).
	_build.call_deferred()


func _materials() -> void:
	_glass = ShaderMaterial.new()
	_glass.shader = preload("res://ship/galley_glass.gdshader")
	_steel = StandardMaterial3D.new()
	_steel.albedo_color = Color(0.58, 0.56, 0.53)
	_steel.metallic = 0.75
	_steel.roughness = 0.32
	_charcoal = StandardMaterial3D.new()
	_charcoal.albedo_color = Color(0.13, 0.13, 0.135)
	_charcoal.metallic = 0.5
	_charcoal.roughness = 0.4


func _build() -> void:
	var ship := get_parent()
	var hull := ship.get_node_or_null("Hull") as CSGCombiner3D if ship else null
	if hull == null:
		return
	var to_hull: Transform3D = hull.transform.affine_inverse() * transform
	var outer := hull.get_node_or_null("Outer") as CSGShape3D
	var paint: Material = outer.material if outer else _charcoal

	# 1. The bay's solid, out to the fuselage's skin.
	var bay := _prism("GalleyBay", PackedVector2Array(BAY_OUTLINE), paint)
	bay.transform = to_hull * bay.transform
	hull.add_child(bay)

	# 2. The room above the sill: out to the bay's wall, up its slope to
	# the ceiling.
	var n := _slope_out()
	var in0 := EXT0 - n * SLOPE_T
	var in1 := EXT1 - n * SLOPE_T
	var wall_top := in0.y + (in1.y - in0.y) * (WALL_IN - in0.x) / (in1.x - in0.x)
	var room := _prism("GalleyRoom", PackedVector2Array([Vector2(5.5, SILL_Y), Vector2(WALL_IN, SILL_Y),
		Vector2(WALL_IN, wall_top), Vector2(_line_x(in0, in1, CEIL_Y), CEIL_Y), Vector2(5.5, CEIL_Y)]), _charcoal)
	room.operation = CSGShape3D.OPERATION_SUBTRACTION
	room.transform = to_hull * room.transform
	hull.add_child(room)

	# 3. The openings, and their glass and bezels.
	for i in WALL_PANES.size():
		_pane("Wall%d" % i, _wall_frame(), WALL_PANES[i], WALL_OUT - WALL_IN, hull, to_hull)
	for i in SLOPE_PANES.size():
		_pane("Slope%d" % i, _slope_frame(), SLOPE_PANES[i], SLOPE_T, hull, to_hull)

	# The deep window counter: coated pine, over the old wall's top, its
	# boards running along it; and a second counter along the aft wall
	# (to the right, looking out), on a dark cabinet.
	var pine_z := _pine(true)
	var pine_x := _pine(false)
	_slab("WindowCounter", Vector3(5.52, SILL_Y, Z_RANGE.x + 0.02), Vector3(WALL_IN, SILL_Y + 0.04, Z_RANGE.y - 0.02), pine_z)
	_slab("CounterLip", Vector3(5.505, SILL_Y - 0.05, Z_RANGE.x + 0.02), Vector3(5.555, SILL_Y + 0.04, Z_RANGE.y - 0.02), pine_z)
	var aft := Z_RANGE.y
	_slab("AftCounter", Vector3(AFT_COUNTER_X0, SILL_Y, aft - AFT_COUNTER_D), Vector3(5.505, SILL_Y + 0.04, aft), pine_x)
	_slab("AftCounterLip", Vector3(AFT_COUNTER_X0, SILL_Y - 0.05, aft - AFT_COUNTER_D - 0.02), Vector3(5.505, SILL_Y + 0.04, aft - AFT_COUNTER_D + 0.03), pine_x)
	_slab("AftCabinet", Vector3(AFT_COUNTER_X0 + 0.02, 0.1, aft - AFT_COUNTER_D + 0.04), Vector3(5.5, SILL_Y, aft), _charcoal)
	_slab("AftToeKick", Vector3(AFT_COUNTER_X0 + 0.02, 0.0, aft - AFT_COUNTER_D + 0.1), Vector3(5.5, 0.1, aft), _steel)
	for k in 3:
		# Cabinet door seams.
		var x := AFT_COUNTER_X0 + 0.02 + (5.5 - AFT_COUNTER_X0 - 0.02) * float(k + 1) / 4.0
		_slab("AftCabinetSeam%d" % k, Vector3(x - 0.006, 0.14, aft - AFT_COUNTER_D + 0.035), Vector3(x + 0.006, SILL_Y - 0.04, aft - AFT_COUNTER_D + 0.045), _steel)
	# The wall unit above the aft counter: its bottom rail on the worktop,
	# its back to the wall.
	var cab: Node3D = (load(CABINET_PATH) as PackedScene).instantiate()
	cab.name = "KitchenCabinet"
	cab.rotation.y = PI
	cab.scale = Vector3.ONE * CABINET_SCALE
	cab.position = Vector3((AFT_COUNTER_X0 + 5.505) * 0.5, SILL_Y + 0.04 + CABINET_HALF.y * CABINET_SCALE,
		aft - CABINET_HALF.z * CABINET_SCALE)
	add_child(cab)
	# Painted, not chrome: the model's metal map read its cream panels as
	# bare polished metal. Keep its maps, damp the shine.
	for mi: MeshInstance3D in cab.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if src:
				var m := src.duplicate() as StandardMaterial3D
				m.metallic = 0.25
				m.roughness = 1.0
				m.metallic_specular = 0.35
				mi.set_surface_override_material(i, m)
	# The stove under the windows, and the glow of its burners.
	var stove: Node3D = (load(STOVE_PATH) as PackedScene).instantiate()
	stove.name = "Stove"
	stove.rotation.y = -PI / 2
	stove.scale = Vector3.ONE * STOVE_SCALE
	stove.position = Vector3(STOVE_AT.x, SILL_Y + 0.04 + STOVE_BOTTOM * STOVE_SCALE, STOVE_AT.y)
	add_child(stove)
	# Only the rings round the knobs and the centre display glow: the
	# stove shader adds a glow map traced at texture resolution.
	var sm := ShaderMaterial.new()
	sm.shader = load("res://ship/stove.gdshader")
	var dir := "res://ship/models/stove/"
	sm.set_shader_parameter("albedo_tex", load(dir + "stove_Image_1.jpg"))
	sm.set_shader_parameter("normal_tex", load(dir + "stove_Image_2.jpg"))
	sm.set_shader_parameter("mr_tex", load(dir + "stove_Image_0.jpg"))
	sm.set_shader_parameter("glow_tex", load(dir + "stove_glow.png"))
	for mi: MeshInstance3D in stove.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = sm
	# The user's wok on the left burner (as you face the stove), on the
	# grate, handles along the stove; in the stove's frame.
	var pan: Node3D = (load(PAN_PATH) as PackedScene).instantiate()
	pan.name = "Pan"
	pan.scale = Vector3.ONE * PAN_SCALE
	pan.rotation.y = 0.12
	pan.position = Vector3(PAN_AT.x, STOVE_GRATE_Y + PAN_BOTTOM * PAN_SCALE, PAN_AT.y)
	stove.add_child(pan)
	# The user's kettle on the right burner, its spout toward the wok.
	var kettle: Node3D = (load(KETTLE_PATH) as PackedScene).instantiate()
	kettle.name = "Kettle"
	kettle.scale = Vector3.ONE * KETTLE_SCALE
	kettle.rotation.y = -0.15
	kettle.position = Vector3(KETTLE_AT.x, STOVE_GRATE_Y + KETTLE_BOTTOM * KETTLE_SCALE, KETTLE_AT.y)
	stove.add_child(kettle)
	# A thin, round glowing ring set round each knob (in the stove's frame).
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.9, 0.35, 0.05)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(1.0, 0.36, 0.04)
	ring_mat.emission_energy_multiplier = 1.6
	for kx in STOVE_KNOBS_X:
		var tm := TorusMesh.new()
		tm.inner_radius = STOVE_KNOB_RING - 0.006
		tm.outer_radius = STOVE_KNOB_RING + 0.006
		tm.rings = 48
		tm.ring_segments = 8
		var ring := MeshInstance3D.new()
		ring.name = "KnobRing"
		ring.mesh = tm
		ring.material_override = ring_mat
		ring.rotation.x = PI / 2
		ring.position = Vector3(kx, STOVE_KNOB_Y, STOVE_KNOB_Z)
		stove.add_child(ring)
	var burn := OmniLight3D.new()
	burn.name = "StoveGlow"
	burn.light_color = Color(1.0, 0.5, 0.18)
	burn.light_energy = 0.35
	burn.omni_range = 1.1
	burn.position = Vector3(STOVE_AT.x, SILL_Y + 0.25, STOVE_AT.y)
	add_child(burn)
	# Warm light from under the cabinets onto the worktop.
	var under := OmniLight3D.new()
	under.name = "UnderCabinetLight"
	under.light_color = Color(1.0, 0.72, 0.42)
	under.light_energy = 0.7
	under.omni_range = 1.8
	under.position = Vector3((AFT_COUNTER_X0 + 5.505) * 0.5, SILL_Y + 0.45, aft - 0.3)
	add_child(under)
	# The cooking (cooking/kitchen.gd): the stove, the wok, the kettle and the
	# cupboard are used, so they stay as they are (not joined into the
	# ship's static meshes: world/static_batch.gd).
	for part: Node3D in [stove, pan, kettle, cab]:
		part.set_meta("batch_keep", true)
	if COOKING and not Engine.is_editor_hint():
		var kitchen := Kitchen.new()
		kitchen.name = "Kitchen"
		kitchen.stove = stove
		kitchen.pan = pan
		kitchen.kettle = kettle
		kitchen.cabinet = cab
		add_child(kitchen)
	# The cooking robot on its ceiling track over the window counter
	# (cooking/chefbot.gd); parked, not working yet.
	var chef := Chefbot.new()
	chef.name = "Chefbot"
	chef.position = Vector3(CHEF_TRACK_X, 0, 0)
	chef.ceiling_y = CEIL_Y
	chef.track_from = Z_RANGE.x + 0.18
	chef.track_to = Z_RANGE.y - 0.18
	add_child(chef)
	# A radio on the counter, right of the stove, playing a chiptune
	# (ship/galley_radio.gd); turned toward the galley.
	var radio := GalleyRadio.new()
	radio.name = "Radio"
	radio.position = Vector3(RADIO_AT.x, SILL_Y + 0.04, RADIO_AT.y)
	radio.rotation.y = RADIO_YAW
	add_child(radio)
	var body := StaticBody3D.new()
	body.name = "AftCounterBody"
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(5.505 - AFT_COUNTER_X0, SILL_Y + 0.04, AFT_COUNTER_D)
	cs.shape = bs
	cs.position = Vector3((AFT_COUNTER_X0 + 5.505) * 0.5, (SILL_Y + 0.04) * 0.5, aft - AFT_COUNTER_D * 0.5)
	body.add_child(cs)
	add_child(body)

	if restyle_walls:
		# Blue metal plate on the walls (the user's blue_metal_plate set:
		# corridor.gdshader surface 5, its own colour, normal, roughness).
		var kitchen := hull.get_node_or_null("Kitchen") as CSGShape3D
		var wall_mat := load("res://ship/materials/corridor_wall.tres") as ShaderMaterial
		if kitchen and wall_mat:
			var m := wall_mat.duplicate() as ShaderMaterial
			m.set_shader_parameter("surface", 5)
			kitchen.material = m
			(hull.get_node("GalleyRoom") as CSGShape3D).material = m


# ---------- counters ----------

## Coated pine (ship/pine_wood.gdshader), boards along z or along x.
func _pine(along_z: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://ship/pine_wood.gdshader")
	m.set_shader_parameter("nor_map", load("res://ship/textures/interior/pine_nor.png"))
	m.set_shader_parameter("rough_map", load("res://ship/textures/interior/pine_rough.png"))
	m.set_shader_parameter("along_z", along_z)
	return m


## A box from corner a to corner b (ship space).
func _slab(n: String, a: Vector3, b: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	var bm := BoxMesh.new()
	bm.size = (b - a).abs()
	mi.mesh = bm
	mi.material_override = mat
	mi.position = (a + b) * 0.5
	add_child(mi)
	return mi


# ---------- frames ----------

## Outward normal of the slope, in (x, y).
func _slope_out() -> Vector2:
	var d := (EXT1 - EXT0).normalized()
	return Vector2(d.y, -d.x)


## The wall's frame: u = ship z, v = y, w into the room; origin on the
## wall's interior face.
func _wall_frame() -> Transform3D:
	return Transform3D(Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)), Vector3(WALL_IN, 0, 0))


## The slope's frame: u = ship z, v up the slope, w into the room; origin at
## the foot of the slope's inner line.
func _slope_frame() -> Transform3D:
	var d := (EXT1 - EXT0).normalized()
	var n := _slope_out()
	var o := EXT0 - n * SLOPE_T
	return Transform3D(Basis(Vector3(0, 0, 1), Vector3(d.x, d.y, 0), Vector3(-n.x, -n.y, 0)), Vector3(o.x, o.y, 0))


## x where the line through a and b reaches height y.
func _line_x(a: Vector2, b: Vector2, y: float) -> float:
	return a.x + (b.x - a.x) * (y - a.y) / (b.y - a.y)


# ---------- one pane ----------

func _pane(n: String, frame: Transform3D, quad: Array, thick: float, hull: Node, to_hull: Transform3D) -> void:
	var poly := _fillet(_ccw(PackedVector2Array(quad)), CORNER_R, 4)
	# The opening: from just inside the room out past the exterior surface.
	var cut := CSGPolygon3D.new()
	cut.name = "GalleyPane" + n
	cut.polygon = poly
	cut.depth = thick + 0.4
	cut.material = _charcoal
	cut.operation = CSGShape3D.OPERATION_SUBTRACTION
	cut.transform = to_hull * frame * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.15))
	hull.add_child(cut)

	# Glass, mid-thickness, with collision.
	var gm := MeshInstance3D.new()
	gm.name = "Glass" + n
	gm.mesh = _flat(poly, -thick * 0.5)
	gm.material_override = _glass
	gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gm.transform = frame
	add_child(gm)
	var body := StaticBody3D.new()
	body.name = "GlassBody" + n
	var shape := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for p in poly:
		pts.append(Vector3(p.x, p.y, -thick * 0.5 - 0.02))
		pts.append(Vector3(p.x, p.y, -thick * 0.5 + 0.02))
	shape.points = pts
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	body.transform = frame
	add_child(body)

	# Brushed-steel bezel around the opening on the interior surface.
	var bz := MeshInstance3D.new()
	bz.name = "Bezel" + n
	bz.mesh = _bezel(poly, _fillet(_ccw(_offset(PackedVector2Array(quad), BEZEL_W)), CORNER_R + BEZEL_W, 4))
	bz.material_override = _steel
	bz.transform = frame
	add_child(bz)


# ---------- 2D helpers ----------

func _ccw(p: PackedVector2Array) -> PackedVector2Array:
	var a := 0.0
	for i in p.size():
		var q := p[(i + 1) % p.size()]
		a += p[i].x * q.y - q.x * p[i].y
	if a < 0.0:
		p.reverse()
	return p


## A convex polygon grown outward by d (edges pushed out, corners met).
func _offset(p: PackedVector2Array, d: float) -> PackedVector2Array:
	p = _ccw(p)
	var out := PackedVector2Array()
	var k := p.size()
	for i in k:
		var a := p[(i - 1 + k) % k]
		var b := p[i]
		var c := p[(i + 1) % k]
		var e0 := (b - a).normalized()
		var e1 := (c - b).normalized()
		var n0 := Vector2(e0.y, -e0.x)
		var n1 := Vector2(e1.y, -e1.x)
		var bis := (n0 + n1).normalized()
		out.append(b + bis * d / maxf(bis.dot(n0), 0.2))
	return out


## Rounds each corner of a convex CCW polygon with radius r (segs + 1
## points per corner, so polygons with the same corners match up).
func _fillet(p: PackedVector2Array, r: float, segs: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var k := p.size()
	for i in k:
		var v := p[i]
		var a := (p[(i - 1 + k) % k] - v)
		var b := (p[(i + 1) % k] - v)
		var la := a.length()
		var lb := b.length()
		a /= la
		b /= lb
		var half := acos(clampf(a.dot(b), -1.0, 1.0)) * 0.5
		var t := minf(r / tan(half), minf(la, lb) * 0.45)
		var rr := t * tan(half)
		var c := v + (a + b).normalized() * sqrt(t * t + rr * rr)
		var s := v + a * t
		var e := v + b * t
		var a0 := (s - c).angle()
		var a1 := (e - c).angle()
		var da := wrapf(a1 - a0, -PI, PI)
		for j in segs + 1:
			out.append(c + Vector2.from_angle(a0 + da * float(j) / float(segs)) * rr)
	return out


# ---------- meshes ----------

## A flat polygon at depth w (a fan; the panes are convex).
func _flat(p: PackedVector2Array, w: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3(0, 0, 1))
	var c := Vector2.ZERO
	for q in p:
		c += q
	c /= float(p.size())
	for i in p.size():
		var a := p[i]
		var b := p[(i + 1) % p.size()]
		# Clockwise seen from +w (the room): Godot's front faces.
		st.add_vertex(Vector3(c.x, c.y, w))
		st.add_vertex(Vector3(b.x, b.y, w))
		st.add_vertex(Vector3(a.x, a.y, w))
	return st.commit()


## A bezel ring between the opening (inner) and a larger outline (outer),
## standing BEZEL_D proud of the surface, with its outer edge and inner
## lip closed.
func _bezel(inner: PackedVector2Array, outer: PackedVector2Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var k := inner.size()
	var f := BEZEL_D
	for i in k:
		var j := (i + 1) % k
		var i0 := Vector3(inner[i].x, inner[i].y, f)
		var i1 := Vector3(inner[j].x, inner[j].y, f)
		var o0 := Vector3(outer[i].x, outer[i].y, f)
		var o1 := Vector3(outer[j].x, outer[j].y, f)
		_quad(st, i0, o0, o1, i1)                                     # face
		_quad(st, o0, o0 - Vector3(0, 0, f), o1 - Vector3(0, 0, f), o1)   # outer edge
		_quad(st, i1, i1 - Vector3(0, 0, f + 0.02), i0 - Vector3(0, 0, f + 0.02), i0)  # inner lip
	st.generate_normals()
	return st.commit()


## A quad a-b-c-d; the winding is set so it faces away from the polygon's
## inside for edges, and toward +w for the face (CCW outlines).
func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v in [a, b, c, a, c, d]:
		st.add_vertex(v)


## A prism along the kitchen's length from an (x, y) outline.
func _prism(n: String, outline: PackedVector2Array, mat: Material) -> CSGPolygon3D:
	var p := CSGPolygon3D.new()
	p.name = n
	p.polygon = outline
	p.depth = Z_RANGE.y - Z_RANGE.x
	p.material = mat
	# CSGPolygon3D extrudes toward -Z from its origin.
	p.position.z = Z_RANGE.y
	return p
