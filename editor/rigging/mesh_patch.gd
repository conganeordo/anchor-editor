extends RefCounted
## Keep unrelated triangles intact when inserting a point or filling a vertex fan.

static func insert(l,uv):
	var id=l.coords.size()
	var offset=-1
	var ids=[]
	var w=Vector3.ZERO
	var area=0.0
	for t in range(0,l.tris.size(),3):
		var a=l.coords[l.tris[t]]
		var b=l.coords[l.tris[t+1]]
		var c=l.coords[l.tris[t+2]]
		area=(b-a).cross(c-a)
		if absf(area)<=1e-8:continue
		w=Vector3((b-uv).cross(c-uv),(c-uv).cross(a-uv),(a-uv).cross(b-uv))/area
		if w[w.min_axis_index()]>=-0.000001:
			offset=t
			ids=l.tris.slice(t,t+3)
			break
	if ids.is_empty():return {}
	var opposite=w.min_axis_index()
	var tris=[]
	if w[opposite]<=0.000001 or absf(w[opposite]*area)<=1e-8:
		# Split both sides by edge identity, even when the faces have different areas.
		var x=ids[(opposite+1)%3]
		var y=ids[(opposite+2)%3]
		w[opposite]=0.0
		w/=w.x+w.y+w.z
		uv=l.coords[x].lerp(l.coords[y],w[(opposite+2)%3])
		for t in range(0,l.tris.size(),3):
			var face=l.tris.slice(t,t+3)
			if x not in face or y not in face:
				tris.append_array(face)
				continue
			var k=face.find(x)
			if face[(k+1)%3]!=y:k=face.find(y)
			var a=face[k]
			var b=face[(k+1)%3]
			var c=face[(k+2)%3]
			for end in [a,b]:
				if absf((l.coords[end]-uv).cross(l.coords[c]-uv))<=1e-8:return {}
			tris.append_array([a,id,c,id,b,c])
	else:
		tris=l.tris.slice(0,offset)
		tris.append_array(l.tris.slice(offset+3))
		for j in 3:tris.append_array([ids[j],ids[(j+1)%3],id])
	return {"tris":tris,"ids":ids,"weights":w,"uv":uv}

static func interpolate(plan,values):
	var value=0.0
	for i in 3:value+=plan.weights[i]*values[plan.ids[i]]
	return clampf(value,0,1)

static func remove(l,id):
	var ring={}
	var tris=[]
	var area=0.0
	for t in range(0,l.tris.size(),3):
		var face=l.tris.slice(t,t+3)
		var k=face.find(id)
		if k<0:
			tris.append_array(face)
			continue
		var a=face[(k+1)%3]
		var b=face[(k+2)%3]
		for v in [a,b]:
			if not ring.has(v):ring[v]=[]
			ring[v].append(b if v==a else a)
		area+=(l.coords[a]-l.coords[id]).cross(l.coords[b]-l.coords[id])
	if ring.size()<3:return []
	var current=ring.keys()[0]
	for v in ring:
		if ring[v].size()>2:return []
		if ring[v].size()==1:current=v
	var order=[]
	var poly=PackedVector2Array()
	while not current in order:
		order.append(current)
		poly.append(l.coords[current])
		var next=-1
		for v in ring[current]:
			if not v in order:
				next=v
				break
		if next==-1:break
		current=next
	if order.size()!=ring.size():return []
	var fill=Geometry2D.triangulate_polygon(poly)
	if fill.size()!=3*(order.size()-2):return []
	var covered=0.0
	for i in range(0,fill.size(),3):
		var a=fill[i]
		var b=fill[i+1]
		var c=fill[i+2]
		var cross=(poly[b]-poly[a]).cross(poly[c]-poly[a])
		if absf(cross)<=1e-8:return []
		covered+=absf(cross)
		if cross*area<0:tris.append_array([order[a],order[c],order[b]])
		else:tris.append_array([order[a],order[b],order[c]])
	if not is_equal_approx(covered,absf(area)):return []
	for i in tris.size():
		if tris[i]>id:tris[i]-=1
	return tris
