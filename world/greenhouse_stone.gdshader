shader_type spatial;
render_mode cull_disabled;

// The ruined greenhouse's stone (world/greenhouse.gd): solid dressed
// masonry, not brickwork. Great blocks of pale limestone laid in deep
// courses round the building, their joints fine hairlines (lost entirely in
// places); the stone itself mottled, grained and pitted like real limestone,
// darkened by rain running down from the ledges and grimy in the hollows,
// cracked here and there, crusted with lichen, and overgrown with moss along
// every ledge, in the joints and cracks, and rising from the damp ground.
//
// The model's own colour texture (baked_albedo) is kept only where it isn't
// stone: the dark glass, the gold lights and the red emblems. Without it
// (baked_strength 0) it's all stone: the stairs and the cut faces.
//
// Coordinates: world space; `centre` is the building's axis (x, z), set by
// greenhouse.gd.

uniform sampler2D baked_albedo : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D baked_normal : hint_normal, filter_linear_mipmap_anisotropic;
uniform float baked_strength = 1.0;
uniform vec2 centre = vec2(455.0, 14.5);
uniform float ground_y = 0.0;
// Limestone (sRGB): its body, a warmer bed and a cooler grey, rain stains.
uniform vec3 stone : source_color = vec3(0.74, 0.71, 0.64);
uniform vec3 stone_warm : source_color = vec3(0.72, 0.64, 0.52);
uniform vec3 stone_grey : source_color = vec3(0.6, 0.6, 0.58);
uniform vec3 stain : source_color = vec3(0.32, 0.31, 0.27);
uniform vec3 moss_dark : source_color = vec3(0.14, 0.22, 0.07);
uniform vec3 moss_light : source_color = vec3(0.36, 0.45, 0.13);
uniform vec3 lichen_pale : source_color = vec3(0.78, 0.78, 0.64);
uniform vec3 lichen_gold : source_color = vec3(0.72, 0.62, 0.3);
// The blocks (metres): course height, block length.
uniform float course = 1.6;
uniform float block_len = 2.6;
// Real moss (cut from the user's mossy stump scan, made to tile) and how
// many metres one tile of it covers.
uniform sampler2D moss_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float moss_tile = 1.2;
// Warm sunlight bounced round inside (greenhouse.gd sets it by the time of
// day); only inside the walls.
uniform vec3 fill = vec3(0.0);
uniform float fill_radius = 23.0;
// How overgrown (0 clean .. 1 very).
uniform float overgrowth = 1.0;

varying vec3 wpos;
varying vec3 wnrm;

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

float fbm(vec2 p, int oct) {
	float v = 0.0;
	float a = 0.5;
	float t = 0.0;
	for (int i = 0; i < 6; i++) {
		if (i >= oct) {
			break;
		}
		v += noise(p) * a;
		t += a;
		p = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6)) * p + vec2(13.7, 7.1);
		a *= 0.5;
	}
	return v / t;
}

// Ridged noise: thin wandering lines (cracks).
float ridge(vec2 p) {
	float n = abs(noise(p) * 2.0 - 1.0);
	float n2 = abs(noise(p * 2.1 + 5.3) * 2.0 - 1.0);
	return 1.0 - min(n, n2 * 1.3 + 0.08);
}

// Big blocks in courses at p (x along, y up), metres: (distance to the
// nearest joint, block id).
vec2 blocks(vec2 p, float len, float h) {
	float row = floor(p.y / h);
	float x = p.x + hash(vec2(row, 3.7)) * len * 4.0;
	float cell = floor(x / len);
	float fx = x - cell * len;
	float fy = p.y - row * h;
	float d = min(min(fx, len - fx), min(fy, h - fy));
	return vec2(d, hash(vec2(cell * 1.7 + 0.3, row * 2.3 + 1.1)));
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// The stone at uv (metres, on the surface): its colour before the moss, and
// the masks the moss and the relief need.
struct Stone {
	vec3 c;
	float joint;
	float crack;
	float arris;
	float grain;
	float pits;
	float streaks;
	float fine;
	float clump;
	float patches;
	vec3 moss;
};

Stone stone_at(vec2 uv, vec2 ddx, vec2 ddy, float wy) {
	Stone s;
	// The blocks: fine joints, faint, wandering, lost in places.
	vec2 b = blocks(uv, block_len, course);
	float seam_lost = smoothstep(0.45, 0.7, fbm(uv * 0.35 + 11.0, 3));
	float wob = (fbm(uv * 3.0, 3) - 0.5) * 0.03;
	s.joint = (1.0 - smoothstep(0.004, 0.022, b.x + wob)) * (1.0 - seam_lost * 0.85);
	s.arris = 1.0 - smoothstep(0.0, 0.07, b.x + wob);

	// The stone: mottled at several scales, bedded (faint layers along the
	// courses), grained and pitted.
	float mottle = fbm(uv * 0.45 + b.y * 7.0, 4);
	float cloud = fbm(uv * 1.7 + 3.3, 4);
	float bed = fbm(vec2(uv.x * 0.15, uv.y * 4.5) + b.y * 3.0, 3);
	s.grain = fbm(uv * 14.0, 3);
	s.pits = smoothstep(0.72, 0.86, noise(uv * 38.0)) * smoothstep(0.4, 0.7, fbm(uv * 2.0 + 9.0, 2));
	vec3 c = mix(stone, stone_warm, smoothstep(0.35, 0.75, mottle) * 0.8);
	c = mix(c, stone_grey, smoothstep(0.55, 0.85, cloud) * 0.6);
	c *= 0.95 + 0.05 * (bed - 0.5) * 2.0;
	c *= 0.93 + 0.14 * s.grain;
	c *= 1.0 - 0.35 * s.pits;
	// Each block a touch different (quarried from different beds).
	c *= 0.94 + 0.12 * b.y;
	// Weathering: rain runs down from every ledge and the top in long soft
	// streaks; grime in broad patches.
	float runs = fbm(vec2(uv.x * 1.4, uv.y * 0.08), 4);
	s.streaks = smoothstep(0.45, 0.85, runs) * smoothstep(0.25, 0.0, wy);
	c = mix(c, stain, s.streaks * 0.45);
	float grime = fbm(uv * 0.25 + 50.0, 3);
	c = mix(c, c * 0.62, smoothstep(0.5, 0.8, grime) * 0.6);
	// Cracks: fine dark lines across some blocks.
	s.crack = smoothstep(0.93, 0.985, ridge(uv * 0.9 + b.y * 17.0)) * step(0.55, hash(vec2(b.y, 1.9)));
	c *= 1.0 - 0.55 * s.crack;
	c = mix(c, c * 0.55, s.joint * 0.8);
	c *= 1.0 - 0.12 * s.arris;
	// Lichen: crusty rosettes, pale grey-green and a few gold.
	float lpatch = fbm(uv * 0.8 + 70.0, 3);
	float lspots = smoothstep(0.55, 0.62, fbm(uv * 6.0 + 20.0, 3));
	float lic = smoothstep(0.6, 0.72, lpatch) * lspots;
	s.c = mix(c, mix(lichen_pale, lichen_gold, step(0.8, fbm(uv * 1.3 + 90.0, 2))), lic * 0.7);
	s.fine = fbm(uv * 9.0 + 4.0, 3);
	s.clump = fbm(uv * 1.1 + 12.0, 4);
	// Patches of moss anywhere, big and small, whichever way it faces.
	float edge = (fbm(uv * 4.0 + 7.0, 3) - 0.5) * 0.3;
	s.patches = max(smoothstep(0.48, 0.6, fbm(uv * 0.16 + 33.0, 3) + edge),
		smoothstep(0.58, 0.68, fbm(uv * 0.6 + 41.0, 3) + edge) * 0.9);
	// The moss: two samples of the tile at different sizes and angles,
	// mixed in drifts so it never repeats in a grid.
	vec2 mu = uv / moss_tile;
	// (Gradients from outside the branches in fragment(): derivatives taken
	// inside them are undefined, and the mipmaps go wrong.)
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * 0.43;
	vec3 m1 = textureGrad(moss_tex, mu, ddx / moss_tile, ddy / moss_tile).rgb;
	vec3 m2 = textureGrad(moss_tex, rot * mu + 0.37, rot * ddx / moss_tile, rot * ddy / moss_tile).rgb;
	s.moss = mix(m1, m2, smoothstep(0.3, 0.7, s.clump));
	return s;
}

void add_stone(inout Stone acc, Stone s, float w) {
	acc.c += s.c * w;
	acc.joint += s.joint * w;
	acc.crack += s.crack * w;
	acc.arris += s.arris * w;
	acc.grain += s.grain * w;
	acc.pits += s.pits * w;
	acc.streaks += s.streaks * w;
	acc.fine += s.fine * w;
	acc.clump += s.clump * w;
	acc.patches += s.patches * w;
	acc.moss += s.moss * w;
}

void fragment() {
	// Which way the surface really faces: from the triangle itself, not the
	// model's vertex normals (which point sideways across some of its floors
	// and would stretch the stone into stripes there). Turned to agree with
	// the vertex normal, so up is up.
	vec3 gn = normalize(cross(dFdx(wpos), dFdy(wpos)));
	vec3 vn = normalize(wnrm);
	vec3 n = dot(gn, vn) < 0.0 ? -gn : gn;
	if (abs(dot(gn, vn)) < 0.3) {
		n = gn * sign(gn.y + 1e-4);
	}
	vec2 rel = wpos.xz - centre;
	float rad = max(length(rel), 0.01);
	vec2 radial = rel / rad;
	vec2 tang = vec2(-radial.y, radial.x);
	float ang = atan(rel.y, rel.x);
	// The stone laid on the surface three ways, by which way it faces (out
	// from the axis: along the curve and up; along the walls: in and up; up:
	// along the curve and in), blended where it turns between them so it
	// never smears across a slope.
	vec3 w = pow(vec3(abs(dot(n.xz, radial)), abs(dot(n.xz, tang)), abs(n.y)), vec3(4.0));
	w /= max(w.x + w.y + w.z, 1e-4);
	float wy = abs(n.y);
	Stone st;
	st.c = vec3(0.0);
	st.joint = 0.0; st.crack = 0.0; st.arris = 0.0; st.grain = 0.0; st.pits = 0.0;
	st.streaks = 0.0; st.fine = 0.0; st.clump = 0.0; st.patches = 0.0;
	st.moss = vec3(0.0);
	vec2 uv_r = vec2(ang * rad, wpos.y);
	vec2 uv_t = vec2(rad + 31.0, wpos.y);
	vec2 uv_y = vec2(ang * rad, rad);
	// The angle wraps round behind the axis: take its gradient from the
	// position instead, so there's no seam.
	vec2 dpx = dFdx(wpos.xz);
	vec2 dpy = dFdy(wpos.xz);
	float dax = dot(dpx, tang);
	float day = dot(dpy, tang);
	float drx = dot(dpx, radial);
	float dry = dot(dpy, radial);
	float dyx = dFdx(wpos.y);
	float dyy = dFdy(wpos.y);
	if (w.x > 0.02) {
		add_stone(st, stone_at(uv_r, vec2(dax, dyx), vec2(day, dyy), wy), w.x);
	}
	if (w.y > 0.02) {
		add_stone(st, stone_at(uv_t, vec2(drx, dyx), vec2(dry, dyy), wy), w.y);
	}
	if (w.z > 0.02) {
		add_stone(st, stone_at(uv_y, vec2(dax, drx), vec2(day, dry), wy), w.z);
	}
	float wsum = (w.x > 0.02 ? w.x : 0.0) + (w.y > 0.02 ? w.y : 0.0) + (w.z > 0.02 ? w.z : 0.0);
	float inv = 1.0 / max(wsum, 1e-4);
	vec3 c = st.c * inv;
	float joint = st.joint * inv;
	float crack = st.crack * inv;
	float arris = st.arris * inv;
	float grain = st.grain * inv;
	float pits = st.pits * inv;
	float streaks = st.streaks * inv;
	float fine = st.fine * inv;
	float clump = st.clump * inv;
	float patches = st.patches * inv;
	vec3 mtex = st.moss * inv;

	// Moss: thick along every ledge and on top of things, in the joints and
	// cracks, rising from the damp foot of the walls, in patches where the
	// water runs.
	float up = smoothstep(0.3, 0.75, n.y);
	float damp = 1.0 - smoothstep(0.3, 5.0, wpos.y - ground_y);
	float moss = max(up * 0.8, damp * 0.85);
	moss = max(moss, max(joint, crack) * 0.8 * smoothstep(0.35, 0.6, clump));
	moss = max(moss, streaks * smoothstep(0.55, 0.75, clump) * 0.8);
	moss = max(moss, patches);
	// Ragged edges, eaten into by the fine noise.
	moss *= smoothstep(0.2, 0.5, clump * 0.6 + fine * 0.5 + moss * 0.3);
	moss = clamp(moss * overgrowth * 1.1, 0.0, 1.0);
	// The photo's moss, a touch darker and duller in the shade of the walls,
	// thinning to the old dark moss at its edges.
	float mlum = dot(mtex, vec3(0.3, 0.59, 0.11));
	vec3 mc = mtex * mix(0.85, 1.0, up);
	mc = mix(mix(moss_dark, c, 0.4), mc, smoothstep(0.05, 0.4, moss));
	c = mix(c, mc, moss);

	// Keep the model's glass, gold lights and red emblems.
	vec3 baked = texture(baked_albedo, UV).rgb;
	float lum = dot(baked, vec3(0.3, 0.59, 0.11));
	float sat = max(max(baked.r, baked.g), baked.b) - min(min(baked.r, baked.g), baked.b);
	float glass = (1.0 - smoothstep(0.035, 0.07, lum)) * step(baked.r, baked.b + 0.01);
	float greenish = step(baked.r, baked.g * 0.95) * step(baked.b, baked.g * 0.7);
	float accent = smoothstep(0.32, 0.45, sat) * step(0.12, lum) * (1.0 - greenish);
	float keep = clamp(max(glass, accent), 0.0, 1.0) * baked_strength;

	ALBEDO = mix(c, baked, keep);
	ROUGHNESS = mix(mix(0.82 + 0.1 * grain, 0.96, moss), 0.12, glass * baked_strength);
	METALLIC = accent * baked_strength * 0.6;
	EMISSION = ALBEDO * fill * (1.0 - smoothstep(fill_radius - 2.0, fill_radius + 1.0, rad)) * (1.0 - keep);
	SPECULAR = mix(0.4, 0.6, glass);

	// Relief: the worn arrises and joints, the cracks, the grain and pits,
	// the moss standing proud (screen-space bump).
	float height = -arris * 0.5 - joint * 0.6 - crack * 0.5 + grain * 0.35 - pits * 0.4 + moss * (0.4 + mlum * 2.2);
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	float dhx = dFdx(height);
	float dhy = dFdy(height);
	vec3 nn = normalize(NORMAL);
	vec3 r1 = cross(dpdy, nn);
	vec3 r2 = cross(nn, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dhx * r1 + dhy * r2);
	NORMAL = normalize(abs(det) * nn - grad * 0.012 * (1.0 - keep));
	NORMAL_MAP = texture(baked_normal, UV).rgb;
	NORMAL_MAP_DEPTH = 0.0;
	AO = 1.0 - 0.4 * max(joint, crack);
	AO_LIGHT_AFFECT = 0.3;
}
