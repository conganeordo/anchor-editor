extends "res://tests/integration/ui_driver.gd"

const Player=preload("res://addons/anchor/playback/anchor_player.gd")
const MotionPlayer=preload("res://addons/anchor/playback/motion_player.gd")
const Bake=preload("res://editor/export/bake.gd")
const DRIFT=Vector2(48,-60)

func run():
	output=output.path_join("travel")
	start_trace("travel")
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	var r=editor.Rig.new()
	r.point(Vector2.ZERO)
	r.points[0].title="travel"
	r.point(Vector2(28,22))
	r.points[1].title="hand"
	var img=Image.create_empty(52,70,false,Image.FORMAT_RGBA8)
	img.fill(Color("89e4ff"))
	r.layer("Body",img,Vector2(-26,-35),[0],false)
	img=Image.create_empty(24,20,false,Image.FORMAT_RGBA8)
	img.fill(Color("ffbc72"))
	r.layer("Hand",img,Vector2(18,12),[1],false)
	r.ensure_rest()
	r.keys[0]=r.pose()
	r.keys[12]={"p":[DRIFT,Vector2(28,14)+DRIFT],"v":[0,0]}
	r.keys[24]=r.pose()
	var original=r.current
	var retained=r.clips[original].duplicate(true)
	retained.title="Retained"
	r.clips[retained.title]=retained
	editor.reset_doc(r)
	editor.select(0)
	editor.animating=true
	editor.seek(12)
	await click(editor.timeline.button_center("clip"))
	var menu=editor.get_node_or_null("ClipMenu")
	expect(menu!=null,"clip menu")
	if not menu: quit(1);return
	for i in menu.item_count+1:
		var index=menu.get_focused_item()
		if index>=0 and menu.get_item_text(index)=="整体位移…":
			await key(KEY_ENTER)
			break
		await key(KEY_DOWN)
	var dialog=editor.get_node_or_null("ClipTravel")
	expect(dialog!=null,"motion settings")
	if not dialog: quit(1);return
	await window_click(dialog,dialog.axes.get_global_rect().get_center())
	var choices=dialog.axes.get_popup()
	await window_click(choices,Vector2(40,63))
	expect(dialog.axes.selected==2,"vertical option")
	expect(dialog.actor.marker("travel").origin.is_equal_approx(Vector2(DRIFT.x,0)),"vertical preview")
	await screenshot("in-place")
	await window_click(dialog,dialog.authored.get_global_rect().get_center())
	expect(dialog.actor.marker("travel").origin.is_equal_approx(DRIFT),"authored preview")
	await screenshot("authored")
	await window_click(dialog,dialog.get_ok_button().get_global_rect().get_center())
	expect(editor.r.clips[original].has("in_place") and editor.r.points[0].p.is_equal_approx(DRIFT),"settings preserve authored pose")
	await key(KEY_Z,true)
	expect(not editor.r.clips[original].has("in_place"),"undo")
	await key(KEY_Y,true)
	expect(editor.r.clips[original].has("in_place"),"redo")
	var path=output.path_join("jump.anchor.json")
	await key(KEY_S,true)
	expect(await pick_path(path) and not editor.dirty,"save through editor")
	if failures.is_empty():check_playback(path,original)
	if failures.is_empty() and visual:await check_png(path,original)
	if failures.is_empty():print("PASS in-place editor, Godot playback and bake")
	quit(int(not failures.is_empty()))

func check_playback(path,original):
	var actor=Player.new()
	actor.playing=false
	actor.position=Vector2(0,-100)
	root.add_child(actor)
	expect(actor.load_file(path),"reload in Godot")
	var rig=actor.view.rig
	if not rig:return
	actor.play_clip("Retained")
	actor.pause()
	actor.seek(12)
	expect(actor.marker("travel").origin.is_equal_approx(DRIFT),"unset clip preserves position")
	actor.play_clip(original)
	actor.pause()
	actor.seek(12)
	expect(actor.to_global(actor.marker("travel").origin).is_equal_approx(Vector2(DRIFT.x,-100)),"host moves 100, without authored height")
	expect(actor.marker("hand").origin.is_equal_approx(Vector2(76,14)),"relative pose remains")
	var initial=actor.marker("travel").origin
	actor.play_clip("Retained",0.2)
	expect(actor.marker("travel").origin.is_equal_approx(initial),"transition starts from displayed pose")
	actor.advance(0.05)
	var during=actor.marker("travel").origin
	actor.play_clip(original,0.2)
	expect(actor.marker("travel").origin.is_equal_approx(during),"interrupt starts from displayed pose")
	actor.advance(0.2)
	actor.speed=-1.0
	actor.seek(1)
	actor.advance(2.0/24.0)
	expect(actor.normalized_phase()>0.9,"reverse loops")
	var source=editor.Doc.decode(FileAccess.get_file_as_string(path))
	source.native.frozen=true
	for start in [0,6]:
		var count=source.duration if start==0 else 10
		var dest=output.path_join("jump.motion.json" if start==0 else "range.motion.json")
		var f=Bake.start(source,dest,start,count,true)
		expect(f!=null,"open bake")
		if not f:return
		for i in count:expect(Bake.append(f,source,start+i,start),"write frame")
		expect(Bake.finish(f,dest),"finish bake")
		var baked=MotionPlayer.new()
		baked.playing=false
		root.add_child(baked)
		expect(baked.load_file(dest),"open bake in Godot")
		for i in count:
			actor.seek(start+i)
			baked.seek(i)
			expect(baked.marker("travel").origin.is_equal_approx(actor.marker("travel").origin),"marker parity")
			for layer in actor.view.geo.size():
				var verts=actor.view.geo[layer]
				for j in verts.size():
					expect(verts[j].is_equal_approx(baked.data.frames[i][layer].xy[j]),"vertex parity")
		baked.queue_free()

func check_png(path,original):
	var r=editor.Doc.decode(FileAccess.get_file_as_string(path))
	var config={"width":256,"height":256,"view_height":256.0,"x":0.0,"y":0.0,"start":12,"until":13,"audio":false}
	var bounds=[]
	for clip in [original,"Retained"]:
		var job=load("res://editor/export/render_job.gd").new(r,"png",config,clip)
		expect(await job.run(editor,output),"PNG range "+clip)
		if not failures.is_empty():return
		var image=Image.load_from_file(job.folder.path_join("0000.png"))
		expect(image!=null,"PNG decoded")
		if not image:return
		bounds.append(image.get_used_rect())
	expect(bounds[0].position-bounds[1].position==Vector2i(0,60),"PNG removes only vertical motion")
	expect(bounds[0].size==bounds[1].size,"PNG preserves pose silhouette")
