extends SceneTree

const Refine=preload("res://editor/rigging/mesh_refine.gd")
const Patch=preload("res://editor/rigging/mesh_patch.gd")
var failed=false

func expect(ok,what):
	if ok:return
	printerr("FAIL ",what)
	failed=true

func verify(result):
	var area=0.0
	var edges={}
	for t in range(0,result.tris.size(),3):
		var face=result.tris.slice(t,t+3)
		var a=result.coords[face[0]]
		var b=result.coords[face[1]]
		var c=result.coords[face[2]]
		var cross=(b-a).cross(c-a)
		expect(cross>0,"winding")
		area+=cross/2
		for j in 3:
			var edge=Refine.edge(face[j],face[(j+1)%3])
			edges[edge]=edges.get(edge,0)+1
	expect(is_equal_approx(area,1.0),"area")
	for edge in edges:
		var a=result.coords[edge.x]
		var b=result.coords[edge.y]
		var boundary=(a.x==b.x and a.x in [0.0,1.0]) or (a.y==b.y and a.y in [0.0,1.0])
		expect(edges[edge]==(1 if boundary else 2),"edge %s -> %s, count %d"%[a,b,edges[edge]])
	for i in result.coords.size():
		var uv=result.coords[i]
		expect(is_equal_approx(result.weights[i],uv.x),"linear weights")
		for field in result.material.values():expect(is_equal_approx(field[i],uv.y),"linear material")

func _initialize():
	var l={"coords":[Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN],
		"weights":[0.0,1.0,1.0,0.0],"tris":[0,1,2,0,2,3],"material":{}}
	for channel in ["stretch","stiffness","bend","area"]:l.material[channel]=[0.0,0.0,1.0,1.0]
	var grid=Refine.split(l,{0:true,3:true})
	verify(grid)
	expect(grid.coords.size()==5,"one shared midpoint")
	for mask in range(1,16):
		var selected={}
		for j in 4:
			if mask & (1<<j):selected[3*j]=true
		verify(Refine.split(grid,selected))
	var all=Refine.split(grid,{0:true,3:true,6:true,9:true})
	var faces={}
	for i in range(0,all.tris.size(),3):faces[i]=true
	verify(Refine.split(all,faces))
	for p in [Vector2(0.25,0.5),Vector2(0.5,0.5),Vector2(0.75,0)]:
		var part=l.duplicate(true)
		var plan=Patch.insert(l,p)
		part.coords.append(plan.uv)
		part.weights.append(Patch.interpolate(plan,l.weights))
		for field in part.material.values():field.append(Patch.interpolate(plan,field))
		part.tris=plan.tris
		verify(part)
		part.tris=Patch.remove(part,4)
		part.coords.pop_back()
		part.weights.pop_back()
		for field in part.material.values():field.pop_back()
		verify(part)
	expect(Refine.split(l,{}).has("error"),"empty selection")
	var full=l.duplicate(true)
	full.coords.resize(5000)
	full.weights.resize(5000)
	expect(Refine.split(full,{0:true}).has("error") and full.tris==l.tris,"atomic vertex limit")
	if not failed:print("PASS local splits, boundary, winding, UVs, weights and four material channels")
	quit(int(failed))
