shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

// PHONON BLOOM -- halo swarm. 8192 billboard quads whose full orbit is
// computed on the GPU from INSTANCE_CUSTOM seeds and the director uniforms,
// so the CPU never touches a single particle transform.

uniform float time = 0.0;
uniform float speed = 0.3;
uniform float radius = 3.4;
uniform float spread = 1.0;
uniform float brightness = 1.0;
uniform float kick = 0.0;
uniform float bloom = 0.0;
uniform vec3 color_a : source_color = vec3(0.2, 0.8, 1.0);
uniform vec3 color_b : source_color = vec3(1.0, 0.35, 0.75);

varying vec3 v_color;
varying float v_alpha;
varying float v_shape;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	float a = seed.x * TAU;
	float b = seed.y;
	float c = seed.z;
	float d = seed.w;

	float drift = time * speed * mix(0.25, 1.25, d);
	float ang = a + drift * (0.6 + 0.4 * sin(b * TAU + time * 0.13));
	float tilt = mix(-0.9, 0.9, c) + 0.25 * sin(time * 0.21 + a * 3.0);
	float r = radius * mix(0.35, 1.15, fract(b + time * 0.035));
	r *= 1.0 + kick * 0.55 * spread;

	float y = sin(tilt) * r * 0.55 + sin(time * 0.6 + a * 2.0) * 0.22;
	vec3 center = vec3(cos(ang) * r, y, sin(ang) * r);

	vec4 view_pos = VIEW_MATRIX * vec4(center, 1.0);
	float size = mix(0.012, 0.045, d) * (1.0 + kick * 1.5) * (0.6 + bloom * 0.8);
	float streak = mix(1.0, 3.2, step(0.72, fract(d * 7.0)));
	view_pos.xy += vec2(VERTEX.x * size * streak, VERTEX.y * size);
	POSITION = PROJECTION_MATRIX * view_pos;

	float hue = fract(b + time * 0.02 + kick * 0.08);
	v_color = mix(color_a, color_b, smoothstep(0.2, 0.9, hue));
	v_alpha = mix(0.25, 0.9, d) * brightness;
	v_shape = d;
}

void fragment() {
	vec2 q = UV - 0.5;
	float dd = length(q * vec2(1.0, 2.2));
	float dot_mask = smoothstep(0.5, 0.0, dd);
	float core = smoothstep(0.25, 0.0, dd);
	vec3 col = v_color * (dot_mask * 0.6 + core * 1.4);
	ALBEDO = col;
	ALPHA = dot_mask * v_alpha;
}
