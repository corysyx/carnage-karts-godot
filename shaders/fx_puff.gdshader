// Cel smoke / fire puff (a ball): flat colour, lighter cap, shaded underside
// and a dark rim. COLOR.a = how inky the rim is (0 for fire, 1 for smoke).
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;

uniform vec4 ink : source_color = vec4(0.16, 0.09, 0.19, 1.0);

void fragment() {
	vec3 n = normalize(NORMAL);
	float ndv = dot(n, normalize(VIEW));
	vec3 wn = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
	vec3 c = COLOR.rgb;
	if (wn.y < -0.2) {
		c *= vec3(0.66, 0.6, 0.82);
	} else if (wn.y > 0.6) {
		c = mix(c, vec3(1.0), 0.4);
	}
	if (ndv < 0.36) {
		c = mix(COLOR.rgb * 0.55, ink.rgb, COLOR.a);
	}
	ALBEDO = c;
}
