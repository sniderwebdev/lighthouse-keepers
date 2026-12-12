shader_type spatial;
// Grass that the wind has hold of.
//
// The island's grass is one mesh (`grass` in island.glb). Each blade knows how
// far along itself every vertex is (UV.y: 1 at the root, 0 at the tip — glTF
// flips V) and has a phase of its own (UV.x), so the root stays planted and the
// tip goes with the wind. Flat colour from the palette, as every model has.

uniform vec3 albedo : source_color = vec3(0.3, 0.4, 0.4);
uniform float wind = 0.25;
uniform vec2 wind_dir = vec2(0.97, 0.24);
uniform float clock = 0.0;

void vertex() {
	float w = 1.0 - UV.y;
	w *= w;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Gusts cross the island as bands, downwind; each blade is a little late or early.
	float gust = sin(clock - dot(wp.xz, wind_dir) * 0.55 + UV.x * 6.283);
	float flutter = sin(clock * 5.3 + UV.x * 40.0) * 0.25 * wind;
	float push = (0.34 * wind + (0.08 + 0.3 * wind) * gust + 0.1 * flutter) * w * 0.55;
	VERTEX.x += wind_dir.x * push;
	VERTEX.z += wind_dir.y * push;
	VERTEX.y -= push * push * 0.6;
}

void fragment() {
	ALBEDO = albedo;
	ROUGHNESS = 0.9;
}
