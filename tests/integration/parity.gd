extends SceneTree
## Independent reference exports for the editable Rust player.
const Rig=preload("res://addons/anchor/rigging/rig.gd")
const Doc=preload("res://addons/anchor/core/document.gd")
const Bake=preload("res://editor/export/bake.gd")
const Motion=preload("res://addons/anchor/core/motion.gd")
const DIR="res://.local/parity/"

func track(obj,clip,prop,keys):
	var arr=Motion.track(obj,clip,prop,true)
	for item in keys: Motion.put(arr,item[0],item[1],item[2])

func fixture(mode):
	var r=Rig.new()
	r.mode=mode
	r.clips.clear()
	r.current="fold"
	r.clips[r.current]=Motion.clip(r.current,36,30)
	r.clips[r.current].events=[{"name":"begin","t":0},{"name":"end","t":36},{"name":"tap","t":27}]
	var img=Image.create(48,160,false,Image.FORMAT_RGBA8)
	img.fill(Color.DARK_ORANGE)
	r.point(Vector2.ZERO,true)
	r.point(Vector2(0,68))
	r.point(Vector2(0,150))
	r.points[1].hinge=[2,0,-132,-8]
	r.points[1].influence=1.7
	var l=r.layer("Ribbon",img,Vector2(-24,-5),[0,1,2],true)
	r.MeshTools.generate(l,11,false)
	for i in l.weights.size(): l.weights[i]=clampf(l.coords[i].y*2,0.1,1)
	l.protect=true
	l.wind=true
	l.effects=[]
	for id in r.Effects.BUILTINS:
		var fx=r.Effects.create(id)
		fx.amount=3.0
		if id=="圆形碰撞":
			fx.x=23.0
			fx.y=90.0
			fx.amount=14.0
		if id=="波浪":
			track(fx,"fold","amount",[[0,1.0,"linear"],[24,9.0,"linear"]])
			track(fx,"fold","cycles",[[0,1.0,"step"],[18,3.0,"step"]])
		l.effects.append(fx)
	img.fill(Color.HOT_PINK)
	var tip=r.layer("Tip",img,Vector2(-24,120),[2],false)
	img.fill(Color.GREEN)
	tip.assets.append(r.asset(img))
	tip.skins={"x":1,"y":0}
	r.point(Vector2(-82,-12),true)
	r.point(Vector2(-84,41))
	r.point(Vector2(-110,97))
	r.points[4].mass=2.3
	r.points[4].rail=Vector2(-84,41)
	r.points[4].axis=72
	r.points[4].hinge=[3,5,-35,70]
	r.layer("Guide",img,Vector2(-110,-25),[3,4,5],true)
	r.layer("Hidden",img,Vector2.ZERO).visible=false
	r.ensure_rest()
	var cubic=[0.15,0.9,0.45,0.95]
	track(r.points[2],r.current,"p",[[0,Vector2(15,138),cubic],[12,Vector2(190,100),"linear"],[24,Vector2(30,5),[0.1,0.7]],[36,Vector2(-92,50),"linear"]])
	track(tip,r.current,"variant",[[0,0,"step"],[14,1,"step"]])
	track(tip,r.current,"turn",[[3,-56.0,cubic],[29,28.5,"linear"]])
	track(tip,r.current,"opacity",[[0,0.25,"linear"],[36,1.0,"linear"]])
	track(tip,r.current,"magnify",[[0,1.0,cubic],[29,0.1,"linear"]])
	r.current="network"
	r.clips[r.current]=Motion.clip(r.current,24,24)
	r.ensure_rest()
	r.keys[0]=r.pose()
	r.keys[0].curve=cubic
	r.points[1].p=Vector2(-23,60)
	r.points[2].p=Vector2(-86,100)
	r.keys[24]=r.pose()
	track(r.points[5],r.current,"p",[[0,Vector2(-110,97),"linear"],[24,Vector2(-140,45),"linear"]])
	return r

func generate(mode):
	var r=fixture(mode)
	var prefix=DIR+str(mode)
	r.points[2].title="tip"
	r.points[5].parent=3
	track(r.points[5],"network","control",[
		[0,{"follow":false,"locked":false,"block":false,"world":Vector2.ZERO},"step"],
		[8,{"follow":true,"locked":true,"block":true,"world":Vector2(-112,91)},"step"],
		[12,{"follow":true,"locked":false,"block":true,"world":Vector2.ZERO},"step"]])
	track(r.points[5],"network","relative",[[0,Vector2(-28,109),"linear"],[18,Vector2(-30,102),"linear"]])
	r.clips.network.order=[{"t":5,"value":r.draw_order(0,true),"curve":"step"},{"t":16,"value":r.draw_order(0),"curve":"step"}]
	var source=Doc.encode(r)
	var f=FileAccess.open(prefix+".anchor.json",FileAccess.WRITE)
	if not f: return false
	f.store_string(source)
	f.close()
	for name in ["fold","network"]:
		var decoded=Doc.decode(source)
		if not decoded: return false
		decoded.current=name
		r.current=name
		r.sample(0)
		decoded.sample(0)
		var original=r.geometry(r.layers[0])
		var reopened=decoded.geometry(decoded.layers[0])
		for i in original.size():
			if original[i].distance_to(reopened[i])>0.001:
				print("FAIL effect changed on save at vertex ",i)
				return false
		var path=prefix+"-"+name+".motion.json"
		var out=Bake.start(decoded,path,0,-1,true)
		if not out: return false
		for i in decoded.duration:
			if not Bake.append(out,decoded,i): return false
		if not Bake.finish(out,path): return false
	return true

func _initialize():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	for mode in 3:
		if not generate(mode):
			print("FAIL parity fixture ",mode)
			quit(1)
			return
	print("PASS cross-runtime fixtures")
	quit()
