// Anime speed smear: a tapering ribbon trailing from the tail lights, white
// core with a coloured edge, breaking up into dashes towards the end.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 col : source_color = vec4(1.0, 0.6, 0.25, 1.0);

void fragment() {
	float v = UV.y;
	float w = abs(UV.x - 0.5) * 2.0;
	float taper = pow(1.0 - v, 0.6);
	if (w > taper) {
		discard;
	}
	if (v > 0.3 && fract(v * 5.0 - TIME * 7.0) < (v - 0.3) * 0.95) {
		discard;
	}
	ALBEDO = w < taper * 0.4 ? vec3(1.0) : col.rgb;
}
