shader_type spatial;
render_mode cull_back;

// The sea cliffs' rock face and sea stacks (world/cliffs/cliff_face.gd).
// The user's cliff rock (textures/cliff_rock_tile*.png, made to tile from
// their scan) wrapped round the shapes from three sides (so the rock's own
// layering lies level on every face), at two sizes so it doesn't repeat.
// Over it, what weather and the sea do to a cliff:
// - each bed of rock its own colour (sandstone buff, grey slate, rusty
//   ironstone, pale limestone), with fine layering inside it;
// - grass and moss on the ledges and the lip, lichen on the faces;
// - dark streaks where rain runs down from the ledges;
// - near the sea: a pale salt-and-barnacle band, then black-green weed and
//   wet rock in the splash zone;
// - by the waterfall: dark, glossy wet rock with green slime.
// Vertex colour: r = which bed (0..1), g = wetness, b = how far down the
// face. UV.y: height within the bedding (it dips along the coast).
// world_tint is set by world/day_night.gd.

uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// The forest floor (as on the ground above): on the lip and ledges.
uniform sampler2D floor_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float floor_tile = 2.6;
// Metres per repeat of the rock texture (and its second, larger copy).
uniform float tile = 6.0;
uniform float tile_big = 23.0;
uniform float normal_strength = 1.2;
// The sea's level (world y) and the waterfall's x.
uniform float sea_y = -85.0;
uniform float fall_x = 240.0;
// The beds' colours.
uniform vec3 sandstone : source_color = vec3(0.52, 0.44, 0.33);
uniform vec3 slate : source_color = vec3(0.37, 0.36, 0.34);
uniform vec3 ironstone : source_color = vec3(0.5, 0.37, 0.27);
uniform vec3 limestone : source_color = vec3(0.56, 0.53, 0.47);
uniform vec3 grass : source_color = vec3(0.34, 0.47, 0.17);
uniform vec3 moss : source_color = vec3(0.26, 0.36, 0.12);
uniform vec3 lichen : source_color = vec3(0.78, 0.74, 0.5);
uniform vec3 weed : source_color = vec3(0.08, 0.11, 0.06);
uniform vec3 salt : source_color = vec3(0.86, 0.85, 0.8);
uniform vec3 world_tint : source_color = vec3(1.0);

varying vec3 wp;
varying vec3 wn;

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

float blotch_seed(float id) {
	return fract(id * 7.31);
}

// The texture seen from three sides, blended by the surface's facing.
vec3 tri_albedo(sampler2D t, vec3 p, vec3 w, float scale) {
	vec3 x = texture(t, vec2(p.z, -p.y) / scale).rgb;
	vec3 y = texture(t, p.xz / scale).rgb;
	vec3 z = texture(t, vec2(p.x, -p.y) / scale).rgb;
	return x * w.x + y * w.y + z * w.z;
}

// Its normal map likewise, as a world-space normal (whiteout blend).
vec3 tri_normal(sampler2D t, vec3 p, vec3 n, vec3 w, float scale, float k) {
	vec3 tx = (texture(t, vec2(p.z, -p.y) / scale).rgb * 2.0 - 1.0) * vec3(k, k, 1.0);
	vec3 ty = (texture(t, p.xz / scale).rgb * 2.0 - 1.0) * vec3(k, k, 1.0);
	vec3 tz = (texture(t, vec2(p.x, -p.y) / scale).rgb * 2.0 - 1.0) * vec3(k, k, 1.0);
	// Each projection's tangent-space normal swizzled into world space.
	vec3 nx = vec3(tx.z * sign(n.x), -tx.y, tx.x);
	vec3 ny = vec3(ty.x, ty.z * sign(n.y), ty.y);
	vec3 nz = vec3(tz.x, -tz.y, tz.z * sign(n.z));
	return normalize(n + (nx - vec3(sign(n.x), 0.0, 0.0)) * w.x
		+ (ny - vec3(0.0, sign(n.y), 0.0)) * w.y
		+ (nz - vec3(0.0, 0.0, sign(n.z))) * w.z);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(wn);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z;
	float dist = length(wp - (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
	float bed_id = COLOR.r;
	float wet = COLOR.g;
	float bed_y = UV.y;
	float above_sea = wp.y - sea_y;

	// The rock: the scan at two sizes, its brightness evened out (the
	// colour comes from the beds).
	vec3 t1 = tri_albedo(rock_tex, wp, w, tile);
	vec3 t2 = tri_albedo(rock_tex, wp + vec3(31.0, 7.0, 13.0), w, tile_big);
	vec3 t3 = tri_albedo(rock_tex, wp.zyx * vec3(1.0, 1.0, -1.0) + vec3(5.0, 3.0, 71.0), w.zyx, tile * 2.7);
	// (The three sizes weighted differently from place to place, so no
	// repeat lines up.)
	float tw = fbm(wp.xz * 0.01 + vec2(wp.y * 0.013));
	vec3 scan = mix(mix(t1, t3, 0.35 * smoothstep(0.35, 0.65, tw)), t2, 0.2 + 0.2 * tw);
	float lum = dot(scan, vec3(0.3, 0.55, 0.15));
	// The scan's own moss shows through a little.
	vec3 scan_tint = scan / max(lum, 0.02);

	// Each bed its own rock, which changes gradually along the coast (a
	// bed of sandstone here grades into slate a few hundred metres on).
	float id = fract(bed_id + 0.8 * (fbm(vec2(wp.x * 0.0025, bed_id * 7.0)) - 0.5) + 1.0);
	vec3 bed = mix(sandstone, slate, smoothstep(0.15, 0.3, id));
	bed = mix(bed, ironstone, smoothstep(0.42, 0.55, id));
	bed = mix(bed, limestone, smoothstep(0.65, 0.78, id));
	bed = mix(bed, sandstone, smoothstep(0.88, 1.0, id));
	// Fine layering within it, and broad blotches of weathering.
	float lam = noise(vec2(bed_y * 3.1, (wp.x + wp.z) * 0.02));
	float lam2 = noise(vec2(bed_y * 9.0, (wp.x + wp.z) * 0.06 + 3.0));
	float blotch = fbm((wp.xz + vec2(wp.y * 0.7)) * 0.05);
	// (The beds' colours only lean the rock one way or another.)
	bed = mix(vec3(0.43, 0.41, 0.37), bed, 0.55 + 0.45 * blotch_seed(bed_id));
	vec3 col = bed * (0.25 + 1.35 * lum) * mix(vec3(1.0), scan_tint, 0.35);
	col *= 0.92 + 0.1 * lam + 0.05 * lam2;
	col *= 0.85 + 0.3 * blotch;
	// Whole stretches of cliff warmer or cooler, lighter or darker (iron
	// staining, older and newer rock falls).
	vec2 big = vec2(wp.x * 0.004 + wp.z * 0.002, wp.y * 0.012);
	float warm = fbm(big + 3.7);
	float light = fbm(big * 1.7 + 11.0);
	col *= mix(vec3(0.82, 0.9, 1.0), vec3(1.18, 0.98, 0.78), smoothstep(0.3, 0.7, warm));
	// Dark, iron-stained stretches.
	col = mix(col, col * vec3(0.72, 0.52, 0.38), smoothstep(0.6, 0.75, fbm(big * 2.3 + 23.0)) * 0.7);
	col *= 0.68 + 0.6 * smoothstep(0.25, 0.75, light);
	// Fresh pale scars where rock has fallen away recently.
	float scar = smoothstep(0.72, 0.8, fbm(vec2(wp.x * 0.03, wp.y * 0.02) + 40.0)) * (1.0 - w.y);
	col = mix(col, vec3(0.72, 0.68, 0.6) * (0.7 + 0.5 * lum), scar * 0.6);

	// Rain stains running down from the ledges.
	float streak = noise(vec2((wp.x + wp.z) * 0.35, wp.y * 0.015));
	float wet_stretch = fbm(vec2(wp.x * 0.006, 2.0));
	streak = smoothstep(0.75 - 0.35 * wet_stretch, 0.95, streak) * (1.0 - w.y);
	col *= 1.0 - 0.35 * streak;

	// Lichen on the faces, above the splash.
	float lich = smoothstep(0.62, 0.78, fbm(wp.xz * 0.21 + vec2(wp.y * 0.21)));
	col = mix(col, lichen * (0.7 + 0.4 * lum), lich * 0.45 * smoothstep(14.0, 22.0, above_sea) * (1.0 - wet));

	// Grass and moss on what faces up: ledges, the lip, the stacks' tops.
	float up = smoothstep(0.25, 0.7, n.y);
	float patch = fbm(wp.xz * 0.15 + vec2(wp.y * 0.1));
	float green = up * smoothstep(0.3, 0.5, patch + 0.3 * up) * smoothstep(9.0, 16.0, above_sea);
	// Big green drapes down the upper face in places (grass and moss on
	// the steep slopes under the lip), ragged at their lower edges.
	float drape_len = 0.12 + 0.35 * fbm(vec2(wp.x * 0.012, 4.0));
	float drape = smoothstep(0.45, 0.62, fbm(vec2(wp.x * 0.02 + wp.z * 0.01, 9.0)))
		* (1.0 - smoothstep(drape_len - 0.06, drape_len + 0.04 * fbm(wp.xz * 0.2 + wp.y * 0.3), COLOR.b));
	green = max(green, drape * smoothstep(0.35, 0.6, patch + 0.25));
	// (Near the lip it's the ground's own forest floor running over the
	// edge; lower down, moss and grass tufts on the ledges.)
	vec3 earth = texture(floor_tex, wp.xz / floor_tile).rgb;
	vec3 veg = mix(moss, grass, smoothstep(0.4, 0.7, noise(wp.xz * 0.6))) * (0.45 + 1.0 * lum);
	veg = mix(veg, earth, 1.0 - smoothstep(0.02, 0.08, COLOR.b));
	float lip = (1.0 - smoothstep(0.01, 0.04, COLOR.b)) * smoothstep(0.2, 0.6, n.y);
	col = mix(col, veg, max(green * 0.85, lip));
	// Under the turf at the top: a band of brown earth, its depth varying,
	// washed down in muddy streaks.
	float soil_depth = 0.02 + 0.05 * fbm(vec2(wp.x * 0.03, 1.0));
	float soil = (1.0 - smoothstep(soil_depth - 0.01, soil_depth + 0.02, COLOR.b + 0.03 * streak)) * (1.0 - lip);
	vec3 earth_col = vec3(0.27, 0.2, 0.13) * (0.75 + 0.5 * noise(wp.xz * 2.0 + wp.y));
	col = mix(col, earth_col, soil * 0.85);

	// The sea's marks: a pale band of salt and barnacles, then black-green
	// weed and wet rock where the waves break.
	float salt_band = smoothstep(2.0, 4.0, above_sea) * (1.0 - smoothstep(7.0, 11.0 + 3.0 * noise(wp.xz * 0.08), above_sea));
	col = mix(col, salt * (0.75 + 0.35 * lum), salt_band * 0.55 * smoothstep(0.4, 0.6, fbm(wp.xz * 0.4 + wp.y)));
	float splash = 1.0 - smoothstep(0.5, 4.5 + 2.0 * noise(wp.xz * 0.1), above_sea);
	col = mix(col, col * 0.35, splash);
	col = mix(col, weed * (0.8 + 0.4 * lum), splash * smoothstep(0.35, 0.6, fbm(wp.xz * 0.3 + wp.y * 0.5)));

	// The waterfall's wet rock: dark and glossy, with green slime.
	wet = smoothstep(0.0, 0.5, wet);
	float slime = wet * smoothstep(0.4, 0.7, fbm(vec2(wp.x * 0.5, wp.y * 0.2)));
	col *= 1.0 - 0.62 * wet;
	col = mix(col, vec3(0.08, 0.13, 0.06), slime * 0.6);

	// Far off the fine detail would only shimmer.
	float near = 1.0 - smoothstep(150.0, 400.0, dist);
	vec3 wn2 = tri_normal(rock_nrm, wp, n, w, tile, normal_strength * near);
	wn2 = normalize(mix(wn2, tri_normal(rock_nrm, wp + vec3(31.0, 7.0, 13.0), n, w, tile_big, normal_strength), 0.4));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn2, 0.0)).xyz);

	ALBEDO = col * world_tint;
	float wetness = max(wet, splash);
	ROUGHNESS = mix(0.9, 0.28, wetness) - 0.1 * green;
	SPECULAR = mix(0.3, 0.6, wetness);
}
