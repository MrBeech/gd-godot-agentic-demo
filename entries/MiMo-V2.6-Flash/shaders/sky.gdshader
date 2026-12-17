// SIGNALKATHEDRALE - prozeduraler Sternen-Nebel-Himmel (MiMo-V2.6-Flash)
// Wird als innere Flaeche einer Kugel gerendert (cull_front) und folgt der Kamera.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never;

uniform float u_time : hint_range(0.0, 10000.0) = 0.0;
uniform vec3 u_col_deep : source_color = vec3(0.004, 0.006, 0.020);
uniform vec3 u_col_glow : source_color = vec3(0.02, 0.10, 0.22);
uniform vec3 u_col_star : source_color = vec3(0.85, 0.93, 1.00);
uniform float u_energy : hint_range(0.0, 1.0) = 0.0;
uniform float u_horizon : hint_range(0.0, 4.0) = 1.0;

varying vec3 v_dir;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(17.1, 9.7);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_dir = normalize(VERTEX);
}

void fragment() {
	vec3 d = normalize(v_dir);
	vec2 sp = vec2(atan(d.z, d.x) / TAU + 0.5,
			acos(clamp(d.y, -1.0, 1.0)) / PI);

	// Grundverlauf: Zenit dunkel, Horizont leicht erhellt
	float horizon = pow(1.0 - abs(d.y), 6.0);
	vec3 col = mix(u_col_deep, u_col_glow, horizon * u_horizon);

	// Nebelband (FBM), langsam driftend
	vec2 np = vec2(sp.x * 8.0, sp.y * 4.0) + vec2(u_time * 0.006, u_time * 0.002);
	float neb = fbm(np * 2.2);
	neb = smoothstep(0.42, 0.95, neb);
	vec3 neb_col = mix(u_col_glow * 1.6, u_col_deep + u_col_glow * 2.2, neb);
	col = mix(col, neb_col, neb * 0.55 * (0.55 + 0.45 * u_energy));

	// Sternfeld
	vec2 g = sp * vec2(320.0, 160.0);
	vec2 id = floor(g);
	vec2 f = fract(g);
	float h = hash21(id);
	float star = 0.0;
	if (h > 0.965) {
		vec2 pos = vec2(hash21(id + 3.7), hash21(id + 9.1));
		float dist = length(f - pos);
		float size = mix(0.035, 0.13, hash21(id + 5.5));
		float tw = 0.65 + 0.35 * sin(u_time * (1.5 + h * 6.0) + h * 40.0);
		star = smoothstep(size, 0.0, dist) * tw;
		star *= (0.35 + 0.65 * hash21(id + 1.3));
	}
	col += u_col_star * star * (1.2 + 1.4 * u_energy);

	// Dezenter Aufhellungs-Glanz um die Horizontlinie
	col += u_col_glow * horizon * horizon * 0.35 * (0.6 + u_energy);

	ALBEDO = col;
}
