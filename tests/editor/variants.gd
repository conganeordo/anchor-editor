extends "res://tests/integration/workflow.gd"
const Rig=preload("res://addons/anchor/rigging/rig.gd")
const ArtData=preload("res://addons/anchor/core/artwork.gd")

func run():
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	var r=Rig.new()
	var img=Image.create(96,96,false,Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	img.fill_rect(Rect2i(70,20,12,25),Color.RED)
	var l=r.layer("鞋",img,Vector2(-48,-48))
	expect(ArtData.hit(l,Vector2(71,34)),"alpha inside")
	expect(not ArtData.hit(l,Vector2(2,5)),"transparent padding")
	l.size*=2
	expect(ArtData.hit(l,Vector2(142,68)),"alpha follows layer scaling")
	img.fill(Color.BLUE)
	l.assets.append(r.asset(img))
	img.fill(Color.GREEN)
	l.assets.append(r.asset(img))
	l.skins={"x":0,"y":2}
	r.ensure_rest()
	r.keys[0]=r.pose()
	l.variant=1
	r.keys[12]=r.pose()
	var first=r.current
	var track=r.Motion.track(l,first,"variant",true)
	r.Motion.put(track,0,0,"step")
	r.Motion.put(track,4,2,"step")
	r.duplicate_clip("另一个")
	l.tracks["另一个"].variant[0].value=1
	r.sample(0)
	editor.reset_doc(r)
	await settle()
	var initial=editor.Doc.encode(r)
	phase="library"
	await button("贴图库  ·  选择 / 替换 / 整理")
	var d=editor.get_node_or_null("VariantLibrary")
	if not d:
		print("FAIL no library")
		quit(1)
		return
	expect(d.slot==1 and d.list.item_count==3,"initial selection")
	d.label.text="蓝鞋"
	d.label.text_submitted.emit("蓝鞋")
	await settle()
	expect(l.asset_names[1]=="蓝鞋","rename")
	var order=l.assets.map(func(a):return a.png)
	d.up.pressed.emit()
	await settle()
	expect(l.variant==0 and l.asset_names[0]=="蓝鞋","reorder selection")
	expect(l.skins=={"x":1,"y":2},"skin indices")
	expect(l.tracks[first].variant[0].value==1,"inactive track")
	expect(l.tracks["另一个"].variant[0].value==0,"active track")
	expect(r.keys[0].v[0]==1 and r.keys[12].v[0]==0,"full poses")
	expect(r.clips[first].rest.v[0]==1,"rest pose")
	await screenshot("library")
	d.remove.pressed.emit()
	await settle()
	var confirm=null
	for child in d.get_children():
		if child is ConfirmationDialog: confirm=child
	if not confirm:
		print("FAIL missing delete confirmation")
		quit(1)
		return
	confirm.get_ok_button().pressed.emit()
	await settle()
	expect(l.assets.size()==2 and l.assets[0].png==order[0],"remove with fallback")
	expect(l.skins=={"x":0,"y":1},"skin after delete")
	expect(editor.Doc.decode(editor.Doc.encode(r))!=null,"references valid after deletion")
	d.get_ok_button().pressed.emit()
	await settle()
	await key(KEY_Z,true)
	expect(r.layers[0].assets[0].png==order[1],"undo delete")
	await key(KEY_Z,true)
	await key(KEY_Z,true)
	expect(initial==editor.Doc.encode(r),"exact undo of rename and reorder")
	phase="replace"
	await button("贴图库  ·  选择 / 替换 / 整理")
	d=editor.get_node_or_null("VariantLibrary")
	if not d:
		print("FAIL reopen library")
		quit(1)
		return
	d.replace_file()
	await settle()
	var file=file_dialog()
	if not file:
		print("FAIL replace file dialog")
		quit(1)
		return
	var path=ProjectSettings.globalize_path("user://鞋子 · 原位.png")
	img.fill(Color.ORANGE)
	img.save_png(path)
	var prior=r.clips.duplicate(true)
	file.file_selected.emit(path)
	await settle()
	expect(r.layers[0].assets[1].png==r.asset(img).png,"new pixels")
	expect(r.layers[0].assets.size()==3 and prior==r.clips,"poses and events unchanged")
	expect(editor.Doc.decode(editor.Doc.encode(r))!=null,"save after replace")
	await key(KEY_Z,true)
	expect(initial==editor.Doc.encode(r),"undo replacement")
	editor.seek(16)
	await settle()
	await button("贴图库  ·  选择 / 替换 / 整理")
	d=editor.get_node_or_null("VariantLibrary")
	d.list.item_activated.emit(0)
	await settle()
	expect(r.layers[0].tracks["另一个"].variant.back().t==16,"library writes current key")
	expect(r.layers[0].variant==0,"library selected texture")
	if failures.is_empty(): print("PASS texture library, alpha masks, remapping, inactive clips and undo")
	quit(0 if failures.is_empty() else 1)
