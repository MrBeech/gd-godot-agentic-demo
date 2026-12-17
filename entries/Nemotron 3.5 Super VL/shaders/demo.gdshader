shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float u_time : hint_range(0, 4096);
uniform float u_beat : hint_range(0, 4);
uniform float u_kick : hint_range(0, 1);
uniform float u_level : hint_range(0, 2);
uniform float u_act : hint_range(0, 4);
uniform vec4 u_color_a;
uniform vec4 u_color_b;

void vertex() {
	float d = sin(VERTEX.x * 1.1 + u_time * 1.8) * cos(VERTEX.z * 1.1 - u_time * 1.3);
	d += sin(u_time * 3.5 + u_beat * 3.14159) * 0.5;
	d += sin(VERTEX.x * 0.5 + VERTEX.z * 0.5 + u_time * 2.5) * 0.3;
	float pulse = 1.0 + u_kick * 1.4 + u_level * 0.7;
	VERTEX += NORMAL * d * 0.3 * pulse;
	VERTEX += NORMAL * u_act * 0.1;
}

void fragment() {
	vec3 m = mix(u_color_a.rgb, u_color_b.rgb, sin(u_time * 0.6 + UV.x * 2.0 + UV.y) * 0.5 + 0.5);
	float band = smoothstep(0.45, 0.55, sin(u_time * 4.0 + UV.x * 3.0) * 0.5 + 0.5);
	m = mix(m, u_color_b.rgb, band * 0.5);
	float flash = 1.0 + u_kick * 2.0 + u_level * 0.8;
	ALBEDO = m * flash;
	ALPHA = 1.0;
}
