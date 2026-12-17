extends RefCounted
## Translate a rigid attachment as a unit. Pins which block reverse motion
## cannot be reconciled by distance projection when moved individually.
static func move(host,selection,delta):
	var r=host.r
	var ids=r.rigid_selection(selection)
	var targets={}
	for i in ids:
		var a=r.points[i]
		if a.fixed or a.get("locked",false) or host.locked_point(i):
			host.refresh("相连锚点已锁定")
			return false
		targets[i]=a.p+delta
	var before=r.pose()
	var previous={}
	for l in r.layers:
		if l.soft or l.ids.size()<2: continue
		for j in l.ids.size():
			var id=l.ids[j]
			var gap=r.warp(l,l.local[j]).distance_to(r.points[id].p)
			if gap>0.05: previous[[id,l.ids]]=gap
	r.place(targets)
	r.solve(-1,Vector2.ZERO)
	# Conflicting locks or rails can make a rigid solution impossible.
	for l in r.layers:
		if l.soft or l.ids.size()<2: continue
		for j in l.ids.size():
			var i=l.ids[j]
			if r.warp(l,l.local[j]).distance_to(r.points[i].p)>previous.get([i,l.ids],0.0)+0.05:
				r.restore(before)
				host.refresh("刚性连接无法满足当前约束，已限制移动")
				return false
	return true
