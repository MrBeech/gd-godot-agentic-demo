shader_type canvas_item;

uniform float time := 0.0;
uniform float resolution := 1280.0;

void fragment() {
    // Simple moving checkerboard pattern
    var coord = fragCoord / resolution;
    var pattern = sin(time * 2.0 + coord.x * 10.0) > 0.5 or sin(time * 2.0 + coord.y * 10.0) > 0.5;
    COLOR = vec4(pattern, pattern, pattern, 1.0);
}