shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 albedo : source_color = vec4(0.35, 0.72, 0.95, 1.0);
uniform vec4 emission_color : source_color = vec4(0.2, 0.85, 1.0, 1.0);
uniform float emission_strength : hint_range(0.0, 8.0) = 1.4;
uniform float roughness : hint_range(0.0, 1.0) = 0.07;
uniform float metallic : hint_range(0.0, 1.0) = 0.25;
uniform float fresnel_power : hint_range(0.5, 8.0) = 3.5;
uniform float pulse_speed : hint_range(0.0, 10.0) = 1.5;
uniform float pulse_amount : hint_range(0.0, 1.0) = 0.35;

void fragment() {
	ALBEDO = albedo.rgb;
	METALLIC = metallic;
	ROUGHNESS = roughness;

	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), fresnel_power);
	float pulse = 0.5 + 0.5 * sin(TIME * pulse_speed + VERTEX.y * 2.0);
	float glow = emission_strength * (0.5 + pulse_amount * pulse) * (0.35 + fresnel);

	EMISSION = emission_color.rgb * glow;
}
