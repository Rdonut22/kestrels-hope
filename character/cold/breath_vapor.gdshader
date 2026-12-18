// Breath vapor (character/cold/breath_vapor.gd): each particle is a soft
// patch of condensing breath, never a disc. Its density is a gaussian with
// no edge at all, eaten away by domain-warped 3D noise that churns over
// time, so the outline is irregular and keeps changing. Young particles
// are a denser, smoother stream; as they age the noise threshold rises and
// they tear into thin wisps before fading. Lit by the scene (ambient, the
// cabin lamps, lightning) with some light passing through.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, diffuse_lambert;

uniform float opacity : hint_range(0.0, 1.0) = 0.22;
// How much the noise churns and warps the vapor.
uniform float turbulence : hint_range(0.0, 3.0) = 1.0;
uniform float churn_speed : hint_range(0.0, 3.0) = 0.45;
uniform vec3 tint : source_color = vec3(0.93, 0.95, 0.97);

varying float v_age;
varying float v_seed;

float h3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 3; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.4);
		a *= 0.5;
	}
	return s / 0.875;
}

void vertex() {
	// Face the camera, turned by the particle's own angle (as Godot's
	// particle billboards do), keeping its size.
	mat4 mw = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	float a = INSTANCE_CUSTOM.x;
	mw = mw * mat4(vec4(cos(a), -sin(a), 0.0, 0.0), vec4(sin(a), cos(a), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * mw;
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	v_age = INSTANCE_CUSTOM.y;
	v_seed = fract(float(INSTANCE_ID) * 0.6180339 + 0.123);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r2 = dot(p, p);
	// No edge: a gaussian that's already gone well inside the quad.
	float body = exp(-r2 * 3.2) * (1.0 - smoothstep(0.55, 1.0, r2));
	float t = TIME * churn_speed;
	vec3 q = vec3(p * 1.6 + v_seed * 23.0, t + v_seed * 7.0);
	vec3 warp = vec3(fbm(q + vec3(0.0, 0.0, 3.1)), fbm(q + vec3(5.2, 1.3, 0.0)), 0.0) - 0.5;
	float n = fbm(q * 1.15 + turbulence * 1.4 * warp);
	// Breaking up as it ages: the dense core thins into wisps.
	float thr = mix(0.3, 0.6, v_age);
	float wisp = smoothstep(thr - 0.2, thr + 0.24, n);
	float dens = body * mix(0.75 + 0.25 * n, wisp, smoothstep(0.05, 0.4, v_age));
	ALBEDO = tint;
	BACKLIGHT = tint * 0.5;
	ROUGHNESS = 1.0;
	NORMAL = vec3(0.0, 0.0, 1.0);
	ALPHA = clamp(dens * COLOR.a * opacity, 0.0, 1.0);
	if (ALPHA < 0.002) {
		discard;
	}
}
