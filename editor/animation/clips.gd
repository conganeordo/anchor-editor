extends RefCounted
## Clip edits include the separate tracks held by every layer and pin.
const Document=preload("res://addons/anchor/core/document.gd")
const Motion=preload("res://addons/anchor/core/motion.gd")
const Render=preload("res://addons/anchor/rendering/render_settings.gd")

static func suggested(r):
	var i=r.clips.size()+1
	while r.clips.has("动画 %d"%i): i+=1
	return "动画 %d"%i

static func name_error(r,title):
	if title.is_empty(): return "片段名不能为空"
	if r.clips.has(title): return "已经有同名片段"
	return ""

static func create(r,title,copy):
	if name_error(r,title)!="": return false
	if copy: return r.duplicate_clip(title)
	r.ensure_rest()
	var base=r.clips[r.current]
	var item=Motion.clip(title,base.length,base.fps)
	item.rest=base.rest.duplicate(true)
	r.clips[title]=item
	r.current=title
	return true

static func rename(r,title):
	if name_error(r,title)!="": return false
	var replacement={}
	for key in r.clips:
		var item=r.clips[key]
		if key==r.current: item.title=title
		replacement[item.title]=item
	for obj in r.track_owners():
		var tracks=obj.get("tracks",{})
		if tracks.has(r.current):
			tracks[title]=tracks[r.current]
			tracks.erase(r.current)
	r.clips=replacement
	r.current=title
	return true

static func remove(r):
	if r.clips.size()<2: return false
	var index=r.clips.keys().find(r.current)
	for obj in r.track_owners():
		if obj.has("tracks"):
			obj.tracks.erase(r.current)
			if obj.tracks.is_empty(): obj.erase("tracks")
	r.clips.erase(r.current)
	r.current=r.clips.keys()[mini(index,r.clips.size()-1)]
	return true

static func lanes(r):
	var all=[r.clips[r.current].events,r.clips[r.current].get("order",[])]
	for obj in r.track_owners():
		for arr in obj.get("tracks",{}).get(r.current,{}).values(): all.append(arr)
	return all

static func map_frame(t,old_length,length):
	return roundi(float(t)*length/old_length)

# Validate the entire operation before creating a history entry or touching a key.
static func plan(r,length,fps,scale):
	if length<1 or length>1000000 or fps<1 or fps>240: return {"error":"结束帧范围 1–1000000，帧率范围 1–240"}
	var target={}
	var sets=[r.keys.keys()]
	for lane in lanes(r): sets.append(lane.map(func(k):return k.t))
	for times in sets:
		var occupied={}
		for t in times:
			var next=map_frame(t,r.duration,length) if scale else t
			if next>length: return {"error":"第 %d 帧超出新时长，可改用等比变速"%t}
			if occupied.has(next) and occupied[next]!=t:
				return {"error":"第 %d 和 %d 帧会重叠，请增加片段时长"%[occupied[next],t]}
			occupied[next]=t
			target[t]=next
	var contacts=r.clips[r.current].get("contacts",[]).duplicate(true)
	if scale:
		for c in contacts:
			for field in ["start","end","ease_in","ease_out"]:
				c[field]=map_frame(c[field],r.duration,length)
	if not preload("res://addons/anchor/core/contacts.gd").valid(contacts,length,r.points.size()):
		return {"error":"接触区间越界或重叠，请调整接触区间"}
	var settings=Render.get_for(r)
	if scale:
		settings.start=map_frame(settings.start,r.duration,length)
		settings.until=map_frame(settings.until,r.duration,length) if settings.until>0 else 0
		if settings.until==0 and Render.get_for(r).until>0:
			return {"error":"缩放后导出范围为空，请先重置导出范围"}
	if Render.validate(settings,length)!="": return {"error":"导出范围超出新时长或缩放后为空，请先重置导出范围"}
	return {"target":target,"contacts":contacts,"render":settings,"length":length,"fps":fps}

static func apply(r,change):
	var clip=r.clips[r.current]
	var keys={}
	for t in clip.keys: keys[change.target[t]]=clip.keys[t]
	clip.keys=keys
	for lane in lanes(r):
		for key in lane: key.t=change.target[key.t]
	if clip.has("contacts"): clip.contacts=change.contacts
	if clip.has("render"): clip.render=change.render
	clip.length=change.length
	clip.fps=change.fps

# Keep the source clip's evaluated layer values on independent tracks.
static func derive(r,title):
	if not name_error(r,title).is_empty(): return false
	var base=r.clips[r.current]
	r.ensure_rest()
	var item=Motion.clip(title,base.length,base.fps)
	item.rest=r.pose()
	if r.draw_order()!=range(r.layers.size()): item.order=[{"t":0,"value":r.draw_order(),"curve":"step"}]
	r.clips[title]=item
	for l in r.layers:
		for prop in ["turn","magnify","opacity"]:
			if l.has(prop) or l.has("base_"+prop):
				var value=l.get(prop,Motion.DEFAULTS[prop])
				if not l.has("base_"+prop): l["base_"+prop]=value
				Motion.put(Motion.track(l,title,prop,true),0,value,"linear")
	r.current=title
	return true

static func endpoints(r):
	var copy=Document.decode(Document.encode(r))
	var frames=[]
	for t in [0,r.duration]:
		copy.sample(t)
		var frame=copy.pose()
		frame.attrs=[]
		for l in copy.layers:
			frame.attrs.append([l.get("turn",0.0),l.get("magnify",1.0),l.get("opacity",1.0)])
		frames.append(frame)
	return frames

static func differences(r):
	var frames=endpoints(r)
	var first=frames[0]
	var last=frames[1]
	var result=[]
	if r.draw_order(0)!=r.draw_order(r.duration):
		result.append(["layer",r.draw_order(0).back(),"绘制顺序不同"])
	for i in r.points.size():
		var dist=first.p[i].distance_to(last.p[i])
		if dist>0.01: result.append(["pin",i,"锚点 %d · %s   %.2f px"%[i+1,r.points[i].get("title",""),dist]])
	for i in r.layers.size():
		var prefix="图层 %d · %s   "%[i+1,r.layers[i].title]
		if first.v[i]!=last.v[i]: result.append(["layer",i,prefix+"贴图不同"])
		var a=first.attrs[i]
		var b=last.attrs[i]
		var angle=wrapf(b[0]-a[0],-180.0,180.0)
		if absf(angle)>0.01: result.append(["layer",i,prefix+"旋转 %.2f°"%angle])
		if absf(b[1]-a[1])>0.0001: result.append(["layer",i,prefix+"缩放不同"])
		if absf(b[2]-a[2])>0.0001: result.append(["layer",i,prefix+"透明度不同"])
	return result

static func close_loop(r):
	var end=r.duration
	var order=r.clips[r.current].get("order",[])
	if not order.is_empty(): Motion.put(order,end,r.draw_order(0),"step")
	if not r.keys.is_empty():
		# Copy the raw pose. Independent position tracks will solve over it once.
		var start=r.keys[r.keys.keys().min()].duplicate(true)
		if not r.keys.has(0): r.keys[0]=start.duplicate(true)
		start.curve=r.keys.get(end,{}).get("curve","linear")
		r.keys[end]=start
	# Only existing independent tracks override the full pose.
	for obj in r.track_owners():
		var lanes=obj.get("tracks",{}).get(r.current,{})
		for prop in lanes:
			var track=lanes[prop]
			if not track.is_empty():
				var value=Motion.sample(track,0)
				var curve=track.back().curve if track.back().t==end else ("step" if prop in ["variant","control"] else "linear")
				Motion.put(track,end,value,curve)
