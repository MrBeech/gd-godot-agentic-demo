shader_type sky;

uniform float u_time : hint_range(0.0, 1000.0) = 0.0;
uniform float u_energy : hint_range(0.0, 1.0) = 0.0;
uniform float u_act : hint_range(0.0, 2.0) = 0.0;
uniform float u_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec3 u_color_deep : source_color = vec3(0.012, 0.008, 0.045);
uniform vec3 u_color_nebula : source_color = vec3(0.16, 0.03, 0.32);
uniform vec3 u_color_accent : source_color = vec3(0.0, 0.62, 0.85);

float hash13(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float n000 = hash13(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash13(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash13(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash13(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash13(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash13(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash13(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash13(i + vec3(1.0, 1.0, 1.0));
	return mix(
		mix(mix(n000, n100, u.x), mix(n010, n110, u.x), u.y),
		mix(mix(n001, n101, u.x), mix(n011, n111, u.x), u.y),
		u.z
	);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec3(11.7, 5.3, 7.1);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float a = u_time * 0.02;
	float ca = cos(a);
	float sa = sin(a);
	dir.xz = mat2(vec2(ca, sa), vec2(-sa, ca)) * dir.xz;

	float neb = fbm(dir * 2.3 + vec3(0.0, 0.0, u_time * 0.012));
	float neb2 = fbm(dir * 4.1 - vec3(u_time * 0.008, 0.0, 0.0));

	vec3 col = u_color_deep;
	col = mix(col, u_color_nebula, smoothstep(0.32, 0.85, neb) * 1.6);
	col += u_color_accent * smoothstep(0.55, 0.9, neb2) * 0.35 * (0.35 + u_act * 0.3);

	vec3 cell = floor(dir * 150.0);
	float star = pow(hash13(cell), 60.0);
	float twinkle = 0.6 + 0.4 * sin(u_time * 3.0 + hash13(cell + 4.2) * 30.0);
	col += vec3(star * twinkle * 0.9);

	float hor = pow(1.0 - abs(dir.y), 4.0);
	col += u_color_accent * hor * (0.12 + u_energy * 0.3);
	col += u_color_nebula * hor * 0.25;

	col *= 1.0 + u_energy * 0.3;
	col = mix(col, vec3(1.0, 0.97, 0.92), u_flash);
	COLOR = col;
}
