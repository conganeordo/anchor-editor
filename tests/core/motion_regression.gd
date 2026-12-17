extends SceneTree
## An independent 32 x 240 bitmap. No demo scene, named limbs or preset animation.
const Rig=preload("res://addons/anchor/rigging/rig.gd")
const Doc=preload("res://addons/anchor/core/document.gd")
var failures=[]

func expect(condition,context):
	if not condition: failures.append(context)

func fixture():
	var r=Rig.new()
	var img=Image.create(32,240,false,Image.FORMAT_RGBA8)
	img.fill(Color("ea942f"))
	r.point(Vector2.ZERO,true)
	r.point(Vector2(0,110))
	r.point(Vector2(0,220))
	var l=r.layer("Manche",img,Vector2(-16,-10),[0,1,2],true)
	img.fill(Color("248999"))
	l.assets.append(r.asset(img))
	return r

func trajectory():
	var r=fixture()
	var target=Vector2(117,34)
	var arr=r.Motion.track(r.points[2],r.current,"p",true)
	r.Motion.put(arr,0,r.points[2].p,"linear")
	r.Motion.put(arr,24,target,"linear")
	var doc=Doc.encode(r)
	var direct=Doc.decode(doc)
	direct.sample(24)
	var error=direct.points[2].p.distance_to(target)
	expect(error<0.01,"Wrist missed authored target by %.6f px"%error)
	var baseline=[]
	for i in 49:
		r.sample(i)
		baseline.append(r.pose().p)
	var drift=baseline[24][2].distance_to(direct.points[2].p)
	expect(drift<0.001,"Direct and sequential playback differ by %.6f px"%drift)
	r=Doc.decode(Doc.encode(r))
	var worst=0.0
	for k in 101:
		var i=(k*71)%49
		r.sample(i)
		for j in 3:
			worst=maxf(worst,r.points[j].p.distance_to(baseline[i][j]))
	expect(worst<0.01,"Random access after save/reopen differs by %.6f px"%worst)
	print("Wrist error %.6f | direct vs forward %.6f | reopened random access %.6f"%[error,drift,worst])

func isolation():
	var r=fixture()
	var first=r.current
	r.duplicate_clip("night")
	r.Motion.put(r.Motion.track(r.layers[0],r.current,"variant",true),0,1,"step")
	r.sample(0)
	expect(r.layers[0].variant==1,"New clip ignored texture")
	r=Doc.decode(Doc.encode(r))
	r.current=first
	r.sample(0)
	expect(r.layers[0].variant==0,"New clip texture leaked into original")
	var named=fixture()
	named.layers[0].skins={"x":0,"y":1}
	var reopened=Doc.decode(Doc.encode(named))
	expect(reopened!=null,"Skin names x/y caused a file that won't open")

func _initialize():
	trajectory()
	isolation()
	for f in failures: print("FAIL ",f)
	if failures.is_empty(): print("PASS deterministic motion and isolated clips")
	quit(1 if not failures.is_empty() else 0)
