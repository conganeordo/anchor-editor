extends SceneTree
## Author the existing layered cat as an editable Anchor 2 project.
const Demo=preload("res://examples/demo.gd")
const Doc=preload("res://addons/anchor/core/document.gd")
const Motion=preload("res://addons/anchor/core/motion.gd")
const OUT="res://.local/Orbit.anchor.json"
var r
var rest

# Solve two links in the forward-bending plane, clamping unreachable feet.
func leg(p,i,foot):
	var a=rest.p[i].distance_to(rest.p[i+1])
	var b=rest.p[i+1].distance_to(rest.p[i+2])
	var dir=(foot-p[i]).normalized()
	var d=clampf(foot.distance_to(p[i]),absf(a-b)+0.1,a+b-0.1)
	# Projection on the hip-to-ankle axis, whose length is d.
	var x=(d*d+a*a-b*b)/(2*d)
	p[i+1]=p[i]+dir*x+Vector2(dir.y,-dir.x)*sqrt(maxf(0,a*a-x*x))
	p[i+2]=p[i]+dir*d

func arm(p,i,a,b):
	for j in 2:
		var length=rest.p[i+j].distance_to(rest.p[i+j+1])
		p[i+j+1]=p[i+j]+Vector2.DOWN.rotated(-deg_to_rad(a if j==0 else b))*length

func pose_at(clip,t):
	var u=float(t)/clip.length
	var phase=TAU*u
	var pose=rest.duplicate(true)
	var p=pose.p
	var delta=Vector2(0,7+4*sin(phase))
	var hands=[[-35,-9],[29,12]]
	var feet=[Vector2(-51,177),Vector2(54,177)]
	var turns=[0.0,0.0]
	var scarf=-0.35+0.1*sin(phase)
	match clip.title:
		"walk","run":
			var fast=clip.title=="run"
			var wave=cos(phase)
			# Match stance travel to the controller at 0.30 game pixels per art unit.
			var contact=0.35 if fast else 0.5
			var cycle=clip.length/float(clip.fps)
			var stride=(345 if fast else 156)*cycle*contact/(2*0.30)
			var lead=fposmod(u,0.5)
			var compression=absf(1-2*lead/contact) if lead<contact else 1.0
			delta=Vector2(0,6+46*smoothstep(0,1,compression))
			if lead>contact: delta.y-=26*pow(sin(PI*(lead-contact)/(0.5-contact)),2)
			scarf=0.08+0.13*sin(2*phase)
			for k in 2:
				var s=fposmod(u+k*0.5,1.0)
				var stance=contact
				var lift=clampf((s-stance)/(1.0-stance),0,1)

				var x=1.0-2*s/stance if s<stance else -cos(lift*PI)
				feet[k]=Vector2((k*2-1)*32+stride*x,177-(84 if fast else 45)*sin(PI*lift))
				turns[k]=(32 if fast else 18)*sin(TAU*lift)
			var swing=wave*(54 if fast else 35)
			hands=[[-25-swing,22-swing],[8+swing,56+swing]]
		"combat":
			var wind=smoothstep(0,0.24,u)-smoothstep(0.24,0.39,u)
			var hit=smoothstep(0.23,0.39,u)-smoothstep(0.51,0.95,u)
			delta=Vector2(-26*wind+36*hit,7+24*wind+20*hit)
			hands=[[-35+36*wind-34*hit,-9+100*wind-29*hit],[29-81*wind+58*hit,12+105*wind+86*hit]]
			scarf+=0.5*hit
		"jump":
			delta=Vector2(0,7-14*sin(PI*u))
			feet=[Vector2(-101,139+28*u),Vector2(88,83+79*u)]
			hands=[[-69,-80],[104,141-88*u]]
			turns=[25,-22]
			scarf=0.5*u
	for i in [0,1,2,5,8,11,16]: p[i]+=delta
	p[16]=p[0]+Vector2.UP.rotated(0.045*sin(phase)+delta.x*0.003)*87
	for k in 2:
		leg(p,2+6*k,feet[k])
		arm(p,5+6*k,hands[k][0],hands[k][1])
		if clip.title in ["walk","run","jump"]:
			Motion.put(Motion.track(r.layers[4+k*4],clip.title,"turn",true),t,turns[k],"linear")
		if clip.title!="jump":
			Motion.put(Motion.track(r.points[4+6*k],clip.title,"p",true),t,p[4+6*k],"linear")
	for i in [14,15]:
		var j=r.points[i].parent
		p[i]=p[j]+Vector2.LEFT.rotated(scarf+0.15*sin(phase-i))*rest.p[i].distance_to(rest.p[j])
	return pose

func _initialize():
	r=Demo.make()
	for shoe in [4,8]: r.layers[shoe].base_turn=0.0
	rest=r.pose()
	r.clips.clear()
	for name in ["idle","walk","run","combat","jump"]:
		var c=Motion.clip(name,{"idle":60,"walk":24,"run":20,"combat":18,"jump":22}[name],40 if name=="run" else 30)
		r.current=name
		r.clips[name]=c
		c.rest=rest.duplicate(true)
		c.order=[{"t":0,"value":[0,1,2,3,4,6,7,8,9,5,10],"curve":"step"}]
		for t in c.length+1: c.keys[t]=pose_at(c,t)
		if name in ["walk","run"]: c.events=[{"t":0,"name":"step"},{"t":c.length/2,"name":"step"}]
		if name=="combat": c.events=[{"t":7,"name":"strike"}]
		# Keep ankle contact corners exact while removing redundant poses.
		var simplify=preload("res://editor/animation/simplify.gd")
		var changes=simplify.plan(r,0.65,0.6)
		simplify.apply(r,changes)
		print(name," poses ",c.keys.size(),"/",c.length+1," removed ",changes.removed)
	r.current="idle"
	r.sample(0)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.local"))
	var file=FileAccess.open(OUT,FileAccess.WRITE)
	file.store_string(Doc.encode(r))
	file.close()
	var copy=Doc.decode(FileAccess.get_file_as_string(OUT))
	if not copy: return quit(1)
	for name in copy.clips:
		copy.current=name
		copy.sample(0)
		var start=copy.pose()
		for pose in copy.keys.values():
			for e in copy.edges():
				if absf(pose.p[e[0]].distance_to(pose.p[e[1]])-e[2])>0.01:
					print("FAIL invalid segment ",name," ",e)
					return quit(1)
		for t in copy.duration*2+1:
			copy.sample(t*0.5)
			for point in copy.points:
				if not point.p.is_finite(): return quit(1)
		if name in ["idle","walk","run"]:
			for i in copy.points.size():
				if copy.points[i].p.distance_to(start.p[i])>0.01: return quit(1)
		print("PASS ",name," ",copy.duration," frames")
	quit()
