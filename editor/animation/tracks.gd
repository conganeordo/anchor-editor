extends RefCounted
## A lane descriptor only holds indices. Always resolve against the current
## document; undo replaces dictionaries, so bindings to old data are unsafe.
const Motion=preload("res://addons/anchor/core/motion.gd")
const NAMES={"pose":"全身姿势","p":"位置","turn":"旋转","magnify":"缩放","variant":"贴图","opacity":"透明度","event":"事件","order":"绘制顺序"}

static func lane(prop,index=-1,title=""):
	return {"prop":prop,"idx":index,"title":title if title!="" else NAMES[prop]}

static func subject(r,item):
	if item.prop=="pose" or item.prop=="event": return null
	var objs=r.points if item.prop in ["p","control","relative"] else r.layers
	if item.idx<0 or item.idx>=objs.size(): return null
	if item.prop.begins_with("fx:"):
		var effects=objs[item.idx].get("effects",[])
		var index=int(item.prop.get_slice(":",1))
		return effects[index] if index<effects.size() else null
	return objs[item.idx]

static func property(item):
	return item.prop.get_slice(":",2) if item.prop.begins_with("fx:") else item.prop

static func same(a,b):
	return a.prop==b.prop and a.idx==b.idx

static func rows(r,layer,active):
	var items=[lane("pose")]
	var ids=[]
	if layer>=0 and layer<r.layers.size():
		var l=r.layers[layer]
		if active>=0 and active<r.points.size() and active not in l.ids: ids.append(active)
		for id in l.ids:
			if id not in ids: ids.append(id)
		for id in ids:
			var label=r.points[id].get("title","锚点 %d"%(id+1))
			items.append(lane("p",id,label+" · 位置"))
		if l.ids.size()<=1:
			items.append(lane("turn",layer,l.title+" · 旋转"))
			items.append(lane("magnify",layer,l.title+" · 缩放"))
		items.append(lane("variant",layer,l.title+" · 贴图"))
		items.append(lane("opacity",layer,l.title+" · 透明度"))
	elif active>=0:
		ids.append(active)
		items.append(lane("p",active,"锚点 %d · 位置"%(active+1)))
	items.append(lane("event"))
	items.append(lane("order"))
	for j in r.layers.size():
		var effects=r.layers[j].get("effects",[])
		for k in effects.size():
			var fx=effects[k]
			var labels=["强度","周期","阻尼","中心 X","中心 Y"]
			if fx.id in r.Effects.SECONDARY: labels=["强度","周期","阻尼","延迟","范围"]
			for n in r.Effects.PARAMETERS.size():
				var key=r.Effects.PARAMETERS[n]
				if not Motion.track(fx,r.current,key).is_empty():
					items.append(lane("fx:%d:%s"%[k,key],j,r.layers[j].title+" · "+fx.id+" "+labels[n]))
		if j==layer: continue
		var obj=r.layers[j]
		for prop in obj.get("tracks",{}).get(r.current,{}):
			if Motion.track(obj,r.current,prop).is_empty(): continue
			items.append(lane(prop,j,obj.title+" · "+NAMES[prop]))
	for j in r.points.size():
		if j in ids or Motion.track(r.points[j],r.current,"p").is_empty(): continue
		items.append(lane("p",j,r.points[j].get("title","锚点 %d"%(j+1))+" · 位置"))
	for i in r.points.size():
		for prop in ["control","relative"]:
			if not Motion.track(r.points[i],r.current,prop).is_empty():
				items.append(lane(prop,i,r.points[i].get("title",str(i))+" · "+("约束" if prop=="control" else "相对位置")))
	return items

static func visible(r,item,collapsed):
	if item.idx<0 or collapsed.is_empty(): return true
	if item.prop in ["p","control","relative"]:
		var owners=r.layers.filter(func(l):return item.idx in l.ids)
		return owners.is_empty() or owners.any(func(l):return not collapsed.get(l.get("group",""),false))
	return not collapsed.get(r.layers[item.idx].get("group",""),false)

static func times(r,item):
	if item.prop=="pose": return r.keys.keys()
	if item.prop=="order": return r.clips[r.current].get("order",[]).map(func(k): return k.t)
	if item.prop=="event": return r.clips[r.current].events.map(func(k): return k.t)
	var obj=subject(r,item)
	if obj==null: return []
	return Motion.track(obj,r.current,property(item)).map(func(k): return k.t)

static func entry(r,item,t):
	if item.prop=="pose":
		if not r.keys.has(t): return null
		return {"t":t,"value":r.keys[t].duplicate(true),"curve":r.keys[t].get("curve","linear")}
	if item.prop=="order":
		for k in r.clips[r.current].get("order",[]):
			if k.t==t: return k.duplicate(true)
		return null
	if item.prop=="event":
		for k in r.clips[r.current].events:
			if k.t==t: return {"t":t,"value":k.name,"curve":"step"}
		return null
	var obj=subject(r,item)
	if obj==null: return null
	for k in Motion.track(obj,r.current,property(item)):
		if k.t==t: return k.duplicate(true)
	return null

static func erase(r,item,t):
	if item.prop=="pose":
		r.keys.erase(t)
		return
	if item.prop=="order":
		var keys=r.clips[r.current].get("order",[])
		for k in keys:
			if k.t==t:
				keys.erase(k)
				break
		return
	var obj=subject(r,item)
	if obj==null and item.prop!="event": return
	var arr=r.clips[r.current].events if item.prop=="event" else Motion.track(obj,r.current,property(item))
	for j in range(arr.size()-1,-1,-1):
		if arr[j].t==t: arr.remove_at(j)

static func insert(r,item,k,t):
	if item.prop=="pose":
		r.keys[t]=k.value.duplicate(true)
		r.keys[t].curve=k.curve
	elif item.prop=="order":
		var c=r.clips[r.current]
		if not c.has("order"): c.order=[]
		Motion.put(c.order,t,k.value.duplicate(),"step")
	elif item.prop=="event":
		erase(r,item,t)
		r.clips[r.current].events.append({"t":t,"name":k.value})
		r.clips[r.current].events.sort_custom(func(a,b): return a.t<b.t)
	else:
		var obj=subject(r,item)
		Motion.put(Motion.track(obj,r.current,property(item),true),t,k.value,k.curve)

static func compatible(r,item,k):
	var v=k.value
	if item.prop=="pose":
		if not v is Dictionary or not v.has("p") or v.p.size()!=r.points.size() or v.v.size()!=r.layers.size(): return false
		for i in v.v.size():
			if v.v[i]>=r.layers[i].assets.size(): return false
		return true
	if item.prop=="order": return v is Array and v.size()==r.layers.size() and range(v.size()).all(func(i): return i in v)
	if item.prop=="event": return v is String
	var obj=subject(r,item)
	if obj==null or obj.get("locked",false): return false
	if item.prop.begins_with("fx:"): return typeof(v) in [TYPE_FLOAT,TYPE_INT] and not r.layers[item.idx].get("locked",false)
	match item.prop:
		"variant": return v is int and v>=0 and v<obj.assets.size()
		"p": return v is Vector2
		"relative": return v is Vector2 and obj.has("parent")
		"control": return v is Dictionary and v.has("world")
		"turn","magnify": return obj.ids.size()<=1 and typeof(v) in [TYPE_FLOAT,TYPE_INT]
		"opacity": return typeof(v) in [TYPE_FLOAT,TYPE_INT]
	return false

static func gather(r,selection):
	var batch=[]
	for mark in selection:
		var key=entry(r,mark.lane,mark.t)
		if key==null: return []
		batch.append({"lane":mark.lane,"key":key})
	return batch

static func validate_move(r,batch,delta,copy=false):
	if batch.is_empty(): return "未选择关键帧"
	for m in batch:
		var target=m.key.t+delta
		if target<0 or target>r.duration: return "已超出片段范围"
		if not compatible(r,m.lane,m.key): return "此轨道不兼容或已锁定"
		if target in times(r,m.lane):
			var vacated=not copy and batch.any(func(other):return same(other.lane,m.lane) and other.key.t==target)
			if not vacated: return "目标帧已有关键帧，未覆盖"
	return ""

static func move(r,batch,delta,copy=false):
	var error=validate_move(r,batch,delta,copy)
	if error!="": return error
	if not copy:
		for m in batch: erase(r,m.lane,m.key.t)
	for m in batch: insert(r,m.lane,m.key,m.key.t+delta)
	return ""
