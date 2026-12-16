extends RefCounted

# Keep the interchange data readable without Godot's Variant decoder.
static func map_values(v,writing):
	if writing and v is Vector2:
		return {"x":v.x,"y":v.y}
	if v is Dictionary:
		if not writing and v.size()==2 and v.get("x") is float and v.get("y") is float:
			return Vector2(v.x,v.y)
		for key in v.keys(): v[key]=map_values(v[key],writing)
	elif v is Array:
		for i in v.size(): v[i]=map_values(v[i],writing)
	elif not writing and v is float and absf(v)<2147483648 and v==floor(v):
		return int(v)
	return v

static func encode(r):
	var data={"anchor":1,"mode":r.mode,"points":r.points.duplicate(true),"layers":r.layers.duplicate(true),"frames":[]}
	data.cursor=r.cursor
	for l in data.layers:
		for i in l.assets.size(): l.assets[i]=l.assets[i].png
	for f in r.keys:
		data.frames.append({"frame":f,"pose":r.keys[f].duplicate(true)})
	return JSON.stringify(map_values(data,true), "\t")

static func decode(content):
	var raw=JSON.parse_string(content)
	if not raw is Dictionary: return null
	var d=map_values(raw,false)
	if not d is Dictionary or d.get("anchor")!=1: return null
	if not d.get("points") is Array or not d.get("layers") is Array or not d.get("frames") is Array: return null
	var r=preload("res://rig.gd").new()
	if not d.get("mode") in [0,1,2]: return null
	r.mode=int(d.mode)
	if typeof(d.get("cursor",0)) not in [TYPE_FLOAT,TYPE_INT]: return null
	r.cursor=clampf(d.get("cursor",0),0,48)
	for a in d.points:
		if not a is Dictionary or not a.get("p") is Vector2 or not a.get("fixed") is bool: return null
		if not a.get('title','') is String: return null
		for field in ["mass","influence"]:
			if typeof(a.get(field,1)) not in [TYPE_FLOAT,TYPE_INT] or a.get(field,1)<0.01 or a.get(field,1)>100: return null
		if a.has("rail") and (not a.rail is Vector2 or typeof(a.get("axis")) not in [TYPE_FLOAT,TYPE_INT]): return null
		if a.has("hinge"):
			var h=a.hinge
			if not h is Array or h.size()!=4: return null
			for i in 2:
				if not h[i] is int or h[i]<0 or h[i]>=d.points.size() or typeof(h[i+2]) not in [TYPE_FLOAT,TYPE_INT]: return null
			if h[2]>h[3] or h[2]<-180 or h[3]>180: return null
		r.points.append(a)
	for l in d.layers:
		if not l is Dictionary or not l.get("title") is String or not l.get("size") is Vector2 or not l.get("origin") is Vector2: return null
		if not l.get("locked",false) is bool or not l.get("group","") is String: return null
		if typeof(l.get("opacity",1)) not in [TYPE_FLOAT,TYPE_INT]: return null
		if not l.get("visible") is bool or not l.get("soft") is bool: return null
		if not l.get("wind",false) is bool or l.size.x<=0 or l.size.y<=0: return null
		if typeof(l.get("angle",0)) not in [TYPE_FLOAT,TYPE_INT]: return null
		if not l.get("ids") is Array or not l.get("local") is Array or l.ids.size()!=l.local.size(): return null
		for i in l.ids.size():
			if not l.ids[i] is int or l.ids[i]<0 or l.ids[i]>=r.points.size() or not l.local[i] is Vector2: return null
		if not l.get("assets") is Array or not l.get("variant") is int or l.variant<0 or l.variant>=l.assets.size(): return null
		for i in l.assets.size():
			if not l.assets[i] is String: return null
			var img=Image.new()
			if img.load_png_from_buffer(Marshalls.base64_to_raw(l.assets[i]))!=OK: return null
			l.assets[i]=r.asset(img)
		if not r.MeshTools.valid(l) or not l.get('protect',false) is bool: return null
		r.layers.append(l)
	for k in d.frames:
		if not k is Dictionary or not k.get("frame") is int or not k.get("pose") is Dictionary: return null
		if k.frame<0 or k.frame>48: return null
		var s=k.pose
		if not s.get("p") is Array or not s.get("v") is Array or s.p.size()!=r.points.size() or s.v.size()!=r.layers.size(): return null
		for p in s.p:
			if not p is Vector2: return null
		for i in s.v.size():
			if not s.v[i] is int or s.v[i]<0 or s.v[i]>=r.layers[i].assets.size(): return null
		r.keys[k.frame]=s
	return r
