shader_type canvas_item;
render_mode unshaded;
// Emissive overlay drawn over the miner with the same SpriteFrames: the headlamp,
// respirator filters, chest light and laser pickaxe ignore the cave darkness, and the
// drill bit glows as heat builds. Unshaded, so CanvasModulate and 2D lights skip it.

uniform sampler2D mask_tex : filter_nearest;
uniform float heat_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 heat_color : source_color = vec4(1.0, 0.42, 0.12, 1.0);
uniform float flash_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

void fragment() {
	vec4 m = texture(mask_tex, UV);
	float heat = m.r * heat_amount;
	vec3 c = mix(heat_color.rgb, COLOR.rgb, m.g);
	c = mix(c, flash_color.rgb, flash_amount);
	COLOR = vec4(c, max(m.g, heat) * COLOR.a);
}
