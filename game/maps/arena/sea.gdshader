shader_type spatial;
// Flat plane to the horizon. Two copies of one 64-pixel wave texture scroll over each other; where
// their crests meet the water glints. Far away it turns into the horizon colour through the fog.
render_mode unshaded, shadows_disabled;

uniform sampler2D waves : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform vec3 deep_color : source_color = vec3(0.05, 0.17, 0.33);
uniform vec3 shallow_color : source_color = vec3(0.10, 0.42, 0.50);
uniform vec3 crest_color : source_color = vec3(0.32, 0.50, 0.62);
uniform vec3 glint_color : source_color = vec3(1.0, 0.76, 0.60);
/// Half size of the island on X and Z, metres: the water is shallow around it.
uniform vec2 island = vec2(68.0, 44.0);
uniform float tile_metres = 17.0;

varying vec2 v_uv;
varying vec2 v_place;

void vertex() {
	v_uv = VERTEX.xz / tile_metres;
	v_place = VERTEX.xz / island;
}

void fragment() {
	float a = texture(waves, v_uv + TIME * vec2(0.012, 0.007)).r;
	float b = texture(waves, v_uv * 0.73 + TIME * vec2(-0.006, 0.013)).r;
	float shore = clamp(1.9 - length(v_place) * 1.1, 0.0, 1.0);
	vec3 water = mix(deep_color, shallow_color, shore);
	water = mix(water, crest_color, (a + b) * 0.13);
	ALBEDO = water + glint_color * (a * b * 0.3);
}
