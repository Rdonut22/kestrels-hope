shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;

// The hoverbike's amber CRT (world/vehicles/dashboard/bike_screen.gd): the
// dashboard's picture with a little phosphor glow, a fine dot grid,
// scanlines, faint noise and a darker rim; and the tube's power-on and
// power-off (the picture opens out from a bright line, and collapses back
// to one).

uniform sampler2D picture : source_color, filter_linear, repeat_disable;
// 0 off .. 1 on: below 0.5 the picture is a horizontal line opening out
// (0.0 a dot, 0.25 a full-width line, 1.0 the whole picture).
uniform float power = 1.0;
uniform float brightness = 0.9;
uniform float glow = 0.55;
uniform float scanlines = 0.22;
uniform float scan_count = 300.0;
uniform vec2 dots = vec2(400.0, 240.0);
uniform float dot_strength = 0.18;
uniform float noise = 0.035;
uniform float flicker = 0.015;
uniform vec3 off_color : source_color = vec3(0.012, 0.011, 0.01);
uniform vec3 black_level : source_color = vec3(0.02, 0.012, 0.004);
// The screen's corner rounding (in UV, of the height).
uniform float corner = 0.05;
uniform float aspect = 1.686;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = UV;
	// Power: open out from a line (and that line from a dot).
	float p = clamp(power, 0.0, 1.0);
	float open_y = smoothstep(0.25, 1.0, p);
	float open_x = smoothstep(0.0, 0.25, p);
	float half_h = mix(0.004, 0.5, open_y);
	float half_w = mix(0.004, 0.5, open_x);
	vec2 c = uv - 0.5;
	float inside = step(abs(c.y), half_h) * step(abs(c.x), half_w);
	vec2 src = vec2(c.x / max(half_w * 2.0, 0.0001), c.y / max(half_h * 2.0, 0.0001)) + 0.5;
	vec3 col = texture(picture, src).rgb;
	// Phosphor glow: a soft halo from a ring of taps.
	vec3 halo = vec3(0.0);
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.785398;
		halo += texture(picture, src + vec2(cos(a), sin(a) * aspect) * 0.006).rgb;
	}
	col += halo * 0.125 * glow;
	// Scanlines and the dot grid.
	float sl = 0.5 + 0.5 * cos(src.y * scan_count * 6.2831853);
	col *= 1.0 - scanlines * sl;
	vec2 cell = fract(src * dots) - 0.5;
	float dotm = smoothstep(0.5, 0.2, length(cell));
	col *= 1.0 - dot_strength * (1.0 - dotm);
	// Noise and a gentle flicker.
	float n = hash(floor(src * dots * 2.0) + floor(TIME * 24.0));
	col += (n - 0.5) * noise;
	col *= 1.0 - flicker * (0.5 + 0.5 * sin(TIME * 47.0));
	col = max(col, black_level) * brightness;
	// The line itself glows hot while it's thin.
	float thin = 1.0 - open_y;
	col += vec3(1.0, 0.7, 0.35) * thin * thin * thin * thin * step(0.001, p) * 1.2;
	// A darker rim, and rounded corners.
	vec2 q = abs(c) * vec2(aspect, 1.0);
	vec2 b = vec2(0.5 * aspect, 0.5) - corner;
	float d = length(max(q - b, 0.0)) - corner;
	float vig = 1.0 - 0.35 * smoothstep(0.25, 0.75, length(c * vec2(1.0, 1.2)));
	col *= vig;
	vec3 outc = mix(off_color, col, inside * step(0.0005, p));
	if (d > 0.0) {
		discard;
	}
	ALBEDO = outc;
}
