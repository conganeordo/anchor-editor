extends RefCounted

static func click(e,p,pressed):
	var event=InputEventMouseButton.new()
	event.position=p
	event.pressed=pressed
	event.button_index=MOUSE_BUTTON_LEFT
	e._gui_input(event)

static func run(e):
	var r=e.r
	var saved=e.Doc.encode(r)
	var d=e.Doc.decode(saved)
	if d==null or d.keys.size()!=3 or d.layers.size()!=11 or d.points.size()!=17: return false
	if e.Doc.decode("{}")!=null: return false
	print("PASS document roundtrip")
	var foot=r.points[4].p
	var m=e.stage.position+e.stage.center()+foot*e.stage.zoom
	click(e,m,true)
	var motion=InputEventMouseMotion.new()
	motion.button_mask=MOUSE_BUTTON_MASK_LEFT
	motion.position=m+Vector2(-40,-60)*e.stage.zoom
	e._gui_input(motion)
	click(e,motion.position,false)
	if r.points[4].p.distance_to(foot)<30 or r.points[1].p!=Vector2(0,39): return false
	e.back(e.history,e.future)
	if r.points[4].p!=foot: return false
	print("PASS ankle drag and undo")
	e.select(4)
	e.seek(24)
	e.cycle()
	# The editor starts in manual key mode. Commit the texture before seeking.
	e.record_property("variant")
	e.seek(23)
	if r.layers[4].variant!=0: return false
	e.seek(24)
	if r.layers[4].variant!=1: return false
	e.file_action("save","user://test.anchor.json")
	e.file_action("open","user://test.anchor.json")
	if e.dirty or e.frame!=24 or e.r.layers[4].variant!=1: return false
	print("PASS step textures and file IO")
	var player=preload("res://addons/anchor/playback/anchor_player.gd").new()
	e.add_child(player)
	if not player.load_file("user://test.anchor.json"): return false
	var v=player.view.geo[0][12]
	player.seek(24)
	if player.view.geo[0][12].is_equal_approx(v) or player.view.rig.layers[4].variant!=1: return false
	player.queue_free()
	print("PASS Godot playback and wind")
	var img=Image.create(100,200,false,Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	img.save_png("user://piece.png")
	e.reset_doc(e.Rig.new())
	e.import_files(["user://piece.png"])
	e.adjust(1,5)
	e.adjust(1,-5)
	e.add_pin(Vector2(0,-90),-1)
	e.add_pin(Vector2.ZERO,-1)
	e.add_pin(Vector2(0,90),-1)
	e.fix(0)
	r=e.r
	if r.points.size()!=3: return false
	r.solve(2,Vector2(0,30))
	print("bent ",r.points)
	if absf(r.points[1].p.x)<40 or r.points[2].p.distance_to(Vector2(0,30))>1.0: return false
	if r.warp(r.layers[0],Vector2(50,100)).distance_to(r.points[1].p)>0.1: return false
	print("PASS single image flexible bend")
	var start=r.pose()
	r.mode=1
	r.solve(2,Vector2(0,300))
	if r.points[0].p!=start.p[0]: return false
	# Old fixed pins still translate in follow mode.
	r.points[0].locked=false
	r.points[0].fixed=true
	for i in 3:
		r.restore(start)
		r.mode=i
		r.solve(2,Vector2(0,300))
		if i!=1 and r.points[0].p!=Vector2(0,-90): return false
		if i==0 and r.points[2].p.y>90.1: return false
		if i!=0 and r.points[2].p.distance_to(Vector2(0,300))>0.1: return false
		if i==1 and r.points[0].p.y<100: return false
	print("PASS clamp / follow / stretch")
	r.restore(start)
	e.import_files(["user://piece.png"])
	e.add_pin(Vector2(0,-90),0)
	if r.layers[1].ids!=[0]: return false
	e.remove_layer()
	if r.points.size()!=3: return false
	e.manual_key()
	e.stage.active=1
	e.remove_point()
	if r.keys[0].p.size()!=2: return false
	print("PASS sharing, removal and key dimensions")
	e.duplicate_layer()
	e.transform_island(Vector2(20,20),1.1,0.1)
	e.change_opacity("33")
	e.panels.update()
	e.autosave()
	e.recover()
	if e.r.layers.size()!=2 or not is_equal_approx(e.r.layers[1].opacity,0.33): return false
	if e.r.layers[0].ids[0]==e.r.layers[1].ids[0]: return false
	print("PASS layer isolation, transforms, recovery")
	var chain=e.Rig.new()
	for j in 3: chain.point(Vector2(0,50*j),j==0)
	chain.layer("chain",img,Vector2.ZERO,[0,1,2],true)
	chain.points[1].hinge=[0,2,-55,-5]
	chain.solve(2,Vector2(50,5))
	var p=chain.pose().p
	var angle=rad_to_deg((p[1]-p[0]).angle_to(p[2]-p[1]))
	print("angle ",angle)
	if angle < -55.01 or angle > -4.99 or p[0]!=Vector2.ZERO: return false
	if absf(p[2].distance_to(p[1])-50)>0.1: return false
	var slider=chain.point(Vector2(20,40))
	chain.points[slider].rail=Vector2(20,40)
	chain.points[slider].axis=0
	chain.solve(slider,Vector2(72,90))
	if not chain.points[slider].p.is_equal_approx(Vector2(72,40)): return false
	var loop=e.Rig.new()
	for corner in [Vector2.ZERO,Vector2(40,0),Vector2(40,40),Vector2(0,40)]: loop.point(corner,corner==Vector2.ZERO)
	for j in 4: loop.layer("side",img,Vector2.ZERO,[j,(j+1)%4])
	loop.solve(2,Vector2(50,29))
	for pair in loop.edges():
		if absf(loop.points[pair[0]].p.distance_to(loop.points[pair[1]].p)-40)>0.05: return false
	print("PASS joint angle, rail and closed loop")
	e.select(0)
	e.create_mesh(8,true)
	var layer=e.r.layers[0]
	var n=layer.coords.size()
	e.mesh_tool(3)
	var point=e.r.warp(layer,layer.size*Vector2(0.33,0.33))
	e.edit_mesh(point,false)
	if layer.coords.size()!=n+1: return false
	e.edit_mesh(point,true)
	if layer.coords.size()!=n: return false
	e.mesh_tool(4)
	e.edit_mesh(e.stage.geo[0][0],false)
	e.dragging=""
	e.smooth_weights()
	if layer.weights.min()>=1 or e.Doc.decode(e.Doc.encode(e.r))==null: return false
	print("PASS custom triangulation, paint, smoothing and persistence")
	var original_opacity=layer.get('opacity',1.0)
	e.r.duplicate_clip("Test 2")
	e.r.clips["Test 2"].length=150
	e.r.clips["Test 2"].fps=30
	e.channel="opacity"
	e.seek(0)
	e.curve=[0.0,1.0]
	e.auto_key=true
	e.animating=true
	e.change_opacity("0")
	e.seek(100)
	e.change_opacity("100")
	e.seek(25)
	if absf(layer.opacity-0.15625)>0.001: return false
	e.seek(100)
	e.copy_key()
	e.seek(120)
	e.paste_key()
	var decoded=e.Doc.decode(e.Doc.encode(e.r))
	if decoded==null or decoded.duration!=150 or decoded.fps!=30 or 120 not in e.key_times(): return false
	e.next_clip()
	if e.r.duration!=48 or not is_equal_approx(layer.opacity,original_opacity): return false
	e.toggle_onion()
	if e.stage.ghosts.is_empty(): return false
	print("PASS clips, curves, independent tracks, onion and clipboard")
	e.add_effect("头发")
	e.add_effect("重力")
	e.effect_action(1,"up")
	e.seek(11)
	var geo=e.r.geometry(layer)
	e.seek(17)
	if geo==e.r.geometry(layer): return false
	e.seek(11)
	if geo!=e.r.geometry(layer): return false
	var fxrig=e.Doc.decode(e.Doc.encode(e.r))
	if fxrig==null or fxrig.layers[0].effects[0].id!="重力": return false
	var plugin=func(verts,_uv,_params,_frame,_fps): verts[0]+=Vector2.RIGHT
	if not e.r.Effects.register("offset",plugin): return false
	e.add_effect("offset")
	if not e.r.geometry(layer)[0].is_equal_approx(geo[0]+Vector2.RIGHT*layer.weights[0]): return false
	print("PASS deterministic dynamics, stack order and registered plugin")
	e.reset_doc(e.Rig.new())
	if FileAccess.file_exists("res://.local/psd/Scripts/python.exe"):
		e.import_files(["res://tools/layers.psd"])
		if e.r.layers.size()!=2: return false
		var top=e.r.layers[1]
		if top.title!="鞋子" or top.group!="服饰" or top.origin!=Vector2(-75,20) or absf(top.opacity-0.502)>0.01: return false
		print("PASS PSD group, Unicode, order, opacity, offset")
	e.reset_doc(e.Demo.make())
	e.auto_key=true
	e.save_skin("A")
	e.r.layers[4].variant=1
	e.save_skin("B")
	e.seek(8)
	e.apply_skin("B")
	e.seek(10)
	e.apply_skin("A")
	var skins=e.Doc.decode(e.Doc.encode(e.r))
	skins.sample(9)
	if skins.layers[4].variant!=1: return false
	skins.sample(10)
	if skins.layers[4].variant!=0 or skins.skin_names().size()!=2: return false
	print("PASS skin timeline")
	var bake=preload("res://editor/export/bake.gd")
	e.file_action("save",ProjectSettings.globalize_path("res://.local/demo.anchor.json"))
	var path=ProjectSettings.globalize_path("res://.local/demo.motion.json")
	var file=bake.start(e.r,path)
	if not file: return false
	for i in e.r.duration:
		if not bake.append(file,e.r,i): return false
	if not bake.finish(file,path): return false
	print("PASS stream motion export")
	for t in [0,8,24,39]:
		e.r.sample(t)
		for l in e.r.layers:
			if l.get("wind",false): continue
			var vertices=e.r.geometry(l)
			var coords=e.r.uvs(l)
			for idx in vertices.size():
				if vertices[idx].distance_to(e.r.warp(l,coords[idx]*l.size))>0.01: return false
	print("PASS optimized vertex equivalence")
	var old={"anchor":1,"mode":0,"points":[],"layers":[],"frames":[]}
	if e.Doc.decode(JSON.stringify(old))==null: return false
	old.anchor=42
	if e.Doc.decode(JSON.stringify(old))!=null: return false
	var legacy=e.Doc.decode(e.Doc.encode(e.r))
	legacy.layers[0].ids.append(100000)
	if e.Doc.decode(e.Doc.encode(legacy))!=null: return false
	print("PASS old format, malformed references and unknown versions")
	e.seek(0)
	e.r.points[0].locked=true
	var box=InputEventMouseButton.new()
	box.button_index=MOUSE_BUTTON_LEFT
	box.shift_pressed=true
	box.pressed=true
	var center=e.stage.position+e.stage.center()
	box.position=center-Vector2(150,210)*e.stage.zoom
	e._gui_input(box)
	motion.position=center+Vector2(150,210)*e.stage.zoom
	e._gui_input(motion)
	click(e,motion.position,false)
	if e.stage.multi.size()<3 or 0 in e.stage.multi: return false
	for tab in 3:
		e.panels.show_tab(tab)
		e.panels.update()
	if FileAccess.file_exists("res://.local/guide.mp3"):
		e.file_action("audio","res://.local/guide.mp3")
		if not e.Doc.decode(e.Doc.encode(e.r)).clips[e.r.current].has("guide"): return false
		print("PASS embedded audio")
	print("PASS box selection and panel states")
	e.browse("import")
	return true
