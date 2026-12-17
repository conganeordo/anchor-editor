extends "res://tests/integration/workflow.gd"

func gaps(r):
	var coat=r.layers[9]
	var out=[]
	for pair in [[0,10],[2,2],[8,6]]:
		var next=r.layers[pair[1]]
		var a=r.warp(coat,coat.local[coat.ids.find(pair[0])])
		var b=r.warp(next,next.local[next.ids.find(pair[0])])
		out.append(snappedf(a.distance_to(b),0.001))
	return out

func run():
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	var delta=Vector2(100,0)
	for row in [["root",0,-63],["center",0,4],["chest",0,-30],["waist",0,39],["hip",-32,37],["shoulder",53,-43],["center_no_pins",0,4],["center_no_block",0,4],["center_root_only",0,4]]:
		editor.reset_doc(editor.Demo.make())
		editor.stage.pins=row[0]!="center_no_pins"
		var r=editor.r
		if row[0] in ["center_no_block","center_root_only"]:
			for i in [0,1,2,8,5,11]:
				if i!=0 or row[0]=="center_no_block": r.points[i].erase("block")
		await settle()
		var order=r.draw_order()
		for arm in [1,5]:
			expect(order.find(9)<order.find(arm) and order.find(arm)<order.find(10),"sleeve depth")
		var p=design(200+row[1],200+row[2])
		var before=r.pose().p
		var start=gaps(r)
		await drag(p,p+delta*editor.stage.zoom)
		for i in r.points.size():
			expect((r.points[i].p-before[i]).distance_to(delta)<0.05,row[0]+" point "+str(i))
		expect(gaps(r)==start,row[0]+" connected")
		editor.seek(12)
		expect(gaps(r)==start,row[0]+" interpolation")
		editor.seek(0)
		var copy=editor.Doc.decode(editor.Doc.encode(r))
		copy.sample(0)
		expect(gaps(copy)==start,row[0]+" reload")
		r.control_targets({0:r.points[0].p+delta})
		expect(gaps(r)==start,row[0]+" runtime attachment")
		r.points[0].locked=true
		expect(not preload("res://editor/rigging/rigid_drag.gd").move(editor,r.layers[9].ids,delta),"locked")
	editor.reset_doc(editor.Demo.make())
	editor.stage.pins=true
	await settle()
	await drag(design(300,272),design(207,248))
	expect(editor.r.points[13].p.distance_to(Vector2(7,48))<0.05,"move hand across jacket")
	editor.stage.pins=false
	editor.select(9)
	await click(design(207,248))
	expect(editor.stage.selected==5,"front arm wins hit test")
	editor.LayerActions.key_order(editor,range(11))
	await settle()
	await click(design(207,248))
	expect(editor.stage.selected==9,"restored jacket wins hit test")
	if failures.is_empty(): print("PASS rigid drag, lock, interpolation and reload")
	quit(int(not failures.is_empty()))
