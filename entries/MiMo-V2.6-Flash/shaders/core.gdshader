// SIGNALKATHEDRALE - Der Signalkern (zentraler Oktaeder-Kristall)
shader_type spatial;
render_mode unshaded;

uniform float u_time = 0.0;
uniform float u_energy : hint_range(0.0, 1.0) = 0.0;
uniform float u_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float u_collapse : hint_range(0.0, 1.0) = 0.0;
uniform float u_reveal : hint_range(0.0, 1.0) = 0.0;
uniform vec3 u_col_a : source_color = vec3(0.05, 0.80, 1.0);
uniform vec3 u_col_b : source_color = vec3(0.55, 0.20, 1.0);
uniform vec3 u_col_hot : source_color = vec3(1.0, 0.95, 0.90);

varying vec3 v_normal;
varying vec3 v_viewdir;
varying vec3 v_local;

void vertex() {
	float s = (0.35 + 0.65 * u_reveal) * (1.0 + u_pulse * 0.10 - u_collapse * 0.45);
	vec3 p = VERTEX * s;
	VERTEX = p;
	v_local = p;
	v_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 wpos = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
	v_viewdir = normalize(INV_VIEW_MATRIX[3].xyz - wpos);
}

void fragment() {
	vec3 n = normalize(v_normal);
	vec3 v = normalize(v_viewdir);
	float ndv = abs(dot(n, v));
	float rim = pow(1.0 - ndv, 3.0);

	// Facetten: Farbe je Flachennormalen, Kern aufhellend
	vec3 col = mix(u_col_a, u_col_b, 0.5 + 0.5 * n.y);
	float core = pow(ndv, 1.6) * (0.25 + u_energy * 1.1 + u_collapse * 3.0);
	float ring = 0.5 + 0.5 * sin(length(v_local) * 6.0 - u_time * 5.0);

	vec3 lit = col * (0.35 + 0.55 * ring) * (0.4 + u_energy);
	lit += u_col_hot * core;
	lit += mix(u_col_a, u_col_hot, 0.5) * rim * (0.6 + u_energy * 1.2);
	lit += u_col_hot * u_collapse * 4.0;

	ALBEDO = lit;
}
