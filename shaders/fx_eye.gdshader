// Eyeball gib: white ball, coloured iris, ink pupil, a red stub at the back.
shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform vec4 ink : source_color = vec4(0.16, 0.09, 0.19, 1.0);
varying vec3 on;

void vertex() {
	on = normalize(NORMAL);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float ndv = dot(n, normalize(VIEW));
	vec3 wn = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
	vec3 c = vec3(1.0);
	if (wn.y < -0.25) {
		c = vec3(0.78, 0.76, 0.9);
	}
	if (on.z > 0.9) {
		c = ink.rgb;
	} else if (on.z > 0.72) {
		c = vec3(0.25, 0.62, 0.95);
	} else if (on.z < -0.72) {
		c = vec3(0.8, 0.08, 0.14);
	}
	if (on.z > 0.93 && on.x < -0.1 && on.y > 0.1) {
		c = vec3(1.0);
	}
	if (ndv < 0.3) {
		c = ink.rgb;
	}
	ALBEDO = c;
}
