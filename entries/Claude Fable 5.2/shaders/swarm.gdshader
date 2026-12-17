shader_type spatial;
// TESSERACT TIDE -- 32k-instance swarm. Every cube's position is computed in the
// vertex shader from INSTANCE_ID alone: seven parametric shapes (incl. a rotating
// 4D hypercube projected to 3D) and staggered morphs between any two of them.
render_mode cull_back, shadows_disabled;

#include "common.gdshaderinc"

uniform int u_shape_a = 0;
uniform int u_shape_b = 0;
uniform float u_morph = 0.0;
uniform float u_count = 32768.0;
uniform float u_kick = 0.0;
uniform float u_kick_age = 10.0;
uniform float u_low = 0.0;
uniform float u_high = 0.0;
uniform float u_size = 1.0;
uniform float u_glow = 1.0;
uniform float u_scale = 1.0;
uniform vec3 u_origin = vec3(0.0);

varying vec3 v_col;
varying float v_em;

uint pcg(uint v) {
	uint s = v * 747796405u + 2891336453u;
	uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
	return (w >> 22u) ^ w;
}

float h1(uint n) {
	return float(pcg(n) & 0xffffffu) / 16777215.0;
}

mat3 axis_rot(vec3 a, float ang) {
	float s = sin(ang);
	float c = cos(ang);
	float o = 1.0 - c;
	return mat3(
		vec3(o * a.x * a.x + c, o * a.x * a.y + a.z * s, o * a.z * a.x - a.y * s),
		vec3(o * a.x * a.y - a.z * s, o * a.y * a.y + c, o * a.y * a.z + a.x * s),
		vec3(o * a.z * a.x + a.y * s, o * a.y * a.z - a.x * s, o * a.z * a.z + c));
}

vec3 s_cloud(vec3 h, float t) {
	vec3 p = (h - 0.5) * vec3(46.0, 26.0, 46.0);
	p += vec3(sin(t * 0.3 + h.y * 20.0), cos(t * 0.23 + h.z * 20.0), sin(t * 0.27 + h.x * 20.0)) * 0.8;
	return p;
}

vec3 s_sphere(float u, float id, float t) {
	float y = 1.0 - 2.0 * u;
	float r = sqrt(max(1.0 - y * y, 0.0));
	float phi = id * 2.39996323 + t * 0.25;
	float rad = 5.2 * (1.0 + 0.03 * sin(y * 6.0 - t * 3.0) + 0.08 * u_low);
	return vec3(cos(phi) * r, y, sin(phi) * r) * rad;
}

vec3 knot_c(float s) {
	float r = 2.0 + cos(3.0 * s);
	return vec3(r * cos(2.0 * s), r * sin(2.0 * s), sin(3.0 * s) * 1.3) * 1.9;
}

vec3 s_knot(float u, vec3 h, float t) {
	float s = u * TAU + t * 0.15;
	vec3 c = knot_c(s);
	vec3 tg = normalize(knot_c(s + 0.01) - c);
	vec3 nn = normalize(cross(tg, vec3(0.0, 0.0, 1.0)));
	vec3 bb = cross(tg, nn);
	float a = h.y * TAU + s * 6.0;
	float rr = 0.55 * (0.75 + 0.25 * sin(s * 12.0 - t * 4.0)) * (1.0 + 0.3 * u_low);
	vec3 p = c + (nn * cos(a) + bb * sin(a)) * rr;
	p.yz = rot2(t * 0.3) * p.yz;
	return p;
}

vec3 s_tesseract(vec3 h, float t) {
	float e = floor(h.x * 32.0);
	float axis = floor(e / 8.0);
	float bits = e - axis * 8.0;
	float s = h.y * 2.0 - 1.0;
	// pull some density to the corners so the vertices glow as nodes
	s = mix(s, sign(s) * pow(abs(s), 0.35), step(0.6, h.z));
	vec3 b = vec3(mod(bits, 2.0), mod(floor(bits / 2.0), 2.0), floor(bits / 4.0)) * 2.0 - 1.0;
	vec4 p;
	if (axis < 0.5) {
		p = vec4(s, b.x, b.y, b.z);
	} else if (axis < 1.5) {
		p = vec4(b.x, s, b.y, b.z);
	} else if (axis < 2.5) {
		p = vec4(b.x, b.y, s, b.z);
	} else {
		p = vec4(b.x, b.y, b.z, s);
	}
	vec2 r;
	r = rot2(t * 0.55) * vec2(p.x, p.w); p.x = r.x; p.w = r.y;
	r = rot2(t * 0.31) * vec2(p.y, p.z); p.y = r.x; p.z = r.y;
	r = rot2(t * 0.42) * vec2(p.z, p.w); p.z = r.x; p.w = r.y;
	float w = 1.0 / (2.7 - p.w);
	vec3 o = p.xyz * w * 7.0;
	o += (fract(h * 17.31) - 0.5) * 0.10;
	return o;
}

vec3 s_galaxy(vec3 h, float t) {
	float r = pow(h.x, 0.6) * 10.0 + 0.3;
	float arm = floor(h.y * 3.0) * TAU / 3.0;
	float a = arm + r * 0.55 + (fract(h.y * 3.0) - 0.5) * (1.6 / (1.0 + r * 0.25)) - t * (1.6 / (0.6 + r * 0.35));
	float y = (h.z - 0.5) * 2.4 * exp(-r * 0.22);
	vec3 p = vec3(cos(a) * r, y, sin(a) * r);
	p.yz = rot2(0.45) * p.yz;
	return p;
}

vec3 s_wave(float id, float t) {
	float side = 181.0;
	float gx = mod(id, side) / (side - 1.0) - 0.5;
	float gz = min(floor(id / side), side - 1.0) / (side - 1.0) - 0.5;
	vec2 g = vec2(gx, gz) * 24.0;
	float d = length(g);
	float y = sin(d * 1.1 - t * 3.0) * 1.1 * exp(-d * 0.09);
	y += sin(g.x * 0.7 + t * 1.3) * cos(g.y * 0.6 - t) * 0.6;
	y += u_low * 1.2 * exp(-d * 0.25);
	return vec3(g.x, y - 1.0, g.y);
}

vec3 s_ring(float u, vec3 h, float t) {
	float a = u * TAU + t * 0.12;
	float lane = floor(h.x * 3.0);
	float rr = 6.0 + (lane - 1.0) * 0.38 + 0.12 * sin(a * 12.0 + t * 2.0 + lane * 2.0);
	rr *= 1.0 + 0.04 * u_low;
	vec3 p = vec3(cos(a) * rr, sin(a) * rr, 0.0);
	float tw = h.y * TAU + a * 4.0 + t;
	p += (vec3(cos(a), sin(a), 0.0) * cos(tw) + vec3(0.0, 0.0, 1.0) * sin(tw)) * 0.16 * sqrt(h.z);
	return p;
}

vec3 shape_pos(int s, float id, vec3 h, float t) {
	float u = (id + 0.5) / u_count;
	if (s == 1) { return s_sphere(u, id, t); }
	if (s == 2) { return s_knot(u, h, t); }
	if (s == 3) { return s_tesseract(h, t); }
	if (s == 4) { return s_galaxy(h, t); }
	if (s == 5) { return s_wave(id, t); }
	if (s == 6) { return s_ring(u, h, t); }
	return s_cloud(h, t);
}

void vertex() {
	uint iid = uint(INSTANCE_ID);
	float id = float(INSTANCE_ID);
	vec3 h = vec3(h1(iid * 3u + 1u), h1(iid * 3u + 2u), h1(iid * 3u + 3u));

	vec3 pa = shape_pos(u_shape_a, id, h, u_time);
	vec3 pb = shape_pos(u_shape_b, id, h, u_time);
	float hm = h1(iid * 7u + 11u);
	float m = clamp(u_morph * 1.7 - hm * 0.7, 0.0, 1.0);
	m = m * m * (3.0 - 2.0 * m);
	vec3 p = mix(pa, pb, m);

	// flight arc: swirl + scatter while travelling
	float fl = sin(m * PI);
	p.xz = rot2(fl * 0.9 * (hm - 0.3)) * p.xz;
	p += (h - 0.5) * fl * 2.2;

	// kick shock-wave: expanding shell that pushes and ignites the cubes
	float r = length(p);
	float shell = exp(-abs(r - u_kick_age * 24.0) * 0.8) * exp(-u_kick_age * 3.2);
	p += normalize(p + vec3(0.0001)) * shell * 0.55;

	p = p * u_scale + u_origin;

	float sz = 0.045 * (0.45 + 1.5 * h.y * h.y) * u_size * (1.0 + shell * 2.2 + u_kick * 0.25);
	sz *= 1.0 + 3.0 * step(0.996, h.z); // a few beacons
	mat3 rm = axis_rot(normalize(h - 0.5 + vec3(0.0001)), u_time * (0.4 + h.x * 2.2) + h.z * TAU);
	VERTEX = p + rm * (VERTEX * sz);
	NORMAL = rm * NORMAL;

	v_col = palette(h.x * 0.22 + r * 0.028 + u_hue + m * 0.15);
	float sparkle = pow(0.5 + 0.5 * sin(u_time * (2.0 + h.z * 9.0) + h.x * 50.0), 12.0);
	v_em = 0.30 + shell * 7.0 + sparkle * (0.8 + 3.0 * u_high) + fl * 1.5 + 4.0 * step(0.996, h.z);
}

void fragment() {
	ALBEDO = v_col * 0.35;
	METALLIC = 0.6;
	ROUGHNESS = 0.32;
	EMISSION = v_col * v_em * u_glow;
}
