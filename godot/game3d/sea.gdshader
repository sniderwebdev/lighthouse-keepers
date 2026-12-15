shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;
// The sea (DESIGN.md §6a — the environment is the realistic thing).
//
// One sheet that really rises with the tide (TideSky moves it). What this adds
// is water that behaves: open swell that shoals and dies over the shallows,
// breakers that roll in ALONG THE SHORE'S OWN SHAPE (their phase rides the
// terrain's inland distance, so they wrap the L of the beach), a swash that
// runs up the sand and drains, foam that is born on a crest and breaks up
// behind it, a seabed you see through moving water, and rain on the surface.
//
// Presentation only. The tide's real reach is the server's flood line; nothing
// here decides anything.

// r = seabed height (m), g = metres inland of the low-water line.
uniform sampler2D terrain : filter_linear, repeat_disable;
uniform vec2 terrain_origin = vec2(0.0);
uniform vec2 terrain_size = vec2(64.0, 40.0);
uniform float water_y = 0.0;

// Seconds, counted by TideSky so the spray emitter can find the same crest.
uniform float clock = 0.0;
// Integrated breaker phase (rad): the speed changes with the weather and the
// waves must not jump when it does.
uniform float surf_clock = 0.0;
uniform float swell_clock = 0.0;

uniform vec2 wind_dir = vec2(0.97, 0.24);
uniform float swell = 0.35;        // 0 glass .. 1 gale
uniform float chop = 0.3;
uniform float rain = 0.0;

uniform vec3 deep_color : source_color = vec3(0.14, 0.29, 0.35);
uniform vec3 shallow_color : source_color = vec3(0.25, 0.51, 0.55);
uniform vec3 foam_color : source_color = vec3(0.93, 0.89, 0.82);
uniform vec3 sky_color : source_color = vec3(0.5, 0.4, 0.5);
uniform float sky_energy = 1.0;
uniform float caustics = 0.6;
uniform float painted = 0.0;        // SPIKE: flat painted bands and drawn foam lines

uniform sampler2D foam_noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D cell_noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D detail_a : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D detail_b : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

const float BREAKER_K = 0.8;       // rad per metre inland: a 7.9 m set

varying vec3 world_pos;

// (seabed height, inland distance). Past the edge of the map the bed falls away
// so the open sea is deep in every direction.
vec2 ground(vec2 p) {
	vec2 uv = (p - terrain_origin) / terrain_size;
	vec2 c = clamp(uv, vec2(0.0), vec2(1.0));
	vec2 g = textureLod(terrain, c, 0.0).rg;
	float outside = length((uv - c) * terrain_size);
	g.r -= outside * 0.22;
	g.g -= outside;
	return g;
}

// Keeps wave fronts from being ruled lines. Mirrored in weather_rig.gd.
float wobble(vec2 p) {
	return 1.3 * sin(p.x * 0.11 + p.y * 0.07) + 0.9 * sin(p.y * 0.19 - p.x * 0.05 + 1.7)
		+ 0.45 * sin(p.x * 0.43 + p.y * 0.37 + 0.6);
}

// Open-water swell, about -0.5..0.6 before amplitude. Peaked crests, long backs.
float ocean(vec2 p) {
	vec2 d1 = normalize(wind_dir);
	vec2 d2 = normalize(wind_dir + vec2(-0.35, 0.5));
	vec2 d3 = normalize(wind_dir + vec2(0.3, -0.6));
	vec2 d4 = vec2(-d1.y, d1.x);
	float t = swell_clock;
	float h = (pow(0.5 + 0.5 * sin(dot(p, d1) * 0.38 - t * 0.95), 1.6) - 0.42) * 0.56;
	h += (pow(0.5 + 0.5 * sin(dot(p, d2) * 0.63 - t * 1.25 + 1.3), 1.4) - 0.44) * 0.3;
	h += sin(dot(p, d3) * 1.05 - t * 1.7 + 4.1) * 0.12;
	h += sin(dot(p, d4) * 1.7 + dot(p, d1) * 0.9 - t * 2.3) * 0.06;
	return h;
}

// Height of the surface above still water at p. `foam` is the white the waves
// themselves have made here — x: the crest breaking, y: what it leaves behind,
// z: whitecaps out in open water, w: how far through a set this point is (0
// the instant a crest passes). `depth` is still water over the bed.
float surface(vec2 p, out vec4 foam, out float depth) {
	vec2 g = ground(p);
	depth = water_y - g.r;
	float sw2 = swell * swell;

	// Swell lives in deep water and gives its energy up as the bed rises.
	float open = smoothstep(0.2, 3.2, depth);
	float o = ocean(p);
	float h = o * mix(0.16, 1.5, sw2) * open;

	// Breakers: stood up by the shallows, travelling inland.
	float phase = g.g * BREAKER_K - surf_clock + wobble(p);
	float s = 0.5 + 0.5 * sin(phase);
	float crest = pow(s, mix(3.0, 5.0, swell));
	float zone = smoothstep(2.6, 1.0, depth) * smoothstep(-0.05, 0.3, depth);
	h += crest * zone * mix(0.07, 0.62, swell);

	// Swash: the whole shallow edge lifts as a set arrives and sinks as it
	// drains, which is what walks the waterline up and down the sand.
	float lift = (0.5 + 0.5 * sin(phase - 0.9)) * mix(0.03, 0.2, swell);
	h += lift * smoothstep(1.1, 0.0, depth);

	float since = 1.0 - fract((phase - 1.5708) / 6.28318);
	float spill = smoothstep(1.9, 0.25, depth) * smoothstep(-0.12, 0.08, depth);
	foam.x = smoothstep(0.72, 0.98, crest) * zone * mix(0.3, 1.0, smoothstep(0.2, 0.7, swell));
	foam.y = exp(-since * 6.0) * spill * mix(0.3, 1.0, swell);
	foam.z = smoothstep(0.34, 0.56, o) * open * smoothstep(0.5, 1.0, swell);
	foam.w = since;
	return h;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec4 f;
	float d;
	VERTEX.y += surface(world_pos.xz, f, d);
}

vec2 hash2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

// Rings where drops land: returns the slope they put on the surface.
vec2 ripples(vec2 p, float t) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	vec2 acc = vec2(0.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 o = vec2(float(i), float(j));
			vec2 r = hash2(cell + o);
			float life = fract(t * (0.8 + r.y * 0.5) + r.x * 9.0);
			vec2 to = f - (o + 0.15 + r * 0.7);
			float dist = length(to);
			float front = dist - life * 0.75;
			float ring = sin(front * 46.0) * smoothstep(0.11, 0.0, abs(front)) * (1.0 - life);
			acc += (to / max(dist, 0.001)) * ring;
		}
	}
	return acc;
}

vec3 view_at(mat4 unproject, vec2 uv, float depth) {
	vec4 v = unproject * vec4(uv * 2.0 - 1.0, depth, 1.0);
	return v.xyz / v.w;
}

void fragment() {
	vec2 p = world_pos.xz;
	vec4 foam_made;
	float depth_here;
	vec4 fa;
	float da;
	const float STEP = 0.14;
	float h0 = surface(p, foam_made, depth_here);
	float hx = surface(p + vec2(STEP, 0.0), fa, da);
	float hz = surface(p + vec2(0.0, STEP), fa, da);
	// Slopes drawn a little steeper than they are: from straight above, a true
	// swell is nearly invisible, and this one has to be read at a glance.
	vec3 n = normalize(vec3((h0 - hx) * 2.4, STEP, (h0 - hz) * 2.4));

	// Wind-ruffle, two scales sliding over each other.
	vec2 w = normalize(wind_dir);
	vec2 d1 = texture(detail_a, p * 0.09 + w * clock * 0.03).xy * 2.0 - 1.0;
	vec2 d2 = texture(detail_b, p * 0.23 - vec2(w.y, -w.x) * clock * 0.045 + 0.37).xy * 2.0 - 1.0;
	vec2 ruffle = (d1 + d2 * 0.7) * mix(0.16, 0.55, chop);
	vec2 rings = vec2(0.0);
	if (rain > 0.01) {
		rings = (ripples(p * 2.6, clock) + ripples(p * 4.3 + 4.7, clock * 1.3)) * rain;
	}
	n = normalize(n + vec3(ruffle.x + rings.x * 0.3, 0.0, ruffle.y + rings.y * 0.3));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	// What is under the water, seen through it, bent by the surface.
	vec3 behind = view_at(INV_PROJECTION_MATRIX, SCREEN_UV, texture(depth_tex, SCREEN_UV).r);
	float thick = max(VERTEX.z - behind.z, 0.0);
	vec2 bend = n.xz * 0.018 * clamp(thick * 1.5, 0.0, 1.0);
	vec2 ruv = SCREEN_UV + bend;
	vec3 behind_bent = view_at(INV_PROJECTION_MATRIX, ruv, texture(depth_tex, ruv).r);
	if (behind_bent.z > VERTEX.z) {
		ruv = SCREEN_UV;          // that was something standing in front of the sea
	} else {
		thick = VERTEX.z - behind_bent.z;
	}
	vec3 under = textureLod(screen_tex, ruv, 0.0).rgb;

	// Light dancing on the bed where it is shallow enough to reach it.
	vec2 cp = p + n.xz * 0.6;
	float c1 = texture(cell_noise, cp * 0.31 + vec2(clock * 0.027, clock * 0.016)).r;
	float c2 = texture(cell_noise, cp * 0.43 + 0.5 - vec2(clock * 0.021, -clock * 0.03)).r;
	float caust = pow(clamp(1.0 - abs(c1 - c2) * 2.6, 0.0, 1.0), 9.0);
	under *= 1.0 + caust * caustics * smoothstep(1.4, 0.15, thick) * smoothstep(0.0, 0.1, thick) * 1.6;

	float murk = 1.0 - exp(-thick * mix(2.4, 3.6, swell));
	vec3 body = mix(shallow_color, deep_color, 1.0 - exp(-thick * 0.42));
	// Thin water in a standing crest lets light through; a trough is darker.
	body *= 0.82 + clamp(h0 * 1.6, -0.25, 0.7);
	body += shallow_color * 0.3 * clamp(h0 * 1.5, 0.0, 1.0);
	if (painted > 0.5) {
		float t = 1.0 - exp(-thick * 0.42);
		float band = (smoothstep(0.10, 0.13, t) + smoothstep(0.34, 0.37, t) + smoothstep(0.62, 0.65, t)) / 3.0;
		body = mix(shallow_color * 1.08, deep_color, band) * (0.94 + clamp(h0 * 0.5, -0.08, 0.14));
	}

	// Foam. The crest itself is solid white. What it leaves behind is dragged
	// out into streaks along the way the water is going and eaten by holes as
	// it ages. The swash leaves lace on the sand, and there is always a line
	// where the sea touches anything at all.
	float grain = texture(foam_noise, p * 0.23 + w * clock * 0.02).r;
	float fine = texture(cell_noise, p * 1.35 + vec2(clock * 0.04, -clock * 0.03)).r;
	float cells = texture(cell_noise, p * 0.5 - w * clock * 0.03).r;
	float since = foam_made.w;
	float streak = texture(foam_noise, vec2(dot(p, vec2(-w.y, w.x)) * 0.5, since * 0.55 + dot(p, w) * 0.04)).r;
	float pattern = streak * 0.7 + grain * 0.3;
	// Right behind a crest nearly everything is white; half a set later only
	// the densest streaks are left.
	float gone = mix(mix(0.52, 0.2, swell), 0.9, clamp(since * mix(4.0, 2.4, swell), 0.0, 1.0));
	float trail = smoothstep(gone, gone + 0.14, pattern)
		* smoothstep(0.0, 0.12, foam_made.y)
		* smoothstep(0.04, 0.2, fine + (1.0 - since) * 0.25)
		* mix(0.6, 0.95, swell);
	float crest_foam = smoothstep(0.15 + grain * 0.5, 0.5 + grain * 0.5, foam_made.x + fine * 0.25);
	float caps = smoothstep(0.56, 0.74, pattern + (foam_made.z - 0.55) * 0.5) * step(0.05, foam_made.z);
	float lap = 0.022 + 0.012 * sin(clock * 1.3 + p.x * 0.8 + p.y * 0.6);
	float touch = 1.0 - smoothstep(0.0, lap, thick);
	float lace = smoothstep(0.13, 0.02, thick) * (0.35 + 0.65 * (0.5 + 0.5 * sin(clock * 0.7 + p.x * 0.31 - p.y * 0.23)));
	lace *= smoothstep(0.38, 0.7, cells * 0.9 + grain * 0.3) * 0.55;
	float foam = clamp(max(max(crest_foam, trail), max(max(caps, lace), touch)), 0.0, 1.0);
	foam = clamp(foam + clamp(length(rings), 0.0, 1.0) * 0.07, 0.0, 1.0);
	if (painted > 0.5) {
		float wob = 0.03 * sin(clock * 0.9 + p.x * 0.7 + p.y * 0.5);
		float line1 = (1.0 - smoothstep(0.012 + wob * 0.2, 0.026 + wob * 0.2, thick)) * step(0.22, grain + 0.3 * sin(clock * 0.6 + p.x * 1.3 - p.y * 0.9));
		float line2 = smoothstep(0.11 + wob, 0.125 + wob, thick) * (1.0 - smoothstep(0.165 + wob, 0.18 + wob, thick)) * step(0.45, grain);
		float line3 = smoothstep(0.30 + wob, 0.315 + wob, thick) * (1.0 - smoothstep(0.335 + wob, 0.35 + wob, thick)) * step(0.6, cells);
		float hard = step(0.5, max(max(crest_foam, trail), caps));
		foam = clamp(max(max(line1, line2 * 0.9), max(line3 * 0.7, hard)), 0.0, 1.0);
	}

	// What it mirrors. Looking down you see into water more than off it, but
	// the back of every wave tips toward the horizon and takes the sky's light
	// — which is most of how a sea shows its shape from above.
	vec3 vdir = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 bounce = reflect(-vdir, n);
	float horizon = pow(clamp(1.0 - bounce.y, 0.0, 1.0), 2.2);
	float facing = clamp(dot(n, vdir), 0.0, 1.0);
	float fresnel = min(0.1 + 0.9 * pow(1.0 - facing, 4.0), 0.42);
	// The sky is not empty: slow cloud, sliding with the wind.
	float cloud = texture(foam_noise, p * 0.012 + w * clock * 0.006 + n.xz * 0.12).r;
	vec3 mirrored = sky_color * sky_energy * mix(0.3, 1.9, horizon) * (0.6 + cloud * 0.8);

	ALBEDO = mix(body * murk, foam_color, foam);
	EMISSION = under * (1.0 - murk) * (1.0 - foam) + mirrored * fresnel * (1.0 - foam);
	ROUGHNESS = mix(mix(0.07, 0.22, max(chop, rain)), 0.95, foam);
	SPECULAR = mix(0.55, 0.2, foam);
	METALLIC = 0.0;
	if (painted > 0.5) {
		EMISSION *= 0.4;
		ROUGHNESS = mix(0.75, 0.95, foam);
		SPECULAR = 0.12;
	}
	// Said out loud so this is drawn after the solid world it looks through.
	ALPHA = 1.0;
}
