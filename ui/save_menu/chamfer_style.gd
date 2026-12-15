class_name ChamferStyle
extends StyleBox

## A panel with cut corners, an amber outline and an optional soft glow: the
## look of the save/load screen (ui/save_menu/save_screen.gd). Usable as any
## Control's StyleBox; points() gives the same outline for custom drawing.

var fill := Color.TRANSPARENT
var line := Color.WHITE
var width := 1.5
## Corner cuts in pixels: top-left, top-right, bottom-right, bottom-left.
var cuts := Vector4(8, 8, 8, 8)
## Width of the glow round the outline (0: none).
var glow := 0.0


func _init(fill_color := Color.TRANSPARENT, line_color := Color.WHITE, line_width := 1.5, corner_cuts := Vector4(8, 8, 8, 8), glow_width := 0.0) -> void:
	fill = fill_color
	line = line_color
	width = line_width
	cuts = corner_cuts
	glow = glow_width


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	var pts := points(rect.grow(-width * 0.5), cuts)
	if fill.a > 0.0:
		RenderingServer.canvas_item_add_polygon(to_canvas_item, pts, PackedColorArray([fill]))
	var loop := closed(pts)
	if glow > 0.0:
		RenderingServer.canvas_item_add_polyline(to_canvas_item, loop, PackedColorArray([Color(line, line.a * 0.1)]), glow * 2.0, true)
		RenderingServer.canvas_item_add_polyline(to_canvas_item, loop, PackedColorArray([Color(line, line.a * 0.25)]), glow, true)
	RenderingServer.canvas_item_add_polyline(to_canvas_item, loop, PackedColorArray([line]), width, true)


## The outline of a rectangle with its corners cut (clockwise from top-left).
static func points(r: Rect2, c: Vector4) -> PackedVector2Array:
	var a := r.position
	var b := r.end
	var p := PackedVector2Array()
	if c.x > 0.0:
		p.append(Vector2(a.x, a.y + c.x))
		p.append(Vector2(a.x + c.x, a.y))
	else:
		p.append(a)
	if c.y > 0.0:
		p.append(Vector2(b.x - c.y, a.y))
		p.append(Vector2(b.x, a.y + c.y))
	else:
		p.append(Vector2(b.x, a.y))
	if c.z > 0.0:
		p.append(Vector2(b.x, b.y - c.z))
		p.append(Vector2(b.x - c.z, b.y))
	else:
		p.append(b)
	if c.w > 0.0:
		p.append(Vector2(a.x + c.w, b.y))
		p.append(Vector2(a.x, b.y - c.w))
	else:
		p.append(Vector2(a.x, b.y))
	return p


## The same points with the first repeated at the end, for an outline.
static func closed(pts: PackedVector2Array) -> PackedVector2Array:
	var loop := pts.duplicate()
	loop.append(pts[0])
	return loop
