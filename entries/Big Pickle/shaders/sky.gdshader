shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform vec3 top_color : source_color = vec3(0.01, 0.0, 0.05);
uniform vec3 mid_color : source_color = vec3(0.25, 0.02, 0.25);
uniform vec3 bot_color : source_color = vec3(1.0, 0.25, 0.05);
uniform float horizon : hint_range(-1.0, 1.0) = 0.15;
uniform float glow_strength : hint_range(0.0, 3.0) = 1.0;
uniform float time = 0.0;

void fragment() {
	// Use world direction based on UV.y of a sphere-ish dome; easier: use local vertex y via varying
	float y = UV.y; // 0..1 on sphere mesh
	vec3 col;
	float h = clamp(horizon, 0.0, 1.0);
	if (y > h) {
		float t = clamp((y - h) / max(0.001, 1.0 - h), 0.0, 1.0);
		col = mix(mid_color, top_color, pow(t, 0.7));
	} else {
		float t = clamp(y / max(0.001, h), 0.0, 1.0);
		col = mix(bot_color, mid_color, pow(t, 0.6));
	}
	// horizon glow band
	float band = exp(-pow((y - h) * 18.0, 2.0)) * glow_strength;
	col += vec3(1.0, 0.35, 0.1) * band;
	// subtle stars near top
	float star = step(0.9975, fract(sin(dot(floor(UV * vec2(420.0, 220.0)), vec2(12.9898, 78.233))) * 43758.5453));
	col += vec3(star) * smoothstep(h + 0.1, 1.0, y) * 0.8;
	ALBEDO = col;
}
