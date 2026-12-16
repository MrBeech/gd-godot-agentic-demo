shader_type spatial;
render_mode unshaded, cull_back;

// PHONON BLOOM -- plasma core. Emissive noise sphere with fresnel rim.
// Unshaded: the glow post-process does the rest.

uniform float time = 0.0;
uniform float energy = 0.0;
uniform float kick = 0.0;
uniform float bass = 0.0;
uniform float dissolve = 0.0;
uniform vec3 core_color : source_color = vec3(0.2, 0.9, 1.0);
uniform vec3 rim_color : source_color = vec3(1.0, 0.4, 0.8);

varying vec3 v_local;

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
	for (int i = 0; i < 4; i++) {
		sum += amp * vnoise(p);
		p = p * 2.07 + vec3(3.3, 1.7, 5.1);
		amp *= 0.5;
	}
	return sum;
}

void vertex() {
	v_local = normalize(VERTEX);
	// breathe with the bass
	VERTEX *= 1.0 + bass * 0.06 + kick * 0.03;
}

void fragment() {
	vec3 p = v_local * 2.4;
	float n = fbm(p + vec3(0.0, time * 0.35, time * 0.15));
	float n2 = fbm(p * 2.3 - vec3(time * 0.2, 0.0, time * 0.4));

	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float cells = smoothstep(0.45, 0.85, n * 0.7 + n2 * 0.5);

	vec3 col = mix(core_color, rim_color, fres * 0.9 + n2 * 0.25);
	col += vec3(1.0, 0.95, 0.8) * pow(cells, 3.0) * (0.4 + energy);

	float glow = (0.45 + energy * 1.9 + kick * 1.3) * (0.35 + cells + fres * 1.4);
	glow *= 1.0 - dissolve * 0.8;

	ALBEDO = col * glow;
}
