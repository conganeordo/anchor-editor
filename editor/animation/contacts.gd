extends RefCounted
const Check=preload("res://addons/anchor/core/contacts.gd")
const Form=preload("../ui/rig_form.gd")

static func label(r,i):
	return "%d %s"%[i+1,r.points[i].get("title","锚点")]

# Compare the evaluated result in world space with the authored contact.
# A different measured displacement lets a game developer test speed mismatch.
static func error_at(r,c,t,measured):
	if t<c.start or t>c.end or c.weight<=0: return {}
	var u=(t-c.start)/float(maxi(1,c.end-c.start))
	var pos=Vector2.ZERO
	var flags=[]
	for j in c.pins.size():
		var id=c.pins[j]
		var a=r.points[id]
		var diff=a.p+measured*u-c.targets[j]
		if absf(diff.x)>absf(pos.x): pos.x=diff.x
		if absf(diff.y)>absf(pos.y): pos.y=diff.y
		if r.locked(id) or a.fixed: flags.append("锁定")
		if a.has("attachment") and r.control(id).get("follow",true): flags.append("局部继承")
		if a.has("rail"): flags.append("滑轨")
	if r.mode!=2:
		for edge in r.edges():
			if edge[0] not in c.pins and edge[1] not in c.pins: continue
			if absf(r.points[edge[0]].p.distance_to(r.points[edge[1]].p)-edge[2])>maxf(c.tolerance,0.01):
				flags.append("长度冲突")
				break
	var angle=0.0
	if c.pins.size()==2:
		var dir=r.points[c.pins[1]].p-r.points[c.pins[0]].p
		if dir.length()<0.0001: flags.append("方向重合")
		else: angle=rad_to_deg((c.targets[1]-c.targets[0]).angle_to(dir))
	var ease=t<c.start+c.ease_in or t>c.end-c.ease_out
	if not ease and maxf(absf(pos.x),absf(pos.y))>c.tolerance: flags.append("超差")
	return {"drift":pos,"angle":angle,"flags":flags,"ease":ease}

static func report(r,c,t,measured):
	var result=error_at(r,c,t,measured)
	if result.is_empty(): return "已释放"
	return "%s  ΔX %+.2f  ΔY %+.2f px  Δθ %+.2f°  %s"%[
		"缓动" if result.ease else "接触",result.drift.x,result.drift.y,result.angle," · ".join(result.flags)]

static func markers(timeline):
	var e=timeline.e
	var line=0
	for c in e.r.clips[e.r.current].get("contacts",[]):
		if c.weight<=0: continue
		var left=maxf(timeline.hsplit+2,timeline.px(c.start))
		var right=minf(timeline.size.x-5,timeline.px(c.end)+2)
		if right<=left: continue
		var active=e.stage.active in c.pins
		var color=Color("75d9ed") if active else Color("937bcf")
		var y=timeline.HEADER+17+(line%2)*4
		timeline.fill(left,y,right-left,3,Color(color,0.42))
		var a=maxf(left,timeline.px(c.start+c.ease_in))
		var b=minf(right,timeline.px(c.end-c.ease_out)+2)
		if b>a: timeline.fill(a,y,b-a,3,color)
		line+=1
		if active and c.start<=e.frame and e.frame<=c.end:
			var text=report(e.r,c,e.frame,c.displacement)
			timeline.fill(timeline.hsplit+2,timeline.size.y-20,390,20,Color("121213ef"))
			timeline.label(timeline.hsplit+8,timeline.size.y-5,text,color,12)

static func build(r,ids,start,end,ease_in,ease_out,displacement,weight,tolerance,skip=-1):
	var layer_clip=r.clips[r.current]
	var previous=layer_clip.get("contacts",[]).duplicate(true)
	if skip>=0: previous.remove_at(skip)
	var preview=preload("res://addons/anchor/rigging/rig.gd").new()
	preview.points=r.points.duplicate(true)
	preview.layers=r.layers.duplicate(true)
	preview.current=r.current
	preview.clips=r.clips.duplicate(true)
	preview.mode=r.mode
	preview.clips[r.current].contacts=previous
	preview.ensure_rest()
	preview.sample(start)
	var c={"pins":ids.duplicate(),"targets":ids.map(func(id):return preview.points[id].p),
		"start":start,"end":end,"ease_in":ease_in,"ease_out":ease_out,
		"displacement":displacement,"weight":weight,"tolerance":tolerance}
	previous.append(c)
	if not Check.valid(previous,r.duration,r.points.size()): return {}
	return c

static func put(e,index,c):
	if c.is_empty(): return "检查时间范围、缓动长度、重复占用或两点重合"
	var r=e.r
	var clip=r.clips[r.current]
	var changes=clip.get("contacts",[]).duplicate(true)
	if index<0: changes.append(c)
	else: changes[index]=c
	if not Check.valid(changes,r.duration,r.points.size()): return "区间冲突"
	e.remember()
	r.ensure_rest()
	clip.contacts=changes
	e.stage.active=c.pins[0]
	e.seek(c.start)
	e.refresh(report(r,c,c.start,c.displacement))
	return ""

static func show(e):
	var r=e.r
	if r.points.is_empty():
		e.refresh("请先添加锚点")
		return
	var d=Form.new()
	d.name="ContactIntervals"
	var contacts=r.clips[r.current].get("contacts",[])
	var items=["新增区间"]
	var selected=0
	for k in contacts.size():
		var c=contacts[k]
		items.append("%s  %d–%d"%[label(r,c.pins[0]),c.start,c.end])
		if e.stage.active in c.pins and c.start<=e.frame and e.frame<=c.end: selected=k+1
	var which=d.choice("区间",items,selected)
	var labels=range(r.points.size()).map(func(i):return label(r,i))
	var main=d.choice("位置点",labels,maxi(0,e.stage.active))
	var second=d.choice("方向点",["无"]+labels,0)
	var start=d.number("接触帧",e.frame,0,r.duration,1)
	var end=d.number("最后接触帧",e.frame,0,r.duration,1)
	var enter=d.number("进入缓动",0,0,r.duration,1)
	var leave=d.number("释放缓动",0,0,r.duration,1)
	var weight=d.number("目标权重",1)
	var tol=d.number("误差 px",0.5,0,10000,0.1)
	var unit=d.choice("参考移动",["区间位移 px","速度 px/s"],0)
	var x=d.number("X",0,-100000,100000,0.01)
	var y=d.number("Y",0,-100000,100000,0.01)
	var remove=Button.new()
	remove.text="解除此区间"
	var check=Button.new()
	check.text="按输入值测滑动"
	d.grid.add_child(remove)
	d.grid.add_child(check)
	var read=func(index):
		var c=contacts[index-1] if index>0 else {}
		remove.disabled=index==0
		check.disabled=index==0
		main.select(c.pins[0] if index>0 else maxi(0,e.stage.active))
		second.select(c.pins[1]+1 if index>0 and c.pins.size()>1 else 0)
		start.value=c.get("start",roundi(e.frame))
		end.value=c.get("end",start.value+4)
		enter.value=c.get("ease_in",0)
		leave.value=c.get("ease_out",0)
		weight.value=c.get("weight",1.0)
		tol.value=c.get("tolerance",0.5)
		unit.select(0)
		x.value=c.get("displacement",Vector2.ZERO).x
		y.value=c.get("displacement",Vector2.ZERO).y
		d.info.text="从起始帧取位置，区间外自动释放。锁定和局部继承优先。"
	read.call(selected)
	which.item_selected.connect(read)
	var displacement=func():
		var v=Vector2(x.value,y.value)
		return v if unit.selected==0 else v*(end.value-start.value)/r.fps
	check.pressed.connect(func():
		var c=contacts[which.selected-1]
		d.info.text=report(r,c,e.frame,displacement.call()))
	remove.pressed.connect(func():
		e.remember()
		contacts.remove_at(which.selected-1)
		e.seek(e.frame)
		e.close_dialog(d))
	d.open(e,"接触区间 · 当前帧 %d"%e.frame,func():
		var ids=[main.selected]
		if second.selected>0: ids.append(second.selected-1)
		var index=which.selected-1
		var c=build(r,ids,int(start.value),int(end.value),int(enter.value),int(leave.value),
			displacement.call(),weight.value,tol.value,index)
		return put(e,index,c))
