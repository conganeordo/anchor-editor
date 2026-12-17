extends SceneTree
# Controlled two-link sweeps. Compare against reachable radii, not a second solver.
const Rig=preload("res://addons/anchor/rigging/rig.gd")
var examples=[]
var errors={}
var worst={}
var count=0

func measure(name,delta,tolerance,context):
	worst[name]=maxf(worst.get(name,0.0),delta)
	if not is_finite(delta) or delta>tolerance:
		errors[name]=errors.get(name,0)+1
		if examples.size()<6: examples.append("%s %.4f at %s"%[name,delta,context])

func build(a,b,soft):
	var r=Rig.new()
	var root=Vector2(12.5,-4)
	r.point(root,true)
	r.point(root+Vector2(a,0))
	r.point(root+Vector2(a+b,0))
	# Deliberately use only the constraint data, without a demo or texture.
	if soft:
		r.layers=[{"ids":[0,1,2],"local":[Vector2.ZERO,Vector2(a,0),Vector2(a+b,0)],"soft":true,"variant":0}]
	else:
		r.layers=[{"ids":[2,1],"local":[Vector2(0,b),Vector2.ZERO],"soft":false,"variant":0},
			{"ids":[0,1],"local":[Vector2.ZERO,Vector2(a,0)],"soft":false,"variant":0}]
	return r

func sweep(a,b,soft,lo,hi,mode,method,reverse):
	var r=build(a,b,soft)
	r.mode=mode
	if lo>-180 or hi<180:
		r.points[1].hinge=[2,0,-hi,-lo] if reverse else [0,2,lo,hi]
	var max_turn=maxf(absf(lo),absf(hi))
	var min_turn=0.0 if lo<=0 and hi>=0 else minf(absf(lo),absf(hi))
	var min_reach=sqrt(maxf(0.0,a*a+b*b+2.0*a*b*cos(deg_to_rad(max_turn))))
	var max_reach=sqrt(maxf(0.0,a*a+b*b+2.0*a*b*cos(deg_to_rad(min_turn))))
	var root=r.points[0].p
	var rest=r.pose()
	for ratio in [0.0,0.02,0.23,0.48,0.87,0.999,1.0,1.1,1.8]:
		for turn in [0,23,76,90,155,180,-130,-45]:
			r.restore(rest)
			var d=(a+b)*ratio
			var ray=Vector2.from_angle(deg_to_rad(turn))
			var target=root+ray*d
			var reach=clampf(d,min_reach,max_reach)
			var want=root+ray*reach if mode==0 else target
			if method==0: r.solve(2,target)
			else: r.apply_targets({2:target})
			var p=r.pose().p
			var note=[a,b,soft,lo,hi,mode,method,turn,ratio]
			count+=1
			if mode!=1: measure("root",p[0].distance_to(root),0.0001,note)
			if mode!=2:
				measure("length",absf(p[0].distance_to(p[1])-a),0.015,note)
				measure("length",absf(p[1].distance_to(p[2])-b),0.015,note)
			if mode==0 and d==0: measure("reach",absf(p[2].distance_to(root)-reach),0.015,note)
			else: measure("target",p[2].distance_to(want),0.015,note)
			if max_turn<180 and d>0.01:
				var angle=rad_to_deg((p[1]-p[0]).angle_to(p[2]-p[1]))
				measure("hinge",absf(angle-clampf(angle,lo,hi)),0.03,note)

func _initialize():
	for dims in [[110.0,110.0],[140.0,62.0],[28.0,120.0]]:
		for limits in [[-180,180],[-130,0],[12,115],[-45,135]]:
			for mode in 3:
				for method in 2:
					sweep(dims[0],dims[1],method==1,limits[0],limits[1],mode,method,method==0)
	for example in examples: print("FAIL ",example)
	print("%d limb poses | max errors "%count,worst," | violations ",errors)
	if errors.is_empty(): print("PASS drag and animated reach, lengths and signed hinges")
	quit(1 if not errors.is_empty() else 0)
