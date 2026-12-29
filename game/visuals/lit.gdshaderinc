// Gouraud lighting shared by everything that moves: one fixed sun plus sky/ground ambient, worked out
// per vertex, and the team colour as part of the same single pass. No Light3D is involved.
// `COLOR` is baked occlusion, if the mesh has it.
// The including shader calls `light_vertex` from `vertex()`.
// Shaders see display (sRGB) colours in the Compatibility renderer, so all sums here are done on those,
// as the consoles did.

uniform vec4 base_color : source_color = vec4(1.0);
uniform sampler2D base_texture : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
/// Strength of the soft per-vertex highlight.
uniform float gloss = 0.0;
uniform vec3 team_color : source_color = vec3(0.0);
/// Share of the surface painted in the team colour (keeps the texture's light and dark).
uniform float team_paint = 0.0;
/// Edge light in the team colour, and how much of the whole figure takes it on at `FAR_METRES`.
uniform float team_rim = 0.0;
uniform float team_far = 0.0;

/// Towards the sun: the same direction as the light baked into the map's vertex colours. The values are in project.godot
/// ([shader_globals]) and are those of the lighthouse arena; a map with another light sets its own while it is open (rooftops.gd).
global uniform vec3 world_to_sun;
global uniform vec3 world_sun;
global uniform vec3 world_sky;
global uniform vec3 world_ground;
const float NEAR_METRES = 8.0;
const float FAR_METRES = 35.0;

varying vec3 v_light;
varying vec4 v_over; // rgb: highlight, a: share of plain team colour

void light_vertex(vec3 normal, vec3 occlusion, vec3 to_eye, float metres, out vec3 light, out vec4 over) {
	float facing = dot(normal, world_to_sun);
	light = mix(world_ground, world_sky, normal.y * 0.5 + 0.5) + world_sun * max(facing, 0.0);
	light *= pow(occlusion, vec3(1.0 / 2.2)); // glTF stores it linear.
	// Painted armour keeps its colour in the shade, or amber would pass for the brown of the crates.
	light = mix(light, vec3(1.0), team_paint * 0.45);
	float shine = max(dot(normal, normalize(to_eye + world_to_sun)), 0.0);
	shine *= shine;
	shine *= shine;
	shine *= shine;
	float far = smoothstep(NEAR_METRES, FAR_METRES, metres);
	float edge = 1.0 - clamp(dot(normal, to_eye), 0.0, 1.0);
	float team = clamp(mix(edge * edge * edge, edge, far) * team_rim + far * team_far, 0.0, 0.9);
	over = vec4(world_sun * (shine * gloss), team);
}

vec3 lit_color(vec2 uv, vec3 light, vec4 over) {
	vec3 albedo = texture(base_texture, uv).rgb * base_color.rgb;
	float value = max(albedo.r, max(albedo.g, albedo.b));
	albedo = mix(albedo, team_color * (0.6 + value), team_paint);
	return mix(albedo * light + over.rgb, team_color, over.a);
}
