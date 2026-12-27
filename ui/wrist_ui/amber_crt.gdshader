shader_type spatial;
render_mode unshaded, fog_disabled;

// The wrist terminal's screen as an old amber CRT: the terminal UI's
// brightness is what the phosphor gives off. Dim is burnt orange, bright
// is gold, and big bright areas go yellow; it glows onto a warm grey-brown
// glass. Shown by a camera of its own with plain colours (see
// wrist_terminal_view.gd), as the close-up's AgX washes out strong ambers.

// All colours here are sRGB values, as drawn, so no source_color.
uniform sampler2D screen_tex : filter_linear, repeat_disable;
uniform vec2 screen_px = vec2(1280.0, 800.0);
uniform float glow : hint_range(0.0, 2.0) = 1.0;
uniform vec3 glass = vec3(0.235, 0.184, 0.129);

// --- shared with the preview
const float DARK = 0.15;
const float FULL = 0.70;
const int TAPS = 40;

float lum(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

float beam(vec3 c) {
	return pow(clamp((lum(c) - DARK) / (FULL - DARK), 0.0, 1.12), 1.5);
}

// Phosphor colour for how hard it's lit.
vec3 phosphor(float e) {
	vec3 c = mix(vec3(0.0), vec3(0.56, 0.27, 0.02), smoothstep(0.0, 0.4, e));
	c = mix(c, vec3(1.0, 0.62, 0.09), smoothstep(0.35, 0.85, e));
	c = mix(c, vec3(1.0, 0.72, 0.17), smoothstep(0.8, 1.1, e));
	return mix(c, vec3(1.0, 0.93, 0.12), smoothstep(1.2, 1.6, e));
}

vec3 crt(sampler2D tex, vec2 uv, vec2 px, float amount, vec3 glass_c) {
	vec3 c = texture(tex, uv).rgb;
	float e = beam(c);
	// Light spilt from round about: a tight halo and a wide one.
	float near = 0.0;
	float wide = 0.0;
	float wn = 0.0;
	float ww = 0.0;
	for (int i = 0; i < TAPS; i++) {
		float f = (float(i) + 0.5) / float(TAPS);
		float a = float(i) * 2.39996;
		vec2 d = vec2(cos(a), sin(a)) * sqrt(f);
		float w = exp(-3.0 * f);
		near += beam(texture(tex, uv + d * 9.0 / px).rgb) * w;
		wide += beam(texture(tex, uv + d * 34.0 / px).rgb) * w;
		wn += w;
		ww += w;
	}
	near = near / wn * amount;
	wide = wide / ww * amount;
	// The glass keeps the UI's own grain and dark corners.
	vec3 base = glass_c * clamp(lum(c) / 0.125, 0.35, 1.25);
	vec2 q = (uv - 0.5) * 2.0;
	base *= 1.0 - 0.45 * smoothstep(0.5, 1.6, dot(q, q));
	float lit = clamp(e * 1.6, 0.0, 1.0);
	vec3 halo = vec3(0.95, 0.46, 0.04) * (near * 0.75 + wide * 0.45);
	// Dark letters on a lit area stay dark.
	halo *= 1.0 - 0.9 * smoothstep(0.35, 0.8, near);
	vec3 col = base * (1.0 - lit) + phosphor(e + e * e * near * 0.5);
	return col + halo * (1.0 - lit * 0.85);
}
// --- end shared

vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void fragment() {
	ALBEDO = to_linear(clamp(crt(screen_tex, UV, screen_px, glow, glass), 0.0, 1.0));
}
