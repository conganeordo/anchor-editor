extends "res://tests/integration/ui_driver.gd"

var presses=0

func run():
	output=output.path_join("driver")
	start_trace("checks")
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	phase="resize"
	for size in [Vector2i(1080,700),Vector2i(1240,760)]:
		root.size=size
		expect(await wait_until(func():return editor.size==Vector2(size),"layout "+str(size)),"resize")
		await settle()
		await click_frame(12)
		await click_frame(24)
		await screenshot("layout-"+str(size.x))

	phase="focus"
	var search=editor.panels.search
	await click(search.get_global_rect().get_center())
	expect(root.gui_get_focus_owner()==search,"focus search")
	var tool=editor.tool
	await key(KEY_A)
	expect(editor.tool==tool,"typing does not switch tools")
	await key(KEY_ESCAPE)
	expect(root.gui_get_focus_owner()!=search,"release search focus")
	await key(KEY_A)
	expect(editor.tool==1,"shortcut restored")
	await key(KEY_V)

	phase="hit"
	var probe=Button.new()
	probe.text="Input target"
	probe.position=Vector2(400,200)
	probe.size=Vector2(160,50)
	root.add_child(probe)
	probe.pressed.connect(func():presses+=1)
	var cover=Button.new()
	cover.name="Cover"
	cover.text="Overlay"
	cover.position=probe.position
	cover.size=probe.size
	root.add_child(cover)
	await settle()
	var reason=await click_control(probe,"target")
	expect(reason.begins_with("blocked by ") and "Cover" in reason and presses==0,"occlusion detected")
	cover.hide()
	probe.disabled=true
	await settle()
	expect(await click_control(probe,"target")=="disabled" and presses==0,"disabled")
	probe.disabled=false
	await settle()
	expect(await click_control(probe,"target")=="" and presses==1,"unblocked click")
	if failures.is_empty(): print("PASS viewport resize, focus, occlusion and disabled controls")
	quit(int(not failures.is_empty()))
