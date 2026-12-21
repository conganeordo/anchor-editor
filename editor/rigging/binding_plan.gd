extends RefCounted
## Positions and margins use project units, including for cropped PSD layers.
var items=[]
var candidates=[]
var bounds=Rect2()
var skipped=0

static func margin(img,uv,dims,limit=32):
	var size=Vector2(img.get_size()-Vector2i.ONE)
	for ray in [Vector2.RIGHT,Vector2.LEFT,Vector2.DOWN,Vector2.UP]:
		for step in limit:
			var p=uv+ray*step/dims
			if p.x<0 or p.y<0 or p.x>1 or p.y>1 or img.get_pixelv(Vector2i(p*size)).a<0.5:
				limit=step
				break
	return limit

static func eligible(l):
	if not l.visible or l.get("locked",false) or l.ids.size() or l.has("coords"):return false
	for track in l.get("tracks",{}).values():
		if not track.get("turn",[]).is_empty() or not track.get("magnify",[]).is_empty():return false
	if l.get("effects",[]).size() or l.get("opacity",1.0)<=0:return false
	return l.get("angle",0.0)==0 and l.get("turn",0.0)==0 and l.get("magnify",1.0)==1

func prepare(rig,recent={},focus=-1):
	var ids=rig.draw_order()
	var scoped=focus>=0 and rig.layers[focus].assets[0].tex.get_instance_id() in recent
	for id in ids:
		var l=rig.layers[id]
		if not eligible(l):
			skipped+=1
			continue
		var img=Image.new()
		if img.load_png_from_buffer(Marshalls.base64_to_raw(l.assets[l.variant].png))!=OK:
			skipped+=1
			continue
		var used=img.get_used_rect()
		if not used.has_area():
			skipped+=1
			continue
		var ratio=l.size/Vector2(img.get_size())
		var rect=Rect2(l.origin+Vector2(used.position)*ratio,Vector2(used.size)*ratio)
		bounds=rect if items.is_empty() else bounds.merge(rect)
		items.append({"id":id,"image":img,"rect":rect,"layer":l})
	for item in items:
		var row=suggest([item],item.rect)
		row.enabled=not scoped or item.layer.assets[0].tex.get_instance_id() in recent
		candidates.append(row)

func pair(i,j):
	var box=items[i].rect.intersection(items[j].rect)
	if not box.has_area():return
	var row=suggest([items[i],items[j]],box)
	if row!=null:candidates.append(row)

static func clearance(owners,p):
	var result=32
	for item in owners:
		var l=item.layer
		result=margin(item.image,(p-l.origin)/l.size,l.size,result)
	return result

static func suggest(owners,box):
	var center=box.get_center()
	var best=center
	var depth=clearance(owners,center)
	var score=float(depth)
	# Prefer the centre of solid artwork. Probe off-centre for hollow parts.
	var steps=24
	if depth<32:
		for y in steps:
			for x in steps:
				var p=box.position+(Vector2(x,y)+Vector2(0.5,0.5))*box.size/steps
				var penalty=0.08*p.distance_to(center)
				if depth>0 and 32-penalty<=score:continue
				var d=clearance(owners,p)
				var value=d-penalty
				if d>0 and (depth==0 or value>score):
					depth=d
					best=p
					score=value
	if depth==0:
		if owners.size()>1:return null
		best=center
	return {"owners":owners,"p":best,"initial":best,"margin":depth,"enabled":owners.size()==1}

func place(index,p):
	var row=candidates[index]
	for item in row.owners:
		if not Rect2(item.layer.origin,item.layer.size).has_point(p):return false
	row.p=p
	row.margin=clearance(row.owners,p)
	return true

func apply(host):
	var jobs=[]
	for row in candidates:
		if not row.enabled:continue
		var locals=[]
		for item in row.owners:
			var local=host.stage.local_at(item.id,row.p)
			if local==null or not eligible(item.layer):return false
			locals.append(local)
		jobs.append([row,locals])
	if jobs.is_empty():return false
	host.remember()
	for job in jobs:
		var row=job[0]
		var id=host.r.point(row.p)
		for i in row.owners.size():
			var l=row.owners[i].layer
			l.ids.append(id)
			l.local.append(job[1][i])
	host.fit_keys()
	host.select(jobs[0][0].owners[0].id)
	host.stage.active=host.r.points.size()-jobs.size()
	host.stage.pins=true
	host.refresh("已添加 %d 个锚点 · Ctrl+Z 整批撤销"%jobs.size())
	return true
