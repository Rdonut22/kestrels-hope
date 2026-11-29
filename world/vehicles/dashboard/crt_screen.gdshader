shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;

// The hoverbike's amber screen (world/vehicles/dashboard/bike_screen.gd):
// the dashboard's picture in amber ink on warm dark brown, its shading and
// glow made of ordered-dither dots, with a soft light bleed, faint noise
// and a darker rim; and the tube's power-on and
// power-off (the picture opens out from a bright line, and collapses back
// to one).

uniform sampler2D picture : source_color, filter_linear, repeat_disable;
// 0 off .. 1 on: below 0.5 the picture is a horizontal line opening out
// (0.0 a dot, 0.25 a full-width line, 1.0 the whole picture).
uniform float power = 1.0;
uniform float brightness = 0.72;
uniform float glow = 0.55;
// Ordered dithering: shading is built from a 4x4 Bayer pattern of dots
// (this many dots across and down), in `levels` steps between the
// background and the ink.
uniform vec2 dither_cells = vec2(330.0, 190.0);
uniform float levels = 3.0;
uniform vec3 ink : source_color = vec3(0.86, 0.5, 0.16);
uniform vec3 alert_ink : source_color = vec3(0.95, 0.27, 0.14);
uniform vec3 background : source_color = vec3(0.13, 0.066, 0.02);
// A soft, undithered bleed of light round bright marks.
uniform float bleed = 0.22;
uniform float noise = 0.02;
uniform float flicker = 0.012;
uniform vec3 off_color : source_color = vec3(0.012, 0.011, 0.01);
// The screen's corner rounding (in UV, of the height).
uniform float corner = 0.07;
uniform float aspect = 1.686;

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int i = x + y * 4;
	int m[16] = int[16](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[i]) + 0.5) / 16.0;
}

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
	halo *= 0.125;
	// Shade: how bright (the picture is amber or red on black), and which
	// ink (red where it's red, amber elsewhere).
	float lum = max(col.r, max(col.g, col.b));
	float hlum = max(halo.r, max(halo.g, halo.b));
	vec3 hue = col / max(lum, 0.001);
	vec3 pen = mix(alert_ink, ink, smoothstep(0.3, 0.5, hue.g));
	float level = clamp(lum + hlum * glow * 0.6, 0.0, 1.0);
	level *= 1.0 - flicker * (0.5 + 0.5 * sin(TIME * 47.0));
	level += (hash(floor(src * dither_cells) + floor(TIME * 12.0)) - 0.5) * noise;
	// Ordered dither into a few steps.
	vec2 cellp = floor(src * dither_cells);
	float stepped = clamp(floor(level * levels + bayer4(cellp)) / levels, 0.0, 1.0);
	col = mix(background, pen, stepped) * brightness;
	// Light bleeding softly round the marks (as on the reference).
	col += pen * hlum * bleed;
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
