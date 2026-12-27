shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

// Mobile-Optimized PBR Character Surface Shader:
// 0 = Human Skin (subtle pores, warm subsurface wrap tint, tropical humidity sheen)
// 1 = Hair (directional strand sheen)
// 2 = Cap / Canvas Twill (woven cotton + seam micro-relief)
// 3 = Dry-Fit Athletic Jersey Fabric (hexagonal breathable mesh + collar/shoulder stitch detail)

uniform vec4 pigment : source_color = vec4(0.50, 0.26, 0.15, 1.0);
uniform int surface_kind : hint_range(0, 3) = 0;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform bool use_albedo_tex = false;
uniform sampler2D fold_normal : hint_normal, filter_linear_mipmap;
uniform bool use_fold_normal = false;
uniform float tint_mix : hint_range(0.0, 1.0) = 0.0;

varying vec3 p;

void vertex() {
	p = VERTEX;
}

void fragment() {
	float grain = fract(sin(dot(floor(p * 340.0), vec3(12.38, 42.95, 78.7))) * 4731.6);
	float fade = 1.0 - smoothstep(0.001, 0.014, length(fwidth(p)));
	float relief = (grain - 0.5) * fade;

	vec3 base_col = pigment.rgb;
	if (use_albedo_tex) {
		vec3 tex_c = texture(albedo_tex, UV).rgb;
		base_col = mix(tex_c, tex_c * pigment.rgb * 1.45, tint_mix);
	}

	float rough = 0.56;
	float spec = 0.45;
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);

	if (surface_kind == 0) {
		// Natural warm matte human skin with subtle micro-pores & soft subsurface rim (zero plastic vinyl shine!)
		float pore = (fract(sin(dot(floor(p * 620.0), vec3(41.1, 19.7, 73.3))) * 2917.0) - 0.5) * fade;
		base_col = base_col * (1.0 + 0.055 * relief + 0.035 * pore) + vec3(0.045, 0.018, 0.009) * fresnel;
		rough = 0.72 + 0.06 * relief - 0.04 * fresnel;
		spec = 0.22;
	} else if (surface_kind == 1) {
		// Hair directional strand luster
		float strand = sin(880.0 * p.x + 7.5 * sin(p.y * 18.0)) * fade;
		relief += 0.46 * strand;
		base_col = base_col * (1.0 + 0.22 * relief) + vec3(0.05, 0.045, 0.04) * fresnel * (0.6 + 0.4 * strand);
		rough = 0.58 + 0.10 * relief;
		spec = 0.58;
	} else if (surface_kind == 2) {
		// Woven twill cap/canvas texture
		float twill = sin((p.x + p.z) * 1150.0) * sin((p.x - p.z) * 940.0) * fade;
		relief += 0.24 * twill;
		base_col = base_col * (1.0 + 0.16 * relief);
		rough = 0.82 + 0.08 * relief;
		spec = 0.28;
	} else {
		// Breathable Dry-Fit Tournament Jersey Micro-Mesh + Shoulder/Collar Double-Stitch Trim
		float mesh_u = sin(p.x * 1350.0) * sin(p.z * 1350.0);
		float mesh_v = sin((p.x + p.y) * 920.0) * cos((p.z - p.y) * 920.0);
		float weave = (mesh_u * 0.6 + mesh_v * 0.4) * fade;
		float stitch_band = exp(-abs(p.z - 1.438) * 180.0) + exp(-abs(p.z - 1.032) * 180.0);
		float stitch_dash = step(0.15, sin(p.x * 380.0)) * clamp(stitch_band, 0.0, 1.0);
		base_col = base_col * (1.0 + 0.08 * weave) + vec3(0.14, 0.14, 0.15) * stitch_dash * 0.45;
		base_col += vec3(0.04, 0.045, 0.05) * fresnel; // Soft athletic microfiber rim
		rough = 0.72 + 0.07 * weave - 0.06 * fresnel;
		spec = 0.36;
		if (use_fold_normal) {
			NORMAL_MAP = texture(fold_normal, UV).rgb;
			NORMAL_MAP_DEPTH = 0.72;
		}
	}

	ALBEDO = clamp(base_col, vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(rough, 0.18, 0.96);
	SPECULAR = spec;
}
