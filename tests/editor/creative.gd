extends "res://tests/integration/workflow.gd"
const Secondary=preload("res://editor/animation/secondary.gd")
const Rhythm=preload("res://editor/animation/rhythm.gd")
const Quality=preload("res://editor/export/quality.gd")
const Review=preload("res://editor/export/quality_dialog.gd")
const Tracks=preload("res://editor/animation/tracks.gd")
const Bake=preload("res://editor/export/bake.gd")

func rig():
	var r=editor.Rig.new()
	r.mode=2
	r.clips[r.current].length=24
	var img=Image.create(36,64,false,Image.FORMAT_RGBA8)
	img.fill(Color.GOLD)
	for i in 3:
		var a=r.point(Vector2(i*52,0))
		r.points[a].title=["flag","pendant","terminal"][i]
		if i: r.points[a].parent=i-1
		var l=r.layer(r.points[a].title,img,r.points[a].p,[i],false)
		r.MeshTools.generate(l,6,false)
		l.protect=true
	r.ensure_rest()
	return r

func run():
	DirAccess.make_dir_recursive_absolute(output)
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	await secondary()
	await rhythm()
	await checks()
	if failures.is_empty(): print("PASS creative motion, timing and quality")
	quit(int(not failures.is_empty()))

func secondary():
	phase="secondary"
	var r=rig()
	for t in [0,6,10,15,24]:
		var p=r.pose()
		for i in 3: p.p[i]+=Vector2(30 if t in [6,10] else 0,0)
		r.keys[t]=p
	editor.reset_doc(r)
	editor.stage.multi=[0,1]
	var d=Secondary.open(editor)
	await settle()
	expect(d.layers.get_selected_items().size()==2,"anchor group")
	d.inputs.amount.value=12
	d.inputs.x.value=2
	d.inputs.y.value=48
	expect(d.actor.view.rig!=null,"live preview")
	d.commit()
	await settle()
	expect(not r.layers[2].has("effects"),"unselected")
	var l=r.layers[0]
	var fx=l.effects[0]
	var samples=[]
	for id in r.Effects.SECONDARY:
		fx.id=id
		r.sample(7)
		var v=r.geometry_all()[0]
		expect(v[0].distance_to(r.points[0].p)<0.001,"fixed root "+id)
		expect(v[2].distance_to(r.points[0].p+Vector2(36,64))>0.01,"free tip "+id)
		samples.append(v[2])
	fx.id="惯性拖尾"
	r.layers[1].effects[0].id="悬挂"
	r.Motion.put(r.Motion.track(fx,r.current,"amount",true),0,11.0,"linear")
	r.Motion.put(r.Motion.track(fx,r.current,"amount",true),20,16.0,"linear")
	var poses=[]
	for t in 24:
		r.sample(t)
		poses.append(r.geometry_all())
	print("tip ",poses[7][0][2]," ",poses[9][0][2]," ",poses[7][0][0]," ",poses[9][0][0])
	expect(poses[7][0][2].x<66 and poses[9][0][2].x>66,"lag then rebound")
	var json=editor.Doc.encode(r)
	var twin=editor.Doc.decode(json)
	for t in [16,2,23,7,10,0]:
		twin.sample(t)
		expect(twin.geometry_all()==poses[t],"repeatable seek "+str(t))
	FileAccess.open(output+"/secondary.anchor.json",FileAccess.WRITE).store_string(json)
	var file=output+"/secondary.motion.json"
	var stream=Bake.start(twin,file)
	for t in 24: expect(Bake.append(stream,twin,t),"bake")
	expect(Bake.finish(stream,file),"bake finished")
	editor.stage.multi=[0,1]
	var reset=Secondary.open(editor)
	reset.reset_stack.button_pressed=true
	reset.commit()
	await settle()
	expect(r.layers[0].effects.is_empty(),"clear")
	editor.back(editor.history,editor.future)
	expect(r.layers[0].effects.size()==1,"undo")

func rhythm():
	phase="timing"
	var r=rig()
	editor.reset_doc(r)
	for t in [0,12,24]:
		r.keys[t]=r.pose()
		if t==12: r.keys[t].p[2]+=Vector2(0,18)
	editor.stage.multi=[0,1,2]
	expect(Rhythm.extract(editor),"extract pose lanes")
	var cycle=Rhythm.plan(r,Tracks.gather(r,editor.timeline.selections),0,1,false,true)
	expect(Rhythm.apply(editor,cycle),"mechanical chain cycle")
	expect(Tracks.entry(r,Tracks.lane("p",2),14)!=null,"delayed terminal")
	editor.back(editor.history,editor.future)
	editor.back(editor.history,editor.future)
	r.keys.clear()
	var marks=[]
	for i in 3:
		var lane=Tracks.lane("p",i)
		for t in [0,6,10,18,24]:
			var v=r.points[i].p+Vector2(0,20 if t in [6,10] else 0)
			r.Motion.put(r.Motion.track(r.points[i],r.current,"p",true),t,v,"linear")
			if t==6: marks.append({"lane":lane,"t":t})
	r.clips[r.current].events=[{"t":6,"name":"tick"}]
	marks.append({"lane":Tracks.lane("event"),"t":6})
	var group=Tracks.gather(r,marks)
	expect(not Rhythm.plan(r,group,0,2).errors.is_empty(),"collision")
	expect(not Rhythm.plan(r,group,-7,1).errors.is_empty(),"boundary")
	var loop=Rhythm.plan(r,group,-7,0,true,true)
	expect(loop.errors.is_empty() and loop.moves[0].target==23,"wrap")
	editor.stage.active=1
	editor.timeline.selections=marks.duplicate(true)
	var tool=Rhythm.open(editor)
	tool.shift.value=1
	tool.stagger.value=1
	tool.move_events.button_pressed=true
	await settle()
	expect(tool.profile.series.size()==3 and tool.profile.series[1].max()>0,"speed, angle and acceleration")
	expect(not tool.profile.warnings.is_empty(),"warnings")
	tool.confirmed.emit()
	await settle()
	for i in 3: expect(Tracks.entry(r,marks[i].lane,7+i)!=null,"offset")
	expect(r.clips[r.current].events[0].t==7,"event shift")
	editor.back(editor.history,editor.future)
	expect(r.clips[r.current].events[0].t==6 and Tracks.entry(r,marks[2].lane,6)!=null,"atomic undo")

func checks():
	phase="check"
	var r=rig()
	editor.reset_doc(r)
	var scan=Quality.new()
	var g=r.geometry_all()
	scan.inspect(r,g,0)
	expect(scan.entries.is_empty(),"no false positive")
	var bad=g.duplicate(true)
	for i in bad[0].size(): bad[0][i]=Vector2(300-bad[0][i].x*0.4,bad[0][i].y)
	scan.inspect(r,bad,1)
	scan.compare_frame(r,bad,1,Bake.sample(r,1),g)
	for k in ["三角翻转","轮廓宽度变化","面积变化","取景裁切","图层角度突变","预览 / 烘焙 / 实时差异"]:
		expect(scan.entries.any(func(m):return m.kind==k),"detect "+k)
	scan.reset()
	r.clips[r.current].contacts=[{"start":0,"end":2,"weight":1.0,"ease_in":0,"ease_out":0,"displacement":Vector2.ZERO,"targets":[Vector2.ZERO],"pins":[0],"tolerance":0.25}]
	scan.movement(r,0)
	r.points[0].p=Vector2(4,0)
	scan.movement(r,1)
	scan.movement(r,2)
	scan.loop_end(r,2)
	expect(scan.entries.any(func(m):return m.kind=="循环速度差"),"loop velocity")
	expect(scan.entries.any(func(m):return m.kind=="接触漂移"),"slide")
	r.clips[r.current].erase("contacts")
	r.clips[r.current].render={"x":800,"y":0,"view_height":100,"width":128,"height":128,"start":0,"until":0,"audio":false}
	r.duplicate_clip("test")
	r.duplicate_clip("stop")
	editor.reset_doc(r)
	var d=Review.open(editor)
	while d.busy: await process_frame
	expect(d.scan.tests==111,"frames and interruptions")
	expect(d.scan.entries.any(func(m):return "打断" in m.phase),"interrupt")
	d.report.select(0)
	d.toggle()
	expect(d.marked.size()==1,"intentional")
	await d.review()
	expect(d.report.get_item_text(0).begins_with("✓"),"recheck")
	d.jump(0)
	await settle()
	expect(editor.stage.selected==0 and editor.frame==0,"navigate")
