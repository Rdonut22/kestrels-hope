shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;

// The creek's water (world/creek/creek.gd): shallow and clear over its bed,
// tinted green-brown and darker towards the middle, with ripples flowing
// downstream (UV.y is metres downstream, UV.x 0..1 across) and soft edges
// where it slides under the banks.

uniform vec4 shallow : source_color = vec4(0.32, 0.36, 0.26, 0.22);
uniform vec4 deep : source_color = vec4(0.1, 0.16, 0.13, 0.55);
// How fast the water runs (metres a second) and the ripples' size.
uniform float flow = 0.7;
uniform float ripple_scale = 0.9;
uniform float ripple_strength = 0.35;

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

float ripples(vec2 p) {
	return noise(p) * 0.6 + noise(p * 2.3 + 7.1) * 0.3 + noise(p * 5.1 - 3.7) * 0.1;
}

void fragment() {
	// Across the creek: 0 at the middle, 1 at the ribbon's edges.
	float across = abs(UV.x - 0.5) * 2.0;
	// The water's surface, in metres: across (12 m wide ribbon) and down.
	vec2 p = vec2((UV.x - 0.5) * 12.0, UV.y);
	vec2 a = p / ripple_scale + vec2(0.0, -TIME * flow / ripple_scale);
	vec2 b = p / (ripple_scale * 1.7) + vec2(3.1, -TIME * flow * 0.8 / (ripple_scale * 1.7));
	float e = 0.08;
	float h = ripples(a) + ripples(b) * 0.7;
	float hx = ripples(a + vec2(e, 0.0)) + ripples(b + vec2(e, 0.0)) * 0.7;
	float hy = ripples(a + vec2(0.0, e)) + ripples(b + vec2(0.0, e)) * 0.7;
	vec3 n = normalize(vec3((h - hx) * ripple_strength / e * 0.1, 1.0, (h - hy) * ripple_strength / e * 0.1));
	NORMAL = (VIEW_MATRIX * vec4(n, 0.0)).xyz;
	float mid = 1.0 - smoothstep(0.0, 0.45, across);
	vec4 c = mix(shallow, deep, mid);
	ALBEDO = c.rgb;
	ROUGHNESS = 0.08;
	METALLIC = 0.0;
	SPECULAR = 0.6;
	// Fresnel: more sky glint at a glance.
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALPHA = clamp(c.a + fres * 0.35, 0.0, 0.9) * (1.0 - smoothstep(0.8, 1.0, across));
}
