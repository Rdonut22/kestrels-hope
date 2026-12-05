shader_type spatial;
render_mode fog_disabled;

// The mountain ridges round the horizon (tools/build_scenes.gd
// _build_far_mountains, the user's ridge model): its own colour, relief and
// roughness maps, fading into the sky's haze with distance and low down, like the
// old far mountains (world/far_mountain.gdshader). They ignore the scene
// fog (they're far beyond it); world_tint and haze are set by day_night.gd.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
// Roughness in green, metal in blue (the model's own map).
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap;
uniform vec3 haze : source_color = vec3(0.52, 0.7, 0.66);
uniform vec3 world_tint : source_color = vec3(1.0);
uniform float haze_start = 900.0;
uniform float haze_end = 5000.0;
uniform float haze_max : hint_range(0.0, 1.0) = 0.4;
// Far-off haze leans towards the sky's blue rather than the forest fog's green.
uniform vec3 sky_haze : source_color = vec3(0.6, 0.72, 0.84);
// The glinting crystal in the user's textures, kept a little brighter.
uniform float glint = 0.35;
uniform float contrast = 1.8;
uniform float brighten = 1.3;
// 1 for the rebuilt ridges (tools/make_ridges.gd): colour baked straight
// down onto them, no normal map of their own. Their steep faces, where the
// bake is stretched, are painted as rock instead.
uniform float baked = 0.0;
// Rock detail seen from three sides (world/cliffs' rock tile), at two sizes
// (metres), so the ridges aren't smooth up close.
uniform sampler2D detail_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float detail_tile = 60.0;
uniform float detail_big = 260.0;
uniform float detail_strength = 0.55;

// Ridges standing in the sea (tools/build_scenes.gd gives these sea_y,
// the sea's height): a notch worn into the rock just above the water, deep
// in shadow with the water's light playing in it, a dark wet band over it,
// and surf breaking white against the foot, bursting higher here and
// there. Their foam on the water round them is far_ridge_surf.gdshader
// (this material's next pass). Off (far below everything) by default.
uniform float sea_y = -100000.0;
uniform float notch_height = 26.0;
uniform float notch_depth = 16.0;

varying vec3 v_wpos;
varying vec3 v_wnrm;

float r_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float r_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(r_hash(i), r_hash(i + vec2(1.0, 0.0)), f.x), mix(r_hash(i + vec2(0.0, 1.0)), r_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec3 tri(sampler2D t, vec3 p, vec3 w, float scale) {
	return texture(t, vec2(p.z, -p.y) / scale).rgb * w.x
		+ texture(t, p.xz / scale).rgb * w.y
		+ texture(t, vec2(p.x, -p.y) / scale).rgb * w.z;
}

// Its normal map likewise, as a world-space normal.
vec3 tri_normal(sampler2D t, vec3 p, vec3 n, vec3 w, float scale, float k) {
	vec3 tx = (texture(t, vec2(p.z, -p.y) / scale).rgb * 2.0 - 1.0) * vec3(k, k, 1.0);
	vec3 ty = (texture(t, p.xz / scale).rgb * 2.0 - 1.0) * vec3(k, k, 1.0);
	vec3 tz = (texture(t, vec2(p.x, -p.y) / scale).rgb * 2.0 - 1.0) * vec3(k, k, 1.0);
	vec3 nx = vec3(tx.z * sign(n.x), -tx.y, tx.x);
	vec3 ny = vec3(ty.x, ty.z * sign(n.y), ty.y);
	vec3 nz = vec3(tz.x, -tz.y, tz.z * sign(n.z));
	return normalize(n + (nx - vec3(sign(n.x), 0.0, 0.0)) * w.x
		+ (ny - vec3(0.0, sign(n.y), 0.0)) * w.y
		+ (nz - vec3(0.0, 0.0, sign(n.z))) * w.z);
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	// The notch: the rock's steep faces just above the sea pulled back
	// into it, deepest a little above the water, its roof rounding back
	// out, deeper and shallower along the shore.
	float h = v_wpos.y - sea_y;
	float side = length(v_wnrm.xz);
	if (side > 0.2 && h > -6.0 && h < notch_height * 1.8) {
		float t = h / notch_height;
		float prof = smoothstep(-0.3, 0.2, t) * (1.0 - smoothstep(0.5, 1.6, t));
		float vary = 0.45 + 1.1 * r_noise(v_wpos.xz * 0.012);
		vec3 d = -vec3(v_wnrm.x, 0.0, v_wnrm.z) / side * notch_depth * prof * vary * smoothstep(0.2, 0.55, side);
		VERTEX += inverse(mat3(MODEL_MATRIX)) * d;
		v_wpos += d;
	}
}

void fragment() {
	vec3 col = texture(albedo_tex, UV).rgb;
	vec3 n = normalize(v_wnrm);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z;
	float dcam = distance(v_wpos, CAMERA_POSITION_WORLD);
	if (baked > 0.5) {
		// Steep faces: the bake smears down them in streaks, so they take
		// the colour of the slopes round about (a blurred look) as bare,
		// darker rock, with any snow and moss kept to the ledges.
		float steep = 1.0 - smoothstep(0.3, 0.62, n.y);
		vec3 around = textureLod(albedo_tex, UV, 4.0).rgb;
		vec3 rock = mix(vec3(dot(around, vec3(0.3, 0.55, 0.15))), around, 0.8) * 0.92;
		// The crystal is left as it is.
		float crystal = smoothstep(0.06, 0.2, col.b - col.r);
		col = mix(col, rock, steep * 0.5 * (1.0 - crystal));
	}
	// Rock grain: light and dark from the detail texture, at two sizes.
	vec3 d1 = tri(detail_tex, v_wpos, w, detail_tile);
	vec3 d2 = tri(detail_tex, v_wpos + vec3(37.0, 11.0, 5.0), w, detail_big);
	float g = dot(d1, vec3(0.33)) * 0.5 + dot(d2, vec3(0.33)) * 0.5;
	col *= mix(1.0, clamp(g * 2.1, 0.4, 1.6), detail_strength);
	// More contrast than the texture's own: from this far, its dark rock and
	// white snow blur into a pale middle tone; this keeps the rock dark and
	// the snow and crystal bright, as on the model up close.
	// Closer in, the rock needs less of it, or it turns black.
	float c = mix(1.3, contrast, smoothstep(700.0, 2200.0, dcam));
	col = clamp(pow(col, vec3(c)) * brighten, 0.0, 1.0);
	// At the sea: the notch's shadow, wet rock, the surf.
	float wet_k = 0.0;
	float h = v_wpos.y - sea_y;
	if (h < notch_height * 3.0 + 30.0) {
		vec2 xz = v_wpos.xz;
		float along = (xz.x + xz.y) * 0.7071;
		float top = notch_height * (0.6 + 0.8 * r_noise(xz * 0.015));
		// Deep shade under the notch's roof, ragged along its top.
		float shade = (1.0 - smoothstep(top * 0.55, top + 1.5, h + (r_noise(xz * 0.08) - 0.5) * 4.0));
		// Light thrown up off the water, rippling in the shade.
		float caus = r_noise(vec2(along * 0.09 + TIME * 0.35, h * 0.35 - TIME * 0.5));
		caus = pow(caus * r_noise(vec2(along * 0.13 - TIME * 0.25, h * 0.5 + TIME * 0.3)) * 2.2, 3.0);
		col = mix(col, col * vec3(0.16, 0.2, 0.21), shade * 0.92);
		col += vec3(0.35, 0.6, 0.6) * caus * shade * 0.4;
		// Wet rock above it, darker where the waves reach.
		float wet = 1.0 - smoothstep(top, top + 6.0 + 14.0 * r_noise(xz * 0.03), h);
		col *= mix(1.0, 0.6, wet * (1.0 - shade));
		wet_k = wet;
		// Surf: white water at the foot, bursting up the rock here and
		// there as the swells come in.
		float t = TIME;
		float hit = smoothstep(0.5, 0.92, r_noise(vec2(along * 0.01 - t * 0.07, t * 0.12)));
		float reach = 4.0 + hit * (14.0 + 30.0 * r_noise(vec2(along * 0.05, t * 0.2)));
		float foam = (1.0 - smoothstep(reach * 0.45, reach, h)) * smoothstep(-2.0, -0.2, h);
		foam *= smoothstep(0.25, 0.6, r_noise(vec2(along * 0.12 + t * 0.4, h * 0.25 - t * 1.6)) + (1.0 - clamp(h / reach, 0.0, 1.0)) * 0.6);
		col = mix(col, vec3(0.92, 0.96, 0.97), clamp(foam, 0.0, 1.0) * 0.9);
		// Under the water: sunk into the sea's colour.
		col = mix(col, vec3(0.05, 0.2, 0.24), smoothstep(-0.5, -6.0, h) * 0.85);
	}
	float d = dcam;
	float k = smoothstep(haze_start, haze_end, d) * haze_max;
	// Thicker haze low down, where the ridges meet the land or the sea.
	k = max(k, (1.0 - smoothstep(-100.0, 60.0, v_wpos.y)) * haze_max * 0.7);
	vec3 hz = mix(haze, sky_haze * dot(haze, vec3(0.33)) / 0.72, 0.6);
	ALBEDO = mix(col * world_tint, hz * world_tint, k);
	// Cyan crystal shows through the haze a little.
	float cyan = smoothstep(0.08, 0.25, col.b - col.r) * smoothstep(0.3, 0.6, col.g);
	EMISSION = col * cyan * glint * (1.0 - k) * world_tint;
	vec3 orm = vec3(1.0);
	if (baked > 0.5) {
		vec3 wn2 = tri_normal(detail_nrm, v_wpos, n, w, detail_tile, 0.8);
		wn2 = normalize(mix(wn2, tri_normal(detail_nrm, v_wpos + vec3(37.0, 11.0, 5.0), n, w, detail_big, 0.8), 0.5));
		NORMAL = normalize((VIEW_MATRIX * vec4(wn2, 0.0)).xyz);
	} else {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		orm = texture(orm_tex, UV).rgb;
	}
	// Matte rock and snow (a glossy surface catches the bright sky and
	// washes the colours out at this distance).
	ROUGHNESS = mix(mix(max(orm.g, 0.85), 0.45, wet_k), 1.0, k);
	SPECULAR = 0.15;
	METALLIC = 0.0;
}
