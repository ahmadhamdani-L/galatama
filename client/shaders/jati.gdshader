shader_type spatial;
varying vec3 pos;
void vertex() {
	pos = VERTEX;
}
void fragment() {
	float grain = pos.z + 0.003 * sin(pos.x * 12.0 + pos.z * 38.0) + 0.001 * cos(pos.x * 36.0);
	float streak = sin(grain * 470.0 + 2.0 * cos(grain * 83.0)) * 0.08 + sin(grain * 1420.0) * 0.05;
	float plank = fract((pos.z + 0.045) * 6.0);
	float join = smoothstep(0.0, 0.014, min(plank, 1.0 - plank));
	ALBEDO = vec3(0.27,0.102,0.038) * (0.65 + streak + 0.14 * cos(grain * 77.0)) * mix(0.26, 1.0, join);
	ROUGHNESS = 0.64;
}
