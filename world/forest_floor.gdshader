shader_type spatial;

// Forest floor: the user's forest_leaves_02 set (colour, normal, roughness,
// height): moss, cracked earth, twigs and fallen leaves. On all exposed
// ground: the clearing, the forest, and (tinted earthier) the crash trail's
// dirt and mounds. Mapped in world space (the ground has no UVs): from
// above on gentle ground, triplanar on steep faces, with anti-tiling: a second,
// rotated and larger sample is blended in by low-frequency noise, and a
// broad colour variation runs across the ground, so the repeat doesn't show
// over the clearing. The height map darkens the hollows. world_tint is set
// by world/day_night.gd (every res://world/ shader material is), so the
// ground darkens at night like before.

uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_map : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D height_map : hint_default_white, filter_linear_mipmap, repeat_enable;
// Metres one copy of the texture covers.
uniform float tile = 2.6;
// How strongly the second, rotated sample breaks up the repeat (0..1).
uniform float breakup : hint_range(0.0, 1.0) = 0.6;
// Broad light/dark and green/brown variation across the ground (0..1).
uniform float macro : hint_range(0.0, 1.0) = 0.5;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
// How much the hollows (low in the height map) darken.
uniform float hollow_shade : hint_range(0.0, 1.0) = 0.35;

// Overall colour multiplier (the bare dirt of the crash trail and mounds is
// a touch earthier than the forest floor).
uniform vec3 tint : source_color = vec3(1.0);

// How much near-vertical ground turns to bare rock (0: off).
uniform float cliff_rock : hint_range(0.0, 1.0) = 1.0;

// Set by day_night.gd.
uniform vec3 world_tint : source_color = vec3(1.0);

// Grass cover, set by world/grass_field.gd: where its grass grows (its
// density map: red thickness, green height, over grass_rect = x, z of the
// map's corner and its size in metres), the ground reads as a grassy carpet
// in the grass's own colours, with the same wind waves rolling across it, so
// the meadow carries on past where the blades are drawn. Two fields (a: the
// crash site's, b: the east forest's).
// The Kestrel's crash scar (tools/build_scenes.gd _scar_map): r = churned
// earth, g = scorch, over scar_rect = x, z of the map's corner and its size
// in metres (x, z). Dark torn soil gouged along the skid (+z to -z), clods
// and turned-over turf, burnt in patches.
group_uniforms crash_scar;
uniform sampler2D scar_map : filter_linear, repeat_disable;
uniform vec4 scar_rect = vec4(0.0);
uniform vec3 scar_soil : source_color = vec3(0.2, 0.14, 0.1);
uniform vec3 scar_soil_light : source_color = vec3(0.36, 0.26, 0.17);
uniform vec3 scar_burn : source_color = vec3(0.07, 0.06, 0.05);
group_uniforms;

group_uniforms grass_cover;
uniform sampler2D grass_map_a : filter_linear, repeat_disable;
uniform vec4 grass_rect_a = vec4(0.0);
uniform sampler2D grass_map_b : filter_linear, repeat_disable;
uniform vec4 grass_rect_b = vec4(0.0);
uniform float grass_cover : hint_range(0.0, 1.0) = 0.9;
uniform vec3 grass_low : source_color = vec3(0.2, 0.36, 0.1);
uniform vec3 grass_high : source_color = vec3(0.42, 0.6, 0.17);
uniform vec2 wind_direction = vec2(1.0, 0.35);
uniform float wind_speed = 2.4;
uniform float wave_scale = 14.0;
uniform float gust_scale = 45.0;
uniform float gust_speed = 5.0;
group_uniforms;

varying vec3 wpos;
varying vec3 wnrm;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// The normal map is imported in normal-map mode (RGTC: red and green
// only), so its blue channel reads empty: rebuild z from x and y.
vec3 unpack_normal(vec4 t) {
	vec2 xy = t.xy * 2.0 - 1.0;
	return vec3(xy, sqrt(max(0.0, 1.0 - dot(xy, xy))));
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// One side projection (for steep faces: the mounds' flanks, banks):
// colour, height, roughness, and the world-space normal.
void side(vec2 uv, vec3 axis, vec3 t, vec3 b, out vec3 c, out float h, out float r, out vec3 wn) {
	c = texture(color_map, uv).rgb;
	h = texture(height_map, uv).r;
	r = texture(rough_map, uv).r;
	vec3 tn = unpack_normal(texture(normal_map, uv));
	tn.xy *= normal_strength;
	wn = normalize(t * tn.x + b * tn.y + axis * tn.z);
}

void fragment() {
	vec3 N = normalize(wnrm);

	// ---- From above (most of the ground), with anti-tiling ----
	vec2 p = wpos.xz;
	// Two samples: the base one, and one rotated ~40 degrees and 1.7x larger.
	const float A = 0.7;
	mat2 rot = mat2(vec2(cos(A), sin(A)), vec2(-sin(A), cos(A)));
	vec2 uv1 = p / tile;
	vec2 uv2 = rot * p / (tile * 1.7) + vec2(0.37, 0.71);
	float w = smoothstep(0.3, 0.7, noise(p * 0.11)) * breakup;

	vec3 col = mix(texture(color_map, uv1).rgb, texture(color_map, uv2).rgb, w);
	float h = mix(texture(height_map, uv1).r, texture(height_map, uv2).r, w);
	float r = mix(texture(rough_map, uv1).r, texture(rough_map, uv2).r, w);
	vec3 n1 = unpack_normal(texture(normal_map, uv1));
	vec3 n2 = unpack_normal(texture(normal_map, uv2));
	// The second sample's normal back into the base orientation.
	n2.xy = transpose(rot) * n2.xy;
	vec3 tn = normalize(mix(n1, n2, w));
	tn.xy *= normal_strength;
	// Tangent space for the map projected from above, on a sloping ground.
	// GL normal map: green points to the image's top, i.e. towards -v; v
	// runs along +z here, so the bitangent is -z on flat ground.
	vec3 T = normalize(vec3(1.0, 0.0, 0.0) - N * N.x);
	vec3 B = normalize(cross(N, T));
	vec3 wn = normalize(T * tn.x + B * tn.y + N * tn.z);

	// ---- Steep faces: blend in projections from the sides (triplanar) ----
	vec3 bw = pow(abs(N), vec3(4.0));
	bw /= bw.x + bw.y + bw.z;
	if (bw.y < 0.98) {
		vec3 cx; float hx; float rx; vec3 nx;
		vec3 cz; float hz; float rz; vec3 nz;
		float sx = sign(N.x);
		float sz = sign(N.z);
		side(vec2(wpos.z * sx, wpos.y) / tile + 0.5, vec3(sx, 0.0, 0.0), vec3(0.0, 0.0, sx), vec3(0.0, 1.0, 0.0), cx, hx, rx, nx);
		side(vec2(-wpos.x * sz, wpos.y) / tile + 0.25, vec3(0.0, 0.0, sz), vec3(-sz, 0.0, 0.0), vec3(0.0, 1.0, 0.0), cz, hz, rz, nz);
		col = col * bw.y + cx * bw.x + cz * bw.z;
		h = h * bw.y + hx * bw.x + hz * bw.z;
		r = r * bw.y + rx * bw.x + rz * bw.z;
		wn = normalize(wn * bw.y + nx * bw.x + nz * bw.z);
	}

	// Broad variation: lighter/darker and greener/browner patches.
	float m1 = noise(p * 0.035);
	float m2 = noise(p * 0.013 + 17.0);
	col *= mix(1.0, 0.8 + 0.4 * m1, macro);
	col = mix(col, col * vec3(0.92, 1.05, 0.88), smoothstep(0.4, 0.8, m2) * macro);
	col = mix(col, col * vec3(1.06, 0.97, 0.9), smoothstep(0.6, 0.2, m2) * macro);
	// Hollows darker.
	col *= mix(1.0 - hollow_shade, 1.0, smoothstep(0.15, 0.7, h));

	// Bare rock where the ground stands near-vertical (the sea cliffs' cut,
	// world/cliffs/cliffs.gd): dark grey-brown stone, so it blends with the
	// cliff rocks in front of it.
	// (From the surface's true slope: the coarse ground mesh's normals are
	// smoothed, so its cut faces would otherwise read as half flat.)
	vec3 face = normalize(cross(dFdx(wpos), dFdy(wpos)));
	float sheer = 1.0 - smoothstep(0.35, 0.6, abs(face.y));
	vec3 stone = vec3(0.3, 0.28, 0.25) * (0.75 + 0.5 * h) * (0.85 + 0.3 * m1);
	col = mix(col, stone, sheer * cliff_rock);

	// ---- Crash scar ----
	if (scar_rect.z > 0.0) {
		vec2 u = (p - scar_rect.xy) / scar_rect.zw;
		if (all(greaterThan(u, vec2(0.0))) && all(lessThan(u, vec2(1.0)))) {
			vec2 sc = texture(scar_map, u).rg;
			// Ragged edge: torn turf, clods thrown out.
			float rag = noise(p * 1.3 + 41.0) * 0.6 + noise(p * 4.1 + 9.0) * 0.4;
			float churn = smoothstep(0.35, 0.65, sc.r + (rag - 0.5) * 0.55);
			if (churn > 0.0) {
				// Gouges along the skid: long grooves (stretched along z),
				// ridges of pushed soil between them.
				float groove = noise(vec2(p.x * 2.2, p.y * 0.09)) * 0.65 + noise(vec2(p.x * 6.0 + 3.0, p.y * 0.25)) * 0.35;
				float lumps = noise(p * 2.6 + 13.0) * 0.6 + noise(p * 7.5) * 0.4;
				vec3 soil = mix(scar_soil, scar_soil_light, smoothstep(0.3, 0.8, groove * 0.6 + lumps * 0.4));
				soil *= 0.8 + 0.35 * h;
				// A little of the floor's twigs and leaves still mixed in.
				soil = mix(soil, col * vec3(0.7, 0.62, 0.55), 0.18 * smoothstep(0.5, 0.8, lumps));
				// Burnt in patches.
				float burn = smoothstep(0.3, 0.7, sc.g * (0.6 + 0.8 * noise(p * 0.6 + 5.0)));
				soil = mix(soil, scar_burn * (0.8 + 0.5 * lumps), burn);
				col = mix(col, soil, churn);
				// Rougher relief: the grooves tilt the surface across the skid.
				float gx = noise(vec2((p.x + 0.05) * 2.2, p.y * 0.09)) - noise(vec2((p.x - 0.05) * 2.2, p.y * 0.09));
				wn = normalize(mix(wn, normalize(wn + vec3(-gx * 4.0, 0.0, 0.0)), churn * 0.6));
				r = mix(r, 0.95, churn);
			}
		}
	}

	// ---- Grass cover ----
	vec2 g = vec2(0.0);
	if (grass_rect_a.z > 0.0) {
		vec2 u = (p - grass_rect_a.xy) / grass_rect_a.z;
		if (all(greaterThan(u, vec2(0.0))) && all(lessThan(u, vec2(1.0)))) {
			g = max(g, textureLod(grass_map_a, u, 0.0).rg);
		}
	}
	if (grass_rect_b.z > 0.0) {
		vec2 u = (p - grass_rect_b.xy) / grass_rect_b.z;
		if (all(greaterThan(u, vec2(0.0))) && all(lessThan(u, vec2(1.0)))) {
			g = max(g, textureLod(grass_map_b, u, 0.0).rg);
		}
	}
	// Near by, among the real blades, the forest floor shows through more.
	float cam_d = length(wpos - CAMERA_POSITION_WORLD);
	// Thick grass covers the ground; thin grass (the forest's) in patches,
	// with the forest floor between.
	float patchy = noise(p * 0.22 + 3.0) * 0.6 + noise(p * 0.9 + 8.0) * 0.4;
	float cover = smoothstep(0.0, 0.2, g.x * 1.6 + (patchy - 0.55) * 0.35 * (1.0 - smoothstep(0.3, 0.6, g.x)));
	cover *= step(0.005, g.x) * grass_cover * (1.0 - sheer) * mix(0.6, 1.0, smoothstep(12.0, 36.0, cam_d));
	float spec = 0.3;
	if (cover > 0.0) {
		// Clumps and tufts, fading out where they'd be smaller than a pixel.
		float px = length(fwidth(p));
		float clump = noise(p * 0.7) * 0.6 + noise(p * 2.3 + 5.0) * 0.4;
		float tuft = noise(p * 6.5 + 11.0);
		float fine = 1.0 - smoothstep(0.04, 0.25, px);
		float shade = mix(0.55, clump, 1.0 - smoothstep(0.15, 0.7, px)) * 0.7 + mix(0.5, tuft, fine) * 0.3;
		vec3 grass = mix(grass_low, grass_high, clamp(shade * 1.1 - 0.05 + (m1 - 0.5) * 0.3, 0.0, 1.0));
		// Taller grass deeper and lusher.
		grass *= mix(1.08, 0.86, g.y);
		// Wind: the same waves and gusts as world/grass.gdshader, so the
		// crests roll on across the far meadow.
		vec2 dir = normalize(wind_direction);
		vec2 side = vec2(-dir.y, dir.x);
		float t = TIME;
		vec2 p1 = p / wave_scale - dir * t * wind_speed / wave_scale;
		vec2 p2 = (p + side * 9.0) / (wave_scale * 0.55) - (dir + side * 0.25) * t * wind_speed * 1.15 / (wave_scale * 0.55);
		float wave = noise(p1) * 0.65 + noise(p2) * 0.35;
		float gust = smoothstep(0.58, 0.85, noise(p / gust_scale - dir * t * gust_speed / gust_scale));
		float lean = clamp(wave * 0.6 + gust, 0.0, 1.0);
		grass = mix(grass, grass * 1.3 + vec3(0.03, 0.04, 0.0), 0.3 * lean);
		// The ground's own hollows still show a little through it.
		grass *= mix(0.88, 1.04, smoothstep(0.15, 0.7, h));
		col = mix(col, grass, cover);
		// Grass is soft and even: up-facing, matte.
		wn = normalize(mix(wn, N, cover * 0.8));
		spec = mix(0.3, 0.1, cover);
		r = mix(r, 1.0, cover);
	}

	// ---- Bank paint (world/creek/creek.gd's own ground only: its vertex
	// colours have alpha 0; r = mud, g = moss, b = wet) ----
	if (COLOR.a < 0.5) {
		float edge = noise(p * 0.8 + 31.0) * 0.6 + noise(p * 2.7 + 5.0) * 0.4;
		float mud = smoothstep(0.35, 0.6, COLOR.r + (edge - 0.5) * 0.7);
		vec3 mud_col = mix(vec3(0.2, 0.15, 0.1), vec3(0.33, 0.25, 0.16), smoothstep(0.2, 0.8, h)) * (0.85 + 0.3 * noise(p * 3.1));
		col = mix(col, mud_col, mud);
		float moss = smoothstep(0.35, 0.6, COLOR.g + (edge - 0.5) * 0.7);
		vec3 moss_col = mix(vec3(0.13, 0.24, 0.06), vec3(0.3, 0.42, 0.11), noise(p * 1.7 + 2.0)) * (0.75 + 0.45 * h);
		col = mix(col, moss_col, moss);
		wn = normalize(mix(wn, N, moss * 0.5));
		// Wet at the water's edge and in the mud: darker, glistening.
		float wet = max(COLOR.b, mud * 0.8);
		col *= 1.0 - 0.35 * wet;
		r = mix(r, 0.0, wet * 0.8);
		spec = mix(spec, 0.55, wet);
	}

	ALBEDO = col * tint * world_tint;
	ROUGHNESS = mix(0.75, 1.0, r);
	METALLIC = 0.0;
	SPECULAR = spec;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}
