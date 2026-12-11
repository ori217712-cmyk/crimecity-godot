shader_type spatial;
// Three signal lamps in one mesh. COLOR.r marks the lamp: 0 red, 0.5 amber, 1 green.
// state (one material per state): 0 green, 1 yellow, 2 red (same coding as TrafficLights.state_at).
uniform int state = 2;

void fragment() {
	float idx = COLOR.r;
	vec3 base;
	vec3 glow;
	int lamp;
	if (idx < 0.25) { base = vec3(0.3, 0.02, 0.02); glow = vec3(1.0, 0.08, 0.05); lamp = 2; }
	else if (idx < 0.75) { base = vec3(0.3, 0.2, 0.0); glow = vec3(1.0, 0.65, 0.05); lamp = 1; }
	else { base = vec3(0.02, 0.25, 0.05); glow = vec3(0.1, 1.0, 0.35); lamp = 0; }
	ALBEDO = base;
	ROUGHNESS = 0.3;
	EMISSION = (lamp == state) ? glow * 4.0 : vec3(0.0);
}
