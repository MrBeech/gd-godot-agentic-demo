shader_type spatial;

uniform float time := 0.0;
uniform vec3 color := vec3(0.1, 0.2, 0.5);

void vertex() {
    // Pass vertex position through
    VERTEX = VERTEX;
}

void fragment() {
    // Simple solid color fragment
    ALBEDO = color;
    EMISSION = color * 0.5;
}