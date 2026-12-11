shader_type spatial;
// Asphalt with painted markings. UV.x = metres across the road (0 = centre), UV.y = metres along it.
uniform sampler2D asphalt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tex_scale = 0.2;
uniform float half_width = 7.0;
uniform float lane_w = 3.5;
uniform float lanes_per_dir = 2.0;
uniform float markings = 1.0;       // 0 for junction boxes
uniform float crosswalk = 0.0;      // 1 = zebra stripes along UV.y
global uniform float rain_wetness;

float box(float x, float a, float b) { return step(a, x) * step(x, b); }

void fragment() {
	vec2 wuv = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xz; // world-space texture lookup: no seams between pieces
	vec3 alb = texture(asphalt_albedo, wuv * tex_scale).rgb;
	vec3 arm = texture(asphalt_arm, wuv * tex_scale).rgb;
	NORMAL_MAP = texture(asphalt_normal, wuv * tex_scale).rgb;
	float rough = arm.g;
	float paint = 0.0;
	vec3 paint_col = vec3(0.92);
	float x = UV.x, y = UV.y;
	if (markings > 0.5) {
		// double yellow centre line
		float ax = abs(x);
		if (box(ax, 0.08, 0.20) > 0.5) { paint = 1.0; paint_col = vec3(0.95, 0.72, 0.12); }
		// dashed lane dividers
		for (float i = 1.0; i < 4.0; i += 1.0) {
			if (i >= lanes_per_dir) break;
			float lx = i * lane_w;
			paint = max(paint, box(ax, lx - 0.07, lx + 0.07) * step(fract(y / 9.0), 0.33));
		}
		// solid edge lines
		paint = max(paint, box(ax, half_width - 0.45, half_width - 0.3));
	}
	if (crosswalk > 0.5) {
		paint = max(paint, step(fract(x / 1.0), 0.5) * box(abs(y), 0.0, 1.6));
	}
	// Worn paint: break up with the asphalt texture.
	paint *= smoothstep(0.08, 0.3, alb.r + 0.15);
	vec3 col = mix(alb * 0.85, paint_col, paint * 0.9);
	float wet = rain_wetness * (0.6 + 0.4 * smoothstep(0.35, 0.6, texture(asphalt_arm, wuv * 0.03).g));
	ALBEDO = col * mix(1.0, 0.55, wet);
	ROUGHNESS = mix(mix(rough, 0.5, paint), 0.06, wet);
	SPECULAR = 0.5;
}
