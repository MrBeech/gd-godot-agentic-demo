shader_type canvas_item;
// TESSERACT TIDE -- final image pass: beat-driven chromatic aberration,
// glitch tearing on transitions, vignette, grain, flash and fades.

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform float u_time = 0.0;
uniform float u_kick = 0.0;
uniform float u_fade = 1.0;
uniform float u_flash = 0.0;
uniform float u_aberr = 0.02;
uniform float u_glitch = 0.0;
uniform float u_bars = 0.0;
uniform vec3 u_flash_col : source_color = vec3(1.0, 0.92, 0.85);

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	if (u_glitch > 0.001) {
		float tick = floor(u_time * 24.0);
		float row = floor(uv.y * mix(10.0, 40.0, hash21(vec2(tick, 3.0))));
		float n = hash21(vec2(row, tick));
		float on = step(1.0 - 0.45 * u_glitch, hash21(vec2(tick, row * 1.7)));
		uv.x += (n - 0.5) * 0.12 * u_glitch * on;
	}
	vec2 c = uv - 0.5;
	float ab = (u_aberr + 0.05 * u_kick + 0.12 * u_glitch) * dot(c, c);
	vec3 col;
	col.r = texture(screen_tex, uv + c * ab).r;
	col.g = texture(screen_tex, uv).g;
	col.b = texture(screen_tex, uv - c * ab).b;

	col *= 1.0 - dot(c, c) * 1.25;
	col += (hash21(FRAGCOORD.xy + fract(u_time) * 173.0) - 0.5) * 0.035;
	col += u_flash_col * u_flash;
	col *= u_fade;
	float bar = step(abs(SCREEN_UV.y - 0.5), 0.5 - 0.5 * u_bars);
	COLOR = vec4(col * bar, 1.0);
}
