shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;

// The creek's water (world/creek/creek.gd), painted like the sea below the
// cliffs (world/cliffs/ocean.gdshader) but small and clear: over the
// shallows you see straight through to the bed, deepening to a clear
// green-teal in the middle of the channel; soft streaks and glossy bands
// flow downstream (they change shape as they go rather than slide: two
// copies of the pattern, carried along and swapped in turn); soft white
// riffles break over the shallowest stones; and the sky glints off it,
// coloured by the time of day (world/atmosphere_sky.gdshaderinc). It is lit,
// so the trees' shadows fall across it.
//
// UV.x runs 0..1 across the ribbon, UV.y metres downstream; COLOR.r is the
// water's depth there (metres, to the ground under it), from creek.gd.

// Set by creek.gd from the sky every frame.
uniform vec3 sun_dir = vec3(0.0, 0.7, 0.7);
uniform vec3 sky_top : source_color = vec3(0.3, 0.55, 0.88);
uniform vec3 sky_hor : source_color = vec3(0.7, 0.82, 0.88);
// The water's colour, shallow (nearly clear) to the channel's middle.
uniform vec3 clear : source_color = vec3(0.42, 0.62, 0.5);
uniform vec3 green : source_color = vec3(0.12, 0.36, 0.34);
uniform vec3 pool : source_color = vec3(0.05, 0.2, 0.22);
uniform vec3 riffle : source_color = vec3(0.86, 0.93, 0.9);
// How fast the water runs (metres a second).
uniform float flow = 0.8;
// The ribbon's width (metres; creek.gd water_half * 2).
uniform float width = 12.0;

// Rings spreading from Gana's legs while he wades (creek.gd): each (x, z,
// age in seconds, strength); and where he stands now (x, z, radius,
// strength; strength 0 when he's out of the water).
uniform vec4 ripples[8];
uniform vec4 wader = vec4(0.0);
const float RIPPLE_LIFE = 2.6;

varying vec3 wpos;
varying float depth;

#include "res://world/atmosphere_sky.gdshaderinc"

const float CYCLE = 4.0;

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

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += noise(p) * a;
		p = p * 2.03 + vec2(17.1, 9.3);
		a *= 0.5;
	}
	return v / 0.9375;
}

// The flowing pattern at (across, down) metres: long streaks drawn out
// downstream, a second set for the bright threads, and froth.
vec3 flow_pattern(vec2 q) {
	vec2 fp = vec2(q.x * 0.55, q.y * 0.12);
	return vec3(fbm(fp), fbm(fp * 1.8 + 9.0), fbm(q * vec2(0.9, 0.45) + 4.0));
}

// The rings at p: how bright (x) and the slope they give the surface (yz).
vec3 wake_at(vec2 p) {
	vec3 o = vec3(0.0);
	for (int i = 0; i < 8; i++) {
		vec4 r = ripples[i];
		if (r.w <= 0.0 || r.z >= RIPPLE_LIFE) {
			continue;
		}
		vec2 off = p - r.xy;
		float dist = length(off);
		float rad = 0.25 + r.z * 0.85;
		float w = 0.07 + r.z * 0.05;
		float k = (dist - rad) / w;
		float fade = r.w * pow(1.0 - r.z / RIPPLE_LIFE, 2.0);
		// A ring and a fainter one inside it.
		float ring = exp(-k * k) + 0.45 * exp(-pow((dist - rad * 0.6) / w, 2.0));
		o.x += ring * fade;
		o.yz += (off / max(dist, 1e-3)) * (-2.0 * k * exp(-k * k)) * fade * 0.35;
	}
	return o;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	depth = COLOR.r;
}

void fragment() {
	vec2 q = vec2((UV.x - 0.5) * width, UV.y);
	float t = TIME;
	// Two copies, each carried downstream for a cycle and swapped in turn.
	float ca = t / CYCLE;
	float cb = ca + 0.5;
	vec2 ja = vec2(hash(vec2(floor(ca), 1.3)), hash(vec2(floor(ca), 7.1))) * 40.0;
	vec2 jb = vec2(hash(vec2(floor(cb), 2.9)), hash(vec2(floor(cb), 5.3))) * 40.0;
	// The middle runs faster than the edges.
	float across = abs(UV.x - 0.5) * 2.0;
	float speed = flow * mix(1.0, 0.45, across * across);
	vec3 pa = flow_pattern(q - vec2(0.0, speed * fract(ca) * CYCLE) + ja);
	vec3 pb = flow_pattern(q - vec2(0.0, speed * fract(cb) * CYCLE) + jb);
	float wb = abs(2.0 * fract(ca) - 1.0);
	vec3 pat = mix(pa, pb, wb);
	pat = (pat - 0.5) * mix(1.0, 1.35, wb * (1.0 - wb) * 4.0) + 0.5;

	// Clear over the shallows, green-teal in the channel.
	float dp = clamp(depth / 0.5, 0.0, 1.0);
	vec3 body = mix(clear, green, smoothstep(0.0, 0.6, dp));
	body = mix(body, pool, smoothstep(0.6, 1.0, dp) * 0.6);
	body *= 0.86 + 0.28 * pat.x;

	// The surface: gentle slopes from the streaks, for the glints.
	float e = 0.15;
	vec2 g = vec2(flow_pattern(q + vec2(e, 0.0) - vec2(0.0, speed * fract(ca) * CYCLE) + ja).x - pa.x,
		flow_pattern(q + vec2(0.0, e) - vec2(0.0, speed * fract(ca) * CYCLE) + ja).x - pa.x) / e;
	vec3 wk = wake_at(wpos.xz);
	vec3 n = normalize(vec3(-g.x * 0.25 - wk.y, 1.0, -g.y * 0.25 - wk.z));
	NORMAL = (VIEW_MATRIX * vec4(n, 0.0)).xyz;

	vec3 cam = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 d = normalize(wpos - cam);
	vec3 sun = normalize(sun_dir);
	vec3 r = reflect(d, n);
	r.y = abs(r.y);
	vec3 sky = atm_sky(r, sun, sky_top, sky_hor);
	float fres = atm_fresnel(clamp(-dot(d, n), 0.0, 1.0));

	// Glossy bands and bright threads along the streaks, coloured by the sky.
	float gleam = smoothstep(0.58, 0.72, pat.x);
	float lw = max(0.015, fwidth(pat.y) * 1.2);
	float thread = (1.0 - smoothstep(0.0, lw, abs(pat.y - 0.62))) * smoothstep(0.42, 0.6, pat.x);

	// Riffles: soft white where the water runs shallow over the stones.
	float shallow = 1.0 - smoothstep(0.05, 0.28, depth);
	float froth = smoothstep(0.5, 0.75, pat.z + shallow * 0.35) * shallow * smoothstep(0.0, 0.03, depth);
	// A little white water churned up round his legs.
	if (wader.w > 0.0) {
		float lg = length(wpos.xz - wader.xy) / wader.z;
		froth = max(froth, (1.0 - smoothstep(0.35, 1.0, lg)) * smoothstep(0.35, 0.8, pat.z + 0.25) * wader.w * 0.7);
	}
	float wring = clamp(wk.x, 0.0, 1.0);

	ALBEDO = mix(body, riffle, froth * 0.8);
	ROUGHNESS = mix(0.06, 0.5, froth);
	SPECULAR = 0.5;
	// The sky mirrored in it (stronger at a glance), plus the bands.
	EMISSION = sky * (fres * 0.55 + gleam * 0.12 + thread * 0.25 + wring * 0.45) * (1.0 - froth);

	// See-through over the shallows, fading out where it meets the banks.
	float a = mix(0.18, 0.72, smoothstep(0.0, 0.45, depth));
	a = max(a, fres * 0.8);
	a = max(a, froth * 0.75);
	a = max(a, gleam * 0.4 + thread * 0.5);
	a = max(a, wring * 0.7);
	ALPHA = clamp(a, 0.0, 0.92) * smoothstep(0.0, 0.12, depth) * (1.0 - smoothstep(0.9, 1.0, across));
}
