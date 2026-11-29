shader_type canvas_item;

// The speedometer ring: only the tick marks of the user's ring_04
// (art/speed_ring.png), not its metal, drawn in the dashboard's amber.
// The ticks light from the start of the scale round to `fill` (0..1) of
// the way along it; the rest stay dim.

uniform float fill = 0.0;
uniform vec4 amber : source_color = vec4(1.0, 0.65, 0.13, 1.0);
uniform float dim = 0.18;
// The ring's centre in the image (UV), and its scale: where it starts
// (degrees, 0 = right, clockwise on screen) and how far it runs.
uniform vec2 centre = vec2(0.4963, 0.5036);
uniform float aspect = 1.0864;
uniform float start_deg = 125.0;
uniform float sweep_deg = 290.0;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec2 d = (UV - centre) * vec2(aspect, 1.0);
	float a = degrees(atan(d.y, d.x));
	float rel = mod(a - start_deg + 720.0, 360.0);
	// The ticks: where the art is bright amber.
	float tick = smoothstep(0.6, 0.82, c.r) * smoothstep(0.34, 0.52, c.g) * c.a;
	float on = step(rel, fill * sweep_deg) * step(0.001, fill);
	COLOR = vec4(amber.rgb, tick * mix(dim, 1.0, on));
}
