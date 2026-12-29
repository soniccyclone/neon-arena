shader_type spatial;
// First-person arms and weapons: `lit.gdshader` with their own field of view, squeezed towards the
// camera so that they never poke into walls.
render_mode unshaded, shadows_disabled, fog_disabled;

#include "lit.gdshaderinc"

uniform float fov = 54.0;
uniform float depth_scale = 0.1;

void vertex() {
	vec3 to_eye = CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 light;
	vec4 over;
	light_vertex(normalize(MODEL_NORMAL_MATRIX * NORMAL), COLOR.rgb, normalize(to_eye), 0.0, light, over);
	v_light = light;
	v_over = over;
	Z_CLIP_SCALE = depth_scale;
	float aspect = PROJECTION_MATRIX[1][1] / PROJECTION_MATRIX[0][0];
	float f = sign(PROJECTION_MATRIX[1][1]) / tan(fov * PI / 360.0);
	PROJECTION_MATRIX[0][0] = f / aspect;
	PROJECTION_MATRIX[1][1] = f;
}

void fragment() {
	ALBEDO = lit_color(UV, v_light, v_over);
}
