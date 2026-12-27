shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// The power routing board's metal, paint and plastic after decades in a damp
// engine room, all procedural, in each part's own space (so it stays put as
// the part turns): rust spreading in patches and running down, paint flaking
// round it to dark steel, oily grime thickest at the back of the works, and
// bare metal only where hands and tools have rubbed the edges.
// For brass and copper `rust_tone` makes the rust a dull green-brown tarnish.

uniform vec3 base_color : source_color = vec3(0.4);
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.6;
// Paint over steel: it chips to bare metal round the rust.
uniform float painted : hint_range(0.0, 1.0) = 0.0;
uniform float rust : hint_range(0.0, 1.0) = 0.3;
// Rust running down in streaks (for parts that never turn).
uniform float runs : hint_range(0.0, 1.0) = 0.0;
uniform vec3 rust_tone : source_color = vec3(0.37, 0.225, 0.125);
uniform float grime : hint_range(0.0, 1.0) = 0.5;
uniform float wear : hint_range(0.0, 1.0) = 0.5;
// Different dirt on each section (off for the key, which moves about).
uniform float vary = 1.0;

varying vec3 part_pos;
varying vec3 part_nrm;

void vertex() {
	// Which section of the board it's on: 0.12 m cells.
	vec2 cell = floor(MODEL_MATRIX[3].xy / 0.12) * vary;
	part_pos = VERTEX + vec3(cell * vec2(0.731, 0.547), 0.0);
	part_nrm = NORMAL;
}

// <shared: tools outside the engine read this part as plain GLSL>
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

// The surface at `p` (metres), facing `n`: colour (linear), metal,
// roughness, and relief in `h` (0..1).
void age(vec3 p, vec3 n, vec3 base, out vec3 col, out float met, out float rough, out float h) {
	float broad = fbm(p * 11.0 + vec3(5.0));
	float mid = fbm(p * 75.0 + vec3(2.0));
	float fine = fbm(p * 460.0);
	// The broken edges of every plate and block face half forwards.
	float edge = smoothstep(0.25, 0.5, abs(n.z)) * (1.0 - smoothstep(0.85, 0.96, abs(n.z)));
	float r = broad * 0.50 + mid * 0.36 + fine * 0.24 + edge * 0.05;
	if (runs > 0.0) {
		r += (fbm(vec3(p.x * 120.0, p.y * 6.0, p.z * 30.0)) - 0.47) * 0.30 * runs;
	}
	float limit = mix(0.74, 0.44, rust);
	float rusty = smoothstep(limit, limit + 0.055, r) * step(0.001, rust);
	float chipped = smoothstep(limit - 0.022, limit - 0.012, r) * painted * step(0.001, rust);

	col = base * (0.72 + 0.56 * mid);
	met = metallic;
	rough = roughness + (mid - 0.47) * 0.5 + (fine - 0.47) * 0.25;
	h = fine * 0.25;
	// Flaked paint: dull steel under it.
	col = mix(col, vec3(0.085, 0.080, 0.074) * (0.6 + fine), chipped);
	met = mix(met, 0.75, chipped);
	h -= chipped * 0.35;
	// Rust: near black where it's old, orange where it's fresh.
	vec3 scale = mix(rust_tone * 0.16, rust_tone, smoothstep(0.36, 0.66, fine * 0.7 + mid * 0.3));
	col = mix(col, scale, rusty * 0.92);
	met *= 1.0 - rusty * 0.9;
	rough = mix(rough, 0.94, rusty);
	h += rusty * (fine * 1.1 + 0.15);
	// Grime: oily black in patches, thickest low down between the parts.
	float deep = 1.0 - smoothstep(0.001, 0.020, p.z);
	float dirt = smoothstep(0.34, 0.66, (0.94 - mid) * 0.55 + broad * 0.45 + (fine - 0.47) * 0.3);
	dirt = clamp(grime * (dirt * 0.85 + deep * 0.45), 0.0, 0.93);
	col = mix(col, vec3(0.0100, 0.0080, 0.0060) * (0.6 + fine), dirt);
	met *= 1.0 - dirt * 0.8;
	rough = mix(rough, 0.72, dirt);
	// Edges rubbed back to the metal, here and there.
	float bare = wear * edge * smoothstep(0.44, 0.56, mid * 0.6 + fine * 0.4) * (1.0 - rusty * 0.7);
	col = mix(col, mix(base, vec3(0.30, 0.28, 0.25), painted), bare * 0.75);
	met = mix(met, max(metallic, painted), bare * 0.8);
	rough = clamp(mix(rough, 0.42, bare), 0.30, 1.0);
}
// </shared>

// Relief from a height, by screen-space derivatives (Mikkelsen).
vec3 bump(vec3 n, vec3 pos, float h) {
	vec3 dx = dFdx(pos);
	vec3 dy = dFdy(pos);
	vec3 r1 = cross(dy, n);
	vec3 r2 = cross(n, dx);
	float det = dot(dx, r1);
	return normalize(abs(det) * n - sign(det) * (dFdx(h) * r1 + dFdy(h) * r2));
}

void fragment() {
	vec3 col;
	float met;
	float rough;
	float h;
	age(part_pos, normalize(part_nrm), base_color, col, met, rough, h);
	ALBEDO = col;
	METALLIC = met;
	ROUGHNESS = rough;
	SPECULAR = 0.35;
	// Under a pixel wide it would only shimmer.
	float fade = 1.0 - smoothstep(0.0008, 0.0030, length(fwidth(part_pos)));
	NORMAL = bump(NORMAL, VERTEX, h * 0.0006 * fade);
}
