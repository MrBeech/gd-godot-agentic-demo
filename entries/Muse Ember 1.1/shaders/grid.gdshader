shader_type spatial;
render_mode unshaded;
// Reactive synthwave grid floor: cyan cell lines, outward-running ring
// pulses on every kick, warm centre glow, exponential distance fade.

uniform float u_time = 0.0;
uniform float kick = 0.0;
uniform float bass = 0.0;
uniform float heat = 0.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 xz = world_pos.xz;
	float r = length(xz);

	vec2 cell = abs(fract(xz / 2.0) - 0.5);
	float line = smoothstep(0.44, 0.5, max(cell.x, cell.y));
	float minor = smoothstep(0.485, 0.5, max(abs(fract(xz / 0.5) - 0.5).x, abs(fract(xz / 0.5) - 0.5).y));

	float pulse_phase = fract(r * 0.09 - u_time * 0.55);
	float pulse = pow(smoothstep(0.32, 0.0, abs(pulse_phase - 0.5)), 2.0);

	vec3 bg = vec3(0.012, 0.01, 0.035);
	vec3 col = bg;
	col += vec3(0.05, 0.65, 0.85) * line * (0.22 + bass * 0.5 + heat * 0.25);
	col += vec3(0.02, 0.25, 0.35) * minor * 0.35;
	col += vec3(1.0, 0.42, 0.05) * pulse * (0.25 + kick * 1.1) * exp(-r * 0.035);
	col += vec3(0.9, 0.3, 0.05) * exp(-r * 0.14) * (0.35 + bass * 0.6 + kick * 0.4);

	float fade = exp(-r * 0.028);
	col = mix(bg, col, clamp(fade + 0.12, 0.0, 1.0));
	ALBEDO = col;
}
