extends "res://tests/integration/workflow.gd"

func at(t,row):
	var sheet=editor.timeline
	return sheet.position+Vector2(sheet.px(t),sheet.row_y(row))

func ruler(t):
	var sheet=editor.timeline
	return sheet.position+Vector2(sheet.px(t),sheet.HEADER+10)

func run():
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	phase="keys"
	var sheet=editor.timeline
	await drag(at(24,0),at(16,0))
	expect(not editor.r.keys.has(24) and editor.r.keys.has(16),"retime 24 to 16")
	await drag(at(16,0),at(0,0))
	expect(editor.r.keys.has(16) and editor.r.keys.size()==3,"reject collisions")
	await key(KEY_Z,true)
	expect(editor.r.keys.has(24) and not editor.r.keys.has(16),"undo retime")
	await key(KEY_Y,true)
	expect(editor.r.keys.has(16),"redo retime")
	await click(at(16,0))
	await key(KEY_C,true)
	await click(ruler(32))
	await key(KEY_V,true)
	expect(editor.r.keys.has(32),"paste at current frame")
	if editor.r.keys.has(32): expect(editor.r.keys[16]==editor.r.keys[32],"preserve raw pose")
	await drag(at(14,0)-Vector2(0,11),at(33,0)+Vector2(0,11))
	expect(sheet.selections.size()==2,"select two frames")
	await drag(at(16,0),at(20,0))
	expect(editor.r.keys.has(20) and editor.r.keys.has(36),"move two frames")
	await key(KEY_DELETE)
	expect(editor.r.keys.size()==2 and editor.r.points.size()==17,"delete keys, never active pin")
	await key(KEY_Z,true)
	expect(editor.r.keys.has(20) and editor.r.keys.has(36),"batch deletion undo")
	phase="lanes"
	await click(at(12,1))
	expect(editor.channel=="p","point lane")
	await key(KEY_K)
	expect(editor.r.points[editor.stage.active].tracks[editor.r.current].p.size()==2,"point key")
	await click(at(12,2))
	expect(editor.channel=="p","second point")
	await click(at(12,3))
	expect(editor.channel=="variant","variant lane")
	await key(KEY_K)
	expect(editor.r.layers[editor.stage.selected].tracks[editor.r.current].variant.size()==2,"variant key")
	await drag(at(10,0),at(14,4))
	expect(sheet.selections.size()==2,"select distinct property tracks")
	await drag(at(12,1),at(14,1))
	var times=[]
	for mark in sheet.selections: times.append(mark.t)
	expect(times==[14,14],"move across distinct tracks")
	phase="zoom"
	var anchor=sheet.time_at(sheet.px(editor.frame))
	sheet.set_zoom(2,sheet.px(editor.frame))
	expect(is_equal_approx(sheet.zoom,2.0) and absf(sheet.time_at(sheet.px(editor.frame))-anchor)<0.01,"zoom around cursor")
	await click(ruler(23))
	expect(editor.frame==23,"seek at zoom")
	var height=editor.timeline_height
	await drag(sheet.position+Vector2(420,2),sheet.position+Vector2(420,-42))
	expect(editor.timeline_height>=height+40,"resize timeline")
	if failures.is_empty(): print("PASS key selection, collision, transfer, undo, zoom and timeline resize")
	quit(0 if failures.is_empty() else 1)
