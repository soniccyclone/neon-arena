shader_type spatial;
// `lit_viewmodel.gdshader` for weapons with iron sights: cuts the model open around the line of
// sight, all but a thin front post with a lit tip, while aiming. Both sides are drawn, so the cut shows no holes.
render_mode unshaded, shadows_disabled, fog_disabled, cull_disabled;

#define SIGHTS
#include "lit_viewmodel.gdshaderinc"
