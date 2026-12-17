// TESSERACT TIDE -- shared palette / noise / procedural sky.
// Included by the sky, ocean, lattice and swarm shaders so that reflections,
// fog and backdrop always agree with each other.

uniform float u_time = 0.0;
uniform float u_hue = 0.0;
uniform vec3 u_sun_dir = vec3(0.0, 0.05, -1.0);
uniform float u_sun = 0.0;     // sun disc energy
uniform float u_day = 0.0;     // 0 = deep space, 1 = dawn
uniform float u_nebula = 1.0;

vec3 palette(float t) {
	return 0.5 + 0.5 * cos(TAU * (t + vec3(0.0, 0.1, 0.2)));
}

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash13(i), hash13(i + vec3(1.0, 0.0, 0.0)), f.x),
			mix(hash13(i + vec3(0.0, 1.0, 0.0)), hash13(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
		mix(mix(hash13(i + vec3(0.0, 0.0, 1.0)), hash13(i + vec3(1.0, 0.0, 1.0)), f.x),
			mix(hash13(i + vec3(0.0, 1.0, 1.0)), hash13(i + vec3(1.0, 1.0, 1.0)), f.x), f.y),
		f.z);
}

float fbm(vec3 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return s;
}

mat2 rot2(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c, s), vec2(-s, c));
}

// Procedural sky without the sun disc: star field + drifting nebula at night,
// scattering-ish dawn. Used directly for fog / aerial perspective.
vec3 sky_base(vec3 d) {
	d = normalize(d);
	float h = d.y;
	vec3 col = mix(vec3(0.004, 0.006, 0.016), vec3(0.012, 0.008, 0.03), smoothstep(-0.2, 0.8, h));

	// nebula (domain-warped fbm)
	vec3 q = d * 2.3 + vec3(0.0, u_time * 0.008, 0.0);
	float w = fbm(q * 1.7 + 3.1);
	float n = fbm(q + w * 0.9);
	float neb = smoothstep(0.38, 0.85, n);
	col += palette(n * 0.8 + w * 0.3 + u_hue + 0.42) * neb * neb * 0.55 * u_nebula;

	// stars
	vec3 g = d * 120.0;
	vec3 id = floor(g);
	vec3 fr = fract(g) - 0.5;
	vec3 hs = hash33(id);
	float star = smoothstep(0.16, 0.0, length(fr + (hs - 0.5) * 0.6)) * step(0.93, hs.x);
	star *= 0.6 + 0.4 * sin(u_time * (2.0 + hs.y * 5.0) + hs.z * 40.0);
	col += vec3(0.8, 0.9, 1.0) * star * (1.0 - 0.85 * u_day) * 1.6;

	// dawn
	float sd = max(dot(d, normalize(u_sun_dir)), 0.0);
	vec3 horizon = mix(vec3(0.75, 0.16, 0.08), vec3(0.85, 0.36, 0.13), u_day);
	vec3 zenith = mix(vec3(0.02, 0.02, 0.08), vec3(0.025, 0.05, 0.19), u_day);
	float hb = exp(-abs(h) * mix(10.0, 6.5, u_day));
	vec3 day = mix(zenith, horizon, hb);
	day += vec3(0.9, 0.22, 0.5) * pow(sd, 6.0) * 0.22;
	return mix(col, col * 0.5 + day, u_day);
}

// Full sky including the sun disc and its halo.
vec3 sky_color(vec3 d) {
	d = normalize(d);
	float sd = max(dot(d, normalize(u_sun_dir)), 0.0);
	vec3 sunc = vec3(1.0, 0.72, 0.42);
	return sky_base(d) + sunc * (smoothstep(0.9992, 0.9996, sd) * 24.0 + pow(sd, 350.0) * 2.0 + pow(sd, 40.0) * 0.22) * u_sun;
}
