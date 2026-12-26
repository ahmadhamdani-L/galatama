shader_type spatial;
render_mode cull_disabled;

uniform vec4 dye : source_color;
uniform sampler2D graphic_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform bool has_graphic = false;

void vertex() {
	float slack = sin(UV.x * 3.14159);
	VERTEX.y -= 0.075 * slack;
	VERTEX.z += slack * (0.028 * sin(UV.x * 20.0 + TIME * 1.9) + 0.018 * sin(UV.y * 8.5 + TIME * 1.2));
}

void fragment() {
	float fold_shade = 0.86 + 0.14 * sin(UV.x * 22.0 + TIME * 1.9);
	vec3 base_col = dye.rgb * fold_shade;
	if (has_graphic) {
		base_col = texture(graphic_tex, UV).rgb * fold_shade;
	} else {
		float hem = step(min(UV.y, 1.0 - UV.y), 0.038);
		float stripe = smoothstep(0.82, 0.84, fract(UV.x * 2.0 + UV.y * 0.32));
		base_col = mix(base_col, vec3(0.76, 0.56, 0.16), max(hem, 0.16 * stripe));
	}
	// Subtle vinyl tarp cross-weave sheen
	float weave = sin(UV.x * 280.0) * sin(UV.y * 90.0) * 0.025;
	ALBEDO = clamp(base_col + vec3(weave), vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.54;
	SPECULAR = 0.32;
}
