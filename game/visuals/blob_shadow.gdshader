shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled, cull_disabled;

uniform sampler2D disc : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform float strength = 0.6;

void vertex() {
	// Up to 8 cm nearer to the camera, so that bumpy ground does not cut into the disc.
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	view.xyz *= 1.0 - min(0.02, 0.08 / length(view.xyz));
	POSITION = PROJECTION_MATRIX * view;
}

void fragment() {
	ALBEDO = vec3(0.03, 0.02, 0.05);
	ALPHA = texture(disc, UV).r * strength;
}
