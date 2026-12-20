extends RefCounted
const Motion=preload("res://addons/anchor/core/motion.gd")
const Tracks=preload("tracks.gd")

static func register(entries,e):
	entries.append_array([
		["animate","姿势 · 收藏当前姿势",save_pose.bind(e)],
		["animate","姿势 · 粘贴收藏 / 镜像 / 映射",paste_pose.bind(e)],
		["curve","时间轴 · 缩放或反转选中关键帧",retime_form.bind(e)],
		["settings","洋葱皮 · 多帧间隔与锚点轨迹",ghost_form.bind(e)]])
	if e.stage.active>=0:
		entries.append(["link","锚点 · 跟随 / 阻断 / 锁定关键帧",control_form.bind(e)])
		if e.r.points[e.stage.active].has("parent"):
			entries.append(["transform","锚点 · 相对位置关键帧",relative_form.bind(e)])
	if e.stage.selected>=0:
		var stack=e.r.layers[e.stage.selected].get("effects",[])
		for i in stack.size():
			entries.append(["fx","效果 · %d %s 参数关键帧"%[i+1,stack[i].id],effect_form.bind(e,i)])

static func finish(e):
	e.animating=true
	e.timeline.detach()
	e.seek(roundi(e.frame))
	e.refresh("已更新第 %d 帧 · Ctrl+Z 撤销"%e.frame)

static func control_form(e):
	var i=e.stage.active
	var a=e.r.control(i)
	e.form("约束关键帧 · 1 开启，0 关闭",{"跟随":int(a.get("follow",true)),"阻断":int(a.get("block",false)),"锁定当前位置":int(a.get("locked",false))},func(v):
		if not v.all(func(x):return x in ["0","1"]):
			e.refresh("请输入 0 或 1")
			return
		set_control(e,i,v[0]=="1",v[1]=="1",v[2]=="1"))

static func set_control(e,i,follow,block,locked):
	var r=e.r
	var t=roundi(e.frame)
	e.remember()
	r.ensure_rest()
	var pin=r.points[i]
	var keys=Motion.track(pin,r.current,"control",true)
	if keys.is_empty() and t>0:
		Motion.put(keys,0,{"follow":pin.get("follow",true),"block":pin.get("block",false),"locked":pin.get("locked",false),"world":pin.p},"step")
	if r.locked(i) and not locked:
		var track=Motion.track(pin,r.current,"p",true)
		if track.is_empty() and t>0: Motion.put(track,0,r.clips[r.current].rest.p[i],"linear")
		Motion.put(track,t,pin.p,"linear")
	Motion.put(keys,t,{"follow":follow,"block":block,"locked":locked,"world":pin.p},"step")
	finish(e)

static func relative_form(e):
	var i=e.stage.active
	var a=e.r.points[i]
	var p=a.p-e.r.points[a.parent].p
	if a.has("attachment"):
		var offsets=a.get("tracks",{}).get(e.r.current,{}).get("relative",[])
		p=a.attachment.offset if offsets.is_empty() else Motion.sample(offsets,e.frame)
	e.form("局部坐标偏移" if a.has("attachment") else "相对上游 · 仅跟随时生效",{"X":p.x,"Y":p.y},func(v):
		if not v.all(func(x):return x.is_valid_float() and is_finite(x.to_float())): return
		e.remember()
		e.r.ensure_rest()
		var lane=Motion.track(a,e.r.current,"relative",true)
		if lane.is_empty() and e.frame>0: Motion.put(lane,0,p,"linear")
		Motion.put(lane,roundi(e.frame),Vector2(v[0].to_float(),v[1].to_float()),e.curve)
		finish(e))

static func effect_form(e,index):
	var fx=e.r.layers[e.stage.selected].effects[index]
	var current=e.r.Effects.evaluated(fx,e.r)
	var labels={"强度":current.amount,"周期":current.cycles,"阻尼":current.damping,"X":current.x,"Y":current.y}
	if fx.id in e.r.Effects.SECONDARY: labels={"强度":current.amount,"周期":current.cycles,"阻尼":current.damping,"延迟（帧）":current.x,"范围（px）":current.y}
	e.form(fx.id+" · 参数关键帧",labels,func(v):
		if not v.all(func(x):return x.is_valid_float() and is_finite(x.to_float())): return
		var values=v.map(func(x):return x.to_float())
		if values[1]<1 or values[1]>100 or values[2]<0.01 or values[2]>5:
			e.refresh("周期 1–100，阻尼 0.01–5")
			return
		e.remember()
		for j in values.size():
			var prop=e.r.Effects.PARAMETERS[j]
			var lane=Motion.track(fx,e.r.current,prop,true)
			if lane.is_empty() and e.frame>0: Motion.put(lane,0,fx[prop],e.curve)
			Motion.put(lane,roundi(e.frame),values[j],e.curve)
		finish(e))

static func ghost_form(e):
	e.form("多帧对照",{"每侧帧数 0–6":e.ghost_count,"帧间隔":e.ghost_step,"当前锚点轨迹 0/1":int(e.show_path)},func(v):
		if not v.all(func(x):return x.is_valid_int()): return
		e.ghost_count=clampi(v[0].to_int(),0,6)
		e.ghost_step=clampi(v[1].to_int(),1,1000)
		e.show_path=v[2]=="1"
		e.onion=true
		e.ghosts()
		e.refresh())

static func retime_form(e):
	e.form("时间轴 · 选中至少两帧",{"时间倍率，负值反转":-1},func(v):
		if v[0].is_valid_float(): retime(e,v[0].to_float()))

static func reverse_curve(c):
	if c is String: return c
	if c.size()==2: return [1.0-c[1],1.0-c[0]]
	return [1.0-c[2],1.0-c[3],1.0-c[0],1.0-c[1]]

static func retime(e,factor):
	var batch=Tracks.gather(e.r,e.timeline.selections)
	if batch.size()<2 or not is_finite(factor) or factor==0 or absf(factor)>1000:
		e.refresh("选择至少两个关键帧，倍率应非零")
		return false
	var times=batch.map(func(m):return m.key.t)
	var lo=times.min()
	var hi=times.max()
	var used={}
	for m in batch:
		var src=m.key.t
		var dst=lo+roundi((hi-src if factor<0 else src-lo)*absf(factor))
		var id=[m.lane.prop,m.lane.idx,dst]
		var occupied=dst in Tracks.times(e.r,m.lane) and not batch.any(func(k):return Tracks.same(m.lane,k.lane) and k.key.t==dst)
		if dst>e.LAST or used.has(id) or occupied or not Tracks.compatible(e.r,m.lane,m.key):
			e.refresh("关键帧重叠、越界或锁定，未更改")
			return false
		m.dst=dst
		used[id]=true
		if factor<0 and m.lane.prop not in ["control","event","variant","order"]:
			var prior=-1
			for other in batch:
				if Tracks.same(m.lane,other.lane) and other.key.t<src and other.key.t>prior:
					prior=other.key.t
					m.reversed=reverse_curve(other.key.curve)
	e.remember()
	for m in batch: Tracks.erase(e.r,m.lane,m.key.t)
	for m in batch:
		if m.has("reversed"): m.key.curve=m.reversed
		Tracks.insert(e.r,m.lane,m.key,m.dst)
	finish(e)
	return true

static func save_pose(e):
	e.form("收藏姿势 · 当前工作区",{"名称":"姿势 "+str(e.pose_book.size()+1)},func(v):
		var title=v[0].strip_edges()
		if title=="" or e.pose_book.has(title):
			e.refresh("请使用新的姿势名称")
			return
		e.pose_book[title]={"names":e.r.points.map(func(a):return a.get("title","")),"p":e.r.pose().p,"rig":e.r.get_instance_id()}
		e.refresh("已收藏 "+title))

static func paste_pose(e):
	if e.pose_book.is_empty():
		e.refresh("请先收藏姿势")
		return
	e.form("粘贴姿势 · "+", ".join(e.pose_book.keys()).left(60),{"名称":e.pose_book.keys().back(),"镜像 0/1":0,"镜像轴 X":0,"映射 源=目标,源=目标":""},func(v):
		if not e.pose_book.has(v[0]) or not v[2].is_valid_float(): return
		var remap={}
		for pair in v[3].split(",",false):
			var parts=pair.split("=")
			if parts.size()!=2: return
			remap[parts[0].strip_edges()]=parts[1].strip_edges()
		if not paste(e,e.pose_book[v[0]],v[1]=="1",v[2].to_float(),remap): e.refresh("需要唯一锚点名称与有效映射"))

static func paste(e,pose,mirror,axis,remap):
	var names=e.r.points.map(func(a):return a.get("title",""))
	var targets={}
	if not is_finite(axis): return false
	for i in pose.names.size():
		var name=pose.names[i]
		if not remap.is_empty() and not remap.has(name): continue
		var j=i
		if not remap.is_empty() or pose.rig!=e.r.get_instance_id() or pose.names!=names:
			var dest=remap.get(name,name)
			if name=="" or pose.names.count(name)!=1 or names.count(dest)!=1: return false
			j=names.find(dest)
		if targets.has(j): return false
		var p=pose.p[i]
		targets[j]=Vector2(2*axis-p.x,p.y) if mirror else p
	if targets.is_empty() or (not remap.is_empty() and targets.size()!=remap.size()): return false
	e.remember()
	e.r.ensure_rest()
	for j in targets:
		if e.r.locked(j): continue
		var lane=Motion.track(e.r.points[j],e.r.current,"p",true)
		if lane.is_empty() and e.frame>0: Motion.put(lane,0,e.r.clips[e.r.current].rest.p[j],e.curve)
		Motion.put(lane,roundi(e.frame),targets[j],e.curve)
	finish(e)
	return true
