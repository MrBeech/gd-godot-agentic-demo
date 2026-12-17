shader_type sky;
// TESSERACT TIDE -- procedural star/nebula/dawn sky (see common.gdshaderinc).
#include "common.gdshaderinc"

void sky() {
	COLOR = sky_color(EYEDIR);
}
