shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.02, 0.04, 0.07, 1.0);
uniform vec4 grid_color : source_color = vec4(0.2, 0.7, 1.0, 1.0);
uniform float grid_scale : hint_range(0.1, 20.0) = 2.0;
uniform float line_width : hint_range(0.001, 0.1) = 0.015;
uniform float emission_strength : hint_range(0.0, 5.0) = 0.8;

float grid_line(float coord, float width) {
	float g = abs(fract(coord - 0.5) - 0.5);
	return 1.0 - smoothstep(0.0, width, g);
}

void fragment() {
	vec2 uv = UV * grid_scale;
	float gx = grid_line(uv.x, line_width);
	float gy = grid_line(uv.y, line_width);
	float g = max(gx, gy);

	// radial fade
	float dist = length(UV - vec2(0.5));
	float fade = 1.0 - smoothstep(0.15, 0.55, dist);

	// scan pulse
	float pulse = 0.7 + 0.3 * sin(TIME * 0.8 - dist * 18.0);

	vec3 color = base_color.rgb;
	vec3 glow = grid_color.rgb * g * emission_strength * fade * pulse;

	ALBEDO = color + glow * 0.15;
	ROUGHNESS = 0.25;
	METALLIC = 0.1;
	EMISSION = glow;
}
