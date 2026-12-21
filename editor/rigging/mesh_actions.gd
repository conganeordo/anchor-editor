extends RefCounted

const Patch=preload("res://editor/rigging/mesh_patch.gd")

static func mirror_toggle(host):
	host.mirror=not host.mirror

static func mesh_dialog(host):
	host.form("重新生成会重置顶点、材料和相关接缝",{"网格分段 3–48":16,"透明区域减密 1/0":1,"笔刷半径 px":host.brush},func(v):
		if not v.all(func(t): return t.is_valid_float()): return
		host.brush=clampf(v[2].to_float(),2,500)
		host.create_mesh(clampi(v[0].to_int(),3,48),v[1]=="1"))

static func create_mesh(host,n,alpha):
	var l=host.r.layers[host.stage.selected]
	if l.get("locked",false): return
	host.remember()
	l.soft=true
	l.erase("material")
	l.erase("cut")
	l.erase("seams")
	for other in host.r.layers:
		if other.has("seams"): other.seams=other.seams.filter(func(s):return s.other!=host.stage.selected)
	host.r.MeshTools.generate(l,n,alpha)
	host.stage.mesh=true
	host.refresh("生成 %d 个顶点 · 红色刚性，紫色柔性"%l.coords.size())

static func mesh_tool(host,i):
	if host.stage.selected<0 or host.r.layers[host.stage.selected].get("locked",false): return
	host.stage.handles.visible=false
	if not host.r.layers[host.stage.selected].has("coords"): host.create_mesh(16,true)
	host.tool=i
	host.panels.stale=true
	host.stage.mesh=true
	if i==5:
		host.playing=false
		host.refresh("单击细分一个三角形，拖框加密中心落在框内的三角形 · V 返回")
		return
	var hint="左键涂刚性、右键恢复柔性，V 返回" if host.stage.paint_channel=="weights" else "左键增加、右键减弱 · V 返回"
	host.refresh("左键添加、右键移除顶点，V 返回" if i==3 else hint)

const FIELDS=["weights","stiffness","stretch","bend","area"]
const LABELS=["锚点影响","刚度","抗拉伸","抗弯曲","面积保持"]

static func channel(host,index):
	host.stage.paint_channel=FIELDS[index]
	mesh_tool(host,4)
	host.refresh("蓝色 0 → 橙色 1 · 左键增加、右键减弱 · V 返回" if index else "红色刚性 · 紫色柔性")

# Reuse the existing falloff, symmetry and adjacency tools with an isolated channel.
static func field_view(host,l):
	var name=host.stage.paint_channel
	if name=="weights": return l
	if not l.has("material"): l.material={}
	if not l.material.has(name):
		var field=[]
		field.resize(l.coords.size())
		field.fill(0.0)
		l.material[name]=field
	return {"weights":l.material[name],"coords":l.coords,"tris":l.tris}

static func reset(host):
	var l=host.r.layers[host.stage.selected]
	if l.get("locked",false): return
	host.remember()
	if host.stage.paint_channel=="weights": l.weights.fill(1.0)
	elif l.has("material"): l.material.erase(host.stage.paint_channel)
	host.refresh("已重置当前通道")

static func smooth_weights(host):
	var l=host.r.layers[host.stage.selected]
	if l.get("locked",false): return
	host.remember()
	host.r.MeshTools.smooth(field_view(host,l))
	host.refresh()

static func edit_mesh(host,p,right):
	var i=host.stage.selected
	if i<0: return
	var l=host.r.layers[i]
	if l.get("locked",false) or not l.has("coords"): return
	if host.tool==4:
		host.remember()
		host.dragging="paint"
		host.paint_strength=1.0 if right else 0.0
		host.paint_at(p)
		return
	for j in host.r.layers.size():
		for seam in host.r.layers[j].get("seams",[]):
			if seam.get("mode")=="shared" and i in [j,seam.other]:
				host.refresh("请先解除共享网格")
				return
	if right:
		var nearest=-1
		var dist=14/host.stage.zoom
		for j in range(4,l.coords.size()):
			var d=p.distance_to(host.stage.geo[i][j])
			if d<dist:
				nearest=j
				dist=d
		if nearest<0: return
		var edges=[l.cut] if l.has("cut") else []
		for j in host.r.layers.size():
			for seam in host.r.layers[j].get("seams",[]):
				if j==i: edges.append(seam.edge)
				if seam.other==i: edges.append(seam.paired)
		if edges.any(func(edge):return nearest in edge):
			host.refresh("请先解除使用该顶点的接缝")
			return
		var faces=Patch.remove(l,nearest)
		if faces.is_empty():
			host.refresh("移除该点会破坏边界，请选择其他顶点")
			return
		host.remember()
		l.tris=faces
		for edge in edges:
			for k in 2:
				if edge[k]>nearest: edge[k]-=1
		for field in l.get("material",{}).values(): field.remove_at(nearest)
		l.coords.remove_at(nearest)
		l.weights.remove_at(nearest)
	else:
		var local=host.stage.local_at(i,p)
		if local==null or l.coords.size()>=5000: return
		var u=local/l.size
		if l.coords.any(func(t): return t.distance_to(u)<0.001): return
		var plan=Patch.insert(l,u)
		if plan.is_empty():return
		host.remember()
		l.coords.append(plan.uv)
		l.tris=plan.tris
		l.weights.append(Patch.interpolate(plan,l.weights))
		for field in l.get("material",{}).values():field.append(Patch.interpolate(plan,field))
	host.refresh()

static func paint_at(host,p):
	var i=host.stage.selected
	if i<0 or not host.r.layers[i].has("weights"): return
	var value=host.paint_strength if host.stage.paint_channel=="weights" else 1.0-host.paint_strength
	host.r.MeshTools.paint(field_view(host,host.r.layers[i]),host.stage.geo[i],p,host.brush/host.stage.zoom,value,host.mirror)
	host.refresh()
