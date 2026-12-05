shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// One puff of the Gusts' drifting fog (world/gusts/gusts_fog.gd): a soft,
// painted-looking cloud on a camera-facing quad that stays upright, with a
// flat-ish base that hugs the ground and a billowing top. Each puff is a
// MultiMesh instance: its transform's scale is its size, and its custom
// data is (seed, opacity, billow, lean).
//
// The look: soft-edged but in a few broad painted tones (sunlit cream on
// top, cool blue-grey underneath), a touch of brush-streak texture along
// its length, and edges that slowly churn.

uniform vec3 lit : source_color = vec3(1.0, 0.99, 0.95);
uniform vec3 shade : source_color = vec3(0.72, 0.8, 0.89);
// Softens where a puff meets the hills (by the depth already drawn), so
// no hard line shows where its quad cuts into a slope: over this many m.
uniform float soft_depth = 3.0;
// How far a puff tips back towards a camera looking down on it (0: stays
// upright), so banks still read as clouds from high up.
uniform float tilt = 0.65;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
// Multiplies both: the sun's colour and strength (gusts_fog.gd sets it).
uniform vec3 tint : source_color = vec3(1.0);
uniform float max_opacity = 0.95;
// Fade out within these distances of the camera (so a puff never fills
// the screen as you walk into it).
uniform vec2 near_fade = vec2(3.0, 16.0);
uniform float far_fade = 900.0;

varying vec4 custom;
varying float cam_dist;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		s += vnoise(p) * a;
		p = p * 2.07 + vec2(31.0, 7.0);
		a *= 0.5;
	}
	return s;
}

void vertex() {
	custom = INSTANCE_CUSTOM;
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	vec3 to_cam = CAMERA_POSITION_WORLD - origin;
	to_cam.y = 0.0;
	if (length(to_cam) < 0.001) {
		to_cam = vec3(0.0, 0.0, 1.0);
	}
	to_cam = normalize(to_cam);
	vec3 right = vec3(to_cam.z, 0.0, -to_cam.x);
	// Up the quad: world up, tipped back towards the camera's own up when
	// it looks down from above.
	vec3 cam_up = INV_VIEW_MATRIX[1].xyz;
	vec3 up = normalize(mix(vec3(0.0, 1.0, 0.0), cam_up, tilt * smoothstep(0.15, 0.9, INV_VIEW_MATRIX[2].y)));
	// The quad's base sits at the origin: VERTEX.y runs -0.5..0.5.
	vec3 world = origin + right * VERTEX.x * sx + up * (VERTEX.y + 0.5) * sy;
	cam_dist = distance(CAMERA_POSITION_WORLD, origin + vec3(0.0, sy * 0.4, 0.0));
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	float seed = custom.x;
	float billow = custom.z;
	// x across (-1..1), y up (0 at the base, 1 at the top).
	vec2 q = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float t = TIME * 0.035;
	vec2 o = vec2(seed * 37.1, seed * 11.3);
	// The top's outline: billowing humps along the length, slowly churning.
	float hump = fbm(vec2(q.x * (1.4 + billow * 2.2) + o.x + t, o.y + t * 0.6));
	float top = 0.3 + pow(hump, 1.3) * 1.05 * (0.65 + billow * 0.5);
	// Thinner towards the ends; a little lean (custom.w) to one side.
	float ends = pow(max(1.0 - pow(abs(q.x + custom.w * q.y * 0.3), 2.0), 0.0), 0.45);
	top *= ends;
	// Base: soft, ragged, just above the ground.
	float base = 0.04 + fbm(vec2(q.x * 3.0 + o.y, t + o.x)) * 0.14;
	float inside = min(top - q.y, q.y - base);
	// Inner density: wispy holes and streaks along the length.
	float body = fbm(vec2(q.x * 2.2 + o.x - t * 0.7, q.y * 3.0 + o.y));
	float streak = vnoise(vec2(q.x * 2.0 + o.y, q.y * 9.0 + o.x));
	float d = smoothstep(-0.02, 0.16, inside) * (0.75 + body * 0.5) * (0.9 + streak * 0.2);
	// Never reaching the quad's sides.
	d *= 1.0 - smoothstep(0.62 + body * 0.2, 0.97, abs(q.x));
	// Painted: pull the density towards a few flat tones, keeping soft edges.
	float tone = floor(d * 4.0 + 0.5) / 4.0;
	d = mix(d, tone, 0.5);
	float a = clamp(d, 0.0, 1.0) * custom.y * max_opacity;
	a *= smoothstep(near_fade.x, near_fade.y, cam_dist) * (1.0 - smoothstep(far_fade * 0.7, far_fade, cam_dist));
	// Soft where it meets the ground behind it.
	float scene_z = texture(depth_tex, SCREEN_UV).r;
	vec4 sv = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, scene_z) * 2.0 - 1.0, 1.0);
	float scene_dist = -sv.z / sv.w;
	a *= clamp((scene_dist + VERTEX.z) / soft_depth, 0.0, 1.0);
	if (a < 0.003) {
		discard;
	}
	// Sunlit on top, cool in its own shadow underneath; the brightest
	// highlights painted in flat on the upper humps.
	float light = smoothstep(base, top, q.y) * 0.75 + body * 0.35;
	light = mix(light, floor(light * 3.0) / 3.0, 0.4);
	vec3 col = mix(shade, lit, clamp(light, 0.0, 1.0));
	ALBEDO = col * tint;
	ALPHA = a;
}
