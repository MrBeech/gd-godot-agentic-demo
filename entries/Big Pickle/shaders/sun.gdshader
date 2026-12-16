shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

uniform vec3 top_color : source_color = vec3(1.0, 0.95, 0.4);
uniform vec3 bottom_color : source_color = vec3(1.0, 0.1, 0.35);
uniform float stripe_freq : hint_range(0.0, 40.0) = 18.0;
uniform float stripe_width : hint_range(0.0, 0.5) = 0.18;
uniform float stripe_speed : hint_range(0.0, 2.0) = 0.15;
uniform float stripe_cutoff : hint_range(0.0, 1.0) = 0.45;
uniform float glow : hint_range(0.0, 3.0) = 1.2;
uniform float pulse : hint_range(0.0, 2.0) = 0.0;

void fragment() {
	vec2 uv = UV;
	float t = clamp(uv.y, 0.0, 1.0);
	vec3 col = mix(bottom_color, top_color, pow(t, 0.65));
	// horizontal stripes on lower half
	float y = uv.y;
	if (y < stripe_cutoff) {
		float s = sin((y * stripe_freq - TIME * stripe_speed) * 3.14159);
		float mask = smoothstep(stripe_width, stripe_width + 0.05, abs(s));
		// thicker gaps toward bottom
		float gap_boost = smoothstep(stripe_cutoff, 0.0, y);
		mask = mix(mask, smoothstep(stripe_width + gap_boost * 0.12, stripe_width + gap_boost * 0.12 + 0.05, abs(s)), 0.7);
		col *= mix(0.0, 1.0, mask);
	}
	col *= (glow + pulse * 0.4);
	ALBEDO = col;
	ALPHA = 1.0;
}
