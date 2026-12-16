shader_type canvas_item;
render_mode unshaded;

// PHONON BLOOM -- screen-space grade: chromatic aberration, vignette,
// film grain, beat flash and fade. Sits on a full-screen ColorRect above 3D.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

uniform float aberration = 0.0018;
uniform float vignette = 0.55;
uniform float grain = 0.035;
uniform float flash = 0.0;
uniform float fade = 1.0;
uniform float time = 0.0;
uniform float energy = 0.0;
uniform vec3 tint : source_color = vec3(1.0);

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	float r2 = dot(c, c);

	// radial chromatic aberration
	vec2 off = c * aberration * (0.4 + r2 * 3.0);
	vec3 col;
	col.r = texture(screen_tex, uv + off).r;
	col.g = texture(screen_tex, uv).g;
	col.b = texture(screen_tex, uv - off).b;

	// gentle bloom-ish lift of the brightest channel
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col += col * smoothstep(0.55, 1.0, luma) * 0.12;

	col *= tint;

	// beat flash (white / warm)
	col += vec3(0.55, 0.65, 0.9) * flash * 0.35;

	// rolling interference bar, very subtle
	float bar = smoothstep(0.0, 0.08, abs(fract(uv.y * 2.0 - time * 0.06) - 0.5));
	col *= 0.98 + 0.02 * bar;

	// film grain
	float n = hash12(uv * vec2(1920.0, 1080.0) + fract(time) * 131.7);
	col += (n - 0.5) * grain;

	// vignette
	float vig = smoothstep(0.95, 0.25, r2 * (1.0 + vignette));
	col *= mix(1.0, vig, vignette);

	// fade to black
	col *= fade;

	COLOR = vec4(col, 1.0);
}
