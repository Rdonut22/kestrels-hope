shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// White water round the foot of a ridge standing in the sea: the far ridge
// material's next pass (tools/build_scenes.gd _build_far_mountains), so it
// draws the same mesh again. Its band just round the waterline is laid out
// flat on the sea: the rock at the water's edge stays where it is, and the
// rock further under the water is pushed out from it, so the band becomes
// a ring of foam hugging the shore of each ridge, as wide as foam_width.
// The rest of the mesh is folded away and not drawn. The foam is thick and
// breaking against the rock, thinning out in drifting streaks and rings
// that roll outward with the swells.

uniform float sea_y = -100000.0;
uniform float foam_width = 34.0;
// How far under the water the band reaches (its outer edge).
uniform float depth = 24.0;
uniform vec3 foam_col : source_color = vec3(0.93, 0.97, 0.98);
uniform vec3 haze : source_color = vec3(0.52, 0.7, 0.66);
uniform vec3 world_tint : source_color = vec3(1.0);
uniform float haze_start = 900.0;
uniform float haze_end = 5000.0;
uniform float haze_max : hint_range(0.0, 1.0) = 0.4;
uniform vec3 sky_haze : source_color = vec3(0.6, 0.72, 0.84);

// 0 at the rock, 1 at the ring's outer edge; below 0: not part of the band.
varying float v_out;
varying vec3 v_wpos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	float h = wp.y - sea_y;
	vec2 nh = wn.xz;
	float side = length(nh);
	nh = side > 0.001 ? nh / side : vec2(0.0);
	// Above the water: not drawn (v_out < 0, discarded); at the edge: 0;
	// down to `depth` under it: out to 1.
	v_out = h > 0.5 ? -1.0 : clamp(-h / depth, 0.0, 1.0);
	wp.xz += nh * v_out * foam_width;
	wp.y = sea_y + 0.6;
	v_wpos = wp;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
}

void fragment() {
	if (v_out < 0.0) {
		discard;
	}
	float t = TIME;
	vec2 p = v_wpos.xz;
	// Thick at the rock, thinning out.
	float edge = 1.0 - smoothstep(0.05, 0.75, v_out + (vnoise(p * 0.05 + t * 0.05) - 0.5) * 0.35);
	// Rings rolling outward with the swells, broken into streaks.
	float ring = sin((v_out * 5.0 - t * 0.35 + vnoise(p * 0.02) * 2.0) * 6.2832) * 0.5 + 0.5;
	float streak = vnoise(p * 0.09 + vec2(t * 0.15, -t * 0.1));
	float foam = edge * 0.85 + ring * streak * (1.0 - smoothstep(0.2, 1.0, v_out)) * 0.7;
	foam *= smoothstep(0.25, 0.55, streak + edge * 0.6);
	// Breaking: brighter bursts along the shore as the swells hit.
	float hit = smoothstep(0.55, 0.9, vnoise(vec2((p.x + p.y) * 0.01 - t * 0.07, t * 0.12)));
	foam = clamp(foam + hit * (1.0 - smoothstep(0.0, 0.35, v_out)) * 0.5, 0.0, 1.0);
	// Haze like the ridges' (far_ridge.gdshader).
	float d = distance(v_wpos, CAMERA_POSITION_WORLD);
	float k = smoothstep(haze_start, haze_end, d) * haze_max;
	k = max(k, (1.0 - smoothstep(-100.0, 60.0, v_wpos.y)) * haze_max * 0.7);
	vec3 hz = mix(haze, sky_haze * dot(haze, vec3(0.33)) / 0.72, 0.6);
	ALBEDO = mix(foam_col * world_tint, hz * world_tint, k);
	ALPHA = foam * 0.9 * (1.0 - k * 0.5);
}
