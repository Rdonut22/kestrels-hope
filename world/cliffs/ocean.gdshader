shader_type spatial;
render_mode unshaded, fog_disabled, cull_back;

// The ocean below the sea cliffs (world/cliffs/cliffs.gd), painted like a
// clear watercolour that moves (after the user's reference): washes of
// turquoise, teal and deep blue drifting into one another with soft,
// pigment-darkened edges; long flowing swirls with soft sky highlights;
// soft white streams of whitewash where surf breaks along the foot of the
// cliffs over turquoise shallows. Over it, the sky mirrored in the water
// (strongest towards the horizon), the sun's glittering path, and the air
// (world/atmosphere_sky.gdshaderinc, shared with the sky, so the sea meets
// the sky's own far sea at the horizon without a seam).
//
// It moves like the sea: rounded mounds of swell roll in from the west in
// groups (one stretch heaving while the next lies calm), steepening over the
// shallows and breaking into whitewash against the rocks; the surface
// churns along with the wind (two copies of its pattern, each carried
// downwind and swapped in turn, so it changes shape rather than slides).
// The wind (and how rough the sea is) follows the clouds' wind
// (world/clouds/sky_clouds.gd), set by cliffs.gd. The mesh is a grid, fine
// near the coast, so the swell really lifts the water.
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
// 0: the west coast (as above). 1: a coast running east-west with the sea
// to the south (-x), as the Gusts' (world/gusts/gusts.gd): the texture
// then holds the edge's x for each z, coast_x is the z range.
uniform int coast_axis = 0;
// The washes (sRGB, as picked from the reference).
uniform vec3 turquoise : source_color = vec3(0.13, 0.6, 0.66);
uniform vec3 teal : source_color = vec3(0.05, 0.46, 0.58);
uniform vec3 deep : source_color = vec3(0.04, 0.28, 0.44);
uniform vec3 navy : source_color = vec3(0.03, 0.17, 0.32);
uniform vec3 shallows : source_color = vec3(0.24, 0.74, 0.72);
uniform vec3 foam : source_color = vec3(0.9, 0.96, 0.95);
// How fast the painting moves.
uniform float drift = 1.0;
// The wind the surface flows with (world x, z; its length: 1 = an ordinary
// day's breeze), and how rough the sea is (1 = ordinary).
uniform vec2 wind = vec2(1.0, 0.3);
uniform float sea_state = 1.0;
// The swell: each train's wavelength (m), height (m, crest above the
// middle) and heading (radians off straight inshore, +z).
const float SW_LEN[4] = float[](115.0, 80.0, 57.0, 39.0);
const float SW_AMP[4] = float[](1.5, 0.95, 0.5, 0.25);
const float SW_ANG[4] = float[](0.1, -0.32, 0.38, -0.08);
// Where the waterfall (world/cliffs/waterfall.gd) lands: world x, z, the
// radius of its foam (m) and its strength (0: none).
uniform vec4 plunge = vec4(0.0);
// Where the painted detail gives way to the plain far sea (metres).
uniform float detail_far = 1600.0;

varying vec3 wpos;

#include "res://world/atmosphere_sky.gdshaderinc"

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

// How far out from the foot of the cliffs at p (m).
float offshore(vec2 p) {
	if (coast_axis == 1) {
		p = p.yx;
	}
	float cu = clamp((p.x - coast_x.x) / (coast_x.y - coast_x.x), 0.0, 1.0);
	return coast_z0 + textureLod(coast, vec2(cu, 0.5), 0.0).r * coast_z_span - p.y;
}

// The swell at p: (height, slope along x, slope along z). Each train's
// waves come in groups a few waves long that travel at half the waves'
// speed (as at sea), so mounds rise, roll on and die away; across the sea
// some stretches are calmer than others. It builds over the shallows.
vec3 swell_at(vec2 p, float t, float off) {
	vec3 r = vec3(0.0);
	float region = 0.55 + 0.9 * noise(p * 0.0008 + vec2(t * 0.003, 0.0));
	for (int i = 0; i < 4; i++) {
		float fi = float(i);
		vec2 dir = vec2(sin(SW_ANG[i]), cos(SW_ANG[i]));
		float k = 6.2832 / SW_LEN[i];
		float c = sqrt(9.81 / k);
		float along = dot(dir, p);
		float across = dot(vec2(dir.y, -dir.x), p);
		float g = noise(vec2((along - 0.5 * c * t) / (SW_LEN[i] * 2.2), across / (SW_LEN[i] * 1.6)) + fi * 7.3);
		float a = SW_AMP[i] * smoothstep(0.3, 0.85, g);
		float ph = k * (along - c * t) + fi * 2.1;
		r.x += a * sin(ph);
		r.yz += a * k * cos(ph) * dir;
	}
	float shoal = 1.0 + 0.7 * (1.0 - smoothstep(30.0, 220.0, off));
	return r * region * sea_state * shoal;
}

// The flowing pattern on the water at p (already carried downwind):
// x = the swirls, y = their thin bright lines, z = froth.
vec3 flow_pattern(vec2 p, vec2 wd, vec2 fw, float t) {
	vec2 fp = vec2(dot(p, wd) * 0.03, dot(p, vec2(-wd.y, wd.x)) * 0.15);
	float liquid = fbm(fp + 2.2 * fw);
	float l2 = fbm(fp * 1.7 + 3.0 * fw + 9.0);
	float froth = fbm(fp * 2.3 + 1.5 * fw + 4.0);
	return vec3(liquid, l2, froth);
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 sw = swell_at(w.xz, TIME, offshore(w.xz));
	VERTEX.y += sw.x;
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

	// How far out from the foot of the cliffs, and the swell here.
	float off = offshore(p);
	vec3 sw = swell_at(p, TIME, off);
	float sw_top = 1.9 * sea_state;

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

	// The water's flowing surface (after the user's reference): long
	// swirls of lighter and darker blue drawn out along the wind, and soft
	// highlights where the waves catch the sky (white by day, gold and rose
	// at sunset), each with a deeper blue edge; about 33 m along the flow,
	// 7 m across it. Two copies, each carried downwind for a while and then
	// swapped for the other, so the water churns instead of sliding.
	vec2 wd = normalize(wind + vec2(1e-4, 0.0));
	vec2 vel = wind * 2.2;
	vec2 fp0 = vec2(dot(p, wd) * 0.03, dot(p, vec2(-wd.y, wd.x)) * 0.15);
	vec2 fw = vec2(fbm(fp0 * 0.5 + vec2(t * 0.03, 0.0)), fbm(fp0 * 0.5 + vec2(3.1, -t * 0.025)));
	const float CYCLE = 7.0;
	float ca = t / CYCLE;
	float cb = ca + 0.5;
	vec2 jump_a = vec2(hash(vec2(floor(ca), 1.0)), hash(vec2(floor(ca), 2.0))) * 300.0;
	vec2 jump_b = vec2(hash(vec2(floor(cb), 3.0)), hash(vec2(floor(cb), 4.0))) * 300.0;
	vec3 pat_a = flow_pattern(p - vel * fract(ca) * CYCLE + jump_a, wd, fw, t);
	vec3 pat_b = flow_pattern(p - vel * fract(cb) * CYCLE + jump_b, wd, fw, t);
	float wb = abs(2.0 * fract(ca) - 1.0);
	vec3 pat = mix(pat_a, pat_b, wb);
	// Blending two copies flattens the contrast: put it back.
	pat = (pat - 0.5) * mix(1.0, 1.35, wb * (1.0 - wb) * 4.0) + 0.5;
	float liquid = pat.x;
	col *= mix(1.0, 0.84 + 0.32 * liquid, mid);
	// Some stretches of water are glossier than others.
	float gloss = smoothstep(0.3, 0.7, fbm(p * 0.006 + vec2(t * 0.002, -t * 0.0015) + 21.0));
	float gleam = smoothstep(0.6, 0.74, liquid) * (0.55 + 0.45 * smoothstep(0.66, 0.76, liquid)) * gloss;
	float rim = clamp(smoothstep(0.52, 0.6, liquid) * gloss - gleam * 1.5, 0.0, 1.0);
	col = mix(col, col * vec3(0.62, 0.72, 0.85), rim * 0.55 * mid);
	// Thin bright squiggles along the swirls (kept at least a pixel wide).
	float l2 = pat.y;
	float lw = max(0.012, fwidth(l2) * 1.2);
	float squig = (1.0 - smoothstep(0.0, lw, abs(l2 - 0.62))) + (1.0 - smoothstep(0.0, lw, abs(l2 - 0.4))) * 0.6;
	squig *= smoothstep(0.4, 0.58, liquid) * (0.4 + 0.6 * gloss);
	gleam = max(gleam * 0.8, squig * 0.75 * near);

	// The mounds of swell: their crests a clearer, lighter turquoise (the
	// light through the thin water), their faces lit or shaded by the sun.
	float crest = smoothstep(0.25, 1.0, sw.x / sw_top);
	float trough = smoothstep(0.2, 0.9, -sw.x / sw_top);
	col = mix(col, shallows, crest * 0.22 * mid);
	col *= 1.0 - trough * 0.16 * mid;
	vec2 to_sun = sun.xz * clamp(1.2 - sun.y, 0.3, 1.0);
	col *= clamp(1.0 - dot(sw.yz, to_sun) * 2.6 * mid, 0.65, 1.4);

	// Whitewash: soft white streams of foam, not lines. Where the swell
	// breaks against the cliffs' foot, as each mound arrives; along the
	// crests rolling in over the shallows; and on the tops of the biggest
	// mounds out at sea when the wind is up. Carried off in the swirls.
	float froth = pat.z;
	float surf_zone = smoothstep(16.0, 26.0, off) * (1.0 - smoothstep(40.0, 130.0, off));
	float surge = smoothstep(-0.2, 0.9, sw.x / sw_top);
	float foot = 1.0 - smoothstep(24.0, 40.0 + 14.0 * surge, off + (fbm(p * 0.04) - 0.5) * 16.0);
	float rollers = smoothstep(0.45, 0.85, sw.x / sw_top) * (1.0 - smoothstep(60.0, 130.0, off));
	float wash = surf_zone * (foot * (0.15 + 0.4 * surge) + rollers * 0.35);
	float fm = smoothstep(0.56, 0.78, froth + wash) * smoothstep(0.0, 0.08, wash);
	float caps = smoothstep(0.7, 0.95, sw.x / sw_top) * smoothstep(0.75, 1.25, sea_state);
	fm = max(fm, smoothstep(0.66, 0.78, froth + caps * 0.25) * caps * near);
	// Foam is thin in places: streaked with the water showing through.
	fm *= 0.55 + 0.45 * smoothstep(0.35, 0.65, fbm(fp0 * 4.0 + fw * 2.0 - vec2(t * 0.25, 0.0)));
	col = mix(col, foam, clamp(fm, 0.0, 1.0) * 0.8 * mix(0.3, 1.0, mid));

	// The waterfall's plunge: the sea boils white where it lands, foam
	// streaming out from it in rings and patches, carried off downwind.
	if (plunge.w > 0.0) {
		vec2 dp = p - plunge.xy;
		float pr = length(dp) / plunge.z;
		float boil = noise(dp * 0.6 + vec2(t * 1.3, -t * 0.9)) * 0.6 + noise(dp * 1.7 - vec2(t * 2.1, t * 1.4)) * 0.4;
		float rings = noise(vec2(pr * 6.0 - t * 0.9, atan(dp.y, dp.x) * 2.0));
		float core = 1.0 - smoothstep(0.15, 0.55, pr + (boil - 0.5) * 0.3);
		float spread = (1.0 - smoothstep(0.4, 2.6, pr)) * smoothstep(0.45, 0.75, rings * 0.5 + froth * 0.5 + boil * 0.3);
		float pf = max(core, spread * 0.85) * plunge.w;
		col = mix(col, foam, clamp(pf, 0.0, 1.0) * 0.92);
	}

	// Far off, the painting settles into the open sea's plain colour.
	vec3 body = mix(atm_lin(vec3(0.04, 0.27, 0.42)), col, mid);
	body *= atm_water_tint(sun.y);

	// The water's tilt: the mounds, and finer ripples on them (both fading
	// out far off, where they would only shimmer).
	float rip = noise(p * 0.3 + vec2(t * 0.35, t * 0.2));
	float rx = noise((p + vec2(0.8, 0.0)) * 0.3 + vec2(t * 0.35, t * 0.2)) - rip;
	float rz = noise((p + vec2(0.0, 0.8)) * 0.3 + vec2(t * 0.35, t * 0.2)) - rip;
	vec2 tilt = sw.yz * mid + vec2(rx, rz) * 0.3 * near;
	vec3 n = normalize(vec3(-tilt.x, 1.0, -tilt.y));
	// Glints on the path: small dabs on the water, flickering as the swell
	// moves (each glint a few metres; far off, finer than a pixel, so the
	// path just shimmers evenly).
	float dabs = noise(p * vec2(0.35, 1.2) + vec2(t * 0.9, -t * 0.5)) * noise(p * vec2(0.9, 0.5) - vec2(t * 0.7, t * 0.3));
	float sparkle = mix(0.35, smoothstep(0.3, 0.6, dabs), near);
	vec3 sea = atm_sea(d, n, sun, sky_top, sky_hor, body, sparkle);
	// The highlights mirror the sky above the far waves.
	vec3 sky_hi = atm_sky(normalize(vec3(d.x, 0.35, d.z)), sun, sky_top, sky_hor);
	// Mostly white, as the bright sky's glare; its colour shows at sunset.
	float glare = dot(sky_hi, vec3(0.3, 0.5, 0.2));
	vec3 hi = mix(sky_hi, vec3(glare), 0.45 * (1.0 - atm_stage(sun.y).x)) * 1.7;
	ALBEDO = mix(sea, hi, clamp(gleam, 0.0, 1.0) * 0.8 * mid);
}
