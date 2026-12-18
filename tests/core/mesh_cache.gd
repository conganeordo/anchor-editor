extends SceneTree
const Demo=preload("res://examples/demo.gd")
const Stage=preload("res://addons/anchor/rendering/stage.gd")
var errors=[]

func check(ok,label):
	if not ok: errors.append(label)

func _initialize():
	var r=Demo.make()
	var l=r.layers[1]
	var original=r.geometry(l)
	var core=r.native.core
	check(core.get_class()=="AnchorCore","GDExtension instance")
	check(core.compile_project("{")!="","malformed project")
	check(r.geometry(l)==original,"failed load replaced valid project")
	check(not core.set_overlays("invalid"),"invalid overlay payload")
	var events='[{"t":0,"name":"start"},{"t":10,"name":"end"}]'
	var tick=core.advance_clock(events,9,11,10,true)
	check(tick.frame==1 and not tick.finished and tick.events.size()==2,"loop seam")
	tick=core.advance_clock(events,1,-1,10,false)
	check(tick.finished and tick.frame==0 and Array(tick.events)==["start"],"reverse stop")
	var edited=r.geometry(l)
	edited[0]+=Vector2.RIGHT
	check(r.geometry(l)==original,"cached vertices leaked to caller")
	r.points[l.ids[1]].p+=Vector2(18,10)
	var bent=r.geometry(l)
	check(bent!=original,"pose")
	l.local[1]+=Vector2(1,-1)
	var rebound=r.geometry(l)
	check(rebound!=bent,"local bind")
	r.points[l.ids[0]].influence=0.5
	var weighted=r.geometry(l)
	check(weighted!=rebound,"influence")
	r.mode=2
	var stretched=r.geometry(l)
	check(stretched!=weighted,"stretch")
	r.native.clear()
	check(stretched==r.geometry(l),"cold mesh")
	var scarf=r.geometry(r.layers[0])
	r.cursor+=7
	check(scarf!=r.geometry(r.layers[0]),"wind clock")
	var stage=Stage.new()
	stage.rig=r
	stage.refresh()
	stage.begin_update()
	stage.begin_update()
	r.points[l.ids[1]].p+=Vector2(4,0)
	stage.refresh()
	stage.end_update()
	check(stage.geo[1]==stretched,"inner update")
	stage.end_update()
	check(stage.geo[1]!=stretched and stage.geo[1]==r.geometry(l),"final update")
	stage.free()
	if errors.is_empty(): print("PASS mesh invalidation and batched updates")
	else: print("FAIL ",errors)
	quit(int(not errors.is_empty()))
