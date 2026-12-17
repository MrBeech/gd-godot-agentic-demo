shader_type spatial;

uniform float time := 0.0;

void vertex() {
    // Rotate vertices around Y axis for spinning effect
    var cos_t := cos(time * 1.5);
    var sin_t := sin(time * 1.5);
    var mat := matrix3(
        vec3(cos_t, 0, sin_t),
        vec3(0, 1, 0),
        vec3(-sin_t, 0, cos_t)
    );
    VERTEX = mat * VERTEX;
}

void fragment() {
    // Gradient color based on fragment position
    var grad = fragCoord.x / 1280.0;
    ALBEDO = mix(vec3(0.1, 0.2, 0.5), vec3(0.5, 0.7, 1.0), grad);
}