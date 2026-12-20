extends "res://tests/integration/workflow.gd"
const Bake=preload("res://editor/export/bake.gd")
const Seams=preload("res://editor/rigging/seam_dialog.gd")

func slab(r,name,origin,ids):
	var image=Image.create(24,80,false,Image.FORMAT_RGBA8)
	image.fill(Color.SKY_BLUE if r.layers.is_empty() else Color.GOLD)
	var layer=r.layer(name,image,origin,ids,true)
	r.MeshTools.generate(layer,6,false)
	return layer

func metrics(l,p):
	var flips=0
	var area=0.0
	for k in range(0,l.tris.size(),3):
		var i=l.tris[k]
		var j=l.tris[k+1]
		var h=l.tris[k+2]
		var a=(p[j]-p[i]).cross(p[h]-p[i])
		area+=absf(a)*0.5
		if a*(l.coords[j]-l.coords[i]).cross(l.coords[h]-l.coords[i])<=0: flips+=1
	return [flips,area/(l.size.x*l.size.y),p[2].distance_to(p[3])]

func run():
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	var r=editor.Rig.new()
	for p in [Vector2(0,-80),Vector2.ZERO,Vector2(0,80)]: r.point(p)
	var a=slab(r,"arm",Vector2(-12,-80),[0,1])
	var b=slab(r,"tool",Vector2(-12,0),[1,2])
	r.mode=2
	r.points[2].p=Vector2.DOWN.rotated(PI/2)*80
	editor.reset_doc(r)
	editor.select(0)
	editor.refresh()
	expect(editor.stage.geo[0][2].distance_to(editor.stage.geo[1][1])>15,"shared pin leaves gap")
	Seams.launch(editor)
	await settle()
	var d=editor.find_children("*","ConfirmationDialog",false,false).back()
	for side in 2:
		for id in [[3,2],[0,1]][side]:
			var rect=d.bounds(side)
			var click_event=InputEventMouseButton.new()
			click_event.pressed=true
			click_event.button_index=MOUSE_BUTTON_LEFT
			click_event.position=rect.position+d.layer(side).coords[id]*rect.size
			d.pick(click_event,side)
	expect(not d.get_ok_button().disabled,"paired in preview")
	d.inputs.radius.value=44
	d.inputs.width.value=0.98
	d.confirmed.emit()
	await settle()
	expect(a.has("seams"),"committed")
	var s=a.seams[0]
	var worst=0
	var min_area=1.0
	var max_area=1.0
	for angle in [0,45,90,120,135,-120]:
		r.points[2].p=Vector2.DOWN.rotated(deg_to_rad(angle))*80
		var geo=r.geometry_all()
		for j in 2:
			expect(geo[0][s.edge[j]].distance_to(geo[1][s.paired[j]])<0.001,"welded edge")
			var m=metrics(r.layers[j],geo[j])
			worst=maxi(worst,m[0])
			min_area=minf(min_area,m[1])
			max_area=maxf(max_area,m[1])
		var width=geo[0][3].distance_to(geo[0][2])
		expect(width>=23.51 and width<=27.61,"width range")
		if angle==90: r.clips[r.current].rest=r.pose()
	print("Mechanical joint: flips ",worst," area ",min_area,"..",max_area)
	expect(worst==0,"no inverted joint triangles")
	# A short falloff at a tight elbow can invert cells *after* layer protection.
	s.radius=15
	s.overlap=4.0
	for angle in [105,120,135]:
		r.points[2].p=Vector2.DOWN.rotated(deg_to_rad(angle))*80
		var frames=r.geometry_all()
		expect(metrics(a,frames[0])[0]+metrics(b,frames[1])[0]==0,"post-join area guard")
	s.radius=44
	s.overlap=3.0
	var joined=r.geometry_all()
	expect(is_equal_approx(joined[0][3].distance_to(joined[1][0]),3.0),"overlap")
	s.overlap=0.0
	r.duplicate_clip("open")
	r.clips.open.rest.p[2]=Vector2(0,80)
	r.sample(0)
	r.current="主动画"
	for i in 11:
		r.sample(0,i/10.0,i==0)
		var geo=r.geometry_all()
		expect(geo[0][3].distance_to(geo[1][0])<0.001,"weld during fade")
		expect(metrics(a,geo[0])[0]+metrics(b,geo[1])[0]==0,"blend shape")
	var frame=Bake.sample(r,0)
	var verts=Marshalls.base64_to_raw(frame[0].xy).to_float32_array()
	expect(Vector2(verts[6],verts[7]).distance_to(r.geometry_all()[1][0])<0.001,"baked seam")
	editor.reorder_layer(0,1,"")
	expect(r.layers[1].seams[0].other==0,"layer remap")
	var reopened=editor.Doc.decode(editor.Doc.encode(r))
	expect(reopened!=null,"seam roundtrip")
	r.layers[1].seams[0].other=1
	expect(editor.Doc.decode(editor.Doc.encode(r))==null,"reject self-join")
	test_material()
	if failures.is_empty(): print("PASS surfaces")
	quit(int(not failures.is_empty()))

func test_material():
	var r=editor.Rig.new()
	r.mode=2
	for p in [Vector2.ZERO,Vector2(0,40),Vector2(0,80)]: r.point(p)
	var l=slab(r,"flag",Vector2(-12,0),[0,1,2])
	editor.reset_doc(r)
	editor.select(0)
	editor.refresh()
	var previous=l.weights.duplicate()
	editor.brush=120
	for k in range(1,5):
		editor.MeshActions.channel(editor,k)
		editor.edit_mesh(Vector2(0,75),false)
		editor.dragging=""
		var prop=editor.MeshActions.FIELDS[k]
		expect(l.material[prop].max()>0,"paint "+prop)
		editor.smooth_weights()
		var saved=l.material[prop].duplicate()
		editor.MeshActions.reset(editor)
		expect(not l.material.has(prop),"reset")
		editor.back(editor.history,editor.future)
		l=r.layers[0]
		expect(l.material[prop]==saved,"undo reset")
		editor.back(editor.future,editor.history)
		expect(not r.layers[0].material.has(prop),"redo reset")
		editor.back(editor.history,editor.future)
		l=r.layers[0]
	expect(previous==l.weights,"independent weights")
	expect(editor.Doc.decode(editor.Doc.encode(r))!=null,"material roundtrip")
	var mat=l.material
	r.points[2].p=Vector2(18,95)
	l.erase("material")
	var before=metrics(l,r.geometry_all()[0])
	l.material=mat
	var after=metrics(l,r.geometry_all()[0])
	print("Flag [flips, area ratio, width]: ",before," -> ",after)
	expect(after[0]==0 and absf(after[1]-1)<absf(before[1]-1),"area preservation")
	var invalid=editor.Doc.decode(editor.Doc.encode(r))
	invalid.layers[0].material.area.pop_back()
	expect(editor.Doc.decode(editor.Doc.encode(invalid))==null,"reject incomplete field")
