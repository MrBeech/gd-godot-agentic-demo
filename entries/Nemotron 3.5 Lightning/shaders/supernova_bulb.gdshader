shader_type spatial;

uniform float time := 0.0;

void vertex() {
    // Pulse scale effect
    var pulse := sin(time * 4.0) * 0.1 + 1.0;
    VERTEX *= vec3(pulse, pulse, pulse);
}

void fragment() {
    // Colorful pulse
    var color := vec3(1.0, 0.5, 0.2) * (sin(time * 3.0) * 0.5 + 0.5);
    ALBEDO = color;
    EMISSION = color * 0.8;
}