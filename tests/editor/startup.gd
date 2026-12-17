extends "res://tests/integration/workflow.gd"

func run():
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	phase="recent"
	var cache=editor.Welcome
	var file=ProjectSettings.globalize_path("user://初次启动 1.anchor.json")
	var other=ProjectSettings.globalize_path("user://初次启动 2.anchor.json")
	cache.save([])
	editor.file_action("save",file)
	editor.file_action("save",other)
	editor.file_action("save",file)
	expect(cache.recent()==[file,other],"newest first with no duplicates")
	await key(KEY_F1)
	var d=editor.get_node_or_null("QuickStart")
	if not d:
		print("FAIL help")
		quit(1)
		return
	await screenshot("help")
	var list=d.find_children("*","ItemList",true,false)[0]
	expect(list.item_count==2,"recent list")
	list.item_activated.emit(1)
	await settle()
	expect(editor.session.path==other and not editor.dialog_open,"open recent")
	editor.visibility(0)
	await key(KEY_F1)
	d=editor.get_node_or_null("QuickStart")
	list=d.find_children("*","ItemList",true,false)[0]
	list.item_activated.emit(1)
	await settle()
	expect(editor.dialog_open,"unsaved prompt when opening recent")
	for child in editor.get_children():
		if child is ConfirmationDialog and child.visible: child.get_cancel_button().pressed.emit()
	await settle()
	expect(editor.dirty and editor.session.path==other,"cancel open recent")
	expect(editor.startup_file(["--template",file]),"template load")
	expect(not editor.dirty and editor.session.path=="" and cache.recent()[0]==other,"template is a new copy")
	expect(editor.startup_file(["--open",file]),"load as file")
	expect(editor.session.path==file and cache.recent()[0]==file,"open updates recent")
	cache.save([])
	expect(cache.recent().is_empty() and FileAccess.file_exists(file),"clearing history doesn't remove files")
	if failures.is_empty(): print("PASS startup, templates, recent projects, dirty prompt and help")
	quit(0 if failures.is_empty() else 1)
