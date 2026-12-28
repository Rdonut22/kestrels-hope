shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;

// Depth of field for the repair view. The GL Compatibility renderer has no
// camera depth of field, so this is a full-screen quad on the camera: past
// `focus` the room blurs, more the further it is. Nothing nearer is touched,
// and a sharp thing in front never smears into the blur behind it.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform float focus = 1.25;      // metres: sharp up to here
uniform float reach = 0.5;       // metres past that to the full blur
uniform float radius = 0.011;    // the full blur (of the screen's height)
uniform float amount = 0.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float blur_at(vec2 uv, mat4 inv) {
	vec4 v = inv * vec4(vec3(uv, textureLod(depth_tex, uv, 0.0).r) * 2.0 - 1.0, 1.0);
	return smoothstep(0.0, 1.0, (-v.z / v.w - focus) / reach);
}

void fragment() {
	float here = blur_at(SCREEN_UV, INV_PROJECTION_MATRIX) * amount;
	if (here < 0.02) {
		discard;
	}
	vec2 size = vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.0) * radius * here;
	vec3 sum = textureLod(screen, SCREEN_UV, 0.0).rgb;
	float n = 1.0;
	for (int i = 1; i < 22; i++) {
		float a = float(i) * 2.39996;
		vec2 uv = SCREEN_UV + vec2(cos(a), sin(a)) * sqrt(float(i) / 22.0) * size;
		float w = step(0.02, blur_at(uv, INV_PROJECTION_MATRIX));
		sum += textureLod(screen, uv, 0.0).rgb * w;
		n += w;
	}
	ALBEDO = sum / n;
}
