extends RefCounted
## Path coordinates are texture-local. Use arc length, including corners.
static func path_dialog(e):
	var l=e.r.layers[e.stage.selected]
	e.form("沿折线绑定 · 图层内像素",{"路径 x,y;x,y":"%d,0;%d,%d"%[l.size.x/2,l.size.x/2,l.size.y],"点数":4,"最小角度":-180,"最大角度":180},func(v):
		var path=[]
		for pair in v[0].split(";"):
			var xy=pair.split(",")
			if xy.size()!=2 or not xy[0].is_valid_float() or not xy[1].is_valid_float():
				e.refresh("路径需要 x,y 坐标，用分号分隔")
				return
			path.append(Vector2(float(xy[0]),float(xy[1])))
		if not v[1].is_valid_int() or not v[2].is_valid_float() or not v[3].is_valid_float() or not bind_path(e,path,int(v[1]),float(v[2]),float(v[3])):
			e.refresh("请选择未绑定且无变换动画的图层，检查路径范围、点数 2–128 和角度 ±180°"))

static func bind_path(e,path,count,lo=-180,hi=180):
	var r=e.r
	var l=r.layers[e.stage.selected]
	if l.get("locked",false) or not l.ids.is_empty() or e.has_pose_transform(l) or l.get("magnify",1.0)!=1: return false
	if count<2 or count>128 or lo>hi or lo< -180 or hi>180: return false
	var length=0.0
	var ends=[0.0]
	for i in path.size():
		if not path[i].is_finite() or path[i].clamp(Vector2.ZERO,l.size)!=path[i]: return false
		if i==0: continue
		if path[i]==path[i-1]: return false
		length+=path[i].distance_to(path[i-1])
		ends.append(length)
	if length<=0: return false
	e.remember()
	var segment=1
	var first=r.points.size()
	var coords=[]
	for j in count:
		var d=length*j/(count-1)
		while segment<ends.size()-1 and d>ends[segment]: segment+=1
		var u=inverse_lerp(ends[segment-1],ends[segment],d)
		var local=path[segment-1].lerp(path[segment],u)
		coords.append(local)
	# Finish sampling before adding any points. Partial chains invalidate saved poses.
	var world=coords.map(func(x): return r.warp(l,x))
	for j in count:
		var id=r.point(world[j])
		var a=r.points[id]
		a.title=l.title+" · "+str(id+1)
		if j>0: a.parent=id-1
		if j>0 and j<count-1: a.hinge=[id-1,id+1,lo,hi]
	l.ids=range(first,r.points.size())
	l.local=coords
	l.soft=count>2
	e.fit_keys()
	e.stage.active=first
	e.refresh("已绑定 %d 个锚点"%count)
	return true

static func copy_dialog(e,mirror):
	var root=e.stage.active
	if root<0 and e.stage.selected>=0 and not e.r.layers[e.stage.selected].ids.is_empty(): root=e.r.layers[e.stage.selected].ids[0]
	if root<0:
		e.refresh("请先选择链的根锚点")
		return
	e.form("镜像锚点链" if mirror else "复制锚点链",{"镜像轴 X" if mirror else "水平位移":0 if mirror else 48,"垂直位移":0,"名称后缀":"_"+str(e.r.points.size()+1)},func(v):
		if not v[0].is_valid_float() or not v[1].is_valid_float() or not clone(e,root,mirror,Vector2(float(v[0]),float(v[1])),v[2]):
			e.refresh("检查位移、名称后缀与链的图层绑定"))

static func clone(e,root,mirror,delta,suffix):
	var r=e.r
	if root<0 or root>=r.points.size() or not delta.is_finite() or suffix.strip_edges()=="": return false
	var ids=[root]
	var cursor=0
	while cursor<ids.size():
		for i in r.points.size():
			if r.points[i].get("parent",-1)==ids[cursor]: ids.append(i)
		cursor+=1
	var layers=[]
	for i in r.layers.size():
		var l=r.layers[i]
		if not l.ids.is_empty() and l.ids.all(func(j): return j in ids): layers.append(i)
	if layers.is_empty(): return false
	var mapping={}
	for i in ids: mapping[i]=r.points.size()+mapping.size()
	var transform_point=func(p): return Vector2(2*delta.x-p.x,p.y+delta.y) if mirror else p+delta
	e.remember()
	e.timeline.reset()
	for i in ids:
		var a=r.points[i].duplicate(true)
		a.title=a.get("title",str(i))+suffix
		a.p=transform_point.call(a.p)
		e.map_track(a,transform_point)
		if a.has("parent") and mapping.has(a.parent): a.parent=mapping[a.parent]
		if a.has("attachment"):
			var f=a.attachment
			f.direction=mapping.get(f.direction,f.direction)
			f.origin=transform_point.call(f.origin)
			if mirror:
				f.axis.x*=-1
				f.offset.x*=-1
				f.angle*=-1
				var lo=f.min_angle
				f.min_angle=-f.max_angle
				f.max_angle=-lo
		if a.has("rail"):
			a.rail=transform_point.call(a.rail)
			if mirror: a.axis=180-a.axis
		if a.has("hinge"):
			var h=a.hinge
			for j in 2: h[j]=mapping.get(h[j],h[j])
			if mirror: a.hinge=[h[0],h[1],-h[3],-h[2]]
		r.points.append(a)
		for pose in r.poses(): pose.p.append(transform_point.call(pose.p[i]))
	var first=r.layers.size()
	for i in layers:
		var l=r.layers[i].duplicate(true)
		if l.has("seams"):
			l.seams=l.seams.filter(func(s):return s.other in layers)
			for s in l.seams:
				s.other=first+layers.find(s.other)
				if mirror: s.overlap*=-1
		l.title+=suffix
		for f in l.get("fields",[]): f.pin=mapping.get(f.pin,f.pin)
		if l.has("strip"): l.strip.pins=l.strip.pins.map(func(id):return mapping.get(id,id))
		l.ids=l.ids.map(func(id): return mapping[id])
		l.origin=transform_point.call(l.origin+l.size/2)-l.size/2
		if mirror:
			for f in l.get("fields",[]):
				f.rest.x=1.0-f.rest.x
				f.center.x=1.0-f.center.x
			if l.has("cut"): l.cut.reverse()
			for j in l.local.size(): l.local[j].x=l.size.x-l.local[j].x
			if l.has("coords"):
				for j in l.coords.size(): l.coords[j].x=1.0-l.coords[j].x
				for j in range(0,l.tris.size(),3):
					var old=l.tris[j]
					l.tris[j]=l.tris[j+1]
					l.tris[j+1]=old
			for prop in ["turn","angle","base_turn"]:
				if l.has(prop): l[prop]=-l[prop]
			for tracks in l.get("tracks",{}).values():
				for key in tracks.get("turn",[]): key.value=-key.value
			for j in l.assets.size():
				var img=l.assets[j].tex.get_image()
				img.flip_x()
				l.assets[j]=r.asset(img)
		for c in r.clips.values():
			for key in c.get("order",[]): key.value.insert(key.value.find(i)+1,r.layers.size())
		r.layers.append(l)
		for pose in r.poses(): pose.v.append(pose.v[i])
	for clip in r.clips.values():
		for c in clip.get("contacts",[]).duplicate(true):
			if not c.pins.all(func(k):return mapping.has(k)): continue
			c.pins=c.pins.map(func(k):return mapping[k])
			c.targets=c.targets.map(transform_point)
			if mirror: c.displacement.x*=-1
			clip.contacts.append(c)
	e.select(r.layers.size()-layers.size())
	e.stage.active=mapping[root]
	e.refresh("已复制 %d 个锚点、%d 个图层"%[ids.size(),layers.size()])
	return true
