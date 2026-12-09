shader_type canvas_item;

// The minimap's disc (ui/minimap/minimap.gd): a round window onto the
// survey map texture (minimap_map.png), centred on the player, north up,
// with a soft dark edge, faint scan lines and an amber rim.

uniform sampler2D map_tex : source_color, filter_linear_mipmap, repeat_disable;
// The player's spot on the texture (0..1), and how far the window reaches
// from the centre to the rim, in texture units (x across, y down).
uniform vec2 centre_uv = vec2(0.5);
uniform vec2 reach_uv = vec2(0.2, 0.1);
uniform vec4 rim : source_color = vec4(0.96, 0.62, 0.22, 1.0);
uniform vec4 void_col : source_color = vec4(0.075, 0.04, 0.016, 1.0);
uniform float opacity = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	vec2 uv = centre_uv + p * reach_uv;
	bool inside = uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0;
	vec3 col = inside ? texture(map_tex, uv).rgb : void_col.rgb;
	// A little darker towards the edge.
	col *= mix(1.0, 0.7, smoothstep(0.6, 0.97, r));
	// The rim: a bright ring with a glow just inside it.
	// A thin bright line, like the survey map's frame, with a soft glow inside.
	float ring = smoothstep(0.955, 0.97, r) * (1.0 - smoothstep(0.978, 0.99, r));
	float glow = smoothstep(0.82, 0.965, r) * (1.0 - smoothstep(0.965, 0.975, r)) * 0.18;
	col = mix(col, rim.rgb, clamp(ring + glow, 0.0, 1.0));
	float a = 1.0 - smoothstep(0.985, 1.0, r);
	COLOR = vec4(col, a * opacity);
}
