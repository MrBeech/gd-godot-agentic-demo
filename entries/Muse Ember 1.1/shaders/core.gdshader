shader_type spatial;
render_mode unshaded, cull_disabled;
// Plasma core: animated 3D value-noise FBM on the sphere surface in object
// space, ember ramp (deep red -> orange -> white) plus a violet fresnel rim.

uniform float u_time = 0.0;
uniform float kick = 0.0;
uniform float bass = 0.0;
uniform float melody = 0.0;
uniform float heat = 0.0; // act energy 0..1

varying vec3 local_pos;

float hash13(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.11, 0.17, 0.13));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3(vec3 p) {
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
	return mix(mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
			mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.55;
	for (int i = 0; i < 4; i++) {
		v += a * noise3(p);
		p = p * 2.07 + vec3(3.1, 1.7, 2.3);
		a *= 0.55;
	}
	return v;
}

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	vec3 p = normalize(local_pos) * (2.2 + bass * 0.7);
	float flow = u_time * (0.25 + heat * 0.45);
	float n = fbm(p * 1.6 + vec3(flow, flow * 0.7, -flow * 0.5));
	float crackle = noise3(p * 7.0 + vec3(-flow * 2.0, flow, flow * 1.3));
	float v = clamp(n * 1.35 + crackle * 0.35 - 0.25, 0.0, 1.0);

	vec3 deep = vec3(0.22, 0.015, 0.0);
	vec3 ember = vec3(0.95, 0.28, 0.02);
	vec3 hot = vec3(1.0, 0.72, 0.18);
	vec3 white = vec3(1.0, 0.97, 0.88);
	vec3 col = mix(deep, ember, smoothstep(0.05, 0.55, v));
	col = mix(col, hot, smoothstep(0.5, 0.82, v));
	col = mix(col, white, smoothstep(0.82, 0.98, v));

	float fres = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.5);
	col += vec3(0.55, 0.2, 0.95) * fres * (0.55 + melody * 0.8);
	col *= 0.75 + heat * 0.55 + kick * 0.7;
	ALBEDO = col;
}
