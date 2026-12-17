extends "res://tests/integration/workflow.gd"

func run():
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	var r=editor.r
	phase="inheritance"
	await choose_layer(9)
	var base=r.pose().p
	await drag(design(200,137),design(220,149))
	for i in base.size():
		expect(r.points[i].p.distance_to(base[i]+Vector2(20,12))<0.02,"body moves descendant "+str(i))
	await key(KEY_Z,true)
	await click(design(200,137))
	await button("锁定")
	expect(r.points[0].get("locked",false) and r.points[0].block,"both enabled")
	await drag(design(200,137),design(220,149))
	expect(r.points[0].p==base[0],"direct lock")
	await button("锁定")
	expect(not r.points[0].get("locked",false) and r.points[0].block,"unlock preserves barrier")
	await choose_layer(4)
	await click(design(155,377))
	await button("跟随")
	expect(not r.points[4].get("follow",true),"follow off")
	await key(KEY_Z,true)
	expect(r.points[4].get("follow",true),"undo follow")
	await screenshot("direction")
	var menu=editor.panels.inspector.find_child("ParentPin",true,false)
	expect(menu!=null and menu.selected>0,"upstream menu")
	if menu:
		menu.item_selected.emit(0)
		await settle()
		expect(not r.points[4].has("parent"),"detach parent")
		await key(KEY_Z,true)
		expect(r.points[4].parent==3,"undo detach")
	var inputs=editor.panels.inspector.find_children("*","LineEdit",true,false).filter(func(f):return f.has_meta("numeric_label"))
	expect(inputs.size()>=2,"offset fields")
	if inputs.size()>=2:
		inputs[1].text_submitted.emit("52")
		await settle()
		expect(absf(r.points[4].p.y-(base[3].y+52))<0.01,"relative edit requests ankle target")
		await key(KEY_Z,true)
	for mode in 3:
		r.mode=mode
		r.restore({"p":base,"v":r.pose().v})
		r.solve(4,Vector2(-500,300))
		for i in [0,1,2,8,9,10]:
			expect(r.points[i].p.is_equal_approx(base[i]),"barrier protects "+str(i))
	var rig=editor.Rig.new()
	for i in 4: rig.point(Vector2(i,0))
	rig.points[0].parent=1
	rig.points[1].parent=2
	rig.points[1].block=true
	rig.points[3].parent=2
	rig.points[3].follow=false
	rig.solve(2,Vector2(5,0))
	expect(rig.points[0].p==Vector2(3,0) and rig.points[3].p==Vector2(3,0),"reverse order and opt out")
	rig.place({2:Vector2(6,0),1:Vector2(8,0)})
	expect(rig.points[0].p==Vector2(7,0),"explicit target wins once")
	rig.points[1].locked=true
	rig.solve(2,Vector2(9,0))
	expect(rig.points[1].p==Vector2(8,0) and rig.points[0].p==Vector2(7,0),"lock cuts inheritance")
	phase="sampling"
	r.mode=0
	r.points[0].locked=true
	var saved=r.points[0].p
	for id in [0,4]:
		var track=r.Motion.track(r.points[id],r.current,"p",true)
		r.Motion.put(track,0,Vector2(70,70),"linear")
		r.Motion.put(track,40,Vector2(100,100),"linear")
	var copy=editor.Doc.decode(editor.Doc.encode(r))
	for t in [20,0,40,19]:
		copy.sample(t)
		expect(copy.points[0].p==saved,"lock survives seek "+str(t))
	copy.points[0].parent=4
	expect(editor.Doc.decode(editor.Doc.encode(copy))==null,"cycle rejected")
	if failures.is_empty(): print("PASS directional pins, editor toggles, independent locks and seek")
	quit(0 if failures.is_empty() else 1)
