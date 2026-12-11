shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled;
// Sea mist, as a few drifting sheets stacked over the water.
//
// The camera is orthographic and looks down, so fog that thickens "with
// distance" would thicken up the screen and mean nothing. This fog lies ON the
// island instead: it has a top the tower stands out of, it moves with the wind,
// it thins around a keeper (you can see where you are standing and not much
// further), and it is lit by whatever real light is inside it — which is how a
// lantern gets its halo and the lamp its beam, with no light added for show.

uniform float density = 0.0;
uniform vec3 tint : source_color = vec3(0.8, 0.84, 0.88);
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec2 drift = vec2(0.012, 0.004);
uniform float clock = 0.0;
uniform float seed = 0.0;
// Where the keepers stand, and how far their own patch of clearer air reaches.
uniform vec3 keeper_a = vec3(-999.0);
uniform vec3 keeper_b = vec3(-999.0);
uniform float clear_near = 2.5;
uniform float clear_far = 10.0;
uniform float clear_floor = 0.22;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float away(vec3 k) {
	// The camera pitches down 45 degrees looking north (-z), so the ground seen
	// THROUGH this point of the sheet lies that much further north of it.
	vec2 seen = vec2(world_pos.x, world_pos.z - (world_pos.y - k.y));
	return distance(seen, k.xz);
}

void fragment() {
	float a = texture(noise, world_pos.xz * 0.017 + drift * clock + seed).r;
	float b = texture(noise, world_pos.xz * 0.046 - drift.yx * clock * 1.9 + seed * 3.1).r;
	float body = smoothstep(0.3, 0.72, a * 0.62 + b * 0.38);

	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	float gap = VERTEX.z - v.z / v.w;
	float soft = smoothstep(0.0, 1.4, gap);

	float near = min(away(keeper_a), away(keeper_b));
	float hole = mix(clear_floor, 1.0, smoothstep(clear_near, clear_far, near));

	ALBEDO = tint;
	ROUGHNESS = 1.0;
	ALPHA = clamp(density * (0.12 + body * 0.88) * soft * hole, 0.0, 0.92);
}

void light() {
	// Fog scatters every way at once: it does not care which way it faces.
	DIFFUSE_LIGHT += ATTENUATION * LIGHT_COLOR * 0.3;
}
