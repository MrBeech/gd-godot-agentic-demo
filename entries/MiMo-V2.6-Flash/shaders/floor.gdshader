// SIGNALKATHEDRALE - Wellenboden mit Gitternetz & Beat-Schockwellen
shader_type spatial;
render_mode unshaded;

uniform float u_time = 0.0;
uniform float u_energy : hint_range(0.0, 1.0) = 0.0;
uniform float u_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float u_beat_age : hint_range(0.0, 10.0) = 10.0;
uniform vec3 u_col_a : source_color = vec3(0.05, 0.75, 1.0);
uniform vec3 u_col_b : source_color = vec3(0.45, 0.25, 1.0);
uniform vec3 u_col_deep : source_color = vec3(0.004, 0.006, 0.014);
uniform vec3 u_fog_col : source_color = vec3(0.01, 0.02, 0.05);
uniform float u_fog_start = 45.0;
uniform float u_fog_end = 260.0;
uniform float u_collapse : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world;
varying vec3 v_normal_w;
varying float v_dist;
varying float v_ripple;

float height_at(vec2 xz) {
	float d = length(xz);
	float w = sin(d * 0.12 - u_time * 1.6) * 0.60;
	w += sin(xz.x * 0.070 + u_time * 0.9) * 0.45;
	w += sin(xz.y * 0.055 - u_time * 0.7) * 0.45;
	w += sin((xz.x + xz.y) * 0.033 + u_time * 0.45) * 0.35;
	return w * (0.6 + u_energy * 1.5);
}

void vertex() {
	vec2 xz = VERTEX.xz;
	float e = 1.5;
	float h = height_at(xz);
	float hx = height_at(xz + vec2(e, 0.0));
	float hz = height_at(xz + vec2(0.0, e));

	// Schockwelle, die von der Mitte nach aussen laeuft
	float d = length(xz);
	float front = u_beat_age * 46.0;
	float dd = d - front;
	float ripple = exp(-(dd * dd) / 90.0) * exp(-u_beat_age * 1.1);
	ripple *= u_pulse;

	// Kollaps: Boden zieht sich zur Mitte
	float suck = 1.0 - u_collapse * 0.55 * exp(-d * 0.012);
	xz *= suck;

	VERTEX.xz = xz;
	VERTEX.y += h + ripple * 3.4;

	v_normal_w = normalize(vec3(-(hx - h) / e, 1.0, -(hz - h) / e));
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_dist = length(v_world - INV_VIEW_MATRIX[3].xyz);
	v_ripple = ripple;
}

void fragment() {
	vec2 p = v_world.xz;

	// Feines Gitter (4-Einheiten) + grobes Rahmen-Gitter (16-Einheiten)
	vec2 gp = p * 0.25;
	vec2 f = abs(fract(gp - 0.5) - 0.5) / max(fwidth(gp), vec2(1e-5, 1e-5));
	float line = 1.0 - min(min(f.x, f.y), 1.0);

	vec2 gp2 = p * 0.0625;
	vec2 f2 = abs(fract(gp2 - 0.5) - 0.5) / max(fwidth(gp2), vec2(1e-5, 1e-5));
	float line2 = 1.0 - min(min(f2.x, f2.y), 1.0);

	// Scheinwerfer von schraeg oben fuer die Wellen
	vec3 n = normalize(v_normal_w);
	float lam = max(dot(n, normalize(vec3(0.35, 0.85, 0.40))), 0.0);
	float lam2 = max(dot(n, normalize(vec3(-0.55, 0.45, -0.60))), 0.0);
	vec3 base = u_col_deep * 1.4 + u_col_a * 0.10 * lam + u_col_b * 0.07 * lam2;

	// Gitterfarbe driftet mit der Zeit durch das Spektrum
	float mixv = 0.5 + 0.5 * sin(p.x * 0.020 + p.y * 0.017 + u_time * 0.35);
	vec3 grid_col = mix(u_col_a, u_col_b, mixv);
	float grid_glow = (line * 0.55 + line2 * 1.35) * (0.45 + u_energy * 2.2);

	vec3 col = base + grid_col * grid_glow;
	col += u_col_b * v_ripple * 2.6;
	col += u_col_a * exp(-length(p) * 0.030) * (0.15 + u_pulse * 0.5);

	// Horizont-Nebel
	float fog = smoothstep(u_fog_start, u_fog_end, v_dist);
	col = mix(col, u_fog_col, fog);

	ALBEDO = col;
}
