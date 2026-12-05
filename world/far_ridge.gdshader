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

varying vec3 v_wpos;
varying vec3 v_wnrm;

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
	ROUGHNESS = mix(max(orm.g, 0.85), 1.0, k);
	SPECULAR = 0.15;
	METALLIC = 0.0;
}
