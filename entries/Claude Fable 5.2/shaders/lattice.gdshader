shader_type spatial;
// TESSERACT TIDE, Act I -- raymarched gyroid lattice tunnel.
// Rendered on a clip-space quad; rays are reconstructed from the real scene
// camera so the GDScript director (and the free-cam) fly through the SDF.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "common.gdshaderinc"

uniform float u_kick_age = 10.0;
uniform float u_low = 0.0;
uniform float u_high = 0.0;
uniform float u_snare = 0.0;
uniform float u_progress = 0.0; // 0..1 through the act
uniform float u_twist = 0.0;

vec2 tpath(float z) {
	return vec2(sin(z * 0.21) * 1.6 + sin(z * 0.083) * 1.1, cos(z * 0.17) * 1.2);
}

float gyr(vec3 p) {
	return dot(sin(p), cos(p.yzx));
}

// x: distance, y: vein field
vec2 map(vec3 p) {
	vec3 q = p;
	q.xy -= tpath(p.z);
	float tun = length(q.xy) - (0.95 + 0.25 * sin(p.z * 0.37));
	q.xy = rot2(p.z * 0.09 + u_twist) * q.xy;
	float s1 = 1.85;
	float g1 = gyr(q * s1) / s1;
	float s2 = mix(3.6, 5.4, u_progress);
	float g2 = gyr(q.zxy * s2 + vec3(0.0, u_time * 0.35, 0.0)) / s2;
	float th = 0.075 + 0.035 * u_low + 0.03 * sin(p.z * 0.6 + u_time) * u_progress;
	float d = abs(g1) - th;
	d += g2 * 0.22;
	d = max(d, -tun);
	return vec2(d * 0.62, g2);
}

float wave_pre(float pz, float roz) {
	float zc = roz + u_kick_age * 42.0;
	return exp(-abs(pz - zc) * 0.4) * exp(-u_kick_age * 2.2);
}

vec3 calc_normal(vec3 p, float e) {
	vec2 k = vec2(1.0, -1.0);
	return normalize(
		k.xyy * map(p + k.xyy * e).x +
		k.yyx * map(p + k.yyx * e).x +
		k.yxy * map(p + k.yxy * e).x +
		k.xxx * map(p + k.xxx * e).x);
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 1.0, 1.0);
	vec3 rd = normalize((INV_VIEW_MATRIX * vec4(normalize(vp.xyz / vp.w), 0.0)).xyz);
	vec3 ro = CAMERA_POSITION_WORLD;

	float t = 0.02;
	float glow = 0.0;
	vec2 m = vec2(1.0, 0.0);
	bool hit = false;
	for (int i = 0; i < 96; i++) {
		vec3 p = ro + rd * t;
		m = map(p);
		if (m.x < 0.0012 * t + 0.0004) {
			hit = true;
			break;
		}
		glow += exp(-m.x * 16.0) * 0.0018;
		t += m.x;
		if (t > 46.0) {
			break;
		}
	}

	// light at the end of the tunnel
	vec3 ahead = normalize(vec3(tpath(ro.z + 14.0), ro.z + 14.0) - ro);
	float core = pow(max(dot(rd, ahead), 0.0), 48.0) + 0.12 * pow(max(dot(rd, ahead), 0.0), 8.0);
	vec3 hot = palette(u_hue + 0.02);
	vec3 cool = palette(u_hue + 0.62);
	vec3 fogc = vec3(0.004, 0.007, 0.02) + cool * 0.025 + hot * core * (0.12 + 0.35 * u_low + 1.1 * u_progress * u_progress * u_progress);

	vec3 col = fogc;
	if (hit) {
		vec3 p = ro + rd * t;
		vec3 n = calc_normal(p, 0.0015 * max(t, 1.0));
		float ao = clamp(map(p + n * 0.18).x / 0.11, 0.0, 1.0);
		ao *= clamp(0.4 + map(p + n * 0.5).x / 0.3, 0.0, 1.0);
		vec3 l = normalize(ro - p);
		float diff = max(dot(n, l), 0.0);
		float spec = pow(max(dot(reflect(rd, n), l), 0.0), 40.0);
		float att = 1.0 / (1.0 + t * t * 0.06);
		vec3 base = mix(vec3(0.004, 0.008, 0.022), vec3(0.024, 0.008, 0.032), 0.5 + 0.5 * sin(p.z * 0.31 + p.x));
		col = base * (diff * att * 1.6 + 0.05) * ao + mix(cool, vec3(1.0), 0.3) * spec * att * 0.9;

		// energy veins + kick shock-wave racing down the tunnel
		float vein = smoothstep(0.03, 0.0, abs(m.y));
		float wave = wave_pre(p.z, ro.z);
		vec3 vc = pow(palette(p.z * 0.035 + u_hue + 0.05), vec3(1.7));
		col += vc * vein * (0.45 + 2.6 * wave + 0.7 * u_high) * (0.3 + 0.7 * ao) * (0.25 + 0.75 * att);
		col += vc * wave * 0.06 * ao;
		// fine circuit traces between the main veins
		vec3 qq = p;
		qq.xy -= tpath(p.z);
		float tr = abs(gyr(qq.yzx * 11.0 + vec3(u_time * 0.2)));
		col += pow(cool, vec3(1.5)) * smoothstep(0.10, 0.0, tr) * (0.10 + 0.5 * u_high + 1.2 * wave) * ao * att * 3.0;
		col += cool * pow(1.0 - max(dot(n, -rd), 0.0), 3.0) * 0.22 * ao;
		col += hot * u_snare * 0.25 * ao * att;
	}
	col = mix(col, fogc, 1.0 - exp(-t * 0.075));
	col += mix(cool, hot, 0.3) * glow * (0.4 + 0.8 * u_low);
	ALBEDO = max(col, vec3(0.0));
}
