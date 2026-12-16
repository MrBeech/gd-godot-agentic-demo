shader_type spatial;
render_mode unshaded, cull_front;
// Star dome: vertical gradient + slow violet/teal nebula FBM + two hashed
// star layers that twinkle. Rendered on the inside of a large sphere.

uniform float u_time = 0.0;
uniform float heat = 0.0;

varying vec3 dir;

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

float star_layer(vec3 d, float scale, float thresh) {
	vec3 cell = floor(d * scale);
	float h = hash13(cell);
	vec3 centre = (cell + vec3(0.2 + 0.6 * fract(h * 7.31), 0.2 + 0.6 * fract(h * 3.77), 0.2 + 0.6 * fract(h * 5.19))) / scale;
	float dist = length(d - centre) * scale;
	float star = smoothstep(0.55, 0.05, dist) * step(thresh, h);
	float twinkle = 0.65 + 0.35 * sin(u_time * (1.5 + h * 3.0) + h * 80.0);
	return star * twinkle;
}

void vertex() {
	dir = VERTEX;
}

void fragment() {
	vec3 d = normalize(dir);
	vec3 col = mix(vec3(0.05, 0.015, 0.09), vec3(0.004, 0.008, 0.03), smoothstep(-0.15, 0.65, d.y));

	float neb = noise3(d * 3.0 + vec3(u_time * 0.015, 0.0, -u_time * 0.01));
	neb = pow(clamp(neb - 0.32, 0.0, 1.0) * 1.8, 2.0);
	col += vec3(0.38, 0.08, 0.55) * neb * (0.25 + heat * 0.35);
	float neb2 = noise3(d * 5.5 - vec3(0.0, u_time * 0.02, u_time * 0.008) + 7.0);
	col += vec3(0.02, 0.3, 0.38) * pow(clamp(neb2 - 0.35, 0.0, 1.0) * 1.8, 2.0) * 0.5;

	col += vec3(0.9, 0.95, 1.0) * star_layer(d, 42.0, 0.985) * 0.9;
	col += vec3(1.0, 0.85, 0.65) * star_layer(d, 95.0, 0.996) * 1.2;
	ALBEDO = col;
}
