// SIGNALKATHEDRALE - Post-Processing: chromatische Aberration, Vignette,
// Filmkorn, Scanlines und Akt-Blitz (CanvasLayer, liest den Bildschirm).
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float u_time = 0.0;
uniform float u_energy : hint_range(0.0, 1.0) = 0.0;
uniform float u_flash : hint_range(0.0, 1.0) = 0.0;
uniform float u_aberration : hint_range(0.0, 1.0) = 0.25;
uniform float u_vignette : hint_range(0.0, 1.0) = 0.85;
uniform float u_grain : hint_range(0.0, 0.5) = 0.05;
uniform float u_scan : hint_range(0.0, 1.0) = 0.35;
uniform float u_saturation : hint_range(0.0, 2.0) = 1.18;
uniform float u_contrast : hint_range(0.5, 2.0) = 1.10;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	float r2 = dot(c, c);

	// Radiale chromatische Aberration (staerker am Rand, getrieben von Energie)
	float amt = (0.0012 + 0.0060 * u_aberration) * (0.35 + r2 * 3.2)
			* (0.5 + u_energy);
	vec2 off = c * amt;
	float rr = texture(screen_tex, uv + off).r;
	float gg = texture(screen_tex, uv).g;
	float bb = texture(screen_tex, uv - off).b;
	vec3 col = vec3(rr, gg, bb);

	// Sattigung + Kontrast
	float l = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col = mix(vec3(l), col, u_saturation);
	col = (col - 0.5) * u_contrast + 0.5;

	// Vignette
	float vig = smoothstep(1.05, 0.18, r2 * 2.4);
	col *= mix(1.0, vig, u_vignette);

	// Dezente Scanlines
	float scan = 0.5 + 0.5 * sin(uv.y * 720.0 * 3.14159);
	col *= 1.0 - 0.055 * u_scan * scan;

	// Filmkorn
	float n = hash21(uv * vec2(1920.0, 1080.0) + fract(u_time) * 137.0);
	col += (n - 0.5) * u_grain * (0.45 + u_energy);

	// Akt-Blitz / Kollaps-Blitz
	col = mix(col, vec3(1.0), clamp(u_flash, 0.0, 1.0));

	COLOR = vec4(max(col, vec3(0.0)), 1.0);
}
