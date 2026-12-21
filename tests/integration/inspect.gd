extends "res://tests/integration/workflow.gd"

func run():
	output=output.path_join("inspect")
	await super.run()

func finish():
	if failures.is_empty():await stacks()
	if failures.is_empty():await parent_link()
	if failures.is_empty():await batch()
	if failures.is_empty():await diagnose()
	if failures.is_empty():print("PASS layer stack, batch edits and current frame checks")
	quit(int(not failures.is_empty()))

func bar(name):
	await click(editor.chrome.buttons[name].box.get_center())

func tap(d,b):
	await window_click(d,b.get_global_rect().get_center())

func by_text(d,title):
	for b in d.find_children("*","Button",true,false):
		if b.text==title:
			await tap(d,b)
			return
	expect(false,title)

func stacks():
	phase="stack"
	if not editor.auto_key:await click(editor.timeline.button_center("record"))
	await drag(layer_position(4),layer_position(2))
	expect(editor.r.draw_order().find(4)==2,"key layer order")
	for t in [0,24]:
		await click_frame(t)
		await bar("stack")
		await click(design(160,321))
		var menu=editor.get_node_or_null("LayerStack")
		if not menu:
			expect(false,"stack open")
			return
		var label=menu.get_item_text(0)
		expect(("默认" if t==0 else "24 帧绘制") in label,"order source "+label)
		expect(menu.get_item_id(1)==3,"base in front of cable")
		await screenshot("stack"+str(t))
		await key(KEY_ESCAPE)
		await settle()
	await click(design(160,321))
	await settle()
	await screenshot("locked")
	expect(editor.stage.active==0,"picked locked pin")

func parent_link():
	phase="parent"
	var pos=editor.r.points[1].p
	await click(design(pos.x+200,pos.y+200))
	var parent=editor.panels.inspector.find_child("ParentPin",true,false)
	expect(parent!=null and editor.stage.active==1,"upstream selector")
	if not failures.is_empty():return
	await click(parent.get_global_rect().get_center())
	await window_click(parent.get_popup(),Vector2(44,37))
	expect(editor.r.points[1].get("parent",-1)==0,"parent assigned")
	await screenshot("parent")
	await key(KEY_Z,true)
	await click(design(160,321))

func batch():
	phase="batch"
	await bar("batch_layers")
	var d=editor.get_node_or_null("BatchLayers")
	if not d:
		expect(false,"batch open")
		return
	expect(d.jobs.size()==3,"linked layers selected")
	await tap(d,d.all)
	expect(d.jobs.size()==5,"select all")
	await tap(d,d.flags[0])
	expect(d.jobs.size()==4,"deselect front")
	await screenshot("changes")
	await tap(d,d.get_ok_button())
	expect(editor.r.layers.filter(func(l):return not l.visible).size()==4,"hide four")
	await key(KEY_Z,true)
	expect(editor.r.layers.all(func(l):return l.visible),"one undo")
	await key(KEY_Y,true)
	expect(editor.r.layers.filter(func(l):return not l.visible).size()==4,"redo")
	await key(KEY_Z,true)

func diagnose():
	phase="issues"
	await click_frame(0)
	for i in [0,4]:
		await choose_layer(i)
		await button("网格")
		await button("顶点")
		await key(KEY_V)
	await bar("batch_layers")
	var d=editor.get_node_or_null("BatchLayers")
	if not d:
		expect(false,"batch eligibility")
		return
	await tap(d,d.all)
	await tap(d,d.prop)
	await window_click(d.prop.get_popup(),Vector2(44,d.prop.get_popup().size.y-12))
	await tap(d,d.value)
	expect(d.jobs.size()==2 and "跳过 3" in d.status.text,"skip unmeshed")
	await screenshot("skip")
	await tap(d,d.get_cancel_button())
	await button("图层接缝与焊接")
	d=null
	for child in editor.get_children():
		if child is ConfirmationDialog and child.visible:d=child
	if not d:
		expect(false,"seams")
		return
	await tap(d,d.kind)
	await window_click(d.kind.get_popup(),Vector2(45,d.kind.get_popup().size.y-12))
	expect(d.kind.selected==6,"probe mode")
	await by_text(d,"建议接口")
	await tap(d,d.get_ok_button())
	var diag=editor.frame_checks
	expect(await wait_until(func():return diag.due==0,"idle scan"),"scan")
	expect(not diag.issues.is_empty(),"deliberate gap")
	if not failures.is_empty():return
	print("Current frame ",diag.elapsed_us," us")
	await bar("issues")
	d=editor.get_node_or_null("FrameIssues")
	await screenshot("issues")
	await by_text(d,"忽略此项")
	expect(diag.visible_rows().size()<diag.issues.size(),"ignore")
	await by_text(d,"恢复忽略并复查")
	expect(diag.visible_rows().size()==diag.issues.size(),"recheck")
	await by_text(d,"定位")
	expect(editor.stage.selected==4 and diag.marker!=null,"jump to issue")
	await settle()
	await screenshot("located")
	await key(KEY_Z,true)
	await wait_until(func():return diag.due==0,"after undo")
	expect(diag.issues.is_empty(),"clean after undo")
	var count=diag.scans
	var at=design(238,85)
	var started=Time.get_ticks_msec()
	move(at)
	send_mouse(at,true)
	var samples=[]
	for step in range(1,11):
		var us=Time.get_ticks_usec()
		move(at+Vector2(18,7)*step/10.0,true)
		samples.append(Time.get_ticks_usec()-us)
		await process_frame
	send_mouse(at+Vector2(18,7),false)
	record_step("drag",{"from":[at.x,at.y],"to":[at.x+18,at.y+7],"dispatch_us":samples},started)
	print("Motion dispatch us ",samples)
	print("Drag ",Time.get_ticks_msec()-started," ms, scans ",diag.scans-count)
	expect(diag.scans==count,"no scans during drag")
	expect(editor.r.points[2].p.distance_to(Vector2(38,-115))>2,"real drag")
	expect(await wait_until(func():return diag.scans==count+1,"post drag"),"one scan after release")

	var pos=editor.r.points[2].p
	var from=design(pos.x+200,pos.y+200)
	send_mouse(from,true)
	expect(editor.dragging=="pin","pin pressed")
	move(from+Vector2(90,0),false)
	expect(editor.dragging=="" and editor.r.points[2].p==pos,"unpressed hover after missing release")
	send_mouse(from+Vector2(90,0),false)
