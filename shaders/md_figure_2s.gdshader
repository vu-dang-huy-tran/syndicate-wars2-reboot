// md_figure_2s.gdshader – beidseitige Teile (Mantel, Kragen, Kapuze, Visier) einer Figur, die der Molecular Dissolver
// auflöst (siehe md_figure_body.gdshaderinc). Von innen sieht man die offenen Schöße, darum ohne Rückseiten-Culling.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;

#include "res://shaders/md_figure_body.gdshaderinc"
