// SPIKE — an ink line on everything: edges found from depth and normals.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, blend_mix;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest;
uniform vec3 ink : source_color = vec3(0.12, 0.10, 0.16);
uniform float width = 1.3;
uniform float depth_step = 0.35;   // metres along the view ray that count as an edge
uniform float normal_step = 0.55;
void vertex() { POSITION = vec4(VERTEX.xy, 1.0, 1.0); }
float view_z(vec2 uv, mat4 inv) {
	float d = texture(depth_tex, uv).r;
	vec4 v = inv * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -v.z / v.w;
}
void fragment() {
	vec2 px = width / VIEWPORT_SIZE;
	float z0 = view_z(SCREEN_UV, INV_PROJECTION_MATRIX);
	vec3 n0 = texture(normal_tex, SCREEN_UV).rgb * 2.0 - 1.0;
	float dz = 0.0; float dn = 0.0;
	vec2 o[4] = vec2[](vec2(px.x, 0.0), vec2(-px.x, 0.0), vec2(0.0, px.y), vec2(0.0, -px.y));
	for (int i = 0; i < 4; i++) {
		dz = max(dz, abs(view_z(SCREEN_UV + o[i], INV_PROJECTION_MATRIX) - z0));
		dn = max(dn, 1.0 - dot(n0, texture(normal_tex, SCREEN_UV + o[i]).rgb * 2.0 - 1.0));
	}
	float edge = max(smoothstep(depth_step, depth_step * 1.6, dz), smoothstep(normal_step, normal_step * 1.5, dn));
	ALBEDO = ink;
	ALPHA = edge * 0.9;
}
