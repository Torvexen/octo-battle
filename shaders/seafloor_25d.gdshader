shader_type canvas_item;
// True 2.5D perspective-projected underwater sandy seafloor plane.
// Compatible with GL Compatibility (Desktop OpenGL3, WebGL2, iOS/Android).
// UV.y = 0.0 is the distant horizon line; UV.y = 1.0 is the near foreground edge.
// Fighter.FLOOR_Y sits cleanly along the foreground band moving 1:1 with cam_x.

uniform sampler2D sand_tex : repeat_enable, filter_linear;
uniform float cam_x = 640.0;
uniform float world_width = 2560.0;
uniform float plane_left = -640.0;
uniform float time = 0.0;
uniform float climax_heat : hint_range(0.0, 1.0) = 0.0;
uniform vec4 fog_color : source_color = vec4(0.06, 0.34, 0.45, 1.0);
uniform vec4 caustic_color : source_color = vec4(0.76, 0.99, 1.0, 1.0);
uniform float caustic_strength : hint_range(0.0, 1.0) = 0.36;
uniform vec4 sand_tint : source_color = vec4(1.0, 0.98, 0.92, 1.0);
uniform float tile_scale_x = 420.0;
uniform float tile_scale_y = 260.0;
uniform float anchor_uv_y = 0.28;

float caustic_web(vec2 p, float t) {
	float w1 = sin(p.x * 1.45 + t * 1.15 + sin(p.y * 1.55 - t * 0.85));
	float w2 = cos(p.y * 1.75 - t * 0.95 + cos(p.x * 1.25 + t * 1.05));
	float w3 = sin((p.x + p.y) * 1.15 + t * 0.72);
	float v = abs(w1 + w2 + w3) * 0.333;
	return pow(clamp(1.0 - v, 0.0, 1.0), 4.2);
}

void fragment() {
	float uy = clamp(UV.y, 0.001, 1.0);
	float world_x = plane_left + UV.x * world_width;

	// Perspective depth factor calibrated so UV.y == anchor_uv_y tracks 1:1 with cam_x!
	float d_raw = 0.50 + 0.50 * pow(uy, 0.82);
	float d_anchor = 0.50 + 0.50 * pow(anchor_uv_y, 0.82);
	float depth_k = d_raw / max(d_anchor, 0.08);
	float persp_x = (world_x - cam_x) / depth_k + cam_x;
	float persp_y = (1.0 / max(d_raw, 0.16)) * 120.0;

	vec2 tex_uv = vec2(persp_x / tile_scale_x, persp_y / tile_scale_y);
	vec3 sand = texture(sand_tex, tex_uv).rgb * sand_tint.rgb;

	// Dual-layer animated underwater caustics projected onto the 2.5D sand plane
	vec2 cp = vec2(persp_x / 110.0, persp_y / 110.0);
	float c1 = caustic_web(cp + vec2(time * 0.16, -time * 0.11), time * 0.85);
	float c2 = caustic_web(cp * 1.42 + vec2(-time * 0.12, time * 0.14), time * 1.05 + 1.9);
	float caustics = clamp((c1 + c2 * 0.85) * 0.65, 0.0, 1.0);
	float c_mask = smoothstep(0.02, 0.28, uy) * (1.0 - smoothstep(0.82, 1.0, uy) * 0.28);
	sand += caustic_color.rgb * (caustics * caustic_strength * c_mask * (1.0 + climax_heat * 0.22));

	// Subtle foreground contact-richness darkening near bottom screen edge
	float fg_shade = smoothstep(0.62, 1.0, uy) * 0.28;
	sand *= (1.0 - fg_shade);

	// Seamless atmospheric water haze dissolving the distant horizon into Layer 2
	float horizon_fog = pow(1.0 - smoothstep(0.0, 0.21, uy), 1.65);
	vec3 col = mix(sand, fog_color.rgb, horizon_fog * 0.86);

	// Soft top alpha feather so sand blends organically behind mid-reef silhouettes
	float top_alpha = smoothstep(0.0, 0.12, uy);
	COLOR = vec4(col, top_alpha);
}
