shader_type sky;

uniform vec3 top_color : source_color = vec3(0.005, 0.01, 0.04);
uniform vec3 horizon_color : source_color = vec3(0.05, 0.12, 0.22);
uniform vec3 aurora_color_a : source_color = vec3(0.1, 0.9, 0.6);
uniform vec3 aurora_color_b : source_color = vec3(0.4, 0.2, 1.0);
uniform float aurora_intensity : hint_range(0.0, 3.0) = 0.8;
uniform float time_scale : hint_range(0.0, 3.0) = 0.35;
uniform float star_density : hint_range(0.0, 1.0) = 0.45;

void sky() {
	float v = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 base = mix(horizon_color, top_color, pow(v, 0.55));

	float a = 0.0;
	float t = TIME * time_scale;
	for (int i = 0; i < 5; i++) {
		float fi = float(i);
		float yband = 0.12 + fi * 0.07;
		float wave = sin(EYEDIR.x * (5.0 + fi * 1.3) + t * (0.6 + fi * 0.12) + sin(EYEDIR.z * 2.5 + t * 0.4)) * 0.035;
		float band = exp(-pow((EYEDIR.y - yband - wave) * (16.0 - fi * 1.5), 2.0));
		float fade = smoothstep(-0.05, 0.2, EYEDIR.y) * (1.0 - smoothstep(0.35, 0.85, EYEDIR.y));
		a += band * fade * (0.55 + 0.45 * sin(EYEDIR.z * 7.0 + t * 0.9 + fi * 0.7));
	}
	vec3 aurora = mix(aurora_color_a, aurora_color_b, 0.5 + 0.5 * sin(EYEDIR.x * 2.0 + t * 0.25))
		* a * aurora_intensity;

	// stars
	vec2 sp = EYEDIR.xz / max(abs(EYEDIR.y), 0.08);
	vec2 cell = floor(sp * 140.0);
	float rnd = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
	float star = step(1.0 - star_density * 0.02, rnd);
	float twinkle = 0.6 + 0.4 * sin(TIME * (1.5 + rnd * 3.0) + rnd * 6.28);
	star *= twinkle * smoothstep(0.05, 0.35, EYEDIR.y);

	// subtle horizon glow
	float hg = exp(-pow(max(EYEDIR.y, 0.0) * 8.0, 2.0)) * 0.15;
	vec3 horizon_glow = vec3(0.3, 0.5, 0.8) * hg;

	COLOR = base + aurora + vec3(star) * 0.8 + horizon_glow;
}
