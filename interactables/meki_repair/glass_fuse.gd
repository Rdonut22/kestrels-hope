class_name GlassFuse
extends Node3D

## A glass fuse lying along X, 46 mm long: brass caps on a glass tube with a
## fine wire through it. `burnt`: the wire melted through into beads, the
## glass smoked nearly black, the caps blued with heat.

const LENGTH := 0.046
const CAP_R := 0.0064
const GLASS_R := 0.0056

var burnt := false


func _init(is_burnt := false) -> void:
	burnt = is_burnt
	name = "FuseBurnt" if burnt else "FuseNew"


func _ready() -> void:
	if get_child_count() > 0:
		return
	var mats := {
		"Cap": RepairParts.aged(Color(0.24, 0.19, 0.15) if burnt else Color(0.62, 0.49, 0.27), 1.0, 0.5 if burnt else 0.36,
			{"rust": 0.35 if burnt else 0.05, "grime": 0.75 if burnt else 0.12, "tone": Color(0.12, 0.12, 0.17)}),
		"Wire": RepairParts.aged(Color(0.1, 0.09, 0.085) if burnt else Color(0.72, 0.7, 0.66), 0.8, 0.45, {"rust": 0.0, "grime": 0.0}),
		"Char": RepairParts.aged(Color(0.012, 0.010, 0.009), 0.0, 0.95, {"rust": 0.0, "grime": 0.2}),
	}
	var k := RepairParts.Kit.new()
	var h := LENGTH * 0.5
	for s: float in [-1.0, 1.0]:
		var x := Basis(Vector3.UP, PI * 0.5 * s)   # +Z out of this end
		Hardware.lathe(k.on("Cap"), [Vector2(0, h), Vector2(CAP_R - 0.0009, h), Vector2(CAP_R, h - 0.0009), Vector2(CAP_R, h - 0.0009),
			Vector2(CAP_R, h - 0.0088), Vector2(CAP_R, h - 0.0088), Vector2(GLASS_R, h - 0.0094)], 24, Transform3D(x, Vector3.ZERO))
	if burnt:
		# What's left of the wire: two drooping stubs, beads where it parted.
		RepairParts.wire(k.on("Wire"), [Vector3(-0.015, 0, 0), Vector3(-0.009, -0.0004, 0.0002), Vector3(-0.0045, -0.0022, 0.0006)], 0.00045)
		RepairParts.wire(k.on("Wire"), [Vector3(0.015, 0, 0), Vector3(0.0105, -0.0003, 0), Vector3(0.0072, -0.0016, 0.0004)], 0.00045)
		for b: Vector3 in [Vector3(-0.0045, -0.0024, 0.0006), Vector3(0.0072, -0.0018, 0.0004)]:
			RepairParts.rod(k.on("Wire"), b - Vector3(0.0008, 0, 0), b + Vector3(0.0008, 0, 0), 0.0009, 8)
		# Burst metal plated on the inside of the glass, in flakes.
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for i in 46:
			var a := rng.randf() * TAU
			var at := Vector3(rng.randfn(0.001, 0.0052), 0, 0).clampf(-0.0125, 0.0125)
			var out := Vector3(0, sin(a), cos(a))
			var side := Vector3.RIGHT.rotated(out, rng.randf() * TAU) * rng.randf_range(0.0007, 0.0021)
			var up := out.cross(side) * rng.randf_range(0.5, 0.9)
			var c := at + out * (GLASS_R - 0.0004)
			for t in 5:
				var a0 := TAU * t / 5.0
				var a1 := TAU * (t + 1) / 5.0
				k.on("Char").tri(c, c + side * cos(a0) + up * sin(a0), c + side * cos(a1) + up * sin(a1), out, out, out, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, out)
	else:
		RepairParts.wire(k.on("Wire"), [Vector3(-0.015, 0, 0), Vector3(-0.005, 0.0005, 0), Vector3(0.005, 0.0004, 0), Vector3(0.015, 0, 0)], 0.0004)
	k.commit(self, "Fuse", mats)
	var glass := MeshInstance3D.new()
	glass.name = "Glass"
	var tube := CylinderMesh.new()
	tube.top_radius = GLASS_R
	tube.bottom_radius = GLASS_R
	tube.height = LENGTH - 0.017
	tube.radial_segments = 24
	tube.rings = 1
	tube.cap_top = false
	tube.cap_bottom = false
	glass.mesh = tube
	glass.rotation.z = PI * 0.5
	var gm := StandardMaterial3D.new()
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.albedo_color = Color(0.035, 0.022, 0.014, 0.74) if burnt else Color(0.72, 0.82, 0.84, 0.2)
	gm.roughness = 0.35 if burnt else 0.06
	gm.metallic_specular = 0.7
	glass.material_override = gm
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glass)
