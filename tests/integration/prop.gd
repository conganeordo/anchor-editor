extends "res://tests/integration/workflow.gd"

func run():
	output=output.path_join("prop")
	motion_name="hose.motion.json"
	start_trace("hose")
	var sheet=Image.create_empty(240,320,false,Image.FORMAT_RGBA8)
	sheet.fill_rect(Rect2i(54,10,32,212),Color.SKY_BLUE)
	sheet.fill_rect(Rect2i(42,210,56,82),Color.GOLD)
	sheet.fill_rect(Rect2i(48,232,44,8),Color.DARK_SLATE_BLUE)
	sheet.fill_rect(Rect2i(155,70,70,125),Color.TEAL)
	var path=output.path_join("Fixture.png")
	expect(sheet.save_png(path)==OK,"write input")
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	await click(editor.chrome.buttons.new.box.get_center())
	await button("导入图片")
	expect(await pick_path(path,[path]),"import")
	await button("拆分图层")
	var d=editor.get_node_or_null("SplitSheet")
	expect(d!=null and d.model.parts.size()==2,"two islands")
	if failures.is_empty():
		await window_click(d,d.get_ok_button().get_global_rect().get_center())
		expect(editor.r.layers.size()==3 and not editor.r.layers[0].visible,"source hidden")
	if failures.is_empty():await bind_hose()
	if failures.is_empty():await export_by_ui("motion")
	if failures.is_empty():await compare_playback("hose.anchor.json")
	if failures.is_empty():print("PASS prop split, bind, bend and playback")
	quit(int(not failures.is_empty()))

func bind_hose():
	phase="hose"
	var id=1 if editor.r.layers[1].size.y>editor.r.layers[2].size.y else 2
	await click(layer_position(id))
	var hose=editor.r.layers[id]
	var pos=hose.origin+hose.size*Vector2(0.5,0)+Vector2(200,200)
	var mid=design(pos.x,pos.y+hose.size.y*0.4)
	await key(KEY_A)
	for f in [0.06,0.4,0.71,0.91]:await click(design(pos.x,pos.y+hose.size.y*f))
	await key(KEY_V)
	expect(hose.ids.size()==4,"four anchors")
	if not failures.is_empty():return
	await button("网格")
	await button("一体组件")
	var dialog=editor.get_node_or_null("ContinuousPart")
	expect(dialog!=null and dialog.valid,"terminal setup")
	if not failures.is_empty():return
	await window_click(dialog,dialog.get_ok_button().get_global_rect().get_center())
	await key(KEY_K)
	await click_frame(48)
	await key(KEY_K)
	expect(editor.r.keys.has(48),"loop closure")
	await click_frame(12)
	var before=editor.r.points[1].p
	await drag(mid,mid+Vector2(30,0))
	expect(editor.r.points[1].p.distance_to(before)>10,"bending")
	await key(KEY_K)
	expect(editor.r.keys.has(12),"bend recorded")
	await screenshot("bend")
	var path=output.path_join("hose.anchor.json")
	await key(KEY_S,true)
	expect(await pick_path(path) and not editor.dirty,"save prop")
	if not failures.is_empty():return
	await click(editor.chrome.buttons.new.box.get_center())
	await key(KEY_O,true)
	expect(await pick_path(path),"reopen prop")
	expect(editor.r.layers[id].strip.terminal,"rig persisted")
