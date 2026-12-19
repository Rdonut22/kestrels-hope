shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

// Master surface upgrade: a drop-in replacement for an opaque, single-sided
// StandardMaterial3D that keeps all its textures and values, and adds
//   1. triplanar world-space detail (normal + micro roughness), which hides
//      UV tiling and gives crisp texture up close, fading out with distance;
//   2. low-frequency world-space variation of tint, brightness and roughness,
//      so repeated assets don't look stamped;
//   3. edge wear and cavity dirt from screen-space curvature, vertex colours
//      or the baked AO;
//   4. a top-down layer (dust, moss, moisture) on upward-facing surfaces;
//   5. optional parallax: a one-tap offset or a parallax occlusion loop.
//
// tools/upgrade_materials.gd converts StandardMaterial3D / ORMMaterial3D into
// ShaderMaterials with this shader and fills in the detail textures
// (materials/master_surface/*.res).
//
// Performance (GL Compatibility, as Kestrel's Hope uses): every feature is
// behind a uniform toggle. A uniform branch is the same for every pixel of a
// draw, so a disabled feature costs a skipped jump, not its texture reads.
//   base material:          3-6 taps (1 for roughness/metal/AO when packed ORM)
//   + detail:               6 taps (3 normal, 3 noise)
//   + macro / top layer:    1 tap (shared)
//   + parallax offset:      1 tap;  parallax occlusion: up to pom_max_layers + 2
// Nine samplers in all, within the 16 texture units a Mac's GL allows (Godot
// keeps some for shadows and the sky).
//
// Coordinates: VERTEX, NORMAL, TANGENT, BINORMAL are view space in fragment();
// v_world_pos / v_world_nrm carry world space for the triplanar and top-down
// parts. World +Y is up.

// ---------------------------------------------------------------- base ---
group_uniforms base;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// Multiply albedo by the vertex colour (StandardMaterial3D's
// vertex_color_use_as_albedo). Don't combine with wear_source "Vertex colour".
uniform bool use_vertex_color_albedo = false;
uniform vec3 uv1_scale = vec3(1.0);
uniform vec3 uv1_offset = vec3(0.0);
group_uniforms;

// ----------------------------------------------------- roughness/metal ---
group_uniforms surface;
uniform float roughness : hint_range(0.0, 1.0) = 1.0;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float specular : hint_range(0.0, 1.0) = 0.5;
// Packed ORM in roughness_texture (r AO, g roughness, b metallic): one read
// instead of three. Otherwise each value is read from its own texture's
// channel (a channel vector picks it: (0,1,0,0) is green, (1/3,1/3,1/3,0)
// grey), as glTF / Meshy imports pack roughness in G and metal in B.
uniform bool use_packed_orm = false;
uniform sampler2D roughness_texture : hint_roughness_g, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 roughness_channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform sampler2D metallic_texture : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 metallic_channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform bool ao_enabled = false;
uniform sampler2D ao_texture : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 ao_channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform float ao_light_affect : hint_range(0.0, 1.0) = 0.0;
group_uniforms;

// -------------------------------------------------------------- normal ---
group_uniforms normal_map;
uniform bool normal_enabled = false;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_scale : hint_range(-16.0, 16.0) = 1.0;
group_uniforms;

// ------------------------------------------------------------ emission ---
group_uniforms emission;
uniform bool emission_enabled = false;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform sampler2D emission_texture : source_color, hint_default_black, filter_linear_mipmap, repeat_enable;
// 0 add (colour + texture), 1 multiply (colour * texture), as StandardMaterial3D.
uniform int emission_operator : hint_enum("Add", "Multiply") = 0;
uniform float emission_energy : hint_range(0.0, 16.0) = 1.0;
group_uniforms;

// -------------------------------------------------- 1. triplanar detail ---
group_uniforms detail;
uniform bool detail_enabled = true;
// Tileable tangent-space normal map and a grey noise (materials/master_surface/).
uniform sampler2D detail_normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// Repeats per metre (2.0: the detail tiles every 50 cm).
uniform float detail_scale = 2.0;
uniform float detail_normal_strength : hint_range(0.0, 2.0) = 0.35;
uniform float detail_roughness_strength : hint_range(0.0, 1.0) = 0.12;
// Higher: sharper hand-over between the three projections.
uniform float detail_blend_sharpness : hint_range(1.0, 16.0) = 4.0;
// Metres from the camera: full detail up close, none past fade_end (no
// shimmer in the distance).
uniform float detail_fade_start = 3.0;
uniform float detail_fade_end = 12.0;
group_uniforms;

// ------------------------------------------------ 2. macro variation ---
group_uniforms macro_variation;
uniform bool macro_enabled = true;
// Shared grey noise: the macro layer, the detail roughness and the breakups.
uniform sampler2D variation_noise : hint_default_white, filter_linear_mipmap, repeat_enable;
// Repeats per metre (0.08: about every 12 m, blotches a few metres across).
uniform float macro_scale = 0.08;
uniform float macro_brightness : hint_range(0.0, 0.5) = 0.08;
uniform vec4 macro_tint : source_color = vec4(1.0, 0.93, 0.82, 1.0);
uniform float macro_tint_amount : hint_range(0.0, 1.0) = 0.25;
uniform float macro_roughness : hint_range(0.0, 0.5) = 0.08;
group_uniforms;

// ------------------------------------------- 3. edge wear and cavities ---
group_uniforms wear;
// Off; Curvature: from screen-space derivatives of the smooth normal (needs
// smooth-shaded edges; flat faces have none); Vertex colour: R edges, G
// cavities (baked in a modelling tool).
uniform int wear_source : hint_enum("Off", "Curvature", "Vertex colour") = 1;
// Curvature: the bend radius (m) at which wear is full. Larger: wider wear.
uniform float wear_curvature_radius = 0.04;
uniform float wear_edge_strength : hint_range(0.0, 1.0) = 0.5;
// Exposed edges: lighter, smoother, a little more metallic (paint rubbed off).
uniform float wear_edge_lighten : hint_range(1.0, 2.0) = 1.35;
uniform float wear_edge_roughness : hint_range(0.0, 1.0) = 0.35;
uniform float wear_edge_metallic : hint_range(0.0, 1.0) = 0.3;
// 0: a clean outline; 1: broken into chips by the noise.
uniform float wear_breakup : hint_range(0.0, 1.0) = 0.7;
uniform float cavity_strength : hint_range(0.0, 1.0) = 0.6;
uniform float cavity_darken : hint_range(0.0, 1.0) = 0.45;
// How much the baked AO also counts as dirt in the crevices.
uniform float cavity_from_ao : hint_range(0.0, 1.0) = 0.5;
group_uniforms;

// ---------------------------------------------- 4. top-down layer ---
group_uniforms top_layer;
uniform bool top_enabled = false;
// rgb the layer's colour, a how much of it replaces the surface (0 for
// moisture only).
uniform vec4 top_color : source_color = vec4(0.55, 0.5, 0.42, 1.0);
uniform float top_amount : hint_range(0.0, 1.0) = 0.5;
// World-up dot product where the layer starts, and over how much it grows.
uniform float top_threshold : hint_range(-1.0, 1.0) = 0.6;
uniform float top_softness : hint_range(0.01, 1.0) = 0.25;
uniform float top_roughness : hint_range(0.0, 1.0) = 0.9;
// 0 dry dust; 1 wet: darker and glossy.
uniform float top_wetness : hint_range(0.0, 1.0) = 0.0;
uniform float top_breakup : hint_range(0.0, 2.0) = 0.6;
// Settled dust fills the fine relief: blends the normal back toward the mesh's.
uniform float top_normal_soften : hint_range(0.0, 1.0) = 0.5;
group_uniforms;

// ------------------------------------------------------ 5. parallax ---
group_uniforms parallax;
uniform int pom_mode : hint_enum("Off", "Offset", "Occlusion") = 0;
uniform sampler2D height_texture : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform vec4 height_channel = vec4(1.0, 0.0, 0.0, 0.0);
// Bright is high; on: bright is deep (a depth map).
uniform bool height_invert = false;
// StandardMaterial3D's heightmap_scale (x 0.01 UV).
uniform float pom_scale : hint_range(-16.0, 16.0) = 5.0;
uniform int pom_min_layers : hint_range(1, 64) = 8;
uniform int pom_max_layers : hint_range(2, 64) = 24;
uniform vec2 pom_flip = vec2(1.0);
group_uniforms;

varying vec3 v_world_pos;
varying vec3 v_world_nrm;


void vertex() {
	UV = UV * uv1_scale.xy + uv1_offset.xy;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}


// A tangent-space normal from a texture sample (Godot's convention).
vec3 unpack_normal(vec3 c) {
	vec3 n;
	n.xy = c.xy * 2.0 - 1.0;
	n.z = sqrt(max(0.0, 1.0 - dot(n.xy, n.xy)));
	return n;
}


// Height (bright high) with explicit gradients, so mip selection stays
// right inside the parallax loop.
float sample_height(vec2 uv, vec2 dx, vec2 dy) {
	float h = dot(textureGrad(height_texture, uv, dx, dy), height_channel);
	return height_invert ? 1.0 - h : h;
}


// view_ts: tangent-space direction from the surface to the eye.
vec2 parallax_uv(vec2 uv, vec3 view_ts) {
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	if (pom_mode == 1) {
		float depth = 1.0 - sample_height(uv, dx, dy);
		return uv - view_ts.xy * depth * pom_scale * 0.01;
	}
	// Occlusion: step into the height field until the ray passes under it,
	// then interpolate between the last two steps. Fewer steps face-on.
	float layers = mix(float(pom_max_layers), float(pom_min_layers), abs(view_ts.z));
	float layer_depth = 1.0 / layers;
	vec2 delta = view_ts.xy * pom_scale * 0.01 / layers;
	vec2 ofs = uv;
	float depth = 1.0 - sample_height(ofs, dx, dy);
	float current = 0.0;
	for (int i = 0; i < 64; i++) {
		if (current >= depth || float(i) >= layers) {
			break;
		}
		ofs -= delta;
		depth = 1.0 - sample_height(ofs, dx, dy);
		current += layer_depth;
	}
	vec2 prev = ofs + delta;
	float after = depth - current;
	float before = (1.0 - sample_height(prev, dx, dy)) - current + layer_depth;
	float w = after / min(after - before, -1e-5);
	return mix(ofs, prev, clamp(w, 0.0, 1.0));
}


void fragment() {
	// The mesh's own smooth normal, before any mapping (view space).
	vec3 geo_n = NORMAL;
	vec2 uv = UV;

	// 5. Parallax first: everything below reads the shifted UV.
	if (pom_mode > 0) {
		vec3 view_ts = normalize(normalize(-VERTEX) * mat3(TANGENT * pom_flip.x, -BINORMAL * pom_flip.y, geo_n));
		uv = parallax_uv(uv, view_ts);
	}

	// ---- The original material.
	vec3 albedo = albedo_color.rgb * texture(albedo_texture, uv).rgb;
	if (use_vertex_color_albedo) {
		albedo *= COLOR.rgb;
	}
	float rough;
	float metal;
	float ao = 1.0;
	vec4 rs = texture(roughness_texture, uv);
	if (use_packed_orm) {
		rough = rs.g * roughness;
		metal = rs.b * metallic;
		if (ao_enabled) {
			ao = rs.r;
		}
	} else {
		rough = dot(rs, roughness_channel) * roughness;
		metal = dot(texture(metallic_texture, uv), metallic_channel) * metallic;
		if (ao_enabled) {
			ao = dot(texture(ao_texture, uv), ao_channel);
		}
	}
	vec3 n = geo_n;
	if (normal_enabled) {
		vec3 nm = unpack_normal(texture(normal_texture, uv).rgb);
		n = normalize(mix(geo_n, TANGENT * nm.x + BINORMAL * nm.y + geo_n * nm.z, normal_scale));
	}

	vec3 wn = normalize(v_world_nrm);
	// Noise values shared by the later layers (0.5: neutral).
	float fine_noise = 0.5;
	float macro_noise = 0.5;

	// ---- 1. Triplanar detail: three world-space projections, weighted by
	// how squarely the surface faces each axis.
	if (detail_enabled) {
		float fade = 1.0 - smoothstep(detail_fade_start, detail_fade_end, length(VERTEX));
		vec3 w = pow(abs(wn), vec3(detail_blend_sharpness));
		w /= max(w.x + w.y + w.z, 1e-5);
		vec3 p = v_world_pos * detail_scale;
		vec3 tx = unpack_normal(texture(detail_normal_texture, p.zy).rgb);
		vec3 ty = unpack_normal(texture(detail_normal_texture, p.xz).rgb);
		vec3 tz = unpack_normal(texture(detail_normal_texture, p.xy).rgb);
		// Whiteout blend of each projection with the world normal.
		tx = vec3(tx.xy + wn.zy, abs(tx.z) * wn.x);
		ty = vec3(ty.xy + wn.xz, abs(ty.z) * wn.y);
		tz = vec3(tz.xy + wn.xy, abs(tz.z) * wn.z);
		vec3 detail_wn = normalize(tx.zyx * w.x + ty.xzy * w.y + tz * w.z);
		// Add only the detail's bend to the already mapped normal.
		vec3 bend = (VIEW_MATRIX * vec4(detail_wn - wn, 0.0)).xyz;
		n = normalize(n + bend * detail_normal_strength * fade);
		// Offset so the noise doesn't line up with the normal detail.
		vec3 q = p * 1.37 + vec3(0.21, 0.47, 0.73);
		fine_noise = texture(variation_noise, q.zy).r * w.x + texture(variation_noise, q.xz).r * w.y
			+ texture(variation_noise, q.xy).r * w.z;
		rough += (fine_noise - 0.5) * 2.0 * detail_roughness_strength * fade;
	}

	// ---- 2. Macro variation: one planar read in world space; the height
	// term shears it so walls get variation too.
	if (macro_enabled || top_enabled) {
		vec3 mp = v_world_pos * macro_scale;
		macro_noise = texture(variation_noise, mp.xz + mp.y * vec2(0.37, 0.61)).r;
	}
	if (macro_enabled) {
		float s = (macro_noise - 0.5) * 2.0;
		albedo *= 1.0 + s * macro_brightness;
		albedo = mix(albedo, albedo * macro_tint.rgb, max(s, 0.0) * macro_tint_amount);
		rough += s * macro_roughness;
	}

	// ---- 3. Edge wear and cavities.
	float edge = 0.0;
	float cavity = 0.0;
	if (wear_source == 1) {
		// Signed curvature (1/m): how fast the smooth normal turns per metre
		// across the pixel, positive on convex edges, negative in creases.
		vec3 dpx = dFdx(VERTEX);
		vec3 dpy = dFdy(VERTEX);
		float c = 0.5 * (dot(dFdx(geo_n), dpx) / max(dot(dpx, dpx), 1e-8)
			+ dot(dFdy(geo_n), dpy) / max(dot(dpy, dpy), 1e-8));
		c *= wear_curvature_radius;
		edge = clamp(c, 0.0, 1.0);
		cavity = clamp(-c, 0.0, 1.0);
	} else if (wear_source == 2) {
		edge = COLOR.r;
		cavity = COLOR.g;
	}
	if (wear_source > 0) {
		float chips = mix(1.0, clamp(fine_noise * 2.0 - 0.3, 0.0, 1.0), wear_breakup);
		edge = clamp(edge * chips, 0.0, 1.0) * wear_edge_strength;
		albedo = mix(albedo, min(albedo * wear_edge_lighten, vec3(1.0)), edge);
		rough = mix(rough, wear_edge_roughness, edge);
		metal = mix(metal, max(metal, wear_edge_metallic), edge);
	}
	cavity = max(cavity, (1.0 - ao) * cavity_from_ao) * cavity_strength;
	albedo *= 1.0 - cavity * cavity_darken;
	rough = mix(rough, 1.0, cavity * 0.5);

	// ---- 4. Top-down layer on what faces up (the mapped normal, so it
	// settles into the relief).
	if (top_enabled) {
		vec3 n_world = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
		float up = dot(n_world, vec3(0.0, 1.0, 0.0)) + (macro_noise - 0.5) * top_breakup;
		float mask = smoothstep(top_threshold, top_threshold + top_softness, up) * top_amount;
		albedo = mix(albedo, top_color.rgb, mask * top_color.a);
		rough = mix(rough, top_roughness, mask * top_color.a);
		albedo *= 1.0 - mask * top_wetness * 0.45;
		rough = mix(rough, 0.08, mask * top_wetness);
		n = normalize(mix(n, geo_n, mask * top_normal_soften * top_color.a));
	}

	ALBEDO = albedo;
	ROUGHNESS = clamp(rough, 0.0, 1.0);
	METALLIC = clamp(metal, 0.0, 1.0);
	SPECULAR = specular;
	AO = ao;
	AO_LIGHT_AFFECT = ao_light_affect;
	NORMAL = n;
	if (emission_enabled) {
		vec3 et = texture(emission_texture, uv).rgb;
		vec3 e = emission_operator == 0 ? emission_color.rgb + et : emission_color.rgb * et;
		EMISSION = e * emission_energy;
	}
}
