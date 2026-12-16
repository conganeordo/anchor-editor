extends Control
## Dope sheet. The document stores frame numbers; pixels only live here.
const Tracks=preload("res://tracks.gd")
const TEXT=Color("dfe7f4")
const SUB=Color("96a8bf")
const INK=Color("101621")
const LINE=Color("2a3446")
const MINT=Color("68edc5")
const ORANGE=Color("ffac6e")
const BLUE=Color("87baff")
const GAP=7
const HEADER=46
const RULER=26
const ROW=28
var editor: WeakRef
var e:
	get: return editor.get_ref()
var states=[]
var selections=[]
var copied=[]
var buttons=[]
var first=0
var zoom=1.0
var origin=0.0
var action=""
var start=Vector2.ZERO
var endpoint=Vector2.ZERO
var base_first=0
var base_time=0.0
var base_height=0
var delta=0
var drag_copy=false
var hold_lane={}
var focused=false
var signature=[]
var old_selection=[]
var mouse_at=Vector2(-100,-100)
var pinned=false
var hsplit=238.0

func setup(owner):
	editor=weakref(owner)
	mouse_filter=Control.MOUSE_FILTER_STOP
	clip_contents=true
	mouse_exited.connect(func():
		mouse_at=Vector2(-100,-100)
		queue_redraw())

func reset():
	selections.clear()
	copied.clear()
	signature=[]
	first=0
	zoom=1.0
	origin=0
	action=""
	pinned=false
	focused=false
	queue_redraw()

func detach():
	selections.clear()
	focused=false
	action=""
	pinned=false
	queue_redraw()

func active():
	if pinned: return Tracks.lane("event")
	if e.channel=="p" and e.stage.active>=0: return Tracks.lane("p",e.stage.active)
	if e.subject()!=null: return Tracks.lane(e.channel,e.stage.selected)
	return Tracks.lane("pose")

func update_lanes():
	var key=[e.r.current,e.stage.selected,e.stage.active,e.r.layers.size(),e.r.points.size(),e.r.duration]
	if key!=signature:
		if signature.size() and (key[0]!=signature[0] or key[3]!=signature[3] or key[4]!=signature[4]):
			selections.clear()
			if key[3]!=signature[3] or key[4]!=signature[4]: copied.clear()
			first=0
			origin=0
			zoom=1
		signature=key
	if action not in ["keys","rect"]:
		states=Tracks.rows(e.r,e.stage.selected,e.stage.active)
	first=clampi(first,0,maxi(0,states.size()-rows_visible()))
	if e.playing and (e.frame<origin or e.frame>origin+span()):
		origin=clampf(e.frame,0,e.LAST-span())

func reveal():
	update_lanes()
	var item=active()
	for i in states.size():
		if Tracks.same(item,states[i]):
			if i<first: first=i
			if i>=first+rows_visible(): first=i-rows_visible()+1
			break
	if e.frame<origin or e.frame>origin+span():
		origin=clampf(e.frame-span()*0.5,0,e.LAST-span())
	queue_redraw()

func rows_visible():
	return maxi(1,floori((size.y-HEADER-RULER-6)/ROW))

func span():
	return e.LAST/zoom

func spacing():
	return (size.x-hsplit-40)/span()

func px(t):
	return hsplit+17+(t-origin)*spacing()

func time_at(x):
	return origin+(x-hsplit-17)/spacing()

func snapped_time(x):
	return clampi(roundi(time_at(x)),0,e.LAST)

func row_y(i):
	return HEADER+RULER+(i-first+0.5)*ROW

func row_at(y):
	return first+floori((y-HEADER-RULER)/ROW)

func label(x,y,title,c=TEXT,fs=13,w=-1,align=HORIZONTAL_ALIGNMENT_LEFT):
	draw_string(e.font,Vector2(x,y),title,align,w,fs,c)

func fill(x,y,w,h,c):
	draw_rect(Rect2(x,y,w,h),c)

func tool(x,w,title,fn,on=false,tip=""):
	var box=Rect2(x,10,w,29)
	var over=box.has_point(mouse_at)
	var style=StyleBoxFlat.new()
	style.bg_color=MINT if on else (Color("43516a") if over else Color("293344"))
	style.set_corner_radius_all(5)
	draw_style_box(style,box)
	label(x+3,29,title,INK if on else TEXT,13,w-6,HORIZONTAL_ALIGNMENT_CENTER)
	buttons.append([box,fn,tip])

func _draw():
	if not editor or not e: return
	update_lanes()
	buttons.clear()
	fill(0,0,size.x,size.y,INK)
	fill(0,0,size.x,HEADER,Color("1b212c"))
	fill(0,0,size.x,3,LINE)
	fill(size.x/2-32,1,64,3,SUB)
	tool(12,54,"暂停" if e.playing else "播放",e.toggle_play,true,"空格 · 播放或暂停")
	tool(72,35,"|◀",go.bind(0),false,"回到第一帧")
	tool(112,34,"‹",step_key.bind(-1),false,"上一关键帧")
	tool(151,34,"›",step_key.bind(1),false,"下一关键帧")
	label(198,29,"%d / %d · %d fps"%[e.frame,e.LAST,e.r.fps],TEXT,13,136)
	tool(332,77,"◆  记录",insert_key,false,"K · 在当前轨道记录")
	tool(414,58,"删除",remove_keys,false,"Delete · 删除选中关键帧")
	tool(477,73,"自动记录",e.toggle_auto,e.auto_key)
	tool(556,65,"洋葱皮",e.toggle_onion,e.onion,"显示前后三帧")
	tool(630,116,e.r.current,e.clip_menu,false,"切换或管理动画片段")
	tool(752,66,"＋片段",e.new_clip)
	tool(824,73,"时长",e.clip_settings,false,"修改结束帧和帧率")
	tool(903,99,e.curve_name(),e.edit_curve,false,"当前帧之后的插值")
	tool(1008,72,"事件",e.add_event)
	tool(size.x-208,42,"−",set_zoom.bind(0.5,px(e.frame)))
	tool(size.x-160,92,"%d%% 适配"%roundi(zoom*100),fit_view)
	tool(size.x-62,48,"＋",set_zoom.bind(2.0,px(e.frame)))
	fill(0,HEADER,size.x,RULER,Color("151b26"))
	label(16,HEADER+18,"轨道   %02d"%states.size(),SUB,13)
	label(hsplit-108,HEADER+18,"缩放  Ctrl + 滚轮",SUB,11)
	var step=1
	var magnitude=1
	while spacing()*step<48:
		if step==magnitude: step=magnitude*2
		elif step==magnitude*2: step=magnitude*5
		else:
			magnitude*=10
			step=magnitude
	var fraction=5 if step%5==0 else (2 if step%2==0 else 1)
	var minor=maxi(1,int(step/fraction))
	var current=active()
	for i in range(first,mini(first+rows_visible(),states.size())):
		var y=row_y(i)
		var item=states[i]
		var on=Tracks.same(item,current)
		var tint=color_for(item)
		fill(0,y-ROW/2,hsplit,ROW-1,Color("26413f") if on else Color("1b222e"))
		fill(hsplit,y-ROW/2,size.x-hsplit,ROW-1,Color("172e30") if on else Color("141b26"))
		fill(12,y-6,3,12,tint)
		label(24,y+5,item.title,MINT if on else TEXT,13,hsplit-64)
		label(hsplit-40,y+4,str(Tracks.times(e.r,item).size()),SUB,11,27,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in range(int(ceil(origin/minor))*minor,mini(e.LAST,floori(origin+span()))+1,minor):
		var x=px(i)
		if i%step==0:
			label(x-20,HEADER+16,str(i),SUB,11,40,HORIZONTAL_ALIGNMENT_CENTER)
			fill(x,HEADER+19,1,size.y-HEADER-19,LINE)
		else: fill(x,HEADER+20,1,5,Color("415067"))
	for i in range(first,mini(first+rows_visible(),states.size())):
		var item=states[i]
		var y=row_y(i)
		var times=Tracks.times(e.r,item)
		var tint=color_for(item)
		if times.size()>1:
			var x0=maxf(px(times.min()),hsplit+2)
			var x1=minf(px(times.max()),size.x-6)
			if x1>x0: fill(x0,y-1,x1-x0,2,Color(tint,0.30))
		for t in times:
			var x=px(t)
			if x<hsplit+3 or x>size.x-6: continue
			var selected=has_mark(item,t)
			if selected: draw_circle(Vector2(x,y),9,Color("eef7ff"),false,1.5,true)
			diamond(x,y,tint)
			if item.prop=="event":
				label(x+11,y+4,Tracks.entry(e.r,item,t).value,ORANGE,11,80)
			if selected and action=="keys" and delta!=0:
				var dest=px(t+delta)
				if dest>=hsplit+5: diamond(dest,y,Color.WHITE)
	var x=px(e.frame)
	if x>hsplit and x<size.x-6:
		fill(x-1,HEADER+20,2,size.y-HEADER-20,ORANGE)
		draw_colored_polygon([Vector2(x-6,HEADER+17),Vector2(x+6,HEADER+17),Vector2(x,HEADER+25)],ORANGE)
	if action=="rect":
		var rect=Rect2(start,endpoint-start).abs()
		draw_rect(rect,Color(MINT,0.12))
		draw_rect(rect,MINT,false,1)
	if states.size()>rows_visible():
		var unit=(size.y-HEADER-RULER-6)/states.size()
		fill(size.x-6,HEADER+RULER+first*unit,4,rows_visible()*unit,Color("64758d"))
	if zoom>1.0:
		var unit=(size.x-hsplit)/e.LAST
		fill(hsplit+origin*unit,size.y-5,span()*unit,4,BLUE)

func diamond(x,y,color):
	draw_colored_polygon([Vector2(x,y-6),Vector2(x+6,y),Vector2(x,y+6),Vector2(x-6,y)],color)

func color_for(item):
	match item.prop:
		"pose": return MINT
		"event": return ORANGE
		"p": return BLUE
		"variant": return Color("ef9ac7")
		"opacity": return Color("bbc2d6")
		_: return Color("ad9cf3")

func has_mark(item,t):
	return selections.any(func(m): return Tracks.same(m.lane,item) and m.t==t)

func select_lane(item):
	pinned=item.prop=="event"
	if item.prop=="p":
		e.stage.active=item.idx
		e.channel="p"
	elif item.prop in e.r.Motion.LAYER_PROPERTIES:
		if e.stage.selected!=item.idx: e.select(item.idx)
		e.channel=item.prop
	else: e.channel="pose"
	e.panels.stale=true
	e.stage.queue_redraw()
	e.queue_redraw()
	queue_redraw()

func go(t):
	e.animating=true
	e.playing=false
	e.seek(t)
	queue_redraw()

func step_key(direction):
	var times=Tracks.times(e.r,active())
	if times.is_empty(): return
	times.sort()
	if direction<0: times.reverse()
	for t in times:
		if (t-e.frame)*direction>0:
			go(t)
			reveal()
			return
	go(times.front())
	reveal()

func insert_key():
	if pinned: e.add_event()
	else: e.manual_key()

func set_zoom(factor,anchor):
	anchor=clampf(anchor,hsplit+18,size.x-24)
	var t=time_at(anchor)
	zoom=clampf(zoom*factor,1,maxf(e.LAST/3.0,1))
	origin=clampf(t-(anchor-hsplit-17)/spacing(),0,e.LAST-span())
	queue_redraw()

func fit_view():
	zoom=1
	origin=0
	queue_redraw()

func _get_tooltip(at):
	for b in buttons:
		if b[0].has_point(at): return b[2]
	if at.y<7: return "拖动调整时间轴高度"
	if at.y<HEADER: return ""
	if at.y<HEADER+RULER: return "点击定位 · Ctrl + 滚轮缩放 · 中键平移"
	var i=row_at(at.y)
	if i>=0 and i<states.size():
		if at.x<hsplit: return states[i].title
		return "拖动移动帧 · Ctrl 拖动复制 · Shift 加选 · 拖空白框选"
	return ""

func _gui_input(event):
	if e.dialog_open or e.exporting: return
	if event is InputEventMouseMotion:
		mouse_at=event.position
		mouse_default_cursor_shape=Control.CURSOR_VSIZE if event.position.y<=6 else Control.CURSOR_ARROW
		queue_redraw()
		if action!="": motion(event)
	elif event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			if event.pressed:
				var direction=1 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1
				if event.ctrl_pressed: set_zoom(pow(1.3,direction),event.position.x)
				elif event.shift_pressed: origin=clampf(origin-direction*span()/8,0,e.LAST-span())
				else: first=clampi(first-direction,0,maxi(0,states.size()-rows_visible()))
				queue_redraw()
			return
		if event.pressed: press(event)
		else: release(event.position)

func press(event):
	get_viewport().gui_release_focus()
	focused=true
	start=event.position
	endpoint=start
	base_height=e.timeline_height
	if start.y<6:
		action="resize"
		return
	if event.button_index==MOUSE_BUTTON_MIDDLE:
		action="pan"
		base_first=first
		base_time=origin
		return
	for b in buttons:
		if b[0].has_point(start):
			b[1].call()
			return
	if start.y<HEADER: return
	if start.y<HEADER+RULER:
		if start.x<hsplit: return
		action="scrub"
		selections.clear()
		go(snapped_time(start.x))
		return
	var i=row_at(start.y)
	if i<0 or i>=states.size(): return
	var item=states[i]
	hold_lane=item
	if start.x<hsplit:
		selections.clear()
		select_lane(item)
		return
	var closest=-1
	var dist=9.0
	for t in Tracks.times(e.r,item):
		if absf(px(t)-start.x)<dist:
			closest=t
			dist=absf(px(t)-start.x)
	if closest>=0:
		var existing=has_mark(item,closest)
		if event.shift_pressed and existing:
			selections=selections.filter(func(m): return not (m.t==closest and Tracks.same(m.lane,item)))
			queue_redraw()
			return
		if not existing:
			if not event.shift_pressed: selections.clear()
			selections.append({"lane":item,"t":closest})
		action="keys"
		delta=0
		drag_copy=event.ctrl_pressed
		select_lane(item)
		go(closest)
		if event.double_click:
			action=""
			if pinned: e.add_event()
			else: e.edit_curve()
	else:
		if not event.shift_pressed: selections.clear()
		old_selection=selections.duplicate()
		action="rect"
		if event.double_click:
			select_lane(item)
			go(snapped_time(start.x))
			insert_key()
			action=""

func motion(event):
	endpoint=event.position
	match action:
		"resize":
			e.timeline_height=clampi(e.timeline_height-roundi(event.relative.y),194,int(e.size.y)-428)
			e.layout(false)
			e.queue_redraw()
		"pan":
			origin=clampf(base_time-(endpoint.x-start.x)/spacing(),0,e.LAST-span())
			first=clampi(base_first-roundi((endpoint.y-start.y)/ROW),0,maxi(0,states.size()-rows_visible()))
		"scrub": go(snapped_time(endpoint.x))
		"keys":
			delta=roundi((endpoint.x-start.x)/spacing())
		"rect":
			var rect=Rect2(start,endpoint-start).abs()
			selections=old_selection.duplicate()
			for i in range(first,mini(first+rows_visible(),states.size())):
				for t in Tracks.times(e.r,states[i]):
					if rect.has_point(Vector2(px(t),row_y(i))) and not has_mark(states[i],t):
						selections.append({"lane":states[i],"t":t})

func release(at):
	var prev=action
	action=""
	if prev=="keys" and delta!=0:
		apply_batch(Tracks.gather(e.r,selections),delta,drag_copy)
	elif prev=="rect" and at.distance_to(start)<4:
		select_lane(hold_lane)
		go(snapped_time(start.x))
	if prev in ["keys","scrub","rect"]: e.panels.stale=true
	queue_redraw()

func apply_batch(batch,shift,copy):
	var err=Tracks.validate_move(e.r,batch,shift,copy)
	if err!="":
		e.refresh(err)
		return
	e.remember()
	Tracks.move(e.r,batch,shift,copy)
	selections.clear()
	for m in batch: selections.append({"lane":m.lane,"t":m.key.t+shift})
	go(selections.front().t)
	e.refresh(("复制" if copy else "移动")+" %d 个关键帧"%batch.size())
	reveal()

func remove_keys():
	var targets=selections.duplicate()
	if targets.is_empty(): targets.append({"lane":active(),"t":roundi(e.frame)})
	var batch=Tracks.gather(e.r,targets)
	if batch.is_empty():
		e.refresh("当前帧没有关键帧")
		return
	e.remember()
	for m in batch: Tracks.erase(e.r,m.lane,m.key.t)
	selections.clear()
	go(roundi(e.frame))
	e.refresh("已删除 %d 个关键帧"%batch.size())

func copy_keys():
	var items=selections.duplicate()
	if items.is_empty(): items.append({"lane":active(),"t":roundi(e.frame)})
	copied=Tracks.gather(e.r,items)
	e.refresh("已复制 %d 个关键帧"%copied.size() if not copied.is_empty() else "请选择关键帧")

func paste_keys():
	if copied.is_empty():
		e.refresh("请先复制关键帧")
		return
	var batch=copied.duplicate(true)
	if batch.size()==1 and active().prop==batch[0].lane.prop:
		batch[0].lane=active()
	var earliest=batch.map(func(m): return m.key.t).min()
	if batch.size()==1 and active().prop!=batch[0].lane.prop:
		e.refresh("请选择相同类型的轨道")
		return
	apply_batch(batch,roundi(e.frame)-earliest,true)
