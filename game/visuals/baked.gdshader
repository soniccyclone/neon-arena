shader_type spatial;
// The world: texture x the light baked into the vertex colours, nothing else.
render_mode unshaded, shadows_disabled;

uniform vec4 base_color : source_color = vec4(1.0);
uniform sampler2D base_texture : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;

varying vec3 v_light;

void vertex() {
	// glTF stores linear light; the Compatibility renderer multiplies display colours.
	v_light = pow(COLOR.rgb, vec3(1.0 / 2.2));
}

void fragment() {
	ALBEDO = texture(base_texture, UV).rgb * base_color.rgb * v_light;
}
