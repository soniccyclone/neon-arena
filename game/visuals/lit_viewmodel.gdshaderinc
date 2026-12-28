// The first-person viewmodel shader, shared by `lit_viewmodel.gdshader` and `lit_viewmodel_sights.gdshader`.
#include "lit.gdshaderinc"

uniform float fov = 54.0;
uniform float depth_scale = 0.1;

#ifdef SIGHTS
/// 0 = at the hip, 1 = in the iron sights.
uniform float aim = 0.0;
/// Glow parts are plain unlit neon.
uniform bool neon = false;
uniform vec3 neon_color : source_color = vec3(1.0);
/// Mesh space to view space with the weapon in the sights: the eye at the origin, looking along -Z.
uniform mat4 to_sights;
/// WeaponDef.sight_opening, sight_post (in that space) and sight_bead. `test_aim.gd` repeats this cut.
uniform vec2 opening;
uniform vec3 post_min;
uniform vec3 post_max;
uniform float bead;

varying vec3 v_at;
#endif

void vertex() {
#ifdef SIGHTS
	v_at = (to_sights * vec4(VERTEX, 1.0)).xyz;
#endif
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
	vec3 color = lit_color(UV, v_light, v_over);
#ifdef SIGHTS
	vec2 open = opening * aim * -v_at.z;
	bool post = all(greaterThan(v_at, post_min)) && all(lessThan(v_at, post_max + vec3(0.0, 0.0005, 0.0)));
	if (abs(v_at.x) < open.x && v_at.y > -open.y && !post) {
		discard;
	}
	color = neon ? neon_color : color;
	color = mix(color, neon_color, post && v_at.y > post_max.y - bead ? aim : 0.0);
	// The inside of the hull, seen through the cut.
	color *= FRONT_FACING ? 1.0 : 0.3;
#endif
	ALBEDO = color;
}
