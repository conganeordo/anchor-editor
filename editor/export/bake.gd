extends RefCounted

# AVM1: one topology per layer, LE float32 position streams per frame.
static func header(r):
	var data={"anchor_motion":1,"name":r.current,"fps":r.fps,"layers":[],"frames":[],"events":r.clips[r.current].events}
	for l in r.layers:
		if not l.visible: continue
		var uv=[]
		for v in r.uvs(l): uv.append([v.x,v.y])
		var images=[]
		for a in l.assets: images.append(a.png)
		data.layers.append({"name":l.title,"uv":uv,"triangles":Array(r.triangles(l)),"images":images,"skins":l.get("skins",{})})
		if l.has("cut"): data.layers.back().cut=l.cut
	return data

static func sample(r,t):
	r.sample(t,1.0,false,false,true)
	if not r.native.prepare(r): return []
	var frame=[]
	var meshes=r.geometry_all(true)
	for index in r.layers.size():
		var l=r.layers[index]
		if not l.visible: continue
		var vertices=meshes[index]
		var bytes=vertices.to_byte_array()
		# Double-precision builds must still write the AVM1 float32 format.
		if bytes.size()!=vertices.size()*8:
			bytes.resize(vertices.size()*8)
			for j in vertices.size():
				bytes.encode_float(j*8,vertices[j].x)
				bytes.encode_float(j*8+4,vertices[j].y)
		frame.append({"xy":Marshalls.raw_to_base64(bytes),"variant":l.variant,"opacity":l.get("opacity",1.0)})
	return frame

static func markers(r):
	var row={}
	for a in r.points:
		var title=a.get("title","")
		if title=="": continue
		var angle=0.0
		if a.has("parent"): angle=(a.p-r.points[a.parent].p).angle()
		var position=a.p+r.presentation_offset
		row[title]=[position.x,position.y,angle]
	return row

static func start(r,path,first=0,count=-1,include_markers=false):
	var f=FileAccess.open(path+".tmp",FileAccess.WRITE)
	if not f: return null
	var data=header(r)
	if count<0: count=r.duration
	data.events=[]
	for ev in r.clips[r.current].events:
		if ev.t>=first and ev.t<=first+count:
			data.events.append({"t":ev.t-first,"name":ev.name})
	var ids=range(r.layers.size()).filter(func(i): return r.layers[i].visible)
	var times=[first]
	for key in r.clips[r.current].get("order",[]):
		if key.t>first and key.t<first+count: times.append(key.t)
	if times.size()>1 or r.draw_order(first)!=range(r.layers.size()):
		data.order=[]
		for t in times:
			var order=[]
			for i in r.draw_order(t):
				if i in ids: order.append(ids.find(i))
			data.order.append({"t":t-first,"value":order})
	if include_markers: f.set_meta("markers",[])
	data.erase("frames")
	f.store_string(JSON.stringify(data).trim_suffix("}")+', "frames":[')
	return f

static func append(f,r,t,first=0):
	if t>first: f.store_string(",")
	f.store_string(JSON.stringify(sample(r,t)))
	if f.has_meta("markers"): f.get_meta("markers").append(markers(r))
	return f.get_error()==OK

static func finish(f,path):
	f.store_string("]")
	if f.has_meta("markers"): f.store_string(',"markers":'+JSON.stringify(f.get_meta("markers")))
	f.store_string("}")
	f.flush()
	var err=f.get_error()
	f.close()
	return err==OK and DirAccess.rename_absolute(path+".tmp",path)==OK
