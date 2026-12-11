shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, specular_schlick_ggx;
// The sea. One sheet that really rises with the tide (TideSky moves it); this
// only makes it read as water: slow faceted swell, clear in the shallows, and a
// foam line wherever it meets something — the sand, a rock, a pier post.

uniform vec4 sea : source_color = vec4(0.17, 0.36, 0.42, 1.0);
uniform vec4 foam : source_color = vec4(0.93, 0.89, 0.82, 1.0);
uniform float swell = 0.035;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

varying vec3 world_pos;

float wave(vec2 p, float t) {
	return sin(p.x * 0.55 + t * 0.7) * 0.5 + sin(p.y * 0.4 + p.x * 0.23 + t * 0.55) * 0.5;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += wave(world_pos.xz, TIME) * swell;
}

void fragment() {
	// Flat facets: the normal of the triangle, not of the smooth wave.
	NORMAL = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	behind.xyz /= behind.w;
	float thick = max(VERTEX.z - behind.z, 0.0);     // water between the eye's ray and the bottom
	float lap = 0.055 + 0.025 * sin(TIME * 1.3 + world_pos.x * 0.8 + world_pos.z * 0.6);
	float edge = 1.0 - smoothstep(lap * 0.6, lap, thick);
	float band = smoothstep(0.26, 0.3, thick) * (1.0 - smoothstep(0.3, 0.34, thick))
		* (0.5 + 0.5 * sin(TIME * 0.9 + world_pos.z * 1.7 + world_pos.x * 1.1));
	float f = clamp(edge + band * 0.3, 0.0, 1.0);
	ALBEDO = mix(sea.rgb, foam.rgb, f);
	ROUGHNESS = mix(0.22, 1.0, f);
	SPECULAR = 0.4;
	ALPHA = mix(mix(0.5, 0.93, smoothstep(0.0, 1.6, thick)), 0.95, f);
}
