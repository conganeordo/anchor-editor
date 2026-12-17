extends SceneTree

func _initialize():
	call_deferred("check")

func fail(message):
	print("FAIL portable ",message)
	quit(1)

func check():
	var editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	await process_frame
	if editor.r.layers.size()!=5 or editor.dirty or editor.session.path!="":
		fail("template load")
		return
	editor.seek(24)
	if editor.r.layers[4].variant!=1 or editor.r.points[4].p.distance_to(Vector2(-98,166))>0.5:
		fail("wrong motion")
		return
	var file="user://smoke-test.anchor.json"
	editor.file_action("save",file)
	var project=editor.Doc.decode(FileAccess.get_file_as_string(file))
	if not project or project.layers.size()!=5 or project.cursor!=24:
		fail("save and reopen")
		return
	var motion=load("res://addons/anchor/playback/motion_player.gd").new()
	root.add_child(motion)
	if not motion.load_file("res://samples/lamp.motion.json"):
		fail("cannot load motion")
		return
	motion.pause()
	motion.seek(24)
	for i in project.layers.size():
		if motion.data.frames[24][i].xy!=project.geometry(project.layers[i]):
			fail("different mesh")
			return
	print("PASS portable template, save, reopen and motion")
	quit()
