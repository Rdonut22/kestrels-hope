class_name CeilingTiles
extends Node3D

## The ship's ceilings: the user's ceiling panel (Meshy, full model and
## textures, ship/models/ceiling_panel/) tiled across every flat room
## ceiling, flat back up against the ceiling slab (y 2.98), its frames,
## bays and light slots facing down. Each room is covered exactly: its tiles
## are sized to fit it (about TILE m square). The cockpit canopy and the
## round lounge have curved ceilings of their own and are left as they are.
##
## Godot's own distance versions of the mesh (LODs, from the import) draw
## the far tiles lighter; up close each tile is the full model.
## The ceiling lights (ship/ceiling_light.gd) hang from the panels' face,
## FACE_Y. Built at runtime: a saved scene holds only this node.
##
## crashed: the wreck, where the tile over the fallen panel (on the deck by
## engineering) is missing.

@export var crashed := false

const MODEL := "res://ship/models/ceiling_panel/ceiling_panel.glb"
## Model units: 1.9 square in X and Z, flat back at y +0.048, frames down
## to y -0.056.
const MODEL_SIZE := 1.9
const MODEL_TOP := 0.048
const MODEL_DEPTH := 0.104
## Where the panels' backs sit, and how big a tile is meant to be.
const CEILING_Y := 2.975
const TILE := 1.45
const DEPTH := MODEL_DEPTH * TILE / MODEL_SIZE
## The panels' lowest face: what the ceiling lights hang from.
const FACE_Y := CEILING_Y - DEPTH
## Flat-ceilinged rooms (ship space, x0, x1, z0, z1; tools/build_scenes.gd).
const ROOMS := {
	"Corridor": [-2.3, 2.0, -5.6, 9.2],
	"Kitchen": [2.4, 5.6, -6.8, -3.4],
	"CockpitPassage": [2.4, 5.6, -8.6, -6.8],
	"Quarters": [-2.6, 1.8, -9.6, -5.9],
	"Bathroom": [-6.0, -2.6, -4.4, -1.6],
	"Engineering": [-6.3, -2.6, -1.3, 3.4],
	"Gunner": [-7.4, -2.6, 3.7, 7.3],
}
## The wreck's fallen panel came from here (tools/build_scenes.gd
## FallenPanel, on the deck at x 0.9, z -0.6).
const FALLEN := Vector2(0.9, -0.6)


func _ready() -> void:
	var scene := load(MODEL) as PackedScene
	var mats := {}
	for room in ROOMS:
		var r: Array = ROOMS[room]
		var w: float = r[1] - r[0]
		var d: float = r[3] - r[2]
		var nx := maxi(1, roundi(w / TILE))
		var nz := maxi(1, roundi(d / TILE))
		var sx := w / nx
		var sz := d / nz
		for ix in nx:
			for iz in nz:
				var c := Vector2(r[0] + (ix + 0.5) * sx, r[2] + (iz + 0.5) * sz)
				if crashed and room == "Corridor" and absf(c.x - FALLEN.x) < sx * 0.5 and absf(c.y - FALLEN.y) < sz * 0.5:
					continue
				var tile: Node3D = scene.instantiate()
				tile.name = "%s%d_%d" % [room, ix, iz]
				var k := TILE / MODEL_SIZE
				tile.transform = Transform3D(Basis.from_scale(Vector3(sx / MODEL_SIZE, k, sz / MODEL_SIZE)),
					Vector3(c.x, CEILING_Y - MODEL_TOP * k, c.y))
				add_child(tile)
				for mi in tile.find_children("*", "MeshInstance3D", true, false):
					_finish(mi as MeshInstance3D, mats)


## Shared materials (one per surface), and no shadows: the hull above
## already shades the rooms, and a shadow pass over the full panels would
## cost a lot for nothing.
func _finish(m: MeshInstance3D, mats: Dictionary) -> void:
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for s in m.mesh.get_surface_count():
		if not mats.has(s):
			var src := m.mesh.surface_get_material(s) as StandardMaterial3D
			if src == null:
				mats[s] = null
				continue
			var mat := src.duplicate() as StandardMaterial3D
			# Meshy marks it all fully metallic: in a dim room that shows the
			# sky's reflection as a flat sheen over its painted detail.
			mat.metallic = minf(mat.metallic, 0.35)
			mats[s] = mat
		if mats[s]:
			m.set_surface_override_material(s, mats[s])
