shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, ambient_light_disabled;

// The bench scanner's sheet of light where it cuts through Meki: laid over
// each of his meshes (material_overlay), it lights only what the sheet is
// touching, so the line bends round his real shape. The light comes from
// above, so faces turned up catch more of it.

uniform vec3 axis = vec3(1.0, 0.0, 0.0);   // the way the sheet travels (world)
uniform float at = 0.0;                    // where it is along that
uniform float width = 0.0035;              // half the bright line (metres)
uniform vec4 color : source_color = vec4(1.0, 0.86, 0.62, 1.0);
uniform float level = 0.0;

varying vec3 world;
varying vec3 facing;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	float d = abs(dot(world, axis) - at);
	float line = 1.0 - smoothstep(width * 0.5, width, d);
	float spill = exp(-d * 55.0) * 0.16;
	float lit = 0.25 + 0.75 * clamp(facing.y * 0.6 + 0.45, 0.0, 1.0);
	ALBEDO = color.rgb * (line * 1.7 + spill) * lit * level;
}
