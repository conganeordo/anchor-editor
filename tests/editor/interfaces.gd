extends "res://tests/editor/surfaces.gd"
const Checker=preload("res://editor/rigging/interface_check.gd")

func run():
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	var r=editor.Rig.new()
	for p in [Vector2(0,-80),Vector2.ZERO,Vector2(0,80)]: r.point(p)
	var a=slab(r,"hose",Vector2(-12,-80),[0,1])
	var b=slab(r,"nozzle",Vector2(-12,0),[1,2])
	b.soft=false
	r.mode=2
	editor.reset_doc(r)
	editor.select(0)
	editor.refresh()
	Seams.launch(editor)
	await settle()
	var d=editor.find_children("*","ConfirmationDialog",false,false).back()
	d.kind.select(1)
	d.swap_sides()
	expect(d.source==1 and d.layer(1)==a,"swap driver")
	d.swap_sides()
	d.suggest()
	expect(d.spans[0].size()==2 and d.spans[1].size()==2,"binding suggestion")
	d.spans=[[3,2],[0,1]]
	d.inputs.slide.value=1
	d.inputs.overlap.value=-4
	d.inputs.radius.value=35
	d.refresh()
	d.commit()
	await settle()
	editor.back(editor.history,editor.future)
	expect(editor.r.layers[0].get("seams",[]).is_empty(),"undo suggested interface")
	editor.back(editor.future,editor.history)
	r=editor.r
	a=r.layers[0]
	b=r.layers[1]
	expect(a.has("seams"),"redo interface")
	var check=Checker.new()
	var s=a.seams[0]
	var mesh=r.geometry_all()
	expect(check.inspect(r,mesh,"test",0).is_empty(),"solid coverage")
	var cut=Image.create(24,80,false,Image.FORMAT_RGBA8)
	cut.fill(Color.WHITE)
	cut.fill_rect(Rect2i(10,0,4,10),Color.TRANSPARENT)
	b.assets.append({"png":Marshalls.raw_to_base64(cut.save_png_to_buffer()),"tex":ImageTexture.create_from_image(cut)})
	b.variant=1
	expect(not check.inspect(r,mesh,"test",1).is_empty(),"opaque endpoints hide a local crack")
	b.variant=0
	for angle in [0,45,90,135,90,45,0]:
		r.points[2].p=Vector2.DOWN.rotated(deg_to_rad(angle))*80
		var g=r.geometry_all()
		expect(g[1]==r.raw_geometry(b),"rigid surface unchanged")
		var axis=(g[1][1]-g[1][0]).normalized()
		var depth=minf(axis.cross(g[0][3]-g[1][0]),axis.cross(g[0][2]-g[1][0]))
		expect(absf(depth-4)<0.01,"socket depth")
		expect(metrics(a,g[0])[0]==0,"area guard")
	s.mode="angle"
	s.start=0
	s.end=135
	s.overlap=5
	var baseline=r.geometry_all()[0]
	for angle in [45,90,135,90,45,0]:
		r.points[2].p=Vector2.DOWN.rotated(deg_to_rad(angle))*80
		var gap=r.geometry_all()[0][2].distance_to(baseline[2])
		var t=angle/135.0
		expect(absf(gap-5*t*t*(3-2*t))<0.01,"pose correction "+str(angle))
	s.mode="distance"
	s.paired=[3,2]
	s.end=80
	expect(r.geometry_all()[0][2].distance_to(baseline[2])>4.9,"distance driver")
	s.disabled=true
	expect(r.geometry_all()[0][2].distance_to(baseline[2])<0.01,"disable")
	s.disabled=false
	s.mode="shared"
	expect(r.geometry_all()[0]==r.geometry_all()[1],"continuous mesh")
	b.variant=1
	expect(r.geometry_all()[0]==r.geometry_all()[1] and a.variant==0,"swap texture independently")
	expect(editor.Doc.decode(editor.Doc.encode(r))!=null,"shared round trip")
	s.mode="section"
	s.width=1
	s.area=0.6
	var flat=PackedVector2Array(r.raw_geometry(a))
	flat[2].x=4
	flat.append_array(r.raw_geometry(b))
	r.native.prepare(r,true)
	var result=r.native.core.stitch(flat)
	expect(result[2].distance_to(result[3])>23.99,"restore width")
	s.mode="region"
	s.paired=[0,1]
	s.overlap=-4
	b.variant=0
	r.clips[r.current].length=5
	r.clips[r.current].rest=r.pose()
	r.duplicate_clip("turn")
	r.clips.turn.rest.p[2]=Vector2(80,0)
	var actor=preload("res://addons/anchor/playback/anchor_player.gd").new()
	root.add_child(actor)
	actor.playing=false
	expect(actor.install(editor.Doc.decode(editor.Doc.encode(r))),"install")
	actor.smooth_fade=true
	actor.waypoint_clip="turn"
	expect(actor.play_clip("主动画",0.2),"begin fade")
	actor.advance(0.1)
	expect(actor.view.rig.points[2].p.distance_to(Vector2(80,0))<0.02,"waypoint")
	var last=actor.view.geo[0][3]
	actor.play_clip("turn",0.15)
	expect(last.distance_to(actor.view.geo[0][3])<0.01,"interrupt")
	actor.free()
	var directory=ProjectSettings.globalize_path("res://.local/workflow")
	DirAccess.make_dir_recursive_absolute(directory)
	r.current="turn"
	r.keys[0]=r.clips["主动画"].rest.duplicate(true)
	r.keys[4]=r.clips.turn.rest.duplicate(true)
	var overlay=b.duplicate(true)
	overlay.title="overlay"
	overlay.variant=1
	overlay.seams=[{"other":1,"edge":[0,1],"paired":[0,1],"mode":"shared","overlap":0,"radius":0,"limit":1,"width":1}]
	r.layers.append(overlay)
	editor.fit_keys()
	r.sample(0)
	FileAccess.open(directory+"/hose.anchor.json",FileAccess.WRITE).store_string(editor.Doc.encode(r))
	var stream=Bake.start(r,directory+"/hose.motion.json",0,-1,true)
	for t in r.duration:
		expect(Bake.append(stream,r,t),"bake region and shared")
	expect(Bake.finish(stream,directory+"/hose.motion.json"),"finish hose")
	editor.refresh()
	await Checker.open(editor)
	var report=editor.find_children("*","AcceptDialog",false,false).back()
	var box=report.find_children("*","TextEdit",true,false)[0]
	expect("采样" in box.text and "相邻片段" in box.text,"completed inspection")
	report.confirmed.emit()
	await settle()
	if failures.is_empty(): print("PASS interfaces")
	quit(int(not failures.is_empty()))
