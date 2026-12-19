extends SceneTree

## Makes ship/models/notebook/hale_note_page.res: a thin sheet that lies on
## the notebook's right-hand page, following its curve, for Hale's
## handwriting (ship/hale_notebook.gd draws the writing onto it).
##   godot --headless --path . --script tools/make_hale_note_mesh.gd
##
## The notebook model (Meshy) lies open in its XY plane, pages facing +Z,
## 1.9 x 1.36. Its pages curve up toward the spine, so the sheet takes the
## page's height at each point (the highest model vertex there) and sits a
## hair above it. UVs run across the page: u left to right, v top (+Y) down.

const MODEL := "res://ship/models/notebook/notebook.glb"
const OUT := "res://ship/models/notebook/hale_note_page.res"
## The right-hand page's writing area (model units).
const X0 := 0.04
const X1 := 0.92
const Y_TOP := 0.62
const Y_BOT := -0.62
const LIFT := 0.004
const GRID := Vector2i(44, 62)
## The height map's resolution over the whole spread.
const HM := Vector2i(950, 680)


func _initialize() -> void:
	var sc: Node = (load(MODEL) as PackedScene).instantiate()
	var mi := sc.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var v: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var hm := PackedFloat32Array()
	hm.resize(HM.x * HM.y)
	hm.fill(-9.0)
	for p in v:
		var x := int((p.x + 0.95) / 1.9 * HM.x)
		var y := int((0.68 - p.y) / 1.36 * HM.y)
		if x >= 0 and x < HM.x and y >= 0 and y < HM.y:
			hm[y * HM.x + x] = maxf(hm[y * HM.x + x], p.z)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in GRID.y + 1:
		for i in GRID.x + 1:
			var u := float(i) / GRID.x
			var w := float(j) / GRID.y
			var x := lerpf(X0, X1, u)
			var y := lerpf(Y_TOP, Y_BOT, w)
			st.set_uv(Vector2(u, w))
			st.add_vertex(Vector3(x, y, _height(hm, x, y) + LIFT))
	for j in GRID.y:
		for i in GRID.x:
			var a := j * (GRID.x + 1) + i
			var b := a + 1
			var c := a + GRID.x + 1
			var d := c + 1
			# Facing +Z (Godot's front faces wind clockwise seen from the front).
			for k in [a, b, c, b, d, c]:
				st.add_index(k)
	st.generate_normals()
	var mesh := st.commit()
	ResourceSaver.save(mesh, OUT)
	print("saved ", OUT, " ", mesh.get_aabb(), " normal ", (mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL] as PackedVector3Array)[0])
	quit()


## The page's height at (x, y): the highest vertex within a few pixels (the
## model's vertices don't cover every pixel of the map).
func _height(hm: PackedFloat32Array, x: float, y: float) -> float:
	var cx := int((x + 0.95) / 1.9 * HM.x)
	var cy := int((0.68 - y) / 1.36 * HM.y)
	for r in [2, 4, 8]:
		var best := -9.0
		for yy in range(cy - r, cy + r + 1):
			for xx in range(cx - r, cx + r + 1):
				if xx >= 0 and xx < HM.x and yy >= 0 and yy < HM.y:
					best = maxf(best, hm[yy * HM.x + xx])
		if best > -9.0:
			return best
	return 0.0
