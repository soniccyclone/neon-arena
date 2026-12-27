shader_type spatial;
// Characters, held weapons, and map surfaces that have no baked light.
render_mode unshaded, shadows_disabled;

#include "lit.gdshaderinc"

void vertex() {
	vec3 to_eye = CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float metres = length(to_eye);
	vec3 light;
	vec4 over;
	light_vertex(normalize(MODEL_NORMAL_MATRIX * NORMAL), COLOR.rgb, to_eye / metres, metres, light, over);
	v_light = light;
	v_over = over;
}

void fragment() {
	ALBEDO = lit_color(UV, v_light, v_over);
}
