shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

// The mist rising where the waterfall lands (world/cliffs/waterfall.gd's
// particles): each puff a soft, billowing, camera-facing cloud, faded in
// and out by its particle colour's alpha. world_tint is set by
// world/day_night.gd.

uniform vec3 mist : source_color = vec3(0.88, 0.92, 0.94);
uniform float strength = 0.55;
uniform vec3 world_tint : source_color = vec3(1.0);

varying float seed;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	// Facing the camera, keeping the particle's size.
	float s = length(MODEL_MATRIX[0].xyz);
	mat4 face = mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * face;
	seed = hash(vec2(float(INSTANCE_ID), 1.7));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	vec2 q = UV * 3.0 + vec2(seed * 17.0, seed * 5.0 + TIME * 0.05);
	float billow = noise(q) * 0.6 + noise(q * 2.3) * 0.4;
	float a = (1.0 - smoothstep(0.2, 1.0, r + (billow - 0.5) * 0.5)) * (0.6 + 0.4 * billow);
	ALBEDO = mist * (0.85 + 0.15 * billow) * world_tint;
	ALPHA = clamp(a * strength * COLOR.a, 0.0, 1.0);
}
