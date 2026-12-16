shader_type sky;

// Procedural night sky for HANAMI // NOCTURNE:
// gradient dome, twinkling star strata, a large stylised moon with maria and
// halo, drifting cloud bands and beat-reactive aurora curtains.

uniform vec3 u_zenith : source_color = vec3(0.018, 0.028, 0.085);
uniform vec3 u_horizon : source_color = vec3(0.07, 0.11, 0.24);
uniform vec3 u_glow : source_color = vec3(0.18, 0.28, 0.48);
uniform vec3 u_moon_color : source_color = vec3(0.95, 0.92, 0.82);
uniform vec3 u_accent : source_color = vec3(0.55, 0.72, 1.0);
uniform vec3 u_moon_dir = vec3(-0.02, 0.36, -0.93);
uniform float u_time = 0.0;
uniform float u_energy = 0.0;
uniform float u_impact = 0.0;
uniform float u_aurora = 0.0;
uniform float u_clouds = 0.55;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float hash31(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.11, 0.23, 0.37));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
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
	for (int i = 0; i < 5; i++) {
		sum += amp * vnoise(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		amp *= 0.5;
	}
	return sum;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float up = dir.y;
	float h = clamp(up, 0.0, 1.0);

	// base dome + horizon glow
	vec3 col = mix(u_horizon, u_zenith, pow(h, 0.55));
	col += u_glow * exp(-abs(up) * 6.5) * (0.62 + 0.25 * u_energy);
	col = mix(col, u_zenith * 0.45, smoothstep(0.0, -0.28, up));

	// stars: two strata with twinkle
	float star_mask = smoothstep(0.02, 0.28, up);
	vec3 sd = dir * 240.0;
	vec3 cell = floor(sd);
	float rnd = hash31(cell);
	float star = step(0.9962, rnd) * smoothstep(0.44, 0.0, length(fract(sd) - 0.5));
	float tw = 0.62 + 0.38 * sin(u_time * (1.4 + rnd * 3.2) + rnd * 40.0);
	col += vec3(0.78, 0.87, 1.0) * star * tw * star_mask * 1.7;

	vec3 sd2 = dir * 410.0;
	vec3 cell2 = floor(sd2);
	float rnd2 = hash31(cell2 + vec3(7.3, 1.1, 4.7));
	float star2 = step(0.9985, rnd2) * smoothstep(0.40, 0.0, length(fract(sd2) - 0.5));
	col += vec3(1.0, 0.94, 0.88) * star2 * star_mask * 1.1;

	// moon + halo
	vec3 md = normalize(u_moon_dir);
	float ang = acos(clamp(dot(dir, md), -1.0, 1.0));
	float radius = 0.086;
	float halo = exp(-max(ang - radius, 0.0) * 16.0) * 0.34 + exp(-ang * 6.5) * 0.06;
	col += u_moon_color * halo * (1.0 + u_impact * 0.5);

	if (ang < radius * 1.15) {
		vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), md));
		vec3 upv = cross(md, right);
		vec2 mp = vec2(dot(dir, right), dot(dir, upv)) / radius;
		float mr2 = dot(mp, mp);
		float disc = smoothstep(1.0, 0.94, sqrt(mr2));
		float maria = fbm(mp * 1.55 + vec2(3.1, 1.7));
		float craters = fbm(mp * 4.4 + vec2(9.0, 2.0));
		float surface = 0.80 + 0.16 * smoothstep(0.36, 0.72, maria) - 0.12 * smoothstep(0.55, 0.82, craters);
		float limb = 0.84 + 0.16 * sqrt(max(0.0, 1.0 - mr2));
		vec3 moon_col = u_moon_color * surface * limb;
		col = mix(col, moon_col * (0.98 + u_impact * 0.45), disc);
	}

	// drifting cloud bands near the horizon
	if (dir.y > -0.02) {
		vec2 cuv = dir.xz / (dir.y + 0.38) * 0.72 + vec2(u_time * 0.010, u_time * 0.004);
		float cl = fbm(cuv * vec2(1.1, 2.3));
		float band = smoothstep(0.012, 0.14, dir.y) * smoothstep(0.56, 0.13, dir.y);
		float density = smoothstep(0.48, 0.84, cl) * band * u_clouds;
		vec3 cloud_col = mix(u_horizon * 1.30, u_glow * 1.15 + u_accent * 0.22, 0.5);
		col = mix(col, cloud_col, density * 0.42);
	}

	// aurora curtains (grow through acts 2 and 3)
	if (u_aurora > 0.001 && dir.y > 0.03) {
		float curtains = 0.0;
		float az = atan(dir.x, -dir.z);
		for (int i = 0; i < 3; i++) {
			float fi = float(i);
			float warp = fbm(vec2(az * 1.15 + u_time * (0.045 + 0.025 * fi) + fi * 3.7, u_time * 0.055 + fi * 1.9));
			float ribbon = sin(az * 5.5 + warp * 6.5 + fi * 1.7 + u_time * (0.22 + 0.09 * fi));
			ribbon = smoothstep(0.50, 1.0, ribbon * 0.5 + 0.5);
			float vertical = smoothstep(0.07, 0.38 + fi * 0.06, dir.y) * smoothstep(0.88, 0.32, dir.y);
			curtains += ribbon * vertical * (0.62 - 0.15 * fi);
		}
		vec3 aurora_col = mix(u_accent, vec3(0.32, 0.92, 0.86), 0.42);
		col += aurora_col * curtains * u_aurora * (0.36 + 0.16 * u_energy);
	}

	COLOR = clamp(col, 0.0, 5.0);
}
