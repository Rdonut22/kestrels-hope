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
// Where cell A burnt (xy on the board, z how far the scorching spreads; 0:
// no fire), and how much of it this material shows.
uniform vec3 fire = vec3(0.0);
uniform float burns : hint_range(0.0, 1.0) = 1.0;
// The fire's place is on the part itself, not on the routing board.
uniform bool own_fire = false;

varying vec3 part_pos;
varying vec3 part_nrm;
varying vec2 burn_pos;

void vertex() {
	// Which section of the board it's on: 0.12 m cells.
	vec2 cell = floor(MODEL_MATRIX[3].xy / 0.12) * vary;
	part_pos = VERTEX + vec3(cell * vec2(0.731, 0.547), 0.0);
	part_nrm = NORMAL;
	// Soot lies on a turning part evenly, or it would slide over it.
	vec2 origin = MODEL_MATRIX[3].xy;
	// (And less of it: they've been wiped and turned since.)
	burn_pos = own_fire || length(origin) < 0.0001 ? VERTEX.xy : fire.xy + (origin - fire.xy) * 1.35;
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
// roughness, and relief in `h` (0..1). `at`: where it is for the fire.
void age(vec3 p, vec3 n, vec2 at, vec3 base, out vec3 col, out float met, out float rough, out float h) {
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
	if (fire.z <= 0.0 || burns <= 0.0) {
		return;
	}
	// The fire: smoke climbed the board, so it's sooted high above the burn
	// and hardly below.
	vec2 d = at - fire.xy;
	d.y *= d.y > 0.0 ? 0.62 : 1.45;
	float heat = 1.0 - length(d) / fire.z;
	float ragged = heat + (broad - 0.47) * 0.9 + (mid - 0.47) * 0.35;
	// From the outside in: soot over everything, paint scorched brown, a
	// broken ring of pale ash where it burnt right away, and a black heart.
	// Only soot gets far: nothing much past the cell itself caught.
	float near = 1.0 - smoothstep(0.10, 0.17, length(at - fire.xy));
	float soot = smoothstep(-0.10, 0.30, ragged) * burns;
	float scorched = smoothstep(0.10, 0.24, ragged) * near * burns * painted;
	float ashen = smoothstep(0.27, 0.36, ragged) * (1.0 - smoothstep(0.50, 0.64, ragged)) * near * burns;
	float charred = smoothstep(0.48, 0.62, ragged + (fine - 0.47) * 0.3) * burns;
	col = mix(col, vec3(0.0075, 0.0068, 0.0060), soot * 0.72);
	met *= 1.0 - soot * 0.8;
	rough = mix(rough, 0.95, soot);
	col = mix(col, mix(vec3(0.050, 0.020, 0.008), vec3(0.150, 0.062, 0.022), smoothstep(0.35, 0.62, mid)), scorched * 0.85);
	float flakes = smoothstep(0.40, 0.56, fine * 0.55 + mid * 0.45);
	col = mix(col, mix(vec3(0.120, 0.110, 0.098), vec3(0.330, 0.315, 0.290), fine), ashen * flakes * mix(0.30, 0.85, painted));
	// Char: blistered like burnt wood, cracked through to grey.
	float blister = smoothstep(0.45, 0.72, vnoise(p * 300.0 + vec3(4.0)));
	col = mix(col, vec3(0.0045, 0.0042, 0.0040) + vec3(0.030) * blister * fine, charred * 0.95);
	h += (charred + ashen * 0.4) * blister * 2.0;
	// Steel the heat has blued, where the paint's gone altogether.
	float blued = ashen * smoothstep(0.50, 0.60, fbm(p * 48.0 + vec3(9.0))) * painted;
	col = mix(col, mix(vec3(0.150, 0.080, 0.045), vec3(0.060, 0.080, 0.140), smoothstep(0.42, 0.58, mid)), blued * 0.75);
	met = mix(met, 0.6, blued * 0.75);
	rough = mix(rough, 0.5, blued * 0.75);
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
	age(part_pos, normalize(part_nrm), burn_pos, base_color, col, met, rough, h);
	ALBEDO = col;
	METALLIC = met;
	ROUGHNESS = rough;
	SPECULAR = 0.35;
	// Under a pixel wide it would only shimmer.
	float fade = 1.0 - smoothstep(0.0008, 0.0030, length(fwidth(part_pos)));
	NORMAL = bump(NORMAL, VERTEX, h * 0.0006 * fade);
}
