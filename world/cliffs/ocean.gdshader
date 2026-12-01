shader_type spatial;
render_mode fog_disabled, cull_back, specular_schlick_ggx;

// The ocean below the sea cliffs (world/cliffs/cliffs.gd): deep blue-grey
// water with rolling swell and fine ripples, a sun glint, and its own haze
// that thickens to the horizon (it skips the scene's depth fog, which ends
// at 90 m and would hide it; the haze colour follows the fog's).

uniform vec3 deep : source_color = vec3(0.04, 0.11, 0.15);
uniform vec3 shallow : source_color = vec3(0.1, 0.22, 0.25);
uniform vec3 haze : source_color = vec3(0.52, 0.7, 0.66);
// Haze: none within haze_near metres, thickest (haze_max) by haze_far.
uniform float haze_near = 60.0;
uniform float haze_far = 2600.0;
uniform float haze_max = 0.92;
uniform float swell_speed = 0.06;

varying vec3 wpos;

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

float waves(vec2 p, float t) {
	float h = noise(p * 0.02 + vec2(t * swell_speed, t * swell_speed * 0.6)) * 1.0;
	h += noise(p * 0.07 - vec2(t * 0.11, -t * 0.05)) * 0.45;
	h += noise(p * 0.3 + vec2(t * 0.35, t * 0.2)) * 0.15;
	h += noise(p * 1.1 - vec2(t * 0.6, t * 0.4)) * 0.05;
	return h;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float t = TIME;
	float e = 0.6;
	float h = waves(p, t);
	float hx = waves(p + vec2(e, 0.0), t);
	float hz = waves(p + vec2(0.0, e), t);
	vec3 n = normalize(vec3((h - hx) * 2.2, 1.0, (h - hz) * 2.2));
	NORMAL = (VIEW_MATRIX * vec4(n, 0.0)).xyz;
	float dist = length(wpos - (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
	vec3 col = mix(deep, shallow, clamp(h * 0.6, 0.0, 1.0));
	float fog = haze_max * smoothstep(haze_near, haze_far, dist);
	ALBEDO = mix(col, haze, fog);
	ROUGHNESS = mix(0.12, 0.6, fog);
	SPECULAR = 0.5 * (1.0 - fog);
	// The hazy distance glows a little on its own, like the sky behind it.
	EMISSION = haze * fog * 0.55;
}
