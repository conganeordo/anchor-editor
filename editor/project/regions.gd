extends RefCounted
## Each run stores [x0, x1) on row z. Components own disjoint pixels
## even when their bounding rectangles overlap.
var parts=[]
var error=""
const MAX_RUNS=150000
const MAX_PARTS=512

static func piece(runs):
	var bounds=Rect2i(runs[0].x,runs[0].z,1,1)
	var area=0
	for r in runs:
		bounds=bounds.merge(Rect2i(r.x,r.z,r.y-r.x,1))
		area+=r.y-r.x
	return {"runs":runs,"box":bounds,"area":area}

static func root_of(parent,i):
	while parent[i]!=i:
		parent[i]=parent[parent[i]]
		i=parent[i]
	return i

func scan(image):
	error=""
	parts=[]
	var mask=BitMap.new()
	mask.create_from_image_alpha(image,0.0)
	var rows=[]
	var parent=[]
	var previous=0
	for y in image.get_height():
		var start=rows.size()
		var cursor=previous
		var x=0
		while x<image.get_width():
			if not mask.get_bit(x,y):
				x+=1
				continue
			var left=x
			while x<image.get_width() and mask.get_bit(x,y): x+=1
			if rows.size()>=MAX_RUNS:
				error="图片细节过多，请先裁剪或清理零散像素"
				return
			# Include diagonal neighbours, but never bridge a transparent column.
			while cursor<start and rows[cursor].y<left: cursor+=1
			var j=cursor
			var id=parent.size()
			parent.append(id)
			rows.append(Vector3i(left,x,y))
			while j<start and rows[j].x<=x:
				var a=root_of(parent,j)
				var b=root_of(parent,id)
				parent[maxi(a,b)]=mini(a,b)
				j+=1
		previous=start
	var groups={}
	for i in rows.size():
		var id=root_of(parent,i)
		if not groups.has(id):
			if groups.size()>=MAX_PARTS:
				error="区域超过 %d 个，请先清理零散像素"%MAX_PARTS
				return
			groups[id]=[]
		groups[id].append(rows[i])
	for runs in groups.values(): parts.append(piece(runs))
	if parts.is_empty(): error="图片完全透明"

func collect_specks(limit=4):
	var large=parts.filter(func(p):return p.area>limit)
	if large.is_empty():return 0
	var count=parts.size()-large.size()
	for p in parts:
		if p.area>limit:continue
		var c=p.box.get_center()
		var nearest=0
		var best=INF
		for i in large.size():
			var box=large[i].box
			var distance=c.distance_squared_to(c.clamp(box.position,box.end-Vector2i.ONE))
			if distance<best:
				best=distance
				nearest=i
		large[nearest].runs.append_array(p.runs)
	parts=large.map(func(p):return piece(p.runs))
	return count

func hit(pos):
	for i in parts.size():
		if not parts[i].box.has_point(pos):continue
		for r in parts[i].runs:
			if r.z==pos.y and r.x<=pos.x and pos.x<r.y:return i
	return -1

func merge(ids):
	if ids.size()<2:return
	var runs=[]
	var keep=ids.min()
	for i in ids:runs.append_array(parts[i].runs)
	parts[keep]=piece(runs)
	for i in range(parts.size()-1,-1,-1):
		if i!=keep and i in ids:parts.remove_at(i)

func cut(i,vertical,at):
	if parts.size()>=MAX_PARTS:return false
	var a=[]
	var b=[]
	for r in parts[i].runs:
		if vertical:
			if r.x<at:a.append(Vector3i(r.x,mini(at,r.y),r.z))
			if r.y>at:b.append(Vector3i(maxi(at,r.x),r.y,r.z))
		elif r.z<at:a.append(r)
		else:b.append(r)
	if a.is_empty() or b.is_empty():return false
	parts[i]=piece(a)
	parts.insert(i+1,piece(b))
	return true

static func crop(image,p):
	var result=Image.create_empty(p.box.size.x,p.box.size.y,false,Image.FORMAT_RGBA8)
	for r in p.runs:
		var span=Rect2i(r.x,r.z,r.y-r.x,1)
		result.blit_rect(image,span,span.position-p.box.position)
	return result
