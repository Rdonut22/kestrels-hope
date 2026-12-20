shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

// The cabin heater (models/heater_module.glb, the user's Meshy "Energy Light
// Module"): its own textures, with everything painted as glowing (the three
// heating tubes, the amber readouts and lamps) found by colour and switched
// with `power`. Off, those parts are cold smoked glass and dead lamps; on,
// they glow from their own painted colours, breathing a little.

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic;
// glTF metallic-roughness: G roughness, B metal.
uniform sampler2D orm_texture : hint_default_white, filter_linear_mipmap_anisotropic;
uniform float power : hint_range(0.0, 1.0) = 0.0;
uniform float energy = 2.4;
// 0..1, from heater_unit.gd: the elements' slow shimmer.
uniform float shimmer = 0.0;

void fragment() {
	vec3 c = texture(albedo_texture, UV).rgb;
	vec4 orm = texture(orm_texture, UV);
	// Glowing paint: warm, saturated and bright (orange tubes, amber digits).
	float warm = smoothstep(0.18, 0.42, c.r - c.b) * smoothstep(0.38, 0.7, c.r);
	float hot = warm * smoothstep(0.15, 0.4, c.g);
	float glow = max(hot, warm * 0.6);
	// Cold: the same shapes, but dark smoky glass with a faint warm cast.
	float lum = dot(c, vec3(0.3, 0.55, 0.15));
	vec3 cold = vec3(0.05, 0.045, 0.042) + vec3(0.06, 0.04, 0.03) * lum;
	ALBEDO = mix(c, mix(cold, c * 0.55, power), glow);
	ROUGHNESS = mix(orm.g, mix(0.12, orm.g, power), glow);
	METALLIC = mix(orm.b, 0.0, glow);
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	float breathe = 0.92 + 0.08 * shimmer;
	EMISSION = c * c * glow * power * energy * breathe;
}
