// swars_object.gdshader – deckende Flächen der Original-SW-Objekte (Originalklassen body, shiny, unlit, blink,
// screen). Die ganze Arbeit steht in swars_object.gdshaderinc; swo_class wählt das Verhalten der Originalklasse.
shader_type spatial;
render_mode cull_back;

#include "res://shaders/swars_object.gdshaderinc"

// 0 Textur + Licht, 1 glänzend, 2 selbstleuchtend ("unlit"), 3 Blinklicht, 4 Bildschirm
uniform int swo_class = 0;

varying vec3 v_opos;
varying vec3 v_onrm;
varying vec3 v_cam;
varying vec4 v_edge;

void vertex() {
	v_opos = VERTEX;
	v_onrm = NORMAL;
	v_cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	v_edge = CUSTOM0;
}

void fragment() {
	SwoSurface s = swo_shade(swo_class, UV, v_opos, v_onrm, NORMAL, VIEW, MODEL_MATRIX, INV_VIEW_MATRIX, TIME,
			dFdx(VERTEX), dFdy(VERTEX), dFdx(UV), dFdy(UV), dFdx(v_opos), dFdy(v_opos), v_cam, v_edge);
	ALBEDO = s.albedo;
	ROUGHNESS = s.roughness;
	METALLIC = s.metallic;
	SPECULAR = s.specular;
	EMISSION = s.emission;
	NORMAL = s.normal;
}
