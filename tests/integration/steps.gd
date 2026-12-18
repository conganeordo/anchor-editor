extends "res://tests/integration/workflow.gd"

func run():
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	phase="asset template"
	if not editor.r.clips.has("抬左脚 · 换鞋") or editor.session.path!="":
		print("FAIL bad Steps template")
		quit(1)
		return
	await click(editor.timeline.button_center("record"))
	await choose_layer(4)
	var sheet=editor.timeline
	await click(sheet.position+Vector2(sheet.px(24),sheet.row_y(1)))
	expect(editor.channel=="p" and editor.stage.active==4,"selected ankle channel")
	var initial=editor.r.points[4].p
	await screenshot("steps")
	var before=editor.stage.geo[9].duplicate()
	var target=Vector2(-94,65)
	await drag(design(initial.x+200,initial.y+200),design(106,265))
	expect(editor.r.points[4].p.distance_to(target)<0.2,"drag follows pointer")
	expect(before==editor.stage.geo[9],"body did not move")
	await click(sheet.position+Vector2(sheet.px(0),sheet.HEADER+10))
	await click(sheet.position+Vector2(sheet.px(24),sheet.HEADER+10))
	expect(editor.r.points[4].p.distance_to(target)<0.2,"after seek")
	var decoded=editor.Doc.decode(editor.Doc.encode(editor.r))
	decoded.sample(24)
	expect(decoded.points[4].p.distance_to(target)<0.2,"after reopening")
	await key(KEY_Z,true)
	expect(editor.r.points[4].p.distance_to(initial)<0.2,"undo")
	await key(KEY_SPACE)
	await settle()
	expect(editor.playing,"preview")
	await key(KEY_SPACE)
	if failures.is_empty(): print("PASS modify Steps through selected ankle lane, replay, reload and undo")
	quit(0 if failures.is_empty() else 1)
