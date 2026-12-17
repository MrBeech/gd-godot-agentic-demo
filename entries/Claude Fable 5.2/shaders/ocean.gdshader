shader_type spatial;
// TESSERACT TIDE, Act III -- Gerstner ocean. Fully procedural shading: fresnel
// reflection of the shared analytic sky, sun glint, a ray-traced reflection of
// the swarm portal ring and kick-synchronised ripples of light.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "common.gdshaderinc"

uniform float u_kick_age = 10.0;
uniform float u_low = 0.0;
uniform float u_amp = 0.6;
uniform vec3 u_portal = vec3(0.0, 7.5, -22.0);
uniform float u_portal_radius = 6.0;
uniform float u_portal_glow = 1.0;
uniform vec3 u_portal_col : source_color = vec3(0.4, 0.8, 1.0);

varying vec3 v_wpos;
varying vec3 v_normal;
varying float v_height;

vec3 gerstner(vec4 w, vec3 p, float t, inout vec3 tangent, inout vec3 binormal) {
	float k = TAU / w.w;
	float c = sqrt(9.8 / k);
	vec2 d = normalize(w.xy);
	float f = k * (dot(d, p.xz) - c * t);
	float st = w.z * u_amp;
	float a = st / k;
	tangent += vec3(-d.x * d.x * st * sin(f), d.x * st * cos(f), -d.x * d.y * st * sin(f));
	binormal += vec3(-d.x * d.y * st * sin(f), d.y * st * cos(f), -d.y * d.y * st * sin(f));
	return vec3(d.x * a * cos(f), a * sin(f), d.y * a * cos(f));
}

void vertex() {
	vec3 p = VERTEX;
	vec3 tg = vec3(1.0, 0.0, 0.0);
	vec3 bn = vec3(0.0, 0.0, 1.0);
	float t = u_time;
	vec3 o = vec3(0.0);
	o += gerstner(vec4(1.0, 0.3, 0.22, 38.0), p, t, tg, bn);
	o += gerstner(vec4(0.6, 1.0, 0.18, 23.0), p, t, tg, bn);
	o += gerstner(vec4(-0.4, 0.9, 0.15, 13.0), p, t, tg, bn);
	o += gerstner(vec4(0.9, -0.5, 0.12, 8.5), p, t, tg, bn);
	o += gerstner(vec4(0.2, 1.0, 0.10, 5.3), p, t, tg, bn);
	p += o;
	VERTEX = p;
	v_wpos = p;
	v_height = o.y;
	v_normal = normalize(cross(bn, tg));
}

void fragment() {
	vec3 cam = CAMERA_POSITION_WORLD;
	float dist = length(cam - v_wpos);
	vec3 V = (cam - v_wpos) / dist;

	// analytic micro-ripples
	vec2 uv = v_wpos.xz;
	vec2 dn = vec2(0.0);
	dn += vec2(0.8, 0.6) * cos(dot(uv, vec2(0.8, 0.6)) * 2.1 + u_time * 2.3);
	dn += vec2(-0.5, 0.86) * cos(dot(uv, vec2(-0.5, 0.86)) * 3.7 - u_time * 3.1) * 0.7;
	dn += vec2(0.95, -0.3) * cos(dot(uv, vec2(0.95, -0.3)) * 6.3 + u_time * 4.4) * 0.45;
	dn += vec2(0.1, 1.0) * cos(dot(uv, vec2(0.1, 1.0)) * 11.0 - u_time * 5.9) * 0.3;
	float detail = 0.17 / (1.0 + dist * 0.006);
	vec3 N = normalize(v_normal + vec3(dn.x, 0.0, dn.y) * detail);
	if (dot(N, V) < 0.0) {
		N = reflect(N, V);
	}

	vec3 R = reflect(-V, N);
	R.y = abs(R.y) + 0.015;
	R = normalize(R);
	vec3 refl = min(sky_color(R), vec3(5.0));
	float fres = 0.03 + 0.97 * pow(1.0 - clamp(dot(N, V), 0.0, 1.0), 5.0);

	vec3 deep = mix(vec3(0.0, 0.010, 0.026), vec3(0.004, 0.045, 0.075), u_day);
	vec3 col = mix(deep, refl, fres);

	// sub-surface glow on the crests
	float crest = clamp(v_height * 0.6 + 0.35, 0.0, 1.0);
	col += vec3(0.0, 0.22, 0.26) * crest * crest * (0.05 + 0.25 * u_day);

	// reflection of the portal: closest approach of the reflected ray to the ring
	vec3 pc = u_portal - v_wpos;
	float tr = max(dot(pc, R), 0.0);
	vec3 hitp = v_wpos + R * tr;
	float dr = abs(length(hitp.xy - u_portal.xy) - u_portal_radius) + abs(hitp.z - u_portal.z) * 0.3;
	float ring = exp(-dr * dr * 0.45) + 0.25 * exp(-dr * 0.5);
	col += u_portal_col * ring * u_portal_glow * (0.35 + 0.65 * fres) * 1.6;

	// kick ripple spreading out from below the portal
	float rr = length(v_wpos.xz - u_portal.xz);
	float rip = exp(-abs(rr - u_kick_age * 48.0) * 0.30) * exp(-u_kick_age * 2.4);
	col += u_portal_col * rip * (0.25 + 0.5 * u_low);

	// aerial perspective into the horizon colour
	vec3 hz = sky_base(normalize(vec3(-V.x, 0.01, -V.z)));
	col = mix(col, hz, 1.0 - exp(-dist * 0.0026));
	ALBEDO = max(col, vec3(0.0));
}
