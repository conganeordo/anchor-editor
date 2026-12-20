extends "res://tests/integration/workflow.gd"

func run():
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	phase="curves"
	var motion=editor.r.Motion
	for i in 101:
		var u=i/100.0
		var legacy=motion.ease_fraction([0.2,0.7],u)
		var now=motion.ease_fraction([1.0/3.0,0.2,2.0/3.0,0.7],u)
		expect(absf(now-legacy)<0.00001,"legacy easing")
		expect(absf(motion.ease_fraction([0,0,1,1],u)-u)<0.00001,"linear diagonal")
	var sheet=editor.timeline
	var start=sheet.position+Vector2(sheet.px(0)-13,sheet.row_y(0)-7)
	var stop=sheet.position+Vector2(sheet.px(25),sheet.row_y(0)+7)
	send_mouse(start,true)
	send_mouse(stop,false)
	await settle()
	expect(sheet.selections.map(func(m): return m.t)==[0,24],"selection without motion events")
	await drag(start,stop)
	expect(sheet.selections.map(func(m): return m.t)==[0,24],"two-key selection")
	if not failures.is_empty():
		quit(1)
		return
	var before=editor.r.keys.duplicate(true)
	await click(sheet.button_center("curve"))
	var graph=editor.find_child("CurveGraph",true,false)
	if not graph:
		print("FAIL graph not found")
		quit(1)
		return
	var dialog=graph.get_parent()
	var preset=graph.global_position+Vector2(graph.size.x*0.9,20)
	window_mouse(dialog,preset,true)
	window_mouse(dialog,preset,false)
	await settle()
	expect(graph.curve is Array,"preset applied")
	if graph.curve is Array:
		var from=graph.global_position+graph.screen(graph.handle(0))
		var to=graph.global_position+graph.screen(Vector2(0.3,0.65))
		window_mouse(dialog,from,true)
		var drag_event=InputEventMouseMotion.new()
		drag_event.position=to
		drag_event.global_position=to
		drag_event.button_mask=MOUSE_BUTTON_MASK_LEFT
		dialog.push_input(drag_event,true)
		window_mouse(dialog,to,false)
		expect(absf(graph.curve[1]-0.65)<0.01,"handle moved using viewport")
	await settle()
	await screenshot("curve")
	var chosen=graph.curve
	dialog.get_ok_button().pressed.emit()
	await settle()
	for t in [0,24]:
		expect(editor.r.keys[t].get("curve")==chosen,"applied at "+str(t))
		expect(editor.r.keys[t].p==before[t].p,"values intact")
	expect(editor.r.keys[48]==before[48],"other segments untouched")
	var decoded=editor.Doc.decode(editor.Doc.encode(editor.r))
	expect(decoded!=null,"curve persistence")
	await key(KEY_Z,true)
	expect(editor.r.keys==before,"undo whole operation")
	await key(KEY_Y,true)
	expect(editor.r.keys[0].get("curve")==chosen,"redo curve")
	if failures.is_empty(): print("PASS interactive curves, old data, multi-edit and undo")
	quit(0 if failures.is_empty() else 1)

func window_mouse(dialog,pos,down):
	var ev=InputEventMouseButton.new()
	ev.position=pos
	ev.global_position=pos
	ev.pressed=down
	ev.button_index=MOUSE_BUTTON_LEFT
	dialog.push_input(ev,true)
