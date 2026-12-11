shader_type spatial;
// Building facade: PBR wall texture + window grid with interior mapping (fake rooms with depth),
// reflective glass, per-window night lighting. UV is in metres: x along the wall, y up.
render_mode cull_back;

uniform sampler2D wall_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 wall_tint : source_color = vec4(1.0);
uniform float tex_scale = 0.33;
uniform float floor_h = 3.4;
uniform float bay_w = 3.0;
uniform vec2 win_size = vec2(1.7, 1.9);   // window width/height inside a bay
uniform float win_sill = 0.9;
uniform float shop_floor = 1.0;           // 1 = ground floor gets shop windows
uniform vec4 glass_tint : source_color = vec4(0.10, 0.13, 0.16, 1.0);
uniform vec4 frame_color : source_color = vec4(0.12, 0.12, 0.13, 1.0);
uniform float frame_w = 0.07;
uniform float room_depth = 4.0;
uniform float lit_ratio = 0.45;
uniform float seed = 0.0;
global uniform float night_factor;
global uniform float rain_wetness;

varying vec3 v_tan_view;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 17.13) * 43758.5453); }

void vertex() {
	vec3 vview = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz; // camera -> vertex in view space
	vec3 t = normalize((MODELVIEW_MATRIX * vec4(TANGENT, 0.0)).xyz);
	vec3 b = normalize((MODELVIEW_MATRIX * vec4(BINORMAL, 0.0)).xyz);
	vec3 n = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_tan_view = vec3(dot(vview, t), dot(vview, b), dot(vview, n));
}

void fragment() {
	vec2 uv = UV;
	vec3 albedo = texture(wall_albedo, uv * tex_scale).rgb * wall_tint.rgb;
	vec3 arm = texture(wall_arm, uv * tex_scale).rgb;
	NORMAL_MAP = texture(wall_normal, uv * tex_scale).rgb;
	float rough = mix(arm.g, 0.25, rain_wetness * 0.6);
	float metal = 0.0;
	vec3 emit = vec3(0.0);

	float fl = floor(uv.y / floor_h);
	bool shop = shop_floor > 0.5 && fl < 0.5;
	vec2 cell = vec2(fract(uv.x / bay_w) * bay_w, fract(uv.y / floor_h) * floor_h);
	vec2 wsz = shop ? vec2(bay_w - 0.35, floor_h - 0.9) : win_size;
	float sill = shop ? 0.25 : win_sill;
	vec2 lo = vec2((bay_w - wsz.x) * 0.5, sill);
	vec2 hi = lo + wsz;
	bool in_win = cell.x > lo.x && cell.x < hi.x && cell.y > lo.y && cell.y < hi.y && uv.y > 0.05;
	if (in_win) {
		vec2 wid = vec2(floor(uv.x / bay_w), fl);
		float h = hash(wid);
		vec2 local = (cell - lo) / wsz;          // 0..1 inside the window
		bool frame = cell.x - lo.x < frame_w || hi.x - cell.x < frame_w || cell.y - lo.y < frame_w || hi.y - cell.y < frame_w
			|| abs(local.x - 0.5) * wsz.x < frame_w * 0.5 || (!shop && abs(local.y - 0.62) * wsz.y < frame_w * 0.5);
		if (frame) {
			albedo = frame_color.rgb; rough = 0.45; metal = 0.6; NORMAL_MAP = vec3(0.5, 0.5, 1.0);
		} else {
			// Interior mapping: intersect the view ray with a box room behind the glass.
			vec3 dir = normalize(v_tan_view);
			dir.z = -abs(dir.z);
			vec3 pos = vec3(local * 2.0 - 1.0, 0.0);
			float depth = room_depth / max(wsz.x, 0.5) * 0.5;
			vec3 inv = 1.0 / max(abs(dir), vec3(1e-4));
			float tx = (sign(dir.x) - pos.x) * sign(dir.x) * inv.x;
			float ty = (sign(dir.y) - pos.y) * sign(dir.y) * inv.y;
			float tz = (depth + pos.z) * inv.z;
			float t = min(min(tx, ty), tz);
			vec3 hit = pos + dir * t;
			vec3 room;
			float lightv = 0.55 + 0.45 * h;
			vec3 wallc = mix(vec3(0.62, 0.58, 0.52), vec3(0.45, 0.5, 0.55), hash(wid + 3.1));
			if (t == tz) room = wallc * 0.75;                                   // back wall
			else if (t == ty) room = dir.y < 0.0 ? vec3(0.28, 0.22, 0.17) : vec3(0.8); // floor / ceiling
			else room = wallc;                                                  // side walls
			float shade = 0.55 + 0.45 * (1.0 - clamp(-hit.z / depth, 0.0, 1.0));
			bool lit = h < lit_ratio;
			float blind = step(0.8, hash(wid + 7.7)) * step(local.y, 0.35 + 0.6 * hash(wid + 9.0));
			vec3 inside = room * shade;
			if (blind > 0.5) inside = vec3(0.75, 0.72, 0.65);
			// Day: glass mostly reflects (tinted, smooth). Night: lit rooms glow.
			float day = 1.0 - night_factor;
			albedo = mix(inside * 0.35, glass_tint.rgb, 0.55 * day + 0.2);
			rough = 0.06; metal = 0.15 + 0.5 * day;
			NORMAL_MAP = vec3(0.5, 0.5, 1.0);
			if (shop) emit = inside * vec3(1.0, 0.95, 0.85) * (0.35 * day + 2.2 * night_factor);  // shops are lit all day
			else if (lit) emit = inside * vec3(1.0, 0.88, 0.7) * lightv * night_factor * 2.6;
			else emit = inside * 0.12 * day;
		}
	}
	// Ledge every floor: a darker band adds rhythm.
	float ledge = 1.0 - smoothstep(0.0, 0.12, abs(cell.y - 0.06));
	albedo *= 1.0 - ledge * 0.25;
	ALBEDO = albedo * mix(1.0, 0.7, rain_wetness);
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.5;
	EMISSION = emit;
}
