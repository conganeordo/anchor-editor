extends "res://tests/integration/workflow.gd"
const Rig=preload("res://addons/anchor/rigging/rig.gd")
const Batch=preload("res://editor/export/batch.gd")
const Sheet=preload("res://addons/anchor/playback/sheet_loader.gd")
const Tracks=preload("res://editor/animation/tracks.gd")

func chains(img):
	var r=Rig.new()
	r.layer("leg",img,Vector2.ZERO)
	r.ensure_rest()
	editor.reset_doc(r)
	editor.select(0)
	expect(editor.Chains.bind_path(editor,[Vector2.ZERO,Vector2(8,0),Vector2(8,8)],3,-60,100),"polyline")
	expect(r.points[1].p==Vector2(8,0),"equal arc length")
	for i in range(1,8):
		expect(editor.Chains.clone(editor,0,i%2==1,Vector2(12*i,0),str(i)),"eight legs")
	expect(r.layers.size()==8 and r.points.size()==24,"eight independent chains")
	expect(r.points[4].hinge==[3,5,-100,60],"mirrored limits")
	expect(editor.Doc.decode(editor.Doc.encode(r))!=null,"rig round trip")
	editor.back(editor.history,editor.future)
	expect(r.layers.size()==7 and r.points.size()==21,"one undo")
	r=Rig.new()
	for i in 4:
		r.point(Vector2(i*8,0))
		if i:
			r.points[i].parent=i-1
			r.layer("part"+str(i),img,Vector2((i-1)*8,0),[i-1,i])
	r.points[1].hinge=[0,2,-70,90]
	r.points[2].rail=r.points[2].p
	r.points[2].axis=30
	r.keys[0]=r.pose()
	editor.reset_doc(r)
	expect(editor.Chains.clone(editor,0,true,Vector2(50,0),"R"),"robot arm")
	expect(r.layers[4].ids==[5,6] and r.points[6].axis==150 and r.keys[0].p[7]==Vector2(76,0),"shared joints, rail and keys")
	expect(editor.Doc.decode(editor.Doc.encode(r))!=null,"arm round trip")

func run():
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	var img=Image.create(16,16,false,Image.FORMAT_RGBA8)
	img.fill(Color.RED)
	chains(img)
	var r=Rig.new()
	r.point(Vector2.ZERO)
	r.point(Vector2(0,6))
	r.points[0].title="hand"
	r.points[1].title="sign"
	r.points[1].parent=0
	r.points[0].block=true
	r.layer("arm",img,Vector2(-8,-8),[0])
	img.fill(Color.BLUE)
	r.layer("body",img,Vector2(-8,-8))
	var clip=r.clips[r.current]
	clip.length=6
	clip.events=[{"t":1,"name":"open"}]
	clip.render=editor.RenderSettings.DEFAULTS.duplicate()
	clip.render.merge({"width":32,"height":32,"view_height":32.0,"x":2.0,"start":1},true)
	r.ensure_rest()
	var first=r.current
	r.duplicate_clip("walk")
	editor.reset_doc(r)
	editor.animating=true
	editor.select(0)
	editor.seek(2)
	editor.channel="order"
	editor.move_layer(1)
	expect(r.draw_order(1.99)==[0,1] and r.draw_order(2)==[1,0],"step key")
	expect(not clip.has("order"),"independent clips")
	var lane=Tracks.lane("order")
	expect(Tracks.times(r,lane)==[2],"timeline")
	editor.duplicate_layer()
	expect(r.draw_order()==[2,0,1],"copy remaps keys")
	editor.remove_layer()
	expect(r.draw_order()==[1,0],"delete remaps keys")
	editor.back(editor.history,editor.future)
	editor.back(editor.history,editor.future)
	var dir=ProjectSettings.globalize_path("res://.local")
	var source=dir.path_join("delivery.anchor.json")
	var file=FileAccess.open(source,FileAccess.WRITE)
	file.store_string(editor.Doc.encode(r))
	file.close()
	var raw=preload("res://addons/anchor/playback/anchor_player.gd").new()
	raw.playing=false
	editor.add_child(raw)
	expect(raw.load_file(source),"load")
	expect(raw.marker("hand","sign",Vector2(2,0)).origin.is_equal_approx(Vector2(0,2)),"hand orientation")
	expect(raw.set_target("hand",Vector2(10,0),0.5),"weight")
	expect(raw.marker("sign").origin==Vector2(5,6),"follow")
	raw.release_target("hand")
	expect(raw.marker("sign").origin==Vector2(0,6),"release")
	raw.set_target("sign",Vector2(3,4))
	expect(raw.marker("hand").origin==Vector2.ZERO,"block")
	raw.view.rig.points[0].locked=true
	expect(not raw.set_target("hand",Vector2.ONE),"lock")
	expect(raw.set_texture("arm",ImageTexture.create_from_image(img)) and raw.set_texture("arm",null),"texture override")
	expect(not raw.set_texture("missing",null) and "missing" in raw.last_error,"missing layer")
	raw.queue_free()
	var opt={"titles":[first,"walk"],"motion":true,"png":true,"sheet":true,"pad":1,"limit":68,"loop":false,"markers":true}
	var report=Batch.check(r,opt)
	expect(report.errors.is_empty() and not report.notes.is_empty(),"static layer allowed")
	opt.titles.append(first)
	expect(not Batch.check(r,opt).errors.is_empty(),"name collision")
	opt.titles.pop_back()
	opt.limit=68
	var dialog=preload("res://editor/export/batch_dialog.gd").new()
	dialog.show_for(editor)
	await settle()
	dialog.clips[first].button_pressed=false
	dialog.review()
	expect(dialog.config.titles==["walk"],"batch subset review")
	editor.close_dialog(dialog)
	var subset=opt.duplicate(true)
	subset.titles=["walk"]
	subset.sheet=false
	subset.png=false
	subset.markers=false
	var single=Batch.new(r,subset)
	expect(await single.run(editor,dir),"motion subset")
	expect(not DirAccess.dir_exists_absolute(single.folder.path_join(first)),"only selected clips")
	var batch=Batch.new(r,opt)
	var ok=await batch.run(editor,dir)
	expect(single.folder!=batch.folder,"no overwrite")
	expect(ok and batch.completed==10,"all clips "+batch.problem)
	if ok:
		for title in opt.titles:
			var folder=batch.folder.path_join(title)
			var sheet=Sheet.load_sheet(folder.path_join("sheet.json"))
			expect(sheet.frames.get_frame_count(title)==5 and sheet.info.pages.size()==2,"paging")
			expect(sheet.origin==Vector2(14,16) and sheet.info.events[0].t==0 and not sheet.frames.get_animation_loop(title),"origin timing loop")
			var baked=preload("res://addons/anchor/playback/motion_player.gd").new()
			baked.playing=false
			editor.add_child(baked)
			expect(baked.load_file(folder.path_join("clip.motion.json")),"baked")
			if title=="walk":
				var out=FileAccess.open(dir.path_join("delivery.sheet.json"),FileAccess.WRITE)
				out.store_string(JSON.stringify(sheet.info))
				out.close()
			for i in 5:
				baked.seek(i)
				expect(baked.marker("sign").origin==Sheet.marker(sheet,i,"sign").origin,"marker alignment")
				var png=Image.load_from_file(folder.path_join("%04d.png"%i))
				var tile=sheet.frames.get_frame_texture(title,i).get_image()
				expect(png.get_data()==tile.get_data(),"atlas pixel alignment")
				expect(png.get_pixel(14,16)==(Color.RED if title=="walk" and i>=1 else Color.BLUE),"visible order")
			baked.queue_free()
	editor.animating=false
	editor.channel="pose"
	editor.seek(0)
	editor.select(0)
	editor.move_layer(1)
	expect(r.layers[1].title=="arm" and r.draw_order(2)==[0,1],"default order keeps animated identity")
	editor.back(editor.history,editor.future)
	expect(r.layers[0].title=="arm" and r.draw_order(2)==[1,0],"undo default order")
	var keys=Tracks.gather(r,[{"lane":lane,"t":2}])
	expect(Tracks.move(r,keys,1)=="" and r.draw_order(2)==[0,1] and r.draw_order(3)==[1,0],"move step key")
	print("Delivery folder ",batch.folder)
	if failures.is_empty(): print("PASS chains, controls, order, batch, markers and atlas")
	quit(int(not failures.is_empty()))
