shader_type spatial;
render_mode unshaded, fog_disabled, cull_back;

// The ocean below the sea cliffs (world/cliffs/cliffs.gd), painted like a
// clear watercolour that moves (after the user's reference): washes of
// turquoise, teal and deep blue drifting into one another with soft,
// pigment-darkened edges; dry-brush streaks; white lace of foam in drifting
// bands, and surf breaking along the foot of the cliffs over turquoise
// shallows. Over it, the sky mirrored in the water (strongest towards the
// horizon), the sun's glittering path, and the air
// (world/atmosphere_sky.gdshaderinc, shared with the sky, so the sea meets
// the sky's own far sea at the horizon without a seam).
//
// It paints its own light (unshaded): the sun's height sets the tint.
// Coordinates: the crash site's; the sea lies west (-z) of the coast.

// Set by cliffs.gd from the sky every frame.
uniform vec3 sun_dir = vec3(0.0, 0.7, 0.7);
uniform vec3 sky_top : source_color = vec3(0.3, 0.55, 0.88);
uniform vec3 sky_hor : source_color = vec3(0.7, 0.82, 0.88);
// The coast: its edge's z for each x (cliff_line.gd edge_z), coast_x.x to
// coast_x.y across the texture, z stored as (z - coast_z0) / coast_z_span.
uniform sampler2D coast : filter_linear, repeat_disable;
uniform vec2 coast_x = vec2(-1000.0, 1800.0);
uniform float coast_z0 = -400.0;
uniform float coast_z_span = 400.0;
// The washes (sRGB, as picked from the reference).
uniform vec3 turquoise : source_color = vec3(0.13, 0.6, 0.66);
uniform vec3 teal : source_color = vec3(0.05, 0.46, 0.58);
uniform vec3 deep : source_color = vec3(0.04, 0.28, 0.44);
uniform vec3 navy : source_color = vec3(0.03, 0.17, 0.32);
uniform vec3 shallows : source_color = vec3(0.24, 0.74, 0.72);
uniform vec3 foam : source_color = vec3(0.9, 0.96, 0.95);
// How fast the painting moves.
uniform float drift = 1.0;
// Where the painted detail gives way to the plain far sea (metres).
uniform float detail_far = 1600.0;

varying vec3 wpos;

#include "res://world/atmosphere_sky.gdshaderinc"

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

vec2 hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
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

// Foam lace: the borders of slowly shifting cells (their points wander),
// the network of thin white lines that foam makes on open water.
float lace(vec2 p, float t) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 h = hash2(i + g);
			vec2 o = g + 0.5 + 0.38 * sin(t * 0.35 + 6.2831 * h) - f;
			float d = dot(o, o);
			if (d < d1) {
				d2 = d1;
				d1 = d;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return sqrt(d2) - sqrt(d1);
}

// The swell, for the water's tilt (mirror and glints).
float swell(vec2 p, float t) {
	float h = noise(p * 0.02 + vec2(t * 0.06, t * 0.036));
	h += noise(p * 0.07 - vec2(t * 0.11, -t * 0.05)) * 0.45;
	h += noise(p * 0.3 + vec2(t * 0.35, t * 0.2)) * 0.15;
	return h;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float t = TIME * drift;
	vec3 cam = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 d = normalize(wpos - cam);
	float dist = length(wpos - cam);
	vec3 sun = normalize(sun_dir);
	// Fine detail fades with distance (it would only shimmer).
	float near = 1.0 - smoothstep(250.0, 900.0, dist);
	float mid = 1.0 - smoothstep(600.0, detail_far, dist);

	// How far out from the foot of the cliffs.
	float cu = clamp((p.x - coast_x.x) / (coast_x.y - coast_x.x), 0.0, 1.0);
	float edge_z = coast_z0 + texture(coast, vec2(cu, 0.5)).r * coast_z_span;
	float off = edge_z - p.y;

	// The washes: big patches, their shapes stirred slowly by a current.
	vec2 q = p + 60.0 * vec2(fbm(p * 0.0021 + vec2(t * 0.004, 0.0)), fbm(p * 0.0021 + vec2(5.2, -t * 0.003))) ;
	float f = (fbm(q * 0.0042 + vec2(-t * 0.0012, t * 0.0009)) - 0.5) * 1.9 + 0.5;
	// Dry-brush strokes, each region brushed its own way.
	float ang = (noise(p * 0.0016) - 0.5) * 0.9;
	mat2 rot = mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang)));
	vec2 sp = rot * p;
	float stroke = noise(vec2(sp.x * 0.011, sp.y * 0.1) + vec2(t * 0.01, 0.0));
	float bristle = noise(vec2(sp.x * 0.03, sp.y * 0.3) + vec2(noise(p * 0.05) * 2.0, 0.0));
	float fe = f + (stroke - 0.5) * 0.05 * mid + (bristle - 0.5) * 0.015 * near;
	vec3 col = mix(turquoise, teal, smoothstep(0.34, 0.46, fe));
	col = mix(col, deep, smoothstep(0.5, 0.6, fe));
	col = mix(col, navy, smoothstep(0.63, 0.72, fe));
	// Pigment pools at the edges of each wash, a little darker.
	float pool = exp(-pow((fe - 0.45) / 0.012, 2.0)) * 0.7 + exp(-pow((fe - 0.595) / 0.012, 2.0));
	col *= 1.0 - 0.13 * pool * mid;
	// The bristles' grain.
	col *= mix(1.0, 0.96 + 0.06 * bristle, near);
	// Turquoise shallows along the foot of the cliffs.
	col = mix(col, shallows, (1.0 - smoothstep(30.0, 170.0, off)) * 0.75 * (0.75 + 0.5 * stroke));

	// Foam: lacy patches drifting in streaks across the water. Each fpatch
	// is foam with holes in it (the cells of a slowly shifting pattern):
	// thick in the middle of a fpatch, thinning to fine strands at its
	// edges, the cells warped so nothing is straight.
	vec2 fq = q * 0.06 + vec2(t * 0.02, t * 0.011);
	fq += 0.9 * vec2(fbm(fq * 0.6), fbm(fq * 0.6 + 4.1)) - 0.45;
	float streaks = noise(vec2(p.x * 0.004, p.y * 0.02) + vec2(t * 0.004, 0.0));
	float fpatch = fbm(p * 0.0045 + vec2(-t * 0.003, t * 0.002) + 7.0) * 0.65 + streaks * 0.45;
	float cover = smoothstep(0.68, 0.9, fpatch);
	float cells = lace(fq, t);
	float strand = mix(0.02, 0.13, cover * cover) * (0.7 + 0.6 * noise(fq * 1.7 + 2.0));
	float fm = (1.0 - smoothstep(strand * 0.4, strand, cells)) * smoothstep(0.0, 0.3, cover) * (0.55 + 0.45 * noise(fq * 3.0));
	// Finer lace between, where the patches fray out.
	float fine_cells = lace(fq * 2.4 + 3.7, t * 1.3);
	fm = max(fm, (1.0 - smoothstep(0.015, 0.045, fine_cells)) * smoothstep(0.7, 0.8, fpatch) * 0.45 * near);
	// Surf rolling in to the cliffs' foot: soft broken lines along the
	// coast, and a lacy wash where they break against the rocks.
	float surf_zone = smoothstep(16.0, 26.0, off) * (1.0 - smoothstep(40.0, 100.0, off));
	float roll = sin(off * 0.22 + t * 0.7 + fbm(p * 0.015) * 5.0) * 0.5 + 0.5;
	float rollers = smoothstep(0.78, 0.97, roll) * smoothstep(0.4, 0.62, fbm(p * 0.03 + vec2(t * 0.02, 0.0)));
	float foot = 1.0 - smoothstep(26.0, 40.0, off + (fbm(p * 0.04) - 0.5) * 14.0);
	float foot_lace = (1.0 - smoothstep(0.03, 0.1 + 0.08 * foot, cells)) * foot * smoothstep(0.3, 0.55, fbm(p * 0.05 - t * 0.03));
	float surf = surf_zone * max(rollers * 0.8, foot_lace);
	fm = max(fm, surf);
	col = mix(col, foam, clamp(fm, 0.0, 1.0) * 0.88 * mix(0.3, 1.0, mid));

	// Far off, the painting settles into the open sea's plain colour.
	vec3 body = mix(atm_lin(vec3(0.04, 0.27, 0.42)), col, mid);
	body *= atm_water_tint(sun.y);

	// The water's tilt (gentle, fading out far off).
	float e = 0.8;
	float h0 = swell(p, t);
	vec3 n = normalize(vec3((h0 - swell(p + vec2(e, 0.0), t)) * 1.6 * near + 1e-4, 1.0, (h0 - swell(p + vec2(0.0, e), t)) * 1.6 * near));
	// Glints on the path: small dabs on the water, flickering as the swell
	// moves (each glint a few metres; far off, finer than a pixel, so the
	// path just shimmers evenly).
	float dabs = noise(p * vec2(0.35, 1.2) + vec2(t * 0.9, -t * 0.5)) * noise(p * vec2(0.9, 0.5) - vec2(t * 0.7, t * 0.3));
	float sparkle = mix(0.35, smoothstep(0.3, 0.6, dabs), near);
	ALBEDO = atm_sea(d, n, sun, sky_top, sky_hor, body, sparkle);
}
