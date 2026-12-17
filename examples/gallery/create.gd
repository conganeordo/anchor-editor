extends SceneTree
const Rig=preload("res://addons/anchor/rigging/rig.gd")
const Doc=preload("res://addons/anchor/core/document.gd")
const Art=preload("res://examples/demo.gd")
const Motion=Rig.Motion
var failures=[]

func pin(r,name,p,parent=-1,block=false):
	var id=r.point(p)
	r.points[id].title=name
	if parent>=0: r.points[id].parent=parent
	if block: r.points[id].block=true
	return id

func clip(r,name,length):
	r.current=name
	r.clips[name]=Motion.clip(name,length,24)
	r.clips[name].events=[{"t":0,"name":name+".enter"},{"t":length/2,"name":name+".mid"},{"t":length,"name":name+".end"}]
	r.ensure_rest()

func key(r,t):
	r.keys[t]=r.pose()

func segment(r,a,b,name,color):
	var p=r.points[a].p
	var q=r.points[b].p
	var o=p.min(q)-Vector2(11,11)
	var path='<path d="M%f %f L%f %f" stroke-linecap="round"'%[p.x-o.x,p.y-o.y,q.x-o.x,q.y-o.y]
	Art.piece(r,name,int(absf(q.x-p.x))+23,int(absf(q.y-p.y))+23,path+' stroke-width="18"/>'+path+' stroke="'+color+'" stroke-width="10"/>',o.x,o.y,[a,b])

func spider():
	var r=Rig.new()
	r.clips.clear()
	pin(r,"Body",Vector2.ZERO,-1,true)
	for side in [-1,1]:
		for j in 4:
			var tag=("L" if side<0 else "R")+str(j+1)
			var a=pin(r,tag+" root",Vector2(side*31,j*13-22),0,true)
			var b=pin(r,tag+" bend",Vector2(side*(78+14*j),-65+j*25),a)
			var c=pin(r,tag+" tip",Vector2(side*(110+15*j),54+12*j),b)
			segment(r,a,b,tag+" inner","#7786d7")
			segment(r,b,c,tag+" outer","#57d6d4")
	Art.piece(r,"Scout",126,110,'<rect x="5" y="5" width="116" height="100" rx="48" fill="#818cec"/><rect x="14" y="29" width="98" height="53" rx="25" fill="#213455"/><path d="M42 48v14M84 48v14" stroke="#80fff0" stroke-linecap="round" stroke-width="10"/><circle cx="63" cy="93" r="6" fill="#ffbe65"/>',-63,-55,[0])
	var rest=r.pose()
	for name in ["idle","run"]:
		r.restore(rest)
		var n=48 if name=="idle" else 24
		clip(r,name,n)
		for t in range(0,n+1,3):
			r.restore(rest)
			var u=TAU*t/n
			r.solve(0,Vector2(0,-5*sin(u if name=="idle" else 2*u)))
			for j in 8:
				var phase=u+PI*((j+j/4)%2)
				var offset=Vector2.ZERO if name=="idle" else Vector2(13*cos(phase),-19*maxf(0,sin(phase)))
				r.solve(3+j*3,rest.p[3+j*3]+offset)
			key(r,t)
	r.current="idle"
	r.sample(0)
	var before=r.pose().p
	for j in 8:
		r.restore(rest)
		r.solve(3+j*3,before[3+j*3]+Vector2(0,-18))
		for i in before.size():
			if i not in [2+j*3,3+j*3] and before[i].distance_to(r.points[i].p)>0.01: failures.append("isolation")
	r.restore(rest)
	r.solve(0,Vector2(8,6))
	for i in before.size():
		if (before[i]+Vector2(8,6)).distance_to(r.points[i].p)>0.01: failures.append("follow")
	return r

func chest():
	var r=Rig.new()
	r.clips.clear()
	var h=pin(r,"Hinge",Vector2(-95,-12),-1,true)
	Art.piece(r,"Coffer",210,108,'<rect x="5" y="5" width="200" height="98" rx="12" fill="#b35936"/><path d="M8 34H201M8 69H201"/><path d="M24 6h19v96H24zM167 6h19v96h-19z" fill="#ffc04e"/><rect x="87" y="8" width="36" height="38" rx="6" fill="#ffd471"/><circle cx="105" cy="25" r="5" fill="#15243a"/>',-105,-12,[])
	var lid=Art.piece(r,"Lid",210,63,'<path d="M5 58V36Q5 5 36 5H174Q205 5 205 36V58Z" fill="#df8351"/><path d="M23 58V9H44V58M166 58V9H187V58" fill="#ffd471"/><rect x="4" y="45" width="202" height="14" rx="5" fill="#ffc04e"/>',-105,-70,[h])
	lid.base_turn=0.0
	for name in ["open","close"]:
		clip(r,name,18)
		var track=Motion.track(lid,name,"turn",true)
		for t in [0,18]:
			Motion.put(track,t,-68.0 if (name=="open")==(t==18) else 0.0,[0.28,0.0,0.5,1.0])
	r.current="open"
	return r

func flag():
	var r=Rig.new()
	r.clips.clear()
	Art.piece(r,"Pole",26,238,'<rect x="8" y="18" width="10" height="216" fill="#bed2eb"/><circle cx="13" cy="13" r="10" fill="#ffcb55"/>',-126,-126,[])
	var ids=[]
	for i in 6: ids.append(pin(r,"Wave "+str(i),Vector2(-108+i*44,-45),-1,i==0))
	Art.piece(r,"Banner",220,110,'<path d="M2 2H216L180 55L216 108H2Z" fill="#ed5660"/><path d="M8 10H198M8 100H198" stroke="#ffbf61"/><path d="M91 19L103 43L130 55L103 67L91 91L79 67L52 55L79 43Z" fill="#ffe3a4"/>',-108,-100,ids,true)
	r.mode=2
	var rest=r.pose()
	for name in ["breeze","gust"]:
		r.restore(rest)
		clip(r,name,36)
		for t in range(0,37,3):
			for i in 6:
				r.points[i].p.y=-45+sin(TAU*t/36-i*1.1)*i*(2 if name=="breeze" else 6)
			key(r,t)
	r.current="breeze"
	return r

func _initialize():
	var samples={"spider":spider(),"chest":chest(),"flag":flag()}
	for name in samples:
		var r=samples[name]
		r.sample(0)
		var f=FileAccess.open("res://examples/gallery/"+name+".anchor.json",FileAccess.WRITE)
		f.store_string(Doc.encode(r))
		f.close()
		var copy=Doc.decode(FileAccess.get_file_as_string("res://examples/gallery/"+name+".anchor.json"))
		for clip_name in r.clips:
			r.current=clip_name
			copy.current=clip_name
			for t in range(r.duration+1):
				r.sample(t)
				copy.sample(t)
				for i in r.layers.size():
					var l=r.layers[i]
					var other=copy.layers[i]
					if l.ids!=other.ids or l.assets[l.variant].png!=other.assets[other.variant].png: failures.append(name)
					var a=r.geometry(l)
					var b=copy.geometry(other)
					for j in a.size():
						if a[j].distance_to(b[j])>0.01: failures.append(name)
		print(name," ",r.points.size()," pins / ",r.layers.size()," layers")
	print("PASS gallery roundtrip" if failures.is_empty() else "FAIL "+str(failures.size()))
	quit(0 if failures.is_empty() else 1)
