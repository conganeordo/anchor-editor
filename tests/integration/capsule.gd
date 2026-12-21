extends "res://tests/integration/ui_driver.gd"

const Demo=preload("res://examples/demo.gd")
const Player=preload("res://addons/anchor/playback/anchor_player.gd")

func parts():
	var source=Demo.make()
	var paths=[]
	for item in [[10,"01 Capsule"],[4,"02 Left"],[8,"03 Right"]]:
		var path=output.path_join(item[1]+".png")
		var file=FileAccess.open(path,FileAccess.WRITE)
		file.store_buffer(Marshalls.base64_to_raw(source.layers[item[0]].assets[0].png))
		file.close()
		paths.append(path)
	return paths

func sheet_fixture(paths):
	var sheet=Image.create(440,480,false,Image.FORMAT_RGBA8)
	var offsets=[Vector2i.ZERO,Vector2i(48,380),Vector2i(230,380)]
	for i in paths.size():
		var part=Image.load_from_file(paths[i])
		part.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(part,Rect2i(Vector2i.ZERO,part.get_size()),offsets[i])
	var path=output.path_join("Sheet.png")
	expect(sheet.save_png(path)==OK,"prepare sheet")
	return path

func run():
	output=output.path_join("capsule")
	start_trace("baseline")
	var paths=parts()
	var sheet=sheet_fixture(paths)
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	var started=Time.get_ticks_msec()
	phase="blank"
	await click(editor.chrome.buttons.new.box.get_center())
	await key(KEY_A)
	expect("导入图片" in editor.message,"empty tool suggests import")
	await click(design(200,200))
	expect("导入图片" in editor.message,"empty click suggests import")
	await screenshot("blank")
	expect(editor.r.points.is_empty(),"no orphan pin")
	phase="sheet"
	await button("导入图片")
	expect(await pick_path(sheet,[sheet]),"import sheet")
	expect(editor.r.layers.size()==1,"single source layer")
	await screenshot("sheet")
	record_step("workaround",{"reason":"separate PNGs required for independent controls"})
	await key(KEY_Z,true)
	expect(editor.r.layers.is_empty(),"undo sheet import")
	phase="import"
	await click(editor.chrome.buttons["import"].box.get_center())
	expect(await pick_path(paths[0],paths),"import three PNGs")
	if editor.r.layers.size()!=3:
		expect(false,"three pieces")
	else:
		await bind_parts()
	if failures.is_empty():await animate()
	if failures.is_empty():await deliver()
	record_step("total",{},started,"ok" if failures.is_empty() else "failed")
	print("Capsule workflow ",Time.get_ticks_msec()-started," ms, ",failures)
	quit(0 if failures.is_empty() else 1)

func bind_parts():
	await screenshot("import")
	if not failures.is_empty():return
	await drag(design(200,200),design(284,332))
	await drag(design(200,200),design(116,332))
	await drag(design(200,200),design(200,166))
	phase="bind"
	await layer_named("01 Capsule")
	await key(KEY_A)
	await click(design(200,215))
	expect(editor.r.points.size()==1,"add pin")
	await key(KEY_Z,true)
	expect(editor.r.points.is_empty(),"undo misplaced pin")
	await click(design(200,195))
	await layer_named("02 Left")
	await click(design(116,322))
	await layer_named("03 Right")
	await click(design(284,322))
	await key(KEY_V)
	await screenshot("bound")
	expect(editor.r.points.size()==3,"three controls")

func name_clip(title):
	await click(editor.timeline.button_center("clip"))
	var menu=editor.get_node_or_null("ClipMenu")
	if not menu:return false
	var command="重命名当前片段" if title=="idle" else "新建空白片段"
	for i in menu.item_count+1:
		var index=menu.get_focused_item()
		if index>=0 and menu.get_item_text(index)==command:
			await key(KEY_ENTER)
			await settle()
			break
		await key(KEY_DOWN)
	for dialog in editor.get_children():
		if dialog is ConfirmationDialog and dialog.visible:
			var fields=dialog.find_children("*","LineEdit",true,false)
			if fields.is_empty() or not await type_into(fields[0],title):return false
			await window_click(dialog,dialog.get_ok_button().get_global_rect().get_center())
			return editor.r.current==title
	return false

func animate():
	for title in ["idle","walk","run","jump"]:
		phase=title
		expect(await name_clip(title),"create "+title)
		if not failures.is_empty():return
		await click_frame(0)
		await key(KEY_K)
		await click_frame(48)
		await key(KEY_K)
		var poses={24:[-6,0,0]}
		match title:
			"walk": poses={12:[-7,-18,0],24:[0,0,0],36:[-7,0,-18]}
			"run": poses={6:[-13,-29,0],12:[0,0,0],18:[-13,0,-29],24:[0,0,0],30:[-13,-29,0],36:[0,0,0],42:[-13,0,-29]}
			"jump": poses={8:[12,0,0],24:[-43,-51,-48],40:[12,0,0]}
		for frame in poses:
			await click_frame(frame)
			for i in 3:
				var start=editor.r.points[i].p
				var target=Vector2([0,-84,84][i],[-5,122,122][i]+poses[frame][i])
				if start.distance_to(target)>0.1:
					await drag(design(start.x+200,start.y+200),design(target.x+200,target.y+200))
				expect(editor.r.points[i].p.distance_to(target)<0.5,"pose "+str(frame)+" control "+str(i))
				if not failures.is_empty():return
			await key(KEY_K)
			expect(editor.r.keys.has(frame),"record "+str(frame))
			await screenshot(title+str(frame))
		await key(KEY_SPACE)
		expect(editor.playing,"preview")
		await settle()
		await key(KEY_SPACE)
		expect(not editor.playing,"pause")

func deliver():
	phase="save"
	var target=output.path_join("capsule.anchor.json")
	await key(KEY_S,true)
	expect(await pick_path(target) and not editor.dirty,"save character")
	if not failures.is_empty():return
	phase="export"
	expect(await choose_format("motion"),"motion format")
	await click(editor.chrome.buttons.export.box.get_center())
	var old=DirAccess.get_directories_at(output)
	expect(await pick_path(output),"export destination")
	expect(await wait_until(func():return not editor.exporting,"motion export",60000),"finish bake")
	var found=false
	for name in DirAccess.get_directories_at(output):
		if not name in old and FileAccess.file_exists(output.path_join(name).path_join("clip.motion.json")):found=true
	expect(found,"fresh baked file")
	phase="runtime"
	editor.hide()
	var player=Player.new()
	player.position=Vector2(root.size)*0.5
	player.playing=false
	root.add_child(player)
	expect(player.load_file(target),"Godot load")
	if not failures.is_empty():return
	for title in ["idle","walk","run","jump","idle"]:
		expect(player.play_clip(title,0.15),"switch "+title)
		player.pause()
		player.advance(0.075)
		expect(not player.transition.is_empty(),"blending")
		player.advance(0.1)
		expect(player.transition.is_empty() and player.view.rig.current==title,"arrived "+title)
		player.seek({"idle":24,"walk":12,"run":6,"jump":24}[title])
		if not visual:continue
		await RenderingServer.frame_post_draw
		save_evidence("player-"+title,Rect2i(Vector2i(player.position)-Vector2i(218,252),Vector2i(436,460)))
	player.queue_free()
