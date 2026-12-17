extends "res://tests/integration/workflow.gd"
const Store=preload("res://editor/project/project_session.gd")

func dialog():
	for node in editor.get_children():
		if node is ConfirmationDialog and not node is FileDialog and node.visible: return node
	return null

func run():
	if not ProjectSettings.globalize_path("user://").replace("\\","/").to_lower().contains("/.local/"):
		print("FAIL test requires isolated APPDATA")
		quit(1)
		return
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	var file=ProjectSettings.globalize_path("user://save ＆ 恢复.anchor.json")
	var file_copy=file.get_basename()+"-2.json"
	phase="history"
	editor.file_action("save",file)
	var first_hash=FileAccess.get_sha256(file)
	var p=editor.stage.position+editor.stage.center()+editor.r.points[4].p*editor.stage.zoom
	for n in 4: await click(p)
	expect(not editor.dirty and editor.history.is_empty(),"selection must not clear saved status")
	await drag(p,p-Vector2(65,59))
	expect(editor.history.size()==1 and editor.dirty,"one undo snapshot per drag")
	await key(KEY_S,true)
	expect(file_dialog()==null and not editor.dirty,"Ctrl S overwrites current document only")
	var next_hash=FileAccess.get_sha256(file)
	expect(next_hash!=first_hash,"new content written")
	await key(KEY_Z,true)
	expect(editor.dirty,"undo past last save is dirty")
	await key(KEY_Y,true)
	expect(not editor.dirty,"redo to savepoint is clean")
	await key(KEY_Z,true)
	editor.set_mode(1)
	expect(editor.dirty and editor.future.is_empty(),"branching must not reuse revision numbers")
	phase="unsaved dialog"
	await key(KEY_N,true)
	var d=dialog()
	expect(d!=null,"new must prompt")
	if not d:
		await finish()
		return
	d.get_cancel_button().pressed.emit()
	await settle()
	expect(not editor.r.layers.is_empty() and editor.dirty and not editor.dialog_open,"cancel keeps work")
	await key(KEY_N,true)
	d=dialog()
	if not d:
		expect(false,"no second unsaved prompt")
		await finish()
		return
	d.get_ok_button().pressed.emit()
	await settle()
	expect(editor.r.layers.is_empty() and editor.history.is_empty(),"save and continue, new scope")
	editor.request_open(file)
	await settle()
	expect(editor.r.mode==1 and not editor.dirty,"reloaded actual updated file")
	editor.visibility(0)
	await key(KEY_S,true) # Later emulate a change on disk.
	expect(not editor.dirty,"save via shortcut")
	var external=FileAccess.open(file,FileAccess.WRITE)
	external.store_string("externally replaced")
	external.close()
	editor.visibility(1)
	await key(KEY_S,true)
	expect(editor.dirty and FileAccess.get_file_as_string(file)=="externally replaced","no silent external overwrite")
	editor.save_project(true)
	await settle()
	var picker=file_dialog()
	expect(picker!=null,"save as dialog")
	if picker:
		picker.file_selected.emit(file_copy)
	await settle()
	expect(not editor.dirty and editor.session.path==file_copy,"save as selects new path")
	editor.request_open(file)
	expect(editor.session.path==file_copy and not editor.dirty,"bad input preserves active document")
	phase="recovery"
	for n in 14:
		editor.layer_value("title","recovery-"+str(n),0)
		editor.autosave()
		expect(not editor.session.pending,"autosave write")
	var entries=Store.recovery_entries().filter(func(item): return item.file!="user://recovery.json")
	expect(entries.size()==Store.SLOTS,"bounded snapshot count")
	var names=[]
	for entry in entries:
		var r=Store.read_recovery(entry.file)
		expect(r!=null,"recoverable payload")
		if r: names.append(r.layers[0].title)
	expect(names.size()==12 and names.front()=="recovery-13" and names.back()=="recovery-2","recovery ring ordering")
	if names.size()==12: print("Recovery ",names.front()," to ",names.back())
	editor.recover()
	expect(editor.session.path=="" and editor.dirty and editor.history.is_empty(),"recovery opens as unsaved")
	await key(KEY_N,true)
	d=dialog()
	if d: d.get_ok_button().pressed.emit()
	await settle()
	picker=file_dialog()
	expect(picker!=null,"save recovered copy requires destination")
	if picker:
		picker.get_cancel_button().pressed.emit()
		await settle()
		expect(not editor.dialog_open and not editor.r.layers.is_empty(),"cancelled save as cancels navigation")
		editor.file_action("save",file_copy)
		await settle()
		expect(not editor.r.layers.is_empty(),"cancelled action not replayed on later save")
	if failures.is_empty(): print("PASS project savepoints, cancellation, conflict and recovery")
	quit(0 if failures.is_empty() else 1)
