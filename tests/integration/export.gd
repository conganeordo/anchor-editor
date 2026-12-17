extends "res://tests/integration/workflow.gd"
const Job=preload("res://editor/export/render_job.gd")
const Settings=preload("res://addons/anchor/rendering/render_settings.gd")
const MotionPlayer=preload("res://addons/anchor/playback/motion_player.gd")
var latest_dir=""
var config
var guide="res://.local/guide.mp3"

func run():
	if not visual:
		print("FAIL this test requires a graphics backend")
		quit(1)
		return
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	editor.file_action("open",output.path_join("工作灯.anchor.json"))
	if editor.r.layers.size()!=5:
		print("FAIL run workflow first")
		quit(1)
		return
	phase="output settings"
	var initial=Settings.get_for(editor.r)
	await click(editor.chrome.buttons.settings.box.get_center())
	var dialog=get_settings()
	if not dialog:
		print("FAIL no export panel")
		quit(1)
		return
	dialog.fields.height.text="-4"
	dialog.update_preview()
	expect(dialog.get_ok_button().disabled,"negative dimensions disabled")
	dialog.fields.height.text="240"
	dialog.fields.width.text="384"
	dialog.fields.start.text="14"
	dialog.fields.until.text="26"
	dialog.fields.view_height.text="480"
	dialog.audio.button_pressed=true
	dialog.update_preview()
	expect(not dialog.get_ok_button().disabled,"valid range enabled")
	await settle()
	await screenshot("export-config")
	dialog.get_ok_button().pressed.emit()
	await settle()
	config=Settings.get_for(editor.r)
	expect(config!=initial and config.width==384,"settings applied")
	expect(editor.stage.camera_frame==Settings.bounds(config),"camera guide")
	var decoded=editor.Doc.decode(editor.Doc.encode(editor.r))
	expect(decoded!=null and Settings.get_for(decoded)==config,"saved settings")
	await key(KEY_Z,true)
	expect(Settings.get_for(editor.r)==initial,"undo settings")
	await key(KEY_Y,true)
	if FileAccess.file_exists(guide): editor.file_action("audio",ProjectSettings.globalize_path(guide))
	else: expect(false,"expected generated MP3")
	var clip=editor.r.clips[editor.r.current]
	clip.events=[{"t":1,"name":"ignore"},{"t":21,"name":"inside"},{"t":42,"name":"outside"}]
	phase="isolation"
	editor.seek(21)
	editor.stage.pan=Vector2(500,400)
	editor.stage.zoom=6.25
	await render("png")
	var files=DirAccess.get_files_at(latest_dir)
	expect(files.size()==12,"12 output frames")
	var digest=[]
	for file in files:
		var filename=latest_dir.path_join(file)
		var img=Image.load_from_file(filename)
		if img==null:
			expect(false,"valid image")
			continue
		expect(img.get_size()==Vector2i(384,240) and img.get_used_rect().get_area()>1000,"not clipped off-screen")
		digest.append(FileAccess.get_sha256(filename))
	editor.stage.pan=Vector2(-2700,-800)
	editor.stage.zoom=0.25
	await render("png")
	for i in files.size():
		expect(digest[i]==FileAccess.get_sha256(latest_dir.path_join(files[i])),"camera independent frame "+str(i))
	await render("motion")
	var baked=MotionPlayer.new()
	baked.playing=false
	root.add_child(baked)
	expect(baked.load_file(latest_dir.path_join("clip.motion.json")),"pack read")
	if not baked.data.is_empty():
		expect(baked.data.frames.size()==12,"trimmed clip")
		expect(baked.data.events.size()==1 and baked.data.events[0].t==7,"marker range remap")
	var path_file=FileAccess.open(output.path_join("encodes.txt"),FileAccess.WRITE)
	for fmt in ["gif","webp","mp4"]:
		phase=fmt
		await render(fmt)
		var path=latest_dir.path_join("animation."+fmt)
		expect(FileAccess.file_exists(path),"encoded file")
		expect(not FileAccess.file_exists(latest_dir.path_join("reference.mp3")),"temporary files removed")
		path_file.store_line(path)
	path_file.close()
	phase="cancellation"
	var job=Job.new(editor.r,"png",config)
	var weak_job=weakref(job)
	job.progress.connect(func(_s,_f):
		var target=weak_job.get_ref()
		if target and target.completed==2: target.cancel())
	var ok=await job.run(editor,output)
	expect(not ok and job.cancelled and job.completed==2,"stop leaves exactly two frames")
	expect(DirAccess.get_files_at(job.folder).size()==2,"partial results retained")
	var bad=config.duplicate()
	bad.width=281
	job=Job.new(editor.r,"mp4",bad)
	ok=await job.run(editor,output)
	expect(not ok and job.folder.is_empty(),"reject odd MP4 before creating folder")
	await settle()
	if failures.is_empty(): print("PASS range, viewport independence, audio, encoders, cancellation")
	quit(0 if failures.is_empty() else 1)

func get_settings():
	for d in editor.get_children():
		if d is ConfirmationDialog and d.has_method("update_preview"): return d
	return null

func render(fmt):
	var before=editor.Doc.encode(editor.r)
	editor.output_format=fmt
	await editor.export_frames(output)
	latest_dir=editor.last_folder
	print(fmt," ",editor.message)
	expect(not latest_dir.is_empty() and editor.message.begins_with("已导出"),"export success")
	expect(before==editor.Doc.encode(editor.r),"no edits from export")
	await settle()
