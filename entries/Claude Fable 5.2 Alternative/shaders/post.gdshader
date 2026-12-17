// MOTE -- lens: light shafts, chromatic fringe, grain, vignette, letterbox.
shader_type canvas_item;

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform float u_time = 0.0;
uniform float fade = 1.0;
uniform float flash = 0.0;
uniform float fringe = 0.0015;
uniform float rays = 0.35;
uniform vec2 light_uv = vec2(0.5);
uniform float letterbox = 0.105;
uniform float grain = 0.045;
uniform float vignette = 0.85;
uniform vec3 flash_col = vec3(1.0, 0.95, 0.88);

float h21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	float r2 = dot(c, c);
	vec2 off = c * fringe * (0.5 + 5.0 * r2);
	vec3 col = vec3(texture(screen, uv + off).r, texture(screen, uv).g, texture(screen, uv - off).b);

	// crepuscular shafts: march towards the light, keep only what is bright
	vec2 dl = light_uv - uv;
	float jitter = h21(FRAGCOORD.xy + u_time * 61.0);
	vec3 acc = vec3(0.0);
	float w = 1.0;
	float ws = 0.0;
	for (int i = 0; i < 20; i++) {
		vec3 s = texture(screen, uv + dl * ((float(i) + jitter) / 20.0) * 0.92).rgb;
		float l = max(s.r, max(s.g, s.b));
		acc += s * smoothstep(0.3, 0.95, l) * w;
		ws += w;
		w *= 0.94;
	}
	col += acc / ws * rays;

	col *= 1.0 - vignette * smoothstep(0.05, 0.75, r2 * 1.9);
	col += flash * flash_col * (1.0 - 0.6 * r2);
	col += (h21(FRAGCOORD.xy * 1.3 + fract(u_time) * 917.0) - 0.5) * grain * (0.4 + 0.6 * (1.0 - min(1.0, dot(col, vec3(0.33)))));
	col *= fade;
	float bar = smoothstep(0.5 - letterbox, 0.5 - letterbox - 0.0015, abs(c.y));
	col *= bar;
	COLOR = vec4(max(col, vec3(0.0)), 1.0);
}
