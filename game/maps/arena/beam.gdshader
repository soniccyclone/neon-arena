shader_type spatial;
// A cone of light: fades along its length (UV.y) and towards its outline, both per vertex.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.85, 0.55);
uniform float strength = 0.2;

varying float v_fade;

void vertex() {
	vec3 to_eye = normalize(-(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	float facing = abs(dot(normalize(MODELVIEW_NORMAL_MATRIX * NORMAL), to_eye));
	float along = 1.0 - UV.y * 2.0;
	v_fade = facing * facing * clamp(along, 0.0, 1.0);
}

void fragment() {
	ALBEDO = color;
	ALPHA = v_fade * strength;
}
