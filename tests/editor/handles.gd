extends "res://tests/integration/workflow.gd"

func screen(pos):
	return editor.stage.position+editor.stage.center()+pos*editor.stage.zoom

func run():
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	var img=Image.create(130,56,false,Image.FORMAT_RGBA8)
	img.fill(Color.LIGHT_SEA_GREEN)
	img.fill_rect(Rect2i(6,10,22,36),Color.GOLD)
	var r=editor.Rig.new()
	r.layer("Compass",img,Vector2(-65,-28))
	editor.reset_doc(r)
	editor.toggle_auto()
	editor.stage.zoom=1.3
	editor.stage.pan=Vector2(37,19)
	await settle()
	await click(editor.timeline.position+Vector2(editor.timeline.px(24),editor.timeline.HEADER+10))
	await key(KEY_R)
	var s=editor.stage
	var h=s.handles
	expect(h.visible and editor.animating,"R enables handles")
	phase="rotate"
	var pivot=screen(Vector2.ZERO)
	var initial=editor.Doc.encode(r)
	await drag(pivot+Vector2.UP*72,pivot+Vector2.RIGHT*72)
	var l=r.layers[0]
	if not l.has("tracks"):
		print("FAIL no handle track ",l.keys()," / ",editor.frame)
		quit(1)
		return
	expect(absf(l.turn-90)<0.01,"quarter turn with zoom and pan")
	expect(l.tracks[r.current].turn.size()==2,"automatic time zero and 24 keys")
	expect(editor.history.size()==1,"single undo transaction")
	await key(KEY_Z,true)
	expect(initial==editor.Doc.encode(r),"undo without extra fields")
	await key(KEY_R)
	move(pivot+Vector2.UP*72)
	send_mouse(last,true)
	move(pivot+Vector2.RIGHT*72,true)
	await settle()
	expect(editor.dragging=="handle","preview while held")
	await key(KEY_ESCAPE)
	send_mouse(last,false)
	await settle()
	expect(initial==editor.Doc.encode(r) and editor.future.size()==1,"cancel leaves redo intact")
	await key(KEY_Y,true)
	await key(KEY_R)
	phase="scale"
	await drag(pivot+Vector2.DOWN*72,pivot+Vector2.DOWN*108)
	expect(absf(r.layers[0].get("magnify",0)-1.5)<0.001,"scale about centre")
	await screenshot("handles")
	var copy=editor.Doc.decode(editor.Doc.encode(r))
	copy.sample(12)
	expect(absf(copy.layers[0].turn-45)<0.01 and absf(copy.layers[0].magnify-1.25)<0.001,"intermediate frame")
	phase="off centre pivot"
	var at=Vector2(-33,0)
	var id=r.point(at)
	r.layers[0].ids=[id]
	r.layers[0].local=[Vector2(32,28)]
	editor.fit_keys()
	editor.refresh()
	var base=screen(at)
	await drag(base+Vector2.RIGHT*72,base+Vector2.DOWN*72)
	expect(absf(r.layers[0].turn-180)<0.02,"rotate around pin")
	expect(r.warp(r.layers[0],Vector2(32,28)).distance_to(at)<0.0001,"pin stays still")
	if failures.is_empty(): print("PASS screen handles, zoom, auto keys, Escape, redo and off-centre pivot")
	quit(0 if failures.is_empty() else 1)
