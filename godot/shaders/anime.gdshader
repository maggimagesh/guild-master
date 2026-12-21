shader_type spatial;
// Opaque / cut-out character parts (skin, clothes, hair). See anime.gdshaderinc.
render_mode cull_back, depth_prepass_alpha;
#define ALPHA_MODE ALPHA = t.a; ALPHA_SCISSOR_THRESHOLD = alpha_cut;
#include "res://shaders/anime.gdshaderinc"
