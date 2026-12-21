shader_type spatial;
// Soft-edged face decals (eyelines, lashes, brows, eye highlights): alpha-blended over the face, no shadows.
render_mode blend_mix, cull_back, depth_draw_never, shadows_disabled;
#define ALPHA_MODE ALPHA = t.a * tint.a;
#include "res://shaders/anime.gdshaderinc"
