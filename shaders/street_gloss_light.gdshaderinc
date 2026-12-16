// street_gloss_light.gdshaderinc – die light()-Funktion der vier Straßen-Shader (street_surface, road_surface,
// paving_surface, open_ground). EINE Datei statt vier Kopien: Sie wird NACH fragment() eingebunden, weil ein
// Varying erst gelesen werden darf, nachdem fragment() es zugewiesen hat (gloss_n, gloss_k).
// Rechnung und Stellwerte: street_gloss.gdshaderinc.
void light() {
	vec3 diff;
	vec3 spec;
	street_gloss_light(NORMAL, gloss_n, VIEW, LIGHT, LIGHT_COLOR, ATTENUATION, SPECULAR_AMOUNT, LIGHT_IS_DIRECTIONAL, ROUGHNESS, METALLIC, gloss_k, diff, spec);
	DIFFUSE_LIGHT += diff;
	// weicher Summendeckel: SPECULAR_LIGHT trägt, was die Lichter davor schon abgelegt haben -> kein weißer Teller
	SPECULAR_LIGHT += spec * clamp(1.0 - max(SPECULAR_LIGHT.r, max(SPECULAR_LIGHT.g, SPECULAR_LIGHT.b)) / (GLOSS_TOTAL * max(sw2_gloss, 1.0)), 0.0, 1.0);
}
