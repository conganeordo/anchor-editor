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
	return data

static func sample(r,t):
	r.sample(t)
	var frame=[]
	for l in r.layers:
		if not l.visible: continue
		var vertices=r.geometry(l)
		var bytes=PackedByteArray()
		bytes.resize(vertices.size()*8)
		for j in vertices.size():
			bytes.encode_float(j*8,vertices[j].x)
			bytes.encode_float(j*8+4,vertices[j].y)
		frame.append({"xy":Marshalls.raw_to_base64(bytes),"variant":l.variant,"opacity":l.get("opacity",1.0)})
	return frame

static func start(r,path,first=0,count=-1):
	var f=FileAccess.open(path+".tmp",FileAccess.WRITE)
	if not f: return null
	var data=header(r)
	if count<0: count=r.duration
	data.events=[]
	for ev in r.clips[r.current].events:
		if ev.t>=first and ev.t<=first+count:
			data.events.append({"t":ev.t-first,"name":ev.name})
	data.erase("frames")
	f.store_string(JSON.stringify(data).trim_suffix("}")+', "frames":[')
	return f

static func append(f,r,t,first=0):
	if t>first: f.store_string(",")
	f.store_string(JSON.stringify(sample(r,t)))
	return f.get_error()==OK

static func finish(f,path):
	f.store_string("]}")
	f.flush()
	var err=f.get_error()
	f.close()
	return err==OK and DirAccess.rename_absolute(path+".tmp",path)==OK
