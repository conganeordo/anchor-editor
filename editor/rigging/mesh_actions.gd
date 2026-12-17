extends RefCounted

static func mirror_toggle(host):
	host.mirror=not host.mirror

static func mesh_dialog(host):
	host.form("重新生成会重置顶点和权重",{"网格分段 3–48":16,"透明区域减密 1/0":1,"笔刷半径 px":host.brush},func(v):
		if not v.all(func(t): return t.is_valid_float()): return
		host.brush=clampf(v[2].to_float(),2,500)
		host.create_mesh(clampi(v[0].to_int(),3,48),v[1]=="1"))

static func create_mesh(host,n,alpha):
	var l=host.r.layers[host.stage.selected]
	if l.get("locked",false): return
	host.remember()
	l.soft=true
	host.r.MeshTools.generate(l,n,alpha)
	host.stage.mesh=true
	host.refresh("生成 %d 个顶点 · 红色刚性，紫色柔性"%l.coords.size())

static func mesh_tool(host,i):
	host.stage.handles.visible=false
	if not host.r.layers[host.stage.selected].has("coords"): host.create_mesh(16,true)
	host.tool=i
	host.stage.mesh=true
	host.refresh("左键添加、右键移除顶点，V 返回" if i==3 else "左键涂刚性、右键恢复柔性，V 返回")

static func smooth_weights(host):
	host.remember()
	host.r.MeshTools.smooth(host.r.layers[host.stage.selected])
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
	if right:
		var nearest=-1
		var dist=14/host.stage.zoom
		for j in range(4,l.coords.size()):
			var d=p.distance_to(host.stage.geo[i][j])
			if d<dist:
				nearest=j
				dist=d
		if nearest<0: return
		host.remember()
		l.coords.remove_at(nearest)
		l.weights.remove_at(nearest)
	else:
		var local=host.stage.local_at(i,p)
		if local==null or l.coords.size()>=5000: return
		var u=local/l.size
		if l.coords.any(func(t): return t.distance_to(u)<0.001): return
		host.remember()
		l.coords.append(u)
		l.weights.append(1.0)
	host.r.MeshTools.triangulate(l)
	host.refresh()

static func paint_at(host,p):
	var i=host.stage.selected
	host.r.MeshTools.paint(host.r.layers[i],host.stage.geo[i],p,host.brush/host.stage.zoom,host.paint_strength,host.mirror)
	host.refresh()
