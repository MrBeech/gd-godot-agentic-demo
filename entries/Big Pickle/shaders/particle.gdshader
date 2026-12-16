shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform vec4 albedo : source_color = vec4(1.0, 0.3, 0.8, 1.0);
uniform float intensity : hint_range(0.0, 4.0) = 1.0;

varying vec4 v_col;

void vertex() {
	v_col = COLOR;
	// Billboard: face camera while preserving scale
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		INV_VIEW_MATRIX[0],
		INV_VIEW_MATRIX[1],
		INV_VIEW_MATRIX[2],
		MODEL_MATRIX[3]
	);
	MODELVIEW_NORMAL_MATRIX = mat3(VIEW_MATRIX);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(
		vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
		vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0)
	);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = dot(p, p);
	float a = smoothstep(1.0, 0.1, d);
	ALBEDO = albedo.rgb * v_col.rgb * intensity;
	ALPHA = a * albedo.a * v_col.a;
}
