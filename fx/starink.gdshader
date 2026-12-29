shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

uniform vec2 extent;
varying vec2 plane;

// UV2 selects the ink shape and passes its age from the FX clock, never TIME.
void vertex() { plane = VERTEX.xz; }

float wash(float x, float width) {
	float v = clamp(abs(x) / width, 0.0, 1.0);
	return (1.0 - v) * (1.0 - v);
}

float hash21(vec2 p) {
	vec3 h = fract(vec3(p.xyx) * vec3(0.1031, 0.1099, 0.0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f *= f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + 1.0), f.x), f.y);
}

void fragment() {
	vec3 ink = COLOR.rgb;
	float alpha = COLOR.a;
	float age = UV2.y;
	if (UV2.x > 0.5 && UV2.x < 1.5) {
		// A drawn edge pulls a translucent wake; two broken filaments peel off the quill.
		float u = UV.x, v = UV.y;
		float n = noise2(vec2(u * 24.0 - age * 3.0, v * 7.0));
		float shear = noise2(vec2(u * 45.0 + v * 20.0 - age * 3.0, v * 3.0));
		float ragged = 0.28 + (n - 0.5) * 0.18;
		float skin = smoothstep(ragged, 0.61, v) * (1.0 - smoothstep(0.73, 0.89, v));
		float crest = 0.746 + sin(u * 8.0 - age * 3.0) * 0.033;
		float edge = wash(v - crest, 0.107);
		float focus = 0.50 + 0.50 * wash(u - (0.68 + age * 0.22), 0.49);
		float fiber = wash(v - (0.38 + sin(u * 10.0 + age * 4.0) * 0.13), 0.064)
			* smoothstep(0.27, 0.65, shear) * 0.88;
		float orbit = wash(v - (0.92 + sin(u * 5.5 - 0.7) * 0.037), 0.042)
			* smoothstep(0.11, 0.24, u) * (1.0 - smoothstep(0.77, 0.97, u));
		float halo = wash(v - crest, 0.46) * (1.0 - smoothstep(0.94, 1.0, v));
		float head = smoothstep(0.01, 0.28, u) * (1.0 - smoothstep(0.91, 1.0, u));
		float warm = smoothstep(0.14, 0.48, ink.r - ink.b);
		vec3 dusk = mix(vec3(0.19, 0.19, 0.58), vec3(0.48, 0.09, 0.13), warm);
		vec3 gilt = mix(vec3(0.95, 0.79, 0.43), vec3(1.0, 0.64, 0.38), warm);
		ink = mix(dusk, ink, smoothstep(0.29, 0.83, v + n * 0.12));
		ink = mix(ink, gilt, clamp(orbit * 0.91 + fiber * 0.26, 0.0, 1.0));
		ink = mix(ink, vec3(0.95, 1.0, 0.92), clamp(edge * focus * 1.31, 0.0, 1.0));
		alpha *= head * clamp(skin * (0.43 + n * 0.29) + halo * 0.22 + edge * 0.94 + orbit * 0.86 + fiber, 0.0, 1.0);
	} else if (UV2.x > 1.5 && UV2.x < 2.5) {
		// A fractured band leaves the centre pavement visible. The unbroken outer hairline
		// indicates the actual field radius; unlike a warning the field has no red fill.
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		float angle = atan(p.y, p.x);
		float n = noise2(p * 31.0);
		float grit = noise2(p * 73.0);
		float heat = noise2(p * 7.0 - vec2(age * 0.17, -age * 0.32));
		float irregular = r + (n - 0.5) * 0.041 + (grit - 0.5) * 0.023;
		float ash = wash(irregular - 0.85, 0.22) * (0.36 + 0.64 * n);
		float chips = smoothstep(0.58, 0.92, grit) * wash(irregular - 0.83, 0.13);
		float falloff = 1.0 - smoothstep(0.97, 1.02, r);
		float border = wash(r - 0.982, 0.020) * (0.60 + 0.40 * heat);
		float seam = wash(irregular - 0.891, 0.026) * smoothstep(0.19, 0.76, heat);
		float forks = wash(irregular - 0.824 - sin(angle * 13.0 + n) * 0.061, 0.022);
		forks *= smoothstep(0.43, 0.82, n) * (0.44 + grit * 0.56);
		float pin = pow(max(0.0, cos(angle * 17.0 + sin(angle * 3.0) * 1.5)), 13.0);
		float coal = pin * wash(irregular - 0.89, 0.065) * (0.50 + 0.50 * grit);
		float wave = wash(irregular - mix(0.28, 0.99, age), 0.072) * (1.0 - age) * (0.21 + 0.63 * n);
		float glow = wash(r - 0.90, 0.21) * (0.24 + heat * 0.76);
		vec3 charcoal = vec3(0.064, 0.046, 0.054);
		vec3 bronze = vec3(0.96, 0.31, 0.073);
		vec3 gold = vec3(1.0, 0.82, 0.50);
		ink = mix(charcoal, bronze, clamp(glow * 0.55 + forks + seam * 0.90 + wave * 0.62, 0.0, 1.0));
		ink = mix(ink, gold, clamp(coal * 0.94 + border * 0.91 + wave * 0.46, 0.0, 1.0));
		alpha *= falloff * clamp(ash * 0.79 + chips * 0.43 + glow * 0.35 + border * 0.94 + seam * 0.78 + forks * 0.62 + coal + wave * 0.66, 0.0, 1.0);
	} else if (UV2.x > 2.5 && UV2.x < 3.5) {
		// The feather has an etched spine and asymmetrical, interrupted barbs.
		float u = UV.x, y = UV.y * 2.0 - 1.0;
		float spine = sin(u * 3.14) * 0.32 - u * 0.47;
		float span = pow(max(0.0, sin(u * 3.14159)), 0.80);
		float s = y - spine;
		float edge = span * (s < 0.0 ? 0.45 : 0.68);
		float vane = 1.0 - smoothstep(edge * 0.77, max(edge, 0.012), abs(s));
		float barb = fract(u * 9.0 - abs(s) * 3.3);
		float cuts = smoothstep(0.04, 0.24, barb) * (1.0 - smoothstep(0.78, 1.0, barb));
		float shaft = wash(s, 0.10) * (1.0 - smoothstep(0.80, 1.0, u));
		ink = mix(ink * 0.86, vec3(1.0, 0.95, 0.80), clamp(shaft * 0.90 + vane * cuts * 0.35, 0.0, 1.0));
		alpha *= clamp(shaft + vane * (0.51 + 0.49 * cuts), 0.0, 1.0) * smoothstep(0.0, 0.12, u);
	} else if (UV2.x > 3.5 && UV2.x < 4.5) {
		// A compact contact core with unequal directional arms, not a full-screen flash.
		vec2 p = abs(UV * 2.0 - 1.0);
		float r = length(p);
		float axis = wash(p.y, 0.21 * (1.0 - p.x) + 0.005) * (1.0 - smoothstep(0.21, 1.0, p.x));
		float barb = wash(p.x, 0.18 * (1.0 - p.y) + 0.005) * (1.0 - smoothstep(0.0, 0.89, p.y));
		float seed = wash(r, 0.69);
		float silk = wash(r, 0.98) * 0.55;
		ink = mix(ink, vec3(1.0, 0.99, 0.89), clamp(seed * 1.8 + axis * 0.96 + barb * 0.73, 0.0, 1.0));
		alpha *= clamp(seed * 1.9 + axis * 0.95 + barb * 0.78 + silk, 0.0, 1.0);
	} else if (UV2.x > 4.5) {
		// Warm rising vapor without a screen copy or distortion of character textures.
		float y = UV.y;
		float drift = sin(y * 8.0 - age * 9.0) * 0.21;
		float n = noise2(vec2(UV.x * 6.0, y * 3.5 - age * 6.0));
		float silk = wash((UV.x * 2.0 - 1.0) - drift, 0.56 + n * 0.20);
		float taper = smoothstep(0.0, 0.17, y) * (1.0 - smoothstep(0.18, 1.0, y));
		ink = mix(vec3(0.51, 0.24, 0.19), ink, (1.0 - y) * (0.3 + n * 0.7));
		alpha *= silk * taper * (0.48 + n);
	}
	vec2 edge = extent - abs(plane);
	ALBEDO = ink;
	ALPHA = alpha * smoothstep(-0.42, 0.0, min(edge.x, edge.y)) * smoothstep(0.55, 1.6, -VERTEX.z);
}
