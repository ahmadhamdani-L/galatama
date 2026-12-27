shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Wind-driven Indonesian Flag & Tournament Banner Cloth Shader (Mobile Optimized)
// Pivots cleanly along the pole edge (pin_x) and ripples progressively toward the free edge.

uniform vec3 albedo_tint : source_color = vec3(1.0, 1.0, 1.0);
uniform float wind_speed : hint_range(0.2, 6.0) = 1.8;
uniform float pin_x = 0.02;
uniform float cloth_span = 1.55;
uniform float wave_amp = 0.085;
uniform float roughness_val : hint_range(0.2, 1.0) = 0.64;

void vertex() {
	float free_factor = clamp((VERTEX.x - pin_x) / max(0.1, cloth_span), 0.0, 1.0);
	float t = TIME * (2.6 + wind_speed * 1.45);
	float primary = sin(VERTEX.x * 4.4 - t + VERTEX.y * 1.6);
	float secondary = cos(VERTEX.x * 8.2 - t * 1.35 - VERTEX.y * 2.4) * 0.35;
	float gust = 0.72 + 0.28 * sin(TIME * 0.95);
	float disp = (primary + secondary) * wave_amp * free_factor * free_factor * (0.55 + wind_speed * 0.25) * gust;
	VERTEX.z += disp;
	VERTEX.y += sin(VERTEX.x * 3.1 - t * 0.85) * wave_amp * 0.22 * free_factor;
}

void fragment() {
	ALBEDO = albedo_tint;
	ROUGHNESS = roughness_val;
	METALLIC = 0.0;
}
