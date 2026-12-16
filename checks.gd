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
	e.seek(23)
	if r.layers[4].variant!=0: return false
	e.seek(24)
	if r.layers[4].variant!=1: return false
	e.file_action("save","user://test.anchor.json")
	e.file_action("open","user://test.anchor.json")
	if e.dirty or e.frame!=24 or e.r.layers[4].variant!=1: return false
	print("PASS step textures and file IO")
	var player=preload("res://anchor_player.gd").new()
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
	e.browse("import")
	return true
