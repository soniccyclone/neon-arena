shader_type spatial;
// Flat plane to the horizon; waves are only in the normal and colour, so it cannot z-fight.

uniform vec3 deep_color : source_color = vec3(0.015, 0.09, 0.16);
uniform vec3 shallow_color : source_color = vec3(0.04, 0.22, 0.28);
uniform float wave_strength = 0.16;
uniform float wave_speed = 1.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 wave(vec2 p, vec2 dir, float freq, float speed) {
	return dir * cos(dot(p, dir) * freq + TIME * speed * wave_speed);
}

void fragment() {
	vec2 p = world_pos.xz;
	vec2 slope = wave(p, normalize(vec2(1.0, 0.3)), 0.55, 1.3)
			+ wave(p, normalize(vec2(-0.4, 1.0)), 0.9, 1.7) * 0.6
			+ wave(p, normalize(vec2(0.7, -0.8)), 2.1, 2.6) * 0.3;
	// Calm the ripples far away so they do not shimmer.
	float fade = 1.0 / (1.0 + length(VERTEX) * 0.05);
	slope *= wave_strength * fade;
	vec3 normal = normalize(vec3(-slope.x, 1.0, -slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
	ALBEDO = mix(deep_color, shallow_color, clamp(slope.x * 2.0 + 0.4, 0.0, 1.0));
	ROUGHNESS = 0.18;
	SPECULAR = 0.5;
}
