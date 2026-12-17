extends "res://tests/integration/workflow.gd"

func action(id):
	return editor.chrome.buttons[id].box.get_center()

func metrics(tag):
	await settle()
	move(editor.stage.position+Vector2(24,60))
	await settle()
	var size=editor.size
	var bar=editor.chrome.buttons
	var boxes=[]
	for id in bar:
		var item=bar[id]
		expect(Rect2(Vector2.ZERO,size).encloses(item.box),id+" outside")
		expect(not item.tip.is_empty(),id+" tooltip missing")
		for other in boxes:
			expect(not item.box.intersects(other),id+" overlaps another action")
		boxes.append(item.box)
	boxes.clear()
	for b in editor.timeline.buttons:
		expect(b[0].end.x<=size.x and not b[2].is_empty(),"timeline "+b[3])
		for other in boxes: expect(not b[0].intersects(other),"overlap "+b[3])
		boxes.append(b[0])
	expect(bar.save.box.size==Vector2(28,26),"fixed toolbar target size")
	expect(editor.panels.inspector.size.x<=editor.panels.scroller.size.x+1,"inspector overflow")
	expect(editor.stage.size.x>=397 and editor.stage.size.y>=240,"usable canvas size")
	expect(root.get_screen_transform().get_scale().is_equal_approx(Vector2.ONE),"no viewport scaling")
	print(tag," window ",size," stage ",editor.stage.size," button ",bar.save.box.size," scale ",root.get_screen_transform().get_scale())
	await screenshot(tag)

func run():
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	phase="layout"
	await metrics("studio")
	root.size=Vector2i(960,620)
	await metrics("compact")
	if visual:
		root.mode=Window.MODE_MAXIMIZED
		await create_timer(0.35).timeout
		await metrics("maximized")
		root.mode=Window.MODE_WINDOWED
		await create_timer(0.2).timeout
	else:
		root.size=Vector2i(1920,1080)
		await metrics("wide")
	root.size=Vector2i(1180,750)
	await settle()
	phase="workspace"
	var initial=editor.stage.size
	await click(action("zoom_in"))
	editor.stage.pan=Vector2(11,-4)
	var zoom=editor.stage.zoom
	await click(action("left"))
	expect(not editor.panels.tree.visible and editor.stage.size.x>initial.x,"hide layers")
	expect(editor.stage.zoom==zoom and editor.stage.pan==Vector2(11,-4),"manual view preserved")
	await click(action("left"))
	await key(KEY_TAB)
	expect(not editor.panels.tree.visible and not editor.panels.scroller.visible,"focus mode")
	await key(KEY_TAB)
	expect(editor.panels.tree.visible and editor.panels.scroller.visible,"focus restore")
	await click(action("fit"))
	expect(editor.stage.pan==Vector2.ZERO,"fit resets pan")
	await click(action("snap"))
	expect(editor.snap,"snap toggle")
	await click(action("snap"))
	await click(action("pin"))
	expect(editor.tool==1,"anchor tool")
	await key(KEY_V)
	var tree=editor.panels.tree
	phase="visibility"
	var at=layer_position(10)
	for i in [1,2]:
		var item=tree.get_root().get_first_child()
		var p=tree.global_position+tree.get_item_area_rect(item,i).get_center()
		await click(p)
		var l=editor.r.layers[10]
		expect(not l.visible if i==1 else l.get("locked",false),"icon column "+str(i))
		await click(p)
		expect(l.visible and not l.get("locked",false),"restore column "+str(i))
	phase="context menu"
	await click(at,MOUSE_BUTTON_RIGHT)
	var menu=editor.get_node_or_null("LayerActions")
	expect(menu!=null and menu.visible and editor.stage.selected==10,"right click layer")
	if menu:
		menu.hide()
		await settle()
	phase="numeric fields"
	var inputs=editor.panels.inspector.find_children("*","LineEdit",true,false)
	expect(not inputs.is_empty(),"opacity input")
	if not inputs.is_empty():
		var field=inputs.back()
		var original=field.text
		field.grab_focus()
		await key(KEY_DOWN)
		expect(field.text.to_float()==original.to_float()-1,"step opacity")
		await key(KEY_ESCAPE)
		expect(field.text==original and not field.has_focus(),"cancel changes")
	phase="layout preferences"
	await key(KEY_F,true)
	expect(tree.get_viewport().gui_get_focus_owner()==editor.panels.search,"focus layer search")
	editor.panels.search.text="小腿"
	editor.panels.search.text_changed.emit("小腿")
	await settle()
	expect(tree.get_root().get_child_count()==2,"filter layer list")
	await key(KEY_ESCAPE)
	expect(not editor.panels.search.has_focus() and editor.panels.search.text=="","escape clears filter")
	await settle()
	var grip=editor.get_node("Grip0")
	await drag(grip.get_global_rect().get_center(),grip.get_global_rect().get_center()+Vector2(38,0))
	expect(editor.LEFT>244,"resize layer pane")
	var saved=editor.LEFT
	var cfg="user://ui-test.cfg"
	expect(editor.Workspace.save_layout(editor,cfg)==OK,"persist layout")
	editor.reset_workspace()
	expect(editor.LEFT==220,"restore default sizes")
	editor.Workspace.load_layout(editor,cfg)
	editor.layout()
	expect(editor.LEFT==saved,"reload layout")
	editor.reset_workspace()
	await settle()
	phase="command search"
	await click(action("commands"))
	var d=editor.get_node_or_null("CommandPalette")
	if not d:
		print("FAIL no command palette")
		quit(1)
		return
	d.search.text="网格"
	d.search.text_changed.emit("网格")
	await settle()
	expect(d.matches.size()>=2,"mesh actions found")
	await screenshot("commands")
	d.results.item_activated.emit(d.matches.size()-1)
	await settle()
	expect(editor.panels.tab==1 and not editor.dialog_open,"open mesh tab")
	await key(KEY_P,true)
	d=editor.get_node_or_null("CommandPalette")
	if d:
		d.search.text="没有这条命令"
		d.search.text_changed.emit(d.search.text)
		expect(d.get_ok_button().disabled,"no false matches")
		d.search.text="贴图库"
		d.search.text_changed.emit(d.search.text)
		await settle()
		for down in [true,false]:
			var enter=InputEventKey.new()
			enter.keycode=KEY_ENTER
			enter.pressed=down
			d.push_input(enter,true)
		await settle()
		var library=editor.get_node_or_null("VariantLibrary")
		expect(library!=null and library.visible,"keyboard command activation")
		if library:
			library.get_ok_button().pressed.emit()
			await settle()
	else: expect(false,"palette via keyboard")
	if failures.is_empty(): print("PASS workspace density, window sizing, visibility, focus, context and commands")
	quit(0 if failures.is_empty() else 1)
