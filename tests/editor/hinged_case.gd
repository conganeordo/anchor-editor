extends "res://tests/integration/workflow.gd"
const Attach=preload("res://editor/rigging/attachment.gd")
const Contacts=preload("res://editor/animation/contacts.gd")
const Bake=preload("res://editor/export/bake.gd")

func plate(w,h,color):
	var img=Image.create(w,h,false,Image.FORMAT_RGBA8)
	img.fill(Color("302d45"))
	img.fill_rect(Rect2i(2,2,w-4,h-4),Color(color))
	return img

func run():
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	DirAccess.make_dir_recursive_absolute(output)
	var r=editor.Rig.new()
	for p in [Vector2(-80,58),Vector2(80,58),Vector2(-80,0),Vector2(80,0),Vector2(-15,-37),Vector2(15,-37)]:
		var k=r.point(p)
		r.points[k].title=["base A","base B","hinge","lid","handle A","handle B"][k]
	r.points[2].block=true
	var a=r.layer("Base",plate(160,58,"945534"),Vector2(-80,0),[0,1])
	var b=r.layer("Rim",plate(160,12,"dca457"),Vector2(-80,-12),[2])
	r.layer("Lid",plate(160,28,"ba6f44"),Vector2(-80,-28),[2,3])
	var grip=r.layer("Grip",plate(38,16,"ffd976"),Vector2(-19,-43),[4,5])
	grip.assets.append(r.asset(plate(38,16,"95caf2")))
	for l in [a,b,grip]: r.MeshTools.generate(l,4,false)
	a.seams=[{"other":1,"edge":[0,1],"paired":[3,2],"radius":12,"width":1,"limit":1,"overlap":0}]
	var weights=[]
	weights.resize(grip.coords.size())
	weights.fill(1.0)
	grip.material={"stiffness":weights,"area":weights.duplicate()}
	r.keys[0]=r.pose()
	r.keys[24]=r.pose()
	r.keys[24].p[3]=r.points[2].p+Vector2(160,0).rotated(-1.4)
	r.keys[24].v[3]=1
	r.keys[48]=r.pose()
	editor.reset_doc(r)
	var f={"translation":1,"rotation":1,"scale":0,"angle":0,"min_angle":-180,"max_angle":180}
	for k in [4,5]:
		expect(Attach.configure(editor,k,2,3,f,false)=="","hinge binding")
	expect(Contacts.put(editor,-1,Contacts.build(r,[0,1],0,48,0,0,Vector2.ZERO,1,0.01))=="","base contact")
	var reference=Image.create(160,86,false,Image.FORMAT_RGBA8)
	reference.blit_rect(a.assets[0].tex.get_image(),Rect2i(0,0,160,58),Vector2i(0,28))
	reference.blit_rect(r.layers[2].assets[0].tex.get_image(),Rect2i(0,0,160,28),Vector2i.ZERO)
	var png=output.path_join("case.png")
	reference.save_png(png)
	var ref=editor.reference
	ref.load_picture(png)
	ref.state.merge({"y":15.0,"baseline":58.0,"height":86.0,"column":-80.0,"locked":true},true)
	ref.apply()
	var path=output.path_join("case.anchor.json")
	editor.file_action("save",path)
	editor.file_action("open",path)
	r=editor.r
	expect(ref.state.locked and ref.state.column==r.points[2].p.x,"hinge alignment")
	var view=ref.picture.position-Vector2(reference.get_size())/2
	expect(view+Vector2(0,28)==r.points[2].p and view+Vector2(160,28)==r.points[3].p,"lid reference")
	await settle()
	await screenshot("case-reference")
	var motion=output.path_join("case.motion.json")
	var stream=Bake.start(r,motion,0,-1,true)
	for t in r.duration:
		editor.seek(t)
		var dir=r.points[3].p-r.points[2].p
		var grip_dir=r.points[5].p-r.points[4].p
		expect(absf(dir.angle_to(grip_dir))<0.0001 and absf(grip_dir.length()-30)<0.01,"rigid handle")
		expect(r.layers[3].variant==int(t>=24),"swapped grip")
		expect(r.points[1].p.distance_to(Vector2(80,58))<0.001,"stable base")
		var metrics=editor.stage.geo[3]
		expect(absf(metrics[0].distance_to(metrics[1])-38)<0.001,"handle width")
		expect(Bake.append(stream,r,t),"baked")
	expect(Bake.finish(stream,motion),"saved motion")
	if failures.is_empty(): print("PASS hinged case")
	quit(int(not failures.is_empty()))
