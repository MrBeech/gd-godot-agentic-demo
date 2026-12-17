// SIGNALKATHEDRALE - Staubpartikel (GPU-Partikel, additiv, kugelfoermig)
// Kein Billboard-Render-Mode noetig: die Draw-Pass-Meshes sind kleine Kugeln.
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never;

uniform float u_energy : hint_range(0.0, 1.0) = 0.0;
uniform vec3 u_col_a : source_color = vec3(0.05, 0.80, 1.0);
uniform vec3 u_col_hot : source_color = vec3(1.0, 0.95, 0.90);

void fragment() {
	// Weicher Kugel-Fall-off: Mitte hell, Rand verschwindet
	float ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float a = pow(ndv, 1.7);
	vec3 col = mix(u_col_a, u_col_hot, COLOR.r) * (0.55 + 1.6 * u_energy);
	ALBEDO = col * a;
	ALPHA = a;
}
