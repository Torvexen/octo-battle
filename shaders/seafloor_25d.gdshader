shader_type canvas_item;
// Native-resolution 2.5D perspective floor projection from each arena's intact painted bg_*.jpg.
// Zero double-warping, zero cross-fade ghosting, zero vertical smearing.
// Horizon row (world_y == horizon_y) moves at exact depth_back (0.42x) matching the backdrop,
// combat line (world_y == Fighter.FLOOR_Y) locks 1:1 to 1.00x, and bottom edge reaches depth_bottom (1.26x).

uniform sampler2D floor_tex : filter_linear;
uniform float cam_x = 640.0;
uniform float plane_left = -440.0;
uniform float world_width = 2160.0;
uniform float plane_top = 532.0;
uniform float plane_height = 380.0;
uniform float bg_left = -140.0;
uniform float bg_w = 1560.0;
uniform float horizon_y = 536.0;
uniform float floor_span_h = 200.0;
uniform float floor_v0 = 0.745;
uniform float depth_back = 0.42;
uniform float depth_bottom = 1.26;
uniform float depth_exp = 0.26;
uniform float time = 0.0;
uniform float climax_heat : hint_range(0.0, 1.0) = 0.0;
uniform vec4 caustic_color : source_color = vec4(0.76, 0.99, 1.0, 1.0);
uniform float caustic_strength : hint_range(0.0, 1.0) = 0.24;
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float low_gpu = 0.0;

float caustic_web(vec2 p, float t) {
	float w1 = sin(p.x * 1.45 + t * 1.15 + sin(p.y * 1.55 - t * 0.85));
	float w2 = cos(p.y * 1.75 - t * 0.95 + cos(p.x * 1.25 + t * 1.05));
	float w3 = sin((p.x + p.y) * 1.15 + t * 0.72);
	float v = abs(w1 + w2 + w3) * 0.333;
	return pow(clamp(1.0 - v, 0.0, 1.0), 4.2);
}

void fragment() {
	float world_x = plane_left + UV.x * world_width;
	float world_y = plane_top + UV.y * plane_height;

	// Smooth perspective parallax speed: 0.42x at horizon -> 1.00x at FLOOR_Y -> 1.26x at bottom
	float u_depth = clamp((world_y - horizon_y) / max(720.0 - horizon_y, 60.0), 0.0, 1.35);
	float depth_k = depth_back + (depth_bottom - depth_back) * pow(u_depth, depth_exp);

	// Distortion-free horizontal parallax shift (screen motion = -depth_k * dx)
	float dx = cam_x - 640.0;
	float tex_world_x = world_x - (1.0 - depth_k) * dx;

	// Seamless mirrored horizontal UV matching _layer_back
	float u_raw = (tex_world_x - bg_left) / max(bg_w, 1.0);
	float tex_u = clamp(1.0 - abs(mod(u_raw, 2.0) - 1.0), 0.002, 0.998);

	// 1:1 linear native vertical sampling (no vertical stretching or smearing!)
	float v_lin = max((world_y - horizon_y) / max(floor_span_h, 40.0), 0.0);
	float v_norm = 1.0 - abs(mod(v_lin, 2.0) - 1.0);
	float tex_v = mix(floor_v0, 0.996, v_norm);

	vec3 col = texture(floor_tex, vec2(tex_u, tex_v)).rgb * tint_color.rgb;

	// Subtle crisp animated underwater caustics projected onto the floor plane
	vec2 cp = vec2(tex_world_x / 118.0, (v_lin * 220.0) / 118.0);
	float caustics = 0.0;
	if (low_gpu > 0.5) {
		float w = sin(cp.x * 1.45 + time * 0.95) * cos(cp.y * 1.60 - time * 0.80);
		caustics = clamp(pow(w * 0.5 + 0.5, 3.2), 0.0, 1.0);
	} else {
		float c1 = caustic_web(cp + vec2(time * 0.14, -time * 0.10), time * 0.85);
		float c2 = caustic_web(cp * 1.40 + vec2(-time * 0.11, time * 0.12), time * 1.02 + 1.9);
		caustics = clamp((c1 + c2 * 0.82) * 0.62, 0.0, 1.0);
	}
	float c_mask = smoothstep(0.0, 0.16, v_lin) * (1.0 - smoothstep(0.84, 1.0, v_lin) * 0.25);
	col += caustic_color.rgb * (caustics * caustic_strength * c_mask * (1.0 + climax_heat * 0.20));

	// Gentle bottom vignette for grounded visual weight without dimming the painted floor
	float fg_shade = smoothstep(0.76, 1.0, v_lin) * 0.14;
	col *= (1.0 - fg_shade);

	// Crisp 7px anti-aliased horizon join (no wide blurry fog wall!)
	float top_alpha = smoothstep(-2.0, 5.0, world_y - horizon_y);
	COLOR = vec4(col, top_alpha);
}
