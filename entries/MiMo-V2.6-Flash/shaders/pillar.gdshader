// SIGNALKATHEDRALE - MultiMesh-Saeulen des Lichtgitters
//
// WICHTIG: Der MultiMeshInstance3D liegt mit identischer Transform (nur die
// Instanz-Transformationen sind reine Translationen). Dadurch ist Lokalraum ==
// Weltraum und der Shader braucht keine inverse Model-Matrix.
shader_type spatial;
render_mode unshaded;

uniform float u_time = 0.0;
uniform float u_energy : hint_range(0.0, 1.0) = 0.0;
uniform float u_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float u_beat_age : hint_range(0.0, 10.0) = 10.0;
uniform float u_reveal : hint_range(0.0, 1.0) = 1.0;
uniform float u_collapse : hint_range(0.0, 1.0) = 0.0;
uniform vec3 u_col_a : source_color = vec3(0.05, 0.80, 1.0);
uniform vec3 u_col_b : source_color = vec3(0.55, 0.20, 1.0);
uniform vec3 u_col_hot : source_color = vec3(1.0, 0.95, 0.90);
uniform vec3 u_fog_col : source_color = vec3(0.01, 0.02, 0.05);
uniform float u_fog_start = 45.0;
uniform float u_fog_end = 260.0;

varying vec3 v_world;
varying vec3 v_normal;
varying vec3 v_viewdir;
varying float v_dist;
varying float v_seed;
varying float v_glow;
varying float v_grad;

void vertex() {
	vec4 custom = INSTANCE_CUSTOM;   // x: Phase, y: Seed, z: Hoehe, w: Breite
	float phase = custom.x;
	float seed = custom.y;
	float hbase = custom.z;
	float width = custom.w;

	// MODEL_MATRIX enthaelt bei MultiMesh die Instanz-Transformation
	vec3 ipos = MODEL_MATRIX[3].xyz;
	float r = length(ipos.xz);

	// Schockwelle, die von der Mitte nach aussen laeuft
	float front = u_beat_age * 46.0;
	float dd = r - front;
	float shock = exp(-(dd * dd) / 160.0) * exp(-u_beat_age * 1.2) * u_pulse;

	// Grundschwingung je Saeule
	float speed = 1.1 + fract(phase * 3.7) * 1.7;
	float wave = sin(u_time * speed + phase * TAU + r * 0.09);
	float h = hbase * (0.70 + 0.30 * wave);
	h *= 1.0 + u_energy * 0.60 + shock * 1.7;

	// Reveal in Akt I: das Gitter zündet von der Mitte nach aussen
	float reveal = smoothstep(r - 14.0, r + 2.0, u_reveal * 90.0);

	// Kollaps in Akt IV
	float pull = u_collapse * (0.30 + 0.60 * exp(-r * 0.012));
	vec3 center_pos = mix(ipos, vec3(0.0), pull);
	h *= 1.0 - u_collapse * 0.80;

	// Box hat Ursprung in der Mitte -> Basis auf y = 0
	vec3 lp = VERTEX;
	lp.y += 0.5;
	lp.y *= max(h, 0.001);
	lp.xz *= width * (1.0 - u_collapse * 0.35);
	v_grad = clamp(lp.y / max(h, 0.001), 0.0, 1.0);

	// Weltraum-Offset der Instanz zur Mitte hin (Translation-only-Instanzen)
	lp += center_pos - ipos;
	VERTEX = lp;

	v_world = ipos + lp;
	v_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	v_viewdir = normalize(cam - v_world);
	v_dist = length(cam - v_world);
	v_seed = seed;

	float glow = (0.35 + 0.65 * (0.5 + 0.5 * wave)) * reveal;
	glow *= 0.45 + u_energy * 1.35;
	glow += shock * 2.6;
	v_glow = glow;
}

void fragment() {
	float m = fract(v_seed * 7.31);
	vec3 col = mix(u_col_a, u_col_b, m);

	// Vertikaler Verlauf: Basis heller, Spitze faellt in den Nebel
	float grad = mix(1.35, 0.35, v_grad);
	float rim = pow(1.0 - abs(dot(normalize(v_normal), normalize(v_viewdir))), 2.0);

	vec3 lit = col * grad * (0.35 + v_glow);
	lit += u_col_hot * rim * (0.15 + u_energy * 0.55 + v_glow * 0.35);
	lit += mix(u_col_a, u_col_hot, 0.6) * pow(v_grad, 6.0) * v_glow * 0.5;

	float fog = smoothstep(u_fog_start, u_fog_end, v_dist);
	lit = mix(lit, u_fog_col, fog);

	ALBEDO = lit;
}
