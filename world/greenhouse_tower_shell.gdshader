shader_type spatial;
// The greenhouse battery tower's shell (world/models/tower_blue.tres, the
// same textures and settings), weathered like the greenhouse round it:
// grime and damp darkening from the foot up, rust bleeding down in streaks
// and blooming in patches, and moss (the greenhouse's own, from the user's
// stump scan) on everything facing up, along the damp foot and in clumps.
// The lights dim where moss and rust cover them. A doorway is cut through
// it: everything inside the door box (door_space, door_half) is left out.
// Used by world/greenhouse_tower.gd.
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

group_uniforms weathering;
uniform sampler2D moss_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float moss_tile = 1.2;
// World height of the greenhouse floor (the damp starts there).
uniform float base_y = 0.0;
uniform float moss_amount : hint_range(0.0, 1.0) = 0.85;
uniform float rust_amount : hint_range(0.0, 1.0) = 0.8;
uniform float grime_amount : hint_range(0.0, 1.0) = 0.7;
uniform vec3 rust_dark : source_color = vec3(0.24, 0.11, 0.05);
uniform vec3 rust_light : source_color = vec3(0.66, 0.34, 0.13);
uniform vec3 moss_dark : source_color = vec3(0.14, 0.22, 0.07);
// The greenhouse's warm glow by day (world/greenhouse.gd sets it, as on
// the stone).
uniform vec3 fill = vec3(0.0);
group_uniforms;

varying vec3 wpos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p = p * 2.03 + 1.7;
		a *= 0.5;
	}
	return v;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 dq = (door_space * vec4(wpos, 1.0)).xyz;
	if (all(lessThan(abs(dq), door_half))) {
		discard;
	}
	vec3 albedo = texture(albedo_tex, UV).rgb;
	float metal = metallic * texture(metallic_tex, UV).r;
	float rough = texture(roughness_tex, UV).r;
	vec3 emit = texture(emission_tex, UV).rgb * emission_energy;

	// Which way the surface really faces (the kit's normals are smoothed),
	// and a surface coordinate in metres: across (round the tower) and up.
	vec3 face = normalize(cross(dFdx(wpos), dFdy(wpos)));
	float up = face.y;
	float across = abs(face.x) > abs(face.z) ? wpos.z : wpos.x;
	vec2 sp = abs(up) > 0.6 ? wpos.xz : vec2(across, wpos.y);
	float hgt = wpos.y - base_y;

	// Grime: damp darkening from the foot, and in broad stains.
	float stain = fbm(sp * 0.35 + 3.0);
	float damp = 1.0 - smoothstep(0.0, 5.0 + 3.0 * stain, hgt);
	float grime = clamp(damp * 0.8 + smoothstep(0.45, 0.8, stain) * 0.5, 0.0, 1.0) * grime_amount;

	// Rust: streaks bleeding down (stretched tall), blooms in patches, and
	// along the panel seams (the albedo's dark lines).
	float streak = fbm(vec2(across * 2.6, wpos.y * 0.12) + 9.0);
	float streaks = smoothstep(0.46, 0.64, streak) * smoothstep(0.25, 0.5, fbm(vec2(across * 0.4, wpos.y * 0.3)));
	float bloom = smoothstep(0.5, 0.68, fbm(sp * 0.9 + 21.0));
	float seam = 1.0 - smoothstep(0.08, 0.25, dot(albedo, vec3(0.33)));
	float rust = clamp(max(max(streaks, bloom), seam * smoothstep(0.4, 0.6, stain) * 0.7), 0.0, 1.0) * rust_amount;
	vec3 rcol = mix(rust_dark, rust_light, fbm(sp * 3.0 + 40.0));

	// Moss: on what faces up, along the damp foot, and in clumps climbing
	// the walls (thinner higher up).
	float clump = fbm(sp * 0.5 + 60.0);
	float moss = max(smoothstep(0.35, 0.7, up), damp * 0.9);
	moss = max(moss, smoothstep(0.5, 0.66, clump + 0.12 * (1.0 - smoothstep(0.0, 14.0, hgt))));
	moss *= smoothstep(0.25, 0.5, clump * 0.7 + fbm(sp * 2.2) * 0.5);
	moss = clamp(moss * moss_amount * 1.2, 0.0, 1.0);
	vec3 mtex = texture(moss_tex, sp / moss_tile).rgb;
	vec3 mcol = mix(moss_dark, mtex * 0.9, smoothstep(0.05, 0.45, moss));

	vec3 c = albedo * mix(1.0, 0.45, grime);
	c = mix(c, rcol * (0.8 + 0.4 * dot(albedo, vec3(0.33))), rust);
	c = mix(c, mcol, moss);
	ALBEDO = c;
	METALLIC = metal * (1.0 - rust) * (1.0 - moss);
	ROUGHNESS = mix(mix(rough, 0.9, rust), 0.95, moss);
	SPECULAR = 0.5;
	if (moss < 0.5) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
	EMISSION = emit * (1.0 - moss) * (1.0 - 0.6 * rust) * (1.0 - 0.4 * grime) + c * fill;
}
