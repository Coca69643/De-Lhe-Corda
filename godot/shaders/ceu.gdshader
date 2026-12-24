// Céu pintado: sol, lua com manchas, luar e estrelas (nenhuma geometria).
shader_type sky;

uniform vec3 topo : source_color = vec3(0.2, 0.44, 0.75);
uniform vec3 horizonte : source_color = vec3(0.62, 0.76, 0.85);
uniform vec3 dir_sol = vec3(0.0, 1.0, 0.0);
uniform float noite = 0.0;

float azar(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

void sky() {
	float alto = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 cor = mix(horizonte, topo, pow(alto, 0.55));
	float s = dot(EYEDIR, dir_sol);
	cor += vec3(1.0, 0.85, 0.6) * (smoothstep(0.9993, 0.9996, s) * 4.0
			+ pow(max(s, 0.0), 64.0) * 0.25) * (1.0 - noite);
	float l = dot(EYEDIR, -dir_sol);
	float disco = smoothstep(0.99940, 0.99955, l);
	float mancha = 0.75 + 0.25 * azar(floor(EYEDIR * 160.0));
	cor = mix(cor, vec3(0.9, 0.93, 1.0) * mancha * 1.3, disco * noite);
	cor += vec3(0.18, 0.22, 0.34) * pow(max(l, 0.0), 220.0) * noite;
	float estrela = step(0.9975, azar(floor(EYEDIR * 220.0)));
	cor += vec3(estrela) * noite * alto * (1.0 - disco) * 0.8;
	COLOR = cor;
}
