shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

// GPU-animated sakura petals rendered from a MultiMesh of quads.
// Every petal position is a pure function of u_time, so seeking, act jumps
// and headless verification are exact: a slow swirl around the tree crown,
// wind-driven flutter, a storm surge in act 3 and a gentle settling drift in
// act 4. Silhouette, notch and vein shading are computed analytically.

uniform float u_time = 0.0;
uniform float u_energy = 0.0;
uniform float u_kick = 0.0;
uniform float u_storm = 0.0;
uniform float u_calm = 0.0;
uniform float u_visible = 1.0;
uniform float u_scale = 1.0;
uniform float u_glow = 0.6;
uniform vec3 u_tree_center = vec3(-11.0, 9.6, -8.0);
uniform vec3 u_wind = vec3(0.85, 0.0, 0.45);

varying vec3 v_tint;
varying vec2 v_uv;
varying float v_vis;
varying float v_phase;

void vertex() {
	vec3 anchor = MODEL_MATRIX[3].xyz;
	vec4 cd = INSTANCE_CUSTOM; // x = phase, y = speed, z = spin, w = rank
	float phase = cd.x;
	float speed = cd.y;
	float spin = cd.z;
	float rank = cd.w;
	float base_size = length(MODEL_MATRIX[0].xyz);

	float vis = clamp((u_visible - rank) / 0.06, 0.0, 1.0);
	float world_size = base_size * u_scale * vis;

	// slow swirl around the blossom tree crown
	vec3 rel = anchor - u_tree_center;
	float ang = phase * 6.2831853 + u_time * speed * (0.20 + u_storm * 0.85 - u_calm * 0.08);
	float ang2 = ang * 0.42;
	float ca = cos(ang2);
	float sa = sin(ang2);
	float radius_mul = 1.0 + u_storm * 0.34 * sin(phase * 11.0 + u_time * 0.8);
	vec3 pos = u_tree_center
		+ vec3(rel.x * ca - rel.z * sa, rel.y, rel.x * sa + rel.z * ca) * radius_mul;

	// flutter
	float t = u_time * (0.75 + speed * 1.55);
	float flutter_amp = 0.16 + 0.36 * u_storm + 0.10 * u_kick;
	pos += vec3(
		sin(t + phase * 17.0),
		sin(t * 1.3 + phase * 9.0) * 0.65,
		cos(t * 0.9 + phase * 23.0)) * flutter_amp;

	// storm wind surge and requiem settling drift
	pos += u_wind * (u_storm * 1.9 - u_calm * 0.9) * (0.4 + 0.6 * sin(phase * 31.0));
	pos.y -= u_calm * (0.6 + 1.5 * fract(phase * 13.7)) * 2.6 * (0.4 + 0.6 * u_calm);
	pos.y += 0.28 * sin(phase * 9.0 + u_time * 0.45);

	// camera-facing billboard with in-plane spin
	vec3 cam_right = INV_VIEW_MATRIX[0].xyz;
	vec3 cam_up = INV_VIEW_MATRIX[1].xyz;
	vec3 cam_fwd = INV_VIEW_MATRIX[2].xyz;
	// keep petals near the lens small and fade them out before they can cover the frame
	float cam_dist = length(pos - INV_VIEW_MATRIX[3].xyz);
	world_size = min(world_size, cam_dist * 0.036);
	float near_fade = smoothstep(1.6, 4.8, cam_dist);
	float rotor = phase * 6.2831853 + u_time * spin * (0.45 + u_storm * 1.7) * (0.6 + speed);
	float cr = cos(rotor);
	float sr = sin(rotor);
	vec3 rx = cam_right * cr + cam_up * sr;
	vec3 ry = -cam_right * sr + cam_up * cr;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(rx * world_size, 0.0),
		vec4(ry * world_size, 0.0),
		vec4(cam_fwd * world_size, 0.0),
		vec4(pos, 1.0));
	NORMAL = normalize((VIEW_MATRIX * vec4(cam_fwd, 0.0)).xyz);
	TANGENT = normalize((VIEW_MATRIX * vec4(rx, 0.0)).xyz);
	BINORMAL = normalize((VIEW_MATRIX * vec4(ry, 0.0)).xyz);

	v_tint = COLOR.rgb;
	v_uv = UV;
	v_vis = vis * near_fade;
	v_phase = phase;
}

void fragment() {
	vec2 p = v_uv * 2.0 - 1.0;
	// teardrop body with a V notch at the petal tip
	vec2 q = vec2(p.x * 1.06, (p.y + 0.04) * 0.94);
	float body = 1.0 - smoothstep(0.78, 0.97, length(q));
	float notch_w = clamp(-p.y - 0.30, 0.0, 1.0) * 1.12;
	float notch = 0.0;
	if (p.y < -0.30) {
		notch = 1.0 - smoothstep(notch_w * 0.62, notch_w, abs(p.x));
	}
	float alpha = body * (1.0 - notch) * v_vis;
	if (alpha < 0.42) {
		discard;
	}

	// two-tone shading: deeper rose at the stem (bottom), pale rim
	float grad = smoothstep(0.95, -0.95, p.y);
	vec3 col = mix(v_tint * 0.60, v_tint * 1.02, grad);
	float crease = exp(-pow(p.x * 3.6, 2.0)) * 0.08;
	col += v_tint * crease;
	float rim = smoothstep(0.55, 0.98, length(q));
	col = mix(col, vec3(1.0, 0.94, 0.97), rim * 0.20);

	// gentle HDR boost lets only the sunlit rims feed bloom
	float boost = 0.52 + u_glow * (0.36 + 0.16 * u_energy + 0.10 * u_kick + 0.08 * u_storm);
	ALBEDO = col * boost;
}
