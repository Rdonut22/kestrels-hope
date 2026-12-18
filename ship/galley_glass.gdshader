// Clear window glass for the galley's panoramic windows: genuinely
// transparent with a very slight blue-grey tint, nearly clear head-on and
// more reflective toward grazing angles, with sharp highlights from the
// sun and cabin lights. The renderer's reflections are off (GL
// Compatibility), so the faint sky reflection is faked from the
// reflection vector, kept subtle.
//
// Rain (world/storm/storm.gd sets the global rain_amount, 0 = dry, and
// rain_light, the storm's light with the lightning in it): beads of water
// that come and go, and drops that run down the pane in fits and starts,
// leaving a wet trail of droplets behind them. Each drop bends the glass's
// normal like a little lens, so it catches the cabin lights and the sky.
// Laid out in metres on the pane (world space, "down" is world down), so
// drops are the same size on every window.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, specular_schlick_ggx;

uniform vec3 tint : source_color = vec3(0.78, 0.84, 0.88);
uniform float clear_alpha : hint_range(0.0, 1.0) = 0.07;
uniform float edge_alpha : hint_range(0.0, 1.0) = 0.45;
uniform vec3 sky_top : source_color = vec3(0.5, 0.62, 0.78);
uniform vec3 sky_horizon : source_color = vec3(0.78, 0.82, 0.85);
uniform vec3 ground : source_color = vec3(0.25, 0.28, 0.22);
uniform float reflect_strength : hint_range(0.0, 1.0) = 0.22;
uniform float dust : hint_range(0.0, 1.0) = 0.15;

global uniform float rain_amount;
global uniform vec3 rain_light;

varying vec3 v_obj;
varying vec3 v_world;
varying vec3 v_wnormal;

float h2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float n2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}

vec3 h3(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yxz + 33.33);
	return fract((q.xxy + q.yxx) * q.zyx);
}

// Beads sitting on the glass, one per cell at most: each forms, sits a
// while and goes (runs off or dries). xy: how it bends the normal; z: mask.
vec3 beads(vec2 uv, float cell, float t, float amount, float seed) {
	vec2 g = uv / cell;
	vec2 id = floor(g);
	vec2 f = fract(g) - 0.5;
	vec3 h = h3(id + seed);
	if (h.z > amount) {
		return vec3(0.0);
	}
	vec2 c = (h.xy - 0.5) * 0.55;
	float life = fract(t * (0.04 + 0.09 * h.y) + h.x * 11.0);
	float r = mix(0.1, 0.3, h.y * h.y) * smoothstep(0.0, 0.08, life) * (1.0 - smoothstep(0.82, 1.0, life));
	vec2 d = f - c;
	d.y *= 1.0 + 0.25 * step(0.0, -d.y);   // a little heavier at the bottom
	float m = smoothstep(r, r * 0.55, length(d));
	return vec3(d / max(r, 1e-4) * m, m);
}

// Drops running down, one lane per column: each slides, sticks, slides on,
// wandering a little side to side, with a trail of tiny droplets above it.
// xy: normal bend; z: drop mask; w: trail (wet streak and its droplets).
vec4 runners(vec2 uv, float t, float amount) {
	float colw = 0.045;
	float cx = floor(uv.x / colw);
	vec3 h = h3(vec2(cx, 17.3));
	if (h.z > amount * 0.7) {
		return vec4(0.0);
	}
	float span = 0.35 + 0.5 * h.x;   // metres between drops in the lane
	float sp = (0.05 + 0.12 * h.y) / span;
	// Stick and slip: the slide speeds up and stalls.
	float tt = t * sp + h.z * 7.0;
	tt += 0.12 * sin(tt * 6.2832 * 1.3 + h.x * 5.0) + 0.05 * sin(tt * 6.2832 * 3.1);
	float q = fract(uv.y / span + tt);
	float dy = (q - 0.5) * span;   // metres above the drop's centre
	float wobble = sin(uv.y * 38.0 + h.x * 6.0) * 0.004 + sin(uv.y * 91.0 + h.y * 3.0) * 0.0015;
	float x = (fract(uv.x / colw) - 0.5 - (h.y - 0.5) * 0.35) * colw - wobble;
	float rx = 0.0045 + 0.004 * h.x;
	vec2 d = vec2(x / rx, dy / (rx * 1.25));
	d.y *= 1.0 + 0.35 * step(0.0, -d.y);
	float m = smoothstep(1.0, 0.6, length(d));
	// The trail: a narrowing wet streak, studded with droplets.
	float tl = span * (0.35 + 0.4 * h.y);
	float above = clamp(dy / tl, 0.0, 1.0) * step(0.0, dy);
	float tw = rx * 0.55 * (1.0 - above);
	float streak = smoothstep(tw, tw * 0.3, abs(x)) * step(0.0, dy) * (1.0 - above);
	float sub = 0.011;
	float sy = (fract(uv.y / sub) - 0.5) * sub;
	vec3 hs = h3(vec2(cx, floor(uv.y / sub)) + 3.1);
	float dr = 0.0016 + 0.0012 * hs.x;
	vec2 dd = vec2(x + (hs.y - 0.5) * rx * 0.6, sy);
	float drop = smoothstep(dr, dr * 0.5, length(dd)) * step(hs.z, 0.6) * step(0.0, dy) * (1.0 - above);
	vec2 bend = d * m + dd / dr * drop * 0.6;
	return vec4(bend, m, max(streak * 0.5, drop));
}

void vertex() {
	v_obj = VERTEX;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	if (!FRONT_FACING) {
		n = -n;
		NORMAL = n;
	}
	vec3 v = normalize(VIEW);
	// ---- rain on the glass ----
	float wet = 0.0;
	float lens = 0.0;
	float bead_light = 0.0;
	if (rain_amount > 0.001) {
		vec3 wn = normalize(v_wnormal);
		vec3 right = cross(vec3(0.0, 1.0, 0.0), wn);
		right = length(right) < 0.2 ? vec3(1.0, 0.0, 0.0) : normalize(right);
		vec3 up = normalize(cross(wn, right));
		if (up.y < 0.0) {
			up = -up;
		}
		vec2 uv = vec2(dot(v_world, right), dot(v_world, up));
		float steep = smoothstep(0.15, 0.5, up.y);   // drops only run on glass that slopes
		vec3 b1 = beads(uv, 0.018, TIME, rain_amount * 0.8, 0.0);
		vec3 b2 = beads(uv * 1.0 + 3.7, 0.009, TIME * 1.3, rain_amount * 0.55, 9.0);
		vec4 rn = runners(uv, TIME, rain_amount) * steep;
		vec2 bend = b1.xy + b2.xy * 0.7 + rn.xy;
		lens = clamp(b1.z + b2.z + rn.z, 0.0, 1.0);
		wet = clamp(lens + rn.w, 0.0, 1.0);
		// A drop is a lens: its lower part shows the bright sky, its top the
		// dark ground below (flipped), with a dark rim.
		vec2 dir = (b1.z * b1.xy + b2.z * b2.xy + rn.z * rn.xy) / max(lens, 1e-3);
		bead_light = lens * (0.2 + 0.8 * smoothstep(0.6, -0.8, dir.y)) * (1.0 - 0.6 * smoothstep(0.5, 1.0, length(dir)));
		vec3 nb = normalize(wn - (right * bend.x + up * bend.y) * 0.9);
		n = normalize((VIEW_MATRIX * vec4(FRONT_FACING ? nb : -nb, 0.0)).xyz);
		NORMAL = n;
	}
	float fres = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 5.0);
	vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-v, n), 0.0)).xyz;
	vec3 env = r.y > 0.0 ? mix(sky_horizon, sky_top, smoothstep(0.0, 0.6, r.y))
		: mix(sky_horizon, ground, smoothstep(0.0, 0.25, -r.y));
	// Faint dust, mostly toward the bottom of each pane.
	float d = n2(v_obj.xy * 9.0) * n2(v_obj.xy * 31.0 + 4.0) * dust;

	ALBEDO = tint * 0.25 * (1.0 - 0.5 * lens);
	ROUGHNESS = mix(0.04 + d * 0.3, 0.02, wet);
	METALLIC = 0.0;
	SPECULAR = 0.5 + 0.3 * lens;
	EMISSION = env * reflect_strength * fres * (1.0 - rain_amount * 0.6) + rain_light * bead_light * 0.5;
	ALPHA = clamp(clear_alpha + fres * edge_alpha + d * 0.08 + rain_amount * 0.04 + lens * 0.32 + wet * 0.06, 0.0, 0.85);
}
