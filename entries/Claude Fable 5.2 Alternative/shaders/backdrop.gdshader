// MOTE -- backdrop: a barely-there nebula so the void has a temperature.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled, skip_vertex_transform, fog_disabled, shadows_disabled;

uniform vec3 tint_a = vec3(0.02, 0.04, 0.10);
uniform vec3 tint_b = vec3(0.10, 0.04, 0.12);
uniform vec3 horizon = vec3(0.0);
uniform float u_time = 0.0;
uniform float amount = 1.0;

float h31(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(h31(i), h31(i + vec3(1, 0, 0)), f.x), mix(h31(i + vec3(0, 1, 0)), h31(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h31(i + vec3(0, 0, 1)), h31(i + vec3(1, 0, 1)), f.x), mix(h31(i + vec3(0, 1, 1)), h31(i + vec3(1, 1, 1)), f.x), f.y),
		f.z);
}

float fbm(vec3 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec3(1.7, -3.1, 2.3);
		a *= 0.5;
	}
	return s;
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.5, 1.0);
}

void fragment() {
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 0.5, 1.0);
	vec3 dir = normalize((INV_VIEW_MATRIX * vec4(normalize(v.xyz / v.w), 0.0)).xyz);
	float n = fbm(dir * 1.7 + vec3(0.0, u_time * 0.01, u_time * 0.006));
	float m = fbm(dir * 3.9 - vec3(u_time * 0.008, 0.0, 4.0));
	vec3 col = tint_a * (0.25 + 1.5 * n * n) + tint_b * pow(m, 3.0) * 2.2;
	col += horizon * exp(-abs(dir.y) * 7.0) * (0.6 + 0.4 * n);
	ALBEDO = col * amount * 0.4;
}
