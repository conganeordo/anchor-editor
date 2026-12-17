extends SceneTree
## Generates a two-clip, editable foot-control lesson using the original Anchor artwork.
## Run from the Anchor source with --script res://examples/steps/create.gd
const Doc=preload("res://addons/anchor/core/document.gd")
const Demo=preload("res://examples/demo.gd")
const Bake=preload("res://editor/export/bake.gd")
const Motion=preload("res://addons/anchor/core/motion.gd")
const folder="res://.local/workflow/"
const L="抬左脚 · 换鞋"
const R="抬右脚 · 换鞋"
var errors=[]

func check(ok,reason):
	if not ok and reason not in errors: errors.append(reason)

func add_keys(obj,clip,prop,rows):
	var track=Motion.track(obj,clip,prop,true)
	for row in rows:
		Motion.put(track,row[0],row[1],"step" if prop=="variant" else [0.33,0.0,0.67,1.0])

func animate(r,clip,side,ankle,shoe):
	r.current=clip
	r.clips[clip]=Motion.clip(clip,48,24)
	r.ensure_rest()
	# Lift the arms clear of the stepping leg and demonstrate flexible layers.
	var start=r.pose()
	r.keys[0]=start.duplicate(true)
	r.keys[48]=start.duplicate(true)
	r.solve(ankle+3,Vector2(174*side,-71))
	r.solve(17-ankle,Vector2(-164*side,8))
	r.keys[19]=r.pose()
	r.keys[27]=r.pose()
	for pose in r.keys.values(): pose.curve=[0.35,0.0,0.65,1.0]
	r.restore(start)
	var foot=r.points[ankle]
	add_keys(foot,clip,"p",[
		[0,Vector2(45*side,177)],
		[5,Vector2(56*side,170)],
		[13,Vector2(61*side,131)],
		[21,Vector2(116*side,90)],
		[26,Vector2(120*side,94)],
		[34,Vector2(80*side,133)],
		[41,Vector2(48*side,177)],
		[48,Vector2(45*side,177)]])
	add_keys(r.layers[shoe],clip,"turn",[[0,0.0],[7,11.0*side],[21,-22.0*side],[27,-19.0*side],[38,8.0*side],[41,0.0],[48,0.0]])
	add_keys(r.layers[shoe],clip,"variant",[[0,0],[12,1],[40,0],[48,0]])
	r.clips[clip].events=[{"name":"lift","t":5},{"name":"swap","t":12},{"name":"contact","t":41}]

func _initialize():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var r=Demo.make()
	r.clips.clear()
	r.mode=0
	for j in [2,8]:
		var side="左" if j==2 else "右"
		for i in 3: r.points[j+i].title=side+["髋","膝","踝 · 拖这里"][i]
		var shoe=r.layers[4 if j==2 else 8]
		shoe.asset_names=["橘色","薄荷绿"]
		shoe.skins={"橘色":0,"薄荷绿":1}
	r.points[0].title="身体 · 拖动整体"
	r.points[1].title="腰"
	animate(r,L,-1,4,4)
	animate(r,R,1,10,8)
	r.current=L
	r.sample(0)
	var file=FileAccess.open(folder+"Steps.anchor.json",FileAccess.WRITE)
	file.store_string(Doc.encode(r))
	file.close()
	r=Doc.decode(FileAccess.get_file_as_string(folder+"Steps.anchor.json"))
	if r==null:
		print("FAIL cannot read Steps")
		quit(1)
		return
	var body=r.geometry(r.layers[9])
	var max_drift=0.0
	var max_reach=0.0
	var max_length=0.0
	for title in [L,R]:
		var ankle=4 if title==L else 10
		var shoe=4 if title==L else 8
		r.current=title
		var track=Motion.track(r.points[ankle],title,"p")
		var path=folder+("Left" if title==L else "Right")+".motion.json"
		var out=Bake.start(r,path)
		for t in 48:
			check(Bake.append(out,r,t),"append")
			var geo=r.geometry(r.layers[9])
			for i in body.size(): max_drift=maxf(max_drift,geo[i].distance_to(body[i]))
			max_reach=maxf(max_reach,r.points[ankle].p.distance_to(Motion.sample(track,t)))
			check(r.layers[shoe].variant==(1 if t>=12 and t<40 else 0),"shoe key")
			check(r.layers[12-shoe].variant==0,"other shoe")
			for i in [shoe-2,shoe-1]:
				var l=r.layers[i]
				var actual=r.points[l.ids[0]].p.distance_to(r.points[l.ids[1]].p)
				max_length=maxf(max_length,absf(actual-l.local[0].distance_to(l.local[1])))
		check(Bake.finish(out,path),"finish")
	print("96 frames, torso drift ",max_drift," ankle error ",max_reach," leg segment error ",max_length)
	check(max_drift<0.001 and max_reach<0.001 and max_length<0.001,"geometry")
	for failure in errors: print("FAIL ",failure)
	if errors.is_empty(): print("PASS two editable clips with foot controls and stepped shoe changes")
	quit(0 if errors.is_empty() else 1)
