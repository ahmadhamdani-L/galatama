shader_type sky;
uniform sampler2D panorama : source_color, filter_linear_mipmap, repeat_disable;
void sky() {
	float u = 0.5 + atan(EYEDIR.x, abs(EYEDIR.z) + 0.0001) / PI;
	float v = clamp(0.94 - EYEDIR.y * 1.8, 0.001, 0.999);
	COLOR = mix(texture(panorama, vec2(u, v)).rgb, vec3(0.13,0.36,0.72), smoothstep(0.45,0.7,EYEDIR.y));
}
