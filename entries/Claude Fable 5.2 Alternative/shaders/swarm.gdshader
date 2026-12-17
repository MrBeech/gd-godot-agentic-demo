// MOTE -- the swarm.
//
// 262,144 camera-facing sprites whose positions are a *pure function* of
// (instance id, demo time).  There is no simulation state anywhere: every shape
// is an analytic parametrisation evaluated in the vertex stage, morphs are
// per-particle staggered blends between two such functions, and motion streaks
// come from evaluating the same function a second time slightly in the past.
// Thin-lens depth of field is solved per sprite (energy-conserving bokeh discs).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled, skip_vertex_transform, fog_disabled, shadows_disabled;

const int S_CLOUD = 0;
const int S_GALAXY = 1;
const int S_OCEAN = 2;
const int S_ROSE = 3;
const int S_HOPF = 4;
const int S_LORENZ = 5;
const int S_STORM = 6;
const int S_BIRD = 7;
const int S_TEXT = 8;
const int S_CORE = 9;

uniform float u_time = 0.0;
uniform float u_dt = 0.02;
uniform int shape_a = 9;
uniform int shape_b = 9;
uniform float morph = 1.0;
uniform float morph_prev = 1.0;
uniform float morph_seed = 0.0;
uniform float turb = 1.0;
uniform float burst = 0.0;
uniform float grid = 512.0;

uniform float p_sun = 0.0;
uniform float p_bloom = 1.0;
uniform float p_flap = 0.0;
uniform float p_core = 0.0;
uniform vec3 dust_shift = vec3(0.0);
uniform vec3 dust_shift_prev = vec3(0.0);
uniform float dust_gain = 1.0;

uniform float kick = 0.0;
uniform float kick_age = 10.0;
uniform float hat = 0.0;
uniform float hat_seed = 0.0;
uniform float bass = 0.0;
uniform vec4 notes[4];

uniform vec3 col_a = vec3(0.3, 0.5, 1.0);
uniform vec3 col_b = vec3(0.8, 0.9, 1.0);
uniform vec3 col_c = vec3(1.0, 0.8, 0.5);
uniform float exposure = 1.0;
uniform float focus = 10.0;
uniform float aperture = 14.0;
uniform float point_px = 1.5;
uniform float max_px = 42.0;
uniform float streak = 1.0;
uniform float mirror = 0.0;
uniform float floor_y = -1.5;
uniform int id_stride = 1;

uniform sampler2D attractor_tex : filter_nearest, repeat_disable;
uniform sampler2D text_tex : filter_nearest, repeat_disable;

varying vec3 v_col;
varying vec2 v_local;
varying flat float v_e;
varying flat float v_soft;

uint pcg(uint v) {
	uint s = v * 747796405u + 2891336453u;
	uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
	return (w >> 22u) ^ w;
}

vec4 hash4(uint n) {
	uint a = pcg(n);
	uint b = pcg(a + 0x9E3779B9u);
	uint c = pcg(b + 0x85EBCA6Bu);
	uint d = pcg(c + 0xC2B2AE35u);
	return vec4(float(a), float(b), float(c), float(d)) * (1.0 / 4294967296.0);
}

// divergence-free trigonometric flow field (cheap stand-in for curl noise)
vec3 flow(vec3 p, float t) {
	return 0.5 * vec3(
		sin(p.y * 1.31 + t) + sin(p.z * 0.77 - t * 0.7 + 1.3),
		sin(p.z * 1.17 + t * 0.9 + 2.1) + sin(p.x * 0.83 + t * 0.6),
		sin(p.x * 1.23 - t * 0.8 + 4.2) + sin(p.y * 0.71 + t * 1.1 + 0.5));
}

vec3 sdir(float u, float v) {
	float z = 1.0 - 2.0 * u;
	float r = sqrt(max(0.0, 1.0 - z * z));
	float a = TAU * v;
	return vec3(r * cos(a), z, r * sin(a));
}

vec2 rot(vec2 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * v.x - s * v.y, s * v.x + c * v.y);
}

// ---------------------------------------------------------------- the shapes
vec3 sh_core(vec4 r, vec4 q, float t, out float tone) {
	tone = 0.4 + 0.6 * r.z;
	float rad = 0.16 * pow(r.z, 0.4) * (1.0 + 0.25 * sin(t * 6.0 + r.x * 40.0));
	return sdir(r.x, r.y) * rad;
}

vec3 sh_cloud(vec4 r, vec4 q, float t, out float tone) {
	// a ragged nebula: lobed radius, then two octaves of flow pull it into filaments
	vec3 dir = sdir(r.x, r.y);
	float lobes = 0.7 + 0.45 * sin(dir.x * 3.0 + 1.0) * sin(dir.y * 4.0 + 2.0) * sin(dir.z * 3.5 + 0.5);
	vec3 p = dir * (0.4 + 7.8 * pow(r.z, 0.62)) * lobes;
	p.y *= 0.7;
	p += flow(p * 0.33, t * 0.16) * 1.7;
	p += flow(p * 0.95 + 3.0, t * 0.22) * 0.55;
	tone = r.z;
	return p;
}

vec3 sh_galaxy(vec4 r, vec4 q, float t, out float tone) {
	vec3 p;
	if (q.x < 0.17) {
		// bulge
		p = sdir(r.x, r.y) * (1.15 * pow(r.z, 1.4)) * vec3(1.0, 0.62, 1.0);
		p.xz = rot(p.xz, -t * 0.5);
		tone = 0.05 + 0.3 * r.z;
	} else {
		float rad = 0.55 + 7.2 * pow(r.x, 0.85);
		float arm = floor(r.y * 2.0) * PI;
		float wide = q.x < 0.45 ? 2.6 : 1.0;
		float scatter = (q.y + q.z + r.w - 1.5) * (0.22 + 0.05 * rad) * wide;
		float ang = arm + log(rad) * 2.5 + scatter - t * (0.16 + 0.5 / (1.0 + rad));
		float y = (r.z - 0.5) * (0.12 + q.y * 0.4) * exp(-rad * 0.12);
		p = vec3(cos(ang) * rad, y, sin(ang) * rad);
		tone = clamp(0.3 + rad * 0.11, 0.0, 1.0);
	}
	return p;
}

vec3 sh_ocean(float idf, vec4 r, vec4 q, float t, out float tone, out float gain) {
	vec2 g = vec2(mod(idf, grid), floor(idf / grid)) / grid;
	float x = (g.x - 0.5) * 36.0;
	float zz = fract(g.y + t * 0.014);
	float z = (zz - 0.5) * 36.0;
	float h = 0.42 * sin(x * 0.45 + t * 0.9)
		+ 0.30 * sin(z * 0.62 - t * 1.2 + x * 0.21)
		+ 0.13 * sin((x - z) * 1.5 + t * 2.1)
		+ 0.50 * sin(x * 0.13 + z * 0.17 + t * 0.4);
	float d = length(vec2(x, z + 11.0));
	h += 0.55 * kick * sin(d * 1.3 - kick_age * 9.0) * exp(-d * 0.07);
	vec3 p = vec3(x, h * (0.5 + 0.55 * bass) - 2.0, z);
	gain = smoothstep(0.5, 0.42, abs(zz - 0.5)) * smoothstep(0.5, 0.44, abs(g.x - 0.5));
	tone = clamp(0.45 + 0.5 * h, 0.0, 1.0);
	// the sun lays a path of light on the water
	float glit = p_sun * exp(-x * x * 0.05) * smoothstep(-13.0, -7.0, z);
	tone = mix(tone, 2.0, smoothstep(0.0, 0.6, glit));
	gain *= 1.0 + 1.6 * glit;
	if (q.x < 0.2) {
		// droplets lift off the sea and gather into a sun (30 % of them as corona)
		float s = smoothstep(q.y * 0.6, q.y * 0.6 + 0.4, p_sun);
		vec3 dir = sdir(r.x, r.y);
		bool corona = q.z < 0.3;
		float shell = corona ? 1.0 + 1.1 * r.w * r.w : 1.0;
		float rr = 1.7 * shell * (1.0 + 0.018 * sin(dir.y * 9.0 + t * 2.0) + 0.05 * kick);
		vec3 sp = vec3(0.0, -2.2 + 4.8 * p_sun, -11.0) + dir * rr;
		p = mix(p, sp, s);
		tone = mix(tone, 2.0, s);
		gain = mix(gain, corona ? 1.2 / (shell * shell * shell) : 4.5, s);
	}
	return p;
}

// Paul Nylander's rose, with an opening parameter
vec3 sh_rose(vec4 r, vec4 q, float t, out float tone, out float gain) {
	float theta = mix(-TAU, 11.0 * PI, pow(r.x, 2.0));
	float x1 = pow(r.y, 0.6);
	float phi = (PI * 0.5) * exp(-theta / (8.0 * PI)) * mix(0.3, 1.0, p_bloom);
	float w = 1.0 - mod(3.6 * theta, TAU) / PI;
	float e = 1.25 * w * w - 0.25;
	float X = 1.0 - 0.5 * e * e;
	float y = 1.95653 * x1 * x1 * pow(1.27689 * x1 - 1.0, 2.0) * sin(phi);
	float rr = X * (x1 * sin(phi) + y * cos(phi));
	vec3 p = vec3(rr * sin(theta), X * (x1 * cos(phi) - y * sin(phi)), rr * cos(theta)) * 2.8;
	p.y -= 1.25;
	p.xz = rot(p.xz, t * 0.12);
	p += (q.xyz - 0.5) * 0.02;
	tone = x1 * x1;
	gain = mix(0.18, 1.0, x1) * mix(1.0, 0.45, r.x);
	return p;
}

// Hopf fibration: linked circles on three nested tori of S^3, rotated in 4D
// and stereographically projected.
vec3 sh_hopf(vec4 r, vec4 q, float t, out float tone, out float gain) {
	float band = floor(q.x * 3.0);
	float eta = mix(0.42, 1.18, band * 0.5) + (q.z - 0.5) * 0.035;
	float nf = 18.0 + band * 8.0;
	float fib = floor(q.y * nf) / nf * TAU + (r.w - 0.5) * 0.03;
	float psi = r.x * TAU + t * 0.5 * (band - 1.0);
	vec4 s = vec4(cos(eta) * cos(psi), cos(eta) * sin(psi), sin(eta) * cos(psi + fib), sin(eta) * sin(psi + fib));
	float a1 = t * 0.31;
	s.xw = rot(s.xw, a1);
	s.yz = rot(s.yz, a1 * 0.62 + 0.4);
	float den = max(1.0 - s.w, 0.1);
	vec3 p = s.xyz / den * 2.1;
	gain = smoothstep(0.1, 0.3, 1.0 - s.w) * clamp(den * 1.3, 0.35, 1.0);
	tone = band * 0.5;
	return p.xzy;
}

vec3 sh_lorenz(vec4 r, vec4 q, float t, out float tone) {
	float u = fract(r.x + t * 0.0045);
	float fi = u * 16382.0;
	int i = int(fi);
	vec4 a = texelFetch(attractor_tex, ivec2(i % 128, i / 128), 0);
	vec4 b = texelFetch(attractor_tex, ivec2((i + 1) % 128, (i + 1) / 128), 0);
	vec4 c = mix(a, b, fract(fi));
	tone = c.w;
	return c.xyz + sdir(q.x, q.y) * (0.1 * q.z * q.z + 0.012);
}

vec3 sh_storm(vec4 r, vec4 q, float t, out float tone) {
	float h = r.x;
	float R = 0.3 + 3.6 * h * h + q.x * q.x * 2.6 * (0.25 + h);
	// most of the funnel is wound into four spiral bands
	float a0 = q.y < 0.62 ? floor(r.y * 4.0) * 0.25 * TAU + h * 7.0 + (q.z - 0.5) * 0.55 : r.y * TAU;
	float ang = a0 + t * (3.0 / (0.5 + R));
	vec2 ax = vec2(sin(h * 3.0 + t * 0.7), cos(h * 2.3 + t * 0.9)) * (0.3 + h) * 0.9;
	vec3 p = vec3(ax.x + cos(ang) * R, -4.6 + 10.5 * h, ax.y + sin(ang) * R);
	p += flow(p * 0.5, t * 0.8) * 0.4;
	tone = h;
	float k = smoothstep(r.z * 0.5, r.z * 0.5 + 0.5, p_core);
	vec3 core = sdir(q.y, q.z) * 0.2 * pow(q.w, 0.4);
	return mix(p, core, k);
}

vec3 sh_bird(vec4 r, vec4 q, float t, out float tone, out float gain) {
	float ph = p_flap;
	float part = q.x;
	float bob = -0.24 * sin(ph);
	vec3 p;
	gain = 1.0;
	if (part < 0.54) {
		// wings: a travelling wave runs from shoulder to tip
		float side = r.x < 0.5 ? -1.0 : 1.0;
		float s = pow(r.y, 0.85);
		float c = r.z;
		float L = 4.5 * (1.0 - 0.2 * max(cos(ph), 0.0));
		float chord = mix(1.6, 0.22, pow(s, 1.5));
		chord *= 1.0 + 0.3 * (0.5 + 0.5 * cos(s * 44.0)) * smoothstep(0.2, 1.0, s);
		float le = -0.6 * sin(s * 2.6) + 1.7 * s * s;
		float theta = 0.74 * sin(ph - 1.3 * s) + 0.1;
		float x = s * L;
		p = vec3(x * cos(theta), x * sin(theta) * 0.92, le + c * chord);
		p.y += 0.24 * sin(c * PI) * (1.0 - s) - 0.12 * c * s * cos(ph - 1.3 * s);
		p = vec3(side * (p.x + 0.22), p.y + 0.15 + bob, p.z - 0.65);
		tone = mix(0.15, 1.0, s) * (0.6 + 0.4 * c);
	} else if (part < 0.67) {
		// body, head, beak
		if (q.y < 0.24) {
			p = vec3(0.0, 0.34, -1.8) + sdir(r.z, r.w) * 0.3;
			if (q.y < 0.07) {
				p = vec3(0.0, 0.3 - 0.12 * r.z, -2.02 - r.z * 0.6) + sdir(r.x, r.y) * 0.1 * (1.0 - r.z);
			}
		} else {
			vec3 dir = sdir(r.x, r.y);
			p = dir * vec3(0.44, 0.38, 1.6);
			p.xy *= 1.0 - 0.32 * dir.z;
		}
		p.y += bob;
		tone = 0.08;
		gain = 0.45;
	} else if (part < 0.8) {
		// tail fan
		float a = (r.x - 0.5) * 1.2;
		float l = pow(r.y, 0.7) * 3.1 * (0.78 + 0.22 * cos(a * 26.0));
		p = vec3(sin(a) * l * 0.95, 0.05 - 0.1 * l + 0.1 * sin(ph - l * 1.3 - 0.8) * l + bob * (1.0 - l * 0.3), 1.2 + cos(a) * l);
		tone = 0.25 + 0.6 * r.y;
	} else {
		// wake: motes shed from the wings remember the stroke that released them
		float u = fract(r.x + t * 0.24);
		float side = r.y < 0.5 ? -1.0 : 1.0;
		float s0 = r.z;
		float z = 0.8 + u * u * 24.0;
		float th = 0.74 * sin(ph - 1.3 * s0 - z * 0.3) + 0.1;
		p = vec3(side * s0 * 4.3 * cos(th), s0 * 4.0 * sin(th) * exp(-u * 1.6) + 0.15, z);
		p += flow(p * 0.3, t * 0.5) * (0.15 + 2.2 * u);
		tone = 0.55 + 0.4 * r.w;
		gain = (1.0 - u) * (1.0 - u) * 0.85;
	}
	return p;
}

vec3 sh_text(vec4 r, vec4 q, float t, out float tone) {
	int i = int(r.x * 8191.99);
	vec2 pt = texelFetch(text_tex, ivec2(i % 128, i / 128), 0).xy;
	tone = 0.5 + 0.5 * pt.x;
	vec3 p = vec3(pt * 5.7, 0.0) + (q.xyz - 0.5) * vec3(0.05, 0.05, 0.35) * (0.3 + r.w);
	p.y += 0.04 * sin(t * 1.3 + pt.x * 3.0);
	return p;
}

vec3 shape(int s, float idf, vec4 r, vec4 q, float t, out float tone, out float gain) {
	gain = 1.0;
	tone = 0.5;
	if (s == S_CLOUD) return sh_cloud(r, q, t, tone);
	if (s == S_GALAXY) return sh_galaxy(r, q, t, tone);
	if (s == S_OCEAN) return sh_ocean(idf, r, q, t, tone, gain);
	if (s == S_ROSE) return sh_rose(r, q, t, tone, gain);
	if (s == S_HOPF) return sh_hopf(r, q, t, tone, gain);
	if (s == S_LORENZ) return sh_lorenz(r, q, t, tone);
	if (s == S_STORM) return sh_storm(r, q, t, tone);
	if (s == S_BIRD) return sh_bird(r, q, t, tone, gain);
	if (s == S_TEXT) return sh_text(r, q, t, tone);
	return sh_core(r, q, t, tone);
}

vec3 swarm(float idf, vec4 r, vec4 q, float t, float m, vec3 wind, out float tone, out float gain) {
	if (q.w < 0.06) {
		// far dust: gives the void parallax and the flight its speed
		vec3 box = vec3(52.0, 30.0, 52.0);
		vec3 base = (vec3(r.x, r.y, r.z) - 0.5) * box;
		vec3 p = mod(base + wind + 0.5 * box, box) - 0.5 * box;
		p += flow(p * 0.15, t * 0.1) * 0.6;
		tone = r.w;
		vec3 e = abs(p) / (0.5 * box);
		gain = 0.55 * dust_gain * smoothstep(1.0, 0.8, max(e.x, max(e.y, e.z)));
		return p;
	}
	float tb;
	float gb;
	vec3 b = shape(shape_b, idf, r, q, t, tb, gb);
	if (m >= 1.0 || shape_a == shape_b) {
		tone = tb;
		gain = gb;
		return b;
	}
	float ta;
	float ga;
	vec3 a = shape(shape_a, idf, r, q, t, ta, ga);
	float delay = fract(q.w * 13.7 + morph_seed) * 0.55;
	float x = clamp((m - delay) / 0.45, 0.0, 1.0);
	x = x * x * (3.0 - 2.0 * x);
	float arc = sin(x * PI);
	vec3 p = mix(a, b, x);
	p += flow(a * 0.35 + morph_seed * 7.0, t * 0.6) * turb * arc;
	p += normalize(p + vec3(1e-3)) * burst * arc * (0.4 + r.w);
	tone = mix(ta, tb, x);
	gain = mix(ga, gb, x) * (1.0 + 0.3 * arc);
	return p;
}

void vertex() {
	uint id = uint(INSTANCE_ID);
	float idf = float(INSTANCE_ID);
	vec4 r = hash4(id);
	vec4 q = hash4(id ^ 0x5bd1e995u);
	float tone;
	float gain;
	float tone0;
	float gain0;
	vec3 p = swarm(idf, r, q, u_time, morph, dust_shift, tone, gain);
	vec3 p0 = swarm(idf, r, q, u_time - u_dt, morph_prev, dust_shift_prev, tone0, gain0);
	if (q.w < 0.06 && distance(p, p0) > 8.0) {
		p0 = p; // wrapped around the dust box this frame
	}

	// the kick is a pressure wave through whatever shape currently exists
	vec3 shock = normalize(p + vec3(1e-3)) * kick * (0.1 + 0.25 * r.w) * min(length(p) * 0.4, 1.0);
	p += shock;
	p0 += shock;

	if (mirror > 0.5) {
		float hgt = p.y - floor_y;
		p.y = floor_y - hgt;
		p0.y = floor_y - (p0.y - floor_y);
		gain *= 0.3 * exp(-max(hgt, 0.0) * 0.25) * step(0.0, hgt);
	}

	vec4 vp = VIEW_MATRIX * vec4(p, 1.0);
	vec4 vp0 = VIEW_MATRIX * vec4(p0, 1.0);
	float dist = -vp.z;
	float res = VIEWPORT_SIZE.y / 720.0;
	float px2view = dist * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);

	// thin lens: circle of confusion grows with distance from the focal plane
	float coc = aperture * abs(dist - focus) / max(dist, 0.2) * res;
	if (mirror > 0.5) {
		coc += 3.0 * res;
	}
	float base = point_px * (0.55 + 0.9 * r.z) * res * (q.w < 0.06 ? 0.8 : 1.0);
	float rad_px = min(base + coc, max_px * res);
	float soft = clamp(2.6 * res / rad_px, 0.1, 1.0);
	float energy = 0.03 * gain * exposure * (base * base) / (rad_px * rad_px) / mix(1.0, 0.3, soft);
	energy *= clamp(pow(focus / max(dist, 0.2), 0.7), 0.3, 2.2);
	energy *= 0.72 + 0.5 * sin(u_time * (1.0 + 3.0 * q.z) + q.y * 40.0 + r.w * 17.0);

	// stateless motion streak
	vec2 dv = (vp.xy - vp0.xy) * streak;
	float len = length(dv);
	vec2 dir = len > 1e-6 ? dv / len : vec2(1.0, 0.0);
	float rad_v = rad_px * px2view;
	float e = min(len / max(rad_v, 1e-6), 48.0);
	vec2 c = VERTEX.xy;
	float along = c.x > 0.0 ? 1.0 : -(1.0 + e);
	vec2 off = (dir * along + vec2(-dir.y, dir.x) * c.y) * rad_v;
	energy /= 1.0 + e * 0.6366;

	bool culled = dist < 0.25 || gain <= 0.0005 || (id_stride > 1 && (INSTANCE_ID % id_stride) != 0);
	VERTEX = culled ? vec3(0.0, 0.0, 10.0) : vp.xyz + vec3(off, 0.0);

	// colour: two-stop gradient along the shape, third stop for "hot" parts
	vec3 col = tone <= 1.0 ? mix(col_a, col_b, smoothstep(0.0, 1.0, tone)) : mix(col_b, col_c, clamp(tone - 1.0, 0.0, 1.0));
	float tw = clamp(tone, 0.0, 1.0);
	float pulse = 0.0;
	for (int i = 0; i < 4; i++) {
		float age = notes[i].x;
		float front = age * 1.25 + notes[i].y * 0.15;
		float dd = (tw - front) / 0.085;
		pulse += notes[i].z * exp(-age * 1.6) * exp(-dd * dd);
	}
	col += col_c * pulse * 2.4;
	col += col_c * hat * 5.0 * step(0.972, fract(r.y * 91.7 + hat_seed * 0.618));
	v_col = col * energy * (1.0 + 0.55 * kick);
	v_local = vec2(along, c.y);
	v_e = e;
	v_soft = soft;
}

void fragment() {
	float cx = clamp(v_local.x, -v_e, 0.0);
	float d = length(vec2(v_local.x - cx, v_local.y));
	float a = smoothstep(1.0, 1.0 - v_soft, d);
	// defocused discs get a slightly brighter rim, like a real lens
	a *= mix(0.72 + 0.55 * smoothstep(0.5, 0.95, d), 1.0, v_soft);
	ALBEDO = v_col;
	ALPHA = a;
}
