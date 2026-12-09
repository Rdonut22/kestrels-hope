shader_type canvas_item;

// The minimap's panel (ui/minimap/minimap.gd): a rounded-rectangle window
// onto the survey map texture (minimap_map.png), centred on the player,
// north up, with a thin glowing amber border like the survey map's frame.

uniform sampler2D map_tex : source_color, filter_linear_mipmap, repeat_disable;
// The player's spot on the texture (0..1), and how far the window reaches
// from the centre to each edge, in texture units (x across, y down).
uniform vec2 centre_uv = vec2(0.5);
uniform vec2 reach_uv = vec2(0.2, 0.1);
// The panel's size in pixels (for an even border and corners).
uniform vec2 size_px = vec2(240.0, 240.0);
uniform float corner_px = 7.0;
uniform float border_px = 2.0;
uniform vec4 rim : source_color = vec4(0.96, 0.62, 0.22, 1.0);
uniform vec4 void_col : source_color = vec4(0.075, 0.04, 0.016, 1.0);
uniform float opacity = 1.0;

// Signed distance (px) to a rounded rectangle centred on 0 with half-size b.
float rbox(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + vec2(r);
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec2 uv = centre_uv + p * reach_uv;
	bool inside = uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0;
	vec3 col = inside ? texture(map_tex, uv).rgb : void_col.rgb;
	float d = rbox((UV - 0.5) * size_px, size_px * 0.5 - vec2(1.0), corner_px);
	// Slightly darker towards the edges.
	col *= mix(1.0, 0.72, smoothstep(-size_px.y * 0.3, 0.0, d));
	// Border line, and a soft glow just inside it.
	float line = 1.0 - smoothstep(border_px * 0.5, border_px * 0.5 + 1.0, abs(d + border_px * 0.5 + 0.5));
	float glow = (1.0 - smoothstep(0.0, 10.0, -d)) * 0.22;
	col = mix(col, rim.rgb, clamp(line + glow, 0.0, 1.0));
	float a = 1.0 - smoothstep(-0.5, 0.5, d);
	COLOR = vec4(col, a * opacity);
}
