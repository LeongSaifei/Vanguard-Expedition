shader_type canvas_item;
render_mode unshaded;
#include "res://assets/camp/shaders/camp_lighting.gdshaderinc"
#include "res://assets/camp/shaders/camp_windows.gdshaderinc"
#include "res://assets/camp/shaders/camp_ground_light.gdshaderinc"
#include "res://assets/camp/shaders/camp_roof_weather.gdshaderinc"
uniform bool preserve_base_color = false;
uniform bool facility_locked = false;
uniform float hover_amount : hint_range(0.0, 1.0) = 0.0;
uniform float press_amount : hint_range(0.0, 1.0) = 0.0;
varying vec4 vertex_tint;
varying vec2 camp_position;
void vertex() {
	vertex_tint = COLOR;
	camp_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float luminance = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	vec3 color = tex.rgb;
	if (!preserve_base_color) {
		color = mix(vec3(luminance), tex.rgb, 0.83);
		// Existing static grade for the other town buildings.
		color = mix(color, vec3(0.66, 0.62, 0.50), 0.18 * (1.0 - luminance));
		color += vec3(0.035, 0.030, 0.020);
	}
	vec2 scene_uv = camp_coordinates(camp_position);
	float facing = 1.0 - smoothstep(0.1, 0.85, UV.y);
	float art_height = abs(dFdy(camp_position.y)) / max(abs(dFdy(UV.y)), 0.000001);
	vec4 weather = camp_roof_weather(color, UV, camp_position, art_height, TIME, ui_motion_enabled);
	color = camp_surface_light(weather.rgb, scene_uv, TIME * ui_motion_enabled, facing);
	// Dynamic directional silhouette rim highlight tracking true solar azimuth/elevation (and moonlight at night)!
	float cel_x = mix(camp_celestial.x, camp_celestial.z, camp_daylight.x);
	float cel_alt = mix(max(camp_celestial.y, 0.05), max(camp_celestial.w, 0.05), camp_daylight.x);
	vec2 light_dir = normalize(vec2((cel_x - 0.5) * 1.8, -0.45 - cel_alt * 0.9));
	float exposed_edge = max(tex.a - texture(TEXTURE, UV + TEXTURE_PIXEL_SIZE * light_dir * 1.35).a, 0.0);
	float low_sun = 1.0 - smoothstep(0.08, 0.56, max(camp_celestial.y, 0.0));
	vec3 day_rim = mix(vec3(0.13, 0.10, 0.045), vec3(0.22, 0.12, 0.045), low_sun * 0.75) * smoothstep(-0.02, 0.12, camp_celestial.y);
	vec3 night_rim = vec3(0.05, 0.08, 0.13) * smoothstep(-0.02, 0.12, camp_celestial.w) * (0.35 + 0.65 * camp_moon.y);
	color += mix(day_rim, night_rim, camp_daylight.x) * exposed_edge * facing * lighting_strength;
	// Warm colored light from nearby streetlamps, doorways & forge reaches lower walls and steps.
	vec3 g_spill = camp_ground_spill_rgb(camp_position);
	color += g_spill * vec3(0.32, 0.24, 0.16) * (0.14 + tex.rgb);
	float air_halo = 0.0;
	if (use_procedural_light) {
		vec4 lit_res = camp_apply_procedural_lights(color, tex.rgb, UV, TEXTURE_PIXEL_SIZE, tex.a, TIME, ui_motion_enabled);
		color = lit_res.rgb;
		air_halo = lit_res.a;
	}
	float rim = 0.0;
	vec2 offset = TEXTURE_PIXEL_SIZE * 3.0;
	rim = max(rim, texture(TEXTURE, UV + vec2(offset.x, 0.0)).a);
	rim = max(rim, texture(TEXTURE, UV - vec2(offset.x, 0.0)).a);
	rim = max(rim, texture(TEXTURE, UV + vec2(0.0, offset.y)).a);
	rim = max(rim, texture(TEXTURE, UV - vec2(0.0, offset.y)).a);
	float outline = max(rim - tex.a, 0.0) * hover_amount;
	float light = hover_amount * (0.13 + 0.025 * sin(TIME * ui_motion_enabled * 1.4 + UV.y * 3.0));
	color += (facility_locked ? vec3(0.075) : vec3(1.0, 0.74, 0.33)) * (light + press_amount * 0.16);
	color = mix(color, facility_locked ? vec3(0.68, 0.70, 0.73) : vec3(1.0, 0.83, 0.48), outline);
	// Soft night-air halo extends gently outside the sprite silhouette without clipping!
	float alpha = max(max(tex.a, outline * 0.85), air_halo * 0.46);
	vec3 water = camp_ambient(vec3(0.80, 0.89, 0.92));
	float covered = alpha * (1.0 - weather.a) + weather.a;
	COLOR = vec4((color * alpha * (1.0 - weather.a) + water * weather.a) / max(covered, 0.00001), covered) * vertex_tint;
}
