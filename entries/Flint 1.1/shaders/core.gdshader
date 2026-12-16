shader_type spatial;
render_mode unshaded, cull_disabled;
// NEON FORGE core: FBM turbulence on the sphere, ember ramp (deep red ->
// orange -> hot white) plus a violet fresnel rim. Driven by kick/bass/
// melody/heat uniforms from the timeline sample.

uniform float u_time = 0.0;
uniform float kick = 0.0;
uniform float bass = 0.0;
uniform float melody = 0.0;
uniform float heat = 0.0;

varying vec3 local_pos;

float hash13(vec3 p) {
	p = fract(p * 0.61803398875 + vec3(0.1, 0.17, 0.23));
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
	vec3 p = normalize(local_pos) * (2.4 + bass * 0.8);
	float flow = u_time * (0.3 + heat * 0.5);
	float n = fbm(p * 1.4 + vec3(flow, flow * 0.7, -flow * 0.4));
	float v = clamp(n * 1.3 + 0.15, 0.0, 1.0);

	vec3 col = mix(vec3(0.16, 0.01, 0.02), vec3(1.0, 0.42, 0.05), smoothstep(0.2, 0.7, v));
	col = mix(col, vec3(1.0, 0.8, 0.25), smoothstep(0.6, 0.9, v));

	float fres = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.5);
	col += vec3(0.5, 0.2, 0.9) * fres * (0.4 + melody * 0.9);
	col *= 0.7 + heat * 0.6 + kick * 0.8;
	ALBEDO = col;
}
