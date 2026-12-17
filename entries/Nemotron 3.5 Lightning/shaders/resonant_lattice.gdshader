shader_type spatial;

uniform float time := 0.0;

void vertex() {
    // Displace vertices based on time for animation
    VERTEX += normal * sin(time * 3.0 + POSITION.x * 2.0) * 0.1;
}

void fragment() {
    // Simple color
    ALBEDO = vec3(0.8, 0.9, 1.0);
}