shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;

// The Gusts' grassy ground (world/gusts/gusts.gd): painted-looking meadow
// greens in broad soft patches, warmer and brighter on the hill tops, deeper
// in the hollows and on steep sides, with faint brush strokes running down
// the slopes. Colour only (no textures), so it stays cheap and reads well
// from far off.

uniform vec3 light_green : source_color = vec3(0.56, 0.74, 0.27);
uniform vec3 mid_green : source_color = vec3(0.33, 0.57, 0.2);
uniform vec3 deep_green : source_color = vec3(0.24, 0.47, 0.2);
uniform vec3 sun_gold : source_color = vec3(0.78, 0.8, 0.36);
uniform vec3 earth : source_color = vec3(0.46, 0.44, 0.27);
// Heights (metres above the crash site's ground) of the hollows and tops.
uniform vec2 height_range = vec2(-10.0, 50.0);
uniform float patch_scale = 0.018;

varying vec3 wpos;
varying vec3 wnrm;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		s += vnoise(p) * a;
		p = p * 2.03 + vec2(17.0, 9.0);
		a *= 0.5;
	}
	return s;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = wpos.xz;
	float up = clamp(wnrm.y, 0.0, 1.0);
	float steep = 1.0 - smoothstep(0.72, 0.96, up);
	float high = clamp((wpos.y - height_range.x) / (height_range.y - height_range.x), 0.0, 1.0);
	// Broad painted patches, posterised a little so they read as strokes of
	// colour rather than smooth noise.
	float big = fbm(p * patch_scale);
	float band = floor(big * 5.0) / 5.0;
	big = mix(big, band, 0.45);
	// Brush strokes, long down the slope (north-south, like the ridges).
	float stroke = vnoise(vec2(p.x * 0.09, p.y * 0.6)) * 0.6 + vnoise(vec2(p.x * 0.2, p.y * 1.4)) * 0.4;
	vec3 col = mix(deep_green, mid_green, smoothstep(0.25, 0.6, big + high * 0.35));
	col = mix(col, light_green, smoothstep(0.55, 0.9, big * 0.7 + high * 0.55));
	col = mix(col, sun_gold, smoothstep(0.82, 1.0, big * 0.55 + high * 0.6) * 0.55);
	col = mix(col, deep_green, steep * 0.6);
	col *= 0.9 + stroke * 0.2;
	// Bare earth on the steepest banks and at the brow of the cliffs.
	col = mix(col, earth, smoothstep(0.45, 0.85, steep) * 0.5);
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
