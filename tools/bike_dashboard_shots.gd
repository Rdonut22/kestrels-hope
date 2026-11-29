extends SceneTree

## Renders the hoverbike dashboard (world/vehicles/dashboard/
## bike_dashboard.gd) in each of its states, with made-up PREVIEW readings
## (the bike itself has no battery, damage or heat systems yet), one PNG
## each and a contact sheet.
##   godot --path . -s tools/bike_dashboard_shots.gd -- <out_dir>

const CASES := [
	["1_live_today", {"speed": 47.0}],
	["2_normal", {"speed": 48.0, "charge": 0.78, "range": 12.4, "cond": 1.0}],
	["3_low_battery", {"speed": 31.0, "charge": 0.2, "range": 3.1, "cond": 0.95}],
	["4_critical_power", {"speed": 14.0, "charge": 0.07, "range": 0.9, "cond": 0.95}],
	["5_charging", {"speed": 0.0, "charge": 0.55, "range": 7.6, "cond": 1.0, "charging": true}],
	["6_charge_complete", {"speed": 0.0, "charge": 1.0, "range": 15.0, "cond": 1.0, "charging": true}],
	["7_depleted", {"speed": 0.0, "charge": 0.0, "range": 0.0, "cond": 0.95}],
	["8_repair_required", {"speed": 22.0, "charge": 0.7, "range": 10.0, "cond": 0.22}],
	["9_overheating", {"speed": 60.0, "charge": 0.6, "range": 8.8, "cond": 0.9, "hot": true}],
	["a_high_winds_alert", {"speed": 35.0, "alert": "HIGH WINDS"}],
	["b_starting", {"speed": 0.0, "starting": true}],
]


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://dash_shots"
	DirAccess.make_dir_recursive_absolute(out)
	var vp := SubViewport.new()
	vp.size = Vector2i(800, 474)
	vp.size_2d_override = Vector2i(BikeDashboard.DESIGN)
	vp.size_2d_override_stretch = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(vp)
	var sheet := Image.create(1600, 474 * 6, false, Image.FORMAT_RGBA8)
	var k := 0
	for c: Array in CASES:
		var d: Dictionary = c[1]
		var dash := BikeDashboard.new()
		vp.add_child(dash)
		var t := BikeTelemetry.new()
		t.powered = true
		t.starting = d.get("starting", false)
		t.speed_kmh = d.get("speed", 0.0)
		t.charge = d.get("charge", BikeTelemetry.NO_DATA)
		t.range_km = d.get("range", BikeTelemetry.NO_DATA)
		t.condition = d.get("cond", BikeTelemetry.NO_DATA)
		t.charging = d.get("charging", false)
		t.overheating = d.get("hot", false)
		if d.has("alert"):
			dash.push_alert(&"weather", d["alert"], 50)
		for i in 75:
			dash.show_telemetry(t)
			await process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		img.save_png(out.path_join(c[0] + ".png"))
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i((k % 2) * 800, (k / 2) * 474))
		k += 1
		dash.free()
	sheet.save_png(out.path_join("sheet.png"))
	quit()
