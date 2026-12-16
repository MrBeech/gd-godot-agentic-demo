shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

// Soft additive glow motes (drifting pollen / fireflies) rendered from a
// MultiMesh of quads with analytic radial falloff.

uniform float u_time = 0.0;
uniform float u_energy = 0.0;
uniform float u_kick = 0.0;
uniform float u_visible = 1.0;
uniform float u_storm = 0.0;
uniform vec3 u_color_a : source_color = vec3(1.0, 0.86, 0.62);
uniform vec3 u_color_b : source_color = vec3(1.0, 0.56, 0.76);

varying vec3 v_color;
varying float v_intensity;

void vertex() {
	vec3 anchor = MODEL_MATRIX[3].xyz;
	vec4 cd = INSTANCE_CUSTOM; // x = phase, y = speed, z = rank, w = unused
	float phase = cd.x;
	float speed = cd.y;
	float rank = cd.z;
	float vis = clamp((u_visible - rank) / 0.08, 0.0, 1.0);
	float world_size = length(MODEL_MATRIX[0].xyz) * (0.7 + 0.3 * vis);

	vec3 pos = anchor;
	float t = u_time * speed;
	pos.x += sin(t * 0.70 + phase * 31.0) * (1.1 + 1.6 * u_storm);
	pos.y += sin(t * 0.50 + phase * 17.0) * 0.85 + 0.45 * sin(t * 0.23 + phase * 7.0);
	pos.z += cos(t * 0.60 + phase * 23.0) * (1.1 + 1.6 * u_storm);

	// orbit gently around the tree crown so motes gather around the blossoms
	vec3 tree = vec3(-11.0, 9.4, -8.0);
	vec3 rel = pos - tree;
	float ang = 0.18 * sin(u_time * 0.22 + phase * 9.0) * (1.0 + u_storm);
	float ca = cos(ang);
	float sa = sin(ang);
	pos = tree + vec3(rel.x * ca - rel.z * sa, rel.y, rel.x * sa + rel.z * ca);

	float cam_dist = length(pos - INV_VIEW_MATRIX[3].xyz);
	world_size = min(world_size, cam_dist * 0.030);
	float near_fade = smoothstep(0.8, 2.2, cam_dist);

	vec3 cam_right = INV_VIEW_MATRIX[0].xyz;
	vec3 cam_up = INV_VIEW_MATRIX[1].xyz;
	vec3 cam_fwd = INV_VIEW_MATRIX[2].xyz;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(cam_right * world_size, 0.0),
		vec4(cam_up * world_size, 0.0),
		vec4(cam_fwd * world_size, 0.0),
		vec4(pos, 1.0));

	float tw = 0.55 + 0.45 * sin(u_time * (2.0 + speed * 3.0) + phase * 60.0);
	v_color = mix(u_color_a, u_color_b, fract(phase * 7.31));
	v_intensity = vis * near_fade * (0.35 + 0.65 * tw) * (0.55 + u_energy * 0.50 + u_kick * 0.55);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float core = exp(-r * r * 10.0);
	float halo = exp(-r * r * 2.4) * 0.34;
	float a = (core + halo) * smoothstep(1.0, 0.65, r);
	if (a < 0.008) {
		discard;
	}
	ALBEDO = v_color * v_intensity * a * 1.25;
}
