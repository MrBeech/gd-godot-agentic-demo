shader_type spatial;
render_mode unshaded, cull_back, fog_disabled;

// Stylised night water: dark reflecting gradient, expanding beat ripples
// around the torii gate and the blossom tree, a shimmering moon path and
// music-driven accent sparkles.

uniform float u_time = 0.0;
uniform float u_energy = 0.0;
uniform float u_kick = 0.0;
uniform float u_pluck = 0.0;
uniform float u_storm = 0.0;
uniform float u_impact = 0.0;
uniform vec3 u_nadir : source_color = vec3(0.012, 0.028, 0.06);
uniform vec3 u_horizon : source_color = vec3(0.08, 0.13, 0.28);
uniform vec3 u_moon_color : source_color = vec3(1.0, 0.92, 0.8);
uniform vec3 u_accent : source_color = vec3(1.0, 0.5, 0.7);
uniform vec3 u_fog : source_color = vec3(0.05, 0.07, 0.15);
uniform vec2 u_gate = vec2(0.0, -16.0);
uniform vec2 u_tree = vec2(-11.0, -8.0);

varying vec3 v_world;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float amp = 0.5;
	float sum = 0.0;
	for (int i = 0; i < 4; i++) {
		sum += amp * vnoise(p);
		p = p * 2.07 + vec2(11.3, 7.1);
		amp *= 0.5;
	}
	return sum;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world.xz;
	vec3 cam = CAMERA_POSITION_WORLD;
	float cam_dist = length(p - cam.xz);

	vec3 col = mix(u_nadir, u_horizon, smoothstep(0.0, 110.0, cam_dist));

	// slow swell bands
	float swell = fbm(p * 0.085 + vec2(u_time * 0.020, -u_time * 0.032));
	col *= 0.78 + 0.44 * swell;

	// concentric beat ripples from gate and tree
	float rg = length(p - u_gate);
	float rt = length(p - u_tree);
	float rip = sin(rg * 1.75 - u_time * 4.2) * exp(-rg * 0.085) * (0.30 + u_kick * 1.35);
	rip += sin(rt * 1.45 - u_time * 3.6) * exp(-rt * 0.070) * (0.28 + u_energy * 0.55 + u_kick * 0.85);
	col += u_accent * max(rip, 0.0) * 0.11;
	col *= 1.0 + rip * 0.13;

	// moon reflection column with lateral wobble
	vec2 moon_p = vec2(0.0, -120.0);
	float md = length(p - moon_p);
	float width = 0.55 + md * 0.012;
	float wob = sin(p.y * 0.70 + u_time * 1.25) * 0.42 + sin(p.y * 1.90 - u_time * 2.05) * 0.18;
	float col_m = exp(-pow((p.x - wob) / width, 2.0));
	float sp1 = vnoise(vec2(p.x * 1.25, p.y * 2.1 + u_time * 0.80));
	float sp2 = vnoise(vec2(p.x * 3.60 + 13.0, p.y * 6.2 - u_time * 1.30));
	float sparkle = smoothstep(0.60, 0.92, sp1 * 0.62 + sp2 * 0.52);
	float moon_glow = col_m * (0.16 + 0.84 * sparkle) * (0.52 + 0.38 * u_energy + 0.5 * u_impact);
	col += u_moon_color * moon_glow * 0.72;

	// accent glints (petals, lanterns)
	float sh2 = smoothstep(0.70, 0.95, vnoise(vec2(p.x * 2.3 - u_time * 0.15, p.y * 1.25 + u_time * 0.4)) * 0.7
		+ vnoise(vec2(p.x * 5.0, p.y * 3.0)) * 0.35);
	col += u_accent * sh2 * (0.06 + 0.22 * u_storm + u_pluck * 0.28);
	col += u_accent * u_kick * 0.07 * smoothstep(0.5, 0.9, sp2);

	// distance haze into the fog colour
	col = mix(col, u_fog, smoothstep(55.0, 225.0, cam_dist) * 0.88);
	ALBEDO = col;
}
