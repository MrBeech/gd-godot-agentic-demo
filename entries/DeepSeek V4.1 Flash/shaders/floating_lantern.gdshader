shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

// Floating paper lanterns (toro nagashi) as a MultiMesh of boxes.
// Each instance drifts, bobs and flickers deterministically from u_time;
// u_appear releases them one after another during acts 2 and 3.

uniform float u_time = 0.0;
uniform float u_energy = 0.0;
uniform float u_kick = 0.0;
uniform float u_appear = 0.0;
uniform float u_storm = 0.0;
uniform vec3 u_color_a : source_color = vec3(1.0, 0.66, 0.34);
uniform vec3 u_color_b : source_color = vec3(1.0, 0.40, 0.55);

varying vec3 v_normal;
varying vec3 v_local;
varying float v_flicker;
varying vec3 v_color;

void vertex() {
	vec4 cd = INSTANCE_CUSTOM; // x = phase, y = rank, z = speed, w = unused
	float phase = cd.x;
	float rank = cd.y;
	float speed = cd.z;
	float vis = clamp((u_appear - rank) / 0.07, 0.0, 1.0);

	vec3 anchor = MODEL_MATRIX[3].xyz;
	vec3 pos = anchor;
	pos.x += sin(u_time * 0.22 * speed + phase * 6.2831853) * 1.1;
	pos.z += cos(u_time * 0.17 * speed + phase * 9.0) * 0.9 + u_storm * 0.8 * sin(phase * 20.0 + u_time * 0.6);
	pos.y += 0.10 * sin(u_time * 0.9 + phase * 14.0)
		+ u_storm * (0.25 + 0.35 * (0.5 + 0.5 * sin(phase * 31.0))) * 1.6;

	mat4 world = MODEL_MATRIX;
	world[3].xyz = pos;
	world[0].xyz *= vis;
	world[1].xyz *= vis;
	world[2].xyz *= vis;
	MODELVIEW_MATRIX = VIEW_MATRIX * world;

	float flick = 0.82 + 0.18 * sin(u_time * (5.5 + speed * 3.0) + phase * 47.0);
	v_flicker = vis * flick * (0.85 + u_energy * 0.45 + u_kick * 0.55);
	v_color = mix(u_color_a, u_color_b, fract(phase * 5.7));
	v_normal = NORMAL;
	v_local = VERTEX;
}

void fragment() {
	// warm core gradient: brighter toward the top and faces
	float top = clamp(v_normal.y * 0.5 + 0.5, 0.0, 1.0);
	float side = 0.72 + 0.28 * abs(v_normal.x);
	float band = 0.80 + 0.20 * smoothstep(-0.18, 0.18, v_local.y);
	vec3 col = v_color * (0.50 + 0.42 * top) * side * band;
	vec3 hot = mix(col, vec3(1.0, 0.80, 0.52), 0.28 * smoothstep(-0.05, 0.18, v_local.y));
	ALBEDO = hot * v_flicker * 1.05;
}
