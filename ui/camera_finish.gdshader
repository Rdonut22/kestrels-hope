shader_type canvas_item;
render_mode blend_mul;

// The camera finish over the 3D world (ui/camera_finish.gd): a soft
// vignette and faint moving film grain, multiplied over what's beneath, so
// nothing has to read the screen back.

uniform float vignette = 0.16;  // how dark the corners get
uniform float grain = 0.035;    // grain depth

float hash(vec2 p) {
	p = fract(p * vec2(443.897, 441.423));
	p += dot(p, p.yx + 19.19);
	return fract((p.x + p.y) * p.x);
}

void fragment() {
	vec2 d = UV - 0.5;
	d.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float v = 1.0 - vignette * smoothstep(0.35, 0.95, length(d) * 1.25);
	float n = hash(FRAGCOORD.xy + floor(TIME * 24.0) * vec2(17.0, 31.0));
	COLOR = vec4(vec3(v * (1.0 - grain * n)), 1.0);
}
