extends RefCounted

static func edit_binding(host,split):
	var i=host.stage.selected
	var id=host.stage.active
	if id<0 or i<0 or id not in host.r.layers[i].ids: return
	if host.r.layers[i].get("locked",false):
		host.refresh("请先解锁图层")
		return
	if host.Bindings.owners(host.r,id).size()<2: return
	host.remember()
	host.timeline.reset()
	host.stage.multi.clear()
	if split:
		host.stage.active=host.Bindings.split(host.r,i,id)
		host.refresh("已拆分为独立点，保留各个片段的姿势和位置轨道")
	else:
		host.Bindings.unbind(host.r,host.r.layers[i],id)
		host.Bindings.prune_hinges(host.r,[id])
		host.stage.active=-1
		host.refresh("已解除本层绑定，其他图层仍然相连")

static func drop_point(host,k):
	host.timeline.reset()
	host.stage.multi.clear()
	for layer in host.r.layers: host.Bindings.unbind(host.r,layer,k)
	preload("res://addons/anchor/core/contacts.gd").remove_pin(host.r,k)
	for clip in host.r.clips.values():
		if not clip.has("in_place"): continue
		if clip.in_place.pin==k: clip.erase("in_place")
		elif clip.in_place.pin>k: clip.in_place.pin-=1
	host.r.points.remove_at(k)
	for a in host.r.points:
		if a.has("attachment"):
			if a.attachment.direction==k: a.erase("attachment")
			elif a.attachment.direction>k: a.attachment.direction-=1
		if a.get("parent",-1)==k: detach_parent(a)
		elif a.get("parent",-1)>k: a.parent-=1
		if not a.has("hinge"): continue
		if k==a.hinge[0] or k==a.hinge[1]: a.erase("hinge")
		else:
			for i in 2:
				if a.hinge[i]>k: a.hinge[i]-=1
	for s in host.r.poses(): s.p.remove_at(k)
	for l in host.r.layers:
		if l.has("fields"):
			l.fields=l.fields.filter(func(f): return f.pin!=k)
			for f in l.fields:
				if f.pin>k: f.pin-=1
		if l.has("strip"):
			if k in l.strip.pins: l.erase("strip")
			else: l.strip.pins=l.strip.pins.map(func(id):return id-int(id>k))
		for i in l.ids.size():
			if l.ids[i]>k: l.ids[i]-=1

static func remove_point(host):
	if host.stage.active<0 or host.locked_point(host.stage.active): return
	if host.Bindings.owners(host.r,host.stage.active).size()>1:
		host.dialog_open=true
		host.playing=false
		var d=ConfirmationDialog.new()
		d.title="删除共享锚点"
		d.dialog_text="将从 %d 个图层中删除此锚点及其位置轨道。\n只想断开当前层时，请取消后点「仅解除本层」。"%host.Bindings.owners(host.r,host.stage.active).size()
		d.ok_button_text="从所有层删除"
		d.cancel_button_text="取消"
		host.add_child(d)
		d.canceled.connect(host.close_dialog.bind(d))
		d.confirmed.connect(func():
			host.close_dialog(d)
			host.delete_selected_pin())
		d.popup_centered()
		return
	host.delete_selected_pin()

static func delete_selected_pin(host):
	host.remember()
	host.drop_point(host.stage.active)
	host.stage.active=-1
	host.refresh()

static func fix(host,i):
	var a=host.r.points[i]
	host.pin_option(i,"fixed" if a.fixed else "locked")

static func pin_option(host,i,flag):
	var a=host.r.points[i]
	host.playing=false
	host.stage.multi.clear()
	host.remember()
	host.stage.active=i
	a[flag]=not a.get(flag,flag=="follow")
	host.refresh({"locked":"绝对锁定","block":"反向阻断","follow":"相对跟随","fixed":"旧版固定"}[flag]+("已开启" if a[flag] else "已关闭"))

static func detach_parent(a):
	a.erase("parent")
	a.erase("attachment")
	for lanes in a.get("tracks",{}).values(): lanes.erase("relative")

static func set_parent_pin(host,index,options,id):
	var parent=options[index]
	var a=host.r.points[id]
	if a.get("parent",-1)==parent or not host.r.can_parent(id,parent): return
	host.playing=false
	host.remember()
	if parent<0:
		detach_parent(a)
	else:
		# Rebase authored offsets at the switch frame. Keep the visible pose.
		var shift=host.r.points[a.parent].p-host.r.points[parent].p if a.has("parent") else Vector2.ZERO
		for lanes in a.get("tracks",{}).values():
			var offsets=lanes.get("relative",[])
			if offsets.is_empty(): continue
			for key in offsets: key.value+=shift
		a.parent=parent
		if a.has("attachment"):
			var f=a.attachment
			f.origin=host.r.points[parent].p
			f.axis=host.r.points[f.direction].p-f.origin
			f.offset=(a.p-f.origin).rotated(-deg_to_rad(clampf(f.angle,f.min_angle,f.max_angle)))
			if f.axis.length()<0.0001: a.erase("attachment")
			else: preload("attachment.gd").rebase_offsets(host.r,a,f)
	host.refresh("已解除上游关系" if parent<0 else "已设置上游，保留当前相对位置")

static func relative_offset(host,text,id,axis):
	var a=host.r.points[id]
	if a.get("locked",false) or a.fixed or host.locked_point(id) or not a.has("parent"): return
	host.playing=false
	host.remember()
	var target=a.p
	target[axis]=host.r.points[a.parent].p[axis]+text.to_float()
	var drag=preload("res://editor/rigging/rigid_drag.gd")
	var rigid=host.r.rigid_selection([id]).size()>1
	if rigid:
		if not drag.move(host,[id],target-a.p): return
	else: host.r.solve(id,target)
	if host.auto_key and host.animating:
		host.channel="pose" if rigid else "p"
		host.record()
	else: host.refresh()

static func add_pin(host,p,id):
	var i=host.stage.selected
	if i<0:
		host.refresh(host.pin_hint())
		return
	var l=host.r.layers[i]
	if l.get("locked",false):
		host.refresh("图层已锁定，请先点击左侧的锁图标解锁")
		return
	if id in l.ids:
		host.stage.active=id
		host.refresh("该点已绑定在当前图层")
		return
	if l.ids.size()==1 and host.has_pose_transform(l):
		host.refresh("此层已有旋转或缩放动画。请先清除对应轨道，或保留单锚点")
		return
	if id>=0: p=host.r.points[id].p
	var local=host.stage.local_at(i,p)
	if local==null:
		host.refresh("请点击所选图片范围内的位置或重叠锚点")
		return
	host.remember()
	var sharing=id>=0
	if not sharing: id=host.r.point(p)
	if l.ids.size()==1 and l.get("magnify",1.0)!=1.0:
		var mag=l.magnify
		l.size*=mag
		l.local[0]*=mag
		local*=mag
		l.magnify=1.0
		l.base_magnify=1.0
	l.ids.append(id)
	l.local.append(local)
	host.stage.active=id
	host.fit_keys()
	var title=host.r.points[id].get("title","锚点 "+str(id+1))
	if sharing:
		var owners=host.Bindings.owners(host.r,id)
		host.refresh("已共享 · %s 已连接 %d 层 · %s"%[title,owners.size(),l.title])
	else:
		host.refresh("已添加 %s · 换图层后点击此点即可共享"%title)

static func joint_dialog(host):
	var i=host.stage.active
	var a=host.r.points[i]
	var ns=host.r.neighbors(i)
	var h=a.get("hinge",[ns[0] if ns.size()>0 else -1,ns[1] if ns.size()>1 else -1,-180,180])
	host.form("锚点 %d · 直线为 0°，顺时针为正"%(i+1),{
		"起点编号":h[0]+1,"终点编号":h[1]+1,"最小角 °":h[2],"最大角 °":h[3],
		"质量 0.01–100":a.get("mass",1),"影响权重 0.01–100":a.get("influence",1),
		"滑轨角度 °（留空禁用）":a.get("axis","")},func(v):
			if not v.slice(0,6).all(func(t): return t.is_valid_float()) or (v[6]!="" and not v[6].is_valid_float()):
				host.refresh("参数需为数字")
				return
			var start=v[0].to_int()-1
			var end=v[1].to_int()-1
			var lo=clampf(v[2].to_float(),-180,180)
			var hi=clampf(v[3].to_float(),-180,180)
			var limited=lo>-180 or hi<180
			if limited and (start not in ns or end not in ns or start==end or lo>hi):
				host.refresh("请指定两个不同的相邻锚点，编号可选 "+str(ns.map(func(k):return k+1)))
				return
			host.remember()
			a.mass=clampf(v[4].to_float(),0.01,100)
			a.influence=clampf(v[5].to_float(),0.01,100)
			if limited: a.hinge=[start,end,lo,hi]
			else: a.erase("hinge")
			if v[6]!="":
				a.axis=v[6].to_float()
				a.rail=a.p
			else:
				a.erase("axis")
				a.erase("rail")
			host.r.solve(-1,Vector2.ZERO)
			if host.auto_key and host.animating: host.record()
			host.refresh("已应用关节约束"))
