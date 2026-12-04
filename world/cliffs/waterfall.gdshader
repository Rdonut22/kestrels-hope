shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

// The waterfall's falling water (world/cliffs/waterfall.gd): the core
// curtain (veil = 0) and the thin spray around it (veil = 1).
// UV.x runs across the fall (-1..1), UV.y is time of flight (seconds since
// the brink). Everything is drawn in "fall space": a pattern at (u, tau)
// moved along at one second per second (tau - TIME) rides with the water,
// so it speeds up and stretches out down the fall just as the water does.
// Near the brink the water is a smooth, glassy tongue (dark, clear, with
// light catching its ripples); within a second the air tears it white, its
// edges fray, gaps open and it falls as streaming clumps; lowest down it is
// mostly spray. world_tint is set by world/day_night.gd.

uniform float fall_time = 4.4;
uniform float veil = 0.0;
uniform vec3 clear_water : source_color = vec3(0.2, 0.27, 0.22);
uniform vec3 glint : source_color = vec3(0.75, 0.85, 0.88);
uniform vec3 white_water : source_color = vec3(0.93, 0.96, 0.98);
uniform vec3 shade : source_color = vec3(0.6, 0.68, 0.74);
uniform vec3 world_tint : source_color = vec3(1.0);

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

void fragment() {
	float u = UV.x;
	float tau = UV.y;
	float ph = tau - TIME;
	float k = tau / fall_time;
	// Clear at the brink, white within about a second.
	float aer = smoothstep(0.08, 1.1, tau);
	// Streaks along the fall: fine and coarse, carried down with the water.
	float s1 = noise(vec2(u * 7.0, ph * 1.6));
	float s2 = noise(vec2(u * 19.0 + 7.0, ph * 4.0));
	float s3 = noise(vec2(u * 45.0 + 2.0, ph * 9.0));
	float streak = s1 * 0.5 + s2 * 0.32 + s3 * 0.18;
	// Clumps falling as heads with trailing tails ("horsetails").
	float clump = noise(vec2(u * 4.0 + 11.0, ph * 3.0));
	// Frayed edges, raggeder further down.
	float ragged = (noise(vec2(u * 3.0, ph * 2.5)) - 0.5) * (0.15 + 0.55 * aer);
	float edge = 1.0 - smoothstep(0.55 - 0.3 * aer, 1.0, abs(u) + ragged);

	vec3 col;
	float alpha;
	if (veil < 0.5) {
		// The glassy tongue: dark clear water, glinting along its ripples.
		float rip = smoothstep(0.55, 0.8, s2);
		vec3 glass = mix(clear_water, glint, rip * 0.6 + 0.15 * s1);
		// The white water, shaded in its folds.
		vec3 white = mix(shade, white_water, smoothstep(0.3, 0.75, streak));
		col = mix(glass, white, aer * smoothstep(0.25, 0.55, streak + 0.3 * aer));
		// Gaps open lower down, between the clumps.
		float solid = smoothstep(0.2, 0.5, streak * 0.7 + clump * 0.5 + 0.35 * (1.0 - k));
		alpha = mix(0.88, 0.95 * solid, aer) * edge;
		// Lowest down it is mostly spray.
		alpha *= mix(1.0, 0.55, smoothstep(0.65, 1.0, k));
	} else {
		// The spray veil: faint, streaky mist around the core, thickest
		// lower down where the water has broken up.
		col = mix(shade, white_water, 0.6 + 0.4 * s1);
		float wisps = smoothstep(0.35, 0.8, s1 * 0.6 + s3 * 0.4);
		alpha = wisps * edge * smoothstep(0.3, 1.8, tau) * mix(0.18, 0.4, k);
	}
	// The very top edge (where it leaves the creek) blends in.
	alpha *= smoothstep(0.0, 0.06, tau);
	ALBEDO = col * world_tint;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
