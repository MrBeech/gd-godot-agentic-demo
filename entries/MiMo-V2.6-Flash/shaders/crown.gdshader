// SIGNALKATHEDRALE - Torusknoten-Krone und Halo-Ring
// Beide Meshes sind prozedural erzeugte Rohre (Sweep entlang einer Kurve).
shader_type spatial;
render_mode unshaded;

uniform float u_time = 0.0;
uniform float u_energy : hint_range(0.0, 1.0) = 0.0;
uniform float u_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float u_beat_age : hint_range(0.0, 10.0) = 10.0;
uniform float u_collapse : hint_range(0.0, 1.0) = 0.0;
uniform float u_reveal : hint_range(0.0, 1.0) = 1.0;
uniform vec3 u_col_a : source_color = vec3(0.05, 0.80, 1.0);
uniform vec3 u_col_b : source_color = vec3(0.55, 0.20, 1.0);
uniform vec3 u_col_hot : source_color = vec3(1.0, 0.95, 0.90);
uniform vec3 u_fog_col : source_color = vec3(0.01, 0.02, 0.05);
uniform float u_fog_start = 45.0;
uniform float u_fog_end = 260.0;
uniform float u_band_speed = 6.0;
uniform float u_band_count = 40.0;

varying vec3 v_world;
varying vec3 v_normal;
varying vec3 v_viewdir;
varying vec2 v_uv;
varying float v_dist;

void vertex() {
	// Pulsierende Skalierung um den Kurvenursprung
	float s = 1.0 + u_pulse * 0.06 - u_collapse * 0.55;
	vec3 p = VERTEX * s;
	VERTEX = p;

	v_uv = UV;
	v_world = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
	v_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	v_viewdir = normalize(cam - v_world);
	v_dist = length(cam - v_world);
}

void fragment() {
	// Energie laeuft als Band um das Rohr
	float band = 0.5 + 0.5 * sin(v_uv.x * u_band_count * TAU - u_time * u_band_speed);
	float band2 = 0.5 + 0.5 * sin(v_uv.x * u_band_count * 0.5 * TAU + u_time * 2.3);
	float rim = pow(1.0 - abs(dot(normalize(v_normal), normalize(v_viewdir))), 2.2);

	vec3 col = mix(u_col_a, u_col_b, 0.5 + 0.5 * sin(v_uv.x * 6.2831 + u_time * 0.4));
	col = mix(col, u_col_hot, band * (0.35 + u_energy * 0.45));

	float glow = (0.55 + 1.15 * band2) * (0.35 + u_energy * 1.5);
	glow *= smoothstep(0.0, 0.35, u_reveal);

	vec3 lit = col * glow;
	lit += u_col_hot * rim * (0.4 + u_energy * 0.9);
	lit += u_col_hot * u_collapse * 3.0;

	float fog = smoothstep(u_fog_start, u_fog_end, v_dist);
	lit = mix(lit, u_fog_col, fog * (1.0 - u_collapse * 0.8));

	ALBEDO = lit;
}
