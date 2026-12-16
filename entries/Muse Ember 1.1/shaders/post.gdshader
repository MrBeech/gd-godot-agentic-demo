shader_type canvas_item;
// Post pass: kick-driven chromatic aberration + heat shimmer, gentle
// scanlines, vignette, soft tone curve, finale flash and master fade.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float kick = 0.0;
uniform float melody = 0.0;
uniform float u_time = 0.0;
uniform float fade = 1.0;
uniform float flash = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 dir = uv - 0.5;

	float shimmer = sin(uv.y * 140.0 - u_time * 7.0) * 0.0012 + sin(uv.x * 90.0 + u_time * 3.0) * 0.0008;
	vec2 suv = uv + vec2(shimmer, shimmer * 0.6) * (0.4 + melody);

	float ca = 0.0015 + kick * 0.011;
	vec3 c;
	c.r = texture(screen_tex, suv + dir * ca).r;
	c.g = texture(screen_tex, suv).g;
	c.b = texture(screen_tex, suv - dir * ca).b;

	c *= 0.96 + 0.04 * sin(uv.y * 1100.0 + u_time * 5.0);
	float vig = smoothstep(1.12, 0.3, length(dir) * 1.45);
	c *= mix(0.55, 1.0, vig);
	c = c / (1.0 + c * 0.32) * 1.22;
	c += vec3(1.0, 0.55, 0.2) * flash * 0.7;
	c += kick * 0.035;
	COLOR = vec4(c * fade, 1.0);
}
