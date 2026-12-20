extends RefCounted

static func move_layer(host,dir):
	var i=host.stage.selected
	if i<0: return
	host.reorder_layer(i,clampi(host.r.draw_order().find(i)+dir,0,host.r.layers.size()-1),host.r.layers[i].get("group",""))

static func key_order(host,order):
	host.remember()
	var clip=host.r.clips[host.r.current]
	if not clip.has("order"): clip.order=[]
	host.r.Motion.put(clip.order,int(host.frame),order,"step")
	host.channel="order"
	host.animating=true
	host.timeline.reset()
	host.panels.stale=true
	host.refresh("已记录绘制顺序 · 第 %d 帧"%host.frame)
	host.timeline.reveal()

# Map old layer IDs through structural edits without changing keyed depth.
static func remap_order(r,ids,copy_of=-1):
	for layer in r.layers:
		if not layer.has("seams"): continue
		layer.seams=layer.seams.filter(func(s): return s.other in ids)
		for seam in layer.seams: seam.other=ids.find(seam.other)
	for c in r.clips.values():
		for k in c.get("order",[]):
			var next=[]
			for old in k.value:
				if old not in ids: continue
				next.append(ids.find(old))
				if old==copy_of: next.append(ids.find(-1))
			k.value=next

static func reorder_layer(host,i,j,group):
	if host.exporting or host.dialog_open or i<0 or i>=host.r.layers.size() or j<0 or j>=host.r.layers.size(): return
	var order=host.r.draw_order()
	var pos=order.find(i)
	if pos==j and group==host.r.layers[i].get("group",""): return
	if host.r.layers[i].get("locked",false):
		host.refresh("请先解锁图层")
		return
	if pos!=j and host.animating and (host.auto_key or host.channel=="order"):
		order.insert(j,order.pop_at(pos))
		key_order(host,order)
		return
	# Placement edits default depth. Resolve the displayed destination back to a layer ID.
	j=order[j]
	order=range(order.size())
	host.remember()
	host.timeline.reset()
	order.insert(j,order.pop_at(i))
	remap_order(host.r,order)
	host.r.layers[i].group=group
	host.r.layers.insert(j,host.r.layers.pop_at(i))
	for s in host.r.poses(): s.v.insert(j,s.v.pop_at(i))
	host.select(j)
	host.refresh()

static func remove_layer(host):
	var i=host.stage.selected
	if i<0 or host.r.layers[i].get('locked',false): return
	host.remember()
	host.timeline.reset()
	var linked=host.r.layers[i].ids.duplicate()
	var ids=range(host.r.layers.size())
	ids.remove_at(i)
	remap_order(host.r,ids)
	host.r.layers.remove_at(i)
	for s in host.r.poses(): s.v.remove_at(i)
	host.Bindings.prune_hinges(host.r,linked)
	linked.sort()
	linked.reverse()
	for k in linked:
		if host.Bindings.owners(host.r,k).is_empty(): host.drop_point(k)
	host.select(mini(i,host.r.layers.size()-1))
	host.refresh()

static func visibility(host,i):
	host.remember()
	host.r.layers[i].visible=not host.r.layers[i].visible
	host.refresh()

static func set_soft(host,val):
	host.remember()
	host.r.layers[host.stage.selected].soft=val
	host.refresh()

static func adjust(host,factor,deg):
	host.remember()
	var l=host.r.layers[host.stage.selected]
	var c=l.origin+l.size*0.5
	l.size*=factor
	l.origin=c-l.size*0.5
	l.angle=l.get("angle",0.0)+deg_to_rad(deg)
	host.refresh("已调整未绑定图层，按 A 添加锚点")

static func set_mode(host,i):
	host.remember()
	host.r.mode=i
	host.refresh()

static func duplicate_layer(host):
	var i=host.stage.selected
	if i<0: return
	host.remember()
	host.timeline.reset()
	var l=host.r.layers[i].duplicate(true)
	l.title+=" 副本"
	l.erase("seams")
	l.locked=false
	l.origin+=Vector2(16,16)
	for j in l.ids.size():
		var k=l.ids[j]
		var a=host.r.points[k].duplicate(true)
		if a.has("parent"):
			var local=host.r.layers[i].ids.find(a.parent)
			if local<0: host.PinActions.detach_parent(a)
			else: a.parent=host.r.points.size()-j+local
		if a.has("attachment"):
			var dir=host.r.layers[i].ids.find(a.attachment.direction)
			if dir<0: a.erase("attachment")
			else:
				a.attachment.direction=host.r.points.size()-j+dir
				a.attachment.origin+=Vector2(16,16)
		a.p+=Vector2(16,16)
		host.map_track(a,func(pos): return pos+Vector2(16,16))
		if a.has("rail"): a.rail+=Vector2(16,16)
		a.erase("hinge")
		l.ids[j]=host.r.points.size()
		host.r.points.append(a)
		for s in host.r.poses(): s.p.append(s.p[k]+Vector2(16,16))
	var mapping=range(host.r.layers.size())
	mapping.insert(i+1,-1)
	remap_order(host.r,mapping,i)
	host.r.layers.insert(i+1,l)
	for s in host.r.poses(): s.v.insert(i+1,s.v[i])
	host.select(i+1)
	host.refresh()

static func transform_dialog(host):
	host.form("变换当前图层及其连接的图层",{"水平位移":0,"垂直位移":0,"缩放 %":100,"旋转角度":0},func(v):
		if v.all(func(t): return t.is_valid_float()): host.transform_island(Vector2(v[0].to_float(),v[1].to_float()),clampf(v[2].to_float()/100,0.01,100),deg_to_rad(v[3].to_float())))

static func transform_island(host,delta,factor,angle):
	var l=host.r.layers[host.stage.selected]
	var center=host.r.warp(l,l.size/2)
	var ids=l.ids.duplicate()
	var group=[host.stage.selected]
	for pass_i in host.r.layers.size():
		var before=group.size()
		for j in host.r.layers.size():
			var other=host.r.layers[j]
			if j in group or not other.ids.any(func(k): return k in ids): continue
			group.append(j)
			for k in other.ids:
				if k not in ids: ids.append(k)
		if before==group.size(): break
	if ids.any(func(k): return host.r.points[k].get("locked",false)):
		host.refresh("请先解除相连锚点的绝对锁定")
		return
	if group.any(func(j): return host.r.layers[j].get("locked",false)):
		host.refresh("请先解锁相连图层")
		return
	host.remember()
	var transform_pos=func(p): return center+delta+(p-center).rotated(angle)*factor
	for k in ids:
		if host.r.points[k].has("attachment"):
			var f=host.r.points[k].attachment
			f.origin=transform_pos.call(f.origin)
			f.axis=f.axis.rotated(angle)*factor
			f.offset=f.offset.rotated(angle)*factor
		if host.r.points[k].has("rail"):
			host.r.points[k].rail=transform_pos.call(host.r.points[k].rail)
			host.r.points[k].axis+=rad_to_deg(angle)
		host.map_track(host.r.points[k],transform_pos)
		host.r.points[k].p=transform_pos.call(host.r.points[k].p)
		for s in host.r.poses(): s.p[k]=transform_pos.call(s.p[k])
	for clip in host.r.clips.values():
		for c in clip.get("contacts",[]):
			if not c.pins.all(func(id):return id in ids): continue
			c.targets=c.targets.map(transform_pos)
			c.displacement=c.displacement.rotated(angle)*factor
			c.tolerance*=factor
	for j in group:
		var obj=host.r.layers[j]
		for s in obj.get("seams",[]):
			s.radius*=factor
			if s.has("slide"): s.slide*=factor
			if s.get("mode")=="distance":
				s.start*=factor
				s.end*=factor
			s.overlap*=factor
		obj.origin=transform_pos.call(obj.origin+obj.size/2)-obj.size*factor/2
		obj.angle=obj.get("angle",0.0)+angle
		obj.size*=factor
		for k in obj.local.size(): obj.local[k]*=factor
	host.refresh("已同步变换 %d 个图层和关联关键帧"%group.size())
