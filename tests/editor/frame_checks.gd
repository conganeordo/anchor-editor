extends "res://tests/editor/surfaces.gd"

func run():
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	var r=editor.Rig.new()
	r.point(Vector2.ZERO)
	r.point(Vector2(0,80))
	var l=slab(r,"flag",Vector2.ZERO,[0,1])
	editor.reset_doc(r)
	editor.select(0)
	editor.refresh()
	var checks=editor.frame_checks
	checks.scan(editor)
	expect(checks.issues.is_empty(),"rest")
	var v=editor.stage.geo[0]
	var a=l.tris[0]
	var b=l.tris[1]
	var tmp=v[a]
	v[a]=v[b]
	v[b]=tmp
	editor.stage.geo[0]=v
	checks.scan(editor)
	expect(checks.issues.size()==1 and "翻折" in checks.issues[0].text,"inversion")
	if not checks.issues.is_empty():
		checks.ignored[checks.issues[0].key]=true
		expect(checks.visible_rows().is_empty(),"ignore")
		editor.frame=1
		checks.scan(editor)
		expect(checks.visible_rows().size()==1,"ignore scoped to frame")
	l.visible=false
	checks.scan(editor)
	expect(checks.issues.is_empty(),"hidden layer")
	if failures.is_empty():print("PASS current frame inversion")
	quit(int(not failures.is_empty()))
