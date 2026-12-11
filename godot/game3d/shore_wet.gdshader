shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx, shadows_disabled;
// The wet line. Sand the swash has just left is darker and it shines; that
// dark, glossy margin is most of how an eye knows where the sea has been.
//
// One sheet floating just above the highest the swash reaches. For each pixel
// it looks at what is really there underneath (from the depth the solid world
// already drew), asks how far above still water that is, and lays a dark gloss
// over anything within reach. Presentation only.
//
// shadows_disabled is load-bearing: receiving the sun's shadow on this sheet
// hung the GPU (3 runs of 3) until it was turned off.

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform float water_y = 0.0;
uniform float reach = 0.3;
uniform float strength = 0.42;

void fragment() {
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	vec3 world = (INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.0)).xyz;
	float above = world.y - water_y;
	float ragged = texture(noise, world.xz * 0.09).r * 0.45 + 0.75;
	float wet = (1.0 - smoothstep(reach * 0.3 * ragged, reach * ragged, above)) * step(-0.05, above);
	vec2 bump = texture(noise, world.xz * 0.6).rg - 0.5;
	NORMAL = normalize((VIEW_MATRIX * vec4(bump.x * 0.04, 1.0, bump.y * 0.04, 0.0)).xyz);
	ALBEDO = vec3(0.03, 0.03, 0.05);
	ROUGHNESS = 0.3;
	SPECULAR = 0.6;
	ALPHA = wet * strength;
}
