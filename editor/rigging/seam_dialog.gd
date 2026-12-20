extends ConfirmationDialog

const COLORS=[Color("65dcff"),Color("ffbf61")]
var host
var source
var other
var saved
var reverse
var action
var details
var inputs={}
var spans=[[],[]]
var views=[]
var options=[]
var current=-1
const MODES=["weld","region","shared","section","angle","distance","probe"]
var kind=OptionButton.new()
var off=CheckBox.new()
var guidance=Label.new()
var defaults={}

static func launch(e):
	var i=e.stage.selected
	if i<0 or not e.r.layers[i].has("coords") or e.r.layers[i].get("locked",false):
		e.refresh("请选中已生成网格的未锁定图层")
		return
	var ids=range(e.r.layers.size()).filter(func(j):
		return j!=i and e.r.layers[j].has("coords") and not e.r.layers[j].get("locked",false))
	if ids.is_empty():
		e.refresh("需要第二个未锁定的网格图层")
		return
	var dialog=load("res://editor/rigging/seam_dialog.gd").new()
	dialog.build(e,i,ids)

func build(e,i,ids):
	host=e
	source=i
	options=ids
	e.dialog_open=true
	e.playing=false
	e.add_child(self)
	title="图层接缝  ·  "+e.r.layers[i].title
	ok_button_text="应用"
	cancel_button_text="取消"
	dialog_hide_on_ok=false
	var box=VBoxContainer.new()
	add_child(box)
	var bar=HBoxContainer.new()
	box.add_child(bar)
	saved=OptionButton.new()
	saved.add_item("新建接缝")
	for s in e.r.layers[i].get("seams",[]):
		saved.add_item("→ "+e.r.layers[s.other].title+"  "+str(s.edge))
	bar.add_child(saved)
	saved.item_selected.connect(load_seam)
	other=OptionButton.new()
	for j in ids: other.add_item(e.r.layers[j].title)
	bar.add_child(other)
	other.item_selected.connect(func(_v):
		spans[1]=[]
		refresh())
	reverse=Button.new()
	reverse.text="反转右侧"
	reverse.pressed.connect(func():
		spans[1].reverse()
		refresh())
	bar.add_child(reverse)
	action=Button.new()
	action.text="删除"
	action.disabled=true
	action.pressed.connect(erase)
	bar.add_child(action)
	var row=HBoxContainer.new()
	box.add_child(row)
	for n in ["双侧焊接","区域跟随 → 右侧不动","共享右侧网格","截面保形","夹角修正","距离修正","像素验收区"]: kind.add_item(n)
	row.add_child(kind)
	kind.item_selected.connect(func(_index): refresh())
	var swap=Button.new()
	swap.text="交换两侧"
	swap.tooltip_text="重新从另一侧创建约束，右侧作为刚性参照"
	swap.pressed.connect(swap_sides)
	row.add_child(swap)
	var auto=Button.new()
	auto.text="建议接口"
	auto.pressed.connect(suggest)
	row.add_child(auto)
	off.text="暂停此约束"
	row.add_child(off)
	box.add_child(guidance)
	var pair=HBoxContainer.new()
	box.add_child(pair)
	for side in 2:
		var view=Control.new()
		view.custom_minimum_size=Vector2(328,220)
		view.mouse_default_cursor_shape=Control.CURSOR_CROSS
		pair.add_child(view)
		views.append(view)
		view.draw.connect(preview.bind(side))
		view.gui_input.connect(pick.bind(side))
	var fields=GridContainer.new()
	fields.columns=4
	box.add_child(fields)
	for spec in [["overlap","有向重叠 px",0,-10000,10000],["radius","过渡半径 px",24,0,100000],
			["width","最低宽度比",0.85,0,1],["limit","最大拉伸比",1.15,1,10],
			["slide","滑移半径 px",0,0,10000],["area","最低面积比",0.1,0,1],
			["start","驱动起点",0,-100000,100000],["end","驱动终点",90,-100000,100000]]:
		var label=Label.new()
		label.text=spec[1]
		fields.add_child(label)
		var spin=SpinBox.new()
		spin.min_value=spec[3]
		spin.max_value=spec[4]
		spin.step=0.01
		spin.value=spec[2]
		spin.custom_minimum_size.x=140
		fields.add_child(spin)
		inputs[spec[0]]=spin
		defaults[spec[0]]=spec[2]
	details=Label.new()
	box.add_child(details)
	canceled.connect(host.close_dialog.bind(self))
	confirmed.connect(commit)
	refresh()
	popup_centered()

func layer(side):
	return host.r.layers[source if side==0 else options[other.selected]]

func load_seam(index):
	current=index-1
	action.disabled=current<0
	if current<0:
		spans=[[],[]]
		kind.select(0)
		off.button_pressed=false
		for k in inputs: inputs[k].value=defaults[k]
	else:
		var s=layer(0).seams[current]
		if s.other not in options:
			saved.select(0)
			load_seam(0)
			details.text="请先解锁另一侧图层"
			return
		other.select(options.find(s.other))
		spans=[s.edge.duplicate(),s.paired.duplicate()]
		kind.select(MODES.find(s.get("mode","weld")))
		off.button_pressed=s.get("disabled",false)
		for k in inputs: inputs[k].value=s.get(k,defaults[k])
	refresh()

func bounds(side):
	var l=layer(side)
	var room=views[side].size-Vector2(26,26)
	var extent=l.size*minf(room.x/l.size.x,room.y/l.size.y)
	return Rect2((views[side].size-extent)/2,extent)

func preview(side):
	var view=views[side]
	var l=layer(side)
	var rect=bounds(side)
	view.draw_rect(Rect2(Vector2.ZERO,view.size),Color("19191d"))
	view.draw_texture_rect(l.assets[l.variant].tex,rect,false)
	for uv in l.coords: view.draw_circle(rect.position+uv*rect.size,2,Color("aaaaff99"))
	var prev
	for id in spans[side]:
		var p=rect.position+l.coords[id]*rect.size
		view.draw_circle(p,5,COLORS[side])
		if prev!=null:
			view.draw_line(prev,p,COLORS[side],2,true)
			var v=(prev-p).normalized()*13
			for a in [-0.48,0.48]: view.draw_line(p,p+v.rotated(a),COLORS[side],3,true)
		prev=p

func pick(event,side):
	if not event is InputEventMouseButton or not event.pressed: return
	if event.button_index==MOUSE_BUTTON_RIGHT:
		spans[side]=[]
		refresh()
		return
	if event.button_index!=MOUSE_BUTTON_LEFT: return
	var l=layer(side)
	var rect=bounds(side)
	var best=-1
	var dist=18
	for i in l.coords.size():
		var d=event.position.distance_to(rect.position+l.coords[i]*rect.size)
		if d<dist:
			best=i
			dist=d
	if best<0: return
	if spans[side].size()==2: spans[side]=[]
	if best not in spans[side]: spans[side].append(best)
	refresh()

func swap_sides():
	if current>=0:
		details.text="请先选择新建接缝。已保存的约束请在原侧编辑。"
		return
	var i=source
	source=options[other.selected]
	options[other.selected]=i
	other.set_item_text(other.selected,host.r.layers[i].title)
	title="图层接缝  ·  "+host.r.layers[source].title
	saved.clear()
	saved.add_item("新建接缝")
	for s in layer(0).get("seams",[]): saved.add_item("→ "+host.r.layers[s.other].title+"  "+str(s.edge))
	spans.reverse()
	refresh()

func suggest():
	var best=INF
	var center=Vector2.ZERO
	var cloud=[host.r.raw_geometry(layer(0)),host.r.raw_geometry(layer(1))]
	for i in layer(0).ids:
		if i in layer(1).ids:
			center=host.r.points[i].p
			best=0
			break
	if best>0:
		for a in cloud[0]:
			var b=cloud[1][cloud[1].size()-1]
			var d=a.distance_squared_to(b)
			if d<best:
				best=d
				center=(a+b)/2
		for side in [1,0,1]:
			var close=cloud[side][0]
			for p in cloud[side]:
				if p.distance_squared_to(center)<close.distance_squared_to(center): close=p
			center=close
	var axis=Vector2.RIGHT
	var margin=32.0
	for side in 2:
		var l=layer(side)
		var pts=cloud[side]
		var img=l.assets[l.variant].tex.get_image()
		var pickable=[]
		for k in pts.size():
			var px=Vector2i(l.coords[k]*Vector2(img.get_size()-Vector2i.ONE))
			if img.get_pixelv(px.clamp(Vector2i.ZERO,img.get_size()-Vector2i.ONE)).a>=0.5: pickable.append(k)
		if pickable.size()<2:
			details.text="实色顶点不足，请细分或补画透明边缘"
			return
		if side==0:
			var direction=pts[1]-pts[0] if l.size.x<=l.size.y else pts[3]-pts[0]
			axis=direction.normalized()
		var w=minf(l.size.x,l.size.y)*0.24
		spans[side]=[]
		for signum in [-1,1]:
			var t=center+axis*w*signum
			var nearest=pickable[0]
			for k in pickable:
				if pts[k].distance_squared_to(t)<pts[nearest].distance_squared_to(t): nearest=k
			pickable.erase(nearest)
			spans[side].append(nearest)
			var uv=l.coords[nearest]
			for ray in [Vector2.RIGHT,Vector2.LEFT,Vector2.DOWN,Vector2.UP]:
				for step in 33:
					var probe=uv+ray*step/l.size
					if probe.x<0 or probe.y<0 or probe.x>1 or probe.y>1 or img.get_pixelv(Vector2i(probe*Vector2(img.get_size()-Vector2i.ONE))).a<0.5:
						margin=minf(margin,step)
						break
	inputs.radius.value=maxf(4,margin*2)
	refresh()
	details.text+="  ·  实色余量 %.1f px（最多测 32），建议 ≥ 3 px"%margin

func refresh():
	guidance.text=["双侧共同变形。重叠为零时焊接。","左侧截面中心跟随右侧区间，非零重叠指定浅端最低深度。","左右网格拓扑须一致。左侧仅保留独立贴图与外观。","保护左侧截面宽度。右侧仅作定位参考。","两条线夹角驱动，起止值用度。重叠量为左侧法向修正量。","两条线中点距离驱动，起止值用像素。重叠量为法向修正量。","仅检测。左线指定检查截面，重叠量指定检查深度，最低宽度比指定连续覆盖比例。"][kind.selected]
	for k in inputs:
		inputs[k].editable=kind.selected!=2 and (k!="slide" or kind.selected==1) and (k not in ["start","end"] or kind.selected>=4)
	for view in views: view.queue_redraw()
	get_ok_button().disabled=spans[0].size()!=2 or spans[1].size()!=2
	details.text="每侧依次点选两个边缘顶点，右键清空。重叠 0 为焊接，正负号控制方向。"
	if get_ok_button().disabled: return
	var a=host.r.raw_geometry(layer(0))
	var b=host.r.raw_geometry(layer(1))
	var u=a[spans[0][1]]-a[spans[0][0]]
	var v=b[spans[1][1]]-b[spans[1][0]]
	details.text="接合前两端距离  %.2f / %.2f px     方向夹角 %.1f°"%[
		a[spans[0][0]].distance_to(b[spans[1][0]]),a[spans[0][1]].distance_to(b[spans[1][1]]),rad_to_deg(u.angle_to(v))]
	if u.dot(v)<0: details.text+="  ·  检查配对方向"

func erase():
	if current<0: return
	host.remember()
	layer(0).seams.remove_at(current)
	host.refresh("已删除接缝")
	host.close_dialog(self)

func commit():
	if get_ok_button().disabled: return
	var s={"other":options[other.selected],"edge":spans[0].duplicate(),"paired":spans[1].duplicate()}
	s.mode=MODES[kind.selected]
	s.disabled=off.button_pressed
	for k in inputs: s[k]=inputs[k].value
	var items=layer(0).get("seams",[]).duplicate(true)
	if current<0: items.append(s)
	else: items[current]=s
	var layers=host.r.layers.duplicate()
	layers[source]=layer(0).duplicate()
	layers[source].seams=items
	if not host.r.MeshTools.valid_joins(layers):
		details.text="请检查端点占用、网格拓扑和驱动起止值"
		return
	host.remember()
	layer(0).seams=items
	host.refresh("已应用接缝")
	host.close_dialog(self)
