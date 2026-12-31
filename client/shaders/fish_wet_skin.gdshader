shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

// Lifelike Wet Freshwater Fish Skin & Fin-Ray Shader for GALATAMA INDONESIA ONLINE.
// Maps anatomical countershading, Clarias catfish marbling, lateral line pores,
// Cyprinus carp overlapping metallic scales, fin rays, and wet mucus clearcoat highlights.

uniform int species_kind : hint_range(0, 4) = 0; // 0 = Lele, 1 = Ikan Mas, 2 = Fin Rays, 3 = Patin Jambal, 4 = Bawal Merah
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform bool use_albedo_tex = false;
uniform vec3 primary_tint : source_color = vec3(0.24, 0.25, 0.18);
uniform vec3 secondary_tint : source_color = vec3(0.42, 0.36, 0.24);
uniform vec3 belly_tint : source_color = vec3(0.85, 0.81, 0.73);
uniform float wetness : hint_range(0.0, 1.0) = 0.92;
uniform float breath_rate : hint_range(0.5, 6.0) = 2.6;
uniform float thrash_intensity : hint_range(0.0, 1.0) = 0.25;

varying vec3 v_local_pos;
varying vec3 v_local_nrm;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise2(p);
		p = p * 2.07 + vec2(13.1, 7.7);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_local_pos = VERTEX;
	v_local_nrm = normalize(NORMAL);

	// Biological anatomical micro-animation (#13 jaw/gill breathing & #14 independent pectoral/dorsal fin flutter):
	float body_u = clamp((-VERTEX.z + 0.03) / 1.06, 0.0, 1.0);
	float breath_ph = TIME * breath_rate * (1.0 + thrash_intensity * 0.9);
	float breath_wave = 0.5 + 0.5 * sin(breath_ph);

	if (species_kind == 2) {
		// Independent pectoral, dorsal, and caudal fin membrane flutter!
		float dist_from_spine = clamp((abs(VERTEX.x) + max(0.0, abs(VERTEX.y) - 0.04)) * 6.5, 0.0, 1.0);
		float fin_freq = 7.5 + thrash_intensity * 10.0;
		float fin_wave = sin(TIME * fin_freq + VERTEX.z * 16.0 + sign(VERTEX.x) * 1.4);
		VERTEX.x += fin_wave * 0.011 * dist_from_spine * (0.45 + thrash_intensity * 0.85);
		VERTEX.y += cos(TIME * fin_freq * 0.85 + VERTEX.z * 12.0) * 0.006 * dist_from_spine * (0.40 + thrash_intensity * 0.70);
	} else {
		// 1. Rhythmic lower-jaw mouth opening & closing near snout (body_u < 0.11, ventral half)
		float jaw_mask = (1.0 - smoothstep(0.0, 0.11, body_u)) * smoothstep(0.015, -0.025, VERTEX.y);
		VERTEX.y -= jaw_mask * breath_wave * (0.0085 + 0.006 * thrash_intensity);
		VERTEX.z += jaw_mask * breath_wave * 0.003;

		// 2. Rhythmic gill-cover (operculum) lateral breathing flare around body_u ~ 0.15..0.24
		float gill_mask = exp(-pow((body_u - 0.19) * 20.0, 2.0)) * smoothstep(0.035, 0.09, abs(VERTEX.x));
		float gill_pulse = 0.5 + 0.5 * sin(breath_ph - 0.75);
		VERTEX.x += sign(VERTEX.x) * gill_mask * gill_pulse * (0.0075 + 0.005 * thrash_intensity);
	}
}

void fragment() {
	// Godot glTF local axes: +Y is dorsal (up), -Y is ventral (belly),
	// Nose is near Z ~ +0.02, tail tip is near Z ~ -1.04, +/-X are left/right flanks.
	float body_u = clamp((-v_local_pos.z + 0.03) / 1.06, 0.0, 1.0);
	float up_dot = clamp(v_local_nrm.y, -1.0, 1.0);
	float side_amt = clamp(abs(v_local_nrm.x), 0.0, 1.0);

	vec3 col = primary_tint;
	float rough = mix(0.36, 0.13, wetness);
	float metal = 0.04;
	vec3 n_perturb = vec3(0.0);

	if (use_albedo_tex) {
		// Photorealistic UV-projected species albedo texture blended with biological micro-relief & wet Fresnel!
		vec3 tex_col = texture(albedo_tex, UV).rgb;
		col = tex_col;
		if (species_kind == 2) {
			// Translucent rayed fin membrane relief
			float ray_coord = (v_local_pos.z * 210.0) + (v_local_pos.y * 120.0);
			float rays = 0.5 + 0.5 * sin(ray_coord);
			// The flank photo is stretched at fin tips. Retain each model's fin pigment.
			col = mix(col, primary_tint * 0.4, 0.68) * (0.78 + 0.27 * rays);
			n_perturb = vec3(cos(ray_coord) * 0.055, 0.0, 0.0);
			rough = 0.42;
			metal = 0.08;
		} else if (species_kind == 1) {
			// Golden Carp overlapping metallic scale micro-bump
			vec2 sc_uv = vec2(body_u * 36.0, (v_local_pos.y + 0.18) * 40.0);
			sc_uv.x += mod(floor(sc_uv.y), 2.0) * 0.5;
			vec2 sc_f = fract(sc_uv) - vec2(0.5);
			float head_smooth = smoothstep(0.18, 0.25, body_u);
			n_perturb = vec3(sc_f.x, sc_f.y, 0.0) * (0.22 * head_smooth);
			metal = 0.24 * head_smooth;
			rough = mix(0.28, 0.14, wetness);
		} else if (species_kind == 3) {
			// Iridescent chrome-silver Patin Jambal (scaleless metallic sheen)
			metal = 0.32 * (1.0 - smoothstep(0.25, 0.72, up_dot) * 0.5);
			rough = mix(0.22, 0.10, wetness);
		} else if (species_kind == 4) {
			// Bawal Merah fine silvery micro-scales + vivid crimson belly
			vec2 b_uv = vec2(body_u * 46.0, (v_local_pos.y + 0.22) * 50.0);
			b_uv.x += mod(floor(b_uv.y), 2.0) * 0.5;
			vec2 b_f = fract(b_uv) - vec2(0.5);
			float head_smooth = smoothstep(0.17, 0.23, body_u);
			n_perturb = vec3(b_f.x, b_f.y, 0.0) * (0.16 * head_smooth);
			metal = 0.22 * smoothstep(-0.08, 0.14, v_local_pos.y);
			rough = mix(0.26, 0.13, wetness);
		} else {
			// Clarias Lele smooth wet marbled mucus skin
			vec2 skin_uv = vec2(body_u * 10.5, v_local_pos.y * 16.0);
			float p1 = noise2(skin_uv * 6.5);
			float p2 = noise2((skin_uv + vec2(0.03, 0.0)) * 6.5);
			float p3 = noise2((skin_uv + vec2(0.0, 0.03)) * 6.5);
			n_perturb = vec3(p1 - p2, p1 - p3, 0.0) * 0.26;
			metal = 0.08;
			rough = mix(0.24, 0.10, wetness);
		}
	} else if (species_kind == 0) {
		// === CLARIAS GARIEPINUS (LELE SANGKURIANG / BABON GALATAMA) ===
		vec2 skin_uv = vec2(body_u * 10.5, v_local_pos.y * 16.0 + abs(v_local_pos.x) * 7.0);
		float mottle_a = fbm(skin_uv);
		float mottle_b = noise2(skin_uv * 2.8 + vec2(4.2, -1.8));
		float blotch = smoothstep(0.30, 0.68, mottle_a * 0.68 + mottle_b * 0.38);

		// Authentic dark charcoal-olive marbled Clarias dorsal back + mottled bronze-grey flanks + pale belly ONLY below!
		vec3 dorsal_dark = primary_tint * (0.48 + 0.30 * mottle_b);
		vec3 flank_marble = mix(primary_tint * 0.68, secondary_tint * 0.92, blotch);
		float dorsal_mask = smoothstep(-0.04, 0.48, up_dot);
		float belly_mask = smoothstep(-0.22, -0.72, up_dot) * (1.0 - smoothstep(0.65, 0.94, body_u) * 0.65);

		col = mix(flank_marble, dorsal_dark, dorsal_mask);
		col = mix(col, belly_tint * 0.84, belly_mask);

		// Subtle fleshy rosy lip & gill-plate margin near head
		float snout_mask = (1.0 - smoothstep(0.0, 0.075, body_u)) * (1.0 - dorsal_mask * 0.72);
		col = mix(col, vec3(0.34, 0.22, 0.20), snout_mask * 0.48);
		float operculum = exp(-pow((body_u - 0.19) * 28.0, 2.0)) * side_amt;
		col *= (1.0 - operculum * 0.42);

		// Distinct anatomical Lateral Line ("Gurat Sisi") + fine sensory pores along mid-flank
		float lat_y = 0.012 - body_u * 0.010;
		float lat_dist = abs(v_local_pos.y - lat_y);
		float lat_band = exp(-lat_dist * 145.0) * smoothstep(0.18, 0.24, body_u) * (1.0 - smoothstep(0.88, 0.96, body_u)) * side_amt;
		float pores = step(0.68, sin(body_u * 210.0));
		col = mix(col, mix(col * 0.60, belly_tint * 0.66, pores * 0.48), lat_band * 0.72);

		// Fine wet catfish skin micro-bump
		float p1 = noise2(skin_uv * 6.5);
		float p2 = noise2((skin_uv + vec2(0.03, 0.0)) * 6.5);
		float p3 = noise2((skin_uv + vec2(0.0, 0.03)) * 6.5);
		n_perturb = vec3(p1 - p2, p1 - p3, 0.0) * 0.36;
		metal = 0.08;
		rough = mix(0.28, 0.11, wetness);
	} else if (species_kind == 1) {
		// === CYPRINUS CARPIO (IKAN MAS INDUKAN / BAWAL) ===
		// Fine organic imbricated overlapping fish scales (no chunky pillows!)
		vec2 sc_uv = vec2(body_u * 38.0, (v_local_pos.y + 0.18) * 44.0);
		sc_uv.x += mod(floor(sc_uv.y), 2.0) * 0.5;
		vec2 sc_f = fract(sc_uv) - vec2(0.5);
		float scale_arc = length(sc_f * vec2(1.08, 0.96));
		float scale_groove = smoothstep(0.40, 0.52, scale_arc);
		float scale_cup = clamp(1.0 - scale_arc * 1.15, 0.0, 1.0);
		float head_smooth = smoothstep(0.18, 0.25, body_u);
		float mottle = fbm(vec2(body_u * 7.0, v_local_pos.y * 9.0));

		float dorsal_mask = smoothstep(0.05, 0.68, up_dot);
		float belly_mask = smoothstep(-0.10, -0.68, up_dot);
		vec3 bronze_flank = mix(secondary_tint * 0.76, secondary_tint * 1.02, scale_cup * 0.55 + mottle * 0.35);
		// Subtle dark crescent shadow at each scale edge — photorealistic carp shimmer!
		bronze_flank *= (1.0 - scale_groove * 0.34 * head_smooth);
		// Dark dusky gill operculum crease
		float gill_arc = exp(-pow((body_u - 0.19) * 26.0, 2.0)) * side_amt;
		bronze_flank *= (1.0 - gill_arc * 0.38);

		col = mix(bronze_flank, primary_tint * (0.72 + 0.20 * mottle), dorsal_mask * 0.85);
		col = mix(col, belly_tint * 0.82, belly_mask * 0.82);
		n_perturb = vec3(sc_f.x, sc_f.y, 0.0) * (0.28 * head_smooth);
		metal = 0.20 + 0.12 * (1.0 - scale_groove) * head_smooth;
		rough = mix(0.30, 0.14, wetness);
	} else if (species_kind == 3) {
		// === PANGASIUS DJAMBAL (PATIN JAMBAL — IRIDESCENT SILVERY SHARK-CATFISH, ZERO SCALES) ===
		vec2 p_uv = vec2(body_u * 6.5, v_local_pos.y * 10.0);
		float sheen_var = fbm(p_uv);
		float dorsal_mask = smoothstep(0.06, 0.64, up_dot);
		float belly_mask = smoothstep(-0.04, -0.52, up_dot);
		// Sleek metallic blue-slate back -> bright chrome-silver flank -> pearl-white belly
		vec3 dorsal_blue = primary_tint * (0.85 + 0.22 * sheen_var);
		vec3 silver_flank = secondary_tint * (0.94 + 0.14 * sheen_var);
		col = mix(silver_flank, dorsal_blue, dorsal_mask * 0.88);
		col = mix(col, belly_tint, belly_mask * 0.90);
		// Signature subtle dark-silver lateral stripe & operculum crease
		float lat_stripe = exp(-abs(v_local_pos.y - 0.008) * 95.0) * smoothstep(0.16, 0.24, body_u) * side_amt;
		col = mix(col, primary_tint * 0.78, lat_stripe * 0.42);
		float gill_arc = exp(-pow((body_u - 0.18) * 26.0, 2.0)) * side_amt;
		col *= (1.0 - gill_arc * 0.28);
		metal = 0.34 * (1.0 - dorsal_mask * 0.45);
		rough = mix(0.24, 0.10, wetness);
	} else if (species_kind == 4) {
		// === PIARACTUS BRACHYPOMUS (BAWAL MERAH MONSTER — SLATE-SILVER BACK + CRIMSON BELLY) ===
		vec2 b_uv = vec2(body_u * 48.0, (v_local_pos.y + 0.22) * 52.0);
		b_uv.x += mod(floor(b_uv.y), 2.0) * 0.5;
		vec2 b_f = fract(b_uv) - vec2(0.5);
		float micro_scale = smoothstep(0.42, 0.54, length(b_f));
		float head_smooth = smoothstep(0.17, 0.23, body_u);
		float dorsal_mask = smoothstep(0.08, 0.65, up_dot);
		// Vivid red-orange crimson throat, breast & lower belly (classic Bawal Merah!)
		float crimson_zone = smoothstep(0.03, -0.14, v_local_pos.y) * (1.0 - smoothstep(0.56, 0.82, body_u) * 0.65);
		float throat_flush = smoothstep(0.01, -0.11, v_local_pos.y) * (1.0 - smoothstep(0.10, 0.48, body_u));
		vec3 upper_silver = mix(secondary_tint, primary_tint, dorsal_mask * 0.82);
		upper_silver *= (1.0 - micro_scale * 0.20 * head_smooth);
		vec3 crimson_belly = mix(vec3(0.84, 0.20, 0.10), vec3(0.96, 0.34, 0.12), throat_flush);
		col = mix(upper_silver, crimson_belly, clamp(crimson_zone * 0.92 + throat_flush * 0.45, 0.0, 1.0));
		float gill_arc = exp(-pow((body_u - 0.18) * 24.0, 2.0)) * side_amt;
		col *= (1.0 - gill_arc * 0.34);
		n_perturb = vec3(b_f.x, b_f.y, 0.0) * (0.20 * head_smooth);
		metal = 0.24 * (1.0 - crimson_zone * 0.65);
		rough = mix(0.28, 0.13, wetness);
	} else {
		// === FIN MEMBRANE WITH FINE TRANSLUCENT CARTILAGINOUS FIN RAYS ===
		float ray_coord = (v_local_pos.z * 210.0) + (v_local_pos.y * 120.0);
		float rays = 0.5 + 0.5 * sin(ray_coord);
		float ray_ridge = smoothstep(0.25, 0.90, rays);
		col = mix(primary_tint * 0.68, secondary_tint * 0.86, ray_ridge * 0.45);
		// Naturally darker outer fin margin
		float edge_dark = smoothstep(0.055, 0.115, abs(v_local_pos.y)) + smoothstep(0.94, 1.04, body_u) * 0.5;
		col *= (1.0 - clamp(edge_dark, 0.0, 0.55) * 0.42);
		n_perturb = vec3(cos(ray_coord) * 0.16, 0.0, 0.0);
		rough = 0.26;
	}

	NORMAL = normalize(NORMAL + n_perturb);
	// Wet mucus Fresnel sheen so fish silhouette & curvature gleam naturally without washing out pigment!
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.6);
	col += vec3(0.09, 0.12, 0.11) * fresnel * wetness;

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(rough - fresnel * 0.05, 0.09, 0.65);
	METALLIC = metal;
	SPECULAR = 0.58;
}
