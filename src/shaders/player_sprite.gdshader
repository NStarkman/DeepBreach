shader_type canvas_item;
// Miner body, lit by 2D lights. Hit flash, plus the drill bit warming toward heat_color.
// mask_tex is the Sprite Forge mask sheet (same layout as the colour sheet, so it is
// sampled with the same UV): R = drill bit, G = emissive pixels.

uniform sampler2D mask_tex : filter_nearest;
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float heat_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 heat_color : source_color = vec4(1.0, 0.42, 0.12, 1.0);

void fragment() {
	vec4 m = texture(mask_tex, UV);
	vec3 c = mix(COLOR.rgb, COLOR.rgb * heat_color.rgb * 1.8, heat_amount * m.r);
	COLOR.rgb = mix(c, flash_color.rgb, flash_amount);
}
