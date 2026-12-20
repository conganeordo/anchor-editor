extends "res://tests/integration/workflow.gd"
const Attachment=preload("res://editor/rigging/attachment.gd")

func run():
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	var r=editor.Rig.new()
	for p in [Vector2.ZERO,Vector2(10,0),Vector2(5,0),Vector2(-5,0)]: r.point(p)
	var img=Image.create(10,10,false,Image.FORMAT_RGBA8)
	img.fill(Color.GOLD)
	var handle=r.layer("handle",img,Vector2.ZERO,[2])
	img.fill(Color.BROWN)
	handle.assets.append(r.asset(img))
	editor.reset_doc(r)
	editor.stage.active=2
	Attachment.show(editor)
	await settle()
	var form=editor.find_children("*","ConfirmationDialog",false,false).back()
	form.canceled.emit()
	await settle()
	var opts={"translation":1.0,"rotation":1.0,"scale":1.0,"angle":0,"min_angle":-360,"max_angle":360}
	expect(Attachment.configure(editor,2,0,1,opts,true)=="","bind")
	var f=r.points[2].attachment
	var rest=r.clips[r.current].rest
	rest.p[0]=Vector2(4,2)
	rest.p[1]=Vector2(4,22)
	for weight in [0.0,0.5,1.0]:
		for prop in ["rotation","scale","translation"]: f[prop]=weight
		r.sample(0)
		var want=Vector2(4,2)*weight+Vector2(5,0).rotated(PI*weight/2)*(1+weight)
		expect(r.points[2].p.distance_to(want)<0.001,"inherit "+str(weight))
	rest.v[0]=1
	r.sample(0)
	expect(r.layers[0].variant==1 and r.points[2].p.is_equal_approx(Vector2(4,12)),"swap handle")
	f.max_angle=45
	r.sample(0)
	expect(is_equal_approx(r.points[2].p.x,4+sqrt(50)),"limit")
	f.max_angle=360
	rest.p[1]=rest.p[0]
	r.sample(0)
	expect(r.points[2].p.is_finite(),"coincident")
	rest.p[1]=Vector2(4,22)
	r.sample(0)
	var saved=r.points[2].p
	editor.PinActions.set_parent_pin(editor,0,[3],2)
	r.sample(0)
	expect(saved.distance_to(r.points[2].p)<0.001,"switch parent")
	expect(editor.Doc.decode(editor.Doc.encode(r))!=null,"round trip")
	r.points[1].parent=2
	expect(editor.Doc.decode(editor.Doc.encode(r))==null,"direction cycle")
	r.points[1].erase("parent")
	f.axis=Vector2.RIGHT.rotated(deg_to_rad(179))*10
	f.rotation=0.5
	f.scale=0
	rest.p[1]=rest.p[3]+Vector2.RIGHT.rotated(deg_to_rad(-179))*10
	r.sample(0)
	expect((r.points[2].p-rest.p[3]).distance_to(f.offset.rotated(deg_to_rad(1)))<0.001,"wrap")
	if failures.is_empty(): print("PASS attachment")
	quit(int(not failures.is_empty()))
