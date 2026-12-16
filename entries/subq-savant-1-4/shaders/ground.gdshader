shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

// PHONON BLOOM -- resonant floor. Polar grid + expanding shock rings, all
// procedural in world space so the plane can be a single quad.

uniform float time = 0.0;
uniform float energy = 0.0;
uniform float kick = 0.0;
uniform float bell = 0.0;
uniform vec3 color_a : source_color = vec3(0.1, 0.6, 1.0);
uniform vec3 color_b : source_color = vec3(1.0, 0.3, 0.65);

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world.xz;
	float r = length(p);
	float ang = atan(p.y, p.x);

	float rings = smoothstep(0.86, 1.0, abs(sin(r * 2.3 - time * 0.7)));
	rings *= smoothstep(20.0, 4.0, r);
	float spokes = smoothstep(0.90, 1.0, abs(sin(ang * 24.0)));
	spokes *= smoothstep(18.0, 2.5, r) * smoothstep(0.6, 3.2, r);
	float grid = max(rings * 0.72, spokes * 0.30);

	float kphase = fract(r * 0.14 - time * 0.5);
	float kring = smoothstep(0.90, 1.0, kphase) * kick * smoothstep(18.0, 2.0, r);

	float bphase = fract(r * 0.09 - time * 0.3);
	float bring = smoothstep(0.93, 1.0, bphase) * bell * smoothstep(22.0, 3.0, r);

	float glow = exp(-r * 0.32);

	vec3 col = mix(color_a, color_b, smoothstep(1.0, 9.0, r));
	float lit = grid * (0.22 + energy * 0.75) + kring * 1.4 + bring * 1.1 + glow * 0.05;
	ALBEDO = col * lit;
	ALPHA = smoothstep(24.0, 6.0, r) * clamp(0.5 + lit, 0.0, 1.0);
}
