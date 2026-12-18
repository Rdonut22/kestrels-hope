// Falling rain (world/storm/storm.gd builds the mesh): thousands of thin
// streaks, each a quad whose corner is in UV (x -1..1 across, y 0..1 along)
// and whose own random numbers are in UV2 and COLOR.rg. Everything moves
// here: each drop falls through a box of air that wraps round the camera,
// so the rain stays put in the world as you walk through it and there's
// always rain around you. Streaks are stretched along their fall (as a
// camera's shutter sees them) and turned to face the eye; far ones get
// wider and fainter so they don't flicker. Drops inside the ship's hull
// box are hidden (no rain in the cabin).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled;

// Share of the drops shown (the storm's strength).
uniform float amount : hint_range(0.0, 1.0) = 1.0;
uniform vec3 box = vec3(34.0, 22.0, 34.0);
uniform vec2 wind = vec2(1.4, 0.5);
uniform float fall_speed = 9.0;
uniform float streak_length = 0.5;
uniform vec3 color : source_color = vec3(0.62, 0.66, 0.72);
uniform float opacity = 0.3;
uniform mat4 ship_inv;
uniform vec3 ship_min = vec3(1e6);
uniform vec3 ship_max = vec3(-1e6);

varying float v_alpha;
varying vec2 v_corner;

void vertex() {
	vec4 rnd = vec4(UV2, COLOR.r, COLOR.g);
	v_corner = UV;
	float sp = fall_speed * (0.8 + 0.4 * rnd.w);
	vec3 vel = vec3(wind.x * (0.8 + 0.4 * rnd.z), -sp, wind.y);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 p = rnd.xyz * box + vel * TIME;
	p = mod(p - cam + box * 0.5, box) - box * 0.5 + cam;
	vec3 axis = normalize(vel);
	vec3 to_cam = cam - p;
	float dist = length(to_cam);
	vec3 side = normalize(cross(axis, to_cam / max(dist, 1e-3)));
	// At least about a pixel wide, fainter as it widens.
	float width = max(0.004, dist * 0.0009);
	float a = opacity * clamp(0.006 / width, 0.2, 1.0);
	a *= smoothstep(0.5, 1.6, dist) * (1.0 - smoothstep(box.x * 0.32, box.x * 0.48, dist));
	a *= step(fract(rnd.x * 7.31 + rnd.y * 3.17), amount);
	vec3 lp = (ship_inv * vec4(p, 1.0)).xyz;
	if (all(greaterThan(lp, ship_min)) && all(lessThan(lp, ship_max))) {
		a = 0.0;
	}
	v_alpha = a;
	float len = streak_length * (sp / fall_speed);
	vec3 world = p + axis * (UV.y - 0.5) * len + side * UV.x * width * float(a > 0.0);
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float across = 1.0 - v_corner.x * v_corner.x;
	float along = sin(v_corner.y * PI);
	ALBEDO = color;
	ALPHA = v_alpha * across * along;
	if (ALPHA < 0.003) {
		discard;
	}
}
