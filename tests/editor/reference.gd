extends "res://tests/integration/workflow.gd"

func frame_hash():
	var config=editor.RenderSettings.DEFAULTS.duplicate()
	config.width=256
	config.height=256
	config.until=1
	var job=preload("res://editor/export/render_job.gd").new(editor.r,"png",config)
	expect(await job.run(editor,output),"export frame")
	return FileAccess.get_sha256(job.folder.path_join("0000.png"))

func run():
	DirAccess.make_dir_recursive_absolute(output)
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	var ref=editor.reference
	var file=output.path_join("reference.anchor.json")
	var image=Image.create(80,64,false,Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(4,10,72,16),Color.GOLD)
	image.fill_rect(Rect2i(4,27,72,32),Color.BROWN)
	image.fill_rect(Rect2i(2,24,6,6),Color.BLACK)
	var path=output.path_join("box.png")
	image.save_png(path)
	var original=editor.Doc.encode(editor.r)
	var id=editor.stage.nearest(editor.r.points[0].p)
	expect(ref.load_picture(path),"load reference")
	ref.state.merge({"x":12.0,"y":7.0,"scale":2.0,"edges":true,"locked":true,"baseline":61.0},true)
	ref.apply()
	await key(KEY_F3)
	expect(editor.dialog_open,"reference controls")
	var d=editor.find_children("*","AcceptDialog",false,false).back()
	expect(not d.find_children("*","SpinBox",true,false)[0].editable,"lock alignment")
	d.confirmed.emit()
	await settle()
	expect(editor.Doc.encode(editor.r)==original,"no document changes")
	expect(id==editor.stage.nearest(editor.r.points[0].p),"picking unaffected")
	var first=await frame_hash() if visual else ""
	await key(KEY_F2)
	expect(not ref.visible,"hide overlay")
	if visual: expect(first!="" and first==await frame_hash(),"identical export")
	await key(KEY_F2)
	editor.file_action("save",file)
	var saved=ref.state.duplicate()
	editor.reset_doc(editor.Demo.make())
	expect(not ref.visible,"isolated from other projects")
	editor.file_action("open",file)
	expect(ref.state==saved and ref.picture.texture!=null,"restore alignment")
	if failures.is_empty(): print("PASS reference")
	quit(int(not failures.is_empty()))
