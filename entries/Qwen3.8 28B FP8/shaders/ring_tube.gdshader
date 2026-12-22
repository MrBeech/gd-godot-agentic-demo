shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float u_time : hint_range(0.0, 1000.0) = 0.0;
uniform float u_energy : hint_range(0.0, 1.0) = 0.0;
uniform float u_act : hint_range(0.0, 2.0) = 0.0;
uniform float u_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec3 u_color_a : source_color = vec3(0.0, 0.85, 1.0);
uniform vec3 u_color_b : source_color = vec3(0.85, 0.2, 1.0);
uniform vec3 u_color_c : source_color = vec3(1.0, 0.85, 0.3);

varying vec3 v_wp;
varying vec3 v_center;

float hash13(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float n000 = hash13(i);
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

void vertex() {
	v_center = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float n = vnoise(VERTEX * 2.5 + vec3(0.0, 0.0, u_time * 0.6));
	float pulse = 0.5 + u_energy * 1.4;
	VERTEX += NORMAL * (n - 0.5) * 0.35 * pulse;
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 rel = v_wp - v_center;
	float ang = atan(rel.x, rel.z);

	float w1 = 0.5 + 0.5 * sin(ang * 8.0 - u_time * 3.0);
	float w2 = 0.5 + 0.5 * sin(ang * 3.0 + u_time * 1.7);
	float n = vnoise(v_wp * 0.7 + vec3(0.0, 0.0, u_time * 0.2));

	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.0);

	float mixv = clamp(w1 * 0.6 + w2 * 0.4, 0.0, 1.0);
	vec3 col = mix(u_color_a, u_color_b, mixv);
	col = mix(col, u_color_c, smoothstep(0.6, 0.95, n) * u_act * 0.5);

	float glow = 0.25 + rim * (0.9 + u_energy * 1.6) + u_energy * 0.5;
	col *= glow;
	col = mix(col, vec3(1.0, 0.98, 0.95), u_flash);
	ALBEDO = col;
}
