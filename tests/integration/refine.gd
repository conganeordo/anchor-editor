extends "res://tests/integration/workflow.gd"

func run():
	output=output.path_join("refine")
	await super.run()

func finish():
	if failures.is_empty():await exercise()
	if failures.is_empty():print("PASS local refinement, undo and playback")
	quit(0 if failures.is_empty() else 1)

func exercise():
	phase="mesh"
	await choose_layer(0)
	await button("网格")
	await button("笔刷")
	await click(design(60,300))
	var layer=editor.r.layers[0]
	if not layer.has("weights"):
		expect(false,"brush creates mesh")
		return
	expect(layer.weights.min()<1.0,"painted weight")
	await button("局部加密")
	expect(editor.tool==5,"refine tool")
	if not failures.is_empty():return
	var before=layer.coords.duplicate()
	var weights=layer.weights.duplicate()
	var tris=layer.tris.duplicate()
	var keys=editor.r.keys.duplicate(true)
	var geo=editor.stage.geo[0].duplicate()
	var history=editor.history.size()
	var start=design(22,260)
	var end=design(108,365)
	move(start)
	send_mouse(start,true)
	move(end,true)
	await settle()
	await screenshot("preview")
	var selected=editor.refine.selected.duplicate()
	expect(selected.size()>1 and selected.size()*3<tris.size(),"partial preview")
	await key(KEY_ESCAPE)
	send_mouse(end,false)
	await settle()
	expect(editor.dragging=="" and layer.coords==before and editor.history.size()==history,"cancel preview")
	if not failures.is_empty():return
	var t=selected.keys()[0]
	var center=(geo[tris[t]]+geo[tris[t+1]]+geo[tris[t+2]])/3
	await click(design(center.x+200,center.y+200))
	expect(layer.coords.size()==before.size()+1,"single face split")
	await key(KEY_Z,true)
	layer=editor.r.layers[0]
	expect(layer.coords==before,"undo single face")
	await button("局部加密")
	await drag(end,start)
	await screenshot("refined")
	expect(layer.coords.size()>before.size(),"added local vertices")
	expect(layer.coords.slice(0,before.size())==before and layer.weights.slice(0,weights.size())==weights,"original UVs and weights")
	expect(editor.r.keys==keys,"animation keys preserved")
	var after=layer.coords.duplicate()
	var triangles=layer.tris.duplicate()
	var painted=layer.weights.duplicate()
	var faces={}
	for k in range(0,triangles.size(),3):
		faces[Vector3i(triangles[k],triangles[k+1],triangles[k+2])]=true
	var untouched=true
	for k in range(0,tris.size(),3):
		if faces.has(Vector3i(tris[k],tris[k+1],tris[k+2]))==selected.has(k):untouched=false
	expect(untouched,"only highlighted faces replaced")
	var drift=0.0
	for i in before.size():drift=maxf(drift,geo[i].distance_to(editor.stage.geo[0][i]))
	expect(drift<0.01,"old vertices stable at animated frame: "+str(drift))
	print("Mesh ",before.size()," -> ",after.size(),", selected ",selected.size(),", drift ",drift)
	await key(KEY_Z,true)
	expect(editor.r.layers[0].tris==tris and editor.r.layers[0].weights==weights,"undo one batch")
	await key(KEY_Y,true)
	expect(editor.r.layers[0].tris==triangles,"redo")
	await button("顶点")
	layer=editor.r.layers[0]
	var v=editor.stage.geo[0]
	var sample=(v[triangles[0]]+v[triangles[1]]+v[triangles[2]])/3
	var mouse=design(sample.x+200,sample.y+200)
	await click(mouse)
	expect(layer.coords.size()==after.size()+1,"insert vertex")
	if layer.coords.size()>after.size():
		var vertex=editor.stage.geo[0][-1]
		await click(design(vertex.x+200,vertex.y+200),MOUSE_BUTTON_RIGHT)
		expect(layer.coords.size()==after.size(),"remove vertex")
		await key(KEY_Z,true)
		await key(KEY_Z,true)
		expect(editor.r.layers[0].tris==triangles,"recover refined faces")
	if not failures.is_empty():return
	phase="reopen-refined"
	await key(KEY_S,true)
	var target=editor.session.path
	expect(not editor.dirty,"saved")
	await click(editor.chrome.buttons.new.box.get_center())
	await key(KEY_O,true)
	expect(await pick_path(target),"reopen")
	if not failures.is_empty():return
	layer=editor.r.layers[0]
	expect(layer.tris==triangles and layer.coords.size()==after.size(),"saved topology")
	if not failures.is_empty():return
	var same=true
	for i in after.size():
		if layer.coords[i].distance_to(after[i])>0.00001 or absf(layer.weights[i]-painted[i])>0.00001:same=false
	expect(same,"reopened coordinates and weights")
	await click_frame(0)
	await click_frame(24)
	await screenshot("refine-reopened")
	if visual and failures.is_empty():
		phase="bake-refined"
		expect(DirAccess.copy_absolute(target,output.path_join(target.get_file()))==OK,"current player fixture")
		await export_by_ui("motion")
		if failures.is_empty():await compare_playback()
