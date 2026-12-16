// md_figure.gdshader – einseitige Teile einer Figur, die der Molecular Dissolver auflöst (siehe md_figure_body.gdshaderinc).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

#include "res://shaders/md_figure_body.gdshaderinc"
