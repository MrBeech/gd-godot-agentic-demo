shader_type spatial;
render_mode unshaded;

uniform float u_time : hint_range(0.0, 1000.0) = 0.0;
uniform float u_energy : hint_range(0.0, 1.0) = 0.0;
uniform float u_act : hint_range(0.0, 2.0) = 0.0;
uniform float u_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec3 u_color_core : source_color = vec3(1.0, 0.9, 0.7);
uniform vec3 u_color_iris : source_color = vec3(0.3, 0.6, 1.0);

varying vec3 v_wp;
varying vec3 v_center;
varying vec3 v_n;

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

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.02 + vec3(9.1, 3.7, 5.9);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_center = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float n = fbm(NORMAL * 3.0 + vec3(0.0, 0.0, u_time * 0.5));
	float amp = 0.12 + u_energy * 0.55 + u_act * 0.1;
	VERTEX += NORMAL * (n - 0.5) * 2.0 * amp;
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = (MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	float d = distance(v_wp, v_center);
	float fres = pow(1.0 - abs(dot(normalize(v_n), VIEW)), 2.5);
	float band = 0.5 + 0.5 * sin(d * 14.0 - u_time * 5.0);
	float n = fbm(v_wp * 1.5 + vec3(u_time * 0.3));

	vec3 col = u_color_core * (0.6 + band * 0.8);
	col = mix(col, u_color_iris, fres * 0.8);
	col *= 0.8 + n * 0.7;
	col *= 1.0 + u_energy * 0.9;
	col = mix(col, vec3(1.0), u_flash);
	ALBEDO = col;
}
