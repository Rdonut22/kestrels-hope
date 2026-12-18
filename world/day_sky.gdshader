shader_type sky;

// Daytime sky: separate pixel-art mountain peaks (two hazy layers with
// valleys between them), soft clouds. The two moons are
// real spheres drawn by world/sky_moons.gd, which shares the skyline
// (world/sky_common.gdshaderinc) so the mountains hide them.
// Directions are snapped to a coarse grid so everything reads as pixels.

uniform vec3 top_color : source_color = vec3(0.3, 0.55, 0.88);
uniform vec3 horizon_color : source_color = vec3(0.7, 0.82, 0.88);
uniform vec3 haze_color : source_color = vec3(0.62, 0.74, 0.82);
uniform vec3 rock_lit : source_color = vec3(0.62, 0.6, 0.62);
uniform vec3 rock_mid : source_color = vec3(0.44, 0.45, 0.52);
uniform vec3 rock_dark : source_color = vec3(0.3, 0.32, 0.42);
uniform vec3 snow : source_color = vec3(0.95, 0.96, 1.0);
uniform float pixel = 0.004;
// The painted mountain ranges (0 where real ridges stand round the horizon:
// the crash site's, tools/build_scenes.gd _build_far_mountains).
uniform float mountains = 1.0;
// Driven by day_night.gd: 1 = full day, 0 = night; dusk peaks near sunrise/sunset.
uniform float day = 1.0;
uniform float dusk = 0.0;
uniform vec3 sun_dir = vec3(0.6, 0.6, 0.3);

// Below the horizon, the far sea mirroring the sky (where the world has a
// sea: the crash site's west coast, world/cliffs/cliffs.gd); else haze.
uniform float sea_below = 0.0;

// A storm (world/storm/storm.gd): 0 clear .. 1 a solid, dark grey deck of
// rain cloud over everything, its low scud racing with the wind, lit up by
// lightning (storm_flash).
uniform float storm = 0.0;
uniform float storm_flash = 0.0;
uniform vec2 storm_wind = vec2(0.02, 0.008);

#include "res://world/sky_common.gdshaderinc"
#include "res://world/atmosphere_sky.gdshaderinc"


vec3 rock(float az, float el, vec2 sk, float seed, float haze, float snow_line, vec3 hz) {
	float tex = noise(vec2(az * 70.0, el * 55.0)) + (hash(vec2(floor(az / pixel), floor(el / pixel))) - 0.5) * 0.3;
	// Sun from the right: right-hand faces lit.
	vec3 col = sk.y > 0.0 ? (tex > 0.5 ? rock_lit : rock_mid) : (tex > 0.62 ? rock_mid : rock_dark);
	if (noise(vec2(az * 90.0, el * 20.0 + seed)) > 0.82) {
		col = mix(col, rock_dark, 0.3);
	}
	float snow_at = snow_line + 0.03 * noise(vec2(az * 35.0, seed));
	if (sk.x > snow_line && el > snow_at && el > sk.x * 0.78 && el < sk.x) {
		col = sk.y > 0.0 ? snow : mix(snow, rock_mid, 0.25);
	}
	col *= mix(0.16, 1.0, day);
	col = mix(col, col * vec3(1.25, 0.8, 0.7), dusk * 0.6);
	float fade = haze + (1.0 - haze) * smoothstep(0.12, 0.0, el);
	return mix(col, hz, clamp(fade, 0.0, 1.0));
}

void sky() {
	vec3 d = EYEDIR;
	float az = atan(d.x, -d.z);
	float el = asin(clamp(d.y, -1.0, 1.0));
	float saz = floor(az / pixel) * pixel;
	float sel = floor(el / pixel) * pixel;
	vec3 sd = vec3(sin(saz) * cos(sel), sin(sel), -cos(saz) * cos(sel));

	vec3 sun = normalize(sun_dir);
	// The sky's colour, noon to night (world/atmosphere_sky.gdshaderinc).
	vec3 col = atm_sky(sd, sun, top_color, horizon_color);
	vec3 hz = atm_sky(normalize(vec3(sd.x, 0.0, sd.z) + vec3(1e-4, 0.0, 0.0)), sun, top_color, horizon_color);
	hz = mix(hz, haze_color, 0.25 * day * (1.0 - dusk));
	// Stars.
	if (day < 0.35 && hash(vec2(floor(saz / pixel), floor(sel / pixel))) > 0.996) {
		col += vec3(0.9, 0.92, 1.0) * (1.0 - day / 0.35) * hash(vec2(floor(saz / pixel) + 3.0, floor(sel / pixel)));
	}
	vec3 disc = atm_sun_disc(d, sun);
	if (clouds_on > 0.5) {
		// Towering cumulus (world/clouds/sky_clouds.gd) in front of the sun.
		col += disc;
		vec4 cu = sky_clouds_at(az, el, saz, sel);
		col = col * (1.0 - cu.a) + cu.rgb;
	} else {
		vec2 cl = vec2(saz * 1.2, sel * 3.0);
		vec3 cloud = mix(vec3(1.0), vec3(1.0, 0.68, 0.58), dusk) * mix(0.12, 1.0, day);
		col = mix(col, cloud, smoothstep(0.55, 0.8, fbm(cl * 2.5 + vec2(TIME * 0.003, 0.0))) * 0.8 * step(0.05, sel));
		col += disc;
	}

	vec2 far = skyline(saz, 0.55, 3.0, 0.16, 0.42);
	vec2 near = skyline(saz, 0.8, 11.0, 0.12, 0.5);
	if (sel < near.x * mountains) {
		col = rock(saz, sel, near, 11.0, 0.22, 0.34, hz);
	} else if (sel < far.x * mountains) {
		col = rock(saz, sel, far, 3.0, 0.5, 0.3, hz);
	}
	if (storm > 0.001) {
		// The overcast: seen on a flat cloud base overhead, so it bunches up
		// toward the horizon. Heavy dark bellies, paler rifts, and ragged
		// low scud moving fast beneath.
		float up = max(sd.y, 0.035);
		vec2 base = sd.xz / up * 0.55;
		float t = TIME;
		float body = fbm(base * 0.9 + storm_wind * t);
		float belly = smoothstep(0.3, 0.78, body + 0.25 * (fbm(base * 2.3 - storm_wind * t * 0.6) - 0.5));
		float scud = smoothstep(0.5, 0.85, fbm(base * 1.6 + vec2(3.1, 7.7) + storm_wind * t * 2.6));
		float light = mix(0.06, 1.0, day) * (1.0 + storm_flash * 4.0);
		vec3 pale = vec3(0.36, 0.375, 0.4);
		vec3 dark = vec3(0.13, 0.14, 0.155);
		vec3 oc = mix(pale, dark, belly);
		oc = mix(oc, vec3(0.2, 0.21, 0.225), scud * 0.6);
		// Toward the horizon it all thins into the rain's grey murk.
		oc = mix(oc, vec3(0.3, 0.31, 0.33), smoothstep(0.35, 0.0, sel));
		oc *= light;
		// Lightning glows bluish inside the cloud.
		oc += vec3(0.55, 0.6, 0.8) * storm_flash * (1.0 - belly) * 0.6;
		col = mix(col, oc, storm * (el >= 0.0 ? 1.0 : 0.0));
		hz = mix(hz, vec3(0.3, 0.31, 0.33) * light, storm);
	}
	if (el < 0.0) {
		// Below the horizon: the far sea (where there's sea; elsewhere the
		// land and the haze hide it), mirroring this sky.
		col = sea_below > 0.5 ? atm_far_sea(d, sun, top_color, horizon_color, TIME) : hz;
		col = mix(col, hz, storm * 0.85);
	}
	COLOR = col;
}
