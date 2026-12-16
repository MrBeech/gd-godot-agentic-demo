shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float vignette : hint_range(0.0, 2.0) = 0.45;
uniform float aberration : hint_range(0.0, 5.0) = 0.8;
uniform float scanline_strength : hint_range(0.0, 1.0) = 0.08;
uniform float glow_boost : hint_range(0.0, 1.0) = 0.08;
uniform float beat : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	float d = length(c);
	float ab = aberration * 0.0015 * (0.5 + beat);
	float r = texture(screen_texture, uv + c * ab).r;
	float g = texture(screen_texture, uv).g;
	float bch = texture(screen_texture, uv - c * ab).b;
	vec3 col = vec3(r, g, bch);
	// scanlines
	float scan = sin(uv.y * 900.0) * 0.5 + 0.5;
	col *= 1.0 - scanline_strength * scan * 0.4;
	// vignette
	float vig = smoothstep(0.9, 0.2, d * (1.0 + vignette));
	col *= mix(0.75, 1.0, vig);
	// subtle bloom-like lift
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	col += col * smoothstep(0.45, 1.0, lum) * glow_boost;
	// beat pulse brighten
	col *= 1.0 + beat * 0.04;
	COLOR = vec4(col, 1.0);
}
