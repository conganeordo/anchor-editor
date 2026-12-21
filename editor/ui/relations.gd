extends RefCounted

const Art=preload("res://addons/anchor/core/artwork.gd")
var picking=false

static func linked(l,id):
	if id<0:return false
	if id in l.ids or id in l.get("strip",{}).get("pins",[]):return true
	return l.get("fields",[]).any(func(f):return f.pin==id)

static func status(e,id):
	var pin=e.r.points[id]
	var flags=[]
	if pin.get("locked",false):flags.append("绝对锁定")
	elif pin.fixed:flags.append("固定")
	if e.locked_point(id):flags.append("图层锁定")
	if pin.get("block",false):flags.append("阻断反推")
	if pin.has("parent"):
		flags.append(("跟随" if pin.get("follow",true) else "不跟随")+" #%d"%(pin.parent+1))
	if flags.is_empty():flags.append("可移动")
	return " · ".join(flags)

static func draw(e):
	var s=e.stage
	var id=s.active
	if not s.pins or id<0 or id>=e.r.points.size() or e.playing or e.exporting:return
	var at=s.center()+e.r.points[id].p*s.zoom
	for j in e.r.points.size():
		var child=e.r.points[j]
		var up=child.get("parent",-1)
		if up<0 or (j!=id and up!=id):continue
		var a=s.center()+e.r.points[up].p*s.zoom
		var b=s.center()+child.p*s.zoom
		if a.distance_to(b)<26:continue
		var dir=a.direction_to(b)
		if not child.get("follow",true) or child.get("locked",false):
			e.indicators.draw_dashed_line(a+dir*12,b-dir*12,Color("acacb4"),1.5,5)
		else:
			var head=b-dir*12
			var color=Color("ffbd72") if child.get("block",false) else Color("89e4ff")
			e.indicators.draw_line(a+dir*12,head,color,1.5,true)
			e.indicators.draw_colored_polygon([head,head-dir*9+dir.orthogonal()*4,head-dir*9-dir.orthogonal()*4],color)
	if e.dragging!="" or e.tool!=0:return
	var text="#%d  "%(id+1)+status(e,id)
	var width=minf(s.size.x-8,e.font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x+14)
	var pos=(at+Vector2(16,-34)).clamp(Vector2(4,4),Vector2(s.size.x-width-4,s.size.y-26))
	e.indicators.draw_rect(Rect2(pos,Vector2(width,22)),Color("14141bea"))
	e.indicators.draw_string(e.font,pos+Vector2(7,15),text,HORIZONTAL_ALIGNMENT_LEFT,width-12,12,Color("e2ddff"))

func toggle(e):
	picking=not picking
	e.playing=false
	e.stage.handles.visible=false
	e.refresh("点击画布查看该处图层 · Esc 取消" if picking else "已退出遮挡检查")

static func source(r):
	var frame=-1
	for k in r.clips[r.current].get("order",[]):
		if k.t>r.cursor:break
		frame=k.t
	return frame

func inspect(e,p):
	picking=false
	e.playing=false
	var key=source(e.r)
	var popup=PopupMenu.new()
	popup.name="LayerStack"
	e.add_child(popup)
	var title="默认顺序" if key<0 else "第 %d 帧绘制顺序关键帧"%key
	popup.add_item("当前第 %d 帧 · "%e.frame+title+"  ↓ 从前到后",1000000)
	popup.set_item_disabled(0,true)
	var order=e.r.draw_order(-1,true)
	for rank in order.size():
		var i=order[rank]
		var l=e.r.layers[i]
		if not l.visible or l.get("opacity",1.0)<=0:continue
		var local=e.stage.local_at(i,p)
		if local==null or not Art.hit(l,local):continue
		if l.has("cut"):
			var geo=e.stage.geo[i]
			var a=geo[l.cut[0]]
			if (geo[l.cut[1]]-a).cross(p-a)<0:continue
		var suffix="   锁定" if l.get("locked",false) else ""
		popup.add_item("%d   %s   ·  %d%%"%[rank+1,l.title,roundi(100*l.get("opacity",1.0))]+suffix,i)
	if popup.item_count==1:
		popup.add_item("这里没有可见像素",1000001)
		popup.set_item_disabled(1,true)
	if key>=0:
		popup.add_separator()
		popup.add_item("定位绘制顺序关键帧",1000002)
	popup.id_pressed.connect(func(id):
		if id==1000002:
			e.channel="order"
			e.seek(key)
			e.timeline.reveal()
		elif id<e.r.layers.size():e.select(id))
	popup.popup_hide.connect(popup.queue_free)
	popup.position=Vector2i(e.get_screen_transform()*(e.stage.position+e.stage.center()+p*e.stage.zoom))
	popup.popup()
	e.refresh(title)
