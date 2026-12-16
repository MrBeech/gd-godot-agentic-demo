shader_type canvas_item;

// Full-screen post process for HANAMI // NOCTURNE:
// subtle chromatic aberration, mip-driven bloom assist, filmic contrast,
// colour tint, animated grain, vignette, impact flash and fade to black.

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float u_time = 0.0;
uniform float u_energy = 0.0;
uniform float u_fade = 1.0;
uniform float u_flash = 0.0;
uniform float u_aberration = 1.0;
uniform float u_grain = 0.045;
uniform float u_vignette = 0.44;
uniform vec3 u_tint : source_color = vec3(1.0);
uniform vec3 u_flash_color : source_color = vec3(1.0, 0.9, 0.86);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	float r2 = dot(c, c);
	vec2 dir = c * (0.0012 + r2 * 0.0050) * u_aberration * (1.0 + u_flash * 1.8);

	vec3 col;
	col.r = texture(screen_tex, uv + dir).r;
	col.g = texture(screen_tex, uv).g;
	col.b = texture(screen_tex, uv - dir).b;

	// bloom assist: lift bright areas with a blurred mip
	vec3 bloom = textureLod(screen_tex, uv, 2.5).rgb;
	col += max(bloom - 0.62, 0.0) * (0.10 + 0.06 * u_energy);

	// gentle filmic contrast + tint
	col = pow(max(col, 0.0), vec3(1.035));
	col = (col - 0.5) * 1.025 + 0.5;
	col *= u_tint;

	// vignette
	col *= 1.0 - u_vignette * smoothstep(0.04, 0.52, r2);

	// animated film grain, slightly stronger in shadows
	float n = hash(uv * vec2(1280.0, 720.0) + vec2(u_time * 41.0, u_time * 17.0));
	col += (n - 0.5) * u_grain * (1.15 - 0.55 * smoothstep(0.0, 0.4, dot(col, vec3(0.333))));

	// impact flash + global fade to black
	col += u_flash_color * u_flash * 0.38;
	col *= clamp(u_fade, 0.0, 1.0);
	COLOR = vec4(max(col, 0.0), 1.0);
}
