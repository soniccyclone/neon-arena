shader_type spatial;
// Drawn over an avatar: a team-coloured rim that thickens with distance until the whole figure
// carries the team colour. Depth-tested as usual, so nobody shows through walls.
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;

uniform vec3 color : source_color = vec3(0.1, 0.9, 1.0);
uniform float near_metres = 8.0;
uniform float far_metres = 40.0;
/// Rim opacity up close and overall tint at `far_metres`.
uniform float rim = 0.55;
uniform float far_tint = 0.62;
uniform float brightness = 1.3;

void fragment() {
	float far = smoothstep(near_metres, far_metres, length(VERTEX));
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), mix(3.5, 1.2, far));
	ALBEDO = color * brightness;
	ALPHA = clamp(edge * rim + far * far_tint, 0.0, 0.9);
}
