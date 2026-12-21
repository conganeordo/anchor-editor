extends "res://editor/rigging/shape_preview.gd"

var picker
var radius
var gain
var limit
var probe=CheckBox.new()
var brush_down=false
var erasing=false
var last=Vector2.INF
var backup=[]
var heat=[]
var hovered=Vector2.INF
var message=""
var marks=[]

static func open(e):
	if not allowed(e):return
	if e.r.points.is_empty():
		e.refresh("请先用 A 添加锚点")
		return
	var d=load("res://editor/rigging/influence_dialog.gd").new()
	if not d.initialize(e,e.stage.selected):
		d.free()
		return
	d.build()

func build():
	title="绘制影响 · "+layer.title
	name="PinInfluence"
	if not layer.has("fields"):layer.fields=[]
	picker=pin_list("控制锚点",range(rig.points.size()),host.stage.active if host.stage.active>=0 else layer.ids.front() if layer.ids.size() else 0)
	radius=number("半径 px",1,2000,clampf(layer.size.length()*0.1,10,100))
	gain=number("牵引强度",-4,4,0.6)
	limit=number("最大位移 px",0,10000,20)
	probe.text="试拖锚点"
	options.add_child(probe)
	probe.toggled.connect(func(_on):rebuild())
	picker.item_selected.connect(func(_k):rebuild())
	action("撤销上一笔",undo_stroke)
	action("清除当前锚点的牵引",clear_pin)
	var legend=Label.new()
	legend.text="蓝 → 黄 → 红    位移增大\n热度含原有绑定与局部牵引\n负强度可抵消牵引"
	options.add_child(legend)
	canvas.gui_input.connect(input_view)
	canvas.mouse_exited.connect(func():hovered=Vector2.INF;canvas.queue_redraw())
	confirmed.connect(func():apply(["fields"]))
	ready_to_draw=true
	rebuild()
	popup_centered_clamped(Vector2i(810,550),0.9)

func rebuild():
	restore()
	active=picker.get_selected_id()
	base=rig.geometry_all()
	if base.is_empty():return
	marks.clear()
	var quality=preload("res://editor/export/quality.gd")
	for field in layer.fields:
		if field.pin!=active:continue
		var b=quality.bind_point(layer.coords,layer.tris,field.center)
		if not b.is_empty():marks.append([quality.projected(base[index],b),field.radius,field.gain])
	geo=base
	var target=original[active]+Vector2.RIGHT*10
	show_response(target)
	restore()
	geo=base
	canvas.queue_redraw()

func show_response(target):
	sample(active,target)
	heat=[]
	if geo.is_empty():return
	var delta=maxf(0.001,target.distance_to(original[active]))
	for j in geo[index].size():
		heat.append(clampf(geo[index][j].distance_to(base[index][j])/delta,0,1))
	var count=layer.fields.filter(func(f):return f.pin==active).size()
	message="锚点 %d · %d 个牵引区   "%[active+1,count]
	if rig.points[active].fixed or rig.locked(active) or host.locked_point(active):
		message+="锚点已锁定，试拖不会移动。"
	elif probe.button_pressed:message+="按住并拖动，松开恢复。预览不记录姿势。"
	else:message+="左键绘制，右键擦除牵引区。热度按向右试拉 10 px 计算。"
	note.text=message

func undo_stroke():
	if backup.is_empty():return
	layer.fields=backup.pop_back()
	rebuild()

func clear_pin():
	backup.append(layer.fields.duplicate(true))
	layer.fields=layer.fields.filter(func(f):return f.pin!=active)
	rebuild()

func paint(p):
	# The preview may use an auto-generated mesh or a modified surface.
	var uv=PackedVector2Array(layer.coords)
	var b=preload("res://editor/export/quality.gd").bind_point(base[index],layer.tris,p)
	if b.is_empty():return
	var local=preload("res://editor/export/quality.gd").projected(uv,b)*layer.size
	if local.distance_to(last)<radius.value*0.45:return
	last=local
	if erasing:
		layer.fields=layer.fields.filter(func(f):return f.pin!=active or (f.center*layer.size).distance_to(local)>radius.value)
	else:
		restore()
		var field=Surface.create_field(rig,layer,active,local/layer.size,radius.value,gain.value,limit.value)
		if field.is_empty():return
		layer.fields.append(field)
	rebuild()

func input_view(event):
	if not event is InputEventMouse:return
	hovered=event.position
	canvas.queue_redraw()
	if event is InputEventMouseButton:
		if event.button_index not in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:return
		brush_down=event.pressed
		if not brush_down:
			if probe.button_pressed:
				restore()
				geo=base
				canvas.queue_redraw()
			return
		erasing=event.button_index==MOUSE_BUTTON_RIGHT
		last=Vector2.INF
		if not probe.button_pressed:backup.append(layer.fields.duplicate(true))
	if not brush_down:return
	if probe.button_pressed:show_response(world(event.position))
	else:paint(world(event.position))

func draw_controls():
	for j in heat.size():
		var color=Color("4185ff").lerp(Color("ffd34d"),minf(1,heat[j]*2))
		canvas.draw_circle(screen(geo[index][j]),3,color.lerp(Color("ff4739"),maxf(0,heat[j]*2-1)))
	var at=screen(rig.points[active].p)
	canvas.draw_circle(at,9,Color.WHITE,false,2,true)
	if not probe.button_pressed:
		for mark in marks:
			var tint=Color("ffb869a0") if mark[2]>=0 else Color("7dcdffa0")
			canvas.draw_circle(screen(mark[0]),mark[1]*scale_factor(),tint,false,1,true)
			canvas.draw_circle(screen(mark[0]),2,tint)
	if not probe.button_pressed and hovered.is_finite():
		canvas.draw_circle(hovered,radius.value*scale_factor(),Color.WHITE,false,1,true)
