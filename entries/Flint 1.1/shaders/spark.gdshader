shader_type spatial;
render_mode unshaded, blend_add;
// MultiMesh spark particles: per-instance colour comes in via COLOR,
// global intensity/kick uniforms pump the whole field in sync with the beat.

uniform float kick = 0.0;
uniform float intensity = 1.0;

void fragment() {
	vec3 col = COLOR.rgb * intensity * (1.15 + kick * 0.9);
	ALBEDO = col;
	ALPHA = clamp(COLOR.a, 0.0, 1.0);
}
