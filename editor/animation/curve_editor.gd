extends Control
## Interactive cubic easing graph, normalized time on X and progress on Y.
const Motion=preload("res://addons/anchor/core/motion.gd")
const ACCENT=Color("afafff")
const GOLD=Color("ffad65")
const PRESETS=["linear","step",[0.42,0.0,1.0,1.0],[0.0,0.0,0.58,1.0],[0.42,0.0,0.58,1.0]]
var curve="linear"
var pressed=-1
var hover=-1
var chart=Rect2()
var font:Font

func initialize(c,f):
	font=f
	custom_minimum_size=Vector2(530,365)
	set_curve(c)
	mouse_default_cursor_shape=Control.CURSOR_CROSS

func set_curve(c):
	curve=c
	if c is Array and c.size()==2:
		curve=[1.0/3.0,c[0],2.0/3.0,c[1]]
	queue_redraw()

func handle(i):
	if curve is String:
		return [Vector2(0.33,0.33),Vector2(0.67,0.67)][i]
	return Vector2(curve[i*2],curve[i*2+1])

func screen(p):
	return chart.position+Vector2(p.x,1.0-p.y)*chart.size

func text_at(pos,value,tint=Color("c8d5e8"),fs=13):
	draw_string(font,pos,value,HORIZONTAL_ALIGNMENT_LEFT,-1,fs,tint)

func _draw():
	chart=Rect2(54,57,size.x-89,size.y-124)
	for i in 5:
		var rect=Rect2(8+i*(size.x-10)/5.0,5,(size.x-10)/5.0-6,32)
		var selected=typeof(curve)==typeof(PRESETS[i]) and curve==PRESETS[i]
		draw_rect(rect,Color("383750") if selected else Color("2a2a2f"))
		draw_string(font,rect.position+Vector2(0,21),["线性","阶跃","缓入","缓出","缓入缓出"][i],HORIZONTAL_ALIGNMENT_CENTER,rect.size.x,14,ACCENT if selected else Color.WHITE)
	draw_rect(chart,Color("141415"))
	for n in 11:
		var x=chart.position.x+chart.size.x*n/10.0
		var y=chart.position.y+chart.size.y*n/10.0
		var color=Color("39393e") if n%5==0 else Color("232326")
		draw_line(Vector2(x,chart.position.y),Vector2(x,chart.end.y),color)
		draw_line(Vector2(chart.position.x,y),Vector2(chart.end.x,y),color)
		if n%5==0:
			text_at(Vector2(x-12,chart.end.y+20),str(n*10)+"%")
			text_at(Vector2(8,y+4),str(100-10*n)+"%")
	draw_dashed_line(screen(Vector2.ZERO),screen(Vector2.ONE),Color("6b7788"),1,5)
	var line=PackedVector2Array()
	if curve is String and curve=="step":
		line=[screen(Vector2.ZERO),screen(Vector2.RIGHT),screen(Vector2.ONE)]
	else:
		for i in 129:
			var u=i/128.0
			line.append(screen(Vector2(u,Motion.ease_fraction(curve,u))))
	draw_polyline(line,ACCENT,2.5,true)
	if not (curve is String and curve=="step"):
		for i in 2:
			var p=screen(handle(i))
			var point=screen(Vector2.ONE*i)
			draw_line(point,p,GOLD,1.5,true)
			draw_circle(point,4,ACCENT,true,-1,true)
			draw_circle(p,9 if i in [pressed,hover] else 7,GOLD,true,-1,true)
			draw_circle(p,3,Color("18202e"))
	var a=handle(0)
	var b=handle(1)
	text_at(Vector2(10,size.y-13),"拖动橙色手柄调整曲线    P1 (%.2f, %.2f)    P2 (%.2f, %.2f)"%[a.x,a.y,b.x,b.y],GOLD)

func _gui_input(ev):
	if ev is InputEventMouseButton and ev.button_index==MOUSE_BUTTON_LEFT:
		if not ev.pressed:
			pressed=-1
		elif ev.position.y<42:
			var index=clampi(int((ev.position.x-8)*5/(size.x-10)),0,4)
			set_curve(PRESETS[index])
		else:
			if curve is String and curve=="step": return
			var d0=ev.position.distance_to(screen(handle(0)))
			var d1=ev.position.distance_to(screen(handle(1)))
			if minf(d0,d1)<18: pressed=0 if d0<d1 else 1
	elif ev is InputEventMouseMotion:
		hover=-1
		for i in 2:
			if ev.position.distance_to(screen(handle(i)))<16: hover=i
		if pressed>=0:
			var pt=((ev.position-chart.position)/chart.size).clamp(Vector2.ZERO,Vector2.ONE)
			if curve is String: curve=[1.0/3,1.0/3,2.0/3,2.0/3]
			curve=curve.duplicate()
			curve[pressed*2]=snappedf(pt.x,0.001)
			curve[pressed*2+1]=snappedf(1.0-pt.y,0.001)
	queue_redraw()
