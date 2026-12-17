shader_type canvas_item;

uniform float demo_time = 0.0;
uniform vec2 resolution = vec2(1280.0, 720.0);
uniform float opacity = 1.0;

float smooth_min(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
	return mix(b, a, h) - k * h * (1.0 - h);
}

float scene_sdf(vec3 p) {
	float d = 1e4;
	for (int i = 0; i < 5; i++) {
		float fi = float(i);
		vec3 c = vec3(
				sin(demo_time * 0.7 + fi * 1.9) * 1.3,
				cos(demo_time * 0.9 + fi * 2.3) * 0.9,
				sin(demo_time * 0.5 + fi * 0.7) * 0.7);
		d = smooth_min(d, length(p - c) - 0.5, 0.4);
	}
	return d;
}

vec4 render_metaballs(vec2 uv) {
	vec3 ro = vec3(0.0, 0.0, -5.0);
	vec3 rd = normalize(vec3(uv, 1.6));
	float t = 0.0;
	bool hit = false;
	for (int i = 0; i < 80; i++) {
		float d = scene_sdf(ro + rd * t);
		if (d < 0.002) {
			hit = true;
			break;
		}
		t += d * 0.8;
		if (t > 12.0) {
			break;
		}
	}
	vec3 col = vec3(0.03, 0.0, 0.08) + 0.12 * vec3(0.5 + uv.x, 0.2, 0.5 - uv.y) * (1.0 - length(uv));
	if (hit) {
		vec3 p = ro + rd * t;
		vec3 e = vec3(0.003, 0.0, 0.0);
		vec3 n = normalize(vec3(
				scene_sdf(p + e.xyy) - scene_sdf(p - e.xyy),
				scene_sdf(p + e.yxy) - scene_sdf(p - e.yxy),
				scene_sdf(p + e.yyx) - scene_sdf(p - e.yyx)));
		float diff = clamp(dot(n, normalize(vec3(0.6, 0.8, -0.5))), 0.0, 1.0);
		float fres = pow(1.0 - abs(dot(n, rd)), 3.0);
		vec3 tint = 0.5 + 0.5 * cos(vec3(0.0, 2.0, 4.0) + demo_time * 0.6 + p.y * 1.5);
		col = tint * (0.15 + diff) + fres * vec3(0.5, 0.9, 1.0);
	}
	return vec4(col, opacity);
}

void fragment() {
	COLOR = vec4(0.0);
	if (opacity > 0.0) {
		COLOR = render_metaballs((UV * resolution - 0.5 * resolution) / resolution.y);
	}
}
