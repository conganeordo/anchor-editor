extends "res://tests/integration/workflow.gd"

func select_command(index,values):
	await click(editor.timeline.button_center("plus" if index<2 else "clip"))
	var menu=editor.get_node_or_null("ClipMenu")
	if not menu:
		expect(false,"open menu")
		return
	menu.id_pressed.emit(editor.r.clips.size()+index)
	menu.hide()
	await settle()
	for d in editor.get_children():
		if not d is ConfirmationDialog or not d.visible: continue
		var boxes=d.find_children("*","LineEdit",true,false)
		if boxes.size()!=values.size():
			expect(false,"unexpected input count "+str(boxes.size()))
			return
		for i in values.size(): boxes[i].text=values[i]
		d.get_ok_button().pressed.emit()
		await settle()
		return
	expect(false,"no confirmation dialog")

func run():
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	var r=editor.r
	var source=r.current
	var clip=r.clips[source]
	clip.events=[{"t":3,"name":"step"},{"t":48,"name":"finish"}]
	clip.render=editor.RenderSettings.get_for(r)
	clip.render.start=6
	clip.render.until=36
	var arr=r.Motion.track(r.points[4],source,"p",true)
	r.Motion.put(arr,1,r.points[4].p,"linear")
	r.Motion.put(arr,2,r.points[4].p+Vector2(4,0),"step")
	var item=r.Motion.track(r.layers[1],source,"opacity",true)
	r.layers[1].base_opacity=1.0
	r.Motion.put(item,3,0.5,"linear")
	r.Motion.put(item,24,0.3,"step")
	var before=clip.duplicate(true)
	editor.seek(24)
	phase="copy"
	await select_command(1,["walk"])
	if r.current!="walk":
		print("FAIL could not copy clip")
		quit(1)
		return
	expect(r.layers[1].tracks.walk.opacity==item,"copied property track")
	expect(r.clips.walk.events==clip.events,"copied events")
	phase="rename"
	await select_command(2,["动作 2"])
	expect(r.current=="动作 2" and not r.clips.has("walk"),"renamed")
	expect(not r.points[4].tracks.has("walk") and r.points[4].tracks.has(r.current),"renamed pin tracks")
	var revisions=editor.history.size()
	await select_command(2,[source])
	expect(editor.history.size()==revisions and r.current=="动作 2","duplicate title does nothing")
	phase="retime"
	editor.seek(12)
	var p=r.pose()
	var original=editor.Doc.encode(r)
	editor.retime(8,24,true)
	expect(editor.Doc.encode(r)==original and editor.history.size()==revisions,"collision atomic")
	await select_command(3,["96","30"])
	expect(editor.LAST==96 and r.fps==30 and editor.frame==24,"time scaled")
	expect(r.pose()==p,"pose at same relative time")
	expect(r.keys.has(48) and r.keys.has(96),"scaled pose keys")
	expect(r.clips[r.current].render.start==12 and r.clips[r.current].render.until==72,"export range")
	expect(r.clips[r.current].events[0].t==6,"events")
	expect(r.points[4].tracks[r.current].p[1].t==4,"pin key")
	expect(r.layers[1].tracks[r.current].opacity[1].t==48,"opacity key")
	expect(r.clips[source].keys==before.keys and r.clips[source].events==before.events,"other clip untouched")
	await key(KEY_Z,true)
	expect(editor.Doc.encode(r)==original,"exact undo")
	await key(KEY_Y,true)
	expect(editor.LAST==96,"redo retime")
	phase="empty"
	await select_command(0,["静止"])
	expect(r.keys.is_empty() and r.clips[r.current].events.is_empty(),"empty keys and events")
	expect(r.pose()==r.clips[r.current].rest,"base pose restored")
	expect(not r.layers[1].tracks.has(r.current) and r.layers[1].opacity==1.0,"opacity independent")
	phase="delete"
	editor.switch_clip("动作 2")
	await select_command(4,[])
	expect(r.current=="静止" and not r.clips.has("动作 2"),"delete clip")
	expect(not r.points[4].tracks.has("动作 2") and not r.layers[1].tracks.has("动作 2"),"no dangling track")
	expect(editor.Doc.decode(editor.Doc.encode(r))!=null,"save after removal")
	await key(KEY_Z,true)
	expect(r.current=="动作 2" and r.duration==96 and r.clips.size()==3,"undo removal")
	expect(editor.Doc.decode(editor.Doc.encode(r))!=null,"save after undo")
	phase="derive pose and texture"
	var original_rig=editor.Doc.decode(editor.Doc.encode(r))
	original_rig.current=source
	original_rig.sample(12)
	original_rig.layers[4].variant=1
	var captured=original_rig.pose()
	var opacity=original_rig.layers[1].opacity
	expect(editor.Clips.derive(original_rig,"freeze"),"derive arbitrary pose")
	original_rig.sample(0)
	expect(original_rig.pose()==captured and is_equal_approx(original_rig.layers[1].opacity,opacity),"pose, texture and opacity inherited")
	original_rig.current=source
	original_rig.keys[original_rig.duration].p[0]+=Vector2(13,0)
	expect(not editor.Clips.differences(original_rig).is_empty(),"pose seam")
	editor.Clips.close_loop(original_rig)
	expect(editor.Clips.differences(original_rig).is_empty(),"full pose and tracks synchronized")
	phase="derive and loop"
	var chest=editor.Doc.decode(FileAccess.get_file_as_string("res://examples/gallery/chest.anchor.json"))
	editor.reset_doc(chest)
	editor.seek(9)
	var angle=chest.layers[1].turn
	await select_command(5,["hold"])
	expect(chest.current=="hold" and is_equal_approx(chest.layers[1].turn,angle),"derive rotation")
	chest.Motion.put(chest.layers[1].tracks.hold.turn,0,-11.0,"linear")
	editor.switch_clip("open",9)
	expect(is_equal_approx(chest.layers[1].turn,angle),"source unaffected")
	expect(not editor.Clips.differences(chest).is_empty(),"lid mismatch detected")
	editor.manage_clip(6)
	await settle()
	for popup in editor.get_children():
		if popup is ConfirmationDialog and popup.visible and popup.title.begins_with("循环检查"):
			popup.find_children("*","ItemList",true,false)[0].item_activated.emit(0)
	await settle()
	expect(editor.stage.selected==1 and not editor.dialog_open,"locate mismatched layer")
	await select_command(6,[])
	expect(editor.Clips.differences(chest).is_empty(),"synchronize ends")
	await key(KEY_Z,true)
	expect(not editor.Clips.differences(chest).is_empty(),"undo loop edit")
	var snapshot=editor.Doc.encode(chest)
	editor.manage_clip(7)
	await settle()
	var preview=editor.get_node("TransitionPreview")
	var buttons=preview.find_children("*","Button",true,false)
	var actor=preview.find_child("PreviewPlayer",true,false)
	for label in ["播放 B","播放 A","播放 B"]:
		for b in buttons:
			if b.text==label: b.pressed.emit()
		await settle()
	expect(actor.view.rig.current=="close","switch preview")
	preview.confirmed.emit()
	await settle()
	expect(editor.Doc.encode(chest)==snapshot,"preview isolated")
	phase="simplify"
	editor.reset_doc(editor.Demo.make())
	var current=editor.r
	current.keys.clear()
	for t in 11:
		var pose=current.pose()
		pose.p[4].x+=t
		pose.curve="step" if t==7 else "linear"
		current.keys[t]=pose
	current.clips[current.current].events=[{"t":4,"name":"keep"}]
	var track=current.Motion.track(current.layers[4],current.current,"turn",true)
	for t in 11: current.Motion.put(track,t,t*2,"linear")
	await select_command(8,["0.1","0.1"])
	expect(current.keys.keys()==[0,4,7,8,10],"preserve event and both ends of step")
	expect(current.layers[4].tracks[current.current].turn.size()==3,"linear property reduced")
	await key(KEY_Z,true)
	expect(current.keys.size()==11 and current.layers[4].tracks[current.current].turn.size()==11,"undo simplification")
	if failures.is_empty(): print("PASS clip menu, track isolation, retime, name conflicts, delete and undo")
	quit(0 if failures.is_empty() else 1)
