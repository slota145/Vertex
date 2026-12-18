shader_type fog;
// Kłęby mgły między budynkami (koncepty A1/A3): gęstość z szumu 3D powtarzanego w świecie, dryfującego
// z wiatrem, najgęstsza nisko nad ulicami i zanikająca ku dachom. Tylko Forward+ (mgła wolumetryczna).

uniform sampler3D noise_texture : hint_default_white, filter_linear, repeat_enable;
uniform float density : hint_range(0.0, 1.0, 0.0001) = 0.02;
uniform vec4 albedo : source_color = vec4(0.86, 0.82, 0.76, 1.0);
// Metry na jedno powtórzenie szumu.
uniform float noise_size = 90.0;
// Próg i miękkość kłębów: poniżej `clump_low` pusto, powyżej `clump_high` pełna gęstość.
uniform float clump_low : hint_range(0.0, 1.0) = 0.4;
uniform float clump_high : hint_range(0.0, 1.0) = 0.75;
// Pełna gęstość do `floor_height`, zero od `top_height` (m nad ulicą).
uniform float floor_height = 6.0;
uniform float top_height = 55.0;
// Wiatr w m/s.
uniform vec3 wind = vec3(1.2, 0.0, 0.5);

void fog() {
	vec3 p = (WORLD_POSITION - wind * TIME) / noise_size;
	float n = texture(noise_texture, p).r * 0.7 + texture(noise_texture, p * 2.3 + vec3(0.37)).r * 0.3;
	float clump = smoothstep(clump_low, clump_high, n);
	float height = 1.0 - smoothstep(floor_height, top_height, WORLD_POSITION.y);
	DENSITY = density * clump * height * height;
	ALBEDO = albedo.rgb;
}
