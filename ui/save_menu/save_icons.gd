class_name SaveIcons
extends RefCounted

## Small line icons for the save/load screen, drawn in a unit square scaled
## to `r`: the place icons (ship, compass), calendar, clock, floppy disc and
## the kestrel logo.


static func draw(ci: CanvasItem, kind: String, r: Rect2, col: Color, w: float) -> void:
	var f := func(x: float, y: float) -> Vector2: return r.position + Vector2(x, y) * r.size
	match kind:
		"ship":
			# The Kestrel side on: a long hull with the cockpit at the front
			# (right), the tall swept fin, an engine pod slung underneath.
			ci.draw_colored_polygon(PackedVector2Array([f.call(0.0, 0.5), f.call(0.08, 0.4), f.call(0.74, 0.38),
					f.call(0.9, 0.44), f.call(1.0, 0.56), f.call(0.9, 0.64), f.call(0.08, 0.64)]), col)
			ci.draw_colored_polygon(PackedVector2Array([f.call(0.36, 0.38), f.call(0.6, 0.0), f.call(0.68, 0.38)]), col)
			ci.draw_colored_polygon(PackedVector2Array([f.call(0.06, 0.7), f.call(0.4, 0.7), f.call(0.44, 0.8),
					f.call(0.4, 0.92), f.call(0.06, 0.92), f.call(0.02, 0.81)]), col)
			# The cockpit window, cut out.
			ci.draw_line(f.call(0.8, 0.46), f.call(0.93, 0.53), Color(0.1, 0.04, 0.0), maxf(1.0, w * 0.8))
		"compass":
			ci.draw_arc(r.get_center(), r.size.x * 0.45, 0, TAU, 32, col, w, true)
			ci.draw_colored_polygon(PackedVector2Array([f.call(0.5, 0.12), f.call(0.6, 0.5), f.call(0.5, 0.88), f.call(0.4, 0.5)]), col)
		"calendar":
			ci.draw_rect(Rect2(f.call(0.08, 0.2), r.size * Vector2(0.84, 0.72)), col, false, w)
			ci.draw_line(f.call(0.08, 0.4), f.call(0.92, 0.4), col, w)
			ci.draw_line(f.call(0.3, 0.06), f.call(0.3, 0.28), col, w)
			ci.draw_line(f.call(0.7, 0.06), f.call(0.7, 0.28), col, w)
			for y in [0.56, 0.76]:
				for x in [0.3, 0.5, 0.7]:
					ci.draw_rect(Rect2(f.call(x - 0.05, y - 0.05), r.size * 0.1), col)
		"clock":
			ci.draw_arc(r.get_center(), r.size.x * 0.44, 0, TAU, 32, col, w, true)
			ci.draw_line(f.call(0.5, 0.5), f.call(0.5, 0.24), col, w)
			ci.draw_line(f.call(0.5, 0.5), f.call(0.68, 0.6), col, w)
		"floppy":
			var body := ChamferStyle.points(Rect2(f.call(0.08, 0.06), r.size * 0.86), Vector4(0, r.size.x * 0.16, 0, 0))
			ci.draw_polyline(ChamferStyle.closed(body), col, w, true)
			ci.draw_rect(Rect2(f.call(0.28, 0.06), r.size * Vector2(0.4, 0.28)), col, false, w)
			ci.draw_rect(Rect2(f.call(0.22, 0.52), r.size * Vector2(0.56, 0.4)), col, false, w)
		"bird":
			# A kestrel in flight, wings raised, heading right.
			ci.draw_colored_polygon(PackedVector2Array([f.call(0.0, 0.86), f.call(0.3, 0.64), f.call(0.36, 0.3),
					f.call(0.58, 0.02), f.call(0.56, 0.46), f.call(0.78, 0.36), f.call(1.0, 0.42),
					f.call(0.82, 0.5), f.call(0.6, 0.66), f.call(0.36, 0.78), f.call(0.14, 0.98)]), col)


## A save's date and time as ["Dec 14, 2026", "11:41 PM"], from
## "YYYY-MM-DD HH:MM:SS".
static func nice_when(s: String) -> PackedStringArray:
	const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	var parts := s.replace("T", " ").split(" ")
	if parts.size() < 2:
		return PackedStringArray([s, ""])
	var d := parts[0].split("-")
	var t := parts[1].split(":")
	if d.size() < 3 or t.size() < 2:
		return PackedStringArray([s, ""])
	var hr := int(t[0])
	var h12 := 12 if hr % 12 == 0 else hr % 12
	return PackedStringArray(["%s %d, %s" % [MONTHS[clampi(int(d[1]) - 1, 0, 11)], int(d[2]), d[0]],
			"%d:%s %s" % [h12, t[1], "AM" if hr < 12 else "PM"]])


## Play time as "5h 32m" (or "12m" under an hour).
static func nice_play(seconds: float) -> String:
	var m := int(seconds / 60.0)
	if m < 60:
		return "%dm" % m
	return "%dh %02dm" % [int(m / 60.0), m % 60]
