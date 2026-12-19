shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

// Alexandrian Belle Epoque & mid-rise facade trim-sheet + 2K plaster PBR shader (Forward+).
// Supports both MultiMesh INSTANCE_CUSTOM and baked ArrayMesh vertex COLOR:
//   .r = stucco palette selector [0..1]
//   .g = weathering / salt-patina intensity [0..1]
//   .b = per-building night occupancy seed [0..1]
//   .a = optional stucco tint blend / floor variation [0..1]

global uniform float tod_night_factor;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D emissive_mask_tex : hint_default_black, filter_linear_mipmap, repeat_enable;

uniform sampler2D plaster_albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D plaster_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D plaster_rough_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform vec4 swatch_cream : source_color = vec4(0.8471, 0.7961, 0.7216, 1.0);          // #D8CBB8 Dusty limestone
uniform vec4 swatch_ochre : source_color = vec4(0.7804, 0.6510, 0.5020, 1.0);          // #C7A680 Weathered ochre
uniform vec4 swatch_sandstone : source_color = vec4(0.7882, 0.7137, 0.6118, 1.0);      // #C9B69C Sandy beige
uniform vec4 swatch_terracotta : source_color = vec4(0.7216, 0.5255, 0.4196, 1.0);     // #B8866B Muted terracotta
uniform vec4 swatch_weathered_gray : source_color = vec4(0.6078, 0.5843, 0.5490, 1.0); // #9B958C Weathered concrete

uniform vec4 window_glow_color : source_color = vec4(0.96, 0.72, 0.38, 1.0);     // Warm tungsten #F5B861
uniform vec4 shopfront_glow_color : source_color = vec4(0.95, 0.90, 0.80, 1.0);  // Warm shopfront white

uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform float weathering_strength : hint_range(0.0, 0.5) = 0.22;
uniform float window_emission_strength : hint_range(0.0, 6.0) = 1.6;
uniform float shopfront_emission_strength : hint_range(0.0, 6.0) = 2.0;

varying flat vec4 v_custom;
varying vec4 v_bldg_data;
varying vec3 v_world_pos;
varying vec3 v_world_normal;

// Map the building's palette index to a plaster tint shared across its walls.
vec3 pick_stucco_swatch(float idx) {
	if (idx < 0.20) {
		return swatch_cream.rgb;
	} else if (idx < 0.40) {
		return swatch_ochre.rgb;
	} else if (idx < 0.60) {
		return swatch_sandstone.rgb;
	} else if (idx < 0.80) {
		return swatch_terracotta.rgb;
	} else if (idx < 0.96) {
		return swatch_weathered_gray.rgb;
	}
	// Default uncolored mesh vertex COLOR = (1,1,1,1) falls back cleanly to warm cream
	return swatch_cream.rgb;
}

// Carry building variation and world coordinates into the surface calculation.
void vertex() {
	v_custom = INSTANCE_CUSTOM;
	v_bldg_data = COLOR;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// Combine architectural textures, plaster detail and lit windows into Godot's material inputs.
void fragment() {
	// Prefer explicit instance data. Baked geometry stores the same parameters in vertex
	// colours.
	vec4 bldg = (dot(v_custom, v_custom) > 0.0001) ? v_custom : v_bldg_data;

	vec4 alb_sample = texture(albedo_tex, UV);
	vec3 nrm_sample = texture(normal_tex, UV).rgb;
	// One lookup supplies occlusion in red, roughness in green and metallic response in blue.
	vec3 orm_sample = texture(orm_tex, UV).rgb;
	vec3 em_sample = texture(emissive_mask_tex, UV).rgb;

	// World-space wall coordinates (4.0 m tile) for seamless real 2K plaster PBR
	vec2 horiz_n = v_world_normal.xz;
	vec2 wall_t = (dot(horiz_n, horiz_n) > 0.0001) ? normalize(vec2(-horiz_n.y, horiz_n.x)) : vec2(1.0, 0.0);
	float wall_u = dot(v_world_pos.xz, wall_t);
	vec2 plaster_uv = (abs(v_world_normal.y) > 0.7) ? (v_world_pos.xz / 4.0) : (vec2(wall_u, v_world_pos.y) / 4.0);

	vec3 plaster_alb = texture(plaster_albedo_tex, plaster_uv).rgb;
	vec3 plaster_nrm = texture(plaster_normal_tex, plaster_uv).rgb;
	float plaster_rgh = texture(plaster_rough_tex, plaster_uv).r;

	// Identify neutral high-luminance stucco/cornice pixels vs shutters, ironwork, glass, and plinth
	float alb_luma = dot(alb_sample.rgb, vec3(0.299, 0.587, 0.114));
	float alb_max = max(alb_sample.r, max(alb_sample.g, alb_sample.b));
	float alb_min = min(alb_sample.r, min(alb_sample.g, alb_sample.b));
	float alb_chroma = alb_max - alb_min;
	float stucco_mask = smoothstep(0.55, 0.72, alb_luma) * (1.0 - smoothstep(0.06, 0.14, alb_chroma));

	// Soften dark window outlines & over-saturated shutter/frame contrast for sun-weathered look
	vec3 soft_trim = mix(alb_sample.rgb, vec3(0.42, 0.39, 0.35), 0.22);
	soft_trim = max(soft_trim, vec3(0.20, 0.19, 0.18));
	float trim_luma = dot(soft_trim, vec3(0.299, 0.587, 0.114));
	soft_trim = mix(soft_trim, vec3(trim_luma), 0.24);

	// Blend real 2K plaster micro-texture with soft desaturated Mediterranean palette
	vec3 palette_tint = pick_stucco_swatch(bldg.r);
	vec3 plaster_detail = mix(vec3(1.0), plaster_alb * 1.20, 0.70);
	vec3 stucco_col = palette_tint * plaster_detail * mix(0.90, 1.04, alb_luma);
	vec3 base_albedo = mix(soft_trim, stucco_col, stucco_mask);

	// Subtle coastal salt-air & ground-plinth weathering
	float weather_amt = clamp(bldg.g, 0.0, 1.0) * weathering_strength;
	float world_grime = sin(v_world_pos.x * 0.37 + v_world_pos.z * 0.29) * 0.5 + 0.5;
	float plinth_damp = 1.0 - smoothstep(0.0, 3.2, max(v_world_pos.y - 4.2, 0.0));
	float grime_factor = clamp((world_grime * 0.55 + plinth_damp * 0.45) * weather_amt, 0.0, 0.35);
	base_albedo *= (1.0 - grime_factor * stucco_mask);

	// Combine architectural normal & roughness with 2K plaster normal & roughness on stucco
	vec3 stucco_nrm = clamp(vec3(nrm_sample.xy + (plaster_nrm.xy - vec2(0.5)) * 0.85, nrm_sample.z), vec3(0.0), vec3(1.0));
	vec3 final_nrm = mix(nrm_sample, stucco_nrm, stucco_mask);
	float stucco_rough = clamp(mix(orm_sample.g, plaster_rgh, 0.75), 0.55, 0.96);
	float final_rough = clamp(mix(orm_sample.g, stucco_rough, stucco_mask) + grime_factor * 0.18, 0.12, 1.0);

	// Dark reflective window & shopfront glass reflecting Forward+ HDRI sky
	float glass_signal = max(em_sample.r, em_sample.g);
	float glass_mask = smoothstep(0.22, 0.26, glass_signal);
	base_albedo = mix(base_albedo, vec3(0.08, 0.12, 0.16), glass_mask);
	final_rough = mix(final_rough, 0.08, glass_mask);
	float final_metal = mix(orm_sample.b, 0.15, glass_mask);
	final_nrm = mix(final_nrm, vec3(0.5, 0.5, 1.0), glass_mask);

	// Nighttime window & shopfront illumination
	float night = smoothstep(0.18, 0.78, clamp(tod_night_factor, 0.0, 1.0));
	float win_seed = fract(em_sample.b * 7.13 + bldg.b * 3.71);
	float win_lit = step(0.62, win_seed);
	float shop_lit = step(0.28, fract(em_sample.b * 5.3 + bldg.b * 2.1));

	// Slight warm/amber diversity across residential flats
	vec3 warm_var = mix(window_glow_color.rgb, window_glow_color.rgb * vec3(1.0, 0.86, 0.68), fract(win_seed * 4.3));
	vec3 win_emit = warm_var * em_sample.r * win_lit * window_emission_strength;
	vec3 shop_emit = shopfront_glow_color.rgb * em_sample.g * shop_lit * shopfront_emission_strength;

	ALBEDO = base_albedo;
	NORMAL_MAP = final_nrm;
	NORMAL_MAP_DEPTH = normal_strength;
	AO = orm_sample.r;
	ROUGHNESS = final_rough;
	METALLIC = final_metal;
	EMISSION = (win_emit + shop_emit) * night;
}
