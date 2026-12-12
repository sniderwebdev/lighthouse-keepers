shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Rain running down a window, seen from the room.
//
// Which weather it is comes from the server; this only draws it. Cool, like
// everything outside the room, and it is not a light.

uniform float amount = 0.0;
uniform vec3 tint : source_color = vec3(0.74, 0.82, 0.92);

float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

float runs(vec2 uv, float cols, float salt) {
	float c = floor(uv.x * cols);
	float h = hash(c + salt);
	float on = step(0.42, hash(c * 3.1 + salt));
	float speed = mix(0.22, 0.85, hash(c * 1.7 + 3.0 + salt));
	// The head of a run is where s wraps; above it, s falls away from 1.
	float s = fract(uv.y * mix(1.0, 2.0, h) - TIME * speed + h * 7.0);
	float x = abs(fract(uv.x * cols) - 0.5);
	float trail = smoothstep(0.5, 1.0, s) * smoothstep(0.2, 0.05, x) * 0.5;
	float bead = smoothstep(0.07, 0.0, s) * smoothstep(0.3, 0.08, x);
	return on * (trail + bead);
}

void fragment() {
	float a = runs(UV, 21.0, 0.0) + runs(UV, 34.0, 17.0) * 0.7;
	ALBEDO = tint;
	ALPHA = clamp(a * 0.75 + 0.07, 0.0, 1.0) * amount;
}
