shader_type spatial;
// A flash of lightning (`LightningBolt`): a ribbon through `points` that always faces the camera, team colour with a white core.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

/// Model space. Must be as many as LightningBolt.POINTS.
uniform vec3 points[29];
uniform vec3 color : source_color = vec3(1.0);
uniform float strength = 1.0;
/// Half width in metres, and its limits as shares of the distance: no wedge in front of the eye, no thread far away.
uniform float width = 0.05;
uniform float thickest = 0.012;
uniform float thinnest = 0.0032;
/// Above 0: drawn with the field of view and the depth of a first-person weapon, as in lit_viewmodel.gdshaderinc.
uniform float weapon_fov = 0.0;
uniform float depth_scale = 0.1;

vec3 in_view(int i, mat4 to_view) {
	return (to_view * vec4(points[clamp(i, 0, 28)], 1.0)).xyz;
}

// VERTEX.x = number of the point, VERTEX.y = side, -1 or 1.
void vertex() {
	int i = int(VERTEX.x + 0.5);
	vec3 at = in_view(i, MODELVIEW_MATRIX);
	vec3 along = in_view(i + 1, MODELVIEW_MATRIX) - in_view(i - 1, MODELVIEW_MATRIX);
	vec3 side = cross(along, at);
	float size = length(side);
	side = size > 0.00001 ? side / size : vec3(1.0, 0.0, 0.0);
	float metres = max(0.05, -at.z);
	float wide = clamp(width, metres * thinnest, metres * thickest);
	at += side * VERTEX.y * wide;
	if (weapon_fov > 0.0) {
		Z_CLIP_SCALE = depth_scale;
		float aspect = PROJECTION_MATRIX[1][1] / PROJECTION_MATRIX[0][0];
		float f = sign(PROJECTION_MATRIX[1][1]) / tan(weapon_fov * PI / 360.0);
		PROJECTION_MATRIX[0][0] = f / aspect;
		PROJECTION_MATRIX[1][1] = f;
	}
	POSITION = PROJECTION_MATRIX * vec4(at, 1.0);
}

void fragment() {
	float off = abs(UV.x * 2.0 - 1.0);
	float glow = (1.0 - off) * (1.0 - off);
	float core = smoothstep(0.34, 0.16, off);
	float cover = min(1.0, max(core, glow) * strength);
	// Premultiplied: it adds light and still covers some of what is behind it, so that it keeps its colour on bright ground.
	ALBEDO = mix(color * 1.15, vec3(1.0), core) * cover;
	ALPHA = cover * 0.75;
}
