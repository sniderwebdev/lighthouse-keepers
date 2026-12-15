// SPIKE - the page the picture is painted on: a soft vignette and paper grain.
shader_type canvas_item;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	vec2 c = UV - 0.5;
	float v = smoothstep(0.42, 0.86, length(c * vec2(1.0, 0.82)));
	float grain = (h(floor(FRAGCOORD.xy * 0.75)) - 0.5) * 0.045 + (h(floor(FRAGCOORD.xy * 0.2) + 7.0) - 0.5) * 0.03;
	COLOR = vec4(mix(vec3(0.5 + grain * 4.0), vec3(0.10, 0.07, 0.16), step(0.001, v)), max(v * 0.5, abs(grain)));
}
