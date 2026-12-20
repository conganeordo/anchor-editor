extends RefCounted
## Local binding edits leave the other layers sharing a pin intact.

static func owners(r,id):
	var out=[]
	for i in r.layers.size():
		if id in r.layers[i].ids: out.append(i)
	return out

static func split(r,index,id):
	var l=r.layers[index]
	var slot=l.ids.find(id)
	if slot<0 or owners(r,id).size()<2 or l.get("locked",false): return -1
	var copy=r.points[id].duplicate(true)
	copy.title=copy.get("title","锚点 "+str(id+1))+" · "+l.title
	var next=r.points.size()
	r.points.append(copy)
	l.ids[slot]=next
	if l.has("strip"):
		var k=l.strip.pins.find(id)
		if k>=0: l.strip.pins[k]=next
	for f in l.get("fields",[]):
		if f.pin==id: f.pin=next
	for pose in r.poses(): pose.p.append(pose.p[id])
	# A joint referencing the old pin should keep pointing at its actual
	# neighbour. Cross-layer hinges are removed if the connection is cut.
	var old_neighbours=r.neighbors(id)
	var new_neighbours=r.neighbors(next)
	for k in new_neighbours:
		if k in old_neighbours: continue
		var a=r.points[k]
		if not a.has("hinge"): continue
		for side in 2:
			if a.hinge[side]==id: a.hinge[side]=next
	prune_hinges(r,[id,next])
	return next

static func prune_hinges(r,affected):
	var pairs=r.edges()
	for i in r.points.size():
		var a=r.points[i]
		if not a.has("hinge"): continue
		if i not in affected and a.hinge[0] not in affected and a.hinge[1] not in affected: continue
		for side in 2:
			var other=a.hinge[side]
			if not pairs.any(func(e):return (e[0]==i and e[1]==other) or (e[1]==i and e[0]==other)):
				a.erase("hinge")
				break

static func unbind(r,l,id):
	var j=l.ids.find(id)
	if j<0: return
	if l.get("strip",{}).get("terminal",false) and (l.ids.size()<=2 or l.strip.pins[2]==id): l.strip.erase("terminal")
	if l.ids.size()==1:
		# With no remaining pivot the renderer rotates around the image
		# centre. Preserve that centre, including a non-central pivot.
		l.origin=r.warp(l,l.size*0.5)-l.size*0.5
	elif l.ids.size()==2:
		# A single pin cannot determine orientation. Capture the current
		# two-pin rotation and any stretch instead of snapping to zero.
		var src=l.local[1]-l.local[0]
		var dst=r.points[l.ids[1]].p-r.points[l.ids[0]].p
		if src.length()>0.00001:
			l.angle=src.angle_to(dst)-deg_to_rad(l.get("turn",0.0))
			var ratio=dst.length()/src.length() if r.mode==2 else 1.0
			l.magnify=clampf(ratio,0.01,100)
			if l.has("base_magnify"): l.base_magnify=l.magnify
	l.ids.remove_at(j)
	l.local.remove_at(j)
