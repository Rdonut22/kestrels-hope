// One raindrop landing (world/storm/storm.gd places them where rays from
// the sky hit the ground near the player, in a MultiMesh): a ring of water
// spreading on the surface and a crown of droplets thrown up and falling
// back, over about a third of a second. The quad stands upright and turns
// to the camera; INSTANCE_CUSTOM.x is the moment it landed (the storm's
// own clock, `now`), .y and .z its random numbers.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;

uniform float now = 0.0;
uniform float life = 0.34;
uniform vec3 color : source_color = vec3(0.7, 0.74, 0.8);
uniform float opacity = 0.55;

varying float v_age;
varying vec2 v_rnd;

void vertex() {
	v_age = (now - INSTANCE_CUSTOM.x) / life;
	v_rnd = INSTANCE_CUSTOM.yz;
	// Billboard round the vertical axis.
	vec3 cam = (INV_VIEW_MATRIX[3]).xyz;
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 f = cam - origin;
	f.y = 0.0;
	f = length(f) > 1e-3 ? normalize(f) : vec3(0.0, 0.0, 1.0);
	vec3 r = vec3(f.z, 0.0, -f.x);
	float s = length(MODEL_MATRIX[0].xyz);   // the instance's scale (its size)
	vec3 world = origin + r * VERTEX.x * s + vec3(0.0, 1.0, 0.0) * VERTEX.y * s;
	if (v_age < 0.0 || v_age > 1.0) {
		world = origin;
	}
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	// UV: x 0..1 across, y 0..1 bottom to top (QuadMesh UV is top-down).
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float a = clamp(v_age, 0.0, 1.0);
	float m = 0.0;
	// The ring on the ground, seen edge-on: a thin flattened ellipse.
	float ring_r = 0.15 + 0.75 * sqrt(a);
	float e = length(vec2(p.x / ring_r, (p.y - 0.04) / (ring_r * 0.12)));
	m = max(m, smoothstep(0.25, 0.0, abs(e - 1.0)) * (1.0 - a));
	// The crown: droplets flung out and up, falling back.
	for (int i = 0; i < 5; i++) {
		float fi = float(i);
		float k = fi / 4.0 * 2.0 - 1.0 + (fract(v_rnd.x * 13.0 + fi * 0.37) - 0.5) * 0.3;
		float hgt = 0.45 + 0.5 * fract(v_rnd.y * 7.0 + fi * 0.61);
		vec2 c = vec2(k * 0.85 * a, 0.04 + 4.0 * hgt * a * (1.0 - a) * 0.6);
		float rr = 0.07 * (1.0 - 0.5 * a);
		m = max(m, smoothstep(rr, rr * 0.4, length((p - c) * vec2(1.0, 0.8))));
	}
	ALBEDO = color;
	ALPHA = m * opacity * (1.0 - a * a);
	if (ALPHA < 0.01) {
		discard;
	}
}
