shader_type canvas_item;

uniform float demo_time = 0.0;
uniform vec2 resolution = vec2(1280.0, 720.0);
uniform float pulse = 0.0;
uniform float opacity = 1.0;

void fragment() {
	COLOR = vec4(0.0);
	if (opacity > 0.0) {
		vec2 uv = (UV * resolution - 0.5 * resolution) / resolution.y;
		float angle = atan(uv.y, uv.x);
		float radius = length(uv);
		float depth = 0.35 / (radius + 0.05) + demo_time * 0.9;
		float v = sin(angle * 6.0 + depth * 3.0) + sin(depth * 5.0 - demo_time * 2.0);
		vec3 col = 0.5 + 0.5 * cos(vec3(0.0, 2.1, 4.2) + v * 1.5 + demo_time * 0.3);
		col *= smoothstep(0.0, 0.7, radius) * (0.6 + 0.6 * pulse);
		COLOR = vec4(col, opacity);
	}
}
