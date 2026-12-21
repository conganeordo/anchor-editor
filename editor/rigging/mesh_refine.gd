extends RefCounted
## Keys are offsets in the triangle index buffer. Boundary edges stay intact
## so an adjacent unselected face never acquires a hanging vertex.
const LIMIT=5000

static func pick(tris,vertices,rect,single):
	var selected={}
	var box=rect.abs()
	for t in range(0,tris.size(),3):
		var a=vertices[tris[t]]
		var b=vertices[tris[t+1]]
		var c=vertices[tris[t+2]]
		if single:
			if Geometry2D.point_is_inside_triangle(rect.end,a,b,c):
				selected[t]=true
				break
		elif box.has_point((a+b+c)/3.0):
			selected[t]=true
	return selected

static func edge(a,b):
	return Vector2i(mini(a,b),maxi(a,b))

static func append_vertex(out,ids):
	var uv=Vector2.ZERO
	var weight=0.0
	for id in ids:
		uv+=out.coords[id]
		weight+=out.weights[id]
	out.coords.append(uv/ids.size())
	out.weights.append(weight/ids.size())
	for field in out.material.values():
		var value=0.0
		for id in ids:value+=field[id]
		field.append(value/ids.size())
	return out.coords.size()-1

static func split(layer,selected):
	if selected.is_empty():return {"error":"未选中三角形，请单击网格或框住三角形中心"}
	var out={"coords":layer.coords.duplicate(),"weights":layer.weights.duplicate(),
		"material":layer.get("material",{}).duplicate(true),"tris":[]}
	var counts={}
	var ts=layer.tris
	for t in selected:
		for j in 3:
			var key=edge(ts[t+j],ts[t+(j+1)%3])
			counts[key]=counts.get(key,0)+1
	var mids={}
	for t in range(0,ts.size(),3):
		if not selected.has(t):
			out.tris.append_array([ts[t],ts[t+1],ts[t+2]])
			continue
		var ids=[ts[t],ts[t+1],ts[t+2]]
		var mid=[-1,-1,-1]
		for j in 3:
			var key=edge(ids[j],ids[(j+1)%3])
			if counts[key]!=2:continue
			if not mids.has(key):mids[key]=append_vertex(out,[key.x,key.y])
			mid[j]=mids[key]
		var start=out.tris.size()
		subdivide(out,ids,mid)
		if out.coords.size()>LIMIT:return {"error":"加密后超过 5000 个顶点，请缩小选区"}
		for k in range(start,out.tris.size(),3):
			var a=out.coords[out.tris[k]]
			var b=out.coords[out.tris[k+1]]
			var c=out.coords[out.tris[k+2]]
			if absf((b-a).cross(c-a))<=0.00000001:
				return {"error":"选区内已有过小的三角形，请缩小选区"}
	return out

static func subdivide(out,v,m):
	match m.count(-1):
		3:
			var center=append_vertex(out,v)
			for i in 3:out.tris.append_array([v[i],v[(i+1)%3],center])
		2:
			var i=0
			while m[i]<0:i+=1
			var c=v[(i+2)%3]
			out.tris.append_array([v[i],m[i],c,m[i],v[(i+1)%3],c])
		1:
			var i=m.find(-1)
			var a=v[i]
			var b=v[(i+1)%3]
			var c=v[(i+2)%3]
			var x=m[(i+1)%3]
			var y=m[(i+2)%3]
			out.tris.append_array([x,c,y])
			if out.coords[a].distance_squared_to(out.coords[x])<out.coords[b].distance_squared_to(out.coords[y]):
				out.tris.append_array([a,b,x,a,x,y])
			else:
				out.tris.append_array([a,b,y,b,x,y])
		0:
			for i in 3:out.tris.append_array([v[i],m[i],m[(i+2)%3]])
			out.tris.append_array(m)
