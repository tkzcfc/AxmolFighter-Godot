shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;

uniform bool silhouette = false;
uniform bool hair = false;
uniform vec4 expression = vec4(0.0);
uniform mat3 head_axes = mat3(1.0);
varying vec3 view_normal;
varying float skin;
varying float facing;
varying vec3 paint;

void vertex() {
	// Finish and outline weight survive skinning in the first UV set.
	view_normal = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	if (silhouette) {
		VERTEX += NORMAL * (0.0054 * smoothstep(0.22, 1.0, UV.y));
	} else if (UV2.x > 0.125) {
		// UV2 stores authored controls in head space, independent of the skinned position.
		int region = int(UV2.x * 8.0);
		vec2 travel = vec2((fract(UV2.x * 8.0) - 0.5) * 32.0, (UV2.y - 0.5) * 128.0);
		vec3 delta = vec3(0.0);
		if (region == 2) {
			delta = vec3(travel.x, 0.0, -3.0) * expression.y;
		} else if (region >= 3) {
			float weight = region == 7 ? expression.w : (region == 6 ? expression.z : expression.x);
			delta.xy = travel * weight;
		}
		VERTEX += head_axes * (delta * 0.001);
	}
}

vec3 display_color(vec3 linear_rgb) {
	return mix(12.92 * linear_rgb, 1.055 * pow(max(vec3(0.0), linear_rgb), vec3(1.0 / 2.4)) - 0.055,
	           step(vec3(0.0031308), linear_rgb));
}

// The original palette carries the contact shadows (fringe, eyelids, under the chin).
// Give it a very soft rose half-tone instead of casting a second shadow over the nose.
vec3 portrait(vec3 pigment, float flesh, float side) {
	vec3 porcelain = pigment * vec3(0.966, 0.946, 0.942) + vec3(0.012, 0.006, 0.027);
	float clear = smoothstep(0.69, 0.96, pigment.g);
	porcelain = mix(porcelain, vec3(0.977, 0.923, 0.866), clear * 0.78);
	porcelain -= side * vec3(0.022, 0.067, 0.05);
	float iris = smoothstep(0.04, 0.21, pigment.g - pigment.r);
	vec3 ink = pigment + iris * pigment.g * vec3(0.004, 0.038, 0.056) * (1.0 - pigment);
	return mix(ink, porcelain, flesh);
}

// Short hatching follows the gradient painted into each pleat. No projected
// coordinates: the lines follow the cloth through skinning. Fade both unresolved
// and excessively stretched strokes, so broad solid panels stay solid.
float threads(float dye, vec3 position) {
	float phase = dye * 134.0;
	float rate = fwidth(phase);
	float weight = smoothstep(0.12, 0.21, rate) * (1.0 - smoothstep(0.23, 0.37, rate));
	// A pixel wider than 2.4 mm on the cloth resolves the folds, not the weave.
	float footprint = max(length(dFdx(position)), length(dFdy(position)));
	return cos(TAU * phase) * weight * (1.0 - smoothstep(0.0012, 0.0024, footprint));
}

void fragment() {
	paint = display_color(COLOR.rgb);
	ALBEDO = vec3(1.0);
	NORMAL = normalize(view_normal) * (FRONT_FACING ? 1.0 : -1.0);
	facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float side = 1.0 - smoothstep(0.08, 0.74, facing);
	float up = (mat3(INV_VIEW_MATRIX) * NORMAL).y;
	float sky = smoothstep(-0.38, 0.68, up);
	float tilt = (mat3(INV_VIEW_MATRIX) * VIEW).y;
	float reflection = 2.0 * up * facing - tilt;
	skin = 0.0;
	if (silhouette) {
		if (FRONT_FACING || UV.y < 0.25) { discard; }
		EMISSION = vec3(0.055, 0.052, 0.091);
	} else if (hair) {
		// Shade the painted locks by their world-space slope. Only the cool edge
		// follows the camera, so the fringe keeps its warm, uninterrupted planes.
		float crown = smoothstep(0.19, 0.41, paint.r);
		vec3 shade = mix(vec3(0.69, 0.67, 0.78), vec3(0.83, 0.82, 0.85) + 0.11 * sky, crown);
		EMISSION = paint * shade + side * side * sky * vec3(0.041, 0.047, 0.061);
	} else if (UV.x >= 0.875) {
		// Occlude every eye layer at the same pair of margins, without scaling the iris.
		if (UV2.x > 0.125 && UV2.x < 0.375 && expression.x > 0.0) {
			if (UV2.y <= 0.23 * expression.x || UV2.y >= 1.0 - 0.77 * expression.x) { discard; }
		}
		skin = smoothstep(0.036, 0.106, paint.r - paint.b) * smoothstep(0.56, 0.82, paint.r);
		EMISSION = portrait(paint, skin, side);
	} else if (UV.x >= 0.625) {
		// Preserve the saturated blue core even in shadow.
		float facet = smoothstep(0.04, 0.16, reflection) + 0.52 * side;
		vec3 core = paint * vec3(0.64, 0.91, 0.96) + (1.0 - paint) * paint.b * vec3(0.012, 0.12, 0.17);
		EMISSION = mix(core, vec3(0.86, 0.99, 1.0), 0.24 * facet * paint.b);
	} else {
		float white = smoothstep(0.44, 0.93, paint.g);
		vec3 shade = mix(vec3(0.68, 0.68, 0.75), vec3(0.84, 0.86, 0.91), white);
		vec3 base = paint * shade + vec3(0.009, 0.011, 0.021);
		if (UV.x >= 0.375) {
			float steel = 0.64 * smoothstep(0.08, 0.18, reflection) + 0.45 * side;
			steel += 0.51 * (1.0 - smoothstep(0.025, 0.086, abs(reflection - 0.29)));
			base += steel * vec3(0.121, 0.156, 0.192) * (1.0 - white);
		} else if (UV.x >= 0.125) {
			float satin = smoothstep(0.19, 0.62, reflection) * (1.0 - smoothstep(0.66, 0.83, reflection));
			base += (sky * side + 0.57 * satin) * vec3(0.046, 0.063, 0.086) * (1.0 - white);
		} else {
			float fold = smoothstep(-0.24, -0.12, up + 0.22 * facing) + smoothstep(0.24, 0.37, up + 0.22 * facing);
			base += (fold - 0.87) * mix(0.119, 0.051, white) * paint;
			base += (sky * side * vec3(0.033, 0.041, 0.054) + 0.007 * threads(paint.g, VERTEX)) * (1.0 - white);
		}
		EMISSION = base;
	}
}

void light() {
	if (!silhouette && LIGHT_IS_DIRECTIONAL) {
		float key = dot(NORMAL, LIGHT);
		float mid = smoothstep(-0.18, 0.06, key);
		float high = smoothstep(0.37, 0.52, key);
		float rim = (1.0 - smoothstep(0.07, 0.38, facing)) * smoothstep(0.08, 0.57, key);
		vec3 lit;
		if (hair) {
			lit = paint * (0.035 + 0.15 * smoothstep(-0.38, 0.72, key));
			lit += rim * vec3(0.053, 0.053, 0.061);
		} else if (UV.x >= 0.875) {
			lit = skin * smoothstep(-0.78, 0.76, key) * vec3(0.021, 0.046, 0.049);
		} else {
			float flash = dot(reflect(-VIEW, NORMAL), LIGHT);
			float white = smoothstep(0.44, 0.93, paint.g);
			lit = paint * (0.17 * mid + 0.16 * high) * (1.0 - 0.76 * white);
			if (UV.x >= 0.625) {
				lit = (1.0 - paint) * (0.07 * high + 0.35 * smoothstep(0.75, 0.92, flash));
			} else if (UV.x >= 0.375) {
				lit += 0.16 * rim + 0.093 * smoothstep(0.28, 0.47, flash) + 0.28 * smoothstep(0.84, 0.95, flash);
			} else if (UV.x >= 0.125) {
				lit += (0.08 * rim + 0.073 * smoothstep(0.48, 0.82, flash)) * vec3(0.89, 0.94, 1.0);
			} else {
				lit += rim * vec3(0.035, 0.039, 0.046);
			}
			lit *= mix(0.79, 1.0, ATTENUATION);
		}
		// The compatibility renderer adds shadowed keys in display space. Feed the
		// light pass a linear delta so it can't bleach the high-value ink underneath.
		vec3 delta = lit * (lit * (lit * 0.305306 + 0.682171) + 0.012523);
		DIFFUSE_LIGHT += delta * LIGHT_COLOR / (PI * 0.62);
	}
}
