extends RefCounted
const Interfaces=preload("../rigging/interface_check.gd")
const Contacts=preload("../animation/contacts.gd")
const Settings=preload("res://addons/anchor/rendering/render_settings.gd")
const Bake=preload("bake.gd")
var entries=[]
var interfaces=Interfaces.new()
var cache={}
var last=[]
var first_velocity=[]
var last_velocity=[]
var last_dirs=[]
var previous_mesh=[]
var tests=0
var phase="片段"

func reset(label="片段"):
	phase=label
	interfaces.previous.clear()
	last=[]
	last_dirs=[]
	first_velocity=[]
	last_velocity=[]
	previous_mesh=[]

func add(r,t,i,object,kind,actual,limit,unit,pin=-1):
	entries.append({"clip":r.current,"phase":phase,"frame":t,"index":i,"pin":pin,"object":object,"kind":kind,"value":actual,"limit":limit,"unit":unit})

static func identity(row):
	return str([row.clip,row.phase,row.frame,row.index,row.pin,row.object,row.kind])

# Bind the ends of real opaque scanlines into UV triangles once per variant.
static func bind_point(uv,tri,q):
	for k in range(0,tri.size(),3):
		var a=tri[k]
		var b=tri[k+1]
		var c=tri[k+2]
		var u=uv[b]-uv[a]
		var v=uv[c]-uv[a]
		var d=u.cross(v)
		if absf(d)<0.0000001: continue
		var x=(q-uv[a]).cross(v)/d
		var y=u.cross(q-uv[a])/d
		if minf(minf(x,y),1-x-y)>=-0.00001: return [a,b,c,x,y]
	return []

static func projected(p,b):
	return p[b[0]]*(1-b[3]-b[4])+p[b[1]]*b[3]+p[b[2]]*b[4]

func prepare(r,i):
	var l=r.layers[i]
	var key=Vector2i(i,l.variant)
	if cache.has(key): return cache[key]
	var uv=r.uvs(l)
	var tri=r.triangles(l)
	var img=l.assets[l.variant].tex.get_image()
	var spans=[]
	var bounds=[]
	var rest=0.0
	var signs=[]
	for k in range(0,tri.size(),3):
		var a=uv[tri[k]]
		var area=(uv[tri[k+1]]-a).cross(uv[tri[k+2]]-a)
		rest+=absf(area)*l.size.x*l.size.y
		signs.append(signf(area))
	if img and not img.is_empty():
		for vertical in [false,true]:
			var extent=img.get_height() if vertical else img.get_width()
			var height=img.get_width() if vertical else img.get_height()
			for n in range(1,10):
				var y=mini(height-1,int(n*height/10.0))
				var pair=[]
				for side in [0,1]:
					for j in extent:
						var x=j if side==0 else extent-1-j
						var pixel=Vector2i(y,x) if vertical else Vector2i(x,y)
						if img.get_pixelv(pixel).a<0.5: continue
						var q=(Vector2(pixel)+Vector2(0.5,0.5))/Vector2(img.get_size())
						var hit=bind_point(uv,tri,q)
						if not hit.is_empty():
							pair.append([hit,q*l.size])
							bounds.append(hit)
						break
				if pair.size()==2:
					var width=pair[0][1].distance_to(pair[1][1])
					if width<=2: continue
					# A chord across a bent hose is not its thickness. Sample its
					# longitudinal arc separately while retaining transverse spans.
					var path=[]
					if vertical and l.has("strip"):
						for j in range(1,12):
							var q=pair[0][1].lerp(pair[1][1],j/12.0)/l.size
							var control=bind_point(uv,tri,q)
							if not control.is_empty(): path.append(control)
					spans.append([pair[0][0],pair[1][0],width,path])
	var data={"spans":spans,"bounds":bounds,"rest":rest,"signs":signs,"tri":tri}
	cache[key]=data
	return data

static func flipped(rest,cross):
	return rest!=0 and cross*rest<=0

func geometry(r,geo,t,rect):
	for i in r.layers.size():
		var l=r.layers[i]
		if not l.visible or l.get("opacity",1.0)<=0: continue
		var mesh=prepare(r,i)
		var p=geo[i]
		var tri=mesh.tri
		var area=0.0
		var flips=0
		for k in range(0,tri.size(),3):
			var a=p[tri[k]]
			var cross=(p[tri[k+1]]-a).cross(p[tri[k+2]]-a)
			area+=absf(cross)
			if flipped(mesh.signs[k/3],cross): flips+=1
		if flips: add(r,t,i,l.title,"三角翻转",flips,0,"个")
		var ratio=absf(area/maxf(mesh.rest,0.00001)-1)*100
		if ratio>30: add(r,t,i,l.title,"面积变化",ratio,30,"%")
		var width=0.0
		for span in mesh.spans:
			var prev=projected(p,span[0])
			var length=0.0
			for control in span[3]:
				var next=projected(p,control)
				length+=prev.distance_to(next)
				prev=next
			length+=prev.distance_to(projected(p,span[1]))
			width=maxf(width,absf(length/span[2]-1)*100)
		if width>25: add(r,t,i,l.title,"轮廓宽度变化",width,25,"%")
		var crop=0.0
		for sample in mesh.bounds:
			var q=projected(p,sample)
			if l.has("cut") and (p[l.cut[1]]-p[l.cut[0]]).cross(q-p[l.cut[0]])<0: continue
			crop=maxf(crop,q.distance_to(q.clamp(rect.position,rect.end)))
		if crop>0.01: add(r,t,i,l.title,"取景裁切",crop,0.01,"px")
		if not previous_mesh.is_empty() and p.size()>=2:
			var prev=previous_mesh[i]
			var angle=absf(rad_to_deg((prev[1]-prev[0]).angle_to(p[1]-p[0])))
			if angle>45: add(r,t,i,l.title,"图层角度突变",angle,45,"°")
	previous_mesh=geo.duplicate()
	var values=[]
	interfaces.inspect(r,geo,r.current,t,values)
	for v in values:
		if v.has("ratio") and v.ratio<v.minimum: add(r,t,v.index,v.title,"连续覆盖不足",v.ratio*100,v.minimum*100,"%")
		if v.hits<7: add(r,t,v.index,v.title,"接口缺口",7-v.hits,0,"列")
		if v.jump>3: add(r,t,v.index,v.title,"接缝突变",v.jump,3,"px")

func movement(r,t):
	var now=[]
	var dirs=[]
	var velocity=[]
	for i in r.points.size():
		var pt=r.points[i]
		var position=pt.p+r.presentation_offset
		now.append(position)
		var axis=pt.p-r.points[pt.parent].p if pt.has("parent") else Vector2.ZERO
		dirs.append(axis)
		if last.size():
			velocity.append((position-last[i])*r.fps)
			if minf(axis.length(),last_dirs[i].length())>0.001:
				var a=absf(rad_to_deg(axis.angle_to(last_dirs[i])))
				if a>45: add(r,t,-1,pt.get("title",str(i+1)),"锚点角度突变",a,45,"°",i)
	if first_velocity.is_empty(): first_velocity=velocity
	last_velocity=velocity
	last=now
	last_dirs=dirs
	for c in r.clips[r.current].get("contacts",[]):
		var err=Contacts.error_at(r,c,t,c.displacement)
		if err.is_empty() or err.ease: continue
		var drift=err.drift.length()
		var pin=c.pins[0]
		var label=r.points[pin].get("title",str(pin+1))
		if drift>c.tolerance+0.0001: add(r,t,-1,label,"接触漂移",drift,c.tolerance,"px",pin)
		if absf(err.angle)>2: add(r,t,-1,label,"支撑转角",absf(err.angle),2,"°",pin)

func loop_end(r,t):
	for i in first_velocity.size():
		var delta=first_velocity[i].distance_to(last_velocity[i])
		if delta>5: add(r,t,-1,r.points[i].get("title",str(i+1)),"循环速度差",delta,5,"px/s",i)

func inspect(r,geo,t):
	tests+=1
	geometry(r,geo,t,Settings.bounds(Settings.get_for(r)))
	movement(r,t)

func compare_frame(r,geo,t,baked,played):
	var j=0
	for i in r.layers.size():
		if not r.layers[i].visible: continue
		var frame=baked[j]
		var bytes=Marshalls.base64_to_raw(frame.xy)
		j+=1
		var peak=0.0
		var p=geo[i]
		if bytes.size()!=p.size()*8 or played[i].size()!=p.size():
			add(r,t,i,r.layers[i].title,"顶点数差异",1,0,"项")
			continue
		for k in p.size():
			var v=Vector2(bytes.decode_float(k*8),bytes.decode_float(k*8+4))
			peak=maxf(peak,maxf(v.distance_to(p[k]),played[i][k].distance_to(p[k])))
		if peak>0.001: add(r,t,i,r.layers[i].title,"预览 / 烘焙 / 实时差异",peak,0.001,"px")
		if frame.variant!=r.layers[i].variant or absf(frame.opacity-r.layers[i].get("opacity",1))>0.0001:
			add(r,t,i,r.layers[i].title,"外观差异",1,0,"项")
