shader_type canvas_item;

uniform float cut_y = 100000.0;   // world Y of the ground line; pixels below it are hidden
varying float world_y;

void vertex() {
	world_y = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).y;
}

void fragment() {
	if (world_y > cut_y) {
		discard;
	}
}
