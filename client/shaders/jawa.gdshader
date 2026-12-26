shader_type sky;
uniform sampler2D panorama : source_color, filter_linear_mipmap, repeat_disable;
uniform float dusk_factor : hint_range(0.0, 1.0) = 0.0;
uniform float night_factor : hint_range(0.0, 1.0) = 0.0;

float star_hash(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

void sky() {
	float u = 0.5 + atan(EYEDIR.x, abs(EYEDIR.z) + 0.0001) / PI;
	float v = clamp(0.94 - EYEDIR.y * 1.8, 0.001, 0.999);
	vec3 day_col = mix(texture(panorama, vec2(u, v)).rgb, vec3(0.13, 0.36, 0.72), smoothstep(0.45, 0.7, EYEDIR.y));

	// Golden Indonesian Dusk ("Sore Senja Empang")
	float horizon = 1.0 - smoothstep(-0.05, 0.42, EYEDIR.y);
	vec3 dusk_sky = mix(vec3(0.18, 0.16, 0.34), vec3(0.96, 0.48, 0.18), horizon);
	vec3 dusk_col = mix(day_col * vec3(0.92, 0.62, 0.44), dusk_sky, 0.52);

	// Atmospheric Night Galatama Sky ("Sesi Malam Starlight")
	vec3 night_zenith = mix(vec3(0.032, 0.050, 0.095), vec3(0.010, 0.018, 0.042), smoothstep(0.0, 0.65, EYEDIR.y));
	vec3 night_pano = texture(panorama, vec2(u, v)).rgb * vec3(0.07, 0.09, 0.14);
	vec3 night_col = mix(night_pano, night_zenith, smoothstep(0.04, 0.38, EYEDIR.y));
	if (night_factor > 0.1 && EYEDIR.y > 0.10) {
		vec2 s_uv = vec2(u * 320.0, EYEDIR.y * 180.0);
		vec2 s_cell = floor(s_uv);
		vec2 s_frac = fract(s_uv) - vec2(0.5);
		float sh = star_hash(s_cell);
		if (sh > 0.986) {
			float d = length(s_frac);
			float twinkle = 0.72 + 0.28 * sin(sh * 900.0);
			float dot_star = smoothstep(0.20, 0.03, d);
			night_col += vec3(0.86, 0.92, 1.0) * dot_star * twinkle * smoothstep(0.10, 0.28, EYEDIR.y) * 0.95;
		}
	}

	vec3 c = mix(day_col, dusk_col, dusk_factor);
	COLOR = mix(c, night_col, night_factor);
}
