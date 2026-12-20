extends "res://tests/integration/workflow.gd"
const Contacts=preload("res://editor/animation/contacts.gd")
const Clips=preload("res://editor/animation/clips.gd")

func run():
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	var r=editor.Rig.new()
	r.mode=2
	var img=Image.create(12,48,false,Image.FORMAT_RGBA8)
	img.fill(Color.MEDIUM_PURPLE)
	for k in 8:
		var top=r.point(Vector2(k*24,0))
		var end=r.point(Vector2(k*24,48))
		r.layer("link %d"%k,img,r.points[top].p-Vector2(6,0),[top,end],true)
	r.clips[r.current].length=24
	r.keys[0]=r.pose()
	r.keys[24]=r.pose()
	for id in r.points.size(): r.keys[24].p[id]+=Vector2(24,-12)
	editor.reset_doc(r)
	editor.stage.active=1
	editor.seek(0)
	await key(KEY_F4)
	var dialog=editor.get_node_or_null("ContactIntervals")
	if dialog==null:
		print("FAIL contact dialog")
		quit(1)
		return
	dialog.confirmed.emit()
	await settle()
	expect(r.clips[r.current].contacts.size()==1,"create via timeline")
	editor.back(editor.history,editor.future)
	expect(not r.clips[r.current].has("contacts"),"undo interval")
	editor.back(editor.future,editor.history)
	expect(r.clips[r.current].contacts.size()==1,"redo")
	editor.back(editor.history,editor.future)
	for k in 8:
		var start=1 if k%2==0 else 12
		var c=Contacts.build(r,[2*k+1],start,start+7,1,1,Vector2(14,0),1,0.1)
		expect(Contacts.put(editor,-1,c)=="","add independent contact")
	var clip=r.clips[r.current]
	var first=clip.contacts[0]
	expect(Contacts.build(r,[1],2,10,0,0,Vector2.ZERO,1,0).is_empty(),"overlap rejected")
	for t in [3,5,14,17]:
		r.sample(t)
		var active=0
		for c in clip.contacts:
			var metrics=Contacts.error_at(r,c,t,c.displacement)
			if metrics.is_empty(): continue
			active+=1
			expect(metrics.drift.length()<0.001,"compensate world motion")
			expect(Contacts.error_at(r,c,t,Vector2.ZERO).flags.has("超差"),"detect sliding")
		expect(active==4,"alternating supports")
	for t in [9,10,11,20,21,23]:
		r.sample(t)
		for c in clip.contacts: expect(Contacts.error_at(r,c,t,c.displacement).is_empty(),"airborne")
	var base=Contacts.build(r,[0,2],0,16,0,0,Vector2(0,4),1,0.01)
	expect(Contacts.put(editor,-1,base)=="","base pair")
	r.sample(8)
	var m=Contacts.error_at(r,base,8,base.displacement)
	expect(m.drift.length()<0.001 and absf(m.angle)<0.001,"base orientation")
	r.points[0].locked=true
	r.points[0].p=Vector2(10,12)
	r.sample(8)
	expect("锁定" in Contacts.error_at(r,base,8,base.displacement).flags,"lock conflict")
	r.points[0].locked=false
	var actor=preload("res://addons/anchor/playback/anchor_player.gd").new()
	actor.playing=false
	root.add_child(actor)
	var twin=editor.Doc.decode(editor.Doc.encode(r))
	var old=twin.current
	twin.duplicate_clip("faster")
	for c in twin.clips.faster.contacts: c.displacement*=1.5
	twin.current=old
	expect(actor.install(twin),"actor with supports")
	actor.seek(4)
	expect(actor.play_contact_synced("faster",0.25),"shared support")
	expect(absf(twin.cursor-3.0)<0.001,"aligned phase")
	for i in 3:
		actor.advance(1.0/48)
		var err=Contacts.error_at(twin,twin.clips.faster.contacts[0],twin.cursor,Vector2(21,0))
		expect(err.drift.length()<0.001,"world hold through fade")
	actor.smooth_fade=true
	actor.seek(3)
	expect(actor.play_contact_synced(old,0.12),"smooth takeover")
	for k in 4:
		actor.advance(1.0/120)
		var err=Contacts.error_at(twin,twin.clips[old].contacts[0],twin.cursor,Vector2(14,0))
		expect(err.drift.length()<0.001,"smooth contact velocity")
	actor.free()
	var reopened=editor.Doc.decode(editor.Doc.encode(r))
	expect(reopened!=null,"roundtrip")
	reopened.sample(8)
	expect(reopened.points[0].p.is_equal_approx(Vector2(0,-2)),"playback")
	expect(Clips.plan(r,8,24,false).has("error"),"reject truncation")
	Clips.apply(r,Clips.plan(r,48,24,true))
	expect(clip.contacts[0].start==2 and clip.contacts[0].end==16,"retime")
	editor.PinActions.drop_point(editor,0)
	editor.seek(0)
	expect(clip.contacts.size()==8 and clip.contacts[0].pins==[0],"remove dependencies")
	expect(editor.Doc.decode(editor.Doc.encode(r))!=null,"valid after removal")
	if failures.is_empty(): print("PASS contacts")
	quit(int(not failures.is_empty()))
