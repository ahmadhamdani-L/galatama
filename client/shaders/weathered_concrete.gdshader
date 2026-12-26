shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

// Weathered Indonesian Pond Concrete & Tropical Walkway Shader
// Produces lived-in concrete slabs, expansion joints every 2.2m, damp water/moss stains near pond edge,
// and natural soil/gravel transition toward the outer tropical venue perimeter.

uniform vec3 concrete_base : source_color = vec3(0.49, 0.48, 0.45);
uniform vec3 concrete_worn : source_color = vec3(0.38, 0.37, 0.34);
uniform vec3 damp_moss_color : source_color = vec3(0.22, 0.29, 0.18);
uniform vec3 outer_soil_grass : source_color = vec3(0.27, 0.34, 0.21);
uniform vec2 pond_half_extents = vec2(28.2, 12.2);

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(234.56, 567.89));
	p += dot(p, p + 34.12);
	return fract(p.x * p.y);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	float n_macro = noise2d(wp * 0.42);
	float n_detail = noise2d(wp * 3.1);
	float n_grit = noise2d(wp * 14.0);

	// Concrete slab surface around the pond [-33.5 .. 33.5] x [-17.5 .. 17.5], outer tropical ground beyond
	float apron_mask_x = 1.0 - smoothstep(31.5, 34.5, abs(wp.x));
	float apron_mask_z = 1.0 - smoothstep(16.2, 18.8, abs(wp.y));
	float is_concrete = apron_mask_x * apron_mask_z;

	vec3 conc = mix(concrete_worn, concrete_base, clamp(n_macro * 0.75 + n_detail * 0.35, 0.0, 1.0));
	conc += (n_grit - 0.5) * 0.05;

	// Slab expansion joints spaced every 2.2m (matching the 50 Galatama Lapak stalls!)
	float jx = abs(fract((wp.x + 1.1) / 2.2) - 0.5) * 2.2;
	float jz = abs(fract(wp.y / 2.2) - 0.5) * 2.2;
	float joint = (1.0 - smoothstep(0.012, 0.032, min(jx, jz))) * is_concrete;
	conc = mix(conc, concrete_worn * 0.65, joint * 0.55);

	// Damp water-splash & mossy stain band near pond curbing
	float dist_x = max(0.0, abs(wp.x) - pond_half_extents.x);
	float dist_z = max(0.0, abs(wp.y) - pond_half_extents.y);
	float bank_dist = max(dist_x, dist_z);
	float moss_band = (1.0 - smoothstep(0.0, 1.45, bank_dist)) * (0.45 + 0.55 * n_detail);
	conc = mix(conc, damp_moss_color, clamp(moss_band, 0.0, 0.78));

	// Tropical grass & packed earth outside concrete promenade
	vec3 ground = mix(outer_soil_grass, vec3(0.35, 0.30, 0.22), smoothstep(0.42, 0.75, n_macro));
	ground += (n_detail - 0.5) * 0.06;

	ALBEDO = mix(ground, conc, is_concrete);
	ROUGHNESS = mix(0.94, mix(0.88, 0.62, clamp(moss_band, 0.0, 1.0)), is_concrete);
	METALLIC = 0.0;
}
