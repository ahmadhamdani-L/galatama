shader_type canvas_item;
render_mode unshaded;

// Defocus the venue behind the catch. Keep all samples inside the selected atlas tile.
void fragment() {
	vec2 uv = UV;
	vec2 p = vec2(UV.x * 3.0, UV.y * 2.0);
	p = fract(p);
	vec2 center = (floor(vec2(uv.x * 3.0, uv.y * 2.0)) + 0.5) / vec2(3.0, 2.0);
	uv = center + (uv - center) * 0.90;
	vec3 pond = vec3(0.0);
	for (int i = 0; i < 24; i++) {
		float a = float(i) * 2.39996;
		vec2 offset = vec2(cos(a), sin(a)) * sqrt(float(i)) * 2.7 * TEXTURE_PIXEL_SIZE;
		pond += texture(TEXTURE, uv + offset).rgb / 24.0;
	}
	float x = (p.x - 0.5) * 2.0;
	float y = (p.y - 0.5) * 3.55 + 0.15;
	float light = exp(-1.5 * x * x - 2.0 * y * y);
	vec3 shade = mix(vec3(0.018, 0.064, 0.088), vec3(0.14, 0.46, 0.46), light);
	vec3 backdrop = mix(shade, pond * vec3(0.88, 1.0, 0.97), 0.32 + light * 0.52);
	backdrop *= 1.0 - 0.54 * smoothstep(0.62, 1.2, abs(y));
	backdrop = mix(backdrop, vec3(0.018, 0.068, 0.095), smoothstep(0.58, 1.12, y));
	COLOR = vec4(backdrop, 1.0);
}
