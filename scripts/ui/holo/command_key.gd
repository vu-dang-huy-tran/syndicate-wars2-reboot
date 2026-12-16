extends "res://scripts/ui/holo/holo_button.gd"
## Projektortasten der Hauptseite. Ton, Fokus, Aufbau und Klicks bleiben beim HoloButton.

var symbol := ""
var detail := ""
var muted := false
const Style = preload("res://scripts/ui/holo/holo_style.gd")


func _draw() -> void:
	var opacity := frame.content_alpha()
	if opacity <= 0.0:
		return
	var hot := is_hot()
	var tall := symbol != ""
	var edge := Color("58faff") if hot else Color("aa8dff")
	var ink := Color("e6ffff") if hot else Color("dad2ff")
	if muted and not hot:
		ink = Color("9587ba")
	var w := size.x
	var h := size.y
	var cut := 13.0 if tall else 8.0
	var outline := PackedVector2Array([Vector2(0,0), Vector2(w-cut,0), Vector2(w,cut),
		Vector2(w,h), Vector2(cut,h), Vector2(0,h-cut), Vector2(0,0)])
	var fill := Color("086778") if hot else Color("20114b")
	if button_pressed:
		fill = Color("3b93a4")
	draw_colored_polygon(outline, Color(fill, opacity))
	for i in range(3, int(h)-2, 3):
		draw_line(Vector2(maxf(2,cut-h+i+2),i), Vector2(w-maxf(2,cut-i+2),i), Color(edge,.055*opacity))
	draw_polyline(outline,Color(edge,opacity*(1.0 if hot else .72)),1.15,true)
	draw_line(Vector2(0,0),Vector2(w*.33,0),Color(edge,opacity),2.)
	if hot:
		draw_polyline(outline,Color(edge,.14*opacity),5.,true)
		draw_colored_polygon(PackedVector2Array([Vector2(-14,h*.5-7),Vector2(-5,h*.5),Vector2(-14,h*.5+7)]),Color(edge,opacity))
	if tall:
		draw_line(Vector2(50,5),Vector2(50,h-5),Color(edge,opacity*.55))
		_icon(Vector2(25,h*.5), Color(edge,opacity))
	var face := Style.font("title")
	var small := Style.font("bold")
	var x := 62. if tall else 14.
	var end := w-15.
	if not detail.is_empty():
		var tag := small.get_string_size(detail,HORIZONTAL_ALIGNMENT_LEFT,-1,11)
		end -= tag.x
		draw_string(small,Vector2(end,h*.5+4),detail,HORIZONTAL_ALIGNMENT_LEFT,-1,11,Color(edge,opacity))
		end -= 8.
	var points := 18 if tall else 14
	while points > 11 and face.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x > end-x:
		points -= 1
	var at := Vector2(x,roundf(h*.5+(face.get_ascent(points)-face.get_descent(points))*.5))
	var alignment := HORIZONTAL_ALIGNMENT_LEFT if tall or not detail.is_empty() else HORIZONTAL_ALIGNMENT_CENTER
	draw_string(face,at+Vector2(1,2),text,alignment,end-x,points,Color(0,0,.14,opacity))
	draw_string(face,at,text,alignment,end-x,points,Color(ink,opacity))


func _icon(p: Vector2, c: Color) -> void:
	draw_set_transform(p)
	match symbol:
		"campaign":
			for i in 3:
				var y := -10. + i*6.
				draw_polyline(PackedVector2Array([Vector2(-11,y),Vector2(0,y+7),Vector2(11,y)]),c,2.4,true)
		"vs_pc":
			draw_arc(Vector2.ZERO,9,0,TAU,32,c,1.5,true)
			for i in 4:
				var d := Vector2.RIGHT.rotated(i*PI*.5)
				draw_line(d*5,d*14,c,2.,true)
			draw_circle(Vector2.ZERO,2.,c)
		"multiplayer":
			var net := PackedVector2Array([Vector2(0,-10),Vector2(11,8),Vector2(-11,8),Vector2(0,-10)])
			draw_polyline(net,c,1.4,true)
			for i in 3:
				draw_rect(Rect2(net[i]-Vector2(3,3),Vector2(6,6)),c)
		"onslaught":
			for i in 3:
				var x := -11. + i*7.
				draw_polyline(PackedVector2Array([Vector2(x,-10),Vector2(x+7,0),Vector2(x,10)]),c,2.,true)
		"free":
			for i in 5:
				var h: float = [9.,18.,13.,23.,11.][i]
				draw_rect(Rect2(-12+i*5,10-h,3,h),c)
	draw_set_transform(Vector2.ZERO)
