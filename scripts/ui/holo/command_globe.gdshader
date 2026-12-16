shader_type canvas_item;
render_mode unshaded;

// Derselbe Küstenatlas wie im Ladebild. Die Kugel dreht sich im Licht des Tischprojektors.
uniform sampler2D atlas : filter_linear_mipmap, repeat_enable;

float stroke(float dist, float w) {
	return 1.0 - smoothstep(w * 0.3, w, abs(dist));
}

float grid_line(float a, float w) {
	return stroke(fract(a + 0.5) - 0.5, w);
}

vec3 node(vec3 n, vec2 city, float time) {
	vec2 a = radians(city);
	vec3 pos = vec3(sin(a.x)*cos(a.y), sin(a.y), cos(a.x)*cos(a.y));
	float d = distance(n, pos);
	float p = fract(time * 0.42 + a.x);
	return vec3(1.,0.68,0.22) * (1.7*stroke(d,.018) + 0.5*exp(-d*39.) + stroke(d-.07*p,.006)*(1.-p));
}

void fragment() {
	vec2 q = (UV - vec2(.5,.435)) * vec2(3.25,2.95);
	float t = TIME;
	float r = length(q);
	float az = atan(q.y,q.x);
	vec3 cyan = vec3(.08,.94,1.);
	vec3 violet = vec3(.54,.27,1.);
	vec3 col = vec3(0.);
	// Lichtkegel, Ellipsen und pulsierender Brennpunkt.
	float height = 1.43-q.y;
	float beam = abs(q.x) / max(height,.003);
	float fade = smoothstep(.18,.92,q.y) * smoothstep(0.,.09,height);
	col += violet * fade * (max(0.,1.-beam)*.32 + .15*stroke(beam-.72,.025) + .05*pow(abs(sin(beam*42.+t)),14.));
	vec2 base = vec2(q.x,(q.y-1.42)*5.);
	float s = length(base);
	col += cyan*(stroke(s-.53,.021)*.6 + stroke(s-.42,.016)*.4 + stroke(s-.23,.035)*.85);
	col += violet*(1.55*exp(-s*5.) + .3*exp(-s*1.9));
	col += cyan*stroke(q.y-1.42,.009)*exp(-abs(q.x)*4.);
	// Skalen und segmentierte Umlaufbahn.
	col += violet*(stroke(r-1.12,.005)*.48 + stroke(r-1.19,.006)*step(.45,cos(az*4.-t*.08))*.7);
	col += cyan*stroke(r-1.062,.026)*grid_line(az*144./TAU,.125)*.6;
	col += cyan*stroke(r-1.12,.022)*grid_line(az*12./TAU,.012);
	col += cyan*.28*exp(-abs(r-1.)*12.);
	if (r < 1.) {
		vec3 v = vec3(q.x,-q.y,sqrt(max(0.,1.-r*r)));
		float z = v.z;
		float a = .28;
		v.xy = mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a))) * v.xy;
		a = -.39;
		v.yz = mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a))) * v.yz;
		float lon = atan(v.x,v.z)+.49+t*.037;
		float lat = asin(clamp(v.y,-1.,1.));
		vec2 uv = vec2(.5+lon/TAU,.5-lat/PI);
		vec3 m = texture(atlas,uv).rgb;
		vec3 glow = textureLod(atlas,uv,3.).rgb;
		vec3 surface = vec3(.015,.025,.125) + violet * (.1+.38*pow(1.-z,2.));
		float grid = max(grid_line(lon*12./PI,.026),grid_line(lat*12./PI,.025));
		surface += vec3(.2,.52,1.)*grid*.36*smoothstep(.04,.48,z);
		float dots = grid_line(lon*90./PI,.26)*grid_line(lat*90./PI,.26);
		surface += cyan*(m.g*(.145+.28*dots*z) + m.r*.86 + glow.r*.49);
		surface += vec3(.5,.85,1.)*(m.b*.88 + glow.b*.38);
		vec3 n = vec3(sin(lon)*cos(lat),sin(lat),cos(lon)*cos(lat));
		surface += node(n,vec2(-.12,51.5),t)+node(n,vec2(31.,30.),t)+node(n,vec2(77.,28.),t);
		surface += node(n,vec2(139.,35.),t)+node(n,vec2(103.,1.),t)+node(n,vec2(18.,-34.),t);
		surface += node(n,vec2(-74.,41.),t)+node(n,vec2(-46.,-23.),t)+node(n,vec2(-118.,34.),t);
		col += surface + cyan*.42*pow(1.-z,3.);
	}
	col += cyan*stroke(r-1.,.009)*.83;
	col *= .94+.06*cos(FRAGCOORD.y*PI);
	float alpha = clamp(max(max(col.r,col.g),col.b)+.76*(1.-smoothstep(.97,1.02,r)),.0,1.);
	COLOR = vec4(col/max(.001,alpha),alpha)*COLOR;
}
