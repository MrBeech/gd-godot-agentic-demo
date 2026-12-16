shader_type spatial;
render_mode unshaded, blend_add, cull_disabled;
// Dashed energy ring (TorusMesh UV.x runs around the ring): bright dashes
// race around the tube, gaps stay black (= invisible under additive blend).

uniform float u_time = 0.0;
uniform float dash_speed = 1.0;
uniform float intensity = 1.0;
uniform vec3 tint = vec3(1.0, 0.45, 0.1);

void fragment() {
	float seg = fract(UV.x * 36.0 - u_time * dash_speed);
	float dash = smoothstep(0.0, 0.12, seg) * smoothstep(0.72, 0.5, seg);
	float breathe = 0.8 + 0.2 * sin(u_time * 2.0 + UV.x * 40.0);
	ALBEDO = tint * dash * intensity * breathe;
	ALPHA = dash;
}
