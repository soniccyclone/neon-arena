shader_type spatial;
// Painted dusk sky: the gradient is in the vertex colours, one cloud texture drifts over it.
// Always centred on the camera, inside its far plane.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform sampler2D clouds : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform vec3 cloud_color : source_color = vec3(1.0, 0.72, 0.58);
uniform float drift = 0.0012;

void vertex() {
	VERTEX = mat3(VIEW_MATRIX) * VERTEX;
	UV.x += TIME * drift;
}

void fragment() {
	// COLOR.a says how much cloud this height gets.
	ALBEDO = mix(COLOR.rgb, cloud_color, texture(clouds, UV).r * COLOR.a);
}
