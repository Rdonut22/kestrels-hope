shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Small machined steel and brass hardware up close (the heater panel's
// nuts, studs and washers, Gana's ratchet): metal made believable by what
// real parts carry at arm's length, all procedural, in the part's own
// space (so it stays put as the part turns):
//   - lathe turning marks: fine rings round the part's axis (its local Z),
//     in the relief and the roughness;
//   - or a brushed grain along local Y (a ratchet handle);
//   - knurling: a diamond cross-hatch in a band of UV v (a grip);
//   - plating: zinc's faint yellow-blue passivation bloom, or polished
//     chrome;
//   - wear: smudges and fingerprints in the roughness, grime and a little
//     rust settling into the low spots, bright worn edges.
// Relief is bump-mapped from screen derivatives (no textures, no tangents)
// and fades out with distance so it never shimmers.

uniform vec3 base_color : source_color = vec3(0.72, 0.72, 0.70);
uniform float metallic : hint_range(0.0, 1.0) = 1.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.32;
uniform float roughness_variation : hint_range(0.0, 1.0) = 0.25;
// 0 = turned (rings round local Z), 1 = brushed (along local Y), 2 = cast.
uniform int finish = 0;
// Rings (or brush lines) per metre of the part's own space.
uniform float grain_density = 2600.0;
uniform float grain_strength : hint_range(0.0, 2.0) = 0.6;
// Knurled band, in UV v (from, to); off when from >= to.
uniform vec2 knurl_band = vec2(1.0, 0.0);
uniform float knurl_density = 60.0;
uniform float knurl_strength : hint_range(0.0, 4.0) = 1.6;
// Yellow-blue zinc passivation bloom (0 for brass or chrome).
uniform float iridescence : hint_range(0.0, 1.0) = 0.0;
uniform float smudges : hint_range(0.0, 1.0) = 0.4;
uniform vec3 grime_color : source_color = vec3(0.08, 0.065, 0.05);
uniform float grime : hint_range(0.0, 1.0) = 0.35;
uniform vec3 rust_color : source_color = vec3(0.32, 0.14, 0.06);
uniform float rust : hint_range(0.0, 1.0) = 0.0;
// Scale of the part's space to metres (a part built in panel units).
uniform float units_to_metres = 1.0;

varying vec3 obj_pos;
varying vec3 obj_nrm;

void vertex() {
	obj_pos = VERTEX * units_to_metres;
	obj_nrm = NORMAL;
}

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x),
			mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x),
			mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return s;
}

// Bump from a height field, by screen-space derivatives (Mikkelsen).
vec3 bump(vec3 n, vec3 pos, float h) {
	vec3 dpdx = dFdx(pos);
	vec3 dpdy = dFdy(pos);
	float dhdx = dFdx(h);
	float dhdy = dFdy(h);
	vec3 r1 = cross(dpdy, n);
	vec3 r2 = cross(n, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dhdx * r1 + dhdy * r2);
	return normalize(abs(det) * n - grad);
}

void fragment() {
	vec3 p = obj_pos;
	// How many pixels one grain covers: fade fine relief before it aliases.
	float px = length(fwidth(p)) * grain_density;
	float grain_fade = 1.0 - smoothstep(0.35, 1.2, px);
	float h = 0.0;
	float grain_r = 0.0;
	if (finish == 0) {
		float r = length(p.xy);
		float rings = sin(r * grain_density * 6.2831 + vnoise(p * 900.0) * 2.0);
		// Turning marks show on faces across the axis, not round its sides.
		float across = abs(normalize(obj_nrm).z);
		h += rings * 0.5 * grain_strength * grain_fade * across;
		grain_r = rings * across;
	} else if (finish == 1) {
		float lines = vnoise(vec3(p.x * grain_density, p.y * 40.0, p.z * grain_density));
		h += (lines - 0.5) * grain_strength * grain_fade;
		grain_r = lines - 0.5;
	} else {
		h += (fbm(p * 1800.0) - 0.5) * grain_strength * grain_fade;
	}
	// Knurling: two crossed sets of grooves, sharp-ridged diamonds.
	if (knurl_band.x < knurl_band.y) {
		float inband = smoothstep(knurl_band.x, knurl_band.x + 0.01, UV.y) * (1.0 - smoothstep(knurl_band.y - 0.01, knurl_band.y, UV.y));
		float k1 = abs(fract((UV.x * 4.0 + UV.y) * knurl_density) - 0.5);
		float k2 = abs(fract((UV.x * 4.0 - UV.y) * knurl_density) - 0.5);
		float kfade = 1.0 - smoothstep(0.3, 0.9, length(fwidth(UV)) * knurl_density * 4.0);
		h += (min(k1, k2) - 0.25) * knurl_strength * inband * kfade;
	}
	NORMAL = bump(NORMAL, VERTEX, h * 0.002);

	// Where dirt collects: low noise, and the knurl valleys.
	float dirt = smoothstep(0.45, 0.8, fbm(p * 220.0 + vec3(3.0)));
	float smudge = fbm(p * 90.0 + vec3(11.0));
	float prints = smoothstep(0.55, 0.75, fbm(vec3(p.xy * 700.0, p.z * 120.0)));
	vec3 col = base_color;
	if (iridescence > 0.0) {
		// Yellow zinc passivation: a faint gold-to-blue bloom in patches.
		float t = fbm(p * 160.0);
		vec3 bloom = mix(vec3(1.0, 0.93, 0.7), vec3(0.78, 0.86, 1.0), smoothstep(0.35, 0.7, t));
		col *= mix(vec3(1.0), bloom, iridescence);
	}
	col *= 0.94 + 0.12 * vnoise(p * 400.0);
	col = mix(col, grime_color, grime * dirt * 0.75);
	float rusty = rust * smoothstep(0.55, 0.85, fbm(p * 340.0 + vec3(7.0))) * (0.4 + 0.6 * dirt);
	col = mix(col, rust_color, rusty);
	ALBEDO = col;
	METALLIC = metallic * (1.0 - rusty) * (1.0 - grime * dirt * 0.5);
	float rough = roughness;
	rough += (smudge - 0.5) * roughness_variation;
	rough += prints * smudges * 0.18;
	rough += grain_r * 0.06 * grain_fade;
	rough = mix(rough, 0.85, max(rusty, grime * dirt * 0.6));
	ROUGHNESS = clamp(rough, 0.04, 1.0);
	SPECULAR = 0.5;
}
