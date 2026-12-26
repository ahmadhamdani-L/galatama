shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

// Authentic Indonesian Galatama Empang Water Shader (Mobile Forward Optimized)
// Greenish-brown turbid water with depth gradient, wind-driven dual ripples,
// shoreline moss darkening, sun/sky Fresnel reflection, and dynamic splash/bobber ripple rings.

uniform vec3 shallow_murky_color : source_color = vec3(0.28, 0.30, 0.12);
uniform vec3 mid_turbid_color : source_color = vec3(0.16, 0.25, 0.09);
uniform vec3 deep_trench_color : source_color = vec3(0.08, 0.16, 0.06);
uniform sampler2D panorama : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 pond_half_extents = vec2(28.0, 12.0);
uniform vec2 wind_direction = vec2(0.85, 0.35);
uniform float wind_speed : hint_range(0.1, 6.0) = 1.8;
uniform float turbidity : hint_range(0.1, 1.0) = 0.74;
uniform int quality_tier : hint_range(0, 2) = 1; // 0 = Low, 1 = Medium, 2 = High

// Up to 8 simultaneous interactive splash/bobber ripple sources: (world_x, world_z, age_sec, strength)
uniform vec4 ripple_sources[8];

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float water_height(vec2 wp, float t) {
	vec2 wdir = normalize(wind_direction + vec2(0.001));
	vec2 pdir = vec2(-wdir.y, wdir.x);
	float drift = sin(dot(wp, pdir) * 0.53 + t * 0.21);
	float w1 = sin(dot(wp, wdir) * 2.1 + drift * 1.35 - t * (1.2 + wind_speed * 0.45)) * 0.018;
	float w2 = cos(dot(wp, pdir) * 1.45 + dot(wp, wdir) * 0.9 - t * 1.05) * 0.012;
	float h = w1 + w2;

	if (quality_tier >= 1) {
		float micro = value_noise(wp * 1.85 - wdir * t * 0.55) - 0.5;
		h += micro * 0.016;
	}
	if (quality_tier >= 2) {
		float fine = value_noise(wp * 4.4 + pdir * t * 0.85) - 0.5;
		h += fine * 0.008;
	}

	// Dynamic concentric splash & bobber ripples
	for (int i = 0; i < 8; i++) {
		vec4 rs = ripple_sources[i];
		if (rs.w > 0.001 && rs.z >= 0.0 && rs.z < 3.2) {
			float dist = length(wp - rs.xy);
			float radius = rs.z * 2.6;
			float band = exp(-abs(dist - radius) * 3.2) * exp(-rs.z * 1.05) * exp(-dist * 0.35);
			h += sin((dist - radius) * 18.0) * band * 0.032 * rs.w;
		}
	}
	return h;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (quality_tier >= 1) {
		VERTEX.y += water_height(v_world_pos.xz, TIME) * 0.55;
	}
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	float t = TIME;

	// Edge distance to concrete pond walls -> shallow mossy shelf near banks, deeper center trench
	float edge_x = clamp((pond_half_extents.x - abs(wp.x)) / 5.5, 0.0, 1.0);
	float edge_z = clamp((pond_half_extents.y - abs(wp.y)) / 4.8, 0.0, 1.0);
	float depth_factor = smoothstep(0.0, 1.0, min(edge_x, edge_z));

	// Organic suspended algae / sediment clouding characteristic of Indonesian Galatama empang water
	float sediment = value_noise(wp * 0.26 + vec2(t * 0.02, -t * 0.015));
	float algae_patch = value_noise(wp * 0.68 - vec2(t * 0.015, t * 0.022));
	vec3 base_water = mix(shallow_murky_color, mid_turbid_color, clamp(depth_factor * 0.80 + sediment * 0.28, 0.0, 1.0));
	base_water = mix(base_water, deep_trench_color, smoothstep(0.42, 1.0, depth_factor) * (0.58 + 0.28 * turbidity));
	base_water += vec3(0.028, 0.036, 0.010) * (algae_patch - 0.5);

	// Finite-difference surface normal for crisp sun & sky wave highlights on Android mobile GPUs
	float eps = 0.08;
	float h_c = water_height(wp, t);
	float h_x = water_height(wp + vec2(eps, 0.0), t);
	float h_z = water_height(wp + vec2(0.0, eps), t);
	vec3 world_n = normalize(vec3((h_c - h_x) / eps * 0.52, 1.0, (h_c - h_z) / eps * 0.52));
	float chop = value_noise(wp * vec2(5.0, 14.0) + vec2(t * 0.65, t)) - 0.5;
	float fade = 1.0 - smoothstep(5.0, 24.0, length(VERTEX));
	world_n = normalize(world_n + vec3(chop * 0.055, 0.0, chop * 0.11) * fade);
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	// Crisp concentric ripple foam rings around active splashes/bobbers & aerators
	float splash_foam = 0.0;
	for (int i = 0; i < 8; i++) {
		vec4 rs = ripple_sources[i];
		if (rs.w > 0.001 && rs.z >= 0.0 && rs.z < 2.8) {
			float dist = length(wp - rs.xy);
			float radius = rs.z * 2.6;
			float crest = dist - radius;
			float front = exp(-abs(crest) * 11.0);
			float wake = exp(-abs(crest + 0.22) * 14.0) * smoothstep(0.15, 0.42, radius);
			splash_foam += (front + 0.32 * wake) * exp(-rs.z * 1.4) * rs.w * 0.46;
		}
	}

	// Shoreline damp scum/moss line right against concrete curb
	float wall_dist = min(pond_half_extents.x - abs(wp.x), pond_half_extents.y - abs(wp.y));
	float curb_stain = (1.0 - smoothstep(0.0, 0.65, wall_dist)) * 0.28;
	base_water = mix(base_water, vec3(0.19, 0.24, 0.10), curb_stain);

	// Reflect the same landscape used by the sky, using the disturbed water normal.
	vec3 ray = reflect(-(mat3(INV_VIEW_MATRIX) * VIEW), world_n);
	vec2 uv = vec2(0.5 + atan(ray.x, abs(ray.z) + 0.0001) / PI, clamp(0.94 - ray.y * 1.8, 0.01, 0.99));
	vec3 landscape = textureLod(panorama, uv, 4.3 - fade).rgb;
	// Approximate the two shelter reflections along the long banks.
	float bank_z = sign(ray.z) * 15.2;
	float reach = (bank_z - wp.y) / max(abs(ray.z), 0.001) * sign(ray.z);
	vec3 hit = v_world_pos + ray * reach;
	float edge = max(0.15, fwidth(hit.y));
	float shelter = 1.0 - smoothstep(0.25, 0.25 + edge, abs(hit.y - 3.65));
	float wall = 1.0 - smoothstep(1.3, 1.3 + edge, hit.y);
	float bank_mask = 1.0 - smoothstep(26.0, 28.0, abs(hit.x));
	landscape = mix(landscape, vec3(0.09,0.065,0.045), bank_mask * max(shelter, wall) * 0.72);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 final_col = base_water * 0.48 + vec3(0.009, 0.026, 0.029);
	final_col += landscape * (0.09 + 0.19 * fresnel);
	final_col = mix(final_col, vec3(0.86, 0.89, 0.76), clamp(splash_foam, 0.0, 0.78));

	ALBEDO = final_col;
	ROUGHNESS = mix(0.38, 0.32, fresnel);
	METALLIC = 0.0;
	SPECULAR = 0.095;
}
