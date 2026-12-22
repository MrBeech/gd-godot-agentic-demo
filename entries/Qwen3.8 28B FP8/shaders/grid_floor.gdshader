shader_type spatial;
render_mode unshaded, blend_mix;

uniform float u_time : hint_range(0.0, 1000.0) = 0.0;
uniform float u_energy : hint_range(0.0, 1.0) = 0.0;
uniform float u_act : hint_range(0.0, 2.0) = 0.0;
uniform float u_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec3 u_color_line : source_color = vec3(0.0, 0.8, 0.95);
uniform vec3 u_color_glow : source_color = vec3(0.55, 0.15, 0.9);

varying vec3 v_wp;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_wp.xz;
	vec2 q = vec2(p.x, p.y + u_time * 4.0);
	vec2 g = abs(fract(q * 0.25) - 0.5) / fwidth(q * 0.25);
	float line = 1.0 - min(min(g.x, g.y), 1.0);
	line = smoothstep(0.55, 1.0, line);

	float pulse = 0.5 + 0.5 * sin(u_time * 2.0);
	float dist = length(p);
	float fade = exp(-dist * 0.022);

	vec3 col = u_color_line * line * (0.35 + u_energy * 1.1 + pulse * 0.1);
	col += u_color_glow * fade * 0.1;
	col = mix(col, vec3(1.0, 0.98, 0.95), u_flash * 0.8);
	ALBEDO = col;
	ALPHA = clamp(fade * 1.4, 0.0, 1.0);
}
