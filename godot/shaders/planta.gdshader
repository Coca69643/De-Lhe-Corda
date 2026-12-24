// Árvores, moitas e capim numa única superfície: COLOR.r = 1 é cartão de
// folhas (recorte por alfa), 0 é casca; COLOR.g é quanto o vento balança.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D folhas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D casca_d : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D casca_n : hint_normal, repeat_enable;
uniform float vento = 0.04;

void vertex() {
	float fase = MODEL_MATRIX[3].x + VERTEX.x * 0.7 + VERTEX.z * 0.9;
	VERTEX.x += sin(TIME * 1.7 + fase) * vento * COLOR.g;
	VERTEX.z += cos(TIME * 1.3 + fase) * vento * 0.6 * COLOR.g;
}

void fragment() {
	if (COLOR.r > 0.5) {
		vec4 t = texture(folhas, UV);
		ALBEDO = t.rgb;
		ALPHA = t.a;
		// a normal aponta para fora da copa nos dois lados do cartão
		if (!FRONT_FACING) {
			NORMAL = -NORMAL;
		}
		BACKLIGHT = t.rgb * 0.35;
		ROUGHNESS = 0.75;
	} else {
		ALBEDO = texture(casca_d, UV).rgb;
		ALPHA = 1.0;
		NORMAL_MAP = texture(casca_n, UV).rgb;
		ROUGHNESS = 0.95;
	}
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	SPECULAR = 0.25;
}
