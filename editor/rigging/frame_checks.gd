extends RefCounted

const Interfaces=preload("res://editor/rigging/interface_check.gd")
const Quality=preload("res://editor/export/quality.gd")
var due=0
var issues=[]
var ignored={}
var scans=0
var elapsed_us=0
var marker=null

func reset():
	issues.clear()
	ignored.clear()
	marker=null
	due=0

func schedule():
	due=Time.get_ticks_msec()+180
	marker=null
	issues.clear()

func update(e):
	if not due or Time.get_ticks_msec()<due:return
	if e.playing or e.dragging!="" or e.exporting or e.dialog_open:return
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):return
	scan(e)

func report(e,id,kind,detail,pos,token):
	var l=e.r.layers[id]
	var key=str([e.r.current,e.frame,l.assets[l.variant].tex.get_instance_id(),id,kind,token])
	issues.append({"id":id,"key":key,"text":l.title+" · "+kind+"  "+detail,"pos":pos})

func scan(e):
	var started=Time.get_ticks_usec()
	due=0
	scans+=1
	issues.clear()
	var geo=e.stage.geo
	var r=e.r
	if geo.size()!=r.layers.size():return
	var values=[]
	Interfaces.new().inspect(r,geo,r.current,e.frame,values)
	for value in values:
		var i=value.index
		if not r.layers[i].visible or not r.layers[value.other].visible:continue
		var pos=(geo[i][value.edge[0]]+geo[i][value.edge[1]])*0.5
		var detail=""
		if value.has("ratio") and value.ratio<value.minimum:
			detail="覆盖 %.0f%% < %.0f%%"%[100*value.ratio,100*value.minimum]
		elif value.hits<7:detail="缺口 %d/7"%[7-value.hits]
		if detail!="":report(e,i,"接缝 → "+r.layers[value.other].title,detail,pos,[value.edge,value.other,detail.left(2)])
	for i in r.layers.size():
		var l=r.layers[i]
		if not l.visible or l.get("opacity",1.0)<=0 or r.is_affine(l):continue
		var uv=r.uvs(l)
		var tris=r.triangles(l)
		var first=-1
		var count=0
		for t in range(0,tris.size(),3):
			var a=tris[t]
			var b=tris[t+1]
			var c=tris[t+2]
			var rest=(uv[b]-uv[a]).cross(uv[c]-uv[a])
			if Quality.flipped(rest,(geo[i][b]-geo[i][a]).cross(geo[i][c]-geo[i][a])):
				if first<0:first=t
				count+=1
		if first>=0:
			var p=(geo[i][tris[first]]+geo[i][tris[first+1]]+geo[i][tris[first+2]])/3
			report(e,i,"翻折","%d 个三角形"%count,p,first)
	elapsed_us=Time.get_ticks_usec()-started
	e.queue_redraw()

func visible_rows():
	return issues.filter(func(row):return not ignored.has(row.key))

func show(e):
	e.playing=false
	scan(e)
	var d=AcceptDialog.new()
	d.name="FrameIssues"
	d.title="当前帧检查 · "+e.r.current+" · 第 %d 帧"%e.frame
	e.dialog_open=true
	e.add_child(d)
	d.ok_button_text="关闭"
	d.confirmed.connect(e.close_dialog.bind(d))
	d.canceled.connect(e.close_dialog.bind(d))
	var box=VBoxContainer.new()
	d.add_child(box)
	var summary=Label.new()
	box.add_child(summary)
	var list=ItemList.new()
	list.custom_minimum_size=Vector2(465,196)
	box.add_child(list)
	var actions=HBoxContainer.new()
	box.add_child(actions)
	var locate=Button.new()
	var skip=Button.new()
	var again=Button.new()
	locate.text="定位"
	skip.text="忽略此项"
	again.text="恢复忽略并复查"
	for b in [locate,skip,again]:actions.add_child(b)
	var fill=func():
		list.clear()
		var rows=visible_rows()
		for item in rows:list.add_item(item.text)
		if rows.size():list.select(0)
		summary.text="翻折与已声明接缝 · %d 项提示 · 已忽略 %d 项 · %.1f ms"%[rows.size(),issues.size()-rows.size(),elapsed_us/1000.0]
		locate.disabled=rows.is_empty()
		skip.disabled=rows.is_empty()
	var jump=func():
		if list.get_selected_items().is_empty():return
		var item=visible_rows()[list.get_selected_items()[0]]
		e.close_dialog(d)
		e.select(item.id)
		e.stage.mesh=true
		e.auto_fit=false
		e.stage.pan=-item.pos*e.stage.zoom
		marker=item.pos
		e.stage.queue_redraw()
		e.message=item.text
		e.queue_redraw()
	locate.pressed.connect(jump)
	list.item_activated.connect(func(_k):jump.call())
	skip.pressed.connect(func():
		if list.get_selected_items().is_empty():return
		ignored[visible_rows()[list.get_selected_items()[0]].key]=true
		fill.call()
		e.queue_redraw())
	again.pressed.connect(func():
		ignored.clear()
		scan(e)
		fill.call())
	fill.call()
	d.popup_centered()

func draw(e):
	if marker==null:return
	var s=e.stage
	e.indicators.draw_circle(s.center()+marker*s.zoom,17,Color("ff905c"),false,3,true)
