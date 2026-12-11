shader_type spatial;

// Salvage in the junk piles (world/junk/junk_pile.gd): the parts kit's own
// colour, metal/roughness and normal maps, weathered for lying out in the
// forest. Duller and rougher than new metal, rust and grime in patches,
// dirt splashed up from the ground, dust and needles on the tops.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
// glTF layout: green roughness, blue metal.
uniform sampler2D metal_rough_tex : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
uniform float normal_strength = 0.9;

// Height of the ground under the piles (world y), set by junk_pile.gd.
uniform float ground_y = 0.0;
uniform vec3 dirt_color : source_color = vec3(0.30, 0.22, 0.15);
uniform float dirt_height = 0.35;
uniform vec3 rust_color : source_color = vec3(0.42, 0.2, 0.09);
uniform float rust = 0.3;
uniform vec3 dust_color : source_color = vec3(0.4, 0.36, 0.27);
uniform float dust = 0.4;
// Overall darkening of the kit's bright, clean metal.
uniform float dull = 0.6;
uniform float metal_scale = 0.7;

varying vec3 world_pos;
varying vec3 world_nrm;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	return noise(p) * 0.55 + noise(p * 2.3) * 0.3 + noise(p * 5.1) * 0.15;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 base = texture(albedo_tex, UV).rgb;
	vec3 mr = texture(metal_rough_tex, UV).rgb;
	float metal = mr.b * metal_scale;
	float rough = mr.g;

	// Weathered: a little greyer and darker.
	float grey = dot(base, vec3(0.3, 0.59, 0.11));
	vec3 col = mix(base, vec3(grey), 0.25) * dull;

	// Rust and grime in patches, heavier in the crevices (dark texels).
	float n = fbm(world_pos * 3.5);
	float crevice = 1.0 - smoothstep(0.08, 0.35, grey);
	float r = smoothstep(0.55, 0.8, n + crevice * 0.25) * rust;
	col = mix(col, rust_color * (0.7 + 0.6 * noise(world_pos * 9.0)), r);
	metal *= 1.0 - r;
	rough = mix(rough, 0.95, r);

	// Dirt splashed up from the ground.
	float up = world_pos.y - ground_y;
	float d = 1.0 - smoothstep(0.0, dirt_height * (0.6 + 0.8 * noise(world_pos * 3.0)), up);
	col = mix(col, dirt_color, d * 0.85);
	metal *= 1.0 - d;
	rough = mix(rough, 1.0, d);

	// Dust and needles settled on the upward faces.
	float top = smoothstep(0.55, 0.9, world_nrm.y) * smoothstep(0.35, 0.65, fbm(world_pos * 4.0 + 7.0));
	col = mix(col, dust_color, top * dust);
	metal *= 1.0 - top * dust;
	rough = mix(rough, 1.0, top * dust);

	ALBEDO = col;
	METALLIC = metal;
	ROUGHNESS = clamp(mix(rough, 1.0, 0.25), 0.0, 1.0);
	SPECULAR = 0.4;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_strength;
}
