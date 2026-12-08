shader_type canvas_item;

// ---------------------------------------------------------------------------
// IMPACT FRAME
// Note to self:
//
// mode: 0 = FLASH     solid white
//       1 = POSITIVE  hard black/white split of the scene (silhouettes + outlines)
//       2 = NEGATIVE  the same, inverted
//       3 = BURST     pure line art + radial speed lines + hot white core
// ---------------------------------------------------------------------------

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;

uniform int mode = 0;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

uniform vec2 focus = vec2(0.5, 0.5);
uniform float zoom : hint_range(0.0, 0.6) = 0.0;
uniform float shake : hint_range(0.0, 0.05) = 0.0;
uniform float seed = 0.0;


uniform float threshold : hint_range(0.0, 1.0) = 0.41;
uniform float edge_threshold : hint_range(0.0, 2.0) = 0.4;
uniform float line_width : hint_range(0.5, 5.0) = 1.5;

uniform float speed_lines : hint_range(0.0, 1.0) = 1.0;
uniform float line_density = 110.0;
uniform float clear_radius : hint_range(0.0, 0.6) = 0.15;

uniform vec4 accent_color : source_color = vec4(0.95, 0.05, 0.1, 1.0);
uniform float accent_amount : hint_range(0.0, 1.0) = 0.0;


float hash11(float n) {
	return fract(sin(n * 127.1 + 311.7) * 43758.5453);
}

float luma(vec2 uv) {
	return dot(texture(screen_tex, uv).rgb, vec3(0.299, 0.587, 0.114));
}

float edges(vec2 uv, vec2 px) {
	float tl = luma(uv + px * vec2(-1.0, -1.0));
	float t  = luma(uv + px * vec2( 0.0, -1.0));
	float tr = luma(uv + px * vec2( 1.0, -1.0));
	float l  = luma(uv + px * vec2(-1.0,  0.0));
	float r  = luma(uv + px * vec2( 1.0,  0.0));
	float bl = luma(uv + px * vec2(-1.0,  1.0));
	float b  = luma(uv + px * vec2( 0.0,  1.0));
	float br = luma(uv + px * vec2( 1.0,  1.0));
	
	float gx = (tr + 2.0 * r + br) - (tl + 2.0 * l + bl);
	float gy = (bl + 2.0 * b + br) - (tl + 2.0 * t + tr);
	return length(vec2(gx, gy));
}

float speed_line_mask(vec2 p) {
	float r = length(p);
	float cells = (atan(p.y, p.x) / TAU + 0.5) * line_density;
	float id = floor(cells);
	float f = fract(cells) - 0.5;
	
	float h1 = hash11(id + seed * 13.0);
	float h2 = hash11(id + seed * 29.0 + 71.0);
	float h3 = hash11(id + seed * 47.0 + 19.0);
	
	float start = clear_radius + h1 * 0.3;
	float grow = clamp((r - start) / 0.45, 0.0, 1.0);
	float half_w = 0.5 * grow * (0.3 + 0.7 * h2);
	float exists = step(0.35, h3);
	
	return exists * step(start, r) * step(abs(f), half_w);
}

void fragment() {
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	
	vec2 uv = focus + (SCREEN_UV - focus) * (1.0 - zoom);
	uv += (vec2(hash11(seed + 1.0), hash11(seed + 2.0)) - 0.5) * shake;
	uv = clamp(uv, vec2(0.0), vec2(1.0));
	
	vec2 px = SCREEN_PIXEL_SIZE * line_width;
	vec2 p = (SCREEN_UV - focus) * vec2(aspect, 1.0);
	
	float paper = step(threshold, luma(uv));
	float outline = step(edge_threshold, edges(uv, px));
	float lines = speed_line_mask(p) * speed_lines;
	
	float v = 1.0;
	
	if (mode == 0) {
		v = 1.0;
	} else if (mode == 1 || mode == 2) {
		v = paper;
		v = mix(v, 1.0 - v, outline); // outlines and speed lines flip against whatever tone is behind
		v = mix(v, 1.0 - v, lines);   // them, so they stay visible on black AND white areas
		if (mode == 2) {
			v = 1.0 - v;
		}
	} else {
		float core = 1.0 - smoothstep(0.0, 0.12, length(p));
		v = max(max(outline, lines), core);
	}
	
	vec3 ink = vec3(v);
	vec3 accent = mix(accent_color.rgb, vec3(1.0), v);
	vec3 col = mix(ink, accent, accent_amount);
	
	vec3 scene = texture(screen_tex, SCREEN_UV).rgb;
	COLOR = vec4(mix(scene, col, opacity), 1.0);
}