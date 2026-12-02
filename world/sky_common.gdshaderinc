// Shared by the day/descent skies and the moons (world/sky_moons.gd): noise
// and the painted mountain skyline, so the moons can set behind the peaks.

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p *= 2.1;
		a *= 0.5;
	}
	return v;
}

// Skyline of individual peaks. Each azimuth cell may hold one mountain
// with its own centre, width and height; neighbours overlap a little.
// Returns height in .x and the side of the peak (-1 left, +1 right) in .y.
vec2 skyline(float az, float cell, float seed, float min_h, float max_h) {
	float best = 0.0;
	float side = 0.0;
	float c0 = floor(az / cell);
	for (int k = -2; k <= 2; k++) {
		float c = c0 + float(k);
		vec2 id = vec2(c, seed);
		if (hash(id) < 0.3) {
			continue;
		}
		float centre = (c + 0.2 + 0.6 * hash(id + 1.0)) * cell;
		float width = cell * (0.55 + 0.9 * hash(id + 2.0));
		float h = mix(min_h, max_h, pow(hash(id + 3.0), 1.5));
		float t = (az - centre) / width;
		// Steeper on one side, with jagged ridges.
		float slope = t < 0.0 ? 1.0 + 0.6 * hash(id + 4.0) : 1.0 + 0.6 * hash(id + 5.0);
		float profile = max(0.0, 1.0 - pow(abs(t) * slope, 1.15));
		profile *= 0.92 + 0.12 * fbm(vec2(az * 14.0, seed + c));
		profile += 0.012 * (noise(vec2(az * 60.0, seed)) - 0.5) / max(h, 0.1);
		float y = h * profile;
		if (y > best) {
			best = y;
			side = t + (noise(vec2(az * 25.0, seed + c)) - 0.5) * 0.35;
		}
	}
	return vec2(best, side);
}

// Elevation (radians) of the mountain tops at a snapped azimuth, as drawn by
// the skies: the far range (0.55, 3.0) and the near range (0.8, 11.0).
float skyline_top(float saz, float height_scale) {
	return max(skyline(saz, 0.55, 3.0, 0.16, 0.42).x, skyline(saz, 0.8, 11.0, 0.12, 0.5).x) * height_scale;
}

// Towering cumulus panorama from world/clouds/sky_clouds.gd (when present):
// rgb = cloud light * 0.5 (premultiplied), a = opacity. Azimuth across,
// elevation from -0.03 rad (bottom row) to straight up (top row).
uniform sampler2D cloud_tex : filter_linear, repeat_enable;
// The previous panorama, cross-faded out as cloud_blend goes 0 -> 1.
uniform sampler2D cloud_tex_prev : filter_linear, repeat_enable;
uniform float cloud_blend = 1.0;
uniform float clouds_on = 0.0;
uniform float cloud_pixelate = 1.0;

// How far the wind has carried the clouds (km, x east / y south) since each
// panorama was drawn, and each panorama's cloud distances (red: km / 400,
// green: the finer part; world/clouds/cloud_bake.gdshader depth_only):
// between redraws every cloud is slid along with the wind by its own
// distance, so the clouds glide and the next panorama fades in on top of
// them where they already are (world/clouds/sky_clouds.gd).
uniform vec2 cloud_shift = vec2(0.0);
uniform vec2 cloud_shift_prev = vec2(0.0);
uniform sampler2D cloud_depth : filter_nearest, repeat_enable;
uniform sampler2D cloud_depth_prev : filter_nearest, repeat_enable;
uniform float cloud_layer_km = 8.0;

vec2 cloud_panorama_uv(float az, float el, vec2 size) {
	float v = (1.5707963 - el) / (1.5707963 + 0.03);
	v = clamp(v, 0.5 / size.y, 1.0 - 0.5 / size.y);
	return vec2(az / 6.2831853 + 0.5, v);
}

// The cloud's distance (km) stored for a panorama spot, or -1 if clear.
float cloud_depth_one(sampler2D depth, vec2 uv) {
	vec4 d = textureLod(depth, uv, 0.0);
	return d.a > 0.004 ? (d.r + d.g / 255.0) * 400.0 : -1.0;
}

// The same, or at a cloud's thin fringe (clear in the depth panorama) the
// nearest cloud's distance a few texels away, so edges move with their cloud.
float cloud_depth_at(sampler2D depth, vec2 uv) {
	float d = cloud_depth_one(depth, uv);
	if (d >= 0.0) {
		return d;
	}
	vec2 px = 1.0 / vec2(textureSize(depth, 0));
	for (int r = 1; r <= 3; r++) {
		float best = 1e9;
		for (int k = 0; k < 8; k++) {
			vec2 o = vec2(cos(float(k) * 0.785398), sin(float(k) * 0.785398)) * float(r) * 2.0;
			float e = cloud_depth_one(depth, uv + o * px);
			if (e >= 0.0) {
				best = min(best, e);
			}
		}
		if (best < 1e8) {
			return best;
		}
	}
	return -1.0;
}

// Where in a panorama to look for the cloud seen now at (az, el), given how
// far the clouds have drifted since it was drawn: the point that far away
// in this direction, moved back upwind, seen from here. The distance is
// read where the cloud was (twice, to settle), or from the layer's height.
vec2 cloud_uv(float az, float el, vec2 shift, sampler2D depth, vec2 size) {
	vec2 uv = cloud_panorama_uv(az, el, size);
	if (dot(shift, shift) < 1e-8) {
		return uv;
	}
	vec3 dir = vec3(sin(az) * cos(el), sin(el), -cos(az) * cos(el));
	// First guess: the distance of whatever was drawn in this direction (or
	// the layer's), then refined from where the cloud has come from.
	float dist = cloud_depth_at(depth, uv);
	if (dist < 0.0) {
		dist = cloud_layer_km / max(sin(el), 0.05);
	}
	for (int i = 0; i < 2; i++) {
		vec3 p = dir * dist - vec3(shift.x, 0.0, shift.y);
		float az_b = atan(p.x, -p.z);
		float el_b = asin(clamp(p.y / max(length(p), 1e-4), -1.0, 1.0));
		float d = cloud_depth_at(depth, cloud_panorama_uv(az_b, el_b, size));
		if (d >= 0.0) {
			dist = d;
		}
	}
	vec3 p = dir * dist - vec3(shift.x, 0.0, shift.y);
	return cloud_panorama_uv(atan(p.x, -p.z), asin(clamp(p.y / max(length(p), 1e-4), -1.0, 1.0)), size);
}

// Cumulus at a direction (azimuth atan(x, -z), elevation), or 0 if none.
vec4 sky_clouds(float az, float el) {
	if (clouds_on < 0.5 || el < -0.03) {
		return vec4(0.0);
	}
	vec2 size = vec2(textureSize(cloud_tex, 0));
	vec4 c = textureLod(cloud_tex, cloud_uv(az, el, cloud_shift, cloud_depth, size), 0.0);
	if (cloud_blend < 1.0) {
		c = mix(textureLod(cloud_tex_prev, cloud_uv(az, el, cloud_shift_prev, cloud_depth_prev, size), 0.0), c, cloud_blend);
	}
	return vec4(c.rgb * 2.0, c.a);
}

// Same, on the sky's pixel grid when cloud_pixelate is on.
vec4 sky_clouds_at(float az, float el, float saz, float sel) {
	return cloud_pixelate > 0.5 ? sky_clouds(saz, sel) : sky_clouds(az, el);
}

// The skies' cloud cover (0..1) at a snapped direction.
float sky_cloud(float saz, float sel) {
	if (clouds_on > 0.5) {
		return sky_clouds(saz, sel).a;
	}
	vec2 cl = vec2(saz * 1.2, sel * 3.0);
	return smoothstep(0.55, 0.8, fbm(cl * 2.5 + vec2(TIME * 0.003, 0.0))) * 0.8 * step(0.05, sel);
}
