shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// The lamp's beam, where the air has something in it to light.
//
// Clear air shows no beam; mist and rain do. This is the same one lamp seen
// from the side (CLAUDE.md: a sweeping beam and its lamp are one source) and
// it is not a light: it lights nothing, it is only what the wet air shows.

uniform vec3 tint : source_color = vec3(1.0, 0.85, 0.48);
uniform float strength = 0.0;
uniform float length_m = 46.0;

varying float along;

void vertex() {
	// The cone's narrow end is at +Y, at the lamp.
	along = 0.5 - VERTEX.y / length_m;
}

void fragment() {
	float edge = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float fall = pow(1.0 - along, 1.5) * smoothstep(0.0, 0.05, along);
	ALBEDO = tint;
	// Thick through the middle, nothing at the rim: a shaft of lit air, not a slab.
	ALPHA = clamp(strength * fall * edge * edge, 0.0, 1.0);
}
