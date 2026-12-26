shader_type spatial;
uniform vec4 tone : source_color;
uniform bool tiles = false;
uniform bool shoreline = false;
varying vec3 p;

void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 a) {
	return fract(sin(dot(a, vec2(27.17, 91.23))) * 4219.7);
}

float noise2(vec2 v) {
	vec2 i = floor(v), f = fract(v);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + 1.0), f.x), f.y);
}

void fragment() {
	vec2 uv = vec2(p.x + p.z, p.y);
	float stain = noise2(uv * vec2(2.4, 0.38));
	float grain = noise2(uv * 19.0);
	float fine_grain = noise2(uv * 46.0);
	float damp = 1.0 - smoothstep(-0.05, 0.24 + stain * 0.14, p.y);
	vec3 col = tone.rgb * (0.80 + 0.22 * stain + 0.10 * grain);
	float rough = 0.86 - 0.36 * damp;

	if (tiles) {
		// Authentic Indonesian Genteng Tanah Liat / Corrugated Roof Courses with 3D Normal Relief
		vec2 t = p.xz * vec2(3.4, 3.9);
		float row_idx = floor(t.y);
		t.x += mod(row_idx, 2.0) * 0.5;
		vec2 cell_id = floor(t);
		float tile_var = hash(cell_id) - 0.5;
		float wave_phase = t.x * 6.283185;
		float ridge = cos(wave_phase);
		float ridge_slope = -sin(wave_phase);
		float course_lip = 1.0 - smoothstep(0.0, 0.09, fract(t.y));
		float moss_streak = smoothstep(0.58, 0.88, noise2(p.xz * vec2(1.2, 0.45)));
		col *= (0.92 + 0.13 * ridge + 0.08 * tile_var - 0.22 * course_lip);
		col = mix(col, col * vec3(0.46, 0.58, 0.36), moss_streak * 0.32);
		vec3 tile_n = normalize(vec3(ridge_slope * 0.26, 1.0, course_lip * 0.34));
		NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(tile_n, 0.0)).xyz, 0.55));
		rough = clamp(0.68 - 0.10 * ridge + 0.14 * moss_streak, 0.38, 0.92);
	} else {
		// Tropical Plaster / Concrete Wall with Rain-Wash Streaks under Eaves & Stucco Micro-Bump
		float rain_streak = noise2(vec2((p.x + p.z) * 4.8, p.y * 0.42));
		float eaves_darken = smoothstep(2.6, 4.3, p.y) * (0.14 + 0.12 * rain_streak);
		col *= (1.0 - eaves_darken);
		float bump_x = fine_grain - noise2((uv + vec2(0.02, 0.0)) * 46.0);
		float bump_y = fine_grain - noise2((uv + vec2(0.0, 0.02)) * 46.0);
		NORMAL = normalize(NORMAL + vec3(bump_x, bump_y, 0.0) * 0.24);
	}

	ALBEDO = mix(col, col * vec3(0.42, 0.56, 0.35), damp * (shoreline ? 1.0 : 0.62));
	ROUGHNESS = rough;
}
