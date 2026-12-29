shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

// Authentic Indonesian Galatama Empang Water Shader (Mobile GLES3 / Vulkan Optimized)
// Analytical wave gradients + unified single-pass ripple slope & foam loop
// (eliminates 3x finite-difference water_height evaluations for high mobile FPS).

uniform vec3 shallow_murky_color : source_color = vec3(0.28, 0.30, 0.12);
uniform vec3 mid_turbid_color : source_color = vec3(0.16, 0.25, 0.09);
uniform vec3 deep_trench_color : source_color = vec3(0.08, 0.16, 0.06);
uniform sampler2D panorama : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 pond_half_extents = vec2(28.0, 12.0);
uniform vec2 wind_direction = vec2(0.85, 0.35);
uniform float wind_speed : hint_range(0.1, 6.0) = 1.8;
uniform float turbidity : hint_range(0.1, 1.0) = 0.74;
uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform vec2 aerator_a = vec2(-13.5, 0.0);
uniform vec2 aerator_b = vec2(13.5, 0.0);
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

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (quality_tier >= 1) {
		vec2 wp = v_world_pos.xz;
		vec2 wdir = normalize(wind_direction + vec2(0.001));
		vec2 pdir = vec2(-wdir.y, wdir.x);
		float t = TIME;
		float drift = sin(dot(wp, pdir) * 0.53 + t * 0.21);
		float w1 = sin(dot(wp, wdir) * 2.1 + drift * 1.35 - t * (1.2 + wind_speed * 0.45)) * 0.018;
		float w2 = cos(dot(wp, pdir) * 1.45 + dot(wp, wdir) * 0.9 - t * 1.05) * 0.012;
		VERTEX.y += (w1 + w2) * 0.55;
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
	vec3 base_water = mix(shallow_murky_color, mid_turbid_color, clamp(depth_factor * 0.80 + sediment * 0.28, 0.0, 1.0));
	base_water = mix(base_water, deep_trench_color, smoothstep(0.42, 1.0, depth_factor) * (0.58 + 0.28 * turbidity));
	if (quality_tier >= 1) {
		float algae_patch = value_noise(wp * 0.68 - vec2(t * 0.015, t * 0.022));
		base_water += vec3(0.028, 0.036, 0.010) * (algae_patch - 0.5);
	}

	// Analytical wave surface gradient (replaces 3x finite-difference calls for ~3x faster mobile fragment shading)
	vec2 wdir = normalize(wind_direction + vec2(0.001));
	vec2 pdir = vec2(-wdir.y, wdir.x);
	float drift_arg = dot(wp, pdir) * 0.53 + t * 0.21;
	float drift = sin(drift_arg);
	float d_drift = cos(drift_arg) * 0.53;
	float ph1 = dot(wp, wdir) * 2.1 + drift * 1.35 - t * (1.2 + wind_speed * 0.45);
	float ph2 = dot(wp, pdir) * 1.45 + dot(wp, wdir) * 0.9 - t * 1.05;
	vec2 grad = cos(ph1) * 0.018 * (wdir * 2.1 + pdir * (1.35 * d_drift))
	          - sin(ph2) * 0.012 * (pdir * 1.45 + wdir * 0.9);

	float fade = 1.0 - smoothstep(5.0, 24.0, length(VERTEX));
	if (quality_tier >= 1 && fade > 0.01) {
		float chop_a = value_noise(wp * vec2(4.2, 9.5) + vec2(t * 0.55, t * 0.85)) - 0.5;
		float chop_b = value_noise(wp * vec2(7.0, 5.2) - vec2(t * 0.45, -t * 0.65)) - 0.5;
		grad += vec2(chop_a * 0.14, chop_b * 0.18) * fade;
	}

	// Single unified ripple pass: computes BOTH wave normal slope AND concentric splash foam!
	float splash_foam = 0.0;
	int max_ripples = (quality_tier == 0) ? 4 : ((quality_tier == 1) ? 6 : 8);
	for (int i = 0; i < 8; i++) {
		if (i >= max_ripples) {
			break;
		}
		vec4 rs = ripple_sources[i];
		if (rs.w > 0.001 && rs.z >= 0.0 && rs.z < 3.0) {
			vec2 diff = wp - rs.xy;
			float dist = length(diff);
			float radius = rs.z * 2.6;
			float crest = dist - radius;
			if (abs(crest) < 1.35) {
				float decay = exp(-rs.z * 1.15) * rs.w;
				float band = exp(-abs(crest) * 3.4) * exp(-dist * 0.35);
				vec2 rdir = diff / max(dist, 0.001);
				grad += rdir * (cos(crest * 18.0) * 18.0 * 0.022 * band * decay);
				float front = exp(-abs(crest) * 11.0);
				float wake = exp(-abs(crest + 0.22) * 14.0) * smoothstep(0.15, 0.42, radius);
				splash_foam += (front + 0.32 * wake) * exp(-rs.z * 1.4) * rs.w * 0.46;
			}
		}
	}

	vec3 world_n = normalize(vec3(-grad.x * 0.55, 1.0, -grad.y * 0.55));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	// Refracted underwater depth caustics & shallow basin color shift
	if (quality_tier >= 1 && night_factor < 0.88) {
		float shallow_vis = (1.0 - smoothstep(0.06, 0.76, depth_factor)) * (1.0 - turbidity * 0.42) * (1.0 - night_factor);
		if (shallow_vis > 0.02) {
			vec2 ref_uv = wp * 1.38 + world_n.xz * 0.42;
			float c1 = value_noise(ref_uv + vec2(t * 0.30, -t * 0.22));
			float c2 = value_noise(ref_uv * 1.65 - vec2(t * 0.24, t * 0.28));
			float caustic = pow(clamp(1.0 - abs(c1 - c2) * 3.6, 0.0, 1.0), 3.0);
			base_water += vec3(0.15, 0.19, 0.09) * caustic * shallow_vis * (1.0 - rain_intensity * 0.65);
			base_water = mix(base_water, base_water * vec3(1.12, 1.16, 1.04), shallow_vis * 0.32);
		}
	}

	// Shoreline damp scum/moss line + wet capillary meniscus right against concrete curb
	float wall_dist = min(pond_half_extents.x - abs(wp.x), pond_half_extents.y - abs(wp.y));
	if (wall_dist < 0.85) {
		float curb_stain = (1.0 - smoothstep(0.0, 0.78, wall_dist)) * 0.34;
		base_water = mix(base_water, vec3(0.15, 0.21, 0.08), curb_stain);
		float meniscus_noise = value_noise(wp * 3.8 + vec2(t * 0.45, -t * 0.35));
		float shore_meniscus = (1.0 - smoothstep(0.0, 0.14 + meniscus_noise * 0.08, wall_dist)) * (0.34 + 0.24 * meniscus_noise);
		splash_foam += shore_meniscus;
	}

	// Continuous oxygenated whitewater wake & churn around both floating Kincir Air Aerators
	float d_aer = min(length((wp - aerator_a) * vec2(0.75, 1.15)), length((wp - aerator_b) * vec2(0.75, 1.15)));
	if (d_aer < 2.9) {
		float churn = value_noise(wp * 4.6 - vec2(0.0, t * 3.4)) * value_noise(wp * 8.2 + vec2(t * 2.1, 0.0));
		float aer_wake = (1.0 - smoothstep(0.35, 2.85, d_aer)) * (0.36 + 0.72 * churn);
		splash_foam += aer_wake;
	}

	// Procedural raindrop micro-rings during Hujan Rintik
	if (rain_intensity > 0.02) {
		vec2 rcell = floor(wp * 3.6);
		vec2 rlocal = fract(wp * 3.6) - vec2(0.5);
		float rseed = hash21(rcell);
		float rage = fract(t * (1.35 + rseed * 0.6) + rseed * 7.13);
		float rrad = rage * 0.46;
		float rring = exp(-abs(length(rlocal) - rrad) * 28.0) * (1.0 - rage);
		splash_foam += rring * rain_intensity * 0.32;
	}

	// Reflect the sky/landscape panorama using the disturbed water normal
	vec3 view_world = mat3(INV_VIEW_MATRIX) * VIEW;
	vec3 ray = reflect(-view_world, world_n);
	vec2 uv = vec2(0.5 + atan(ray.x, abs(ray.z) + 0.0001) / PI, clamp(0.94 - ray.y * 1.8, 0.01, 0.99));
	vec3 landscape = textureLod(panorama, uv, 4.3 - fade).rgb;
	// Approximate the two shelter reflections along the long banks
	float bank_z = sign(ray.z) * 15.2;
	float reach = (bank_z - wp.y) / max(abs(ray.z), 0.001) * sign(ray.z);
	vec3 hit = v_world_pos + ray * reach;
	float edge = max(0.15, fwidth(hit.y));
	float shelter = 1.0 - smoothstep(0.25, 0.25 + edge, abs(hit.y - 3.65));
	float wall = 1.0 - smoothstep(1.3, 1.3 + edge, hit.y);
	float bank_mask = 1.0 - smoothstep(26.0, 28.0, abs(hit.x));
	landscape = mix(landscape, vec3(0.09, 0.065, 0.045), bank_mask * max(shelter, wall) * 0.72);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 eff_landscape = mix(landscape, landscape * vec3(0.09, 0.12, 0.20), night_factor);

	vec3 final_col = base_water * mix(0.50, 0.16, night_factor) + vec3(0.010, 0.028, 0.032) * (1.0 - 0.55 * night_factor);
	final_col += eff_landscape * (0.10 + 0.24 * fresnel);
	float sun_glint = pow(clamp(dot(reflect(-normalize(vec3(0.55, 0.72, 0.42)), world_n), normalize(view_world)), 0.0, 1.0), 48.0);
	final_col += vec3(1.0, 0.94, 0.80) * sun_glint * (1.0 - night_factor) * (1.0 - rain_intensity * 0.8) * 0.26;

	if (night_factor > 0.05) {
		float lamp_repeat = 0.5 + 0.5 * cos(wp.x * (6.283185 / 9.0));
		float bank_glow = exp(-max(0.0, 12.0 - abs(wp.y)) * 0.28);
		float ripple_glint = clamp(world_n.x * 3.5 + world_n.z * 3.5 + 0.55, 0.0, 1.4);
		vec3 lamp_col = vec3(1.0, 0.78, 0.36) * lamp_repeat * bank_glow * ripple_glint * (0.28 + 0.35 * fresnel);
		final_col += lamp_col * night_factor;
	}

	vec3 foam_tint = mix(vec3(0.86, 0.89, 0.76), vec3(0.42, 0.50, 0.54), night_factor * 0.72);
	final_col = mix(final_col, foam_tint, clamp(splash_foam, 0.0, 0.78));

	ALBEDO = final_col;
	ROUGHNESS = mix(0.32, 0.20, fresnel);
	METALLIC = 0.0;
	SPECULAR = 0.16;
}
