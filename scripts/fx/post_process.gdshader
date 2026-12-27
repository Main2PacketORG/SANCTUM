shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float danger : hint_range(0.0, 1.0) = 0.0;
uniform float grain : hint_range(0.0, 0.3) = 0.055;
uniform float vignette : hint_range(0.0, 2.0) = 0.62;
uniform float aberration : hint_range(0.0, 0.02) = 0.0012;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform float hidden_dark : hint_range(0.0, 1.0) = 0.0;
uniform float desaturate : hint_range(0.0, 1.0) = 0.06;
uniform float red_flash : hint_range(0.0, 1.0) = 0.0;
uniform float cheap : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	vec3 col;
	if (cheap > 0.5) {
		// baixa: single screen sample, no grain (aberration/grain are also 0 in Settings)
		col = texture(screen_tex, uv).rgb;
	} else {
		vec2 off = c * aberration * (1.0 + danger * 3.0);
		col.r = texture(screen_tex, uv + off).r;
		col.g = texture(screen_tex, uv).g;
		col.b = texture(screen_tex, uv - off).b;
	}
	float l = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(l), desaturate + danger * 0.1);
	// soft lens vignette
	float v = smoothstep(1.05, 0.35, length(c) * 1.1);
	col *= mix(1.0, v, vignette);
	// danger pulse only on outer edges
	float d_edge = smoothstep(0.38, 0.74, length(c));
	float pulse = 0.55 + 0.45 * sin(TIME * 6.2);
	col = mix(col, vec3(0.42, 0.015, 0.015), d_edge * danger * pulse * 0.42);
	// film grain
	if (cheap <= 0.5) {
		float ts = floor(TIME * 24.0);
		float n = fract(sin(dot(uv * vec2(1920.0, 1080.0) + ts * 13.37, vec2(12.9898, 78.233))) * 43758.5453);
		col += (n - 0.5) * grain * (1.0 + danger * 1.2);
	}
	// hiding darken
	col *= (1.0 - hidden_dark * 0.45);
	// red hurt / jumpscare flash
	col = mix(col, vec3(0.5, 0.02, 0.02), red_flash * 0.8);
	// white flashlight-on flash
	col = mix(col, vec3(1.0, 0.97, 0.9), flash);
	COLOR = vec4(col, 1.0);
}
