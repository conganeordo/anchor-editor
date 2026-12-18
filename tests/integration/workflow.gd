extends SceneTree
## Dispatch through the viewport. This catches focus, hit testing, dialog,
## native-control and coordinate errors that method-only tests cannot see.
const Art=preload("res://examples/lamp/art.gd")
var editor
var failures=[]
var last=Vector2.ZERO
var output:String
var visual=false
var paths=[]
var phase="start"

func _initialize():
	visual=DisplayServer.get_name()!="headless"
	output=ProjectSettings.globalize_path("res://.local/workflow")
	call_deferred("run")

func expect(ok,what):
	if not ok:
		failures.append(what)
		print("FAIL ",phase," / ",what)

func settle():
	await process_frame
	await process_frame
	await process_frame

func screenshot(label):
	if visual:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output.path_join(label+".png"))

func send_mouse(at,pressed,which=MOUSE_BUTTON_LEFT):
	var e=InputEventMouseButton.new()
	e.position=at
	e.global_position=at
	e.pressed=pressed
	e.button_index=which
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed and which==MOUSE_BUTTON_LEFT else 0
	root.push_input(e,true)
	last=at

func move(at,dragging=false):
	var e=InputEventMouseMotion.new()
	e.relative=at-last
	e.position=at
	e.global_position=at
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if dragging else 0
	root.push_input(e,true)
	last=at

func click(at,which=MOUSE_BUTTON_LEFT):
	move(at)
	send_mouse(at,true,which)
	send_mouse(at,false,which)
	await settle()

func key(code,ctrl=false):
	for down in [true,false]:
		var ev=InputEventKey.new()
		ev.keycode=code
		ev.physical_keycode=code
		ev.pressed=down
		ev.ctrl_pressed=ctrl
		root.push_input(ev,true)
	await settle()

func design(x,y):
	var s=editor.stage
	return s.position+s.center()+(Vector2(x,y)-Vector2(200,200))*s.zoom

func drag(start,finish):
	move(start)
	send_mouse(start,true)
	for j in range(1,11):
		move(start.lerp(finish,j/10.0),true)
		await process_frame
	send_mouse(finish,false)
	await settle()

func layer_position(i):
	var tree=editor.panels.tree
	var item=tree.get_root().get_first_child()
	while item:
		if item.get_metadata(0)==i:
			return tree.global_position+tree.get_item_area_rect(item,0).get_center()
		item=item.get_next()
	return Vector2.ZERO

func choose_layer(i):
	var tree=editor.panels.tree
	var item=tree.get_root().get_first_child()
	while item!=null:
		if item.get_metadata(0)==i:
			tree.scroll_to_item(item)
			await settle()
			var rect=tree.get_item_area_rect(item,0)
			await click(tree.global_position+rect.get_center())
			expect(editor.stage.selected==i,"select layer "+str(i))
			return
		item=item.get_next()
	expect(false,"missing layer "+str(i))

func button(title):
	for b in editor.panels.inspector.find_children("*","Button",true,false):
		if b.get_meta("command_title",b.text)==title:
			editor.panels.scroller.ensure_control_visible(b)
			await settle()
			await click(b.get_global_rect().get_center())
			return
	expect(false,"missing inspector button "+title)

func file_dialog():
	for node in editor.get_children():
		if node is FileDialog and node.visible: return node
	return null

func run():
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
	root.files_dropped.emit(PackedStringArray(paths))
	await settle()
	expect(editor.r.layers.size()==5,"five-layer bitmap drop")
	if not failures.is_empty():
		await finish()
		return
	phase="bind"
	await choose_layer(1)
	await button("刚性")
	await key(KEY_A)
	expect(editor.tool==1,"A activates binding")
	await click(design(160,321))
	await click(design(75,172))
	await choose_layer(2)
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
	await click(Vector2(editor.timeline_x(editor.LAST),editor.timeline.position.y+editor.timeline.HEADER+10))
	await key(KEY_K)
	expect(editor.r.keys.has(editor.LAST),"loop closure key")
	await click(Vector2(editor.timeline_x(24),editor.timeline.position.y+editor.timeline.HEADER+10))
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
	await choose_layer(4)
	await button("＋ 添加贴图")
	var d=file_dialog()
	expect(d!=null,"variant dialog")
	if d:
		d.file_selected.emit(output.path_join("灯具 parts/日落 · Sunset.png"))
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
	var target=output.path_join("工作灯.anchor.json")
	if d:
		d.file_selected.emit(target)
		await settle()
	expect(not editor.dirty and FileAccess.file_exists(target),"saved")
	await click(editor.chrome.buttons.new.box.get_center())
	await key(KEY_O,true)
	d=file_dialog()
	expect(d!=null,"open dialog")
	if d:
		d.file_selected.emit(target)
		await settle()
	if editor.r.layers.size()!=5:
		expect(false,"document reloaded")
		await finish()
		return
	expect(editor.frame==24 and editor.r.layers[4].variant==1,"reopened on authored frame")
	await click(Vector2(editor.timeline_x(0),editor.timeline.position.y+editor.timeline.HEADER+10))
	expect(editor.r.layers[4].variant==0,"reopened first texture")
	await click(Vector2(editor.timeline_x(24),editor.timeline.position.y+editor.timeline.HEADER+10))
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
	await click(Vector2(editor.timeline_x(24),editor.timeline.position.y+editor.timeline.HEADER+10))
	if visual and "--export-workflow" in OS.get_cmdline_user_args():
		phase="export"
		await export_by_ui("motion")
		await export_by_ui("png")
		await compare_playback()
	await finish()

func export_by_ui(fmt):
	await click(editor.chrome.buttons.format.box.get_center())
	var menu=editor.get_node_or_null("OutputFormats")
	if menu:
		menu.id_pressed.emit(["png","gif","webp","mp4","motion"].find(fmt))
		menu.hide()
		await settle()
	expect(editor.output_format==fmt,"format "+fmt)
	await click(editor.chrome.buttons.export.box.get_center())
	var d=file_dialog()
	if not d:
		expect(false,"directory dialog")
		return
	var dir=output.path_join(fmt)
	DirAccess.make_dir_recursive_absolute(dir)
	var old=DirAccess.get_directories_at(dir)
	d.dir_selected.emit(dir)
	var n=0
	while editor.exporting and n<2000:
		n+=1
		await process_frame
	expect(not editor.exporting,"export finished in finite time")
	await settle()
	for leaf in DirAccess.get_directories_at(dir):
		if leaf in old: continue
		var sub=dir.path_join(leaf)
		if fmt=="motion":
			var source=sub.path_join("clip.motion.json")
			var target=output.path_join("lamp.motion.json")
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
			var f=FileAccess.open(output.path_join("sequence.txt"),FileAccess.WRITE)
			f.store_string(sub)
		print("Export target ",sub)
		return
	expect(false,"export directory created for "+fmt)

func compare_playback():
	var player=preload("res://addons/anchor/playback/motion_player.gd").new()
	player.playing=false
	editor.add_child(player)
	if not player.load_file(output.path_join("lamp.motion.json")):
		expect(false,"Godot player reads motion")
		return
	var raw=preload("res://addons/anchor/playback/anchor_player.gd").new()
	raw.playing=false
	editor.add_child(raw)
	if not raw.load_file(output.path_join("工作灯.anchor.json")):
		expect(false,"Godot player reads editable project")
		return
	var worst=0.0
	for t in range(editor.LAST):
		raw.seek(t)
		var frame=player.data.frames[t]
		for i in frame.size():
			var pts=raw.view.geo[i]
			if pts.size()!=frame[i].xy.size():
				expect(false,"topology matches")
				return
			for j in pts.size():
				worst=maxf(worst,pts[j].distance_to(frame[i].xy[j]))
			expect(raw.view.rig.layers[i].variant==frame[i].variant,"variant matches")
	print("Full clip maximum vertex difference ",worst)
	expect(worst<0.02,"baked motion matches reopened project")
	raw.queue_free()
	player.queue_free()

func finish():
	if failures.is_empty(): print("PASS lamp input workflow")
	quit(0 if failures.is_empty() else 1)
