extends ConfirmationDialog

var host
var layer
var work
var preview=Control.new()
var kind=OptionButton.new()
var pickers=[]
var params={}
var center=Vector2(0.5,0.5)
var edge=[]
var tip=Label.new()
var saved=OptionButton.new()
var terminal=CheckBox.new()
var swing=CheckBox.new()
var erase=CheckBox.new()

static func open(e):
	var i=e.stage.selected
	if i<0 or not e.r.layers[i].has("coords") or e.r.layers[i].get("locked",false):
		e.refresh("请选择已生成网格的未锁定图层")
		return
	if e.r.layers[i].get("seams",[]).any(func(s):return s.get("mode")=="shared" and not s.get("disabled",false)):
		e.refresh("请在共享网格的驱动层编辑")
		return
	var d=load("res://editor/rigging/surface_dialog.gd").new()
	e.add_child(d)
	d.build(e,i)
	return d

func build(e,i):
	host=e
	layer=e.r.layers[i]
	work=layer.duplicate(true)
	host.dialog_open=true
	host.playing=false
	title="形变锚点 · "+layer.title
	ok_button_text="应用"
	var box=VBoxContainer.new()
	add_child(box)
	for s in ["局部牵引 · 选择锚点并点击贴图","连续弯曲 · 三点路径","动态裁切 · 依次点击两个顶点"]: kind.add_item(s)
	box.add_child(kind)
	var row=HBoxContainer.new()
	box.add_child(row)
	preview.custom_minimum_size=Vector2(320,320)
	row.add_child(preview)
	preview.draw.connect(draw_surface)
	preview.gui_input.connect(pick)
	var options=VBoxContainer.new()
	row.add_child(options)
	options.add_child(saved)
	saved.add_item("添加局部区域")
	for f in work.get("fields",[]):
		saved.add_item("区域 %d · %s"%[saved.item_count,e.r.points[f.pin].get("title",str(f.pin))])
	saved.item_selected.connect(load_field)
	for k in 3:
		var pin=OptionButton.new()
		for j in host.r.points.size():
			pin.add_item("%d · %s"%[j+1,host.r.points[j].get("title","")])
		var ids=work.get("strip",{}).get("pins",e.stage.multi if e.stage.multi.size()==3 else layer.ids)
		if k<ids.size(): pin.select(ids[k])
		elif k<host.r.points.size(): pin.select(k)
		options.add_child(pin)
		pickers.append(pin)
		pin.item_selected.connect(func(_i):preview.queue_redraw())
	for spec in [["radius","半径 px",40,0.01,100000],["gain","强度",0.4,-4,4],["cap","最大位移 px",12,0,100000],["from","起点",-0.15,-4,6],["to","终点",2.15,-4,6],["round","圆角比例",0.8,0.01,1]]:
		var input=SpinBox.new()
		input.prefix=spec[1]
		input.min_value=spec[3]
		input.max_value=spec[4]
		input.step=0.01
		input.value=work.get("strip",{}).get(spec[0],spec[2])
		options.add_child(input)
		params[spec[0]]=input
		input.value_changed.connect(func(_v): preview.queue_redraw())
	edge=work.get("cut",[]).duplicate()
	swing.text="过渡按转角混合 · 自由末端"
	swing.button_pressed=work.get("strip",{}).get("swing",false)
	options.add_child(swing)
	terminal.text="一体式刚性末端 · 第三点为分界"
	terminal.button_pressed=work.get("strip",{}).get("terminal",false)
	options.add_child(terminal)
	terminal.toggled.connect(func(on):
		params.to.editable=not on
		if on: params.to.value=2.0
		preview.queue_redraw())
	erase.text="移除此项"
	options.add_child(erase)
	box.add_child(tip)
	kind.item_selected.connect(refresh)
	confirmed.connect(commit)
	canceled.connect(host.close_dialog.bind(self))
	refresh(0)
	popup_centered()

func load_field(k):
	var f=work.fields[k-1] if k else {"center":Vector2(0.5,0.5),"radius":40,"gain":0.4,"cap":12}
	if k: pickers[0].select(f.pin)
	center=f.center
	for key in ["radius","gain","cap"]: params[key].value=f[key]
	refresh(kind.selected)

func refresh(k):
	saved.visible=k==0
	swing.visible=k==1
	terminal.visible=k==1
	params.to.editable=not terminal.button_pressed
	for i in 3: pickers[i].visible=k==1 or (k==0 and i==0)
	for key in params: params[key].visible=k==(1 if key in ["from","to","round"] else 0)
	erase.disabled=k==0 and saved.selected==0
	erase.button_pressed=false
	tip.text=["当前姿势为新绑定基准。中心向外平滑衰减，同一点可绑定多层。","沿贴图纵轴弯曲。三个点对应 0、1、2，延长范围可增加重叠。","保留箭头右手侧。再次点击重选，裁线随网格运动。"][k]
	preview.queue_redraw()

func bounds():
	var size=work.size*minf(306/work.size.x,306/work.size.y)
	return Rect2((preview.size-size)*0.5,size)

func pick(ev):
	if not ev is InputEventMouseButton or ev.button_index!=MOUSE_BUTTON_LEFT or not ev.pressed: return
	var rect=bounds()
	if not rect.has_point(ev.position): return
	var uv=(ev.position-rect.position)/rect.size
	if kind.selected==0: center=uv
	if kind.selected==2:
		var nearest=0
		for i in work.coords.size():
			if ((work.coords[i]-uv)*rect.size).length()<((work.coords[nearest]-uv)*rect.size).length(): nearest=i
		if edge.size()==2: edge.clear()
		if nearest not in edge: edge.append(nearest)
	preview.queue_redraw()

func draw_surface():
	var rect=bounds()
	preview.draw_texture_rect(work.assets[work.variant].tex,rect,false)
	var color=Color("71e7da")
	if kind.selected==0:
		var at=rect.position+rect.size*center
		preview.draw_circle(at,params.radius.value*rect.size.x/work.size.x,color,false,1.5)
		preview.draw_circle(at,4,color)
	if kind.selected==1:
		for k in 3:
			var slot=layer.ids.find(pickers[2].selected)
			var rigid=terminal.button_pressed and slot>=0
			var span=(2.0 if rigid else params.to.value)-params.from.value
			if span<=0: continue
			var y=(k-params.from.value)/span
			if rigid: y*=layer.local[slot].y/layer.size.y
			if y>=0 and y<=1:
				var p=rect.position+Vector2(0,y*rect.size.y)
				preview.draw_line(p,p+Vector2(rect.size.x,0),color,2)
	if kind.selected==2:
		for i in work.coords.size(): preview.draw_circle(rect.position+work.coords[i]*rect.size,4 if i in edge else 1.6,color)
		if edge.size()==2:
			var a=rect.position+work.coords[edge[0]]*rect.size
			var b=rect.position+work.coords[edge[1]]*rect.size
			preview.draw_line(a,b,color,2)
			for signum in [-1,1]: preview.draw_line(b,b+(a-b).normalized().rotated(signum*0.5)*10,color,2)

static func create_field(r,l,pin,uv,radius,gain,cap):
	var id=r.layers.find_custom(func(item):return is_same(item,l))
	if id<0 or pin<0 or pin>=r.points.size() or not r.native.prepare(r): return {}
	var basis=[]
	for q in [Vector2.ZERO,Vector2.RIGHT,Vector2.DOWN]:
		basis.append(r.native.core.warp(id,r.native.positions(r),q*l.size,false,Vector2(l.get("turn",0.0),l.get("magnify",1.0))))
	var tr=Transform2D(basis[1]-basis[0],basis[2]-basis[0],basis[0])
	if absf(tr.determinant())<0.00001: return {}
	return {"pin":pin,"center":uv,"rest":tr.affine_inverse()*r.points[pin].p,"radius":radius,"gain":gain,"cap":cap}

func commit():
	host.close_dialog(self)
	match kind.selected:
		0:
			var k=saved.selected-1
			if not work.has("fields"): work.fields=[]
			if erase.button_pressed and k>=0: work.fields.remove_at(k)
			else:
				var field=create_field(host.r,layer,pickers[0].selected,center,params.radius.value,params.gain.value,params.cap.value)
				if field.is_empty():
					host.refresh("需要有效锚点及非退化的绑定姿势")
					return
				if k>=0:
					if work.fields[k].pin==field.pin: field.rest=work.fields[k].rest
					work.fields[k]=field
				else: work.fields.append(field)
		1:
			if erase.button_pressed: work.erase("strip")
			else: work.strip={"terminal":terminal.button_pressed,"swing":swing.button_pressed,"pins":pickers.map(func(p):return p.selected),"from":params.from.value,"to":params.to.value,"round":params.round.value}
		2:
			if erase.button_pressed: work.erase("cut")
			else: work.cut=edge
	if not host.Doc.valid_surface(work,host.r.points.size()):
		host.refresh("请检查锚点和范围。一体末端需绑定至少两点，包含第三点。")
		return
	host.remember()
	for key in ["fields","strip","cut"]:
		if work.has(key): layer[key]=work[key]
		else: layer.erase(key)
	host.seek(host.frame)
	host.refresh("已更新局部形变与裁切")
