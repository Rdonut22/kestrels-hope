shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

// The heater's burnt-out coil: the user's copper coil (models/copper_coil.glb,
// its own textures) charred where it shorted. In the coil model's space
// (length along X, -0.95..0.95): a burn centred on BURN_AT that blackens the
// winding to soot, rings of heat-tint oxide (straw, bronze, purple, blue)
// round the burn, flaking char, all broken up by noise so it isn't a band.
// `ember` (0..1, from heater_panel.gd) makes the hot spot glow while it
// arcs.

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic;
// glTF metallic-roughness: G roughness, B metal.
uniform sampler2D orm_texture : hint_default_white, filter_linear_mipmap_anisotropic;
uniform float ember : hint_range(0.0, 1.0) = 0.0;
uniform float burn_at = 0.18;
uniform float burn_width = 0.62;

varying vec3 v_obj;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i + vec3(0, 0, 0)), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec3(1.7, 9.2, 4.1);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_obj = VERTEX;
}

void fragment() {
	vec3 base = texture(albedo_texture, UV).rgb;
	vec4 orm = texture(orm_texture, UV);
	float n = fbm(v_obj * vec3(4.0, 9.0, 9.0));
	float fine = fbm(v_obj * 38.0);
	// Distance from the burn along the coil, wobbled by noise.
	float d = abs(v_obj.x - burn_at) / burn_width + (n - 0.5) * 0.7;
	float heat = clamp(1.0 - d, 0.0, 1.0);
	// Heat tint: straw -> bronze -> purple -> blue -> soot towards the burn.
	vec3 straw = vec3(0.62, 0.45, 0.2);
	vec3 bronze = vec3(0.45, 0.22, 0.1);
	vec3 purple = vec3(0.22, 0.09, 0.2);
	vec3 blue = vec3(0.08, 0.11, 0.2);
	vec3 soot = vec3(0.018, 0.016, 0.015);
	vec3 tint = mix(straw, bronze, smoothstep(0.1, 0.3, heat));
	tint = mix(tint, purple, smoothstep(0.3, 0.48, heat));
	tint = mix(tint, blue, smoothstep(0.48, 0.6, heat));
	float charred = smoothstep(0.55, 0.8, heat + (fine - 0.5) * 0.35);
	vec3 col = mix(base, base * tint * 2.2, smoothstep(0.05, 0.25, heat) * 0.85);
	col = mix(col, soot * (0.6 + fine * 0.8), charred);
	// Flecks of bright copper where the char has flaked off.
	float flake = step(0.82, fine) * charred * step(0.5, n);
	col = mix(col, base * 1.1, flake * 0.7);
	ALBEDO = col;
	ROUGHNESS = mix(orm.g, 0.92, charred * (1.0 - flake));
	METALLIC = mix(orm.b, 0.05, charred * (1.0 - flake));
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	NORMAL_MAP_DEPTH = 1.0 + charred * 0.6;
	// The hot spot at the very heart of the burn, glowing while it arcs.
	float core = smoothstep(0.82, 0.98, heat) * (0.6 + fine * 0.8);
	EMISSION = vec3(1.0, 0.36, 0.08) * core * ember * 3.0;
}
