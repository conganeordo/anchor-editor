extends "res://tests/editor/surfaces.gd"
const Surface=preload("res://editor/rigging/surface_dialog.gd")
const Checker=preload("res://editor/rigging/interface_check.gd")
const Cut=preload("res://addons/anchor/rendering/cut.gd")

func run():
	DirAccess.make_dir_recursive_absolute(output)
	editor=load("res://editor/main.tscn").instantiate()
	root.add_child(editor)
	await settle()
	var r=editor.Rig.new()
	for p in [Vector2(0,-80),Vector2.ZERO,Vector2(0,80),Vector2(0,-40)]: r.point(p)
	r.clips[r.current].length=12
	var hose=slab(r,"hose",Vector2(-12,-80),[0,1])
	var cover=slab(r,"cover",Vector2(-12,0),[1,2])
	var plate=slab(r,"plate",Vector2(-12,-80),[0])
	var gasket=slab(r,"gasket",Vector2(-12,-80),[0])
	editor.reset_doc(r)
	editor.select(0)
	editor.stage.multi=[0,1,2]
	var d=Surface.open(editor)
	d.kind.select(1)
	d.refresh(1)
	d.params.from.value=0
	d.params.to.value=1.25
	d.confirmed.emit()
	await settle()
	expect(hose.has("strip"),"strip binding")
	cover.strip={"pins":[0,1,2],"from":0.75,"to":2,"round":0.8}
	for i in [2,3]:
		editor.select(i)
		d=Surface.open(editor)
		d.pickers[0].select(3)
		d.params.radius.value=30
		d.params.gain.value=0.5
		d.confirmed.emit()
		await settle()
	editor.select(1)
	d=Surface.open(editor)
	d.kind.select(2)
	d.edge=[0,2]
	d.confirmed.emit()
	await settle()
	expect(cover.has("cut"),"mask")
	editor.back(editor.history,editor.future)
	expect(not editor.r.layers[1].has("cut"),"mask undo")
	editor.back(editor.future,editor.history)
	r=editor.r
	hose=r.layers[0]
	cover=r.layers[1]
	plate=r.layers[2]
	gasket=r.layers[3]
	r.keys[0]=r.pose()
	r.keys[6]=r.pose()
	r.keys[6].p[2]=Vector2(80,0)
	r.keys[6].p[3]+=Vector2(10,0)
	r.keys[12]=r.keys[0].duplicate(true)
	r.sample(6)
	var g=r.geometry_all()
	var mid=plate.coords.find(Vector2(0.5,0.5))
	expect(absf(g[2][mid].x-5)<0.01 and g[3][mid]==g[2][mid],"two surfaces share one local driver")
	expect(absf(g[2][0].x+12)<0.01,"outside radius")
	expect(metrics(hose,g[0])[0]==0 and metrics(cover,g[1])[0]==0,"round bend")
	expect(absf(g[0][0].distance_to(g[0][1])-24)<0.01,"preserve cross section")
	var clip=Cut.clipped(cover.tris,g[1],cover.coords,cover.cut)
	expect(not clip[0].is_empty(),"visible mask")
	for v in clip[1]: expect((g[1][2]-g[1][0]).cross(v-g[1][0])>= -0.01,"cut positive")
	var audit=Checker.new()
	var a=g[2][mid]-Vector2(6,0)
	var b=a+Vector2(12,0)
	var box=Rect2(a-Vector2(0,2),Vector2(12,4))
	expect(audit.bridge(plate,g[2],gasket,g[3],a,b,3,box)==1.0,"continuous span")
	var img=audit.images[gasket.assets[0].tex]
	for y in img.get_height(): img.set_pixel(12,y,Color.TRANSPARENT)
	expect(audit.bridge(plate,g[2],gasket,g[3],a,b,3,box)<0.7,"single column gap")
	var json=editor.Doc.encode(r)
	var twin=editor.Doc.decode(json)
	twin.sample(6)
	expect(twin.geometry_all()==g,"reopen")
	var file=output+"/deformation.motion.json"
	FileAccess.open(output+"/deformation.anchor.json",FileAccess.WRITE).store_string(json)
	var stream=Bake.start(twin,file)
	for t in 12: expect(Bake.append(stream,twin,t),"bake")
	expect(Bake.finish(stream,file),"finish")
	var invalid=JSON.parse_string(json)
	invalid.layers[0].strip.pins[1]=0
	expect(editor.Doc.decode(JSON.stringify(invalid))==null,"duplicate control")
	await terminal_case()
	if failures.is_empty(): print("PASS continuous deformation, mask, local fields and pixel coverage")
	quit(int(not failures.is_empty()))

func terminal_case():
	var r=editor.Rig.new()
	r.mode=2
	for p in [Vector2(12,0),Vector2(12,30),Vector2(12,60),Vector2(18,78),Vector2(6,78)]: r.point(p)
	var img=Image.create(24,90,false,Image.FORMAT_RGBA8)
	img.fill(Color.GOLD)
	var l=r.layer("hose",img,Vector2.ZERO,[0,1,2,3,4],true)
	r.MeshTools.generate(l,24,false)
	r.clips[r.current].length=12
	r.ensure_rest()
	editor.reset_doc(r)
	editor.select(0)
	editor.stage.multi=[0,1,2]
	var d=Surface.open(editor)
	d.kind.select(1)
	d.refresh(1)
	d.params.from.value=0
	d.terminal.button_pressed=true
	d.confirmed.emit()
	await settle()
	expect(l.strip.terminal,"integrated nozzle")
	r.keys[0]=r.pose()
	r.keys[6]=r.pose()
	r.keys[6].p[1]+=Vector2(8,0)
	r.keys[8]=r.keys[6].duplicate(true)
	for i in [3,4]:
		var pivot=r.keys[8].p[2]
		r.keys[8].p[i]=pivot+(r.keys[8].p[i]-pivot).rotated(0.4)
	r.keys[12]=r.keys[0].duplicate(true)
	r.sample(6)
	var g=r.geometry_all()[0]
	expect(metrics(l,g)[0]==0,"bend without inversion")
	expect(absf(g[2].distance_to(g[3])-24)<0.01 and g[2].distance_to(Vector2(24,90))<0.01,"rigid end")
	var json=editor.Doc.encode(r)
	var twin=editor.Doc.decode(json)
	twin.sample(6)
	expect(twin.geometry_all()[0]==g,"terminal reopen")
	var invalid=JSON.parse_string(json)
	twin.sample(8)
	var tip=twin.geometry_all()[0]
	var target=Vector2(12,60)+Vector2(12,30).rotated(0.4)
	expect(tip[2].distance_to(target)<0.01 and metrics(l,tip)[0]==0,"nozzle follows direction pins")
	invalid.layers[0].strip.pins[2]=99
	expect(editor.Doc.decode(JSON.stringify(invalid))==null,"invalid pivot")
