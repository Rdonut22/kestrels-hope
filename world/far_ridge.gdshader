shader_type spatial;
render_mode fog_disabled, specular_disabled;

// The mountain ridges round the horizon (tools/build_scenes.gd
// _build_far_mountains, the user's two ridge models): their own painted
// colours, fading into the sky's haze with distance and low down, like the
// old far mountains (world/far_mountain.gdshader). They ignore the scene
// fog (they're far beyond it); world_tint and haze are set by day_night.gd.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec3 haze : source_color = vec3(0.52, 0.7, 0.66);
uniform vec3 world_tint : source_color = vec3(1.0);
uniform float haze_start = 500.0;
uniform float haze_end = 4200.0;
uniform float haze_max : hint_range(0.0, 1.0) = 0.6;
// Far-off haze leans towards the sky's blue rather than the forest fog's green.
uniform vec3 sky_haze : source_color = vec3(0.6, 0.72, 0.84);
// The glinting crystal in the user's textures, kept a little brighter.
uniform float glint = 0.35;

varying vec3 v_wpos;

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 col = texture(albedo_tex, UV).rgb;
	float d = distance(v_wpos, CAMERA_POSITION_WORLD);
	float k = smoothstep(haze_start, haze_end, d) * haze_max;
	// Thicker haze low down, where the ridges meet the land or the sea.
	k = max(k, (1.0 - smoothstep(-60.0, 160.0, v_wpos.y)) * haze_max);
	vec3 hz = mix(haze, sky_haze * dot(haze, vec3(0.33)) / 0.72, 0.6);
	ALBEDO = mix(col * world_tint, hz * world_tint, k);
	// Cyan crystal shows through the haze a little.
	float cyan = smoothstep(0.08, 0.25, col.b - col.r) * smoothstep(0.3, 0.6, col.g);
	EMISSION = col * cyan * glint * (1.0 - k) * world_tint;
	ROUGHNESS = 1.0;
}
