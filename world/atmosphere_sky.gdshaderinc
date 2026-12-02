// The sky's own colour in any direction, from noon through golden hour,
// sunset, afterglow and blue hour into night, and the far sea under it
// (its reflection of that sky and the sun's glittering path). Shared by the
// day sky (world/day_sky.gdshader), the clouds (world/clouds/
// cloud_bake.gdshader) and the ocean (world/cliffs/ocean.gdshader), so the
// sea, the clouds and the sky always agree.
//
// d: the view direction (unit, world). sun: towards the sun (unit, world;
// day_night.gd's sun_dir). day_top / day_hor: the day sky's zenith and
// horizon colours (linear). Colours below are written in sRGB (atm_lin
// turns them linear) so they can be checked against a reference picture.
// Everything is from sun.y alone (the sun's height), the same curves as
// world/day_night.gd: no separate timing to keep in step.

vec3 atm_lin(vec3 c) {
	return pow(c, vec3(2.2));
}

// How far through each stage the sky is: x = day to sunset, y = sunset to
// twilight (the sun a few degrees down), z = twilight to night.
vec3 atm_stage(float s) {
	return vec3(smoothstep(0.3, 0.0, s), smoothstep(0.0, -0.1, s), smoothstep(-0.1, -0.24, s));
}

vec3 atm_sky(vec3 d, vec3 sun, vec3 day_top, vec3 day_hor) {
	float s = sun.y;
	float el = max(d.y, 0.0);
	vec3 dh = normalize(vec3(d.x, 0.0, d.z) + vec3(1e-4, 0.0, 0.0));
	vec3 sh = normalize(vec3(sun.x, 0.0, sun.z) + vec3(1e-4, 0.0, 0.0));
	// 0 facing away from the sun round the horizon, 1 facing it.
	float fw = 0.5 + 0.5 * dot(dh, sh);
	float mu = max(dot(d, sun), 0.0);
	vec3 k = atm_stage(s);

	// Day: the sky's own gradient, a bright patch round the sun.
	vec3 dayc = mix(day_hor, day_top, smoothstep(0.0, 0.9, el));
	dayc += atm_lin(vec3(1.0, 0.97, 0.9)) * pow(mu, 8.0) * 0.25;

	// Sunset, the sun on the horizon: a burning orange band towards the sun
	// fading through peach and gold, dusty rose round the rest of the
	// horizon, lavender above, a violet-blue zenith.
	float fw2 = fw * fw;
	vec3 low = mix(atm_lin(vec3(0.85, 0.5, 0.6)), atm_lin(vec3(1.0, 0.55, 0.2)), fw2 * fw);
	vec3 mid = mix(atm_lin(vec3(0.7, 0.52, 0.7)), atm_lin(vec3(0.98, 0.64, 0.42)), fw2);
	vec3 high = mix(atm_lin(vec3(0.5, 0.48, 0.74)), atm_lin(vec3(0.66, 0.56, 0.78)), fw);
	vec3 zen = atm_lin(vec3(0.27, 0.32, 0.6));
	// The warm band reaches higher towards the sun.
	float hb = el / mix(0.07, 0.2, fw2);
	vec3 setc = mix(low, mid, smoothstep(0.0, 1.0, hb));
	setc = mix(setc, high, smoothstep(0.9, 2.6, hb));
	setc = mix(setc, zen, smoothstep(0.3, 1.1, el));
	// The glow round the sun: white-gold close in, a broad golden haze.
	setc += atm_lin(vec3(1.0, 0.74, 0.36)) * (pow(mu, 60.0) * 1.3 + pow(mu, 12.0) * 0.45 + pow(mu, 4.0) * 0.08);

	// Twilight, the sun a few degrees down: a deep red-orange afterglow
	// low where it set, the pink "belt" above a blue-grey band opposite, a
	// deep violet-blue overhead.
	vec3 tlow = mix(atm_lin(vec3(0.26, 0.27, 0.42)), atm_lin(vec3(0.82, 0.38, 0.22)), pow(fw, 3.0));
	vec3 tbelt = mix(atm_lin(vec3(0.52, 0.38, 0.54)), atm_lin(vec3(0.72, 0.56, 0.44)), pow(fw, 3.0));
	vec3 tpale = mix(atm_lin(vec3(0.3, 0.3, 0.52)), atm_lin(vec3(0.34, 0.4, 0.6)), fw2);
	vec3 tzen = atm_lin(vec3(0.11, 0.13, 0.32));
	float tb = el / mix(0.05, 0.1, fw2);
	vec3 twic = mix(tlow, tbelt, smoothstep(0.2, 1.2, tb));
	twic = mix(twic, tpale, smoothstep(1.2, 3.0, tb));
	twic = mix(twic, tzen, smoothstep(0.2, 0.75, el));
	twic += atm_lin(vec3(0.9, 0.42, 0.2)) * pow(mu, 6.0) * 0.2;

	// Night (as the sky was): deep blue, a little lighter low down.
	vec3 nightc = mix(vec3(0.04, 0.06, 0.13), vec3(0.015, 0.025, 0.07), smoothstep(0.0, 0.9, el));

	vec3 col = mix(dayc, setc, k.x);
	col = mix(col, twic, k.y);
	return mix(col, nightc, k.z);
}

// The sun's own colour as it sinks: white by day, gold in the golden hour,
// deep orange-red on the horizon (the light that reaches the world).
vec3 atm_sun_colour(float s) {
	vec3 c = mix(atm_lin(vec3(1.0, 0.42, 0.14)), atm_lin(vec3(1.0, 0.72, 0.38)), smoothstep(0.0, 0.12, s));
	return mix(c, atm_lin(vec3(1.0, 0.97, 0.9)), smoothstep(0.12, 0.45, s));
}

// The sun's disc (soft edge, darker limb, flattened as it touches the
// horizon), brighter than anything else in the sky.
vec3 atm_sun_disc(vec3 d, vec3 sun) {
	float s = sun.y;
	vec3 dv = d - sun;
	float squash = mix(1.3, 1.0, smoothstep(0.0, 0.1, s));
	float r = sqrt(dot(dv.xz, dv.xz) + dv.y * dv.y * squash * squash);
	const float R = 0.021;
	float disc = smoothstep(R, R * 0.82, r);
	float limb = 1.0 - 0.4 * (r / R) * (r / R);
	// The horizon cuts it off as it sets.
	disc *= smoothstep(-0.002, 0.002, d.y);
	return atm_sun_colour(s) * disc * limb * mix(4.0, 9.0, smoothstep(0.0, 0.3, s)) * smoothstep(-0.04, 0.0, s);
}

float atm_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// The sun's path on the water: where the waves' facets tilt to throw the
// sun at the eye. Slopes are spread about `slope` (about 0.12 for a
// breezy sea), so far off the path stretches tall and narrow, as at sea.
float atm_glitter(vec3 d, vec3 sun, float slope) {
	vec3 h = normalize(sun - d);
	float t2 = dot(h.xz, h.xz) / max(h.y * h.y, 1e-4);
	return exp(-t2 / (slope * slope)) * smoothstep(-0.03, 0.02, sun.y);
}

// How much of the sky the water mirrors (Schlick; water's 2% head on).
float atm_fresnel(float cos_v) {
	return 0.02 + 0.98 * pow(1.0 - clamp(cos_v, 0.0, 1.0), 5.0);
}

// The light on the sea's own colour: full by day; rosier in the golden
// hour and at sunset, violet in twilight, deep blue at night.
vec3 atm_water_tint(float s) {
	vec3 k = atm_stage(s);
	vec3 t = mix(vec3(1.0), atm_lin(vec3(0.74, 0.56, 0.72)), k.x);
	t = mix(t, atm_lin(vec3(0.34, 0.32, 0.5)), k.y);
	return mix(t, vec3(0.05, 0.07, 0.13), k.z);
}

// The sea's surface seen along d, with (unit, world) normal n: its own
// colour `body` (linear, already lit), the sky mirrored in it, the sun's
// path (sparkle: 0..1, which glints are lit), and the air between.
vec3 atm_sea(vec3 d, vec3 n, vec3 sun, vec3 day_top, vec3 day_hor, vec3 body, float sparkle) {
	vec3 r = reflect(d, n);
	r.y = abs(r.y);
	float f = atm_fresnel(dot(-d, n));
	vec3 col = mix(body, atm_sky(r, sun, day_top, day_hor) * 0.92, f);
	float g = atm_glitter(d, sun, 0.11);
	col += atm_sun_colour(sun.y) * g * (0.3 + 2.4 * sparkle) * mix(1.6, 0.7, smoothstep(0.0, 0.3, sun.y));
	// The air: the horizon's colour, thickening towards the horizon.
	float aer = exp(-abs(d.y) * 45.0) * 0.45;
	vec3 hd = normalize(vec3(d.x, 0.0, d.z) + vec3(1e-4, 0.0, 0.0));
	return mix(col, atm_sky(hd, sun, day_top, day_hor), aer);
}

// The open sea's plain colour (far off, where the painted detail has
// gone): deep blue-teal.
vec3 atm_sea_body(vec3 sun) {
	return atm_lin(vec3(0.04, 0.27, 0.42)) * atm_water_tint(sun.y);
}

// The far-off sea, below the horizon, beyond the ocean's own mesh.
vec3 atm_far_sea(vec3 d, vec3 sun, vec3 day_top, vec3 day_hor, float t) {
	vec2 cell = floor(vec2(atan(d.x, -d.z) * 1400.0, log(max(abs(d.y), 1e-4)) * 160.0));
	float sparkle = step(0.55, atm_hash(cell + floor(t * 6.0) * 0.37));
	return atm_sea(d, vec3(0.0, 1.0, 0.0), sun, day_top, day_hor, atm_sea_body(sun), sparkle);
}
