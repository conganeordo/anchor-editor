extends RefCounted
## Reduce only linear spans. Bound error in authored values at every old key.
## Since both curves are piecewise linear the same bound holds between keys.
static func distance(a,b,u,v):
	if v is Dictionary:
		var worst=0.0
		for j in v.p.size():
			worst=maxf(worst,a.p[j].lerp(b.p[j],u).distance_to(v.p[j]))
		return worst
	if v is Vector2: return a.lerp(b,u).distance_to(v)
	return absf(lerpf(a,b,u)-v)

static func reduce(keys,tolerance,protected):
	if keys.size()<3: return keys
	var keep={0:true,keys.size()-1:true}
	for i in keys.size():
		var k=keys[i]
		if k.t in protected: keep[i]=true
		if i+1>=keys.size(): continue
		if k.curve!="linear" or (k.value is Dictionary and k.value.v!=keys[i+1].value.v):
			keep[i]=true
			keep[i+1]=true
	var cuts=keep.keys()
	cuts.sort()
	var stack=[]
	for i in range(1,cuts.size()): stack.append([cuts[i-1],cuts[i]])
	while not stack.is_empty():
		var pair=stack.pop_back()
		var a=keys[pair[0]]
		var b=keys[pair[1]]
		var worst=tolerance
		var split=-1
		for j in range(pair[0]+1,pair[1]):
			var u=float(keys[j].t-a.t)/(b.t-a.t)
			var error=distance(a.value,b.value,u,keys[j].value)
			if error>worst:
				split=j
				worst=error
		if split!=-1:
			keep[split]=true
			stack.append([pair[0],split])
			stack.append([split,pair[1]])
	var result=[]
	for i in keys.size():
		if keep.has(i): result.append(keys[i])
	return result

static func plan(r,px,deg):
	var c=r.clips[r.current]
	var protected=c.events.map(func(ev): return ev.t)
	for k in c.get("order",[]): protected.append(k.t)
	var keys=[]
	var times=c.keys.keys()
	times.sort()
	for t in times:
		var pose=c.keys[t]
		keys.append({"t":t,"value":pose,"curve":pose.get("curve","linear")})
	var reduced=reduce(keys,px,protected)
	var result={"removed":keys.size()-reduced.size(),"poses":{},"tracks":[]}
	for k in reduced: result.poses[k.t]=k.value
	for obj in r.layers+r.points:
		if obj.get("locked",false): continue
		var tracks=obj.get("tracks",{}).get(r.current,{})
		for prop in ["p","turn"]:
			if not tracks.has(prop): continue
			var next=reduce(tracks[prop],px if prop=="p" else deg,protected)
			if next.size()<tracks[prop].size():
				result.removed+=tracks[prop].size()-next.size()
				result.tracks.append([tracks,prop,next])
	return result

static func apply(r,changes):
	r.clips[r.current].keys=changes.poses
	for row in changes.tracks: row[0][row[1]]=row[2]

static func dialog(host):
	host.form("精简当前片段 · 保留首尾与非线性段",{"位置容差（像素）":0.5,"旋转容差（度）":0.5},func(v):
		if not v.all(func(x): return x.is_valid_float() and is_finite(float(x)) and float(x)>=0):
			host.refresh("容差必须为非负数")
			return
		var changes=plan(host.r,float(v[0]),float(v[1]))
		if changes.removed==0:
			host.refresh("当前容差下没有可精简的关键帧")
			return
		host.remember()
		apply(host.r,changes)
		host.timeline.reset()
		host.seek(host.frame)
		host.refresh("已精简 %d 个关键帧 · Ctrl+Z 撤销"%changes.removed))
