shader_type spatial;
render_mode unshaded, cull_back;

uniform bool circuit = false;
uniform float charge = 1.0;
varying vec3 world_normal;

void vertex() {
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 n = normalize(world_normal);
	vec3 pigment = COLOR.rgb;
	if (OUTPUT_IS_SRGB) {
		pigment = mix(12.92 * pigment, 1.055 * pow(pigment, vec3(1.0 / 2.4)) - 0.055,
			step(vec3(0.00313), pigment));
	}
	float key = dot(n, normalize(vec3(-0.44, 0.81, 0.39)));
	float rim = pow(1.0 - max(0.0, dot(normalize(NORMAL), VIEW)), 3.3);
	vec3 cel = mix(vec3(0.53, 0.55, 0.72), vec3(0.90, 0.89, 0.92), smoothstep(-0.19, 0.12, key));
	cel += vec3(0.13, 0.08, 0.038) * smoothstep(0.62, 0.77, key);
	float strip = smoothstep(0.965, 0.993, dot(normalize(NORMAL), normalize(VIEW + vec3(-0.58, 0.7, 0.24))));
	vec3 shaded = pigment * cel + rim * vec3(0.055, 0.078, 0.125) + strip * COLOR.a * 0.68;
	float ember = clamp(charge, 0.0, 1.0);
	vec3 socket = vec3(0.14, 0.105, 0.18) * cel + rim * vec3(0.065, 0.04, 0.045);
	vec3 light = mix(socket, pigment * (0.72 + 0.46 * ember), ember);
	ALBEDO = circuit ? light : shaded;
}
