extends "res://editor/rigging/shape_preview.gd"

var picks=[]
var variants=OptionButton.new()
var bend
var valid=false
var ids=[]
var locals=[]
var pins=[]

static func open(e):
	if not allowed(e):return
	if e.r.layers[e.stage.selected].ids.size()<3:
		e.refresh("沿贴图从上到下放置起点、弯折点、分界点，可再加一个朝向点")
		return
	var d=load("res://editor/rigging/component_dialog.gd").new()
	if not d.initialize(e,e.stage.selected):
		d.free()
		return
	d.build()

func build():
	title="一体式组件 · "+layer.title
	name="ContinuousPart"
	ids=layer.ids.duplicate()
	locals=layer.local.duplicate()
	var strip=layer.get("strip",{})
	var defaults=strip.get("pins",ids)
	for i in 3:
		var p=pin_list(["① 起点","② 弯折点","③ 刚性末端分界"][i],ids,defaults[i])
		p.item_selected.connect(func(_k):rebuild())
		picks.append(p)
	var direction=pin_list("④ 朝向",ids,ids.back())
	direction.add_item("随整体转动")
	if ids.back()==defaults[2] or ids.size()==3:direction.select(ids.size())
	direction.item_selected.connect(func(_k):rebuild())
	picks.append(direction)
	bend=number("圆角比例",0.01,1,strip.get("round",0.8))
	bend.value_changed.connect(func(_v):rebuild())
	for i in layer.assets.size():variants.add_item("预览贴图 %d / %d"%[i+1,layer.assets.size()])
	variants.select(layer.variant)
	variants.item_selected.connect(func(i):layer.variant=i;canvas.queue_redraw())
	options.add_child(variants)
	action("复位试拖",func():sample(-1,Vector2.ZERO))
	canvas.gui_input.connect(input_view)
	confirmed.connect(func():
		if valid:apply(["strip","ids","local","soft"]))
	ready_to_draw=true
	rebuild()
	popup_centered_clamped(Vector2i(810,550),0.9)

func rebuild():
	restore()
	valid=false
	get_ok_button().disabled=true
	pins=[]
	for i in 3:
		var id=picks[i].get_selected_id()
		if id in pins:
			note.text="起点、弯折点和分界点需要三个不同的锚点"
			return
		pins.append(id)
	var pivot=pins[2]
	var tip=locals[ids.find(pivot)]
	var begin=locals[ids.find(pins[0])]
	var mid=locals[ids.find(pins[1])]
	if not (begin.y<mid.y and mid.y<tip.y and tip.y<layer.size.y):
		note.text="请沿贴图纵轴从上到下选择三个点，并在分界下方留出末端"
		return
	var order=ids.duplicate()
	order.erase(pivot)
	order.append(pivot)
	if picks[3].selected<ids.size():
		var dir=picks[3].get_selected_id()
		if dir in pins or locals[ids.find(dir)].distance_to(tip)<0.001:
			note.text="请另选一个不同的朝向点，或选择随整体转动"
			return
		order.erase(dir)
		order.append(dir)
	layer.ids=order
	layer.local=order.map(func(id):return locals[ids.find(id)])
	layer.soft=true
	layer.strip={"terminal":true,"swing":false,"pins":pins.duplicate(),"from":maxf(-4,-2.0*begin.y/(tip.y-begin.y)),"to":2.0,"round":bend.value}
	sample(-1,Vector2.ZERO)
	valid=not geo.is_empty()
	get_ok_button().disabled=not valid
	note.text="拖动编号点试弯。橙线下方保持刚性。贴图切换仅供预览。应用后分界和朝向点排在绑定末尾。"

func input_view(event):
	if not valid:return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		active=-1
		if event.pressed:
			for id in layer.ids:
				if screen(rig.points[id].p).distance_to(event.position)<14:
					active=id
					break
	if event is InputEventMouseMotion and active>=0:sample(active,world(event.position))

func draw_controls():
	if not valid:return
	var at=screen(rig.points[pins[2]].p)
	var axis=Vector2.RIGHT
	if picks[3].selected<ids.size():
		var id=picks[3].get_selected_id()
		axis=axis.rotated((locals[ids.find(id)]-locals[ids.find(pins[2])]).angle_to(rig.points[id].p-rig.points[pins[2]].p))
	canvas.draw_line(at-axis*60,at+axis*60,Color("ffbc59"),2)
	for id in layer.ids:
		var p=screen(rig.points[id].p)
		canvas.draw_circle(p,7,Color("39375c"))
		canvas.draw_circle(p,5,Color("ffbc59") if id==pins[2] else Color("bcb5ff"))
		if id in pins:canvas.draw_string(ThemeDB.fallback_font,p+Vector2(10,-4),str(pins.find(id)+1))
