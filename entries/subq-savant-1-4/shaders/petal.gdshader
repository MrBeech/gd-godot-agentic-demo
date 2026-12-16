shader_type spatial;

// PHONON BLOOM -- petal shell. A UV sphere is carved into a rotating flower:
// vertex displacement opens the petals, the fragment stage discards the gaps
// and draws veins/rim light. Unfolding and colour are driven by the director.

render_mode cull_disabled, depth_draw_opaque, specular_schlick_ggx;

uniform float time = 0.0;
uniform float bloom = 0.0;
uniform float energy = 0.0;
uniform float kick = 0.0;
uniform float treble = 0.0;
uniform float lead = 0.0;
uniform float dissolve = 0.0;
uniform float petal_count = 7.0;
uniform float sharpness = 2.6;
uniform float twist = 1.0;
uniform float radius = 1.0;
uniform vec3 color_a : source_color = vec3(0.15, 0.75, 1.0);
uniform vec3 color_b : source_color = vec3(1.0, 0.25, 0.7);

varying vec3 v_local;
varying float v_mask;
varying float v_theta;
varying float v_phi;

void vertex() {
	vec3 n = normalize(VERTEX);
	float theta = acos(clamp(n.y, -1.0, 1.0));
	float phi = atan(n.z, n.x);
	float petal = pow(abs(sin(phi * petal_count * 0.5)), sharpness);

	float open = smoothstep(0.0, 1.0, bloom);
	float ripple = sin(theta * 16.0 - time * 2.6 + petal * 6.0 + kick * 5.0);
	float flare = sin(theta) * sin(theta);          // widest at the equator
	float disp = open * (petal * 0.55 + 0.10 * ripple) * (0.35 + 0.65 * flare);
	disp += kick * 0.04 * ripple * petal;
	VERTEX += n * disp;

	// twist around the vertical axis, stronger near the poles
	float ang = open * twist * (0.9 + 0.2 * sin(time * 0.35)) * (1.0 - theta / PI);
	float c = cos(ang);
	float s = sin(ang);
	VERTEX.xz = mat2(vec2(c, s), vec2(-s, c)) * VERTEX.xz;

	VERTEX *= radius;
	v_local = n;
	v_mask = petal;
	v_theta = theta;
	v_phi = phi;
}

void fragment() {
	// petal gaps carved out of the shell
	float edge = v_mask + 0.10 * sin(v_theta * 9.0 + time * 0.8);
	float cut = 0.18 + dissolve * 0.75;
	if (edge < cut) {
		discard;
	}

	// veins running along each petal
	float veins = 0.5 + 0.5 * sin(v_phi * petal_count * 6.0 + v_theta * 7.0 - time);
	float cross_veins = 0.5 + 0.5 * sin(v_theta * 42.0 - time * 1.4);
	float vein = smoothstep(0.75, 1.0, veins) * 0.5 + smoothstep(0.85, 1.0, cross_veins) * 0.3;

	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	float band = clamp(v_theta / PI, 0.0, 1.0);
	vec3 col = mix(color_a, color_b, smoothstep(0.15, 0.85, band + 0.2 * sin(time * 0.4)));
	col = mix(col, vec3(1.0), vein * 0.35);

	float glow = 0.55 + energy * 2.6 + fres * (1.3 + kick * 2.6) + lead * 0.5;
	glow *= 1.0 - dissolve * 0.65;

	ALBEDO = col * 0.04;
	EMISSION = col * glow;
	METALLIC = 0.15;
	ROUGHNESS = 0.4;
	ALPHA = smoothstep(cut, cut + 0.12, edge);
}
