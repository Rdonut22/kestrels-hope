shader_type spatial;
// The greenhouse battery tower's shell (world/models/tower_blue.tres, the
// same textures and settings), with a doorway cut through it: everything
// inside the door box (door_space, door_half) is left out. Used by
// world/greenhouse_tower.gd.
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx, fog_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D metallic_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D roughness_tex : hint_roughness_r, filter_linear_mipmap, repeat_enable;
uniform sampler2D emission_tex : source_color, hint_default_black, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float metallic = 0.35;
uniform float emission_energy = 3.0;
uniform mat4 door_space;
uniform vec3 door_half = vec3(0.0);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 dq = (door_space * vec4(wpos, 1.0)).xyz;
	if (all(lessThan(abs(dq), door_half))) {
		discard;
	}
	ALBEDO = texture(albedo_tex, UV).rgb;
	METALLIC = metallic * texture(metallic_tex, UV).r;
	ROUGHNESS = texture(roughness_tex, UV).r;
	SPECULAR = 0.5;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	EMISSION = texture(emission_tex, UV).rgb * emission_energy;
}
