shader_type spatial;
// First-person arms and weapons: `lit.gdshader` with their own field of view, squeezed towards the
// camera so that they never poke into walls.
render_mode unshaded, shadows_disabled, fog_disabled;

#include "lit_viewmodel.gdshaderinc"
