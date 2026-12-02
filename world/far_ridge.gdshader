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

varying vec3 v_wpos;

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 col = texture(albedo_tex, UV).rgb;
	// More contrast than the texture's own: from this far, its dark rock and
	// white snow blur into a pale middle tone; this keeps the rock dark and
	// the snow and crystal bright, as on the model up close.
	col = clamp(pow(col, vec3(contrast)) * brighten, 0.0, 1.0);
	float d = distance(v_wpos, CAMERA_POSITION_WORLD);
	float k = smoothstep(haze_start, haze_end, d) * haze_max;
	// Thicker haze low down, where the ridges meet the land or the sea.
	k = max(k, (1.0 - smoothstep(-100.0, 60.0, v_wpos.y)) * haze_max * 0.7);
	vec3 hz = mix(haze, sky_haze * dot(haze, vec3(0.33)) / 0.72, 0.6);
	ALBEDO = mix(col * world_tint, hz * world_tint, k);
	// Cyan crystal shows through the haze a little.
	float cyan = smoothstep(0.08, 0.25, col.b - col.r) * smoothstep(0.3, 0.6, col.g);
	EMISSION = col * cyan * glint * (1.0 - k) * world_tint;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	vec3 orm = texture(orm_tex, UV).rgb;
	// Matte rock and snow (a glossy surface catches the bright sky and
	// washes the colours out at this distance).
	ROUGHNESS = mix(max(orm.g, 0.85), 1.0, k);
	SPECULAR = 0.15;
	METALLIC = 0.0;
}
