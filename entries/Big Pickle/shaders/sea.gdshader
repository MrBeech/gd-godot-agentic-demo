shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;

uniform vec3 deep_color : source_color = vec3(0.01, 0.02, 0.08);
uniform vec3 shallow_color : source_color = vec3(0.05, 0.0, 0.12);
uniform vec3 grid_color : source_color = vec3(1.0, 0.2, 0.8);
uniform vec3 grid_color2 : source_color = vec3(0.1, 0.9, 1.0);
uniform float grid_scale : hint_range(0.1, 20.0) = 2.0;
uniform float line_width : hint_range(0.001, 0.2) = 0.035;
uniform float speed : hint_range(0.0, 5.0) = 1.2;
uniform float wave_amp : hint_range(0.0, 2.0) = 0.35;
uniform float wave_freq : hint_range(0.0, 5.0) = 0.8;
uniform float beat_pulse : hint_range(0.0, 2.0) = 0.0;
uniform float horizon_fade : hint_range(0.0, 1.0) = 0.7;
uniform float time = 0.0;

varying vec3 world_pos;
varying float v_wave;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(world_pos.x * wave_freq + time * speed * 1.5) * wave_amp;
	w += sin(world_pos.z * 0.35 + time * speed * 0.8) * wave_amp * 0.6;
	w += sin((world_pos.x + world_pos.z) * 0.6 + time * 1.2) * wave_amp * 0.25 * (1.0 + beat_pulse);
	VERTEX.y += w;
	v_wave = w;
}

void fragment() {
	vec2 uv = world_pos.xz * 0.1 * grid_scale;
	uv.y += time * speed * 0.35;
	vec2 g = abs(fract(uv) - 0.5);
	float line_x = smoothstep(line_width, line_width * 0.2, g.x);
	float line_y = smoothstep(line_width, line_width * 0.2, g.y);
	float grid = max(line_x, line_y);
	// perspective fade
	float dist = length(world_pos.xz) / 60.0;
	float fade = clamp(1.0 - dist * 0.9, 0.0, 1.0);
	float horizon = clamp(1.0 - dist * horizon_fade, 0.0, 1.0);
	vec3 gc = mix(grid_color, grid_color2, clamp(world_pos.z / -40.0 + 0.5, 0.0, 1.0));
	float pulse = 0.6 + 0.4 * beat_pulse;
	vec3 base = mix(deep_color, shallow_color, clamp(v_wave * 0.5 + 0.5, 0.0, 1.0));
	vec3 col = base + gc * grid * (0.9 + pulse * 0.8) * fade;
	// horizon haze
	col = mix(vec3(0.25, 0.05, 0.2), col, clamp(horizon + 0.15, 0.0, 1.0));
	ALBEDO = col;
	EMISSION = gc * grid * (0.5 + pulse) * fade;
	METALLIC = 0.2;
	ROUGHNESS = 0.35;
	SPECULAR = 0.6;
}
