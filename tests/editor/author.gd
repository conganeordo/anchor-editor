extends "res://tests/integration/workflow.gd"
const Author=preload("res://editor/animation/author.gd")
const Tracks=preload("res://editor/animation/tracks.gd")
const Motion=preload("res://addons/anchor/core/motion.gd")
const Batch=preload("res://editor/export/batch.gd")
const Clips=preload("res://editor/animation/clips.gd")
const Bake=preload("res://editor/export/bake.gd")

func run():
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	var e=editor
	test_migration(e)
	test_stride(e)
	test_arm(e)
	var r=e.Rig.new()
	r.point(Vector2.ZERO)
	r.point(Vector2(8,0))
	r.point(Vector2(-8,0))
	r.points[1].parent=0
	for i in 3: r.points[i].title=["base","left","right"][i]
	var img=Image.create(32,32,false,Image.FORMAT_RGBA8)
	img.fill(Color.ORANGE)
	var layer=r.layer("arm",img,Vector2.ZERO,[1])
	layer.group="arms"
	r.ensure_rest()
	e.reset_doc(r)
	e.select(0)
	e.stage.active=1
	var lane=Motion.track(r.points[0],r.current,"p",true)
	Motion.put(lane,0,Vector2.ZERO,"linear")
	Motion.put(lane,20,Vector2(20,0),"linear")
	e.seek(5)
	var start=r.points[1].p
	Author.set_control(e,1,true,true,true)
	e.seek(10)
	expect(r.points[1].p==start and r.locked(1),"hold contact")
	e.seek(2)
	expect(not r.locked(1) and r.points[1].p==Vector2(10,0),"seek before lock")
	e.seek(10)
	Author.set_control(e,1,false,true,false)
	expect(not r.locked(1) and r.barrier(1) and r.points[1].p==start,"continuous release")
	e.back(e.history,e.future)
	expect(Motion.track(r.points[1],r.current,"control").size()==2,"undo release")
	e.seek(0)
	var selected=e.stage.selected
	var before=r.draw_order()
	var rows=Tracks.rows(r,0,1)
	var folded=rows.filter(func(item):return Tracks.visible(r,item,{"arms":true}))
	expect(folded.size()<rows.size() and before==r.draw_order() and selected==e.stage.selected,"group")
	e.ghost_count=3
	e.onion=true
	e.show_path=true
	e.seek(12)
	expect(e.stage.ghosts.size()==6 and e.stage.trajectory.size()==49,"multi-frame ghosts")
	e.onion=false
	e.seek(0)
	var marks=[]
	for t in [0,20]: marks.append({"lane":Tracks.lane("p",0),"t":t})
	e.timeline.selections=marks.duplicate(true)
	expect(Author.retime(e,-1.0),"reverse")
	expect(Motion.track(r.points[0],r.current,"p")[0].value==Vector2(20,0),"reversed position")
	e.back(e.history,e.future)
	e.timeline.selections=marks.duplicate(true)
	expect(Author.retime(e,0.5),"scale")
	expect(Motion.track(r.points[0],r.current,"p")[1].t==10,"halved time")
	e.back(e.history,e.future)
	var pose={"names":["base","left","right"],"p":[Vector2.ZERO,Vector2(12,5),Vector2(-12,0)],"rig":r.get_instance_id()}
	expect(Author.paste(e,pose,true,0,{"left":"right"}),"mapped pose")
	expect(r.points[2].p==Vector2(-12,5),"mirror")
	e.back(e.history,e.future)
	expect(not Author.paste(e,pose,true,0,{"left":"missing"}),"bad remap")
	var source=e.Doc.encode(r)
	var copy=e.Doc.decode(source)
	expect(copy!=null,"control round trip")
	e.reset_doc(copy)
	expect(Author.paste(e,pose,true,0,{"left":"right"}) and copy.points[2].p==Vector2(-12,5),"cross rig")
	for effect in ["波浪","头发","弹簧"]:
		copy.layers[0].title={"波浪":"旗帜","头发":"尾巴","弹簧":"悬挂物"}[effect]
		var fx=copy.Effects.create(effect)
		var amount=Motion.track(fx,copy.current,"amount",true)
		Motion.put(amount,0,0.0,"linear")
		Motion.put(amount,20,14.0,"linear")
		copy.layers[0].effects=[fx]
		var fx_lane=Tracks.rows(copy,0,1).filter(func(item):return item.prop=="fx:0:amount")[0]
		expect(Tracks.times(copy,fx_lane)==[0,20] and Tracks.entry(copy,fx_lane,20).value==14.0,"effect timeline")
		var reopened=e.Doc.decode(e.Doc.encode(copy))
		var frames=[]
		for t in 24:
			copy.sample(t)
			frames.append(copy.geometry(copy.layers[0]))
		for t in [23,4,12,0,5,22]:
			reopened.sample(t)
			expect(frames[t]==reopened.geometry(reopened.layers[0]),effect+" random access")
		for t in 24:
			var baked=Marshalls.base64_to_raw(Bake.sample(reopened,t)[0].xy).to_float32_array()
			expect(baked.size()==frames[t].size()*2,effect+" vertex count")
			for j in frames[t].size():
				expect(Vector2(baked[j*2],baked[j*2+1]).distance_to(frames[t][j])<0.0001,effect+" bake")
		reopened.sample(7)
		reopened.layers[0].effects[0].enabled=false
		expect(frames[7]!=reopened.geometry(reopened.layers[0]),effect+" animated")
	copy.layers[0].effects.append(copy.Effects.create("optional-demo"))
	var report=Batch.check(copy,{"titles":[copy.current],"markers":false,"png":true,"motion":false,"sheet":false})
	expect(str(report.notes).contains("optional-demo"),"missing plugin")
	expect(Clips.rename(copy,"new") and copy.layers[0].effects[0].tracks.has("new"),"rename")
	e.refresh()
	await settle()
	if failures.is_empty(): print("PASS control, retime, pose, group, onion, animated effects")
	quit(int(not failures.is_empty()))

func test_migration(e):
	var old={"anchor":1,"mode":0,"points":[{"fixed":false,"p":{"x":8,"y":10}}],"layers":[],"frames":[]}
	var migrated=e.Doc.decode(JSON.stringify(old))
	var text=e.Doc.encode(migrated)
	expect(JSON.parse_string(text).anchor==2 and e.Doc.decode(text).points[0].p==Vector2(8,10),"v1 migration")

func test_stride(e):
	var r=e.Rig.new()
	r.point(Vector2(-8,0))
	r.point(Vector2(8,-4))
	r.points[0].title="L"
	r.points[1].title="R"
	r.ensure_rest()
	e.reset_doc(r)
	var pose={"names":["L","R"],"rig":r.get_instance_id(),"p":r.pose().p}
	e.seek(24)
	expect(Author.paste(e,pose,true,0,{"L":"R","R":"L"}),"second half")
	expect(r.points[0].p==Vector2(-8,-4) and r.points[1].p==Vector2(8,0),"right contact")
	e.seek(48)
	expect(Author.paste(e,pose,false,0,{}),"stride end")
	expect(Clips.differences(r).is_empty() and r.points[0].p.y==0,"left contact and loop")
	e.back(e.history,e.future)
	expect(Motion.track(r.points[1],r.current,"p").size()==2,"batch undo")

func test_arm(e):
	var r=e.Rig.new()
	for x in [0,10,20,40]: r.point(Vector2(x,0))
	r.points[2].parent=1
	var image=Image.create(24,8,false,Image.FORMAT_RGBA8)
	image.fill(Color.BLUE)
	r.layer("arm",image,Vector2.ZERO,[0,1,2],true)
	r.ensure_rest()
	var lane=Motion.track(r.points[2],r.current,"relative",true)
	Motion.put(lane,0,Vector2(10,0),"linear")
	e.reset_doc(r)
	e.seek(4)
	var before=r.points[2].p
	e.set_parent_pin(0,[3],2)
	e.seek(4)
	expect(r.points[2].p==before and lane[0].value==Vector2(-20,0),"arm reparent")
	Author.set_control(e,2,true,true,true)
	e.seek(9)
	r.control_targets({0:Vector2(4,5)})
	expect(r.points[2].p==before,"mechanical contact")
	e.set_parent_pin(0,[-1],2)
	expect(e.Doc.decode(e.Doc.encode(r))!=null,"detach and reload")
