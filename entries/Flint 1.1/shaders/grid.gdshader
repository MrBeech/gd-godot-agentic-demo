shader_type spatial;
render_mode unshaded;
// Reactive synthwave grid floor: cyan cell lines, an orange pulse ring
// that expands with the clock, warm falloff with distance.

uniform float u_time = 0.0;
uniform float kick = 0.0;
uniform float bass = 0.0;
uniform float heat = 0.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// The floor plane lies in the XY plane, so use world x/y.
	vec2 p = world_pos.xy;
	float cell = max(abs(fract(p.x / 3.0) - 0.5), abs(fract(p.y / 3.0) - 0.5));
	float line = smoothstep(0.42, 0.5, cell);
	float r = length(p);
	float pulse_phase = fract(r * 0.12 - u_time * 0.55);
	float pulse = pow(smoothstep(0.3, 0.0, abs(pulse_phase - 0.5)), 2.0);

	vec3 col = vec3(0.012, 0.01, 0.035);
	col += vec3(0.1, 0.75, 1.0) * line * (0.25 + bass * 0.5 + heat * 0.3);
	col += vec3(1.0, 0.5, 0.1) * pulse * (0.3 + kick * 1.2) * exp(-r * 0.03);
	ALBEDO = col;
}
