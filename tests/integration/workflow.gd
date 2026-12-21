extends "res://tests/integration/ui_driver.gd"

const Art=preload("res://examples/lamp/art.gd")
var paths=[]
var motion_name="lamp.motion.json"

func run():
	start_trace("replay" if visual else "headless")
	paths=Art.create(output.path_join("灯具 parts"))
	if paths.size()!=5:
		print("FAIL fixture generation")
		quit(1)
		return
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	phase="create"
	print("Canvas ",editor.size," zoom ",editor.stage.zoom)
	await click(editor.chrome.buttons.new.box.get_center())
	expect(editor.r.layers.is_empty(),"new blank document")
	await click(editor.chrome.buttons["import"].box.get_center())
	expect(await pick_path(paths[0],paths),"import PNGs")
	expect(editor.r.layers.size()==5,"five-layer import")
	if not failures.is_empty():
		await finish()
		return
	phase="bind"
	await layer_named("02 · Lower")
	await button("刚性")
	await key(KEY_A)
	expect(editor.tool==1,"A activates binding")
	await click(design(160,321))
	await click(design(75,172))
	await layer_named("03 · Upper")
	await button("刚性")
	await click(design(75,172))
	await click(design(238,85))
	await choose_layer(3)
	await click(design(160,321))
	await click(design(160,321),MOUSE_BUTTON_RIGHT)
	await choose_layer(4)
	await click(design(238,85))
	expect(editor.r.points.size()==3,"two shared rigid segments, base and shade")
	await screenshot("binding")
	if not failures.is_empty():
		await finish()
		return
	expect(editor.r.points[0].get("locked",false),"root locked")
	expect(editor.r.layers[1].ids==[0,1] and editor.r.layers[2].ids==[1,2],"correct ordered connections")
	expect(not editor.r.layers[1].soft and not editor.r.layers[2].soft,"rigidity")
	phase="pose"
	await choose_layer(0)
	await click(design(160,321))
	await click(design(60,300))
	await click(design(120,368))
	expect(editor.r.points.size()==5,"add flexible cable")
	await key(KEY_V)
	await key(KEY_K)
	expect(editor.r.keys.has(0),"record first frame")
	await click_frame(editor.LAST)
	await key(KEY_K)
	expect(editor.r.keys.has(editor.LAST),"loop closure key")
	await click_frame(24)
	expect(int(editor.frame)==24,"timeline seek")
	await click(editor.timeline.button_center("record"))
	await drag(design(238,85),design(277,200))
	var shade=editor.r.points[2].p
	expect(shade.distance_to(Vector2(77,0))<0.5,"shade follows hand")
	await key(KEY_Z,true)
	expect(editor.r.points[2].p.distance_to(Vector2(38,-115))<0.5,"one drag = one undo")
	await key(KEY_Y,true)
	expect(editor.r.points[2].p.distance_to(shade)<0.5,"redo")
	phase="bend"
	await choose_layer(0)
	var cable=editor.r.layers[0]
	var before=editor.stage.geo[0].duplicate()
	var fixed=editor.r.points[0].p
	var start_tip=editor.r.points[4].p
	await drag(design(120,368),design(102,366))
	var tip=editor.r.points[4].p
	expect(tip.distance_to(Vector2(-98,166))<0.5,"cable endpoint follows drag")
	expect(editor.r.points[0].p.distance_to(fixed)<0.001,"base remains still")
	expect(editor.r.points[2].p.distance_to(shade)<0.01,"shade not affected by cable")
	var after=editor.stage.geo[0]
	# A rigid transform preserves every pair distance. Test points close to
	# the plug and base, both inside the same imported layer.
	var a=18*23+9
	var b=20*23+18
	var delta=absf(before[a].distance_to(before[b])-after[a].distance_to(after[b]))
	print("Cable internal distance changed by ",delta," px")
	expect(cable.soft and delta>0.5,"non-rigid mesh deformation")
	await key(KEY_Z,true)
	expect(editor.r.points[4].p.distance_to(start_tip)<0.01,"undo bend")
	await key(KEY_Y,true)
	expect(editor.r.points[4].p.distance_to(tip)<0.01,"redo bend")
	await screenshot("pose")
	save_evidence("joint",Rect2i(Vector2i(design(75,172))-Vector2i(72,72),Vector2i(144,144)))
	await choose_layer(4)
	await button("＋ 添加贴图")
	var d=file_dialog()
	expect(d!=null,"variant dialog")
	if d:
		expect(await pick_path(output.path_join("灯具 parts/日落 · Sunset.png")),"pick texture")
		await settle()
	expect(editor.r.layers[4].variant==1,"variant applied")
	phase="order"
	var old_names=editor.r.layers.map(func(l):return l.title)
	await drag(layer_position(4),layer_position(2))
	expect(editor.r.draw_order().find(4)==2,"animated drag changes draw order")
	expect(editor.r.draw_order(0)==range(5),"earlier frames retain default order")
	expect(old_names==editor.r.layers.map(func(l):return l.title),"stable layer identities")
	await key(KEY_Z,true)
	expect(editor.r.draw_order()==range(5),"undo stack change")
	expect(editor.r.layers[4].variant==1,"undo keeps animated texture")
	await choose_layer(4)
	phase="save"
	await key(KEY_S,true)
	d=file_dialog()
	expect(d!=null,"save dialog")
	var folder=output.path_join("project")
	DirAccess.make_dir_recursive_absolute(folder)
	var target=folder.path_join("工作灯.anchor.json")
	if d:
		expect(await pick_path(target),"choose project")
		await settle()
	expect(not editor.dirty and FileAccess.file_exists(target),"saved")
	if not failures.is_empty():
		await finish()
		return
	expect(DirAccess.copy_absolute(target,output.path_join(target.get_file()))==OK,"publish fixture")
	await click(editor.chrome.buttons.new.box.get_center())
	phase="open"
	await key(KEY_O,true)
	d=file_dialog()
	expect(d!=null,"open dialog")
	if d:
		expect(await pick_path(target),"choose project")
		await settle()
	if editor.r.layers.size()!=5:
		expect(false,"document reloaded")
		await finish()
		return
	expect(editor.frame==24 and editor.r.layers[4].variant==1,"reopened on authored frame")
	await click_frame(0)
	expect(editor.r.layers[4].variant==0,"reopened first texture")
	await click_frame(24)
	expect(editor.r.points[2].p.distance_to(shade)<0.05,"reopened position")
	expect(editor.r.points[4].p.distance_to(tip)<0.05,"reopened flexible cable")
	await screenshot("reopened")
	phase="playback"
	await key(KEY_SPACE)
	expect(editor.playing,"space starts animation")
	var at=editor.frame
	await settle()
	expect(not is_equal_approx(editor.frame,at),"moving time")
	await key(KEY_SPACE)
	expect(not editor.playing,"space pauses animation")
	await click_frame(24)
	if visual and "--export-workflow" in OS.get_cmdline_user_args():
		phase="export"
		await export_by_ui("motion")
		if failures.is_empty():await export_by_ui("png")
		if failures.is_empty():await compare_playback()
	await finish()

func export_by_ui(fmt):
	if not await choose_format(fmt):
		expect(false,"select "+fmt)
		return
	expect(editor.output_format==fmt,"format "+fmt)
	await click(editor.chrome.buttons.export.box.get_center())
	var d=file_dialog()
	if not d:
		expect(false,"directory dialog")
		return
	var dir=output.path_join(fmt)
	DirAccess.make_dir_recursive_absolute(dir)
	var old=DirAccess.get_directories_at(dir)
	expect(await pick_path(dir),"choose export directory")
	expect(await wait_until(func():return not editor.exporting,"export "+fmt,60000),"export completed")
	await settle()
	for leaf in DirAccess.get_directories_at(dir):
		if leaf in old: continue
		var sub=dir.path_join(leaf)
		if fmt=="motion":
			var source=sub.path_join("clip.motion.json")
			var target=output.path_join(motion_name)
			expect(DirAccess.copy_absolute(source,target)==OK,"motion output")
		else:
			var files=DirAccess.get_files_at(sub)
			expect(files.size()==editor.LAST,"all frames rendered")
			for i in [0,12,24,36,47]:
				var path=sub.path_join("%04d.png"%i)
				var img=Image.load_from_file(path)
				expect(img!=null and img.get_size()==Vector2i(1024,1024),"frame dimensions")
				if not img: continue
				expect(img.get_pixel(0,0).a==0,"transparent corners")
				expect(img.get_used_rect().get_area()>120000,"nonempty image")
			record_step("sequence",{"path":sub,"count":files.size()})
			var f=FileAccess.open(output.path_join("sequence.txt"),FileAccess.WRITE)
			f.store_string(sub)
		print("Export target ",sub)
		return
	expect(false,"export directory created for "+fmt)

func compare_playback(project_name="工作灯.anchor.json"):
	var player=preload("res://addons/anchor/playback/motion_player.gd").new()
	player.playing=false
	editor.add_child(player)
	if not player.load_file(output.path_join(motion_name)):
		expect(false,"Godot player reads motion")
		return
	var raw=preload("res://addons/anchor/playback/anchor_player.gd").new()
	raw.playing=false
	editor.add_child(raw)
	if not raw.load_file(output.path_join(project_name)):
		expect(false,"Godot player reads editable project")
		return
	var visible=range(raw.view.rig.layers.size()).filter(func(i):return raw.view.rig.layers[i].visible)
	var worst=0.0
	for t in range(editor.LAST):
		raw.seek(t)
		var frame=player.data.frames[t]
		if frame.size()!=visible.size():
			expect(false,"visible layer count")
			return
		for i in frame.size():
			var pts=raw.view.geo[visible[i]]
			if pts.size()!=frame[i].xy.size():
				expect(false,"topology matches")
				return
			for j in pts.size():
				worst=maxf(worst,pts[j].distance_to(frame[i].xy[j]))
			expect(raw.view.rig.layers[visible[i]].variant==frame[i].variant,"variant matches")
	print("Full clip maximum vertex difference ",worst)
	expect(worst<0.02,"baked motion matches reopened project")
	raw.queue_free()
	player.queue_free()

func finish():
	if failures.is_empty(): print("PASS lamp input workflow")
	quit(0 if failures.is_empty() else 1)
