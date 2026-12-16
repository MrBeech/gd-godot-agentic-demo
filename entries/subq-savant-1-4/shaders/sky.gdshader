shader_type sky;

// PHONON BLOOM -- deep field sky: layered fbm nebula, tilted galactic band,
// hash star field. All animation is driven by the director's `time` uniform.

uniform vec3 zenith_color : source_color = vec3(0.004, 0.008, 0.02);
uniform vec3 horizon_color : source_color = vec3(0.01, 0.03, 0.07);
uniform vec3 nebula_color_a : source_color = vec3(0.08, 0.32, 0.62);
uniform vec3 nebula_color_b : source_color = vec3(0.52, 0.10, 0.38);
uniform vec3 star_color : source_color = vec3(0.72, 0.85, 1.0);
uniform float nebula_energy = 0.55;
uniform float star_energy = 0.9;
uniform float time = 0.0;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash13(i);
	float n100 = hash13(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash13(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash13(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash13(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash13(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash13(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash13(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);
	float nxy0 = mix(nx00, nx10, f.y);
	float nxy1 = mix(nx01, nx11, f.y);
	return mix(nxy0, nxy1, f.z);
}

float fbm(vec3 p) {
	float amp = 0.5;
	float sum = 0.0;
	for (int i = 0; i < 5; i++) {
		sum += amp * vnoise(p);
		p = p * 2.03 + vec3(7.1, 3.7, 1.3);
		amp *= 0.5;
	}
	return sum;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = clamp(d.y, -1.0, 1.0);
	vec3 col = mix(horizon_color, zenith_color, smoothstep(-0.08, 0.6, h));

	// tilted galactic band
	vec3 axis = normalize(vec3(0.32, 0.62, 0.70));
	float band = exp(-pow(dot(d, axis) * 2.8, 2.0));

	float n1 = fbm(d * 3.6 + vec3(0.0, 0.0, time * 0.012));
	float n2 = fbm(d * 8.5 - vec3(time * 0.008, 0.0, 0.0) + n1 * 2.4);
	float wisps = pow(smoothstep(0.25, 0.85, n2), 2.4);
	vec3 nebula = mix(nebula_color_a, nebula_color_b, smoothstep(0.3, 0.78, n1 + 0.25 * n2));
	col += nebula * wisps * band * nebula_energy;

	// sparse hash stars on a spherical cell grid
	vec3 sp = d * 260.0;
	vec3 id = floor(sp);
	vec3 fr = fract(sp) - 0.5;
	float hs = hash13(id);
	float core = smoothstep(0.30, 0.0, length(fr));
	float star = core * step(0.982, hs);
	float twinkle = 0.7 + 0.3 * sin(time * 2.0 + hs * 40.0);
	col += star_color * star * star_energy * twinkle;

	// horizon haze
	col += horizon_color * exp(-abs(h) * 8.0) * 0.8;

	COLOR = col;
}
