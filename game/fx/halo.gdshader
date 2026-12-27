shader_type spatial;
// Camera-facing additive glow around a lamp: what bloom would have done, for one quad.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(1.0);
uniform float strength = 0.7;
/// Drawn this much nearer to the camera, so that the lamp does not hide its own glow.
uniform float pull_metres = 1.5;

void vertex() {
	vec3 centre = (VIEW_MATRIX * MODEL_MATRIX[3]).xyz;
	vec3 at = centre * (1.0 - min(0.5, pull_metres / length(centre)));
	POSITION = PROJECTION_MATRIX * vec4(at + vec3(VERTEX.xy, 0.0), 1.0);
}

void fragment() {
	float glow = max(0.0, 1.0 - length(UV * 2.0 - 1.0));
	ALBEDO = color;
	ALPHA = min(1.0, (glow * glow * 0.6 + pow(glow, 6.0)) * strength);
}
