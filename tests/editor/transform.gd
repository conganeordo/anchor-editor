extends "res://tests/integration/workflow.gd"

func run():
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	await click(editor.chrome.buttons.new.box.get_center())
	var image=Image.create(160,80,false,Image.FORMAT_RGBA8)
	image.fill(Color("42d6bc"))
	image.fill_rect(Rect2i(108,8,40,32),Color("e87715"))
	var path=ProjectSettings.globalize_path("user://Asymmetric.png")
	image.save_png(path)
	root.files_dropped.emit(PackedStringArray([path]))
	await settle()
	var center=design(200,200)
	await drag(center,design(246,223))
	expect(editor.r.points.is_empty(),"placement stays unbound")
	var l=editor.r.layers[0]
	var before=editor.r.warp(l,l.size*0.5)
	expect(before.distance_to(Vector2(46,23))<0.03,"static placement")
	await click(Vector2(editor.timeline_x(24),editor.timeline.position.y+editor.timeline.HEADER+10))
	await click(editor.timeline.button_center("record"))
	await drag(design(246,223),design(288,110))
	if editor.r.points.size()!=1:
		print("FAIL missing automatic pivot")
		quit(1)
		return
	expect(editor.r.points[0].p.distance_to(Vector2(88,-90))<0.03,"endpoint")
	await key(KEY_Z,true)
	expect(editor.r.points.is_empty(),"undo inserts no stray pivot")
	await key(KEY_Y,true)
	expect(editor.r.points.size()==1,"redo pivot")
	editor.change_numeric("90","turn")
	editor.change_numeric("150","magnify")
	editor.change_opacity("50")
	var r=editor.Doc.decode(editor.Doc.encode(editor.r))
	if r==null:
		print("FAIL roundtrip")
		quit(1)
		return
	l=r.layers[0]
	for t in [24,12,0,36,7]:
		var u=minf(t/24.0,1.0)
		r.sample(t)
		var c=before.lerp(Vector2(88,-90),u)
		var expected=c+Vector2(80,0).rotated(u*PI/2)*(1.0+u*0.5)
		expect(r.warp(l,Vector2(160,40)).distance_to(expected)<0.05,"authored motion at "+str(t))
		expect(absf(l.opacity-(1.0-0.5*u))<0.001,"opacity at "+str(t))
	r.duplicate_clip("offset")
	r.layers[0].tracks["offset"].erase("turn")
	r.sample(24)
	expect(l.turn==0,"angle default in new clip")
	if failures.is_empty(): print("PASS independent position, rotation, size, opacity and undo")
	quit(0 if failures.is_empty() else 1)
