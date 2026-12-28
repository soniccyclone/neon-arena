shader_type spatial;
// The ring of a shockwave: additive, unlit. Flat on the ground a band behind the front with a thin afterglow inside it, and
// upright the low wall at the front, brightest at the ground.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(1.0);
uniform float strength = 1.0;
/// How far out the front is, 0..1 of the radius.
uniform float front = 1.0;
uniform bool upright = false;

void fragment() {
	float glow;
	if (upright) {
		float up = clamp(UV.y * 2.0, 0.0, 1.0); // The side of a cylinder has the upper half of the texture, 0 at the top.
		glow = up * up * 0.55;
	} else {
		float at = length(UV * 2.0 - 1.0);
		float behind = (front - at) / 0.3;
		glow = at > front ? 0.0 : pow(clamp(1.0 - behind, 0.0, 1.0), 2.0) * 0.9 + 0.1 * at;
		glow *= smoothstep(front, front - 0.015, at);
	}
	ALBEDO = color;
	ALPHA = clamp(glow * strength, 0.0, 1.0);
}
